-- World rendering in the print art style (camera space). Reads game and FX state,
-- never changes them. Flat filled shapes with ink outlines and hard offset shadows;
-- no glow, no additive blending. Bodies go through the triangle batch (one draw call
-- per group), outlines and details are plain lines.
local config = require("src.config")
local Shapes = require("src.shapes")
local UI = require("src.ui")
local Tween = require("src.tween")
local Items = require("src.data.items")
local Batch = require("src.batch")
local Solid = require("src.solid")

local lg = love.graphics
local floor, cos, sin, min, max, sqrt, pi = math.floor, math.cos, math.sin, math.min, math.max, math.sqrt, math.pi
local colors = config.colors
local P = config.palette
local INK, CARD = P.ink, P.card

local Render = {}

local born = setmetatable({}, { __mode = "k" }) -- enemy -> first time seen (spawn-in animation)
local OUTLINE = 2.2

local function ink(a) lg.setColor(INK[1], INK[2], INK[3], a or 1) end

-- Dashed circle (orbits, range ring, target markers).
local function dashedCircle(x, y, r, dashes, phase)
    for i = 0, dashes - 1, 2 do
        local a1 = phase + i / dashes * pi * 2
        local a2 = phase + (i + 1) / dashes * pi * 2
        lg.line(x + cos(a1) * r, y + sin(a1) * r, x + cos((a1 + a2) / 2) * r, y + sin((a1 + a2) / 2) * r,
            x + cos(a2) * r, y + sin(a2) * r)
    end
end

---------------------------------------------------------------- flux and crates

local function shardSize(g) return 5 + min(g.value, 6) * 0.6 end

local function drawShards(game)
    local c = colors.flux
    local p = game.player
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 1.5
        local n = Solid.regular("diamond", g.x, y, shardSize(g), 0, 0.72, 1)
        Solid.shadow(n, 0.2, 2, 2.5)
    end
    Batch.flush()
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 1.5
        local n = Solid.regular("diamond", g.x, y, shardSize(g), 0, 0.72, 1)
        Solid.facets(n, g.x, y, c, Solid.dark(c))
    end
    Batch.flush()
    lg.setLineWidth(1.4)
    ink(1)
    for _, g in ipairs(game.shards) do
        local y = g.y + sin(g.phase) * 1.5
        local n = Solid.regular("diamond", g.x, y, shardSize(g), 0, 0.72, 1)
        lg.polygon("line", Solid.outline(n))
        if g.magnet then
            local dx, dy = p.x - g.x, p.y - g.y
            local d = sqrt(dx * dx + dy * dy) + 0.01
            lg.line(g.x - dx / d * 9, y - dy / d * 9, g.x - dx / d * 17, y - dy / d * 17)
        end
    end
end

-- A crate: ochre box with an ink lid band, strap and corner rivets.
local function crateBlink(c) return c.life < 5 and (floor(c.life * 6) % 2 == 0) and 0.4 or 1 end

local function drawCrates(game, fx)
    local t = fx.time
    for _, c in ipairs(game.crates) do
        local bob = sin(c.phase * 3) * 2
        local n = Solid.regular("square", c.x, c.y - 3 + bob, 15 * 1.414, 0)
        Solid.shadow(n, 0.28 * crateBlink(c), 5, 6)
    end
    Batch.flush()
    for _, c in ipairs(game.crates) do
        local a = crateBlink(c)
        local bob = sin(c.phase * 3) * 2
        local cx, cy = c.x, c.y - 3 + bob
        -- beacon: thin ink ring expanding from the crate
        local k = (t * 0.7 + c.phase * 0.1) % 1
        ink((1 - k) * 0.5 * a)
        lg.setLineWidth(1.5)
        lg.circle("line", cx, cy, 20 + k * 26, 32)
        lg.setColor(P.ochre[1], P.ochre[2], P.ochre[3], a)
        lg.rectangle("fill", cx - 15, cy - 15, 30, 30)
        ink(a)
        lg.rectangle("fill", cx - 15, cy - 15, 30, 8)
        lg.setLineWidth(OUTLINE)
        lg.rectangle("line", cx - 15, cy - 15, 30, 30)
        lg.setLineWidth(2)
        lg.line(cx, cy - 7, cx, cy + 15)
        lg.setColor(CARD[1], CARD[2], CARD[3], a)
        lg.rectangle("fill", cx - 3, cy - 13, 6, 4)
        ink(a)
        lg.rectangle("fill", cx - 12, cy + 9, 3, 3)
        lg.rectangle("fill", cx + 9, cy + 9, 3, 3)
    end
end

-- Off-screen crate indicators, screen space (unaffected by shake): an ink plate with
-- a crate glyph and an arrow towards the crate; a slow ring pulse draws attention.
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
    local t = fx.time
    for _, c in ipairs(game.crates) do
        local sx, sy = c.x - game.camX + cx, c.y - game.camY + cy
        -- how far the crate (box half size 15 plus margin) is outside the screen
        local out = max(math.abs(sx - cx) - (cx - 22), math.abs(sy - cy) - (cy - 22))
        local alpha = math.max(0, min(1, out / 28))
        if c.life < 5 and floor(c.life * 6) % 2 == 0 then alpha = alpha * 0.4 end
        if alpha > 0.01 then
            local dx, dy = sx - cx, sy - cy
            local kx = dx > 0 and (x1 - cx) / dx or (dx < 0 and (x0 - cx) / dx or math.huge)
            local ky = dy > 0 and (y1 - cy) / dy or (dy < 0 and (y0 - cy) / dy or math.huge)
            local k = min(kx, ky, 1)
            local ax, ay = cx + dx * k, cy + dy * k
            local a = math.atan2(dy, dx)
            local ux, uy = cos(a), sin(a)
            local pulse = 0.5 + 0.5 * sin(t * 4 + c.phase)
            local s = 1 + 0.06 * pulse
            local r = IND_R * s
            local ring = (t * 0.9 + c.phase * 0.1) % 1
            ink((1 - ring) * 0.45 * alpha)
            lg.setLineWidth(1.5)
            lg.circle("line", ax, ay, r + 4 + ring * 12, 32)
            -- hard shadow, card plate with ink rim, crate glyph
            ink(0.85 * alpha)
            lg.circle("fill", ax + 3, ay + 4, r, 28)
            lg.setColor(CARD[1], CARD[2], CARD[3], alpha)
            lg.circle("fill", ax, ay, r, 28)
            ink(alpha)
            lg.setLineWidth(2)
            lg.circle("line", ax, ay, r, 28)
            local g = 7 * s
            lg.setColor(P.ochre[1], P.ochre[2], P.ochre[3], alpha)
            lg.rectangle("fill", ax - g, ay - g, g * 2, g * 2)
            ink(alpha)
            lg.rectangle("fill", ax - g, ay - g, g * 2, g * 0.5)
            lg.setLineWidth(1.5)
            lg.rectangle("line", ax - g, ay - g, g * 2, g * 2)
            lg.line(ax, ay - g * 0.5, ax, ay + g)
            -- arrow head outside the plate, pointing at the crate
            local tipD = r + 11 + 2 * pulse
            local baseD = r + 2
            local px, py = -uy, ux
            local tx, ty = ax + ux * tipD, ay + uy * tipD
            local bx, by = ax + ux * baseD, ay + uy * baseD
            lg.polygon("fill", tx, ty, bx + px * 7, by + py * 7, bx - px * 7, by - py * 7)
        end
    end
end

---------------------------------------------------------------- enemies

local function enemyScale(e, t)
    local b = born[e]
    if not b then
        b = t
        born[e] = t
    end
    local k = min(1, (t - b) / 0.28)
    return k < 1 and max(0.05, Tween.outBack(k)) or 1
end

-- squash and stretch: a hit squashes the body for a moment, the spawn pops it in
local function enemyForm(e, t)
    local r = e.radius * enemyScale(e, t)
    local sx, sy = 1, 1
    if e.flash > 0 then
        local k = min(1, e.flash / 0.1)
        sx, sy = 1 + 0.22 * k, 1 - 0.18 * k
    end
    return r, sx, sy
end

local function enemyFill(e)
    if e.flash > 0 then return CARD end
    return e.def.color
end

local function drawEnemies(game, fx)
    local t = fx.time
    local enemies = game.enemies

    for _, e in ipairs(enemies) do
        local r, sx, sy = enemyForm(e, t)
        local n = Solid.regular(e.def.shape, e.x, e.y, r, e.rot, sx, sy)
        Solid.shadow(n, e.isBoss and 0.32 or 0.26, e.isBoss and 7 or 4, e.isBoss and 9 or 5)
    end
    Batch.flush()

    -- bodies: flat fill with a two-tone facet split
    for _, e in ipairs(enemies) do
        local r, sx, sy = enemyForm(e, t)
        local c = enemyFill(e)
        local n = Solid.regular(e.def.shape, e.x, e.y, r, e.rot, sx, sy)
        if e.def.shape == "circle" then
            Solid.fill(n, c)
        else
            Solid.facets(n, e.x, e.y, c, Solid.dark(c))
        end
    end
    Batch.flush()

    for _, e in ipairs(enemies) do
        local def = e.def
        local r, sx, sy = enemyForm(e, t)
        local n = Solid.regular(def.shape, e.x, e.y, r, e.rot, sx, sy)
        ink(1)
        lg.setLineWidth(e.isBoss and 3 or OUTLINE)
        lg.polygon("line", Solid.outline(n))
        -- inner element: each type keeps its own readable composition
        local pulse = 0.5 + 0.5 * sin(t * 4 + e.x * 0.05)
        if def.shape == "circle" then
            -- red disc with an off-center paper "eye" that looks along the movement
            local ex, ey = e.x + cos(e.rot) * r * 0.32, e.y + sin(e.rot) * r * 0.32
            lg.setColor(CARD)
            lg.circle("fill", ex, ey, r * 0.34, 14)
            ink(1)
            lg.circle("fill", ex + cos(e.rot) * r * 0.1, ey + sin(e.rot) * r * 0.1, r * 0.15, 10)
        elseif def.shape == "hexagon" and not e.isBoss then
            lg.setColor(CARD)
            Shapes.draw("fill", "hexagon", e.x, e.y, r * 0.42, -e.rot * 1.5)
            ink(1)
            lg.setLineWidth(1.6)
            Shapes.draw("line", "hexagon", e.x, e.y, r * 0.42, -e.rot * 1.5)
            lg.circle("fill", e.x, e.y, 2.2 + pulse, 8)
        elseif def.shape == "triangle" then
            -- ink stripe across the dart
            local ca, sa = cos(e.rot), sin(e.rot)
            lg.setLineWidth(2.4)
            lg.line(e.x - sa * r * 0.4 - ca * r * 0.15, e.y + ca * r * 0.4 - sa * r * 0.15,
                e.x + sa * r * 0.4 - ca * r * 0.15, e.y - ca * r * 0.4 - sa * r * 0.15)
        end
        if e.frozen > 0 then
            -- geometric ice crystals around the body
            for k = 0, 4 do
                local a = k * 1.2566 + e.rot * 0.2
                local cx, cy = e.x + cos(a) * r * 0.95, e.y + sin(a) * r * 0.95
                lg.setColor(P.sky)
                Shapes.draw("fill", "diamond", cx, cy, r * 0.32, a)
                ink(1)
                lg.setLineWidth(1.2)
                Shapes.draw("line", "diamond", cx, cy, r * 0.32, a)
            end
        elseif e.chill > 0 then
            lg.setColor(P.sky[1], P.sky[2], P.sky[3], 0.85)
            lg.setLineWidth(2)
            Shapes.draw("line", def.shape, e.x, e.y, r * 1.22, e.rot)
        end
        if e.burnTime > 0 then
            local fl = floor(t * 12 + e.x) % 3
            lg.setColor(P.red)
            for k = 0, 2 do
                local bx = e.x + (k - 1) * r * 0.45
                local hgt = r * (0.35 + ((k + fl) % 3) * 0.12)
                lg.polygon("fill", bx - 3, e.y - r - 2, bx + 3, e.y - r - 2, bx, e.y - r - 2 - hgt)
            end
        end
        if e.stun > 0 then
            ink(1)
            for k = 0, 1 do
                local a = t * 9 + k * pi
                lg.rectangle("fill", e.x + cos(a) * r * 0.9 - 2, e.y - r - 6 + sin(a) * 3 - 2, 4, 4)
            end
        end
        if e.isBoss then
            if e.charge and e.charge.phase == "aim" then
                lg.setColor(P.red[1], P.red[2], P.red[3], 0.5 + 0.3 * sin(t * 30))
                lg.setLineWidth(3)
                for d = 0, 570, 40 do
                    lg.line(e.x + e.charge.dx * d, e.y + e.charge.dy * d, e.x + e.charge.dx * (d + 24),
                        e.y + e.charge.dy * (d + 24))
                end
            end
            -- composition: paper disc, rotating ink bar and counter-rotating inner triangle
            lg.setColor(CARD)
            lg.circle("fill", e.x, e.y, r * 0.5, 32)
            ink(1)
            lg.setLineWidth(2.4)
            lg.circle("line", e.x, e.y, r * 0.5, 32)
            local a = e.rot * 2
            lg.setLineWidth(r * 0.12)
            lg.line(e.x - cos(a) * r * 0.5, e.y - sin(a) * r * 0.5, e.x + cos(a) * r * 0.5, e.y + sin(a) * r * 0.5)
            lg.setColor(def.color)
            Shapes.draw("fill", "triangle", e.x, e.y, r * 0.26, -e.rot * 3)
            ink(1)
            lg.setLineWidth(2)
            Shapes.draw("line", "triangle", e.x, e.y, r * 0.26, -e.rot * 3)
            for k = 0, 3 do
                local oa = t * 0.8 + k * pi / 2
                local ox, oy = e.x + cos(oa) * r * 1.25, e.y + sin(oa) * r * 1.25
                lg.setColor(k % 2 == 0 and P.ochre or P.blue)
                lg.rectangle("fill", ox - 4, oy - 4, 8, 8)
                ink(1)
                lg.setLineWidth(1.4)
                lg.rectangle("line", ox - 4, oy - 4, 8, 8)
            end
            if e.enraged then
                lg.setColor(P.red[1], P.red[2], P.red[3], 0.6 + 0.4 * sin(t * 12))
                lg.setLineWidth(3)
                Shapes.draw("line", def.shape, e.x, e.y, r * 1.12, e.rot)
            end
        elseif e.hp < e.maxHp and e.maxHp >= 60 then
            local w = e.radius * 2
            lg.setColor(CARD)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 12, w, 5)
            lg.setColor(P.red)
            lg.rectangle("fill", e.x - w / 2, e.y - e.radius - 12, w * max(0, e.hp / e.maxHp), 5)
            ink(1)
            lg.setLineWidth(1.2)
            lg.rectangle("line", e.x - w / 2, e.y - e.radius - 12, w, 5)
        end
    end
end

---------------------------------------------------------------- projectiles

local function drawProjectiles(game)
    local c = P.sky
    ink(0.35)
    lg.setLineWidth(1.5)
    for _, pr in ipairs(game.projectiles) do
        lg.line(pr.x - pr.vx * 0.05, pr.y - pr.vy * 0.05, pr.x - pr.vx * 0.015, pr.y - pr.vy * 0.015)
    end
    for _, pr in ipairs(game.projectiles) do
        local n = Solid.regular("diamond", pr.x, pr.y, pr.radius * 1.5, pr.angle, 1, 0.55)
        Solid.facets(n, pr.x, pr.y, c, Solid.dark(c))
    end
    Batch.flush()
    ink(1)
    lg.setLineWidth(1.3)
    for _, pr in ipairs(game.projectiles) do
        local n = Solid.regular("diamond", pr.x, pr.y, pr.radius * 1.5, pr.angle, 1, 0.55)
        lg.polygon("line", Solid.outline(n))
    end
end

local function drawBullets(game)
    for _, b in ipairs(game.bullets) do
        lg.setColor(b.color)
        lg.circle("fill", b.x, b.y, b.r, 14)
        ink(1)
        lg.setLineWidth(2)
        lg.circle("line", b.x, b.y, b.r, 14)
        lg.setColor(CARD)
        lg.circle("fill", b.x, b.y, b.r * 0.38, 8)
    end
end

---------------------------------------------------------------- weapon effects

local orbitSeen = {}
local function drawWeaponFx(game, fx)
    local t = fx.time
    local p = game.player
    -- shockwaves: expanding concentric rings
    for _, pu in ipairs(game.pulses) do
        local c = pu.big and P.ochre or INK
        local k = pu.r / pu.maxR
        local a = (1 - k) ^ 0.7
        lg.setColor(c[1], c[2], c[3], 0.9 * a)
        lg.setLineWidth(3 + pu.tier)
        lg.circle("line", pu.x, pu.y, pu.r, 64)
        lg.setLineWidth(1.5)
        lg.circle("line", pu.x, pu.y, pu.r * 0.86, 64)
        lg.circle("line", pu.x, pu.y, pu.r * 0.72, 48)
    end
    -- lasers: bold clear lines with an ink edge
    for _, b in ipairs(game.beams) do
        local k = b.life / b.maxLife
        local c = b.kind == "lattice" and P.violet or P.red
        local w = b.w * (0.5 + 0.5 * k)
        ink(k)
        lg.setLineWidth(w + 3)
        lg.line(b.x1, b.y1, b.x2, b.y2)
        lg.setColor(c[1], c[2], c[3], k)
        lg.setLineWidth(w)
        lg.line(b.x1, b.y1, b.x2, b.y2)
    end
    -- lightning: angular drawn zig-zags
    for _, b in ipairs(game.bolts) do
        local k = b.life / b.maxLife
        local c = b.super and P.sky or P.ochre
        if #b.pts >= 4 then
            ink(k)
            lg.setLineWidth(5 + b.tier)
            lg.line(b.pts)
            lg.setColor(c[1], c[2], c[3], k)
            lg.setLineWidth(2.5 + b.tier * 0.5)
            lg.line(b.pts)
        end
    end
    -- bombs: ground shadow and dashed target marker, then the bomb in its arc
    for _, b in ipairs(game.bombs) do
        local r = b.kind == "bomb" and 7 or 4
        if b.kind == "bomb" then
            ink(0.45)
            lg.setLineWidth(1.5)
            dashedCircle(b.tx, b.ty, b.radius * 0.35, 16, t * 2)
        end
        lg.setColor(P.shadow[1], P.shadow[2], P.shadow[3], 0.3)
        lg.circle("fill", b.x + 2, b.y + 3, r, 10)
    end
    for _, b in ipairs(game.bombs) do
        local r = b.kind == "bomb" and 7 or 4
        ink(1)
        lg.circle("fill", b.x, b.y - b.h, r, 12)
        lg.setColor(P.orange)
        lg.rectangle("fill", b.x - r * 0.5, b.y - b.h - r - 3, r, 3)
        if floor(t * 14) % 2 == 0 then
            lg.setColor(CARD)
            lg.circle("fill", b.x - r * 0.3, b.y - b.h - r * 0.3, max(1.2, r * 0.25), 6)
        end
    end
    -- satellites: visible orbits, small faceted squares
    if #game.satellites > 0 then
        for k in pairs(orbitSeen) do orbitSeen[k] = nil end
        ink(0.28)
        lg.setLineWidth(1.2)
        for _, sat in ipairs(game.satellites) do
            local dx, dy = sat.x - p.x, sat.y - p.y
            local r = floor(sqrt(dx * dx + dy * dy) + 0.5)
            if not orbitSeen[r] then
                orbitSeen[r] = true
                dashedCircle(p.x, p.y, r, 48, t * 0.2)
            end
        end
        for i, sat in ipairs(game.satellites) do
            local n = Solid.regular("square", sat.x, sat.y, sat.size * 1.2, t * 2 + i)
            Solid.shadow(n, 0.25, 3, 4)
        end
        Batch.flush()
        for i, sat in ipairs(game.satellites) do
            local n = Solid.regular("square", sat.x, sat.y, sat.size * 1.2, t * 2 + i)
            Solid.facets(n, sat.x, sat.y, P.violet, Solid.dark(P.violet))
        end
        Batch.flush()
        ink(1)
        lg.setLineWidth(1.6)
        for i, sat in ipairs(game.satellites) do
            local n = Solid.regular("square", sat.x, sat.y, sat.size * 1.2, t * 2 + i)
            lg.polygon("line", Solid.outline(n))
        end
    end
end

---------------------------------------------------------------- player

-- The ship: blue triangle split into light and dark facets, ink outline, paper
-- cockpit. Stretches when accelerating, squashes when braking, narrows in turns.
local SHIP = {}
local function shipOutline(p, fx, hover)
    local ship = fx.ship
    local r = p.radius
    local ca, sa = cos(p.angle), sin(p.angle)
    local st, bank = ship.stretch, ship.bank
    local wid = 0.9 * (1 - math.abs(bank) * 0.25) * (1 - st * 0.4)
    local nose, back = 1.4 * (1 + st), -0.9 * (1 - st * 0.5)
    local x, y = p.x, p.y - hover
    local function put(i, lx, ly)
        SHIP[i] = x + (lx * ca - ly * sa) * r
        SHIP[i + 1] = y + (lx * sa + ly * ca) * r
    end
    put(1, nose, 0)
    put(3, back, wid)
    put(5, back, -wid)
    return x, y, ca, sa, back
end

local function drawPlayer(game, fx)
    local p = game.player
    if p.hp <= 0 then return end
    local t = fx.time
    local r = p.radius

    -- dashed range ring
    ink(0.12)
    lg.setLineWidth(1.5)
    dashedCircle(p.x, p.y, max(60, p.stats.range), 64, t * 0.15)

    -- trail: a flat, tapering ribbon that runs out when the ship stops
    local trail = fx.trail
    if #trail >= 2 then
        local tc = P.sky
        for i = 1, #trail - 1 do
            local p1, p2 = trail[i], trail[i + 1]
            local dx, dy = p2.x - p1.x, p2.y - p1.y
            local len = sqrt(dx * dx + dy * dy)
            if len > 0.01 then
                local nx, ny = -dy / len, dx / len
                local k1 = max(0, 1 - p1.age / 0.3) * p1.k
                local k2 = max(0, 1 - p2.age / 0.3) * p2.k
                local w1, w2 = r * 0.5 * k1, r * 0.5 * k2
                Batch.quad(p1.x + nx * w1, p1.y + ny * w1, p2.x + nx * w2, p2.y + ny * w2,
                    p2.x - nx * w2, p2.y - ny * w2, p1.x - nx * w1, p1.y - ny * w1, tc[1], tc[2], tc[3], 0.55 * k1)
            end
        end
        Batch.flush()
    end

    -- shield and power-up rings
    if (game.shieldTime or 0) > 0 or game.powerups.invuln then
        local c2 = game.powerups.invuln and Items.powerups.invuln.color or colors.accent
        lg.setColor(c2[1], c2[2], c2[3], 0.18)
        Shapes.draw("fill", "hexagon", p.x, p.y, r * 2.4, t)
        lg.setColor(c2)
        lg.setLineWidth(2.5)
        Shapes.draw("line", "hexagon", p.x, p.y, r * 2.4, t)
    end
    local ring = 0
    for id in pairs(game.powerups) do
        if id ~= "invuln" then
            ring = ring + 1
            lg.setColor(Items.powerups[id].color)
            lg.setLineWidth(3)
            local a0 = t * (2 + ring) + ring
            lg.arc("line", "open", p.x, p.y, r * 1.7 + ring * 6, a0, a0 + pi * 0.7, 12)
        end
    end

    local alpha = 1
    if p.invuln > 0 and not game.powerups.invuln and (game.shieldTime or 0) <= 0 and floor(p.invuln * 20) % 2 == 0 then
        alpha = 0.35
    end
    local color = p.hurtFlash > 0 and P.red or colors.player
    local hover = 2 + sin(t * 3) * 0.8
    local x, y, ca, sa, back = shipOutline(p, fx, hover)

    -- hard shadow (grows a little with the hover height)
    local n = Solid.fromList(SHIP)
    Solid.shadow(n, 0.3 * alpha, 4 + hover * 0.6, 5 + hover)
    Batch.flush()
    -- engine flame: a small ochre triangle, longer with speed
    local sk = fx.ship.speedK or 0
    if sk > 0.05 then
        local ex, ey = x + ca * back * r, y + sa * back * r
        local len = r * (0.35 + 0.65 * sk) * (0.85 + 0.15 * sin(t * 40))
        local px, py = -sa * r * 0.28, ca * r * 0.28
        lg.setColor(P.ochre[1], P.ochre[2], P.ochre[3], alpha)
        lg.polygon("fill", ex + px, ey + py, ex - px, ey - py, ex - ca * len, ey - sa * len)
        ink(alpha)
        lg.setLineWidth(1.5)
        lg.polygon("line", ex + px, ey + py, ex - px, ey - py, ex - ca * len, ey - sa * len)
    end
    -- hull facets around a center shifted by the bank
    n = Solid.fromList(SHIP)
    local bank = fx.ship.bank
    local cx = x + ca * r * 0.05 - sa * bank * r * 0.25
    local cy = y + sa * r * 0.05 + ca * bank * r * 0.25
    Solid.facets(n, cx, cy, color, Solid.dark(color), alpha)
    Batch.flush()
    ink(alpha)
    lg.setLineWidth(2.6)
    lg.polygon("line", SHIP)
    -- paper cockpit
    lg.setColor(CARD[1], CARD[2], CARD[3], alpha)
    lg.circle("fill", x + ca * r * 0.25, y + sa * r * 0.25, r * 0.24, 12)
    ink(alpha)
    lg.setLineWidth(1.5)
    lg.circle("line", x + ca * r * 0.25, y + sa * r * 0.25, r * 0.24, 12)
end

---------------------------------------------------------------- particles and texts

local function drawParticles(fx)
    for _, p in ipairs(fx.particles) do
        local k = p.life / p.maxLife
        local c = p.color
        local kind = p.kind
        if kind == "spark" then
            -- short drawn strokes
            lg.setColor(c[1], c[2], c[3], min(1, k * 1.5))
            lg.setLineWidth(max(1.2, p.size))
            lg.line(p.x, p.y, p.x - p.vx * 0.03, p.y - p.vy * 0.03)
        elseif kind == "shard" then
            -- small rotating triangles
            local s = p.len * 0.45 * (0.5 + 0.5 * k)
            local a = min(1, k * 1.6)
            lg.setColor(c[1], c[2], c[3], a)
            Shapes.draw("fill", "triangle", p.x, p.y, s, p.angle)
            ink(a)
            lg.setLineWidth(1)
            Shapes.draw("line", "triangle", p.x, p.y, s, p.angle)
        elseif kind == "ring" then
            local rr = p.radius * Tween.outCubic(1 - k)
            lg.setColor(c[1], c[2], c[3], k)
            lg.setLineWidth(p.width * k + 0.8)
            lg.circle("line", p.x, p.y, max(1, rr), 48)
            if rr > 10 then
                lg.setLineWidth(1.2)
                lg.circle("line", p.x, p.y, rr * 0.8, 40)
            end
        elseif kind == "mote" then
            -- tiny squares
            local s = p.size * (0.4 + 0.6 * k)
            lg.setColor(c[1], c[2], c[3], k)
            lg.rectangle("fill", p.x - s, p.y - s, s * 2, s * 2)
        else -- "disc": a quick expanding flat disc
            local rr = p.radius * (0.4 + 0.6 * (1 - k))
            lg.setColor(c[1], c[2], c[3], k * k * 0.35)
            lg.circle("fill", p.x, p.y, rr, 28)
        end
    end
end

local OFFS = { { -1.5, 0 }, { 1.5, 0 }, { 0, -1.5 }, { 0, 1.5 } }
local function drawTexts(fx)
    for _, t in ipairs(fx.texts) do
        local size, c = fx.textStyle(t)
        local k = t.life / t.maxLife
        local s = size * (1 + t.pop * 0.6)
        local a = min(1, k * 3)
        lg.setColor(CARD[1], CARD[2], CARD[3], a)
        for _, o in ipairs(OFFS) do
            UI.textCentered("hudSmall", tostring(t.value), t.x + o[1], t.y + o[2], s)
        end
        lg.setColor(c[1], c[2], c[3], a)
        UI.textCentered("hudSmall", tostring(t.value), t.x, t.y, s)
    end
end

---------------------------------------------------------------- frame

-- Draws the world in virtual units (caller applies the global scale).
function Render.draw(game, fx, settings)
    Batch.init()
    if game.state == "menu" or (game.state == "settings" and game.settingsReturn == "menu") then return end

    lg.push()
    lg.translate(game.viewW / 2 + fx.shakeX, game.viewH / 2 + fx.shakeY)
    lg.rotate(fx.shakeRot)
    lg.translate(-game.camX, -game.camY)
    lg.setLineJoin("miter")
    drawCrates(game, fx)
    drawShards(game)
    drawEnemies(game, fx)
    drawWeaponFx(game, fx)
    drawProjectiles(game)
    drawBullets(game)
    drawPlayer(game, fx)
    drawParticles(fx)
    drawTexts(fx)
    lg.pop()
    -- screen space overlays
    drawCrateIndicators(game, fx)
end

return Render
