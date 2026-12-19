-- Flux currency: earning, spending, prices. Every spend is validated;
-- the balance can never become negative or fractional.
local config = require("src.config")
local W = require("src.data.weapons")

local floor, max, min = math.floor, math.max, math.min
local cfg = config.economy

local Economy = {}

local function isCount(v)
    return type(v) == "number" and v >= 0 and v == floor(v) and v < 1e9
end
Economy.isCount = isCount

function Economy.canAfford(run, cost)
    return isCount(cost) and run.flux >= cost
end

-- Returns true or false, reason ("invalid" | "poor").
function Economy.spend(run, cost)
    if not isCount(cost) then return false, "invalid" end
    if run.flux < cost then return false, "poor" end
    run.flux = run.flux - cost
    run.spent = run.spent + cost
    return true
end

-- Adds a whole amount (fractions are floored). Returns the amount added.
function Economy.earn(run, amount)
    amount = floor(tonumber(amount) or 0)
    if amount <= 0 then return 0 end
    run.flux = run.flux + amount
    run.earned = run.earned + amount
    return amount
end

function Economy.inflation(wave)
    return 1 + cfg.inflationPerWave * (wave - 1)
end

function Economy.price(base, wave)
    return max(1, floor(base * Economy.inflation(wave) + 0.5))
end

function Economy.weaponValue(typeId, tier)
    return floor(W.types[typeId].price * cfg.weaponRarityPrice[tier] + 0.5)
end

function Economy.sellValue(weapon)
    return max(1, floor(Economy.weaponValue(weapon.type, weapon.tier) * cfg.sellRefund))
end

function Economy.scrapValue(item)
    local Items = require("src.data.items")
    local value = item.kind == "weapon" and Economy.weaponValue(item.type, item.tier) or Items.modules[item.id].price
    return max(1, floor(value * cfg.scrapRefund))
end

-- Reward for clearing wave `wave` (before interest).
function Economy.waveReward(wave, bossKilled)
    return cfg.waveBonusBase + cfg.waveBonusPerWave * wave + (bossKilled and cfg.bossBonus or 0)
end

function Economy.interest(run)
    return min(25, floor(run.flux * 0.1))
end

return Economy
