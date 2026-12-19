-- Headless smoke test: runs the real game with a stubbed LÖVE API and a bot.
-- Usage (from the project root): luajit tools/headless_test.lua [runs] [seed]
-- Checks: no runtime errors, valid draw arguments, all states reachable.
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
               setFilter = function() end }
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
    return { isCanvas = true, getDimensions = function() return w, h end }
end
local graphics = setmetatable({
    getDimensions = function() return W, H end,
    newFont = function(size) num(size, "font size"); return font end,
    newImageFont = function(img, glyphs, spacing)
        assert(img.isImageData and type(glyphs) == "string", "newImageFont args"); return font
    end,
    newShader = newShader,
    newCanvas = newCanvas,
    newImage = function(d) assert(d.isImageData); return { isImage = true } end,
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
    setBlendMode = function(m) assert(m == "add" or m == "alpha", m) end,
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
local function newSource(data)
    local src = { data = data, playing = false, volume = 1, pitch = 1, looping = false, started = 0 }
    function src:play()
        self.playing, self.started = true, clock
        local key = self.looping and "music" or "sfx"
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
    window = { getFullscreen = function() return false end, setFullscreen = function() end },
    event = { quit = function() end },
    image = { newImageData = function(w, h)
        num(w, "imagedata w"); num(h, "imagedata h")
        return { isImageData = true, setPixel = function(_, x, y, r, g, b, a)
            assert(x >= 0 and x < w and y >= 0 and y < h, "setPixel out of range " .. x .. "," .. y)
            checkNums("setPixel", r, g, b, a)
        end }
    end },
    mouse = { isDown = function() return false end },
    sound = { newSoundData = newSoundData },
    audio = {
        newSource = newSource,
        play = function(list) for _, src in ipairs(list) do src:play() end end,
        setVolume = function(v) num(v, "master"); audioStats.masterVolume = v end,
    },
    filesystem = {
        getInfo = function(f) return files[f] and {} or nil end,
        write = function(f, data) files[f] = data; return true end,
        lines = function(f) return files[f]:gmatch("[^\n]+") end,
    },
}

local runs, seed = tonumber(arg[1]) or 5, tonumber(arg[2]) or os.time()
math.randomseed(seed)

local t0 = os.clock()
require("main")
love.load()
print(string.format("load incl. inline music render: %.1fs cpu", os.clock() - t0))
local Audio = require("src.audio.manager")
assert(Audio.isMusicReady(), "music not ready after inline render")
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

-- Bot: flee from close enemies, otherwise collect gems, otherwise drift.
Input.getMove = function()
    local p = game.player
    local fx, fy, danger = 0, 0, false
    for _, e in ipairs(game.enemies) do
        local dx, dy = p.x - e.x, p.y - e.y
        local d2 = dx * dx + dy * dy + 1
        if d2 < 140 * 140 then
            danger = true
            fx, fy = fx + dx / d2 * 1000, fy + dy / d2 * 1000
        end
    end
    if not danger then
        local best, gx, gy = math.huge, 0, 0
        for _, g in ipairs(game.gems) do
            local dx, dy = g.x - p.x, g.y - p.y
            local d2 = dx * dx + dy * dy
            if d2 < best then best, gx, gy = d2, dx, dy end
        end
        if best < 400 * 400 then fx, fy = gx, gy else fx, fy = math.cos(clock * 0.3), math.sin(clock * 0.3) end
    end
    local len = math.sqrt(fx * fx + fy * fy)
    if len > 0 then fx, fy = fx / len, fy / len end
    return fx, fy
end

local seen, results = {}, {}
local dt = 1 / 60
local musicSources = {}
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
local function musicPlaying()
    local n = 0
    for _, src in ipairs(liveSources) do
        if src.looping and src:isPlaying() and src.volume > 0 then n = n + 1 end
    end
    return n
end

-- Menu music fades in
for _ = 1, 120 do frame() end
assert(musicPlaying() == 1, "menu music should play (1 stem), got " .. musicPlaying())

-- Settings: open, change sliders by key and click, toggle mute, persist
love.keypressed("down", "down"); love.keypressed("return", "return")
assert(game.state == "settings", "settings not opened")
frame()
love.keypressed("left", "left"); love.keypressed("left", "left")
assert(math.abs(game.settings.master - 0.6) < 1e-9, "master slider " .. game.settings.master)
local UIm = require("src.ui")
local hitMusic
for y = 0, H, 2 do
    local h = UIm.hitTest(game, game.viewW / 2 + 180, y)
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
love.keypressed("escape", "escape")
assert(game.state == "menu" and game.menuIndex == 2, "settings back")
love.keypressed("up", "up")

-- Menu navigation and pointer test
love.keypressed("down", "down"); love.keypressed("up", "up")
assert(game.menuIndex == 1)
frame()
love.mousepressed(W / 2, H * 0.52 + 26, 1, false) -- click "Spielen"
assert(game.state == "playing", "click on Spielen failed: " .. game.state)

for run = 1, runs do
    if game.state ~= "playing" then game:activate("restart") end
    local frames, paused = 0, false
    while game.state ~= "gameover" and game.state ~= "victory" do
        frame()
        frames = frames + 1
        if os.getenv("VERBOSE") and frames % 3600 == 0 then
            io.stderr:write(string.format("  t=%4.0fs lvl %2d enemies %3d particles %3d hp %3d cpu %.1fs\n", game.time, game.player.level, #game.enemies, #require("src.fx").particles, game.player.hp, os.clock()))
        end
        if game.state == "levelup" then
            local prio = { multishot = 6, firerate = 5, damage = 4, maxhp = 3, range = 2, speed = 1 }
            local pick, best = 1, -1
            for i, u in ipairs(game.choices) do
                local score = os.getenv("RANDOMPICK") and math.random() or prio[u.id]
                if score > best then pick, best = i, score end
            end
            love.keypressed(tostring(pick), tostring(pick))
        elseif not paused and game.time > 30 then
            paused = true
            love.keypressed("escape", "escape"); frame()
            assert(game.state == "paused")
            love.keypressed("down", "down"); love.keypressed("return", "return"); frame()
            assert(game.state == "settings" and game.settingsReturn == "paused")
            love.keypressed("escape", "escape"); frame()
            assert(game.state == "paused")
            love.keypressed("escape", "escape")
            assert(game.state == "playing")
        end
        if run == 1 and frames == 3000 then -- portrait resize mid-game
            W, H = 720, 1280; love.resize(W, H); frame(); W, H = 1280, 720; love.resize(W, H)
        end
        assert(frames < 60 * 700, "run did not end")
    end
    for _ = 1, 150 do frame() end -- animate end screen, music fades out
    assert(musicPlaying() == 0, "music should stop after the run ends")
    local p = game.player
    results[#results + 1] = string.format("run %d: %-8s time %6.1fs  level %2d  kills %5d  dmg %.1f cd %.3f n %d",
        run, game.state, game.time, p.level, game.kills, p.stats.damage, p.stats.cooldown, p.stats.projectileCount)
end

-- Graphics options: all effects off (no canvases) and all at maximum must both render
local saved = {}
for _, k in ipairs({ "crt", "bloom", "shake", "particles" }) do saved[k] = game.settings[k] end
game:activate("restart")
for _, v in ipairs({ 0, 1 }) do
    for k in pairs(saved) do game.settings[k] = v end
    for _ = 1, 60 do frame(); love.draw() end
end
for k, v in pairs(saved) do game.settings[k] = v end
assert(shaderStats.sends > 0, "shaders never received uniforms")

-- Forced game over: stinger plays, music stops, restart brings the game music back
game:activate("restart"); for _ = 1, 90 do frame() end
assert(musicPlaying() == 2, "early game: base + drive audible, got " .. musicPlaying())
game.player.hp = 0.0001; game.player.invuln = 0
game.player:takeDamage(1); frame()
assert(game.state == "gameover" and (audioStats.requested.gameover or 0) >= 1, "gameover stinger")
for _ = 1, 150 do frame() end
assert(musicPlaying() == 0, "music should stop after game over")
love.keypressed("return", "return"); for _ = 1, 60 do frame() end
assert(game.state == "playing" and musicPlaying() == 2, "music after restart")

-- Level-up with a narrow screen and touch selection
game:activate("restart"); W, H = 720, 1280; love.resize(W, H)
game.player.xp = 1000; frame()
assert(game.state == "levelup")
local before = game.pendingLevels
local r = { UI.hitTest(game, game.viewW / 2, game.viewH / 2 + 40) }
love.touchpressed(1, (game.viewW / 2) * (H / 720), (game.viewH / 2 + 40) * (H / 720))
assert(game.pendingLevels == before - 1, "touch on card failed")
W, H = 1280, 720; love.resize(W, H)

game:activate("mainmenu"); frame(); love.keypressed("down", "down"); love.keypressed("down", "down")
love.keypressed("return", "return")
assert(game.quitRequested, "quit not requested")

local names = {}
for k, v in pairs(audioStats.requested) do names[#names + 1] = k .. "=" .. v end
table.sort(names)
print("requested effects: " .. table.concat(names, " "))
print(string.format("started sources: sfx %d, music %d", audioStats.plays.sfx or 0, audioStats.plays.music or 0))
print(string.format("max effect voices %d (cap %d), max music stem volume %.2f",
    audioStats.maxVoices, require("src.config").audio.maxVoices, audioStats.maxMusicVolume))
print("seed " .. seed)
for _, line in ipairs(results) do print(line) end
local states = {}
for s in pairs(seen) do states[#states + 1] = s end
table.sort(states)
print("states seen: " .. table.concat(states, ", "))
print("OK")
