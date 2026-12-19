-- World rendering (camera space). Reads game state, never changes it.
local config = require("src.config")
local Shapes = require("src.shapes")
local UI = require("src.ui")

local lg = love.graphics
local floor, cos, sin, min, max = math.floor, math.cos, math.sin, math.min, math.max
local random = love.math.random
local colors = config.colors

local Render = {}

local GRID = 64

local function drawGrid(game)
    local w, h = game.viewW, game.viewH
    local left, top = game.camX - w / 2 - GRID, game.camY - h / 2 - GRID
    local right, bottom = left + w + GRID * 2, top + h + GRID * 2
    local x0, y0 = floor(left / GRID) * GRID, floor(top / GRID) * GRID

    lg.setLineWidth(1)
    for x = x0, right, GRID do
        lg.setColor(floor(x / GRID) % 4 == 0 and colors.gridMajor or colors.grid)
        lg.line(x, top, x, bottom)
    end
    for y = y0, bottom, GRID do
        lg.setColor(floor(y / GRID) % 4 == 0 and colors.gridMajor or colors.grid)
        lg.line(left, y, right, y)
    end
end

local function drawGems(game)
    for _, g in ipairs(game.gems) do
        local r = 5 + sin(g.phase) * 0.8
        Shapes.neon("diamond", g.x, g.y, r, 0, colors.xp, 0.9, 1.5)
    end
end

local WHITE = { 1, 1, 1 }

local function drawEnemies(game)
    for _, e in ipairs(game.enemies) do
        local color = e.flash > 0 and WHITE or e.def.color
        Shapes.neon(e.def.shape, e.x, e.y, e.radius, e.rot, color)
        -- HP bar for damaged tough enemies
        if e.hp < e.maxHp and e.maxHp >= 60 then
            local w = e.radius * 2
            lg.setColor(0, 0, 0, 0.5)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 10, w, 3)
            lg.setColor(e.def.color)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 10, w * max(0, e.hp / e.maxHp), 3)
        end
    end
end

local function drawProjectiles(game)
    local c = colors.projectile
    lg.setBlendMode("add")
    for _, pr in ipairs(game.projectiles) do
        local tx, ty = pr.x - pr.vx * 0.03, pr.y - pr.vy * 0.03
        lg.setColor(c[1], c[2], c[3], 0.15)
        lg.circle("fill", pr.x, pr.y, pr.radius * 3)
        lg.setColor(c[1], c[2], c[3], 0.5)
        lg.setLineWidth(pr.radius * 1.2)
        lg.line(tx, ty, pr.x, pr.y)
        lg.setColor(1, 1, 1, 1)
        lg.circle("fill", pr.x, pr.y, pr.radius * 0.8)
    end
    lg.setBlendMode("alpha")
end

local function drawPlayer(game)
    local p = game.player
    if p.hp <= 0 then return end

    -- faint attack range indicator
    local c = colors.player
    lg.setColor(c[1], c[2], c[3], 0.05)
    lg.setLineWidth(1)
    lg.circle("line", p.x, p.y, p.stats.range, 64)

    local alpha = 1
    if p.invuln > 0 and floor(p.invuln * 20) % 2 == 0 then alpha = 0.35 end
    local color = p.hurtFlash > 0 and colors.hp or colors.player
    Shapes.neonShip(p.x, p.y, p.radius, p.angle, color, alpha)
end

local function drawParticles(game)
    lg.setBlendMode("add")
    for _, p in ipairs(game.particles) do
        local k = p.life / p.maxLife
        local c = p.color
        if p.kind == "ring" then
            local r = p.radius * (1 - k * k)
            lg.setColor(c[1], c[2], c[3], k * 0.8)
            lg.setLineWidth(2 + 3 * k)
            lg.circle("line", p.x, p.y, max(1, r), 48)
        else
            lg.setColor(c[1], c[2], c[3], k)
            lg.setLineWidth(p.size)
            lg.line(p.x, p.y, p.x - p.vx * 0.04, p.y - p.vy * 0.04)
        end
    end
    lg.setBlendMode("alpha")
end

local function drawTexts(game)
    for _, t in ipairs(game.texts) do
        local k = t.life / t.maxLife
        local c = t.color
        lg.setColor(c[1], c[2], c[3], min(1, k * 2.5))
        UI.text("small", t.text, t.x - 50, t.y, "center", 100)
    end
end

function Render.draw(game)
    local bg = colors.background
    lg.clear(bg[1], bg[2], bg[3], 1)

    local sx, sy = 0, 0
    if game.shake > 0 then
        sx, sy = (random() * 2 - 1) * game.shake, (random() * 2 - 1) * game.shake
    end

    lg.push()
    lg.translate(game.viewW / 2 - game.camX + sx, game.viewH / 2 - game.camY + sy)
    drawGrid(game)
    if game.state ~= "menu" then
        drawGems(game)
        drawEnemies(game)
        drawProjectiles(game)
        drawPlayer(game)
        drawParticles(game)
        drawTexts(game)
    end
    lg.pop()
end

return Render
