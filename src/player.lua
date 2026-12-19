-- Player state and movement. No drawing here.
local config = require("src.config")

local atan2 = math.atan2 or math.atan
local sqrt, min, max, pi = math.sqrt, math.min, math.max, math.pi

local Player = {}
Player.__index = Player

function Player.new(x, y)
    local cfg = config.player
    -- derived from the build (src/build.lua) via Game:refreshBuild
    local stats = { speed = cfg.speed, maxHp = cfg.maxHp, pickupRadius = cfg.pickupRadius, regen = 0, armor = 0,
                    range = 300 }

    return setmetatable({
        x = x, y = y, vx = 0, vy = 0,
        angle = -pi / 2,
        radius = cfg.radius,
        hp = stats.maxHp,
        invuln = 0,
        hurtFlash = 0,
        stats = stats,
    }, Player)
end

-- mx, my: movement input in [-1, 1]
function Player:update(dt, mx, my)
    local len = sqrt(mx * mx + my * my)
    if len > 1 then mx, my, len = mx / len, my / len, 1 end

    local speed = self.stats.speed
    local k = min(1, dt * config.player.acceleration)
    self.vx = self.vx + (mx * speed - self.vx) * k
    self.vy = self.vy + (my * speed - self.vy) * k
    self.x = self.x + self.vx * dt
    self.y = self.y + self.vy * dt

    if len > 0.15 then
        local target = atan2(my, mx)
        local diff = (target - self.angle + pi) % (2 * pi) - pi
        self.angle = self.angle + diff * min(1, dt * 14)
    end

    self.invuln = max(0, self.invuln - dt)
    self.hurtFlash = max(0, self.hurtFlash - dt)
end

-- Returns the damage dealt after armor, or false if blocked by invulnerability.
-- Armor subtracts flat damage but never more than 75 %.
function Player:takeDamage(amount)
    if self.invuln > 0 then return false end
    amount = math.floor(max(amount * 0.25, amount - (self.stats.armor or 0)) + 0.5)
    amount = max(1, amount)
    self.hp = max(0, self.hp - amount)
    self.invuln = config.player.invulnTime
    self.hurtFlash = 0.25
    return amount
end

function Player:heal(amount)
    self.hp = min(self.stats.maxHp, self.hp + amount)
end

return Player
