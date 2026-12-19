-- Visual effects driven by gameplay events: particles, geometric shards,
-- damage numbers, screen shake (trauma), flashes, grid pulse, player trail.
-- Presentation only: reads event payloads, never changes the game.
local config = require("src.config")
local W = require("src.data.weapons")

local sqrt, cos, sin, min, max, floor, pi, log =
    math.sqrt, math.cos, math.sin, math.min, math.max, math.floor, math.pi, math.log
local random = love.math.random
local colors = config.colors
local fxc = config.effects
local TWO_PI = pi * 2

local FX = {}

local settings = { shake = 1, particles = 1 }
local textByEnemy = setmetatable({}, { __mode = "k" })

function FX.reset()
    FX.particles = {}
    FX.texts = {}
    FX.trail = {}
    FX.trailTimer = 0
    FX.trauma = 0
    FX.shakeX, FX.shakeY, FX.shakeRot = 0, 0, 0
    FX.flash = { 0, 0, 0, 0 } -- rgb + amount (additive)
    FX.chroma = 0
    FX.pulse = { x = 0, y = 0, age = -1 }
    FX.ripples = {}  -- shock ripples on the floor grid { x, y, age, strength }, max 6
    FX.lights = {}   -- short local light impulses on the floor { x, y, radius, intensity, life, color }
    FX.ship = { stretch = 0, bank = 0, lastVx = 0, lastVy = 0, lastAngle = nil }
end

FX.time = 0
FX.reset()

function FX.setSettings(s) settings = s end

---------------------------------------------------------------- spawning

local function density(count)
    local n = count * settings.particles
    local whole = floor(n)
    if random() < n - whole then whole = whole + 1 end
    return whole
end

local function add(p)
    if #FX.particles < fxc.maxParticles * max(settings.particles, 0.15) then
        FX.particles[#FX.particles + 1] = p
    end
end

local function sparks(x, y, color, count, speed, size, life, dirX, dirY, spread)
    for _ = 1, density(count) do
        local a
        if dirX then
            a = math.atan2(dirY, dirX) + (random() - 0.5) * (spread or pi)
        else
            a = random() * TWO_PI
        end
        local s = speed * (0.35 + random() * 0.65)
        local l = life * (0.5 + random() * 0.5)
        add({ kind = "spark", x = x, y = y, vx = cos(a) * s, vy = sin(a) * s, life = l, maxLife = l,
              size = size, color = color, drag = 5 })
    end
end

local function ring(x, y, color, radius, life, width)
    add({ kind = "ring", x = x, y = y, vx = 0, vy = 0, radius = radius, life = life, maxLife = life,
          color = color, drag = 0, width = width or 3 })
end

local function glow(x, y, color, radius, life)
    add({ kind = "glow", x = x, y = y, vx = 0, vy = 0, radius = radius, life = life, maxLife = life,
          color = color, drag = 0 })
end

local SIDES = { circle = 8, triangle = 3, diamond = 4, pentagon = 5, hexagon = 6, heptagon = 7, octagon = 8, decagon = 10 }

-- Breaks a regular polygon outline into flying, spinning edge shards.
local function shards(x, y, shape, radius, rot, color, speed, nx, ny, life)
    local n = SIDES[shape] or 6
    if settings.particles <= 0 then return end
    for i = 0, n - 1 do
        local a1 = rot + i / n * TWO_PI
        local a2 = rot + (i + 1) / n * TWO_PI
        local mx, my = (cos(a1) + cos(a2)) * 0.5, (sin(a1) + sin(a2)) * 0.5
        local len = sqrt((cos(a2) - cos(a1)) ^ 2 + (sin(a2) - sin(a1)) ^ 2) * radius
        local s = speed * (0.6 + random() * 0.6)
        local l = life * (0.7 + random() * 0.5)
        add({ kind = "shard", x = x + mx * radius, y = y + my * radius,
              vx = mx * s + (nx or 0) * speed * 0.5, vy = my * s + (ny or 0) * speed * 0.5,
              angle = (a1 + a2) * 0.5 + pi / 2, spin = (random() - 0.5) * 14, len = len,
              life = l, maxLife = l, color = color, drag = 3 })
    end
end

function FX.addTrauma(t)
    FX.trauma = min(1, FX.trauma + t)
end

-- Floor interaction: a ripple bends and lights the grid for a moment.
function FX.addRipple(x, y, strength)
    local list = FX.ripples
    if #list >= 6 then table.remove(list, 1) end
    list[#list + 1] = { x = x, y = y, age = 0, strength = strength }
end

function FX.addLight(x, y, radius, intensity, life, color)
    local list = FX.lights
    if #list >= 12 then table.remove(list, 1) end
    list[#list + 1] = { x = x, y = y, radius = radius, intensity = intensity, life = life, maxLife = life, color = color }
end

function FX.flashScreen(r, g, b, a)
    local f = FX.flash
    if a > f[4] then f[1], f[2], f[3], f[4] = r, g, b, a end
end

local function damageText(e, x, y, dmg, roll)
    local t = e and textByEnemy[e]
    if t and t.life > t.maxLife - 0.2 then
        t.value = t.value + dmg -- merge rapid hits on one enemy into one growing number
        t.pop = 1
        t.x, t.y = x, y - 10
        t.life = t.maxLife
    else
        if #FX.texts >= fxc.maxTexts then return end
        t = { x = x, y = y - 10, vx = (random() - 0.5) * 40, vy = -90, value = dmg, life = fxc.textLife,
              maxLife = fxc.textLife, pop = 1, crit = roll and roll > 1.1 }
        FX.texts[#FX.texts + 1] = t
        if e then textByEnemy[e] = t end
    end
end

---------------------------------------------------------------- events

local function elementColor(a)
    local el = a.element and W.elements[a.element]
    return el and el.color or a.color
end

local ICE = W.elements.ice.color
local FIRE = W.elements.fire.color

function FX.event(name, a)
    a = a or {}
    if name == "fire" then
        local c = W.types[a.weapon].color
        if a.angle then
            sparks(a.x, a.y, c, 3, 200, 1.6, 0.15, cos(a.angle), sin(a.angle), 0.8)
            if a.weapon == "laser" then FX.addLight(a.x, a.y, 70, 0.6, 0.12, c) end
        elseif a.weapon == "pulse" then
            glow(a.x, a.y, c, 40, 0.18)
            FX.addRipple(a.x, a.y, 0.35)
        end
    elseif name == "hit" then
        if a.dot then
            if random() < 0.3 then sparks(a.x, a.y - a.radius * 0.5, FIRE, 1, 60, 1.5, 0.3, 0, -1, 1) end
        else
            sparks(a.x - a.nx * a.radius, a.y - a.ny * a.radius, elementColor(a), 3, 200, 1.5, 0.22, -a.nx, -a.ny, 1.6)
        end
        damageText(a.enemy, a.x, a.y - a.radius, a.dmg, a.roll)
    elseif name == "kill" then
        local big = a.type == "tank" or a.boss
        local c = a.color
        shards(a.x, a.y, a.shape, a.radius, a.rot or 0, c, big and 240 or 190, a.nx, a.ny, big and 0.9 or 0.6)
        sparks(a.x, a.y, c, big and 26 or 9, big and 380 or 260, 2.2, big and 0.8 or 0.5)
        glow(a.x, a.y, c, a.radius * (big and 5 or 3.2), big and 0.35 or 0.2)
        ring(a.x, a.y, c, a.radius * (big and 4.5 or 2.6), big and 0.5 or 0.32, big and 4 or 2.5)
        damageText(a.enemy, a.x, a.y - a.radius, a.dmg, a.roll)
        if big then
            FX.addTrauma(0.2)
            FX.addRipple(a.x, a.y, a.boss and 1.2 or 0.45)
            FX.addLight(a.x, a.y, a.radius * 5, 0.7, 0.3, c)
        else
            FX.addTrauma(0.012)
        end
    elseif name == "explosion" then
        local small = a.kind == "bomblet"
        local c = a.kind == "wildfire" and FIRE or W.types.cluster.color
        ring(a.x, a.y, c, a.radius * 1.1, small and 0.25 or 0.4, small and 2.5 or 4)
        glow(a.x, a.y, c, a.radius * 1.2, small and 0.18 or 0.28)
        glow(a.x, a.y, { 1, 1, 0.9 }, a.radius * 0.5, 0.1)
        sparks(a.x, a.y, c, small and 5 or 14, small and 220 or 360, 2, small and 0.3 or 0.5)
        FX.addTrauma(small and 0.03 or 0.09)
        if not small then
            FX.addRipple(a.x, a.y, a.kind == "wildfire" and 0.35 or 0.6)
            FX.addLight(a.x, a.y, a.radius * 1.8, 0.9, 0.35, c)
        end
    elseif name == "freeze" then
        ring(a.x, a.y, ICE, a.radius * 2.2, 0.3, 2)
        sparks(a.x, a.y, ICE, 5, 120, 1.5, 0.35)
    elseif name == "shatter" then
        shards(a.x, a.y, "hexagon", a.radius * 1.2, random() * pi, ICE, 300, 0, 0, 0.7)
        sparks(a.x, a.y, ICE, 16, 340, 2, 0.5)
        glow(a.x, a.y, ICE, a.radius * 4, 0.25)
        FX.addTrauma(0.05)
        FX.addRipple(a.x, a.y, 0.35)
    elseif name == "hurt" then
        sparks(a.x, a.y, colors.hp, 18, 260, 2.2, 0.45)
        ring(a.x, a.y, colors.hp, 70, 0.3, 3)
        FX.addTrauma(0.45)
        FX.addRipple(a.x, a.y, 0.9)
        FX.addLight(a.x, a.y, 120, 0.8, 0.3, colors.hp)
        FX.flashScreen(colors.hp[1], colors.hp[2] * 0.4, colors.hp[3] * 0.5, 0.22)
        FX.chroma = max(FX.chroma, 0.006)
        if #FX.texts < fxc.maxTexts then
            FX.texts[#FX.texts + 1] = { x = a.x, y = a.y - 26, vx = 0, vy = -70, value = -a.amount,
                                        life = 0.9, maxLife = 0.9, pop = 1, hurt = true }
        end
    elseif name == "flux" then
        sparks(a.x, a.y, colors.flux, 2, 100, 1.5, 0.25)
    elseif name == "crate" then
        local c = colors.flux
        if a.powerup then c = require("src.data.items").powerups[a.powerup].color end
        ring(a.x, a.y, c, 90, 0.45, 3)
        sparks(a.x, a.y, c, 24, 320, 2.2, 0.6)
        glow(a.x, a.y, c, 80, 0.3)
        FX.addRipple(a.x, a.y, a.powerup == "shockwave" and 1.4 or 0.5)
        FX.addLight(a.x, a.y, 110, 0.8, 0.4, c)
        if a.powerup == "shockwave" then
            FX.addTrauma(0.4)
            FX.flashScreen(0.7, 1, 0.6, 0.25)
        end
    elseif name == "shield" or name == "revive" then
        ring(a.x, a.y, colors.player, 120, 0.6, 4)
        ring(a.x, a.y, colors.accent, 80, 0.45, 3)
        sparks(a.x, a.y, colors.player, 30, 300, 2.2, 0.7)
        FX.addRipple(a.x, a.y, 1.0)
        FX.flashScreen(0.4, 0.9, 1, name == "revive" and 0.4 or 0.2)
    elseif name == "wave" then
        FX.addTrauma(0.22)
        FX.flashScreen(0.9, 0.15, 0.35, 0.12)
    elseif name == "wavestart" then
        FX.flashScreen(0.4, 0.9, 1, 0.2)
    elseif name == "bossspawn" then
        ring(a.x, a.y, colors.magenta, 220, 0.9, 5)
        FX.addRipple(a.x, a.y, 1.3)
        FX.addTrauma(0.5)
        FX.flashScreen(1, 0.2, 0.6, 0.3)
        FX.chroma = max(FX.chroma, 0.01)
    elseif name == "bossenrage" then
        ring(a.x, a.y, colors.hp, 180, 0.6, 5)
        FX.addTrauma(0.3)
    elseif name == "bosssummon" then
        ring(a.x, a.y, colors.magenta, a.radius * 3, 0.5, 3)
    elseif name == "bosskill" then
        for k = 0, 2 do ring(a.x, a.y, k == 1 and colors.accent or a.color, 200 + k * 120, 0.8 + k * 0.25, 5) end
        sparks(a.x, a.y, a.color, 70, 600, 2.6, 1.2)
        sparks(a.x, a.y, colors.accent, 40, 500, 2.6, 1.2)
        FX.addRipple(a.x, a.y, 1.6)
        FX.addLight(a.x, a.y, 260, 1.0, 0.6, a.color)
        FX.addTrauma(0.8)
        FX.flashScreen(1, 0.85, 0.6, 0.45)
        FX.chroma = max(FX.chroma, 0.014)
    elseif name == "waveclear" then
        for i, e in ipairs(a.enemies or {}) do
            if i > 120 then break end
            shards(e.x, e.y, e.shape, e.radius, e.rot or 0, e.color, 150, 0, 0, 0.5)
        end
        ring(a.x, a.y, colors.accent, 600, 1.0, 5)
        FX.pulse.x, FX.pulse.y, FX.pulse.age = a.x, a.y, 0
        FX.flashScreen(1, 0.85, 0.5, 0.3)
        FX.chroma = max(FX.chroma, 0.008)
        FX.addTrauma(0.25)
    elseif name == "start" then
        FX.reset()
        FX.flashScreen(0.4, 0.9, 1, 0.35)
    elseif name == "victory" then
        for k = 0, 2 do ring(a.x, a.y, k == 1 and colors.accent or colors.xp, 300 + k * 140, 1.0 + k * 0.3, 4) end
        sparks(a.x, a.y, colors.xp, 60, 600, 2.6, 1.4)
        sparks(a.x, a.y, colors.accent, 40, 500, 2.6, 1.4)
        FX.flashScreen(0.6, 1, 0.7, 0.35)
    elseif name == "gameover" then
        shards(a.x, a.y, "triangle", a.radius * 1.4, a.angle or 0, colors.player, 260, 0, 0, 1.4)
        sparks(a.x, a.y, colors.player, 50, 420, 2.6, 1.1)
        ring(a.x, a.y, colors.player, 200, 0.8, 4)
        FX.addTrauma(0.7)
        FX.flashScreen(1, 0.3, 0.45, 0.3)
        FX.chroma = max(FX.chroma, 0.012)
    end
end

---------------------------------------------------------------- update

local function compact(list)
    local n, j = #list, 1
    for i = 1, n do
        local v = list[i]
        if not v.dead then
            list[j] = v
            j = j + 1
        end
    end
    for i = j, n do list[i] = nil end
end

-- frozen: world paused (pause menu / settings) -> effects hold still
function FX.update(dt, game)
    FX.time = FX.time + dt
    local frozen = game.state == "paused" or game.state == "settings"

    -- screen-space feedback always animates
    FX.trauma = max(0, FX.trauma - fxc.traumaDecay * dt)
    local shake = FX.trauma * FX.trauma * fxc.maxShake * settings.shake
    local t = FX.time * 31
    FX.shakeX = shake * (sin(t) * 0.6 + sin(t * 2.3 + 1.7) * 0.4)
    FX.shakeY = shake * (sin(t * 1.3 + 0.4) * 0.6 + sin(t * 2.9 + 3.1) * 0.4)
    FX.shakeRot = shake * 0.0015 * sin(t * 0.9 + 2.2)
    FX.flash[4] = max(0, FX.flash[4] - dt * 2.2)
    FX.chroma = max(0, FX.chroma - dt * 0.02)
    if FX.pulse.age >= 0 then
        FX.pulse.age = FX.pulse.age + dt
        if FX.pulse.age > 1.4 then FX.pulse.age = -1 end
    end
    for i = #FX.ripples, 1, -1 do
        local r = FX.ripples[i]
        r.age = r.age + dt
        if r.age > 0.75 then table.remove(FX.ripples, i) end
    end
    for i = #FX.lights, 1, -1 do
        local l = FX.lights[i]
        l.life = l.life - dt
        if l.life <= 0 then table.remove(FX.lights, i) end
    end
    if frozen then return end

    for _, p in ipairs(FX.particles) do
        p.life = p.life - dt
        if p.life <= 0 then
            p.dead = true
        else
            local d = max(0, 1 - p.drag * dt)
            p.vx, p.vy = p.vx * d, p.vy * d
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            if p.spin then p.angle = p.angle + p.spin * dt end
        end
    end
    compact(FX.particles)

    for _, tx in ipairs(FX.texts) do
        tx.life = tx.life - dt
        tx.x, tx.y = tx.x + tx.vx * dt, tx.y + tx.vy * dt
        tx.vy = tx.vy + 160 * dt
        tx.pop = max(0, tx.pop - dt * 6)
        if tx.life <= 0 then tx.dead = true end
    end
    compact(FX.texts)

    -- movement feedback: ribbon trail, speed-dependent energy motes, ship stretch/bank
    local p = game.player
    local ship = FX.ship
    local trail = FX.trail
    for i = #trail, 1, -1 do
        local tp = trail[i]
        tp.age = tp.age + dt
        if tp.age > 0.3 then trail[i] = nil end
    end
    if (game.state == "playing" or game.state == "waveclear") and p.hp > 0 and dt > 0 then
        local speed = sqrt(p.vx * p.vx + p.vy * p.vy)
        local maxSpeed = max(1, p.stats.speed)
        local k = min(1, speed / maxSpeed)
        -- tail of the ship, where the ribbon starts
        local tx, ty = p.x - cos(p.angle) * p.radius * 0.85, p.y - sin(p.angle) * p.radius * 0.85
        FX.trailTimer = FX.trailTimer - dt
        if FX.trailTimer <= 0 and speed > 25 then
            FX.trailTimer = 0.016
            table.insert(trail, 1, { x = tx, y = ty, age = 0, k = k })
            if #trail > 20 then trail[#trail] = nil end
        elseif trail[1] and speed > 25 then
            trail[1].x, trail[1].y = tx, ty -- keep the head glued to the ship
        end
        -- energy motes: count, size and speed grow with velocity, fade when standing
        if k > 0.25 and random() < dt * 55 * k * k * settings.particles then
            local back = p.angle + pi + (random() - 0.5) * 0.9
            local sp = 30 + random() * 90 * k
            local life = 0.25 + random() * 0.45
            add({ kind = "mote", x = tx + (random() - 0.5) * 6, y = ty + (random() - 0.5) * 6,
                  vx = cos(back) * sp + p.vx * 0.15, vy = sin(back) * sp + p.vy * 0.15,
                  life = life, maxLife = life, size = 1.2 + random() * 2.2 * k, angle = random() * TWO_PI,
                  spin = (random() - 0.5) * 8, color = random() < 0.3 and colors.text or colors.player, drag = 3 })
        end
        -- acceleration along the heading stretches the ship, braking squashes it
        local ax = (p.vx - ship.lastVx) / dt
        local ay = (p.vy - ship.lastVy) / dt
        local fwd = ax * cos(p.angle) + ay * sin(p.angle)
        local target = max(-0.14, min(0.14, fwd / 2600))
        ship.stretch = ship.stretch + (target - ship.stretch) * min(1, dt * 10)
        -- turning banks the ship (narrower silhouette, light shifts)
        local turn = 0
        if ship.lastAngle then turn = ((p.angle - ship.lastAngle + pi) % (2 * pi) - pi) / dt end
        local bank = max(-1, min(1, turn / 9))
        ship.bank = ship.bank + (bank - ship.bank) * min(1, dt * 8)
        ship.lastVx, ship.lastVy, ship.lastAngle = p.vx, p.vy, p.angle
        ship.speedK = (ship.speedK or 0) + (k - (ship.speedK or 0)) * min(1, dt * 6)
    else
        ship.stretch = ship.stretch * max(0, 1 - dt * 8)
        ship.bank = ship.bank * max(0, 1 - dt * 8)
        ship.speedK = (ship.speedK or 0) * max(0, 1 - dt * 6)
        ship.lastVx, ship.lastVy, ship.lastAngle = p.vx, p.vy, p.angle
    end
end

-- Damage number style: bigger for bigger hits, warmer color for strong rolls.
function FX.textStyle(tx)
    local v = math.abs(tx.value)
    local size = 1 + min(log(1 + v) / log(10) * 0.35, 0.9)
    if tx.hurt then return size * 1.2, colors.hp end
    if tx.crit then return size * 1.15, colors.accent end
    return size, colors.damage
end

return FX
