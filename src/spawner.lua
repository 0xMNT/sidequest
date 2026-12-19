-- Time-based enemy spawning. Difficulty grows with elapsed time.
local config = require("src.config")
local Enemy = require("src.enemy")

local cos, sin, min, floor, pi = math.cos, math.sin, math.min, math.floor, math.pi
local random = love.math.random
local cfg = config.spawner

local Spawner = {}
Spawner.__index = Spawner

function Spawner.new()
    return setmetatable({ timer = 0.5, burstTimer = cfg.burstEvery }, Spawner)
end

function Spawner:interval(t)
    local k = min(t / config.winTime, 1)
    return cfg.startInterval * (cfg.endInterval / cfg.startInterval) ^ k
end

function Spawner:scaling(t)
    local minutes = t / 60
    local hp = 1 + cfg.hpGrowthPerMinute * minutes + cfg.hpGrowthQuadratic * minutes * minutes
    return hp, 1 + cfg.speedGrowthPerMinute * minutes
end

function Spawner:phase(t)
    local current = cfg.phases[1]
    for _, ph in ipairs(cfg.phases) do
        if t >= ph.time then current = ph end
    end
    return current
end

function Spawner:pickType(t)
    local weights = self:phase(t).weights
    local total = 0
    for _, w in pairs(weights) do total = total + w end
    local r = random() * total
    for id, w in pairs(weights) do
        r = r - w
        if r <= 0 then return id end
    end
    return (next(weights))
end

-- Returns a list of new enemies placed on a circle of `radius` around (cx, cy),
-- and true if this update spawned a burst (enemy ring).
function Spawner:update(dt, t, count, cx, cy, radius)
    local out, burst = {}, false
    local hpScale, speedScale = self:scaling(t)
    local cap = cfg.maxEnemies

    self.timer = self.timer - dt
    while self.timer <= 0 do
        self.timer = self.timer + self:interval(t)
        if count + #out < cap then
            local a = random() * 2 * pi
            out[#out + 1] = Enemy.new(self:pickType(t), cx + cos(a) * radius, cy + sin(a) * radius,
                hpScale, speedScale)
        end
    end

    self.burstTimer = self.burstTimer - dt
    if self.burstTimer <= 0 then
        self.burstTimer = cfg.burstEvery
        burst = true
        local n = cfg.burstSize + floor(t / 60 * cfg.burstGrowthPerMinute)
        local typeId = self:phase(t).burst
        local offset = random() * 2 * pi
        for i = 1, n do
            if count + #out >= cap then break end
            local a = offset + i / n * 2 * pi
            local r = radius * (1 + random() * 0.1)
            out[#out + 1] = Enemy.new(typeId, cx + cos(a) * r, cy + sin(a) * r, hpScale, speedScale)
        end
    end

    return out, burst
end

return Spawner
