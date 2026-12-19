-- World rendering (camera space). Reads game and FX state, never changes them.
-- Draws grouped by blend mode (all additive glows, then all solid shapes), so
-- LÖVE's automatic batching stays effective with hundreds of enemies.
local config = require("src.config")
local Shapes = require("src.shapes")
local UI = require("src.ui")
local Tween = require("src.tween")
local W = require("src.data.weapons")
local Items = require("src.data.items")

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

local function drawShards(game, fx)
    local c = colors.flux
    local p = game.player
    lg.setBlendMode("add")
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 2
        lg.setColor(c[1], c[2], c[3], 0.14)
        lg.circle("fill", g.x, y, 10 + g.value, 10)
        if g.magnet then
            local dx, dy = p.x - g.x, p.y - g.y
            local d = sqrt(dx * dx + dy * dy) + 0.01
            lg.setColor(c[1], c[2], c[3], 0.4)
            lg.setLineWidth(2)
            lg.line(g.x, y, g.x - dx / d * 16, y - dy / d * 16)
        end
    end
    lg.setBlendMode("alpha")
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 2
        local r = 4.5 + min(g.value, 6) * 0.6 + sin(g.phase * 1.3) * 0.5
        local rot = g.rot + g.phase * 0.5
        lg.setColor(c[1] * 0.25, c[2] * 0.2, c[3] * 0.1, 0.9)
        Shapes.draw("fill", "triangle", g.x, y, r, rot)
        lg.setColor(c)
        lg.setLineWidth(1.6)
        Shapes.draw("line", "triangle", g.x, y, r, rot)
        lg.setColor(1, 1, 0.9, 0.9)
        lg.circle("fill", g.x, y, 1.4, 6)
    end
end

local function drawCrates(game, fx)
    local t = fx.time
    for _, c in ipairs(game.crates) do
        local blink = c.life < 5 and (floor(c.life * 6) % 2 == 0) and 0.35 or 1
        local bob = sin(c.phase * 3) * 3
        local col = colors.flux
        lg.setBlendMode("add")
        lg.setColor(col[1], col[2], col[3], 0.12 * blink)
        lg.circle("fill", c.x, c.y + bob, 34, 20)
        local k = (t * 0.8) % 1
        lg.setColor(col[1], col[2], col[3], (1 - k) * 0.4 * blink)
        lg.setLineWidth(2)
        lg.circle("line", c.x, c.y + bob, 18 + k * 30, 24)
        lg.setBlendMode("alpha")
        lg.setColor(0.12, 0.08, 0.03, 0.95 * blink)
        lg.rectangle("fill", c.x - 14, c.y - 14 + bob, 28, 28)
        lg.setColor(col[1], col[2], col[3], blink)
        lg.setLineWidth(2.5)
        lg.rectangle("line", c.x - 14, c.y - 14 + bob, 28, 28)
        lg.line(c.x - 14, c.y - 4 + bob, c.x + 14, c.y - 4 + bob)
        lg.line(c.x, c.y - 14 + bob, c.x, c.y + 14 + bob)
        -- offscreen arrow so the crate stays findable
        local dx, dy = c.x - game.camX, c.y - game.camY
        local hw, hh = game.viewW / 2 - 30, game.viewH / 2 - 30
        if math.abs(dx) > hw or math.abs(dy) > hh then
            local k2 = min(hw / max(math.abs(dx), 1), hh / max(math.abs(dy), 1))
            local ax, ay = game.camX + dx * k2, game.camY + dy * k2
            local a = math.atan2(dy, dx)
            lg.setColor(col[1], col[2], col[3], 0.8 * blink)
            Shapes.draw("fill", "triangle", ax, ay, 9, a)
        end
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
        if e.frozen > 0 then
            local ic = W.elements.ice.color
            lg.setColor(ic[1], ic[2], ic[3], 0.35)
            Shapes.draw("fill", def.shape, e.x, e.y, r * 1.08, e.rot)
            lg.setColor(1, 1, 1, 0.9)
            lg.setLineWidth(2)
            Shapes.draw("line", def.shape, e.x, e.y, r * 1.15, e.rot)
        elseif e.chill > 0 then
            local ic = W.elements.ice.color
            lg.setColor(ic[1], ic[2], ic[3], 0.25 + 0.15 * e.chill)
            lg.setLineWidth(1.5)
            Shapes.draw("line", def.shape, e.x, e.y, r * 1.2, e.rot)
        end
        if e.burnTime > 0 then
            local fc = W.elements.fire.color
            local fl = 0.5 + 0.5 * sin(t * 25 + e.x)
            lg.setColor(fc[1], fc[2], fc[3], 0.5 + 0.3 * fl)
            for k = 0, 2 do
                local a = t * 3 + k * 2.1
                lg.circle("fill", e.x + cos(a) * r * 0.6, e.y - r * 0.3 - fl * 4 + sin(a) * r * 0.3, 2.2, 6)
            end
        end
        if e.stun > 0 then
            lg.setColor(0.8, 0.85, 1, 0.9)
            for k = 0, 1 do
                local a = t * 9 + k * pi
                lg.circle("fill", e.x + cos(a) * r * 0.9, e.y - r - 4 + sin(a) * 3, 2, 6)
            end
        end
        if e.isBoss then
            if e.charge and e.charge.phase == "aim" then
                local hc = colors.hp
                lg.setColor(hc[1], hc[2], hc[3], 0.35 + 0.3 * sin(t * 30))
                lg.setLineWidth(e.radius * 1.2)
                lg.line(e.x, e.y, e.x + e.charge.dx * 600, e.y + e.charge.dy * 600)
            end
            lg.setColor(c[1], c[2], c[3], 0.6)
            lg.setLineWidth(2)
            Shapes.draw("line", def.shape, e.x, e.y, r * 0.62, -e.rot * 2)
            Shapes.draw("line", def.shape, e.x, e.y, r * 0.3, e.rot * 3)
            if e.enraged then
                local hc = colors.hp
                lg.setColor(hc[1], hc[2], hc[3], 0.5 + 0.4 * sin(t * 12))
                lg.setLineWidth(3)
                Shapes.draw("line", def.shape, e.x, e.y, r * 1.25, e.rot)
            end
        elseif e.hp < e.maxHp and e.maxHp >= 60 then
            local w = e.radius * 2
            lg.setColor(0, 0, 0, 0.6)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 11, w, 3)
            lg.setColor(def.color)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 11, w * max(0, e.hp / e.maxHp), 3)
        end
    end
end

local function drawProjectiles(game)
    local c = W.elements.ice.color
    lg.setBlendMode("add")
    for _, pr in ipairs(game.projectiles) do
        local r = pr.radius
        for k = 3, 1, -1 do
            local len = 0.02 * k
            lg.setColor(c[1], c[2], c[3], 0.45 / k)
            lg.setLineWidth(r * (0.6 + k * 0.45))
            lg.line(pr.x - pr.vx * len, pr.y - pr.vy * len, pr.x, pr.y)
        end
        lg.setColor(c[1], c[2], c[3], 0.2)
        lg.circle("fill", pr.x, pr.y, r * 3, 10)
    end
    lg.setBlendMode("alpha")
    for _, pr in ipairs(game.projectiles) do
        lg.setColor(1, 1, 1, 1)
        Shapes.draw("fill", "diamond", pr.x, pr.y, pr.radius * 1.2, pr.angle)
    end
end

local function drawBullets(game, fx)
    lg.setBlendMode("add")
    for _, b in ipairs(game.bullets) do
        local c = b.color
        lg.setColor(c[1], c[2], c[3], 0.25)
        lg.circle("fill", b.x, b.y, b.r * 2.2, 12)
    end
    lg.setBlendMode("alpha")
    for _, b in ipairs(game.bullets) do
        local c = b.color
        lg.setColor(0.1, 0.02, 0.08, 0.9)
        lg.circle("fill", b.x, b.y, b.r, 10)
        lg.setColor(c)
        lg.setLineWidth(2.5)
        lg.circle("line", b.x, b.y, b.r, 10)
        lg.setColor(1, 1, 1, 0.9)
        lg.circle("fill", b.x, b.y, b.r * 0.35, 6)
    end
end

-- Weapon effects: beams, lightning, bombs, shockwaves, satellites.
local function drawWeaponFx(game, fx)
    local t = fx.time
    lg.setBlendMode("add")
    for _, pu in ipairs(game.pulses) do
        local c = pu.big and colors.accent or W.types.pulse.color
        local k = pu.r / pu.maxR
        local a = (1 - k) ^ 0.7
        lg.setColor(c[1], c[2], c[3], 0.10 * a)
        lg.circle("fill", pu.x, pu.y, pu.r, 48)
        lg.setColor(c[1], c[2], c[3], 0.85 * a)
        lg.setLineWidth(3 + pu.tier * 1.5)
        lg.circle("line", pu.x, pu.y, pu.r, 48)
        lg.setColor(1, 1, 1, 0.5 * a)
        lg.setLineWidth(1.5)
        lg.circle("line", pu.x, pu.y, pu.r * 0.94, 48)
    end
    for _, b in ipairs(game.beams) do
        local k = b.life / b.maxLife
        local c = b.kind == "lattice" and W.types.orbital.color or W.types.laser.color
        local w = b.w * (0.4 + 0.6 * k)
        lg.setColor(c[1], c[2], c[3], 0.25 * k)
        lg.setLineWidth(w * 2.6)
        lg.line(b.x1, b.y1, b.x2, b.y2)
        lg.setColor(c[1], c[2], c[3], 0.8 * k)
        lg.setLineWidth(w)
        lg.line(b.x1, b.y1, b.x2, b.y2)
        lg.setColor(1, 1, 0.95, k)
        lg.setLineWidth(max(1, w * 0.35))
        lg.line(b.x1, b.y1, b.x2, b.y2)
    end
    for _, b in ipairs(game.bolts) do
        local k = b.life / b.maxLife
        local c = b.super and W.elements.ice.color or W.types.chain.color
        if #b.pts >= 4 then
            lg.setColor(c[1], c[2], c[3], 0.3 * k)
            lg.setLineWidth(6 + b.tier * 2)
            lg.line(b.pts)
            lg.setColor(1, 1, 1, 0.9 * k)
            lg.setLineWidth(1.5 + b.tier * 0.5)
            lg.line(b.pts)
        end
    end
    for _, b in ipairs(game.bombs) do
        local c = W.types.cluster.color
        local r = b.kind == "bomb" and 7 or 4
        lg.setColor(c[1], c[2], c[3], 0.2)
        lg.circle("fill", b.tx, b.ty, b.radius * 0.35 * (b.t / b.flight), 16)
        lg.setColor(c[1], c[2], c[3], 0.3)
        lg.circle("fill", b.x, b.y - b.h, r * 2.4, 10)
    end
    for _, sat in ipairs(game.satellites) do
        local c = W.types.orbital.color
        lg.setColor(c[1], c[2], c[3], 0.22)
        lg.circle("fill", sat.x, sat.y, sat.size * 2.2, 12)
    end
    lg.setBlendMode("alpha")
    for _, b in ipairs(game.bombs) do
        local c = W.types.cluster.color
        local r = b.kind == "bomb" and 7 or 4
        lg.setColor(0, 0, 0, 0.35)
        lg.circle("fill", b.x, b.y, r, 8)
        lg.setColor(0.15, 0.08, 0.02, 1)
        lg.circle("fill", b.x, b.y - b.h, r, 10)
        lg.setColor(c)
        lg.setLineWidth(2)
        lg.circle("line", b.x, b.y - b.h, r, 10)
        if floor(t * 14) % 2 == 0 then
            lg.setColor(1, 1, 1, 1)
            lg.circle("fill", b.x, b.y - b.h - r * 0.4, 1.6, 6)
        end
    end
    for i, sat in ipairs(game.satellites) do
        local c = W.types.orbital.color
        lg.setColor(0.12, 0.04, 0.16, 0.95)
        Shapes.draw("fill", "diamond", sat.x, sat.y, sat.size, t * 4 + i)
        lg.setColor(c)
        lg.setLineWidth(2)
        Shapes.draw("line", "diamond", sat.x, sat.y, sat.size, t * 4 + i)
    end
end

local function drawPlayer(game, fx)
    local p = game.player
    if p.hp <= 0 then return end
    local c = colors.player

    -- slowly rotating dashed range ring
    lg.setColor(c[1], c[2], c[3], 0.07)
    lg.setLineWidth(1.5)
    local segs, rr = 48, max(60, p.stats.range)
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

    local t = fx.time
    if (game.shieldTime or 0) > 0 or game.powerups.invuln then
        local c2 = game.powerups.invuln and Items.powerups.invuln.color or colors.accent
        lg.setBlendMode("add")
        lg.setColor(c2[1], c2[2], c2[3], 0.12)
        lg.circle("fill", p.x, p.y, p.radius * 2.4, 28)
        lg.setColor(c2[1], c2[2], c2[3], 0.6 + 0.3 * sin(t * 10))
        lg.setLineWidth(2)
        Shapes.draw("line", "hexagon", p.x, p.y, p.radius * 2.4, t)
        lg.setBlendMode("alpha")
    end
    local ring = 0
    for id in pairs(game.powerups) do
        if id ~= "invuln" then
            ring = ring + 1
            local c2 = Items.powerups[id].color
            lg.setColor(c2[1], c2[2], c2[3], 0.5)
            lg.setLineWidth(1.5)
            local a0 = t * (2 + ring) + ring
            lg.arc("line", "open", p.x, p.y, p.radius * 1.6 + ring * 5, a0, a0 + pi * 0.8, 12)
        end
    end

    local alpha = 1
    if p.invuln > 0 and not game.powerups.invuln and (game.shieldTime or 0) <= 0 and floor(p.invuln * 20) % 2 == 0 then
        alpha = 0.35
    end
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
    drawCrates(game, fx)
    drawShards(game, fx)
    drawEnemies(game, fx, settings)
    drawWeaponFx(game, fx)
    drawProjectiles(game)
    drawBullets(game, fx)
    drawPlayer(game, fx)
    drawParticles(fx)
    drawTexts(fx)
    lg.pop()
end

return Render
