-- Audio manager: the only module that plays sound.
-- * Sound effects: rendered once at load, cached as SoundData, played from
--   per-sound source pools with voice limits, rate limits and pitch variation.
-- * Music: stems rendered in a background thread, started sample-synchronously,
--   crossfaded per track and mixed by game intensity.
-- * Gameplay talks to it only through events (Audio.event).
local config = require("src.config")
local Synth = require("src.audio.synth")
local SFX = require("src.audio.sfx")
local Music = require("src.audio.music")

local cfg = config.audio
local min, max = math.min, math.max

local Audio = {}

local sounds = {}   -- name -> { data, def, pool = {sources}, last = time }
local voices = {}   -- playing effect sources: { source, priority }
local tracks = {}   -- name -> { stems = {name -> source}, order = {...}, gain, playing }
local settings = { master = 1, music = 1, sfx = 1, mute = false }
local now = 0
local duck, duckTarget = 1, 1
local filtered = false
local combo, lastPickup = 0, -1
local thread, channel, pendingKey

---------------------------------------------------------------- setup

local function addStem(key, data)
    local trackName, stemName = key:match("^(%w+):(%w+)$")
    local tr = tracks[trackName]
    local src = love.audio.newSource(data, "static")
    src:setLooping(true)
    src:setVolume(0)
    tr.stems[stemName] = src
    local ready = true
    for _, s in ipairs(Music.tracks[trackName].stems) do
        if not tr.stems[s.name] then ready = false end
    end
    tr.ready = ready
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

    for name, tr in pairs(Music.tracks) do
        local order = {}
        for i, s in ipairs(tr.stems) do order[i] = s.name end
        tracks[name] = { stems = {}, order = order, gain = 0, playing = false, ready = false }
    end

    -- Render music in the background; fall back to inline rendering without threads.
    if love.thread then
        channel = love.thread.getChannel("audio_music")
        channel:clear()
        thread = love.thread.newThread("src/audio/music_thread.lua")
        thread:start(cfg.musicSampleRate)
    else
        for _, job in ipairs(Music.jobs()) do
            local buf, n = Music.renderStem(job.track, job.stem, cfg.musicSampleRate)
            addStem(job.track .. ":" .. job.stem, Synth.toSoundData(buf, n, cfg.musicSampleRate))
        end
    end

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
    return true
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

local function intensity(stem, t)
    local pts = cfg.music.intensity[stem]
    if not pts then return 1 end
    if t <= pts[1][1] then return pts[1][2] end
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        if t <= b[1] then return a[2] + (b[2] - a[2]) * (t - a[1]) / (b[1] - a[1]) end
    end
    return pts[#pts][2]
end

local function setFilter(on)
    if on == filtered then return end
    filtered = on
    for _, tr in pairs(tracks) do
        for _, src in pairs(tr.stems) do
            -- Source filters need OpenAL EFX; ignore where unsupported.
            if on then
                pcall(src.setFilter, src, { type = "lowpass", volume = 1, highgain = 0.3 })
            else
                pcall(src.setFilter, src)
            end
        end
    end
end

local function pollThread()
    if not channel then return end
    while true do
        local msg = channel:pop()
        if msg == nil then break end
        if msg == "done" then
            channel = nil
            break
        elseif type(msg) == "string" then
            pendingKey = msg
        elseif pendingKey then
            addStem(pendingKey, msg)
            pendingKey = nil
        end
    end
    if thread then
        local err = thread:getError()
        if err then
            print("music thread error: " .. err)
            thread, channel = nil, nil
        end
    end
end

-- Reads (never changes) game state: which track, how intense, ducked or not.
function Audio.update(dt, game)
    now = now + dt
    pollThread()
    pruneVoices()
    local decay = math.exp(-dt * cfg.densityDecay)
    for _, snd in pairs(sounds) do snd.density = snd.density * decay end

    local st = game.state
    local want = "game"
    if st == "menu" or (st == "settings" and game.settingsReturn == "menu") then
        want = "menu"
    elseif st == "gameover" or st == "victory" then
        want = nil
    end

    local ducked = st == "paused" or st == "shop" or st == "settings"
    if want == "menu" then ducked = false end
    duckTarget = ducked and cfg.music.duck or 1
    if duck < duckTarget then
        duck = min(duckTarget, duck + dt * cfg.music.duckSpeed)
    else
        duck = max(duckTarget, duck - dt * cfg.music.duckSpeed)
    end
    setFilter(ducked)

    for name, tr in pairs(tracks) do
        if tr.ready then
            if name == want then
                tr.gain = min(1, tr.gain + dt * cfg.music.fadeIn)
            else
                tr.gain = max(0, tr.gain - dt * cfg.music.fadeOut)
            end

            if tr.gain > 0 and not tr.playing then
                local list = {}
                for i, stem in ipairs(tr.order) do
                    local src = tr.stems[stem]
                    src:seek(0)
                    list[i] = src
                end
                love.audio.play(list) -- starts all stems in the same mixer tick
                tr.playing = true
            elseif tr.gain <= 0 and tr.playing then
                for _, src in pairs(tr.stems) do src:stop() end
                tr.playing = false
            end

            if tr.playing then
                local t = name == "game" and game:musicTime() or 0
                for stem, src in pairs(tr.stems) do
                    src:setVolume(settings.music * tr.gain * duck * intensity(stem, t))
                end
            end
        end
    end
end

return Audio
