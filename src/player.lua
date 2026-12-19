-- Player state and movement. No drawing here.
local config = require("src.config")

local atan2 = math.atan2 or math.atan
local sqrt, min, max, pi = math.sqrt, math.min, math.max, math.pi

local Player = {}
Player.__index = Player

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

function Player.new(x, y)
    local cfg = config.player
    -- stats = weapon values + movement/health values; upgrades modify this table
    local stats = copy(config.weapon)
    stats.speed = cfg.speed
    stats.maxHp = cfg.maxHp
    stats.pickupRadius = cfg.pickupRadius

    return setmetatable({
        x = x, y = y, vx = 0, vy = 0,
        angle = -pi / 2,
        radius = cfg.radius,
        hp = stats.maxHp,
        invuln = 0,
        hurtFlash = 0,
        fireTimer = 0,
        level = 1,
        xp = 0,
        stats = stats,
        upgradeLevels = {},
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
    self.fireTimer = self.fireTimer - dt
end

-- Returns true if the damage was applied (not blocked by invulnerability).
function Player:takeDamage(amount)
    if self.invuln > 0 then return false end
    self.hp = max(0, self.hp - amount)
    self.invuln = config.player.invulnTime
    self.hurtFlash = 0.25
    return true
end

function Player:heal(amount)
    self.hp = min(self.stats.maxHp, self.hp + amount)
end

return Player
