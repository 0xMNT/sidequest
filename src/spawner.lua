-- Wave-based enemy spawning. One spawner per wave; values come from src/data/waves.lua.
local Enemy = require("src.enemy")

local cos, sin, min, pi = math.cos, math.sin, math.min, math.pi
local random = love.math.random

local Spawner = {}
Spawner.__index = Spawner

function Spawner.new(def)
    return setmetatable({ def = def, timer = 0.6, burstTimer = def.burstEvery * 0.6 }, Spawner)
end

function Spawner:pickType()
    local weights = self.def.weights
    local total = 0
    for _, w in pairs(weights) do total = total + w end
    local r = random() * total
    for id, w in pairs(weights) do
        r = r - w
        if r <= 0 then return id end
    end
    return (next(weights))
end

-- progress: 0..1 through the wave (spawns get denser towards the end).
-- Returns new enemies on a circle of `radius` around (cx, cy), and true for a burst.
function Spawner:update(dt, progress, count, cx, cy, radius)
    local def = self.def
    local out, burst = {}, false
    local cap = def.maxEnemies
    local interval = def.spawnInterval * (1.3 - 0.5 * min(1, progress))

    self.timer = self.timer - dt
    while self.timer <= 0 do
        self.timer = self.timer + interval
        if count + #out < cap then
            local a = random() * 2 * pi
            out[#out + 1] = Enemy.new(self:pickType(), cx + cos(a) * radius, cy + sin(a) * radius, def)
        end
    end

    self.burstTimer = self.burstTimer - dt
    if self.burstTimer <= 0 then
        self.burstTimer = def.burstEvery
        burst = true
        local n = def.burstSize
        local offset = random() * 2 * pi
        for i = 1, n do
            if count + #out >= cap then break end
            local a = offset + i / n * 2 * pi
            local r = radius * (1 + random() * 0.1)
            out[#out + 1] = Enemy.new(def.burstType, cx + cos(a) * r, cy + sin(a) * r, def)
        end
    end

    return out, burst
end

return Spawner
