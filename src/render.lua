-- World rendering (camera space). Reads game and FX state, never changes them.
-- Draws grouped by blend mode (all additive glows, then all solid shapes), so
-- LÖVE's automatic batching stays effective with hundreds of enemies.
local config = require("src.config")
local Shapes = require("src.shapes")
local UI = require("src.ui")
local Tween = require("src.tween")
local W = require("src.data.weapons")
local Items = require("src.data.items")
local Batch = require("src.batch")
local Solid = require("src.solid")

local lg = love.graphics
local floor, cos, sin, min, max, sqrt, pi = math.floor, math.cos, math.sin, math.min, math.max, math.sqrt, math.pi
local colors = config.colors

local Render = {}

local WHITE = { 1, 1, 1 }
local born = setmetatable({}, { __mode = "k" }) -- enemy -> first time seen (spawn-in animation)

---------------------------------------------------------------- parallax layer (screen space)
-- Middle depth between the time-animated far backdrop and the world grid: sparse dust
-- and large faint wireframe structures that scroll slower than the world. Only their
-- position follows the camera (without shake); colors and shapes never react to it.

local TILE = 2400
local layers, structures = {}, {}
do
    local rng = love.math.newRandomGenerator(7)
    for l, spec in ipairs({ { f = 0.12, n = 60, s = 1.2, a = 0.22 }, { f = 0.24, n = 40, s = 1.7, a = 0.3 },
                            { f = 0.4, n = 24, s = 2.2, a = 0.38 } }) do
        local stars = {}
        for i = 1, spec.n do
            stars[i] = { x = rng:random() * TILE, y = rng:random() * TILE, tw = rng:random() * 6.28 }
        end
        layers[l] = { f = spec.f, s = spec.s, a = spec.a, stars = stars }
    end
    local shapes = { "triangle", "hexagon", "diamond", "triangle", "pentagon" }
    for i = 1, 14 do
        structures[i] = {
            x = rng:random() * TILE, y = rng:random() * TILE, r = 50 + rng:random() * 120,
            shape = shapes[(i - 1) % #shapes + 1], rot = rng:random() * 6.28, spin = (rng:random() - 0.5) * 0.06,
            f = i % 2 == 0 and 0.2 or 0.32, a = 0.035 + rng:random() * 0.04, teal = rng:random() < 0.4,
        }
    end
end

local function wrap(v, size, view)
    return (v % TILE) - (TILE - view) / 2
end

local function drawParallax(game, fx, settings)
    local amount = settings.particles
    local w, h = game.viewW, game.viewH
    local camX, camY = game.camX, game.camY
    lg.setBlendMode("add")
    -- structures: few, large, slow
    local count = floor(#structures * (0.4 + 0.6 * amount))
    lg.setLineWidth(1.5)
    for i = 1, count do
        local st = structures[i]
        local x = wrap(st.x - camX * st.f, TILE, w)
        local y = wrap(st.y - camY * st.f, TILE, h)
        if x > -st.r and x < w + st.r and y > -st.r and y < h + st.r then
            local rot = st.rot + fx.time * st.spin
            if st.teal then lg.setColor(0.2, 0.75, 0.85, st.a) else lg.setColor(0.55, 0.3, 0.9, st.a) end
            Shapes.draw("line", st.shape, x, y, st.r, rot)
            Shapes.draw("line", st.shape, x, y, st.r * 0.62, -rot * 1.3)
        end
    end
    if amount > 0 then
        for _, layer in ipairs(layers) do
            local ox, oy = -camX * layer.f + fx.time * 2, -camY * layer.f
            local n = floor(#layer.stars * amount)
            for i = 1, n do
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
        lg.setColor(c[1], c[2], c[3], 0.08)
        lg.circle("fill", g.x, y, 8 + g.value, 10)
        if g.magnet then
            local dx, dy = p.x - g.x, p.y - g.y
            local d = sqrt(dx * dx + dy * dy) + 0.01
            lg.setColor(c[1], c[2], c[3], 0.4)
            lg.setLineWidth(2)
            lg.line(g.x, y, g.x - dx / d * 16, y - dy / d * 16)
        end
    end
    lg.setBlendMode("alpha")
    -- faceted gold crystals (triangles), one batch
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 2
        local r = 4.5 + min(g.value, 6) * 0.6 + sin(g.phase * 1.3) * 0.5
        local n = Solid.regular("triangle", g.x, y, r, g.rot + g.phase * 0.5)
        Solid.draw(n, g.x, y, c, 2.5, 1, 1.3)
    end
    Batch.flush()
    lg.setLineWidth(1.4)
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 2
        local r = 4.5 + min(g.value, 6) * 0.6 + sin(g.phase * 1.3) * 0.5
        local n = Solid.regular("triangle", g.x, y, r, g.rot + g.phase * 0.5)
        lg.setColor(c[1], c[2], c[3], 1)
        lg.polygon("line", Solid.outline(n))
    end
end

local function drawCrates(game, fx)
    local t = fx.time
    local col = colors.flux
    for _, c in ipairs(game.crates) do
        local blink = c.life < 5 and (floor(c.life * 6) % 2 == 0) and 0.35 or 1
        local bob = sin(c.phase * 3) * 3
        lg.setBlendMode("add")
        local k = (t * 0.8) % 1
        lg.setColor(col[1], col[2], col[3], (1 - k) * 0.4 * blink)
        lg.setLineWidth(2)
        lg.circle("line", c.x, c.y + bob, 18 + k * 30, 24)
        lg.setBlendMode("alpha")
        local cy = c.y - 4 + bob
        local n = Solid.regular("square", c.x, cy, 14 * 1.414, 0)
        Solid.draw(n, c.x, cy, { col[1] * 0.75, col[2] * 0.62, col[3] * 0.4 }, 8, blink, 0.9)
    end
    Batch.flush()
    for _, c in ipairs(game.crates) do
        local blink = c.life < 5 and (floor(c.life * 6) % 2 == 0) and 0.35 or 1
        local bob = sin(c.phase * 3) * 3
        local cy = c.y - 4 + bob
        lg.setColor(col[1] * 0.25, col[2] * 0.2, col[3] * 0.1, blink)
        lg.setLineWidth(2)
        lg.rectangle("line", c.x - 14, cy - 14, 28, 28)
        lg.setColor(col[1], col[2], col[3], blink)
        lg.setLineWidth(2.2)
        lg.line(c.x - 14, cy - 4, c.x + 14, cy - 4)
        lg.line(c.x, cy - 14, c.x, cy + 14)
        lg.setColor(1, 0.95, 0.8, 0.9 * blink)
        lg.line(c.x - 14, cy + 14, c.x - 14, cy - 14, c.x + 14, cy - 14)
    end
end

-- Off-screen crate indicators, screen space (unaffected by shake). Violet plate with a
-- crate glyph and an arrow on the side facing the crate; distinct in color and shape
-- from flux (gold triangles), enemies (warm colors) and projectiles.
local IND_R = 15
local function indicatorInsets(game)
    local narrow = game.viewW < 700
    -- clear of the HUD: hp/weapons left, wave timer center, flux right, pause button
    return { l = 54, r = 54, t = narrow and 176 or 128, b = 56 }
end

local function drawCrateIndicators(game, fx)
    if #game.crates == 0 or (game.state ~= "playing" and game.state ~= "waveclear") then return end
    local w, h = game.viewW, game.viewH
    local cx, cy = w / 2, h / 2
    local ins = indicatorInsets(game)
    local x0, x1, y0, y1 = ins.l, w - ins.r, ins.t, h - ins.b
    local col = colors.crateIndicator
    local t = fx.time
    for _, c in ipairs(game.crates) do
        local sx, sy = c.x - game.camX + cx, c.y - game.camY + cy
        -- how far the crate (box half size 14 plus margin) is outside the screen
        local out = max(math.abs(sx - cx) - (cx - 22), math.abs(sy - cy) - (cy - 22))
        local alpha = math.max(0, min(1, out / 28))
        if c.life < 5 and floor(c.life * 6) % 2 == 0 then alpha = alpha * 0.4 end
        if alpha > 0.01 then
            -- clamp the ray from the screen center onto the safe rectangle
            local dx, dy = sx - cx, sy - cy
            local kx = dx > 0 and (x1 - cx) / dx or (dx < 0 and (x0 - cx) / dx or math.huge)
            local ky = dy > 0 and (y1 - cy) / dy or (dy < 0 and (y0 - cy) / dy or math.huge)
            local k = min(kx, ky, 1)
            local ax, ay = cx + dx * k, cy + dy * k
            local a = math.atan2(dy, dx)
            local ux, uy = math.cos(a), math.sin(a)
            local pulse = 0.5 + 0.5 * sin(t * 4 + c.phase)
            local s = 1 + 0.07 * pulse
            local r = IND_R * s
            -- soft pulse ring and glow
            lg.setBlendMode("add")
            local ring = (t * 0.9 + c.phase * 0.1) % 1
            lg.setColor(col[1], col[2], col[3], (1 - ring) * 0.35 * alpha)
            lg.setLineWidth(2)
            lg.circle("line", ax, ay, r + 4 + ring * 14, 28)
            lg.setColor(col[1], col[2], col[3], (0.12 + 0.08 * pulse) * alpha)
            lg.circle("fill", ax, ay, r + 7, 24)
            lg.setBlendMode("alpha")
            -- plate
            lg.setColor(0.07, 0.03, 0.12, 0.88 * alpha)
            lg.circle("fill", ax, ay, r, 24)
            lg.setColor(col[1], col[2], col[3], alpha)
            lg.setLineWidth(2)
            lg.circle("line", ax, ay, r, 24)
            -- crate glyph: square with the crate's cross straps
            local g = 5.5 * s
            lg.setLineWidth(1.6)
            lg.rectangle("line", ax - g, ay - g, g * 2, g * 2)
            lg.line(ax - g, ay - g * 0.35, ax + g, ay - g * 0.35)
            lg.line(ax, ay - g, ax, ay + g)
            -- arrow head outside the plate, pointing at the crate
            local tipD = r + 10 + 2 * pulse
            local baseD = r + 2
            local px, py = -uy, ux
            local tx, ty = ax + ux * tipD, ay + uy * tipD
            local bx, by = ax + ux * baseD, ay + uy * baseD
            lg.polygon("fill", tx, ty, bx + px * 7, by + py * 7, bx - px * 7, by - py * 7)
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

local FLASH = { 1, 1, 1 }
local LINE = {}

-- hover height of the top face above the ground (bodies bob slightly, shadows stay)
local function enemyBody(e, t)
    local r = e.radius * enemyScale(e, t)
    local d = r * 0.3
    local cy = e.y - d * 0.5
    return r, d, cy
end

local function drawEnemies(game, fx, settings)
    local t = fx.time
    local enemies = game.enemies

    -- only bosses keep a soft halo; regular enemies stay crisp
    lg.setBlendMode("add")
    for _, e in ipairs(enemies) do
        if e.isBoss then
            local c = e.def.color
            lg.setColor(c[1], c[2], c[3], 0.07)
            Shapes.draw("fill", e.def.shape, e.x, e.y, e.radius * 1.6, e.rot)
        end
    end
    lg.setBlendMode("alpha")

    -- faceted, extruded bodies in one batched draw call
    for _, e in ipairs(enemies) do
        local def = e.def
        local c = e.flash > 0 and FLASH or def.color
        local r, d, cy = enemyBody(e, t)
        local n = Solid.regular(def.shape, e.x, cy, r, e.rot)
        Solid.draw(n, e.x, cy, c, d, 1, e.flash > 0 and 1.5 or 0.95)
    end
    Batch.flush()

    for _, e in ipairs(enemies) do
        local def = e.def
        local c = e.flash > 0 and FLASH or def.color
        local r, d, cy = enemyBody(e, t)
        local n = Solid.regular(def.shape, e.x, cy, r, e.rot)
        Solid.light(n)
        -- dark rim separates overlapping bodies, bright highlight on the lit edges
        lg.setColor(c[1] * 0.18, c[2] * 0.16, c[3] * 0.22, 0.95)
        lg.setLineWidth(2)
        lg.polygon("line", Solid.outline(n))
        if Solid.litEdges(n, LINE, 0.3) >= 2 then
            lg.setColor(min(1, c[1] * 0.7 + 0.35), min(1, c[2] * 0.7 + 0.35), min(1, c[3] * 0.7 + 0.35), 1)
            lg.setLineWidth(2)
            lg.line(LINE)
        end
        -- animated inner element: each type keeps a readable silhouette
        local pulse = 0.5 + 0.5 * sin(t * 5 + e.x * 0.05)
        if def.shape == "hexagon" then
            lg.setColor(c[1], c[2], c[3], 0.85)
            lg.setLineWidth(1.6)
            Shapes.draw("line", "hexagon", e.x, cy, r * 0.48, -e.rot * 1.5)
            lg.setColor(1, 1, 1, 0.5 + 0.4 * pulse)
            lg.circle("fill", e.x, cy, 2.4, 6)
        elseif def.shape == "circle" then
            lg.setColor(c[1], c[2], c[3], 0.6 + 0.3 * pulse)
            lg.setLineWidth(1.5)
            lg.circle("line", e.x, cy, r * (0.36 + 0.06 * pulse), 10)
            lg.setColor(1, 1, 1, 0.75)
            lg.circle("fill", e.x, cy, 1.8, 6)
        elseif not e.isBoss then
            lg.setColor(1, 1, 1, 0.6 + 0.4 * pulse)
            lg.circle("fill", e.x + cos(e.rot) * r * 0.25, cy + sin(e.rot) * r * 0.25, 2.2, 6)
        end
        if e.frozen > 0 then
            local ic = W.elements.ice.color
            lg.setColor(ic[1], ic[2], ic[3], 0.35)
            Shapes.draw("fill", def.shape, e.x, cy, r * 1.08, e.rot)
            lg.setColor(1, 1, 1, 0.9)
            lg.setLineWidth(2)
            Shapes.draw("line", def.shape, e.x, cy, r * 1.15, e.rot)
        elseif e.chill > 0 then
            local ic = W.elements.ice.color
            lg.setColor(ic[1], ic[2], ic[3], 0.25 + 0.15 * e.chill)
            lg.setLineWidth(1.5)
            Shapes.draw("line", def.shape, e.x, cy, r * 1.2, e.rot)
        end
        if e.burnTime > 0 then
            local fc = W.elements.fire.color
            local fl = 0.5 + 0.5 * sin(t * 25 + e.x)
            lg.setColor(fc[1], fc[2], fc[3], 0.5 + 0.3 * fl)
            for k = 0, 2 do
                local a = t * 3 + k * 2.1
                lg.circle("fill", e.x + cos(a) * r * 0.6, cy - r * 0.3 - fl * 4 + sin(a) * r * 0.3, 2.2, 6)
            end
        end
        if e.stun > 0 then
            lg.setColor(0.8, 0.85, 1, 0.9)
            for k = 0, 1 do
                local a = t * 9 + k * pi
                lg.circle("fill", e.x + cos(a) * r * 0.9, cy - r - 4 + sin(a) * 3, 2, 6)
            end
        end
        if e.isBoss then
            if e.charge and e.charge.phase == "aim" then
                local hc = colors.hp
                lg.setColor(hc[1], hc[2], hc[3], 0.35 + 0.3 * sin(t * 30))
                lg.setLineWidth(e.radius * 1.2)
                lg.line(e.x, e.y, e.x + e.charge.dx * 600, e.y + e.charge.dy * 600)
            end
            -- layered inner rings, counter-rotating
            lg.setColor(c[1] * 0.3, c[2] * 0.3, c[3] * 0.35, 0.9)
            Shapes.draw("fill", def.shape, e.x, cy, r * 0.62, -e.rot * 2)
            lg.setColor(c[1], c[2], c[3], 0.9)
            lg.setLineWidth(2)
            Shapes.draw("line", def.shape, e.x, cy, r * 0.62, -e.rot * 2)
            Shapes.draw("line", def.shape, e.x, cy, r * 0.3, e.rot * 3)
            lg.setColor(1, 1, 1, 0.6 + 0.4 * pulse)
            lg.circle("fill", e.x, cy, 3 + 2 * pulse, 8)
            if e.enraged then
                local hc = colors.hp
                lg.setColor(hc[1], hc[2], hc[3], 0.5 + 0.4 * sin(t * 12))
                lg.setLineWidth(3)
                Shapes.draw("line", def.shape, e.x, cy, r * 1.25, e.rot)
            end
        elseif e.hp < e.maxHp and e.maxHp >= 60 then
            local w = e.radius * 2
            lg.setColor(0, 0, 0, 0.6)
            lg.rectangle("fill", e.x - w / 2, cy - e.radius - 11, w, 3)
            lg.setColor(def.color)
            lg.rectangle("fill", e.x - w / 2, cy - e.radius - 11, w * max(0, e.hp / e.maxHp), 3)
        end
    end
end

-- Ground shadows of all raised objects, one batched draw before the bodies.
local function drawShadows(game, fx)
    local t = fx.time
    for _, e in ipairs(game.enemies) do
        local r = e.radius * enemyScale(e, t)
        Solid.shadow(e.x, e.y, r, e.isBoss and 0.5 or 0.42)
    end
    for _, c in ipairs(game.crates) do Solid.shadow(c.x, c.y + 6, 15, 0.45) end
    for _, sat in ipairs(game.satellites) do Solid.shadow(sat.x, sat.y, sat.size, 0.35) end
    local p = game.player
    if p.hp > 0 and game.state ~= "gameover" then
        local hover = 1 + 0.12 * sin(t * 3)
        Solid.shadow(p.x, p.y, p.radius * 0.9, 0.5, 1.25 * hover)
    end
    Batch.flush()
end

local function drawProjectiles(game)
    local c = W.elements.ice.color
    lg.setBlendMode("add")
    for _, pr in ipairs(game.projectiles) do
        local r = pr.radius
        for k = 2, 1, -1 do
            local len = 0.022 * k
            lg.setColor(c[1], c[2], c[3], 0.35 / k)
            lg.setLineWidth(r * (0.5 + k * 0.4))
            lg.line(pr.x - pr.vx * len, pr.y - pr.vy * len, pr.x, pr.y)
        end
    end
    lg.setBlendMode("alpha")
    for _, pr in ipairs(game.projectiles) do
        local n = Solid.regular("diamond", pr.x, pr.y, pr.radius * 1.3, pr.angle)
        Solid.draw(n, pr.x, pr.y, c, 0, 1, 1.6)
    end
    Batch.flush()
    lg.setLineWidth(1.2)
    for _, pr in ipairs(game.projectiles) do
        lg.setColor(1, 1, 1, 0.95)
        Shapes.draw("line", "diamond", pr.x, pr.y, pr.radius * 1.3, pr.angle)
    end
end

local function drawBullets(game, fx)
    lg.setBlendMode("add")
    for _, b in ipairs(game.bullets) do
        local c = b.color
        lg.setColor(c[1], c[2], c[3], 0.16)
        lg.circle("fill", b.x, b.y, b.r * 1.9, 12)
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
        lg.setColor(c[1], c[2], c[3], 0.12)
        lg.circle("fill", sat.x, sat.y, sat.size * 1.8, 12)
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
    local oc = W.types.orbital.color
    for i, sat in ipairs(game.satellites) do
        local cy = sat.y - sat.size * 0.25
        local n = Solid.regular("diamond", sat.x, cy, sat.size, t * 4 + i)
        Solid.draw(n, sat.x, cy, oc, sat.size * 0.4, 1, 1.2)
    end
    Batch.flush()
    for i, sat in ipairs(game.satellites) do
        local cy = sat.y - sat.size * 0.25
        local n = Solid.regular("diamond", sat.x, cy, sat.size, t * 4 + i)
        Solid.light(n)
        if Solid.litEdges(n, LINE, 0.3) >= 2 then
            lg.setColor(1, 0.9, 1, 0.95)
            lg.setLineWidth(1.6)
            lg.line(LINE)
        end
    end
end

-- The player ship as a faceted energy construct: extruded hull, raised cockpit,
-- engine core that brightens with speed. Stretches when accelerating, squashes when
-- braking and banks into turns (FX.ship); hovers above its shadow.
local SHIP = {}
local function drawShip(p, fx, color, alpha)
    local ship = fx.ship
    local t = fx.time
    local r = p.radius
    local a = p.angle
    local ca, sa = cos(a), sin(a)
    local st, bank = ship.stretch, ship.bank
    local hover = 3.5 + sin(t * 3) * 1.2
    local x, y = p.x, p.y - hover
    local wid = 0.9 * (1 - math.abs(bank) * 0.28) * (1 - st * 0.4)
    local nose, back = 1.4 * (1 + st), -0.9 * (1 - st * 0.5)
    local function put(i, lx, ly)
        SHIP[i] = x + (lx * ca - ly * sa) * r
        SHIP[i + 1] = y + (lx * sa + ly * ca) * r
    end
    put(1, nose, 0)
    put(3, back, wid)
    put(5, back, -wid)
    local n = Solid.fromList(SHIP)
    -- core shifts sideways with the bank (reads as a roll)
    local ox, oy = -sa * bank * r * 0.25, ca * bank * r * 0.25
    local cx, cy = x + ca * r * 0.05 + ox, y + sa * r * 0.05 + oy
    Solid.draw(n, cx, cy, color, r * 0.45, alpha, 1.3, 0.5)
    -- raised cockpit: a smaller, brighter layer
    local k = 0.45
    put(1, nose * k + 0.25, 0)
    put(3, back * k + 0.1, wid * k)
    put(5, back * k + 0.1, -wid * k)
    n = Solid.fromList(SHIP)
    Solid.draw(n, cx, cy, { min(1, color[1] * 0.8 + 0.25), min(1, color[2] * 0.9 + 0.1), min(1, color[3]) },
        2, alpha, 1.5, 0.6)
    Batch.flush()
    -- rim and lit edges of the hull
    put(1, nose, 0)
    put(3, back, wid)
    put(5, back, -wid)
    n = Solid.fromList(SHIP)
    Solid.light(n)
    lg.setColor(color[1] * 0.15, color[2] * 0.2, color[3] * 0.25, alpha)
    lg.setLineWidth(2.2)
    lg.polygon("line", Solid.outline(n))
    if Solid.litEdges(n, LINE, 0.25) >= 2 then
        lg.setColor(0.85, 1, 1, alpha)
        lg.setLineWidth(2.4)
        lg.line(LINE)
    end
    -- engine core at the tail, brighter and longer with speed
    local sk = ship.speedK or 0
    local ex, ey = x + ca * back * r * 0.92, y + sa * back * r * 0.92
    lg.setBlendMode("add")
    lg.setColor(color[1], color[2], color[3], (0.25 + 0.45 * sk) * alpha)
    lg.circle("fill", ex, ey, r * (0.32 + 0.25 * sk), 12)
    lg.setColor(1, 1, 1, (0.5 + 0.5 * sk) * alpha)
    lg.circle("fill", ex, ey, r * 0.14 + sk * 1.2, 8)
    lg.setBlendMode("alpha")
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

    -- ribbon trail: tapers and fades with age, runs out when the ship stops
    local trail = fx.trail
    if #trail >= 2 then
        for i = 1, #trail - 1 do
            local p1, p2 = trail[i], trail[i + 1]
            local dx, dy = p2.x - p1.x, p2.y - p1.y
            local len = sqrt(dx * dx + dy * dy)
            if len > 0.01 then
                local nx, ny = -dy / len, dx / len
                local k1 = max(0, 1 - p1.age / 0.3) * p1.k
                local k2 = max(0, 1 - p2.age / 0.3) * p2.k
                local w1, w2 = p.radius * 0.6 * k1, p.radius * 0.6 * k2
                local a1, a2 = k1 * k1 * 0.55, k2 * k2 * 0.55
                Batch.vertex(p1.x + nx * w1, p1.y + ny * w1, c[1], c[2], c[3], a1)
                Batch.vertex(p1.x - nx * w1, p1.y - ny * w1, c[1], c[2], c[3], a1)
                Batch.vertex(p2.x - nx * w2, p2.y - ny * w2, c[1], c[2], c[3], a2)
                Batch.vertex(p1.x + nx * w1, p1.y + ny * w1, c[1], c[2], c[3], a1)
                Batch.vertex(p2.x - nx * w2, p2.y - ny * w2, c[1], c[2], c[3], a2)
                Batch.vertex(p2.x + nx * w2, p2.y + ny * w2, c[1], c[2], c[3], a2)
            end
        end
        lg.setBlendMode("add")
        Batch.flush()
        lg.setBlendMode("alpha")
    end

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
    drawShip(p, fx, color, alpha)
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
        elseif kind == "mote" then
            lg.setColor(c[1], c[2], c[3], k * 0.9)
            Shapes.draw("fill", "diamond", p.x, p.y, p.size * (0.4 + 0.6 * k), p.angle)
        else -- glow
            lg.setColor(c[1], c[2], c[3], k * k * 0.32)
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
    Batch.init()
    -- parallax layer (screen space, no shake); the floor grid is in the background shader
    drawParallax(game, fx, settings)
    if game.state == "menu" or (game.state == "settings" and game.settingsReturn == "menu") then return end

    -- world space
    lg.push()
    lg.translate(game.viewW / 2 + fx.shakeX, game.viewH / 2 + fx.shakeY)
    lg.rotate(fx.shakeRot)
    lg.translate(-game.camX, -game.camY)
    drawShadows(game, fx)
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
    -- screen space overlays
    drawCrateIndicators(game, fx)
end

return Render
