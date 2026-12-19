-- Audio manager: the only module that plays sound.
-- * Sound effects: rendered once at load, cached as SoundData, played from
--   per-sound source pools with voice limits, rate limits and pitch variation.
-- * Music: pre-rendered OGG stems (tools/render_music.lua) streamed from
--   assets/music. Stems of a track start sample-synchronously; tracks crossfade,
--   game stems fade in and out by run progress and state.
-- * Gameplay talks to it only through events (Audio.event).
local config = require("src.config")
local Synth = require("src.audio.synth")
local SFX = require("src.audio.sfx")

local cfg = config.audio
local min, max = math.min, math.max

local Audio = {}

local sounds = {}   -- name -> { data, def, pool = {sources}, last = time }
local voices = {}   -- playing effect sources: { source, priority }
local tracks = {}   -- name -> { def, sources = {stem -> source}, levels = {stem -> gain}, gain, playing }
local settings = { master = 1, music = 1, sfx = 1, mute = false }
local now = 0
local duck, duckTarget = 1, 1
local filtered = false
local combo, lastPickup = 0, -1

---------------------------------------------------------------- setup

local function loadTracks()
    local m = cfg.music
    for name, def in pairs(m.tracks) do
        local tr = { def = def, sources = {}, levels = {}, gain = 0, playing = false, done = false, ready = true }
        for _, stem in ipairs(def.stems) do
            local path = string.format("%s/%s_%s.ogg", m.dir, name, stem)
            local ok, src = pcall(love.audio.newSource, path, "stream")
            if ok and src then
                src:setLooping(def.loop)
                src:setVolume(0)
                tr.sources[stem] = src
                tr.levels[stem] = 0
            else
                print("music missing: " .. path)
                tr.ready = false
            end
        end
        tracks[name] = tr
    end
end

function Audio.load(userSettings)
    if userSettings then settings = userSettings end

    local t0 = love.timer and love.timer.getTime() or 0
    for _, name in ipairs(SFX.names) do
        local buf, n = SFX.render(name, cfg.sampleRate)
        local data = Synth.toSoundData(buf, n, cfg.sampleRate)
        local def = cfg.sounds[name] or { volume = 0.5, pool = 1, priority = 3 }
        sounds[name] = { data = data, def = def, pool = { love.audio.newSource(data, "static") }, last = -1, density = 0 }
    end
    Audio.sfxLoadTime = (love.timer and love.timer.getTime() or 0) - t0

    loadTracks()

    Audio.applySettings(settings)
end

function Audio.applySettings(s)
    settings = s
    love.audio.setVolume(s.mute and 0 or s.master)
end

function Audio.isMusicReady()
    for _, tr in pairs(tracks) do
        if not tr.ready then return false end
    end
    return next(tracks) ~= nil
end

---------------------------------------------------------------- effects

local function pruneVoices()
    local j = 1
    for i = 1, #voices do
        local v = voices[i]
        if v.source:isPlaying() then
            voices[j] = v
            j = j + 1
        end
    end
    for i = #voices, j, -1 do voices[i] = nil end
end

-- opts: pitch (multiplier), volume (multiplier)
function Audio.play(name, opts)
    local snd = sounds[name]
    if not snd then return end
    local def = snd.def
    local priority = def.priority or 3

    if def.minInterval and now - snd.last < def.minInterval then return end
    if #voices >= cfg.maxVoices and priority < 4 then return end

    -- free source from the pool, grow the pool, or restart the oldest (UI/stingers only)
    local src
    for _, s in ipairs(snd.pool) do
        if not s:isPlaying() then
            src = s
            break
        end
    end
    if not src then
        if #snd.pool < (def.pool or 1) then
            src = snd.pool[1]:clone()
            snd.pool[#snd.pool + 1] = src
        elseif priority >= 4 then
            src = snd.pool[1]
            src:stop()
            table.remove(snd.pool, 1)
            snd.pool[#snd.pool + 1] = src
        else
            return
        end
    end

    local pitch = (opts and opts.pitch) or 1
    if def.pitchVar and def.pitchVar > 0 then
        pitch = pitch * (1 + (love.math.random() * 2 - 1) * def.pitchVar)
    end
    -- dense repetition (many hits per second) gets quieter instead of piling up
    local densityGain = 1 / math.sqrt(1 + snd.density * 0.5)
    snd.density = snd.density + 1
    src:setPitch(pitch)
    src:setVolume(min(1, (def.volume or 0.5) * settings.sfx * densityGain * ((opts and opts.volume) or 1)))
    src:play()
    snd.last = now
    voices[#voices + 1] = { source = src, priority = priority }
end

local ENEMY_PITCH = { grunt = 1.0, runner = 1.18, tank = 0.8, boss = 0.6 }
local FIRE = { laser = "laser", chain = "zap", frost = "frost", cluster = "bomb", pulse = "pulse" }
local TIER_PITCH = { 1.0, 0.94, 0.88, 0.8 } -- higher tiers sound heavier

local simple = {
    hurt = "hurt", wave = "wave", wavestart = "wave",
    menu_move = "menu_move", menu_confirm = "menu_confirm", menu_back = "menu_back",
    pause = "menu_back", resume = "menu_confirm",
    start = "start", victory = "victory", gameover = "gameover",
    buy = "buy", sell = "sell", reroll = "reroll", deny = "deny", combine = "combine",
    crate = "crate", bossspawn = "boss", bossenrage = "boss", bossfire = "bossfire", bosssummon = "bossfire",
    bosscharge = "bossfire", waveclear = "waveclear", shield = "shield", revive = "shield",
    freeze = "freeze", shatter = "shatter",
}

-- Maps gameplay events to sounds.
function Audio.event(name, arg)
    arg = type(arg) == "table" and arg or {}
    local enemyType = arg.type
    if name == "fire" then
        local snd = FIRE[arg.weapon]
        if snd then Audio.play(snd, { pitch = TIER_PITCH[arg.tier or 1] }) end
    elseif name == "hit" then
        if not arg.silent then Audio.play("hit", { pitch = ENEMY_PITCH[enemyType] or 1 }) end
    elseif name == "kill" then
        if enemyType == "tank" or enemyType == "boss" then
            Audio.play("explode", { pitch = enemyType == "boss" and 0.7 or 1 })
        else
            Audio.play("kill", { pitch = ENEMY_PITCH[enemyType] or 1 })
        end
    elseif name == "explosion" then
        local kind = arg.kind
        Audio.play("blast", { pitch = kind == "bomblet" and 1.35 or kind == "wildfire" and 1.15 or 1,
                              volume = kind == "bomblet" and 0.6 or 1 })
    elseif name == "bosskill" then
        Audio.play("explode", { pitch = 0.6 })
        Audio.play("waveclear")
    elseif name == "lock" then
        Audio.play("lock", { pitch = arg.locked and 1 or 0.8 })
    elseif name == "equip" then
        Audio.play("buy", { pitch = 1.12 })
    elseif name == "crate" then
        Audio.play(arg.powerup and "powerup" or "crate")
    elseif name == "flux" then
        if now - lastPickup < cfg.pickupComboWindow then
            combo = min(combo + 1, #cfg.pickupScale)
        else
            combo = 1
        end
        lastPickup = now
        Audio.play("pickup", { pitch = 2 ^ (cfg.pickupScale[combo] / 12) })
    elseif simple[name] then
        Audio.play(simple[name])
    end
end

---------------------------------------------------------------- music

-- Piecewise linear curve { { x, y }, ... }.
local function curve(pts, x)
    if not pts then return 1 end
    if x <= pts[1][1] then return pts[1][2] end
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        if x <= b[1] then return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
    end
    return pts[#pts][2]
end

-- Which track plays and how loud each game stem should be, from game state only.
local function musicTargets(game)
    local st = game.state
    local fromMenu = st == "settings" and game.settingsReturn == "menu"
    if st == "menu" or fromMenu or st == "victory" then return "menu" end
    if st == "gameover" then return "gameover" end
    local inShop = st == "shop" or st == "waveclear"
        or ((st == "paused" or st == "settings") and game.pauseReturn == "shop")
    if game.waveDef and game.waveDef.boss and not inShop and not game.bossDefeated then return "boss" end
    local levels = {}
    local run = game.run
    local level = (run.wave - 1) + math.min(1, game.waveTime / math.max(1, game.waveDef.duration))
    for stem, pts in pairs(cfg.music.layers) do
        levels[stem] = (inShop and stem ~= "ambient") and 0 or curve(pts, level)
    end
    return "game", levels
end
Audio.musicTargets = musicTargets

local function setFilter(on)
    if on == filtered then return end
    filtered = on
    for _, tr in pairs(tracks) do
        for _, src in pairs(tr.sources) do
            -- Source filters need OpenAL EFX; ignore where unsupported.
            if on then
                pcall(src.setFilter, src, { type = "lowpass", volume = 1, highgain = 0.3 })
            else
                pcall(src.setFilter, src)
            end
        end
    end
end

-- Reads (never changes) game state: which track, how intense, ducked or not.
function Audio.update(dt, game)
    now = now + dt
    pruneVoices()
    local decay = math.exp(-dt * cfg.densityDecay)
    for _, snd in pairs(sounds) do snd.density = snd.density * decay end

    local st = game.state
    local want, levels = musicTargets(game)
    local m = cfg.music

    -- duck (and low-pass) under pause and settings; the shop has its own reduced mix
    local ducked = (st == "paused" or st == "settings") and want ~= "menu"
    duckTarget = ducked and m.duck or 1
    if duck < duckTarget then
        duck = min(duckTarget, duck + dt * m.duckSpeed)
    else
        duck = max(duckTarget, duck - dt * m.duckSpeed)
    end
    setFilter(ducked)

    for name, tr in pairs(tracks) do
        if tr.ready then
            local def = tr.def
            if name == want then
                tr.gain = min(1, tr.gain + dt * (def.fadeIn or m.fadeIn))
            else
                tr.gain = max(0, tr.gain - dt * (def.fadeOut or m.fadeOut))
            end
            -- stem levels glide towards their targets (no abrupt layer changes)
            for _, stem in ipairs(def.stems) do
                local target = (name == "game" and levels and levels[stem]) or 1
                local cur = tr.levels[stem]
                local rate = dt * m.stemFade
                tr.levels[stem] = cur < target and min(target, cur + rate) or max(target, cur - rate)
            end

            if tr.gain > 0 and not tr.playing and not tr.done then
                local list = {}
                for i, stem in ipairs(def.stems) do
                    local src = tr.sources[stem]
                    src:seek(0)
                    -- a fresh start begins at the current layer targets (the track fade blends it in)
                    tr.levels[stem] = (name == "game" and levels and levels[stem]) or 1
                    list[i] = src
                end
                love.audio.play(list) -- all stems start in the same mixer tick
                tr.playing = true
            elseif tr.gain <= 0 and (tr.playing or tr.done) then
                for _, src in pairs(tr.sources) do src:stop() end
                tr.playing, tr.done = false, false
            end
            if tr.playing and not def.loop then
                local any = false
                for _, src in pairs(tr.sources) do any = any or src:isPlaying() end
                if not any then tr.playing, tr.done = false, true end -- one-shot finished: stay silent
            end

            if tr.playing then
                for stem, src in pairs(tr.sources) do
                    src:setVolume(min(1, settings.music * (def.volume or 1) * tr.gain * duck * tr.levels[stem]))
                end
            end
        end
    end
end

return Audio
