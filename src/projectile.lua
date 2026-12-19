-- Projectile entity (frost shots and ice shards).
local cos, sin = math.cos, math.sin

local Projectile = {}
Projectile.__index = Projectile

-- o: speed, damage, radius, range or life, pierce, knockback, plus behavior fields
function Projectile.new(x, y, angle, o)
    local p = setmetatable({
        x = x, y = y,
        vx = cos(angle) * o.speed, vy = sin(angle) * o.speed,
        angle = angle,
        speed = o.speed,
        damage = o.damage,
        radius = o.radius or 4,
        pierce = o.pierce or 0,
        knockback = o.knockback or 60,
        life = o.life or (o.range / o.speed),
        hits = {}, -- enemies already hit (for pierce)
        dead = false,
    }, Projectile)
    p.kind, p.s, p.child = o.kind, o.s, o.child
    return p
end

function Projectile:update(dt)
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt
    self.life = self.life - dt
    if self.life <= 0 then self.dead = true end
end

return Projectile
