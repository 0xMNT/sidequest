-- Build aggregation: turns the run (stats, modules, specials, weapons) into
-- effective player and weapon values. Also previews what an offer changes.
local W = require("src.data.weapons")
local Items = require("src.data.items")

local max, floor = math.max, math.floor

local Build = {}

-- Element synergies: real mechanical changes, implemented in src/combat.lua.
Build.SYNERGIES = {
    { id = "shatter", name = "Zersplittern", needs = { "frost", "cluster" }, label = "Eis + Explosion",
      desc = "Explosionen zersplittern gefrorene Gegner in Eissplitter (tötet unter 35 % LP)." },
    { id = "wildfire", name = "Flächenbrand", needs = { "laser", "cluster" }, label = "Feuer + Explosion",
      desc = "Brennende Gegner explodieren beim Tod und entzünden ihre Umgebung." },
    { id = "superconductor", name = "Supraleiter", needs = { "frost", "chain" }, label = "Eis + Blitz",
      desc = "Kettenblitze springen 2-mal weiter und doppelt so weit von unterkühlten Gegnern." },
    { id = "lattice", name = "Strahlengitter", needs = { "laser", "orbital" }, label = "Laser + Orbital",
      desc = "Laserstrahlen verbinden deine Satelliten und schneiden durch Gegner." },
}

local BASE = { maxHp = 100, regen = 0, armor = 0, speed = 200, damage = 1, attackSpeed = 1, area = 1,
               pickup = 130, luck = 0, fluxMult = 1 }

function Build.compute(run)
    local b = {}
    for k, v in pairs(BASE) do b[k] = v end
    local s = run.stats
    b.maxHp = b.maxHp + (s.maxHp or 0)
    b.regen = b.regen + (s.regen or 0)
    b.armor = b.armor + (s.armor or 0)
    b.speed = b.speed * (1 + (s.speed or 0) / 100)
    b.damage = b.damage * (1 + (s.damage or 0) / 100)
    b.attackSpeed = b.attackSpeed * (1 + (s.attackSpeed or 0) / 100)
    b.area = b.area * (1 + (s.area or 0) / 100)
    b.pickup = b.pickup * (1 + (s.pickup or 0) / 100)
    b.luck = b.luck + (s.luck or 0)

    local sp = run.specials
    b.maxHp = b.maxHp + 20 * (sp.nanoarmor or 0)
    b.armor = b.armor + 2 * (sp.nanoarmor or 0)
    b.fluxMult = b.fluxMult + 0.2 * (sp.catalyst or 0)
    b.phoenix = sp.phoenix or 0

    b.modules = {}
    for _, m in ipairs(run.inv.modules) do b.modules[m] = true end
    if b.modules.overclock then b.attackSpeed, b.damage = b.attackSpeed * 1.3, b.damage * 0.88 end
    if b.modules.glasscore then b.damage, b.maxHp = b.damage * 1.4, b.maxHp * 0.7 end
    if b.modules.magnet then b.pickup = b.pickup * 1.6 end
    b.maxHp = max(1, floor(b.maxHp + 0.5))

    b.types, b.elements = {}, {}
    for _, w in ipairs(run.inv.weapons) do
        local el = W.types[w.type].element
        b.types[w.type] = (b.types[w.type] or 0) + 1
        b.elements[el] = (b.elements[el] or 0) + 1
    end
    b.synergies = {}
    for _, syn in ipairs(Build.SYNERGIES) do
        if b.types[syn.needs[1]] and b.types[syn.needs[2]] then b.synergies[syn.id] = true end
    end
    return b
end

-- Effective values of one equipped weapon.
function Build.weaponStats(b, run, w)
    local d = W.types[w.type]
    local t = w.tier
    local lvl = run.weaponMods[w.type] or 0
    local mm = Items.weaponMods[w.type]
    local res = b.modules.resonance and max(0, (b.elements[d.element] or 1) - 1) or 0
    local spd = b.attackSpeed * (1 + 0.08 * res)
    local s = {
        type = w.type, tier = t, element = d.element,
        damage = d.damage * b.damage * W.tierDamage[t] * (1 + 0.12 * res),
        cooldown = d.cooldown and d.cooldown * W.tierCooldown[t] / spd,
        range = d.range and d.range * b.area,
    }
    if w.type == "laser" then
        s.damage = s.damage * (1 + mm.damage * lvl)
        s.width = d.width * d.width_t[t] * (1 + mm.width * lvl)
        s.burnDps, s.burnTime = d.burnDps, d.burnTime
    elseif w.type == "chain" then
        s.jumps = d.jumps_t[t] + mm.jumps * lvl + (b.synergies.superconductor and 2 or 0)
        s.jumpRange = d.jumpRange * (1 + mm.jumpRange * lvl) * b.area
        s.falloff, s.stun = d.falloff, d.stun
        s.superconductor = b.synergies.superconductor
    elseif w.type == "frost" then
        s.freezeAt = max(1, d.freezeAt + mm.freezeAt * lvl)
        s.freezeTime = d.freezeTime_t[t] + mm.freezeTime * lvl
        s.speed, s.radius, s.slowPerStack, s.slowTime = d.speed, d.radius, d.slowPerStack, d.slowTime
        s.split = b.modules.splitter
    elseif w.type == "cluster" then
        s.radius = d.radius * (1 + mm.radius * lvl) * b.area
        s.bomblets = d.bomblets_t[t] + mm.bomblets * lvl + (b.modules.splitter and 2 or 0)
        s.flight, s.bombletDamage, s.bombletRadius = d.flight, d.bombletDamage, d.bombletRadius
    elseif w.type == "orbital" then
        s.satellites = d.satellites_t[t] + mm.satellites * lvl
        s.orbitRadius, s.size, s.hitInterval, s.knockback = d.orbitRadius * b.area, d.size, d.hitInterval, d.knockback
        s.spin = d.spin * spd
    elseif w.type == "pulse" then
        s.radius = d.radius_t[t] * (1 + mm.radius * lvl) * b.area
        s.knockback = d.knockback * (1 + mm.knockback * lvl)
        s.speed = d.speed
    end
    return s
end

-- Rough damage-per-second estimate of one weapon against a crowd (for comparison only).
function Build.weaponPower(s)
    if s.type == "laser" then return s.damage / s.cooldown * 2.5 * (1 + s.burnDps * s.burnTime) end
    if s.type == "chain" then
        local sum, k = 0, 1
        for _ = 0, s.jumps do sum, k = sum + k, k * s.falloff end
        return s.damage * sum / s.cooldown
    end
    if s.type == "frost" then return s.damage / s.cooldown * (s.split and 1.7 or 1) * 1.3 end
    if s.type == "cluster" then return (s.damage + s.bomblets * s.damage * s.bombletDamage) / s.cooldown * 1.6 end
    if s.type == "orbital" then return s.satellites * s.damage / s.hitInterval * 0.45 end
    return s.damage / s.cooldown * 4 -- pulse
end

function Build.power(run, b)
    b = b or Build.compute(run)
    local total = 0
    for _, w in ipairs(run.inv.weapons) do total = total + Build.weaponPower(Build.weaponStats(b, run, w)) end
    return total
end

local function deepCopy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = deepCopy(v) end
    return c
end
Build.deepCopy = deepCopy

local ROWS = {
    { key = "maxHp", label = "Max. LP", fmt = "%d" },
    { key = "regen", label = "Regeneration", fmt = "%.1f/s" },
    { key = "armor", label = "Panzerung", fmt = "%d" },
    { key = "speed", label = "Tempo", fmt = "%d" },
    { key = "damage", label = "Schaden", pct = true },
    { key = "attackSpeed", label = "Angriffstempo", pct = true },
    { key = "area", label = "Fläche", pct = true },
    { key = "pickup", label = "Sammelradius", fmt = "%d" },
    { key = "luck", label = "Glück", fmt = "%d" },
}
Build.ROWS = ROWS

function Build.format(row, v)
    if row.pct then return string.format("%d%%", floor(v * 100 + 0.5)) end
    return string.format(row.fmt, v)
end

-- Lines describing how `apply(copy)` changes the build ("Schaden 100% -> 108%").
function Build.diff(run, apply)
    local before = Build.compute(run)
    local copy = deepCopy(run)
    if not apply(copy) then return {} end
    local after = Build.compute(copy)
    local lines = {}
    local p0, p1 = Build.power(run, before), Build.power(copy, after)
    if math.abs(p1 - p0) >= 0.5 then
        lines[#lines + 1] = string.format("Kampfkraft %d -> %d", floor(p0 + 0.5), floor(p1 + 0.5))
    end
    for _, row in ipairs(ROWS) do
        local a, c = before[row.key], after[row.key]
        if math.abs(a - c) > 1e-6 then
            lines[#lines + 1] = row.label .. " " .. Build.format(row, a) .. " -> " .. Build.format(row, c)
        end
    end
    for _, syn in ipairs(Build.SYNERGIES) do
        if after.synergies[syn.id] and not before.synergies[syn.id] then
            lines[#lines + 1] = "Synergie: " .. syn.name .. "!"
        end
    end
    return lines
end

return Build
