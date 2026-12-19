-- Upgrade selection and application. Definitions live in config.upgrades.
local config = require("src.config")

local random = love.math.random

local Upgrades = {}

function Upgrades.available(levels)
    local list = {}
    for _, u in ipairs(config.upgrades) do
        if not u.maxLevel or (levels[u.id] or 0) < u.maxLevel then
            list[#list + 1] = u
        end
    end
    return list
end

-- Returns up to n distinct random upgrades.
function Upgrades.roll(levels, n)
    local pool = Upgrades.available(levels)
    for i = #pool, 2, -1 do
        local j = random(i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local out = {}
    for i = 1, math.min(n, #pool) do out[i] = pool[i] end
    return out
end

function Upgrades.apply(player, u)
    local s = player.stats
    if u.mult then s[u.stat] = s[u.stat] * u.mult end
    if u.add then s[u.stat] = s[u.stat] + u.add end
    if u.heal then player:heal(u.heal) end
    player.upgradeLevels[u.id] = (player.upgradeLevels[u.id] or 0) + 1
end

return Upgrades
