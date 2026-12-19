-- Enemy entity. Values come from config.enemies.
local config = require("src.config")

local atan2 = math.atan2 or math.atan
local sqrt, max = math.sqrt, math.max
local random = love.math.random

local Enemy = {}
Enemy.__index = Enemy

function Enemy.new(typeId, x, y, hpScale, speedScale)
    local def = assert(config.enemies[typeId], "unknown enemy type: " .. tostring(typeId))
    local hp = def.hp * (hpScale or 1)
    return setmetatable({
        typeId = typeId,
        def = def,
        x = x, y = y,
        kx = 0, ky = 0, -- knockback velocity
        radius = def.radius,
        hp = hp,
        maxHp = hp,
        speed = def.speed * (speedScale or 1),
        damage = def.damage,
        xp = def.xp,
        mass = def.mass,
        rot = random() * math.pi * 2,
        flash = 0,
        dead = false,
    }, Enemy)
end

function Enemy:update(dt, tx, ty)
    local dx, dy = tx - self.x, ty - self.y
    local d = sqrt(dx * dx + dy * dy)
    local vx, vy = 0, 0
    if d > 0.001 then
        vx, vy = dx / d * self.speed, dy / d * self.speed
    end

    self.x = self.x + (vx + self.kx) * dt
    self.y = self.y + (vy + self.ky) * dt
    local decay = max(0, 1 - dt * 10)
    self.kx, self.ky = self.kx * decay, self.ky * decay

    if self.def.faceTarget then
        self.rot = atan2(dy, dx)
    else
        self.rot = self.rot + (self.def.spin or 0) * dt
    end
    self.flash = max(0, self.flash - dt)
end

-- nx, ny: normalized hit direction. Returns true if the enemy died.
function Enemy:hit(damage, nx, ny, knockback)
    self.hp = self.hp - damage
    self.flash = 0.08
    self.kx = self.kx + nx * knockback / self.mass
    self.ky = self.ky + ny * knockback / self.mass
    return self.hp <= 0
end

return Enemy
