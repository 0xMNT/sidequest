-- Run state: creation, validation and persistence.
-- A run is saved at the start of every shop phase and loaded from the menu.
local config = require("src.config")
local W = require("src.data.weapons")
local Items = require("src.data.items")
local Inventory = require("src.inventory")
local Economy = require("src.economy")

local cfg = config.economy

local Run = {}

Run.FILE = "run.lua"
Run.VERSION = 1

function Run.new()
    local run = {
        version = Run.VERSION,
        wave = 1,
        flux = cfg.startFlux, earned = 0, spent = 0,
        hp = nil, -- nil = full
        inv = Inventory.new(),
        stats = {}, weaponMods = {}, specials = {},
        shop = { offers = {}, rerolls = 0, freeUsed = false },
        nextUid = 1,
        kills = 0, bossesKilled = 0, bought = 0, rerolled = 0,
    }
    Inventory.addWeapon(run.inv, "laser", 1)
    return run
end

---------------------------------------------------------------- validation

local function isNum(v) return type(v) == "number" and v == v and v > -1e9 and v < 1e9 end

-- Returns true, or false and a reason. Rejects anything a buggy or edited save could break.
function Run.validate(run)
    if type(run) ~= "table" then return false, "not a table" end
    if run.version ~= Run.VERSION then return false, "version" end
    if not (isNum(run.wave) and run.wave >= 1 and run.wave <= 20 and run.wave % 1 == 0) then return false, "wave" end
    for _, k in ipairs({ "flux", "earned", "spent", "nextUid", "kills", "bossesKilled", "bought", "rerolled" }) do
        if not Economy.isCount(run[k]) then return false, k end
    end
    if run.hp ~= nil and not (isNum(run.hp) and run.hp > 0) then return false, "hp" end
    local inv = run.inv
    if type(inv) ~= "table" or type(inv.weapons) ~= "table" or type(inv.modules) ~= "table"
        or type(inv.stash) ~= "table" or not isNum(inv.version) then
        return false, "inventory"
    end
    if #inv.weapons < 1 or #inv.weapons > cfg.weaponSlots then return false, "weapon count" end
    for _, w in ipairs(inv.weapons) do
        if type(w) ~= "table" or not Inventory.validWeapon(w.type, w.tier) then return false, "weapon" end
    end
    if #inv.modules > cfg.moduleSlots then return false, "module count" end
    local seen = {}
    for _, m in ipairs(inv.modules) do
        if not Items.modules[m] or seen[m] then return false, "module" end
        seen[m] = true
    end
    if #inv.stash > cfg.stashSize then return false, "stash count" end
    for _, it in ipairs(inv.stash) do
        if type(it) ~= "table" then return false, "stash" end
        if it.kind == "weapon" then
            if not Inventory.validWeapon(it.type, it.tier) then return false, "stash weapon" end
        elseif it.kind ~= "module" or not Items.modules[it.id] then
            return false, "stash item"
        end
    end
    for k, v in pairs(run.stats) do
        if not Items.stats[k] or not isNum(v) or v < 0 then return false, "stats" end
    end
    for k, v in pairs(run.weaponMods) do
        if not Items.weaponMods[k] or not Economy.isCount(v) or v > Items.weaponMods[k].maxLevel then
            return false, "weaponMods"
        end
    end
    for k, v in pairs(run.specials) do
        local def = Items.specials[k]
        if not def or not Economy.isCount(v) or (def.maxStacks and v > def.maxStacks) then return false, "specials" end
    end
    local shop = run.shop
    if type(shop) ~= "table" or type(shop.offers) ~= "table" or not Economy.isCount(shop.rerolls) then
        return false, "shop"
    end
    if #shop.offers > cfg.offers then return false, "offer count" end
    local uids = {}
    for _, o in ipairs(shop.offers) do
        if type(o) ~= "table" or not Economy.isCount(o.price) or type(o.locked) ~= "boolean"
            or type(o.sold) ~= "boolean" or not Economy.isCount(o.uid) or uids[o.uid] then
            return false, "offer"
        end
        uids[o.uid] = true
        local c = o.category
        local okId = (c == "weapon" and W.types[o.id]) or (c == "stat" and Items.stats[o.id])
            or (c == "weaponmod" and Items.weaponMods[o.id]) or (c == "module" and Items.modules[o.id])
            or (c == "special" and Items.specials[o.id])
        if not okId or not (isNum(o.rarity) and o.rarity >= 1 and o.rarity <= 4) then return false, "offer item" end
    end
    return true
end

---------------------------------------------------------------- serialization

local function serialize(v, out)
    local t = type(v)
    if t == "number" then
        out[#out + 1] = string.format("%.17g", v)
    elseif t == "string" then
        out[#out + 1] = string.format("%q", v)
    elseif t == "boolean" then
        out[#out + 1] = tostring(v)
    elseif t == "table" then
        out[#out + 1] = "{"
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        for _, k in ipairs(keys) do
            if type(k) == "number" then
                out[#out + 1] = "[" .. string.format("%.17g", k) .. "]="
            else
                out[#out + 1] = "[" .. string.format("%q", k) .. "]="
            end
            serialize(v[k], out)
            out[#out + 1] = ","
        end
        out[#out + 1] = "}"
    else
        error("cannot serialize " .. t)
    end
end

function Run.serialize(run)
    local out = { "return " }
    serialize(run, out)
    return table.concat(out)
end

-- Parses a saved run in an empty environment and validates it.
function Run.deserialize(str)
    if type(str) ~= "string" or #str > 200000 or not str:find("^return {") then return nil, "format" end
    local fn
    if setfenv then
        fn = loadstring(str, "run")
        if fn then setfenv(fn, {}) end
    else
        fn = load(str, "run", "t", {})
    end
    if not fn then return nil, "syntax" end
    local ok, run = pcall(fn)
    if not ok then return nil, "eval" end
    local valid, err = Run.validate(run)
    if not valid then return nil, err end
    return run
end

function Run.save(run)
    return love.filesystem.write(Run.FILE, Run.serialize(run))
end

function Run.exists()
    return love.filesystem.getInfo(Run.FILE) ~= nil
end

function Run.load()
    if not Run.exists() then return nil, "missing" end
    local str = love.filesystem.read(Run.FILE)
    return Run.deserialize(str)
end

function Run.clear()
    if Run.exists() then love.filesystem.remove(Run.FILE) end
end

return Run
