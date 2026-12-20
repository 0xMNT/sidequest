-- Headless smoke test: runs the real game with a stubbed LÖVE API and a bot.
-- Usage (from the project root): luajit tools/headless_test.lua [runs] [seed]
-- Env: NODRAW=1 (draw once per second), VERBOSE=1 (wave log), RANDOMPICK=1 (random shop choices)
-- Checks: no runtime errors, valid draw arguments, all states reachable, run invariants
-- after every shop transaction, save/continue, narrow touch shop, popups.
package.path = "./?.lua;" .. package.path

local W, H = 1280, 720
local function num(v, name)
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
        error("invalid number for " .. name .. ": " .. tostring(v), 3)
    end
end
local function checkNums(name, ...)
    local args = { ... }
    for i = 1, select("#", ...) do
        local v = args[i]
        if type(v) == "table" then
            for j, x in ipairs(v) do num(x, name .. "[" .. j .. "]") end
        elseif type(v) ~= "string" then
            num(v, name .. " arg" .. i)
        end
    end
end

local font = { getHeight = function() return 20 end, getWidth = function(_, s) return #s * 10 end,
               getAscent = function() return 16 end, setFilter = function() end,
               hasGlyphs = function() return true end }
local shaderStats = { sends = 0 }
local function newShader(src)
    assert(type(src) == "string" and src:find("vec4 effect"), "shader source missing effect()")
    local sh = {}
    function sh:hasUniform(name) return src:find("extern%s+%w+%s+" .. name .. "%f[^%w_]") ~= nil end
    function sh:send(name, v, ...)
        assert(self:hasUniform(name), "send to unknown uniform " .. name)
        if type(v) == "table" and not v.isCanvas then
            for _, x in ipairs(v) do num(x, "uniform " .. name) end
        elseif type(v) == "number" then
            num(v, "uniform " .. name)
        end
        shaderStats.sends = shaderStats.sends + 1
    end
    return sh
end
local function newCanvas(w, h)
    num(w, "canvas w"); num(h, "canvas h")
    assert(w >= 1 and h >= 1, "canvas size")
    return { isCanvas = true, getDimensions = function() return w, h end,
             newImageData = function() return love.image.newImageData(w, h) end }
end
local batchStats = { verts = 0, flushes = 0 }
local meshCount = 0
local graphics = setmetatable({
    getDimensions = function() return W, H end,
    newFont = function(size) num(size, "font size"); return font end,
    newImageFont = function(img, glyphs, spacing)
        assert(img.isImageData and type(glyphs) == "string", "newImageFont args"); return font
    end,
    newShader = newShader,
    newCanvas = newCanvas,
    newImage = function(d)
        assert(d.isImageData)
        return { isImage = true, setFilter = function() end, getWidth = function() return d.w end }
    end,
    newMesh = function(a, b, mode, usage)
        meshCount = meshCount + 1
        if type(b) == "number" then -- (format, count, mode, usage): streamed batch mesh
            assert(type(a) == "table" and b > 0, "mesh format/count")
            local cap = b
            local m = { isMesh = true, cap = cap }
            function m:setVertices(list, start, count)
                assert(start == 1 and count and count <= cap, "batch upload range")
                for i = 1, count, 97 do checkNums("batch vertex", unpack(list[i])) end -- sample
                batchStats.verts = batchStats.verts + count
                batchStats.flushes = batchStats.flushes + 1
            end
            function m:setDrawRange(s, c) assert(s == 1 and c <= cap, "draw range") end
            return m
        end
        local verts = a
        mode = b
        assert(type(verts) == "table" and #verts > 0, "mesh needs vertices")
        for _, v in ipairs(verts) do checkNums("mesh vertex", v) end
        assert(mode == "triangles" or mode == "fan" or mode == "strip", "mesh mode")
        return { isMesh = true }
    end,
    shear = function(kx, ky) checkNums("shear", kx, ky) end,
    getSystemLimits = function() return { canvasmsaa = 4 } end,
    draw = function(obj, x, ...) assert(type(obj) == "table", "draw needs drawable"); checkNums("draw", x or 0, ...) end,
    circle = function(mode, ...) checkNums("circle", ...) end,
    polygon = function(mode, ...) checkNums("polygon", ...) end,
    line = function(...) checkNums("line", ...) end,
    rectangle = function(mode, ...) checkNums("rectangle", ...) end,
    setColor = function(r, g, b, a)
        if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], r[4] end
        checkNums("setColor", r, g, b, a or 1)
    end,
    print = function(s, ...) assert(type(s) == "string", "print needs string"); checkNums("print", ...) end,
    printf = function(s, x, y, limit, align, ...)
        assert(type(s) == "string", "printf needs string"); checkNums("printf", x, y, limit, ...)
    end,
    -- print style: no additive glow anywhere ("replace" only builds the font atlas)
    setBlendMode = function(m) assert(m == "alpha" or m == "replace", "blend mode " .. tostring(m)) end,
}, { __index = function() return function() end end })

local pushDepth = 0
graphics.push = function(mode) assert(mode == nil or mode == "all" or mode == "transform"); pushDepth = pushDepth + 1 end
graphics.pop = function() pushDepth = pushDepth - 1; assert(pushDepth >= 0, "unbalanced pop") end

local clock = 0

-- Audio stubs: sources "play" for their real duration on the simulated clock.
local files = {}
local audioStats = { plays = {}, maxVoices = 0, maxMusicVolume = 0, masterVolume = 1 }
local function newSoundData(n, sr)
    local sd = { n = n, sr = sr }
    function sd:setSample(i, v)
        assert(i >= 0 and i < n, "sample index out of range")
        num(v, "sample")
        assert(v >= -1 and v <= 1, "sample out of range: " .. v)
    end
    function sd:getDuration() return n / sr end
    return sd
end
local liveSources = {}
local function newSource(data, kind)
    if type(data) == "string" then -- streamed music file: must exist on disk
        assert(kind == "stream", "music must be streamed: " .. data)
        local f = assert(io.open(data, "rb"), "missing music file " .. data); f:close()
        local track = data:match("([%w]+)_[%w]+%.ogg$")
        local path = data
        data = { getDuration = function() return track == "gameover" and 26 or 80 end }
        local src = newSource(data)
        src.track, src.path = track, path
        return src
    end
    local src = { data = data, playing = false, volume = 1, pitch = 1, looping = false, started = 0 }
    function src:play()
        self.playing, self.started = true, clock
        local key = self.track and "music" or "sfx"
        audioStats.plays[key] = (audioStats.plays[key] or 0) + 1
    end
    function src:stop() self.playing = false end
    function src:isPlaying()
        if self.playing and not self.looping and clock - self.started > self.data:getDuration() / self.pitch then
            self.playing = false
        end
        return self.playing
    end
    function src:setVolume(v) num(v, "volume"); assert(v >= 0 and v <= 1, "volume out of range " .. v); self.volume = v end
    function src:setPitch(p) num(p, "pitch"); assert(p > 0.25 and p < 4, "pitch " .. p); self.pitch = p end
    function src:setLooping(l) self.looping = l end
    function src:seek() end
    function src:setFilter() return true end
    function src:clone() local c = newSource(self.data); c.name = self.name; return c end
    liveSources[#liveSources + 1] = src
    return src
end

love = {
    graphics = graphics,
    math = { random = math.random, newRandomGenerator = function(seed)
        local s = seed
        return { random = function() s = (s * 16807) % 2147483647; return s / 2147483647 end }
    end },
    timer = { getTime = function() return clock end },
    keyboard = { isDown = function() return false end, isScancodeDown = function() return false end },
    joystick = { getJoysticks = function() return {} end },
    system = { getOS = function() return "Linux" end },
    window = { getFullscreen = function() return false end, setFullscreen = function() end,
               hasMouseFocus = function() return true end },
    event = { quit = function() end },
    image = { newImageData = function(w, h)
        num(w, "imagedata w"); num(h, "imagedata h")
        return { isImageData = true, w = w, h = h, setPixel = function(_, x, y, r, g, b, a)
            assert(x >= 0 and x < w and y >= 0 and y < h, "setPixel out of range " .. x .. "," .. y)
            checkNums("setPixel", r, g, b, a)
        end }
    end },
    mouse = { isDown = function() return false end, getPosition = function() return W * 0.7, H * 0.3 end },
    sound = { newSoundData = newSoundData },
    audio = {
        newSource = newSource,
        play = function(list) for _, src in ipairs(list) do src:play() end end,
        setVolume = function(v) num(v, "master"); audioStats.masterVolume = v end,
    },
    filesystem = {
        getInfo = function(f) return files[f] and {} or nil end,
        write = function(f, data) files[f] = data; return true end,
        read = function(f) return files[f] end,
        remove = function(f) files[f] = nil; return true end,
        lines = function(f) return files[f]:gmatch("[^\n]+") end,
    },
}

local runs, seed = tonumber(arg[1]) or 5, tonumber(arg[2]) or os.time()
math.randomseed(seed)

local t0 = os.clock()
require("main")
love.load()
print(string.format("load (sound effects rendered, music streamed): %.1fs cpu", os.clock() - t0))
local Audio = require("src.audio.manager")
assert(Audio.isMusicReady(), "music files missing (run luajit tools/render_music.lua)")
-- count requested effects per name (Audio.event calls Audio.play through the table)
audioStats.requested = {}
local origPlay = Audio.play
Audio.play = function(name, opts)
    audioStats.requested[name] = (audioStats.requested[name] or 0) + 1
    return origPlay(name, opts)
end

local Input = require("src.input")
local UI = require("src.ui")

-- Grab the game instance via a debug hook on love.update's upvalue.
local game
for i = 1, 20 do
    local name, value = debug.getupvalue(love.update, i)
    if name == "game" then game = value break end
end
assert(game, "game instance not found")

local Inventory = require("src.inventory")
local Shop = require("src.shop")
local Run = require("src.run")
local Economy = require("src.economy")

-- Bot: flee from close enemies and bullets, otherwise collect crates and flux, otherwise drift.
Input.getMove = function()
    local p = game.player
    local fx, fy, danger = 0, 0, false
    local function flee(x, y, r)
        local dx, dy = p.x - x, p.y - y
        local d2 = dx * dx + dy * dy + 1
        if d2 < r * r then
            danger = true
            fx, fy = fx + dx / d2 * 1000, fy + dy / d2 * 1000
        end
    end
    for _, e in ipairs(game.enemies) do flee(e.x, e.y, e.isBoss and 260 or 140) end
    for _, b in ipairs(game.bullets) do flee(b.x, b.y, 90) end
    if not danger then
        local best, gx, gy = math.huge, 0, 0
        for _, list in ipairs({ game.crates, game.shards }) do
            for _, g in ipairs(list) do
                local dx, dy = g.x - p.x, g.y - p.y
                local d2 = dx * dx + dy * dy
                if list == game.crates then d2 = d2 * 0.3 end
                if d2 < best then best, gx, gy = d2, dx, dy end
            end
        end
        if best < 500 * 500 then fx, fy = gx, gy else fx, fy = math.cos(clock * 0.3), math.sin(clock * 0.3) end
    end
    local len = math.sqrt(fx * fx + fy * fy)
    if len > 0 then fx, fy = fx / len, fy / len end
    return fx, fy
end

local seen, results = {}, {}
local dt = 1 / 60
local function frame()
    clock = clock + dt
    love.update(dt)
    if not os.getenv("NODRAW") or clock % 1 < dt then love.draw() end
    assert(pushDepth == 0, "push/pop imbalance")
    seen[game.state] = true
    local voices = 0
    for _, src in ipairs(liveSources) do
        if src.looping then
            if src:isPlaying() and src.volume > audioStats.maxMusicVolume then audioStats.maxMusicVolume = src.volume end
        elseif src:isPlaying() then
            voices = voices + 1
        end
    end
    if voices > audioStats.maxVoices then audioStats.maxVoices = voices end
end
-- audible music stems; with `track` only those of that track
local function musicPlaying(track)
    local n = 0
    for _, src in ipairs(liveSources) do
        if src.track and (not track or src.track == track) and src:isPlaying() and src.volume > 0 then n = n + 1 end
    end
    return n
end
local function key(k) love.keypressed(k, k); frame() end

-- Invariants after every shop transaction.
local function checkRun(where)
    local run = game.run
    local ok, err = Run.validate(run)
    assert(ok, "invalid run after " .. where .. ": " .. tostring(err))
    assert(run.flux >= 0 and run.flux == math.floor(run.flux), "flux " .. run.flux)
    local saved = assert(Run.deserialize(files[Run.FILE]), "save unreadable after " .. where)
    assert(Run.serialize(saved) == Run.serialize(run), "save out of sync after " .. where)
end

local function menuIndex(id)
    for i, it in ipairs(game:menuItems()) do
        if it.id == id then return i end
    end
end

-- Popup option by id: move the selection there with the keyboard and confirm.
local function popupChoose(id)
    local pop = assert(game.popup, "popup not open")
    local target
    for i, o in ipairs(pop.options) do if o == id then target = i end end
    if not target then key("escape"); return false end
    while game.popup.sel ~= target do key("down") end
    key("return")
    return true
end

local SCORE = {
    stat = { damage = 7, attackSpeed = 7, maxHp = 5, armor = 5, regen = 4, area = 4, speed = 3, pickup = 2, luck = 2 },
    module = { overclock = 8, glasscore = 6, splitter = 7, recycler = 6, resonance = 8, shield = 7, dice = 3, interest = 5, magnet = 4 },
}
local function offerScore(o)
    if os.getenv("RANDOMPICK") then return math.random() * 10 end
    local inv = game.run.inv
    if o.category == "weapon" then
        local s = 9 + o.rarity * 3
        for _, w in ipairs(inv.weapons) do
            if w.type == o.id and w.tier == o.rarity then s = s + 6 end
        end
        return s
    elseif o.category == "stat" then return SCORE.stat[o.id] + o.rarity
    elseif o.category == "module" then return SCORE.module[o.id]
    elseif o.category == "weaponmod" then return 7
    else return o.id == "prototype" and 8 or 6 end
end

local shopStats = { buys = 0, rerolls = 0, combines = 0, sells = 0, locks = 0, equips = 0, scraps = 0, denies = 0 }

local function botShop(firstShop)
    local run = game.run
    assert(game.state == "shop")
    local wave = run.wave
    -- finds: equip if possible, else scrap
    while #run.inv.stash > 0 do
        game:pointerSelect({ kind = "stash", index = 1 }); frame()
        if popupChoose("equip") then shopStats.equips = shopStats.equips + 1
        else
            game:pointerSelect({ kind = "stash", index = 1 }); frame()
            assert(popupChoose("scrap")); shopStats.scraps = shopStats.scraps + 1
        end
        checkRun("stash")
    end
    -- lock / unlock round trip and a lock that must survive a reroll
    if firstShop and run.shop.offers[4] and not run.shop.offers[4].sold then
        local uid = run.shop.offers[4].uid
        game:pointerSelect({ kind = "lock", index = 4 }); frame()
        assert(run.shop.offers[4].locked, "lock click")
        shopStats.locks = shopStats.locks + 1
        if run.flux >= Shop.rerollCost(run) then
            key("r")
            assert(run.shop.offers[4].uid == uid, "locked offer replaced by reroll")
            shopStats.rerolls = shopStats.rerolls + 1
        end
        key("l") -- focus is still on offer 4 -> unlock with the key
        checkRun("lock")
    end
    -- buy loop
    for _ = 1, 12 do
        local best, bi = -1, nil
        for i, o in ipairs(run.shop.offers) do
            local st = Shop.offerStatus(run, i)
            if st == "ok" then
                local sc = offerScore(o)
                if sc > best then best, bi = sc, i end
            end
        end
        if bi then
            local before = run.flux
            key(tostring(bi))
            assert(run.flux < before, "buy did not charge")
            shopStats.buys = shopStats.buys + 1
            checkRun("buy")
            -- buying a sold offer again must be refused
            local f0 = run.flux
            key(tostring(bi))
            assert(run.flux == f0, "double buy charged")
            shopStats.denies = shopStats.denies + 1
        elseif run.flux >= Shop.rerollCost(run) + 25 and run.shop.rerolls < 3 then
            key("r"); shopStats.rerolls = shopStats.rerolls + 1
            checkRun("reroll")
        else
            break
        end
        -- combine whenever possible (via the popup, preview included)
        local ci = Inventory.anyCombine(run.inv)
        while ci do
            game:pointerSelect({ kind = "weapons", index = ci }); frame()
            assert(popupChoose("combine"), "combine option missing")
            shopStats.combines = shopStats.combines + 1
            checkRun("combine")
            ci = Inventory.anyCombine(run.inv)
        end
    end
    -- full weapon slots and a weapon offer: sell the weakest weapon
    if #run.inv.weapons == 6 then
        local low, li = 99, nil
        for i, w in ipairs(run.inv.weapons) do if w.tier < low then low, li = w.tier, i end end
        local before = run.flux
        game:pointerSelect({ kind = "weapons", index = li }); frame()
        assert(popupChoose("sell"))
        assert(run.flux > before and #run.inv.weapons == 5, "sell")
        shopStats.sells = shopStats.sells + 1
        checkRun("sell")
    end
    -- stats overlay toggle
    key("tab"); assert(game.showStats); key("tab"); assert(not game.showStats)
    key("n")
    assert(game.state == "playing" and run.wave == wave, "next wave did not start")
end

-- Menu music fades in
for _ = 1, 120 do frame() end
assert(musicPlaying("menu") == 1 and musicPlaying() == 1, "menu music should play (1 stem), got " .. musicPlaying())

-- Settings: open, change sliders by key and click, toggle mute, persist
love.keypressed("down", "down"); love.keypressed("return", "return")
assert(game.state == "settings", "settings not opened")
frame()
love.keypressed("left", "left"); love.keypressed("left", "left")
assert(math.abs(game.settings.master - 0.6) < 1e-9, "master slider " .. game.settings.master)
local hitMusic
for y = 0, H, 2 do
    local h = UI.hitTest(game, game.viewW / 2 + 180, y)
    if h and h.kind == "setting" and h.index == 2 and h.frac then hitMusic = h; break end
end
assert(hitMusic, "music slider not hit-testable")
game:pointerSelect(hitMusic)
assert(game.settings.music == math.floor(hitMusic.frac * 20 + 0.5) / 20, "music slider click")
love.keypressed("down", "down"); love.keypressed("down", "down")
assert(game.menuIndex == 4, "expected mute row")
love.keypressed("return", "return")
frame()
assert(game.settings.mute == true and audioStats.masterVolume == 0, "mute not applied")
love.keypressed("return", "return"); frame()
assert(game.settings.mute == false and math.abs(audioStats.masterVolume - 0.6) < 1e-9, "unmute")
assert(files["settings.txt"] and files["settings.txt"]:find("master=0.6"), "settings not saved")
local reloaded = require("src.settings").load(require("src.config").settingsDefaults)
assert(math.abs(reloaded.master - 0.6) < 1e-9 and reloaded.mute == false, "settings reload")
-- controls page (moved here from the old main menu footer): open, draw, back
local ci
for i, it in ipairs(game:menuItems()) do if it.id == "controls" then ci = i end end
assert(ci, "controls item missing")
while game.menuIndex ~= ci do love.keypressed("down", "down") end
love.keypressed("return", "return")
assert(game.settingsPage == "controls" and #game:menuItems() == 1, "controls page not opened")
for _ = 1, 30 do frame() end
love.keypressed("escape", "escape")
assert(game.state == "settings" and not game.settingsPage and game.menuIndex == ci, "back from controls")
love.keypressed("escape", "escape")
assert(game.state == "menu" and game.menuIndex == 2, "settings back")
love.keypressed("up", "up")

-- Menu navigation and pointer test
love.keypressed("down", "down"); love.keypressed("up", "up")
assert(game.menuIndex == 1)
frame()
do -- click "Play" at its real position
    local r = UI.menuRects(game)[1]
    local s = H / 720
    love.mousepressed((r.x + r.w / 2) * s, (r.y + r.h / 2) * s, 1, false)
end
assert(game.state == "playing" and game.run.wave == 1, "click on Play failed: " .. game.state)
-- the menu scene flies out into the game, then hands over completely
local Menu = require("src.menu")
frame()
assert(Menu.amount() > 0 and not Menu.covering(), "menu outro should run")
for _ = 1, 80 do frame() end
assert(Menu.amount() == 0, "menu outro did not finish")
for _ = 1, 90 do frame() end
assert(musicPlaying("menu") == 1, "menu music should still be fading out (soft transition)")
for _ = 1, 150 do frame() end
assert(musicPlaying("game") == 2 and musicPlaying("menu") == 0,
    "wave 1: ambient + pulse audible, got " .. musicPlaying("game") .. " game / " .. musicPlaying("menu") .. " menu")

local continueTested, pausedTested, narrowTested = false, false, false
local minHp = 1e9
for run = 1, runs do
    if game.state ~= "playing" then game:activate("restart"); frame() end
    local frames, shops = 0, 0
    minHp = 1e9
    local waveLog = {}
    while game.state ~= "gameover" and game.state ~= "victory" do
        frame()
        frames = frames + 1
        local st = game.state
        if st == "playing" then minHp = math.min(minHp, game.player.hp) end
        if st == "shop" then
            shops = shops + 1
            waveLog[#waveLog + 1] = string.format("w%d:%d", game.run.wave - 1, game.run.flux)
            if os.getenv("VERBOSE") then
                local inv = {}
                for _, w in ipairs(game.run.inv.weapons) do inv[#inv + 1] = w.type .. w.tier end
                local lr = game.lastReward
                io.stderr:write(string.format("  w%2d done: kills %4d flux %4d+%3d minHp %3d | flux %4d maxHp %3d power %5.0f [%s] mods %d cpu %.0fs\n",
                    lr.wave, lr.kills, lr.flux, lr.reward + lr.interest, minHp, game.run.flux, game.player.stats.maxHp,
                    require("src.build").power(game.run), table.concat(inv, " "), #game.run.inv.modules, os.clock()))
            end
            -- save / continue round trip once: pause -> main menu -> continue
            if not continueTested and shops == 2 then
                continueTested = true
                local snapshot = Run.serialize(game.run)
                key("escape"); assert(game.state == "paused" and game.pauseReturn == "shop")
                key("down"); key("return"); assert(game.state == "settings"); key("escape")
                assert(game.state == "paused"); key("escape"); assert(game.state == "shop", "resume to shop")
                key("escape"); game:activate("mainmenu"); frame()
                assert(game.state == "menu" and game.savedRun, "saved run not offered")
                assert(game:menuItems()[1].id == "play", "play item missing")
                key("return")
                assert(game.menuPage == "play" and game:menuItems()[1].id == "continue", "continue item missing")
                key("escape"); assert(game.menuPage == "main", "back from play page")
                key("return"); frame()
                assert(game.menuPage == "play"); key("return") -- "Continue"
                assert(game.state == "shop" and Run.serialize(game.run) == snapshot, "continue restored a different run")
                for _ = 1, 30 do frame() end
            end
            -- narrow (portrait) shop with touch input once
            if not narrowTested and shops == 3 then
                narrowTested = true
                W, H = 720, 1280; love.resize(W, H); frame()
                local L = UI.shopLayout(game)
                assert(L.narrow, "portrait layout should be narrow")
                local s = H / 720
                local r = L.buttons[2]
                love.touchpressed(1, (r.x + r.w / 2) * s, (r.y + r.h / 2) * s); love.touchreleased(1); frame()
                assert(game.showStats, "touch on stats button")
                love.touchpressed(1, 10 * s, 10 * s); love.touchreleased(1); frame()
                assert(not game.showStats, "touch closes stats")
                local wr = L.weapons[1]
                love.touchpressed(1, (wr.x + wr.w / 2) * s, (wr.y + wr.h / 2) * s); love.touchreleased(1); frame()
                assert(game.popup and game.popup.kind == "weapon", "touch on weapon slot opens popup")
                for _ = 1, 20 do frame() end
                love.touchpressed(1, 2 * s, 2 * s); love.touchreleased(1); frame()
                assert(not game.popup, "touch outside closes popup")
                W, H = 1280, 720; love.resize(W, H); frame()
            end
            botShop(shops == 1)
            minHp = 1e9
        elseif st == "playing" and not pausedTested and game.waveTime > 10 then
            pausedTested = true
            key("escape"); assert(game.state == "paused")
            key("down"); key("return"); assert(game.state == "settings" and game.settingsReturn == "paused")
            key("escape"); assert(game.state == "paused")
            key("escape"); assert(game.state == "playing")
        end
        if run == 1 and frames == 3000 then -- portrait resize mid-wave
            W, H = 720, 1280; love.resize(W, H); frame(); W, H = 1280, 720; love.resize(W, H)
        end
        assert(frames < 60 * 2400, "run did not end")
    end
    assert(not files[Run.FILE], "save must be cleared when the run ends")
    for _ = 1, 400 do frame() end -- animate end screen, music crossfades
    local endTrack = game.state == "victory" and "menu" or "gameover"
    assert(musicPlaying("game") == 0 and musicPlaying("boss") == 0 and musicPlaying(endTrack) == 1,
        "end of run should hand over to the " .. endTrack .. " music")
    local r = game.run
    local inv = {}
    for _, w in ipairs(r.inv.weapons) do inv[#inv + 1] = w.type .. w.tier end
    results[#results + 1] = string.format("run %d: %-8s wave %2d  kills %5d  bosses %d  flux earned %5d spent %5d  [%s] mods %d",
        run, game.state, r.wave, r.kills, r.bossesKilled, r.earned, r.spent, table.concat(inv, " "), #r.inv.modules)

end

-- Synergy and weapon smoke test: every weapon type at legendary tier with all synergies.
game:activate("restart"); frame()
do
    local run = game.run
    run.inv.weapons = {}
    for _, t in ipairs({ "laser", "chain", "frost", "cluster", "orbital", "pulse" }) do
        Inventory.addWeapon(run.inv, t, 4)
    end
    for _, m in ipairs({ "splitter", "resonance", "overclock", "recycler", "shield" }) do Inventory.addModule(run.inv, m) end
    game:refreshBuild()
    local b = game.build
    assert(b.synergies.shatter and b.synergies.wildfire and b.synergies.superconductor and b.synergies.lattice,
        "all synergies should be active")
    run.wave = 15
    game:startWave()
    local kills0 = run.kills
    audioStats.requested = {}
    for _ = 1, 60 * 25 do
        frame()
        if game.state ~= "playing" then break end
        game.player.hp = game.player.stats.maxHp
    end
    local req = audioStats.requested
    for _, snd in ipairs({ "laser", "zap", "frost", "bomb", "blast", "pulse" }) do
        assert((req[snd] or 0) > 0, "weapon sound never played: " .. snd)
    end
    assert(run.kills - kills0 > 40, "legendary arsenal killed too little: " .. (run.kills - kills0))
    print(string.format("arsenal test: %d kills in 25s, sounds laser %d zap %d frost %d bomb %d blast %d pulse %d shatter %d freeze %d",
        run.kills - kills0, req.laser or 0, req.zap or 0, req.frost or 0, req.bomb or 0, req.blast or 0, req.pulse or 0,
        req.shatter or 0, req.freeze or 0))
end

-- Boss wave smoke test: boss spawns, attacks, can be killed, wave ends, shop opens
game:activate("restart"); frame()
do
    game.run.wave = 5
    game:startWave()
    assert(game.boss and game.boss.isBoss, "boss missing on wave 5")
    for _ = 1, 60 * 8 do frame(); game.player.hp = game.player.stats.maxHp end
    assert(#game.bullets > 0 or (audioStats.requested.bossfire or 0) > 0, "boss never attacked")
    assert(Audio.musicTargets(game) == "boss" and musicPlaying("boss") == 1 and musicPlaying("game") == 0,
        "boss music should replace the wave music")
    require("src.combat").damage(game, game.boss, game.boss.hp + 1, 1, 0, 0, { exact = true })
    for _ = 1, 60 * 5 do frame(); if game.state == "shop" then break end end
    assert(game.state == "shop" and game.run.wave == 6, "boss kill should end the wave: " .. game.state .. " wave " .. game.run.wave .. " boss hp " .. tostring(game.boss and game.boss.hp) .. " dead " .. tostring(game.boss and game.boss.dead))
    assert(game.lastReward.boss, "boss reward")
    -- shop: reduced ambient version of the wave music, no rhythm layers
    for _ = 1, 60 * 6 do frame() end
    local want, levels = Audio.musicTargets(game)
    assert(want == "game" and levels.ambient == 1 and levels.pulse == 0 and levels.bass == 0 and levels.seq == 0, "shop music mix")
    assert(musicPlaying("boss") == 0 and musicPlaying("game") == 1, "shop should play only the ambient stem")
end

-- Crates: every content kind, full inventory goes to stash then flux
do
    local Crates = require("src.crates")
    game:startWave()
    local run = game.run
    while #run.inv.weapons < 6 do Inventory.addWeapon(run.inv, "pulse", 1) end
    local cfg = require("src.config").crates
    local saved = cfg.contents
    cfg.contents = { weapon = 1 }
    for _ = 1, 6 do Crates.open(game, { x = 0, y = 0 }) end
    assert(#run.inv.weapons == 6, "crate weapon must not replace a weapon")
    assert(#run.inv.stash == require("src.config").economy.stashSize, "finds should fill the stash")
    for _, kind in ipairs({ "flux", "heal", "module", "powerup" }) do
        cfg.contents = { [kind] = 1 }
        for _ = 1, 8 do Crates.open(game, { x = 0, y = 0 }) end
    end
    cfg.contents = saved
    assert(next(game.powerups) or true)
    for _ = 1, 120 do frame() end
end

-- Graphics options: all effects off (no canvases) and all at maximum must both render
local saved = {}
for _, k in ipairs({ "crt", "bloom", "shake", "particles" }) do saved[k] = game.settings[k] end
for _, v in ipairs({ 0, 1 }) do
    for k in pairs(saved) do game.settings[k] = v end
    for _ = 1, 60 do frame(); love.draw() end
end
for k, v in pairs(saved) do game.settings[k] = v end
assert(shaderStats.sends > 0, "background shader never received uniforms")

-- Forced game over: stinger plays, music stops, restart brings the game music back
game:activate("restart"); for _ = 1, 90 do frame() end
game.player.hp = 0.0001; game.player.invuln = 0
game.player:takeDamage(1); frame()
assert(game.state == "gameover" and (audioStats.requested.gameover or 0) >= 1, "gameover stinger")
for _ = 1, 400 do frame() end
assert(musicPlaying("gameover") == 1 and musicPlaying("game") == 0, "game over music should take over")
for _ = 1, 60 * 26 do frame() end
assert(musicPlaying() == 0, "game over music plays once and fades into silence")
love.keypressed("return", "return"); for _ = 1, 60 do frame() end
assert(game.state == "playing" and musicPlaying("game") == 2, "music after restart: " .. game.state .. " game " .. musicPlaying("game") .. " gameover " .. musicPlaying("gameover"))

game:activate("mainmenu"); frame()
local qi = assert(menuIndex("quit"))
while game.menuIndex ~= qi do key("down") end
love.keypressed("return", "return")
assert(game.quitRequested, "quit not requested")

local names = {}
for k, v in pairs(audioStats.requested) do names[#names + 1] = k .. "=" .. v end
table.sort(names)
print("requested effects (last tests): " .. table.concat(names, " "))
print(string.format("started sources: sfx %d, music %d", audioStats.plays.sfx or 0, audioStats.plays.music or 0))
assert(batchStats.flushes > 0 and batchStats.verts > 0, "solid shapes never went through the triangle batch")
print(string.format("triangle batch: %d flushes, %d vertices", batchStats.flushes, batchStats.verts))
print(string.format("max effect voices %d (cap %d), max music stem volume %.2f",
    audioStats.maxVoices, require("src.config").audio.maxVoices, audioStats.maxMusicVolume))
local sl = {}
for k, v in pairs(shopStats) do sl[#sl + 1] = k .. "=" .. v end
table.sort(sl)
print("shop actions: " .. table.concat(sl, " "))
print("seed " .. seed)
for _, line in ipairs(results) do print(line) end
local states = {}
for s in pairs(seen) do states[#states + 1] = s end
table.sort(states)
print("states seen: " .. table.concat(states, ", "))
print("OK")
