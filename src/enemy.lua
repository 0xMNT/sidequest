-- Enemy entity. Values come from config.enemies (or a boss definition).
-- Status effects (chill, freeze, burn, stun) are applied by src/combat.lua.
local config = require("src.config")

local atan2 = math.atan2 or math.atan
local sqrt, max, min = math.sqrt, math.max, math.min
local random = love.math.random

local Enemy = {}
Enemy.__index = Enemy

local function base(def, typeId, x, y, hp, speed, damage)
    return setmetatable({
        typeId = typeId,
        def = def,
        x = x, y = y,
        kx = 0, ky = 0, -- knockback velocity
        radius = def.radius,
        hp = hp, maxHp = hp,
        speed = speed,
        damage = damage,
        flux = def.flux or 1,
        mass = def.mass or 1,
        rot = random() * math.pi * 2,
        flash = 0,
        chill = 0, chillTime = 0, frozen = 0, stun = 0,
        burnDps = 0, burnTime = 0, burnAcc = 0,
        dead = false,
    }, Enemy)
end

-- scale: { hp, speed, damage } multipliers of the current wave
function Enemy.new(typeId, x, y, scale)
    local def = assert(config.enemies[typeId], "unknown enemy type: " .. tostring(typeId))
    scale = scale or {}
    return base(def, typeId, x, y, def.hp * (scale.hp or 1), def.speed * (scale.speed or 1),
        def.damage * (scale.damage or 1))
end

function Enemy.newBoss(def, x, y, scale)
    local e = base(def, "boss", x, y, def.hp * (scale.bossHp or 1), def.speed, def.damage * (scale.damage or 1))
    e.isBoss = true
    e.mass = 25
    e.attackTimers = {}
    for i, a in ipairs(def.attacks) do e.attackTimers[i] = a.cooldown * (0.5 + 0.2 * i) end
    e.charge = nil
    e.enraged = false
    return e
end

-- Movement multiplier from status effects (0 = frozen or stunned).
function Enemy:slowFactor(slowPerStack)
    if self.frozen > 0 or self.stun > 0 then return 0 end
    return 1 - min(0.6, self.chill * (slowPerStack or 0.18))
end

function Enemy:update(dt, tx, ty, speedMul)
    local dx, dy = tx - self.x, ty - self.y
    local d = sqrt(dx * dx + dy * dy)
    local vx, vy = 0, 0
    local speed = self.speed * (speedMul or 1)
    if d > 0.001 then
        vx, vy = dx / d * speed, dy / d * speed
    end

    self.x = self.x + (vx + self.kx) * dt
    self.y = self.y + (vy + self.ky) * dt
    local decay = max(0, 1 - dt * 10)
    self.kx, self.ky = self.kx * decay, self.ky * decay

    if (speedMul or 1) > 0 then
        if self.def.faceTarget then
            self.rot = atan2(dy, dx)
        else
            self.rot = self.rot + (self.def.spin or 0) * dt * (speedMul or 1)
        end
    end
    self.flash = max(0, self.flash - dt)
    self.frozen = max(0, self.frozen - dt)
    self.stun = max(0, self.stun - dt)
    if self.chillTime > 0 then
        self.chillTime = self.chillTime - dt
        if self.chillTime <= 0 then self.chill = 0 end
    end
end

-- nx, ny: normalized hit direction. Returns true if the enemy died.
function Enemy:hit(damage, nx, ny, knockback)
    self.hp = self.hp - damage
    self.flash = 0.08
    knockback = knockback or 0
    self.kx = self.kx + nx * knockback / self.mass
    self.ky = self.ky + ny * knockback / self.mass
    return self.hp <= 0
end

return Enemy
