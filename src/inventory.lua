-- Weapon slots, module slots and the stash for finds that do not fit.
-- Pure data operations with validation; no currency handling here.
local config = require("src.config")
local W = require("src.data.weapons")
local Items = require("src.data.items")

local cfg = config.economy

local Inventory = {}

function Inventory.new()
    return { weapons = {}, modules = {}, stash = {}, version = 0 }
end

local function touch(inv) inv.version = inv.version + 1 end

function Inventory.validWeapon(typeId, tier)
    return W.types[typeId] ~= nil and type(tier) == "number" and tier >= 1 and tier <= 4 and tier == math.floor(tier)
end

function Inventory.hasWeaponSlot(inv)
    return #inv.weapons < cfg.weaponSlots
end

function Inventory.addWeapon(inv, typeId, tier)
    if not Inventory.validWeapon(typeId, tier) then return false, "invalid" end
    if not Inventory.hasWeaponSlot(inv) then return false, "full" end
    inv.weapons[#inv.weapons + 1] = { type = typeId, tier = tier }
    touch(inv)
    return true, #inv.weapons
end

function Inventory.removeWeapon(inv, i)
    local w = inv.weapons[i]
    if not w then return nil end
    table.remove(inv.weapons, i)
    touch(inv)
    return w
end

-- Index of another weapon with the same type and tier, if a combine is possible.
function Inventory.combinePartner(inv, i)
    local w = inv.weapons[i]
    if not w or w.tier >= 4 then return nil end
    for j, o in ipairs(inv.weapons) do
        if j ~= i and o.type == w.type and o.tier == w.tier then return j end
    end
    return nil
end

function Inventory.combinePreview(inv, i)
    local w = inv.weapons[i]
    if not w or not Inventory.combinePartner(inv, i) then return nil end
    return { type = w.type, tier = w.tier + 1 }
end

-- Merges weapon i with its partner into one weapon of the next tier.
-- Returns true and the new index of the merged weapon.
function Inventory.combine(inv, i)
    local j = Inventory.combinePartner(inv, i)
    if not j then return false, "nopartner" end
    inv.weapons[i].tier = inv.weapons[i].tier + 1
    table.remove(inv.weapons, j)
    touch(inv)
    return true, (j < i) and i - 1 or i
end

-- Any weapon with a combine partner (used for hints and the bot).
function Inventory.anyCombine(inv)
    for i = 1, #inv.weapons do
        if Inventory.combinePartner(inv, i) then return i end
    end
    return nil
end

function Inventory.hasModule(inv, id)
    for _, m in ipairs(inv.modules) do
        if m == id then return true end
    end
    return false
end

function Inventory.canAddModule(inv, id)
    if not Items.modules[id] then return false, "invalid" end
    if Inventory.hasModule(inv, id) then return false, "owned" end
    if #inv.modules >= cfg.moduleSlots then return false, "full" end
    return true
end

function Inventory.addModule(inv, id)
    local ok, err = Inventory.canAddModule(inv, id)
    if not ok then return false, err end
    inv.modules[#inv.modules + 1] = id
    touch(inv)
    return true
end

function Inventory.removeModule(inv, i)
    local m = inv.modules[i]
    if not m then return nil end
    table.remove(inv.modules, i)
    touch(inv)
    return m
end

---------------------------------------------------------------- stash

function Inventory.stashAdd(inv, item)
    if #inv.stash >= cfg.stashSize then return false, "full" end
    inv.stash[#inv.stash + 1] = item
    touch(inv)
    return true
end

function Inventory.stashRemove(inv, k)
    local item = inv.stash[k]
    if not item then return nil end
    table.remove(inv.stash, k)
    touch(inv)
    return item
end

-- Whether a stashed item could be equipped right now.
function Inventory.stashCanEquip(inv, k)
    local item = inv.stash[k]
    if not item then return false, "invalid" end
    if item.kind == "weapon" then
        if not Inventory.hasWeaponSlot(inv) then return false, "full" end
        return true
    end
    return Inventory.canAddModule(inv, item.id)
end

function Inventory.stashEquip(inv, k)
    local ok, err = Inventory.stashCanEquip(inv, k)
    if not ok then return false, err end
    local item = Inventory.stashRemove(inv, k)
    if item.kind == "weapon" then
        return Inventory.addWeapon(inv, item.type, item.tier)
    end
    return Inventory.addModule(inv, item.id)
end

return Inventory
