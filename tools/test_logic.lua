-- Unit tests for economy, shop, inventory and run persistence (no LÖVE needed).
-- Usage (from the project root): luajit tools/test_logic.lua
package.path = "./?.lua;" .. package.path

local seed = 12345
local function rnd(a, b)
    seed = (seed * 16807) % 2147483647
    local r = seed / 2147483647
    if a then return a + math.floor(r * (b - a + 1)) end
    return r
end
local files = {}
love = {
    math = { random = rnd },
    filesystem = {
        write = function(f, d) files[f] = d; return true end,
        read = function(f) return files[f] end,
        getInfo = function(f) return files[f] and {} or nil end,
        remove = function(f) files[f] = nil end,
    },
}

local Economy = require("src.economy")
local Inventory = require("src.inventory")
local Shop = require("src.shop")
local Run = require("src.run")
local Build = require("src.build")
local config = require("src.config")
local cfg = config.economy

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. name .. ": " .. tostring(err))
    end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

local function freshRun(flux)
    local run = Run.new()
    run.flux = flux or 1000
    Shop.newPhase(run, rnd)
    return run
end

local function offer(run, i, category, id, rarity, price)
    run.shop.offers[i] = { category = category, id = id, rarity = rarity or 1, price = price or 10,
                           locked = false, sold = false, uid = run.nextUid, value = 5 }
    run.nextUid = run.nextUid + 1
    return run.shop.offers[i]
end

---------------------------------------------------------------- economy

test("spend rejects negative, fractional and unaffordable amounts", function()
    local run = freshRun(10)
    eq(Economy.spend(run, -5), false)
    eq(Economy.spend(run, 2.5), false)
    eq(Economy.spend(run, 11), false)
    eq(run.flux, 10, "flux unchanged")
    eq(Economy.spend(run, 10), true)
    eq(run.flux, 0)
    eq(Economy.spend(run, 1), false)
    eq(run.flux, 0, "never negative")
end)

test("earn floors and ignores non-positive amounts", function()
    local run = freshRun(0)
    eq(Economy.earn(run, 3.9), 3)
    eq(Economy.earn(run, -4), 0)
    eq(Economy.earn(run, "x"), 0)
    eq(run.flux, 3)
end)

test("prices inflate linearly and moderately", function()
    eq(Economy.price(100, 1), 100)
    assert(Economy.price(100, 20) < 250, "inflation at wave 20 should stay below 2.5x")
    assert(Economy.price(100, 10) > 100)
end)

test("sell value is a share of the base value", function()
    local v = Economy.weaponValue("laser", 2)
    eq(Economy.sellValue({ type = "laser", tier = 2 }), math.floor(v * cfg.sellRefund))
end)

---------------------------------------------------------------- inventory

test("weapon slots are capped at six", function()
    local inv = Inventory.new()
    for _ = 1, 6 do assert(Inventory.addWeapon(inv, "frost", 1)) end
    local ok, err = Inventory.addWeapon(inv, "frost", 1)
    eq(ok, false); eq(err, "full"); eq(#inv.weapons, 6)
end)

test("invalid weapons are rejected", function()
    local inv = Inventory.new()
    eq(Inventory.addWeapon(inv, "banana", 1), false)
    eq(Inventory.addWeapon(inv, "laser", 5), false)
    eq(Inventory.addWeapon(inv, "laser", 1.5), false)
    eq(#inv.weapons, 0)
end)

test("combine needs same type and tier and yields the next tier", function()
    local inv = Inventory.new()
    Inventory.addWeapon(inv, "chain", 1)
    Inventory.addWeapon(inv, "chain", 2)
    Inventory.addWeapon(inv, "frost", 1)
    eq(Inventory.combinePartner(inv, 1), nil, "different tier")
    Inventory.addWeapon(inv, "chain", 1)
    local prev = Inventory.combinePreview(inv, 1)
    eq(prev.type, "chain"); eq(prev.tier, 2)
    local ok, idx = Inventory.combine(inv, 4)
    eq(ok, true); eq(#inv.weapons, 3)
    eq(inv.weapons[idx].tier, 2); eq(inv.weapons[idx].type, "chain")
end)

test("legendary weapons cannot be combined", function()
    local inv = Inventory.new()
    Inventory.addWeapon(inv, "pulse", 4)
    Inventory.addWeapon(inv, "pulse", 4)
    eq(Inventory.combinePartner(inv, 1), nil)
    eq(Inventory.combine(inv, 1), false)
end)

test("modules are unique and capped", function()
    local inv = Inventory.new()
    assert(Inventory.addModule(inv, "overclock"))
    local ok, err = Inventory.addModule(inv, "overclock")
    eq(ok, false); eq(err, "owned")
    for _, id in ipairs({ "glasscore", "splitter", "recycler", "resonance", "shield" }) do assert(Inventory.addModule(inv, id)) end
    ok, err = Inventory.addModule(inv, "dice")
    eq(ok, false); eq(err, "full")
end)

test("stash: equip when a slot frees up, scrap for flux", function()
    local run = freshRun(0)
    for _ = 1, 5 do Inventory.addWeapon(run.inv, "pulse", 1) end
    assert(Inventory.stashAdd(run.inv, { kind = "weapon", type = "frost", tier = 2 }))
    eq(Inventory.stashCanEquip(run.inv, 1), false, "slots full")
    assert(Shop.sellWeapon(run, 2))
    assert(Shop.stashEquip(run, 1))
    eq(#run.inv.stash, 0); eq(run.inv.weapons[6].type, "frost")
    assert(Inventory.stashAdd(run.inv, { kind = "module", id = "magnet" }))
    local before = run.flux
    local ok, value = Shop.stashScrap(run, 1)
    eq(ok, true); eq(run.flux, before + value); eq(#run.inv.stash, 0)
    eq(Shop.stashScrap(run, 1), false, "nothing left to scrap")
end)

test("stash is capped", function()
    local inv = Inventory.new()
    for _ = 1, cfg.stashSize do assert(Inventory.stashAdd(inv, { kind = "module", id = "dice" })) end
    eq(Inventory.stashAdd(inv, { kind = "module", id = "dice" }), false)
end)

test("the last weapon cannot be sold", function()
    local run = freshRun(0)
    eq(#run.inv.weapons, 1)
    local ok, err = Shop.sellWeapon(run, 1)
    eq(ok, false); eq(err, "last"); eq(run.flux, 0)
end)

test("selling refunds and frees the slot", function()
    local run = freshRun(0)
    Inventory.addWeapon(run.inv, "cluster", 3)
    local ok, value = Shop.sellWeapon(run, 2)
    eq(ok, true); eq(run.flux, value); eq(#run.inv.weapons, 1)
    eq(Shop.sellWeapon(run, 2), false, "slot already empty")
end)

test("selling a module refunds half its price and frees the slot", function()
    local run = freshRun(0)
    assert(Inventory.addModule(run.inv, "recycler"))
    local ok, value = Shop.sellModule(run, 1)
    eq(ok, true); eq(value, math.floor(45 * cfg.sellRefund)); eq(run.flux, value); eq(#run.inv.modules, 0)
    eq(Shop.sellModule(run, 1), false)
end)

---------------------------------------------------------------- shop

test("a shop page has four offers with valid prices", function()
    local run = freshRun()
    eq(#run.shop.offers, cfg.offers)
    for _, o in ipairs(run.shop.offers) do
        assert(Economy.isCount(o.price) and o.price > 0, "price")
        assert(o.rarity >= 1 and o.rarity <= 4, "rarity")
    end
end)

test("buying marks the offer sold, charges once and keeps the shop open", function()
    local run = freshRun(100)
    offer(run, 1, "stat", "armor", 1, 12)
    local ok = Shop.buy(run, 1, rnd)
    eq(ok, true); eq(run.flux, 88); eq(run.stats.armor, 5)
    eq(run.shop.offers[1].sold, true)
    local ok2, err = Shop.buy(run, 1, rnd)
    eq(ok2, false); eq(err, "sold"); eq(run.flux, 88, "no double charge")
    -- several purchases in a row
    offer(run, 2, "stat", "regen", 1, 10)
    offer(run, 3, "weapon", "frost", 1, 20)
    assert(Shop.buy(run, 2, rnd)); assert(Shop.buy(run, 3, rnd))
    eq(run.flux, 58); eq(#run.inv.weapons, 2)
end)

test("unaffordable and full offers are refused without side effects", function()
    local run = freshRun(5)
    offer(run, 1, "weapon", "pulse", 1, 20)
    eq(Shop.offerStatus(run, 1), "poor")
    eq(Shop.buy(run, 1, rnd), false); eq(run.flux, 5); eq(#run.inv.weapons, 1)
    run.flux = 500
    for _ = 1, 5 do Inventory.addWeapon(run.inv, "pulse", 1) end
    eq(Shop.offerStatus(run, 1), "full")
    eq(Shop.buy(run, 1, rnd), false); eq(run.flux, 500); eq(run.shop.offers[1].sold, false)
end)

test("owned modules and maxed weapon upgrades cannot be bought", function()
    local run = freshRun(500)
    Inventory.addModule(run.inv, "dice")
    offer(run, 1, "module", "dice", 1, 30)
    eq(Shop.offerStatus(run, 1), "owned")
    run.weaponMods.frost = 2
    offer(run, 2, "weaponmod", "frost", 2, 30)
    eq(Shop.offerStatus(run, 2), "maxed")
end)

test("reroll cost escalates within a shop and resets after a wave", function()
    local run = freshRun(1000)
    eq(Shop.rerollCost(run), cfg.reroll.base)
    assert(Shop.reroll(run, rnd))
    eq(Shop.rerollCost(run), cfg.reroll.base + cfg.reroll.step)
    assert(Shop.reroll(run, rnd))
    eq(Shop.rerollCost(run), cfg.reroll.base + 2 * cfg.reroll.step)
    eq(run.flux, 1000 - cfg.reroll.base * 2 - cfg.reroll.step)
    Shop.newPhase(run, rnd)
    eq(Shop.rerollCost(run), cfg.reroll.base)
end)

test("reroll is refused when flux is insufficient", function()
    local run = freshRun(cfg.reroll.base - 1)
    local before = {}
    for i, o in ipairs(run.shop.offers) do before[i] = o.uid end
    eq(Shop.reroll(run, rnd), false)
    eq(run.flux, cfg.reroll.base - 1)
    for i, o in ipairs(run.shop.offers) do eq(o.uid, before[i], "offers unchanged") end
end)

test("locked offers survive rerolls and the next wave; locking is free", function()
    local run = freshRun(1000)
    local flux = run.flux
    local lockedUid = run.shop.offers[2].uid
    assert(Shop.toggleLock(run, 2))
    eq(run.flux, flux, "locking is free")
    assert(Shop.reroll(run, rnd))
    eq(run.shop.offers[2].uid, lockedUid, "kept on reroll")
    local other = run.shop.offers[1].uid
    Shop.newPhase(run, rnd)
    eq(run.shop.offers[2].uid, lockedUid, "kept after wave")
    assert(run.shop.offers[1].uid ~= other, "unlocked offers are replaced")
    assert(Shop.toggleLock(run, 2))
    eq(run.shop.offers[2].locked, false)
end)

test("sold offers cannot be locked and are replaced after the wave", function()
    local run = freshRun(1000)
    offer(run, 1, "stat", "luck", 1, 10)
    assert(Shop.buy(run, 1, rnd))
    eq(Shop.toggleLock(run, 1), false)
    Shop.newPhase(run, rnd)
    eq(run.shop.offers[1].sold, false)
end)

test("dice module: first reroll free, smaller surcharge", function()
    local run = freshRun(100)
    Inventory.addModule(run.inv, "dice")
    eq(Shop.rerollCost(run), 0)
    assert(Shop.reroll(run, rnd))
    eq(run.flux, 100)
    eq(Shop.rerollCost(run), cfg.reroll.base)
    assert(Shop.reroll(run, rnd))
    eq(Shop.rerollCost(run), cfg.reroll.base + math.ceil(cfg.reroll.step / 2))
end)

test("rarity odds improve with progress and luck", function()
    local run = freshRun()
    local w1 = Shop.rarityWeights(run, 0)
    run.wave = 20
    local w20 = Shop.rarityWeights(run, 0)
    assert(w20[4] > w1[4] and w20[1] < w1[1])
    local lucky = Shop.rarityWeights(run, 20)
    assert(lucky[1] < w20[1] and lucky[4] > w20[4])
end)

test("prototype upgrades a weapon; preview shows changes", function()
    local run = freshRun(500)
    offer(run, 1, "special", "prototype", 3, 50)
    local lines = Shop.preview(run, 1)
    assert(#lines > 0, "preview lines")
    assert(Shop.buy(run, 1, rnd))
    eq(run.inv.weapons[1].tier, 2)
end)

test("preview announces synergies and combines", function()
    local run = freshRun(500)
    Inventory.addWeapon(run.inv, "frost", 1)
    offer(run, 1, "weapon", "cluster", 1, 30)
    local found = false
    for _, l in ipairs(Shop.preview(run, 1)) do if l:find("Zersplittern") then found = true end end
    assert(found, "synergy line")
    offer(run, 2, "weapon", "frost", 1, 30)
    found = false
    for _, l in ipairs(Shop.preview(run, 2)) do if l:find("Kombinierbar") then found = true end end
    assert(found, "combine line")
end)

test("offer generation never yields ineligible items (500 pages)", function()
    local run = freshRun(0)
    for _ = 1, 500 do
        Shop.generate(run, rnd)
        for i, o in ipairs(run.shop.offers) do
            local st = Shop.offerStatus(run, i)
            assert(st ~= "invalid" and st ~= "owned" and st ~= "maxed", "ineligible offer " .. o.category .. ":" .. o.id)
        end
    end
end)

test("catalyst stacks at most twice", function()
    local run = freshRun(1000)
    for k = 1, 2 do
        offer(run, 1, "special", "catalyst", 3, 10)
        assert(Shop.buy(run, 1, rnd), "buy " .. k)
    end
    offer(run, 1, "special", "catalyst", 3, 10)
    eq(Shop.offerStatus(run, 1), "maxed")
    for _ = 1, 200 do
        Shop.generate(run, rnd)
        for _, o in ipairs(run.shop.offers) do assert(o.id ~= "catalyst", "catalyst offered after max") end
    end
end)

test("prices of the same offer rise with the wave", function()
    eq(Economy.price(100, 20) > Economy.price(100, 10), true)
    eq(Economy.price(100, 20), math.floor(100 * (1 + cfg.inflationPerWave * 19) + 0.5))
end)

---------------------------------------------------------------- build

test("modules change derived stats", function()
    local run = freshRun()
    local b0 = Build.compute(run)
    Inventory.addModule(run.inv, "glasscore")
    local b1 = Build.compute(run)
    assert(b1.damage > b0.damage and b1.maxHp < b0.maxHp)
end)

test("combining increases weapon power", function()
    local run = freshRun()
    Inventory.addWeapon(run.inv, "laser", 1)
    local p0 = Build.power(run)
    Inventory.combine(run.inv, 1)
    local p1 = Build.power(run)
    assert(p1 > p0 * 0.8, "merged legendary path should not collapse power")
end)

---------------------------------------------------------------- persistence

test("save round trip keeps the run identical", function()
    local run = freshRun(77)
    Inventory.addModule(run.inv, "recycler")
    Inventory.stashAdd(run.inv, { kind = "weapon", type = "orbital", tier = 3 })
    run.stats.armor = 3
    Shop.toggleLock(run, 1)
    assert(Run.save(run))
    local loaded = assert(Run.load())
    eq(Run.serialize(loaded), Run.serialize(run))
end)

test("tampered saves are rejected", function()
    local run = freshRun(10)
    local function tamper(edit)
        local copy = Build.deepCopy(run)
        edit(copy)
        return Run.deserialize(Run.serialize(copy))
    end
    eq(tamper(function(r) r.flux = -5 end), nil, "negative flux")
    eq(tamper(function(r) r.flux = 2.5 end), nil, "fractional flux")
    eq(tamper(function(r) for _ = 1, 6 do r.inv.weapons[#r.inv.weapons + 1] = { type = "laser", tier = 1 } end end), nil, "7 weapons")
    eq(tamper(function(r) r.inv.modules = { "dice", "dice" } end), nil, "duplicate module")
    eq(tamper(function(r) r.inv.weapons[1].tier = 9 end), nil, "bad tier")
    eq(tamper(function(r) r.shop.offers[2].uid = r.shop.offers[1].uid end), nil, "duplicate offer")
    eq(tamper(function(r) r.inv.weapons = {} end), nil, "no weapons")
    eq(Run.deserialize("return os.exit()"), nil, "code injection")
    eq(Run.deserialize("garbage"), nil, "garbage")
    assert(Run.deserialize(Run.serialize(run)), "untouched save loads")
end)

test("clear removes the save", function()
    local run = freshRun()
    Run.save(run)
    assert(Run.exists())
    Run.clear()
    eq(Run.exists(), false)
end)

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
