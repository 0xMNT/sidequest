-- World rendering (camera space). Reads game and FX state, never changes them.
-- Draws grouped by blend mode (all additive glows, then all solid shapes), so
-- LÖVE's automatic batching stays effective with hundreds of enemies.
local config = require("src.config")
local Shapes = require("src.shapes")
local UI = require("src.ui")
local Tween = require("src.tween")

local lg = love.graphics
local floor, cos, sin, min, max, sqrt, pi = math.floor, math.cos, math.sin, math.min, math.max, math.sqrt, math.pi
local colors = config.colors

local Render = {}

local WHITE = { 1, 1, 1 }
local born = setmetatable({}, { __mode = "k" }) -- enemy -> first time seen (spawn-in animation)

---------------------------------------------------------------- parallax dust

local TILE = 2400
local layers = {}
do
    local rng = love.math.newRandomGenerator(7)
    for l, spec in ipairs({ { f = 0.15, n = 70, s = 1.2, a = 0.25 }, { f = 0.35, n = 50, s = 1.8, a = 0.35 },
                            { f = 0.6, n = 30, s = 2.4, a = 0.45 } }) do
        local stars = {}
        for i = 1, spec.n do
            stars[i] = { x = rng:random() * TILE, y = rng:random() * TILE, tw = rng:random() * 6.28 }
        end
        layers[l] = { f = spec.f, s = spec.s, a = spec.a, stars = stars }
    end
end

local function drawDust(game, fx, settings)
    local amount = settings.particles
    if amount <= 0 then return end
    local w, h = game.viewW, game.viewH
    lg.setBlendMode("add")
    for _, layer in ipairs(layers) do
        local ox, oy = -game.camX * layer.f, -game.camY * layer.f
        local count = floor(#layer.stars * amount)
        for i = 1, count do
            local st = layer.stars[i]
            local x = (st.x + ox) % TILE - (TILE - w) / 2
            local y = (st.y + oy) % TILE - (TILE - h) / 2
            if x > -4 and x < w + 4 and y > -4 and y < h + 4 then
                local tw = 0.6 + 0.4 * sin(fx.time * 1.7 + st.tw)
                lg.setColor(0.6, 0.75, 1, layer.a * tw)
                lg.rectangle("fill", x, y, layer.s, layer.s)
            end
        end
    end
    lg.setBlendMode("alpha")
end

---------------------------------------------------------------- world layers

local function drawGems(game, fx)
    local c = colors.xp
    local p = game.player
    lg.setBlendMode("add")
    for _, g in ipairs(game.gems) do
        local y = g.y + sin(g.phase) * 2
        lg.setColor(c[1], c[2], c[3], 0.12)
        lg.circle("fill", g.x, y, 11, 10)
        if g.magnet then
            local dx, dy = p.x - g.x, p.y - g.y
            local d = sqrt(dx * dx + dy * dy) + 0.01
            lg.setColor(c[1], c[2], c[3], 0.35)
            lg.setLineWidth(2)
            lg.line(g.x, y, g.x - dx / d * 14, y - dy / d * 14)
        end
    end
    lg.setBlendMode("alpha")
    for _, g in ipairs(game.gems) do
        local y = g.y + sin(g.phase) * 2
        local r = 5.5 + sin(g.phase * 1.3) * 0.6
        lg.setColor(c[1] * 0.2, c[2] * 0.2, c[3] * 0.2, 0.9)
        Shapes.draw("fill", "diamond", g.x, y, r, 0)
        lg.setColor(c)
        lg.setLineWidth(1.8)
        Shapes.draw("line", "diamond", g.x, y, r, 0)
    end
end

local function enemyScale(e, t)
    local b = born[e]
    if not b then
        b = t
        born[e] = t
    end
    local k = min(1, (t - b) / 0.28)
    local s = k < 1 and max(0.05, Tween.outBack(k)) or 1
    if e.flash > 0 then s = s * 1.16 end
    return s
end

local function drawEnemies(game, fx, settings)
    local t = fx.time
    local enemies = game.enemies
    local richGlow = settings.bloom < 0.3 -- without bloom, fake the glow with an extra halo

    lg.setBlendMode("add")
    for _, e in ipairs(enemies) do
        local c = e.flash > 0 and WHITE or e.def.color
        local r = e.radius * enemyScale(e, t)
        if richGlow then
            lg.setColor(c[1], c[2], c[3], 0.06)
            Shapes.draw("fill", e.def.shape, e.x, e.y, r * 2.0, e.rot)
        end
        lg.setColor(c[1], c[2], c[3], 0.11)
        Shapes.draw("fill", e.def.shape, e.x, e.y, r * 1.45, e.rot)
    end

    lg.setBlendMode("alpha")
    for _, e in ipairs(enemies) do
        local def = e.def
        local c = e.flash > 0 and WHITE or def.color
        local r = e.radius * enemyScale(e, t)
        lg.setColor(c[1] * 0.16, c[2] * 0.16, c[3] * 0.2, 0.92)
        Shapes.draw("fill", def.shape, e.x, e.y, r, e.rot)
        lg.setColor(c)
        lg.setLineWidth(2.4)
        Shapes.draw("line", def.shape, e.x, e.y, r, e.rot)
        -- inner detail gives each type a readable silhouette
        lg.setLineWidth(1.5)
        lg.setColor(c[1], c[2], c[3], 0.55)
        if def.shape == "hexagon" then
            Shapes.draw("line", "hexagon", e.x, e.y, r * 0.5, -e.rot * 1.5)
        elseif def.shape == "circle" then
            lg.circle("line", e.x, e.y, r * 0.42, 10)
        else
            lg.circle("fill", e.x + cos(e.rot) * r * 0.2, e.y + sin(e.rot) * r * 0.2, 2.2, 6)
        end
        if e.hp < e.maxHp and e.maxHp >= 60 then
            local w = e.radius * 2
            lg.setColor(0, 0, 0, 0.6)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 11, w, 3)
            lg.setColor(def.color)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 11, w * max(0, e.hp / e.maxHp), 3)
        end
    end
end

local function drawProjectiles(game)
    local c = colors.projectile
    lg.setBlendMode("add")
    for _, pr in ipairs(game.projectiles) do
        local r = pr.radius
        -- tapered trail: three segments, wide/faint to thin/bright
        for k = 3, 1, -1 do
            local len = 0.018 * k
            lg.setColor(c[1], c[2], c[3], 0.5 / k)
            lg.setLineWidth(r * (0.6 + k * 0.45))
            lg.line(pr.x - pr.vx * len, pr.y - pr.vy * len, pr.x, pr.y)
        end
        lg.setColor(c[1], c[2], c[3], 0.18)
        lg.circle("fill", pr.x, pr.y, r * 3, 10)
        lg.setColor(1, 1, 1, 1)
        lg.circle("fill", pr.x, pr.y, r * 0.85, 8)
    end
    lg.setBlendMode("alpha")
end

local function drawPlayer(game, fx)
    local p = game.player
    if p.hp <= 0 then return end
    local c = colors.player

    -- slowly rotating dashed range ring
    lg.setColor(c[1], c[2], c[3], 0.07)
    lg.setLineWidth(1.5)
    local segs, rr = 48, p.stats.range
    local off = fx.time * 0.15
    for i = 0, segs - 1, 2 do
        local a1, a2 = off + i / segs * pi * 2, off + (i + 1) / segs * pi * 2
        lg.line(p.x + cos(a1) * rr, p.y + sin(a1) * rr, p.x + cos(a2) * rr, p.y + sin(a2) * rr)
    end

    -- afterimages while moving
    lg.setBlendMode("add")
    for i, tr in ipairs(fx.trail) do
        if i > 1 and tr.speed > 40 then
            local a = (1 - i / (#fx.trail + 1)) * 0.25 * min(1, tr.speed / 200)
            lg.setColor(c[1], c[2], c[3], a)
            lg.setLineWidth(2)
            lg.polygon("line", Shapes.shipVerts(tr.x, tr.y, p.radius * (1 - i * 0.04), tr.angle))
        end
    end
    lg.setBlendMode("alpha")

    local alpha = 1
    if p.invuln > 0 and floor(p.invuln * 20) % 2 == 0 then alpha = 0.35 end
    local color = p.hurtFlash > 0 and colors.hp or c
    Shapes.neonShip(p.x, p.y, p.radius, p.angle, color, alpha)
end

local function drawParticles(fx)
    lg.setBlendMode("add")
    for _, p in ipairs(fx.particles) do
        local k = p.life / p.maxLife
        local c = p.color
        local kind = p.kind
        if kind == "spark" then
            lg.setColor(c[1], c[2], c[3], k)
            lg.setLineWidth(p.size)
            lg.line(p.x, p.y, p.x - p.vx * 0.035, p.y - p.vy * 0.035)
        elseif kind == "shard" then
            local hx, hy = cos(p.angle) * p.len * 0.5, sin(p.angle) * p.len * 0.5
            lg.setColor(c[1], c[2], c[3], min(1, k * 1.6))
            lg.setLineWidth(2.5)
            lg.line(p.x - hx, p.y - hy, p.x + hx, p.y + hy)
        elseif kind == "ring" then
            local r = p.radius * Tween.outCubic(1 - k)
            lg.setColor(c[1], c[2], c[3], k * 0.85)
            lg.setLineWidth(p.width * k + 0.5)
            lg.circle("line", p.x, p.y, max(1, r), 40)
        else -- glow
            lg.setColor(c[1], c[2], c[3], k * k * 0.4)
            lg.circle("fill", p.x, p.y, p.radius * (1.2 - k * 0.4), 20)
        end
    end
    lg.setBlendMode("alpha")
end

local function drawTexts(fx)
    for _, t in ipairs(fx.texts) do
        local size, c = fx.textStyle(t)
        local k = t.life / t.maxLife
        local s = size * (1 + t.pop * 0.7)
        lg.setColor(0, 0, 0, min(1, k * 3) * 0.6)
        UI.textCentered("small", tostring(t.value), t.x + 1.5, t.y + 1.5, s)
        lg.setColor(c[1], c[2], c[3], min(1, k * 3))
        UI.textCentered("small", tostring(t.value), t.x, t.y, s)
    end
end

-- Draws the world in virtual units (caller applies the global scale).
function Render.draw(game, fx, settings)
    drawDust(game, fx, settings)
    if game.state == "menu" or (game.state == "settings" and game.settingsReturn == "menu") then return end

    lg.push()
    lg.translate(game.viewW / 2 + fx.shakeX, game.viewH / 2 + fx.shakeY)
    lg.rotate(fx.shakeRot)
    lg.translate(-game.camX, -game.camY)
    drawGems(game, fx)
    drawEnemies(game, fx, settings)
    drawProjectiles(game)
    drawPlayer(game, fx)
    drawParticles(fx)
    drawTexts(fx)
    lg.pop()
end

return Render
