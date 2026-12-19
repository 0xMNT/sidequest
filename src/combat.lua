-- Weapons, status effects and element synergies. Operates on the game's
-- entity lists; emits events for presentation. Values come from src/build.lua.
local Build = require("src.build")
local W = require("src.data.weapons")
local Projectile = require("src.projectile")

local atan2 = math.atan2 or math.atan
local sqrt, cos, sin, min, max, floor, pi = math.sqrt, math.cos, math.sin, math.min, math.max, math.floor, math.pi
local random = love.math.random
local TWO_PI = pi * 2

local Combat = {}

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
Combat.compact = compact

local function norm(dx, dy)
    local d = sqrt(dx * dx + dy * dy)
    if d < 1e-6 then return 1, 0, 0 end
    return dx / d, dy / d, d
end

local function segDist2(px, py, x1, y1, x2, y2)
    local dx, dy = x2 - x1, y2 - y1
    local l2 = dx * dx + dy * dy
    local t = l2 > 0 and ((px - x1) * dx + (py - y1) * dy) / l2 or 0
    t = max(0, min(1, t))
    local qx, qy = x1 + dx * t - px, y1 + dy * t - py
    return qx * qx + qy * qy
end

-- Nearest living enemy within range (optionally skipping a set).
local function nearest(game, x, y, range, skip)
    local best, target = range * range, nil
    for _, e in ipairs(game.enemies) do
        if not e.dead and not (skip and skip[e]) then
            local dx, dy = e.x - x, e.y - y
            local d2 = dx * dx + dy * dy
            if d2 < best then best, target = d2, e end
        end
    end
    return target
end
Combat.nearest = nearest

---------------------------------------------------------------- damage

-- Applies damage; opts: element, silent (no hit sound), dot (damage over time), exact (no random roll).
function Combat.damage(game, e, base, nx, ny, knockback, opts)
    if e.dead then return false, 0 end
    opts = opts or {}
    local mult = game.powerups.damage and 1.5 or 1
    local roll = (opts.dot or opts.exact) and 1 or (0.9 + random() * 0.2)
    local dmg = max(1, floor(base * roll * mult + 0.5))
    if e.isBoss then knockback = (knockback or 0) * 0.15 end
    local killed = e:hit(dmg, nx or 0, ny or 0, knockback or 0)
    game:emit(killed and "kill" or "hit", {
        enemy = e, type = e.typeId, boss = e.isBoss, shape = e.def.shape, color = e.def.color,
        x = e.x, y = e.y, nx = nx or 0, ny = ny or 0, radius = e.radius, rot = e.rot,
        dmg = dmg, roll = roll * mult, element = opts.element, silent = opts.silent, dot = opts.dot,
    })
    if killed then
        e.dead = true
        game:onKill(e)
    end
    return killed, dmg
end

local function chillEnemy(e, s)
    e.chill = e.chill + 1
    e.chillTime = s.slowTime or 2
    if e.chill >= (s.freezeAt or 3) then
        e.chill = 0
        e.frozen = e.isBoss and (s.freezeTime or 1) * 0.3 or (s.freezeTime or 1)
        return true
    end
    return false
end

local function igniteEnemy(e, dps, time)
    e.burnDps = max(e.burnDps, dps)
    e.burnTime = max(e.burnTime, time)
end

---------------------------------------------------------------- setup

function Combat.setup(game)
    local b, run = game.build, game.run
    local old = game.weapons or {}
    game.weapons = {}
    local ring = 0
    for i, w in ipairs(run.inv.weapons) do
        local inst = { w = w, s = Build.weaponStats(b, run, w), timer = 0.25 + 0.12 * i, slot = i }
        if w.type == "orbital" then
            ring = ring + 1
            inst.ring = ring
            inst.angle = (old[i] and old[i].angle) or random() * TWO_PI
            inst.hits = setmetatable({}, { __mode = "k" })
        end
        game.weapons[i] = inst
    end
end

-- Longest weapon range (for the range ring).
function Combat.maxRange(game)
    local r = 0
    for _, inst in ipairs(game.weapons) do
        local s = inst.s
        r = max(r, s.range or s.radius or (s.orbitRadius and s.orbitRadius + 20) or 0)
    end
    return r
end

---------------------------------------------------------------- explosions

-- Area damage. opts: kind (event label), ignite {dps, time}, element, knockback
local function explode(game, x, y, r, dmg, opts)
    opts = opts or {}
    local shatter = game.build.synergies.shatter
    for _, e in ipairs(game.enemies) do
        if not e.dead then
            local nx, ny, d = norm(e.x - x, e.y - y)
            if d < r + e.radius then
                local wasFrozen = e.frozen > 0
                local killed = Combat.damage(game, e, dmg, nx, ny, opts.knockback or 180,
                    { element = opts.element or "explosive", silent = true })
                if opts.ignite and not killed then igniteEnemy(e, opts.ignite[1], opts.ignite[2]) end
                -- Ice + explosion: frozen enemies shatter into ice shards.
                if shatter and wasFrozen and (killed or e.hp < e.maxHp * 0.35) then
                    if not killed and not e.isBoss then
                        Combat.damage(game, e, e.hp + 1, nx, ny, 0, { element = "ice", silent = true, exact = true })
                    end
                    local s = game.frostShardStats
                    for k = 0, 3 do
                        local a = k * pi / 2 + random() * 0.5
                        game.projectiles[#game.projectiles + 1] = Projectile.new(e.x, e.y, a, {
                            speed = 420, damage = dmg * 0.4, radius = 4, life = 0.4, kind = "frost", child = true, s = s })
                    end
                    game:emit("shatter", { x = e.x, y = e.y, radius = e.radius })
                end
            end
        end
    end
    game:emit("explosion", { x = x, y = y, radius = r, kind = opts.kind or "bomb" })
end
Combat.explode = explode

---------------------------------------------------------------- weapons

local function beamHit(game, x1, y1, x2, y2, width, dmg, a, s)
    local nx, ny = cos(a), sin(a)
    for _, e in ipairs(game.enemies) do
        if not e.dead then
            local r = e.radius + width / 2
            if segDist2(e.x, e.y, x1, y1, x2, y2) < r * r then
                local killed = Combat.damage(game, e, dmg, nx, ny, 50, { element = "fire" })
                if not killed and s.burnDps then igniteEnemy(e, s.damage * s.burnDps, s.burnTime) end
            end
        end
    end
end

-- Laser + orbital: beams link all satellites into a ring.
local function lattice(game, s)
    local sats = game.satellites
    if #sats < 2 then return end
    local p = game.player
    local list = {}
    for i, sat in ipairs(sats) do list[i] = { sat = sat, a = atan2(sat.y - p.y, sat.x - p.x) } end
    table.sort(list, function(u, v) return u.a < v.a end)
    local n = #list
    for i = 1, (n >= 3 and n or 1) do
        local a, b = list[i].sat, list[i % n + 1].sat
        local ang = atan2(b.y - a.y, b.x - a.x)
        beamHit(game, a.x, a.y, b.x, b.y, 8, s.damage * 0.5, ang, s)
        game.beams[#game.beams + 1] = { x1 = a.x, y1 = a.y, x2 = b.x, y2 = b.y, w = 6, life = 0.3, maxLife = 0.3,
                                        kind = "lattice" }
    end
end

local function jagged(points, amount)
    local out = { points[1], points[2] }
    for i = 3, #points - 1, 2 do
        local x0, y0, x1, y1 = points[i - 2], points[i - 1], points[i], points[i + 1]
        local dx, dy = x1 - x0, y1 - y0
        local d = sqrt(dx * dx + dy * dy) + 1e-6
        local steps = max(1, floor(d / 26))
        for k = 1, steps - 1 do
            local t = k / steps
            local off = (random() - 0.5) * amount
            out[#out + 1] = x0 + dx * t - dy / d * off
            out[#out + 1] = y0 + dy * t + dx / d * off
        end
        out[#out + 1], out[#out + 2] = x1, y1
    end
    return out
end

local fire = {}

fire.laser = function(game, inst, p)
    local s = inst.s
    local t = nearest(game, p.x, p.y, s.range)
    if not t then return false end
    local a = atan2(t.y - p.y, t.x - p.x)
    local x1, y1 = p.x + cos(a) * p.radius, p.y + sin(a) * p.radius
    local x2, y2 = p.x + cos(a) * s.range, p.y + sin(a) * s.range
    beamHit(game, x1, y1, x2, y2, s.width, s.damage, a, s)
    game.beams[#game.beams + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, w = s.width, life = 0.22, maxLife = 0.22,
                                    kind = "laser", tier = s.tier }
    game:emit("fire", { weapon = "laser", x = x1, y = y1, angle = a, tier = s.tier })
    if game.build.synergies.lattice then lattice(game, s) end
    return true
end

fire.chain = function(game, inst, p)
    local s = inst.s
    local cur = nearest(game, p.x, p.y, s.range)
    if not cur then return false end
    local pts = { p.x, p.y }
    local hit = {}
    local dmg = s.damage
    local x, y = p.x, p.y
    for j = 0, s.jumps do
        hit[cur] = true
        pts[#pts + 1], pts[#pts + 2] = cur.x, cur.y
        local nx, ny = norm(cur.x - x, cur.y - y)
        local chilled = cur.chill > 0 or cur.frozen > 0
        Combat.damage(game, cur, dmg, nx, ny, 30, { element = "lightning", silent = j > 0 })
        if not cur.isBoss then cur.stun = max(cur.stun, s.stun) end
        if j == s.jumps then break end
        local range = s.jumpRange * ((s.superconductor and chilled) and 2 or 1)
        x, y = cur.x, cur.y
        local nxt = nearest(game, x, y, range, hit)
        if not nxt then break end
        cur = nxt
        dmg = dmg * s.falloff
    end
    game.bolts[#game.bolts + 1] = { pts = jagged(pts, 22), life = 0.2, maxLife = 0.2, tier = s.tier,
                                    super = s.superconductor }
    game:emit("fire", { weapon = "chain", x = p.x, y = p.y, tier = s.tier, jumps = #pts / 2 - 1 })
    return true
end

fire.frost = function(game, inst, p)
    local s = inst.s
    local t = nearest(game, p.x, p.y, s.range)
    if not t then return false end
    local a = atan2(t.y - p.y, t.x - p.x)
    game.projectiles[#game.projectiles + 1] = Projectile.new(p.x + cos(a) * p.radius, p.y + sin(a) * p.radius, a, {
        speed = s.speed, damage = s.damage, radius = s.radius + s.tier, range = s.range * 1.1, kind = "frost", s = s,
        knockback = 40 })
    game:emit("fire", { weapon = "frost", x = p.x, y = p.y, angle = a, tier = s.tier })
    return true
end

fire.cluster = function(game, inst, p)
    local s = inst.s
    local t = nearest(game, p.x, p.y, s.range)
    if not t then return false end
    game.bombs[#game.bombs + 1] = { x = p.x, y = p.y, sx = p.x, sy = p.y, tx = t.x, ty = t.y, t = 0, h = 0,
                                    flight = s.flight, radius = s.radius, damage = s.damage, s = s, kind = "bomb" }
    game:emit("fire", { weapon = "cluster", x = p.x, y = p.y, tier = s.tier })
    return true
end

fire.pulse = function(game, inst, p)
    local s = inst.s
    if not nearest(game, p.x, p.y, s.radius * 0.85) then return false end
    game.pulses[#game.pulses + 1] = { x = p.x, y = p.y, r = p.radius, maxR = s.radius, speed = s.speed,
                                      damage = s.damage, knockback = s.knockback, hits = {}, tier = s.tier }
    game:emit("fire", { weapon = "pulse", x = p.x, y = p.y, tier = s.tier, radius = s.radius })
    return true
end

-- Crate power-up: one huge pulse.
function Combat.shockwave(game, damage)
    local p = game.player
    game.pulses[#game.pulses + 1] = { x = p.x, y = p.y, r = p.radius, maxR = 460, speed = 760, damage = damage,
                                      knockback = 650, hits = {}, tier = 4, big = true, clearsBullets = true }
end

---------------------------------------------------------------- per-frame updates

local function updateOrbitals(game, dt, p)
    local sats = {}
    for _, inst in ipairs(game.weapons) do
        if inst.w.type == "orbital" then
            local s = inst.s
            inst.angle = inst.angle + s.spin * dt * (inst.ring % 2 == 0 and -1 or 1)
            local r = s.orbitRadius + (inst.ring - 1) * 26
            for k = 1, s.satellites do
                local a = inst.angle + k / s.satellites * TWO_PI
                sats[#sats + 1] = { x = p.x + cos(a) * r, y = p.y + sin(a) * r, size = s.size + s.tier, inst = inst,
                                    tier = s.tier }
            end
        end
    end
    game.satellites = sats
    if #sats == 0 then return end
    local now = game.clock
    for _, sat in ipairs(sats) do
        local inst, s = sat.inst, sat.inst.s
        for _, e in ipairs(game.enemies) do
            if not e.dead then
                local dx, dy = e.x - sat.x, e.y - sat.y
                local r = e.radius + sat.size
                if dx * dx + dy * dy < r * r and (inst.hits[e] or -1) <= now then
                    inst.hits[e] = now + s.hitInterval
                    local nx, ny = norm(e.x - p.x, e.y - p.y)
                    Combat.damage(game, e, s.damage, nx, ny, s.knockback, { element = "energy" })
                end
            end
        end
    end
end

local function updateProjectiles(game, dt)
    local enemies = game.enemies
    for _, pr in ipairs(game.projectiles) do
        pr:update(dt)
        if not pr.dead then
            for _, e in ipairs(enemies) do
                if not e.dead and not pr.hits[e] then
                    local dx, dy = e.x - pr.x, e.y - pr.y
                    local r = e.radius + pr.radius
                    if dx * dx + dy * dy < r * r then
                        pr.hits[e] = true
                        local killed = Combat.damage(game, e, pr.damage, pr.vx / pr.speed, pr.vy / pr.speed, pr.knockback,
                            { element = "ice", silent = pr.child })
                        if not killed and pr.s and chillEnemy(e, pr.s) then
                            game:emit("freeze", { x = e.x, y = e.y, radius = e.radius })
                        end
                        if pr.s and pr.s.split and not pr.child then
                            for k = -1, 1, 2 do
                                local child = Projectile.new(pr.x, pr.y, pr.angle + k * 0.55, {
                                    speed = pr.speed * 0.9, damage = pr.damage * 0.5, radius = pr.radius * 0.7,
                                    life = 0.35, kind = "frost", child = true, s = pr.s })
                                child.hits[e] = true
                                game.projectiles[#game.projectiles + 1] = child
                            end
                        end
                        pr.pierce = pr.pierce - 1
                        if pr.pierce < 0 then
                            pr.dead = true
                            break
                        end
                    end
                end
            end
        end
    end
end

local function updateBombs(game, dt)
    local list = game.bombs
    local n = #list -- bomblets spawned this frame start next frame
    for i = 1, n do
        local b = list[i]
        if b.delay and b.delay > 0 then
            b.delay = b.delay - dt
        else
            b.t = b.t + dt
            local k = min(1, b.t / b.flight)
            b.x = b.sx + (b.tx - b.sx) * k
            b.y = b.sy + (b.ty - b.sy) * k
            b.h = sin(pi * k) * (b.kind == "bomb" and 70 or 30)
            if k >= 1 then
                b.dead = true
                explode(game, b.x, b.y, b.radius, b.damage, { kind = b.kind })
                if b.kind == "bomb" then
                    local s = b.s
                    for j = 1, s.bomblets do
                        local a = j / s.bomblets * TWO_PI + random() * 0.6
                        local d = b.radius * (0.7 + random() * 0.7)
                        list[#list + 1] = { x = b.x, y = b.y, sx = b.x, sy = b.y, tx = b.x + cos(a) * d,
                                            ty = b.y + sin(a) * d, t = 0, h = 0, flight = 0.28 + random() * 0.18,
                                            radius = b.radius * s.bombletRadius, damage = b.damage * s.bombletDamage,
                                            kind = "bomblet", s = s }
                    end
                end
            end
        end
    end
end

local function updatePulses(game, dt)
    for _, pu in ipairs(game.pulses) do
        pu.r = pu.r + pu.speed * dt
        for _, e in ipairs(game.enemies) do
            if not e.dead and not pu.hits[e] then
                local nx, ny, d = norm(e.x - pu.x, e.y - pu.y)
                if d - e.radius <= pu.r and d <= pu.maxR + e.radius then
                    pu.hits[e] = true
                    Combat.damage(game, e, pu.damage, nx, ny, pu.knockback, { element = "kinetic", silent = true })
                end
            end
        end
        -- shockwaves wipe enemy bullets they pass
        local r2 = pu.r * pu.r
        for _, bu in ipairs(game.bullets) do
            local dx, dy = bu.x - pu.x, bu.y - pu.y
            if dx * dx + dy * dy < r2 then bu.dead = true end
        end
        if pu.r >= pu.maxR then pu.dead = true end
    end
end

local function updateStatus(game, dt)
    for _, e in ipairs(game.enemies) do
        if not e.dead and e.burnTime > 0 then
            e.burnTime = e.burnTime - dt
            e.burnAcc = e.burnAcc + e.burnDps * dt
            if e.burnAcc >= 1 then
                local d = floor(e.burnAcc)
                e.burnAcc = e.burnAcc - d
                Combat.damage(game, e, d, 0, 0, 0, { element = "fire", silent = true, dot = true })
            end
            if e.burnTime <= 0 then e.burnDps, e.burnAcc = 0, 0 end
        end
    end
end

-- Fire + explosion: burning enemies explode on death (queued for the next frame).
function Combat.onKill(game, e)
    if game.build.synergies.wildfire and e.burnTime > 0 and e.burnDps > 0 then
        game.pendingBlasts[#game.pendingBlasts + 1] = { x = e.x, y = e.y, r = 64,
                                                        dmg = max(6, e.burnDps * 2.5), dps = e.burnDps }
    end
end

function Combat.update(game, dt)
    local p = game.player
    local rate = game.powerups.rapid and 1.6 or 1
    updateOrbitals(game, dt, p)
    for _, inst in ipairs(game.weapons) do
        local f = fire[inst.w.type]
        if f then
            inst.timer = inst.timer - dt * rate
            if inst.timer <= 0 then
                if f(game, inst, p) then
                    inst.timer = inst.timer + inst.s.cooldown
                    if inst.timer < 0 then inst.timer = inst.s.cooldown * 0.5 end
                else
                    inst.timer = 0.08
                end
            end
        end
    end
    updateProjectiles(game, dt)
    updateBombs(game, dt)
    updatePulses(game, dt)

    local blasts = game.pendingBlasts
    if #blasts > 0 then
        game.pendingBlasts = {}
        for _, b in ipairs(blasts) do
            explode(game, b.x, b.y, b.r, b.dmg, { kind = "wildfire", element = "fire", ignite = { b.dps, 2 }, knockback = 90 })
        end
    end

    updateStatus(game, dt)

    for _, b in ipairs(game.beams) do
        b.life = b.life - dt
        if b.life <= 0 then b.dead = true end
    end
    for _, b in ipairs(game.bolts) do
        b.life = b.life - dt
        if b.life <= 0 then b.dead = true end
    end
    compact(game.projectiles)
    compact(game.bombs)
    compact(game.pulses)
    compact(game.beams)
    compact(game.bolts)
end

-- Stats used by ice shards when no frost weapon is equipped.
Combat.defaultShardStats = { slowTime = 2, freezeAt = 3, freezeTime = 1, slowPerStack = 0.18 }

return Combat
