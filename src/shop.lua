-- Upgrade shop: offer generation, rarity odds, rerolls, locks, purchases and
-- inventory transactions (sell, combine, stash). Every transaction is
-- validated before anything changes; failures leave the run untouched.
local config = require("src.config")
local W = require("src.data.weapons")
local Items = require("src.data.items")
local Economy = require("src.economy")
local Inventory = require("src.inventory")
local Build = require("src.build")

local floor, max, min = math.floor, math.max, math.min
local cfg = config.economy

local Shop = {}

local defaultRandom = function(a, b)
    if a then return love.math.random(a, b) end
    return love.math.random()
end

---------------------------------------------------------------- odds

-- Rarity weights for the current wave and luck (index 1..4).
function Shop.rarityWeights(run, luck)
    local k = (min(run.wave, 20) - 1) / 19
    local w = {}
    for i = 1, 4 do w[i] = cfg.rarityStart[i] + (cfg.rarityEnd[i] - cfg.rarityStart[i]) * k end
    local shift = min(0.6, (luck or 0) * cfg.luckShift) * w[1]
    w[1] = w[1] - shift
    w[2], w[3], w[4] = w[2] + shift * 0.5, w[3] + shift * 0.35, w[4] + shift * 0.15
    return w
end

local function pickWeighted(weights, rnd)
    local total = 0
    for _, v in pairs(weights) do total = total + v end
    local r = rnd() * total
    for k, v in pairs(weights) do
        r = r - v
        if r <= 0 then return k end
    end
    return next(weights)
end

local function pickList(list, rnd)
    return list[floor(rnd() * #list) + 1]
end

local function upgradableWeapon(run)
    for _, w in ipairs(run.inv.weapons) do
        if w.tier < 4 then return true end
    end
    return false
end

local function eligibleWeaponMods(run)
    local list, seen = {}, {}
    for _, w in ipairs(run.inv.weapons) do
        local mod = Items.weaponMods[w.type]
        if not seen[w.type] and (run.weaponMods[w.type] or 0) < mod.maxLevel then
            list[#list + 1] = w.type
            seen[w.type] = true
        end
    end
    return list
end

local function eligibleModules(run)
    local list = {}
    for _, id in ipairs(Items.moduleOrder) do
        if not Inventory.hasModule(run.inv, id) then list[#list + 1] = id end
    end
    return list
end

local function eligibleSpecials(run)
    local list = {}
    for _, id in ipairs(Items.specialOrder) do
        local ok = true
        local def = Items.specials[id]
        if def.maxStacks and (run.specials[id] or 0) >= def.maxStacks then ok = false end
        if id == "phoenix" and (run.specials.phoenix or 0) > 0 then ok = false end
        if id == "prototype" and not upgradableWeapon(run) then ok = false end
        if ok then list[#list + 1] = id end
    end
    return list
end

---------------------------------------------------------------- offers

local function statValue(id, rarity)
    local def = Items.stats[id]
    local v = def.base * Items.rarityValue[rarity]
    if id == "regen" then return floor(v * 10 + 0.5) / 10 end
    return floor(v + 0.5)
end

local function makeOffer(run, rnd)
    local b = Build.compute(run)
    local weights = {}
    for k, v in pairs(cfg.categoryWeights) do weights[k] = v end
    local mods, modules, specials = eligibleWeaponMods(run), eligibleModules(run), eligibleSpecials(run)
    if #mods == 0 then weights.weaponmod = nil end
    if #modules == 0 then weights.module = nil end
    if #specials == 0 then weights.special = nil end

    local category = pickWeighted(weights, rnd)
    local rarity = pickWeighted(Shop.rarityWeights(run, b.luck), rnd)
    local o = { category = category, rarity = rarity, locked = false, sold = false }
    if category == "weapon" then
        o.id = pickList(W.order, rnd)
        o.price = Economy.price(Economy.weaponValue(o.id, rarity), run.wave)
    elseif category == "stat" then
        o.id = pickList(Items.statOrder, rnd)
        o.value = statValue(o.id, rarity)
        o.price = Economy.price(cfg.statBasePrice * cfg.statRarityPrice[rarity], run.wave)
    elseif category == "weaponmod" then
        o.id = pickList(mods, rnd)
        o.rarity = W.tierIndex[Items.weaponModRarity]
        o.price = Economy.price(Items.weaponModPrice * (1 + 0.5 * (run.weaponMods[o.id] or 0)), run.wave)
    elseif category == "module" then
        o.id = pickList(modules, rnd)
        o.rarity = W.tierIndex[Items.modules[o.id].rarity]
        o.price = Economy.price(Items.modules[o.id].price, run.wave)
    else
        o.id = pickList(specials, rnd)
        o.rarity = W.tierIndex[Items.specials[o.id].rarity]
        o.price = Economy.price(Items.specials[o.id].price, run.wave)
    end
    o.uid = run.nextUid
    run.nextUid = run.nextUid + 1
    return o
end

local function sameOffer(a, b)
    return a and b and a.category == b.category and a.id == b.id and a.rarity == b.rarity
end

-- Fills every slot that is not a locked, unsold offer.
function Shop.generate(run, rnd)
    rnd = rnd or defaultRandom
    local offers = run.shop.offers
    for i = 1, cfg.offers do
        local cur = offers[i]
        if not (cur and cur.locked and not cur.sold) then
            local o
            for _ = 1, 8 do -- avoid identical offers on one page
                o = makeOffer(run, rnd)
                local dup = false
                for j = 1, cfg.offers do
                    if j ~= i and sameOffer(offers[j], o) and not offers[j].sold then dup = true end
                end
                if not dup then break end
            end
            offers[i] = o
        end
    end
end

-- Status of offer i: ok | sold | poor | full | owned | maxed | invalid
function Shop.offerStatus(run, i)
    local o = run.shop.offers[i]
    if not o then return "invalid" end
    if o.sold then return "sold" end
    if o.category == "weapon" and not Inventory.hasWeaponSlot(run.inv) then return "full" end
    if o.category == "module" then
        local ok, err = Inventory.canAddModule(run.inv, o.id)
        if not ok then return err end
    end
    if o.category == "weaponmod" and (run.weaponMods[o.id] or 0) >= Items.weaponMods[o.id].maxLevel then
        return "maxed"
    end
    if o.category == "special" then
        if o.id == "phoenix" and (run.specials.phoenix or 0) > 0 then return "owned" end
        local def = Items.specials[o.id]
        if def.maxStacks and (run.specials[o.id] or 0) >= def.maxStacks then return "maxed" end
        if o.id == "prototype" and not upgradableWeapon(run) then return "invalid" end
    end
    if not Economy.canAfford(run, o.price) then return "poor" end
    return "ok"
end

-- Applies an offer's effect to a run (no payment, no validation).
local function applyOffer(run, o, rnd)
    if o.category == "weapon" then
        return Inventory.addWeapon(run.inv, o.id, o.rarity)
    elseif o.category == "stat" then
        run.stats[o.id] = (run.stats[o.id] or 0) + o.value
    elseif o.category == "weaponmod" then
        run.weaponMods[o.id] = (run.weaponMods[o.id] or 0) + 1
        run.inv.version = run.inv.version + 1
    elseif o.category == "module" then
        return Inventory.addModule(run.inv, o.id)
    elseif o.id == "prototype" then
        local list = {}
        for i, w in ipairs(run.inv.weapons) do
            if w.tier < 4 then list[#list + 1] = i end
        end
        if #list == 0 then return false end
        local w = run.inv.weapons[list[floor((rnd or defaultRandom)() * #list) + 1]]
        w.tier = w.tier + 1
        run.inv.version = run.inv.version + 1
    else
        run.specials[o.id] = (run.specials[o.id] or 0) + 1
    end
    return true
end
Shop.applyOffer = applyOffer

-- Buys offer i. The shop stays open; the offer is marked as sold.
function Shop.buy(run, i, rnd)
    local status = Shop.offerStatus(run, i)
    if status ~= "ok" then return false, status end
    local o = run.shop.offers[i]
    local ok, err = Economy.spend(run, o.price)
    if not ok then return false, err end
    applyOffer(run, o, rnd)
    o.sold, o.locked = true, false
    run.bought = run.bought + 1
    return true, o
end

function Shop.toggleLock(run, i)
    local o = run.shop.offers[i]
    if not o or o.sold then return false end
    o.locked = not o.locked
    return true, o.locked
end

function Shop.rerollCost(run)
    local hasDice = Inventory.hasModule(run.inv, "dice")
    if hasDice and not run.shop.freeUsed then return 0 end
    local step = hasDice and math.ceil(cfg.reroll.step / 2) or cfg.reroll.step
    return cfg.reroll.base + step * run.shop.rerolls
end

function Shop.reroll(run, rnd)
    local cost = Shop.rerollCost(run)
    local ok, err = Economy.spend(run, cost)
    if not ok then return false, err end
    if cost == 0 then
        run.shop.freeUsed = true
    else
        run.shop.rerolls = run.shop.rerolls + 1
    end
    run.rerolled = run.rerolled + 1
    Shop.generate(run, rnd)
    return true, cost
end

-- New shop phase after a wave: reroll surcharge resets, locked offers stay.
function Shop.newPhase(run, rnd)
    run.shop.rerolls = 0
    run.shop.freeUsed = false
    Shop.generate(run, rnd)
end

-- Like Build.diff for offer i.
function Shop.preview(run, i)
    local o = run.shop.offers[i]
    if not o or o.sold then return {} end
    local lines = Build.diff(run, function(copy) return applyOffer(copy, Build.deepCopy(o), function() return 0 end) end)
    if o.category == "weapon" then
        for _, w in ipairs(run.inv.weapons) do
            if w.type == o.id and w.tier == o.rarity and o.rarity < 4 then
                lines[#lines + 1] = "Kombinierbar mit vorhandener Waffe"
                break
            end
        end
    end
    return lines
end

---------------------------------------------------------------- inventory transactions

function Shop.sellWeapon(run, i)
    local w = run.inv.weapons[i]
    if not w then return false, "invalid" end
    if #run.inv.weapons <= 1 then return false, "last" end -- never leave the player unarmed
    local value = Economy.sellValue(w)
    Inventory.removeWeapon(run.inv, i)
    Economy.earn(run, value)
    return true, value
end

function Shop.sellModule(run, i)
    local id = run.inv.modules[i]
    if not id then return false, "invalid" end
    local value = max(1, floor(Items.modules[id].price * cfg.sellRefund))
    Inventory.removeModule(run.inv, i)
    Economy.earn(run, value)
    return true, value
end

function Shop.combine(run, i)
    return Inventory.combine(run.inv, i)
end

function Shop.stashEquip(run, k)
    return Inventory.stashEquip(run.inv, k)
end

function Shop.stashScrap(run, k)
    local item = run.inv.stash[k]
    if not item then return false, "invalid" end
    local value = Economy.scrapValue(item)
    Inventory.stashRemove(run.inv, k)
    Economy.earn(run, value)
    return true, value
end

return Shop
