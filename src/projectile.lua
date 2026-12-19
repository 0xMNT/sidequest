-- Projectile entity.
local cos, sin = math.cos, math.sin

local Projectile = {}
Projectile.__index = Projectile

-- stats: the player's stats table (damage, range, projectileSpeed, ...)
function Projectile.new(x, y, angle, stats)
    local speed = stats.projectileSpeed
    return setmetatable({
        x = x, y = y,
        vx = cos(angle) * speed, vy = sin(angle) * speed,
        angle = angle,
        speed = speed,
        damage = stats.damage,
        radius = stats.projectileRadius,
        pierce = stats.pierce,
        knockback = stats.knockback,
        life = stats.range / speed * 1.15,
        hits = {}, -- enemies already hit (for pierce)
        dead = false,
    }, Projectile)
end

function Projectile:update(dt)
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt
    self.life = self.life - dt
    if self.life <= 0 then self.dead = true end
end

return Projectile
