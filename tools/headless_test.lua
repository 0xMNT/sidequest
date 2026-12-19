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

local font = { getHeight = function() return 20 end, getWidth = function(_, s) return #s * 10 end }
local graphics = setmetatable({
    getDimensions = function() return W, H end,
    newFont = function(size) num(size, "font size"); return font end,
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
graphics.push = function() pushDepth = pushDepth + 1 end
graphics.pop = function() pushDepth = pushDepth - 1; assert(pushDepth >= 0, "unbalanced pop") end

local clock = 0
love = {
    graphics = graphics,
    math = { random = math.random },
    timer = { getTime = function() return clock end },
    keyboard = { isDown = function() return false end, isScancodeDown = function() return false end },
    joystick = { getJoysticks = function() return {} end },
    system = { getOS = function() return "Linux" end },
    window = { getFullscreen = function() return false end, setFullscreen = function() end },
    event = { quit = function() end },
}

local runs, seed = tonumber(arg[1]) or 5, tonumber(arg[2]) or os.time()
math.randomseed(seed)

require("main")
love.load()
local Game = require("src.game")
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
local function frame()
    clock = clock + dt
    love.update(dt)
    if not os.getenv("NODRAW") or clock % 1 < dt then love.draw() end
    assert(pushDepth == 0, "push/pop imbalance")
    seen[game.state] = true
end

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
            io.stderr:write(string.format("  t=%4.0fs lvl %2d enemies %3d particles %3d hp %3d cpu %.1fs\n", game.time, game.player.level, #game.enemies, #game.particles, game.player.hp, os.clock()))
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
            love.keypressed("escape", "escape")
            assert(game.state == "playing")
        end
        if run == 1 and frames == 3000 then -- portrait resize mid-game
            W, H = 720, 1280; love.resize(W, H); frame(); W, H = 1280, 720; love.resize(W, H)
        end
        assert(frames < 60 * 700, "run did not end")
    end
    for _ = 1, 30 do frame() end -- animate end screen
    local p = game.player
    results[#results + 1] = string.format("run %d: %-8s time %6.1fs  level %2d  kills %5d  dmg %.1f cd %.3f n %d",
        run, game.state, game.time, p.level, game.kills, p.stats.damage, p.stats.cooldown, p.stats.projectileCount)
end

-- Level-up with a narrow screen and touch selection
game:activate("restart"); W, H = 720, 1280; love.resize(W, H)
game.player.xp = 1000; frame()
assert(game.state == "levelup")
local before = game.pendingLevels
local r = { UI.hitTest(game, game.viewW / 2, game.viewH / 2 + 40) }
love.touchpressed(1, (game.viewW / 2) * (H / 720), (game.viewH / 2 + 40) * (H / 720))
assert(game.pendingLevels == before - 1, "touch on card failed")
W, H = 1280, 720; love.resize(W, H)

game:activate("mainmenu"); frame(); love.keypressed("down", "down"); love.keypressed("return", "return")
assert(game.quitRequested, "quit not requested")

print("seed " .. seed)
for _, line in ipairs(results) do print(line) end
local states = {}
for s in pairs(seen) do states[#states + 1] = s end
table.sort(states)
print("states seen: " .. table.concat(states, ", "))
print("OK")
