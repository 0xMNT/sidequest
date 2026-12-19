-- Boss behavior: charge, bullet rings, spirals and summons.
-- Bosses are enemies with extra state; this module drives their attacks.
local Enemy = require("src.enemy")

local atan2 = math.atan2 or math.atan
local sqrt, cos, sin, pi = math.sqrt, math.cos, math.sin, math.pi
local random = love.math.random

local Boss = {}

local function bullet(game, e, a, speed)
    game.bullets[#game.bullets + 1] = { x = e.x + cos(a) * e.radius, y = e.y + sin(a) * e.radius,
                                        vx = cos(a) * speed, vy = sin(a) * speed, r = 7,
                                        damage = e.damage * 0.6, life = 5, color = e.def.color }
end

local perform = {}

perform.charge = function(game, e)
    local p = game.player
    local dx, dy = p.x - e.x, p.y - e.y
    local d = sqrt(dx * dx + dy * dy) + 1e-6
    e.charge = { phase = "aim", t = 0.75, dx = dx / d, dy = dy / d }
    game:emit("bosscharge", { x = e.x, y = e.y })
end

perform.ring = function(game, e, atk)
    local off = random() * pi * 2
    for k = 1, atk.count do bullet(game, e, off + k / atk.count * pi * 2, atk.speed) end
    game:emit("bossfire", { x = e.x, y = e.y })
end

perform.spiral = function(game, e, atk)
    e.spiral = { left = atk.count, t = 0, angle = random() * pi * 2, speed = atk.speed }
end

perform.summon = function(game, e, atk)
    for k = 1, atk.count do
        local a = k / atk.count * pi * 2
        local r = e.radius + 40
        game.enemies[#game.enemies + 1] = Enemy.new(atk.enemy, e.x + cos(a) * r, e.y + sin(a) * r, game.waveDef)
    end
    game:emit("bosssummon", { x = e.x, y = e.y, radius = e.radius })
end

-- Returns the movement multiplier for the boss this frame.
function Boss.update(game, e, dt)
    local rate = e.enraged and 1.6 or 1
    if e.frozen > 0 then rate = rate * 0.3 end
    local c = e.charge
    if c then
        c.t = c.t - dt
        if c.phase == "aim" then
            if c.t <= 0 then c.phase, c.t = "dash", 0.7 end
            return 0
        end
        local speed = e.speed * 3.6 * (e.enraged and 1.25 or 1)
        e.x, e.y = e.x + c.dx * speed * dt, e.y + c.dy * speed * dt
        e.rot = e.rot + dt * 8
        if c.t <= 0 then e.charge = nil end
        return 0
    end
    if e.spiral then
        local sp = e.spiral
        sp.t = sp.t - dt
        while sp.t <= 0 and sp.left > 0 do
            sp.t = sp.t + 0.05
            sp.left = sp.left - 1
            sp.angle = sp.angle + 0.37
            bullet(game, e, sp.angle, sp.speed)
            bullet(game, e, sp.angle + pi, sp.speed)
        end
        if sp.left <= 0 then e.spiral = nil end
    end
    for i, atk in ipairs(e.def.attacks) do
        e.attackTimers[i] = e.attackTimers[i] - dt * rate
        if e.attackTimers[i] <= 0 and not e.charge then
            e.attackTimers[i] = atk.cooldown * (0.85 + random() * 0.3)
            perform[atk.kind](game, e, atk)
        end
    end
    return e.enraged and 1.4 or 1
end

function Boss.aimAngle(e)
    if e.charge then return atan2(e.charge.dy, e.charge.dx) end
    return nil
end

return Boss
