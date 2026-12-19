-- Small animation helpers: damped springs and easing.
local Tween = {}

local Spring = {}
Spring.__index = Spring

-- stiffness: how fast it pulls; damping: how fast it settles (critical ~ 2*sqrt(k))
function Tween.spring(value, stiffness, damping)
    return setmetatable({ x = value, v = 0, target = value, k = stiffness or 170, d = damping or 18 }, Spring)
end

function Spring:update(dt)
    -- semi-implicit Euler in small steps: stable for any frame rate
    local steps = math.ceil(dt / (1 / 120))
    local h = dt / steps
    for _ = 1, steps do
        local a = (self.target - self.x) * self.k - self.v * self.d
        self.v = self.v + a * h
        self.x = self.x + self.v * h
    end
    return self.x
end

function Spring:set(value)
    self.x, self.v, self.target = value, 0, value
end

function Spring:kick(velocity)
    self.v = self.v + velocity
end

function Tween.approach(x, target, rate, dt)
    return x + (target - x) * (1 - math.exp(-rate * dt))
end

function Tween.outBack(t)
    local c = 1.70158
    t = t - 1
    return 1 + (c + 1) * t * t * t + c * t * t
end

function Tween.outCubic(t)
    t = 1 - t
    return 1 - t * t * t
end

return Tween
