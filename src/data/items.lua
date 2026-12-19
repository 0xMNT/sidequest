-- Shop items besides weapons: attribute upgrades, weapon upgrades, passive
-- modules, rare specials; plus temporary power-ups from crates.
local I = {}

-- Attribute upgrades: value scales with the rolled rarity (rarityValue).
I.rarityValue = { 1, 2, 3.2, 5 }
I.stats = {
    maxHp       = { name = "Reactor Core",     icon = "maxhp",  base = 15,  fmt = "+%d max HP" },
    regen       = { name = "Nano Repair",      icon = "regen",  base = 0.6, fmt = "+%.1f HP/s regeneration" },
    armor       = { name = "Armor Plating",    icon = "armor",  base = 1,   fmt = "+%d armor" },
    speed       = { name = "Hyperdrive",       icon = "speed",  base = 6,   fmt = "+%d%% move speed" },
    damage      = { name = "Focus Matrix",     icon = "damage", base = 8,   fmt = "+%d%% damage" },
    attackSpeed = { name = "Clock Driver",     icon = "firerate", base = 8, fmt = "+%d%% attack speed" },
    area        = { name = "Field Amplifier",  icon = "range",  base = 8,   fmt = "+%d%% area and range" },
    pickup      = { name = "Magnet Coil",      icon = "magnet", base = 20,  fmt = "+%d%% pickup radius" },
    luck        = { name = "Luck Processor",   icon = "luck",   base = 5,   fmt = "+%d luck (better offers)" },
}
I.statOrder = { "maxHp", "regen", "armor", "speed", "damage", "attackSpeed", "area", "pickup", "luck" }

-- Weapon upgrades: apply to every weapon of that type. Offered only for owned types.
I.weaponMods = {
    laser   = { name = "Focus Lens",      desc = "Laser: +40% beam width, +15% damage", maxLevel = 3,
                width = 0.4, damage = 0.15 },
    chain   = { name = "Capacitor",       desc = "Chain Lightning: +1 jump, +15% jump range", maxLevel = 3,
                jumps = 1, jumpRange = 0.15 },
    frost   = { name = "Cryo Core",       desc = "Frost: freezes one hit sooner, +0.3 s freeze time",
                maxLevel = 2, freezeAt = -1, freezeTime = 0.3 },
    cluster = { name = "Shrapnel Charge", desc = "Cluster: +2 bomblets, +10% radius", maxLevel = 3,
                bomblets = 2, radius = 0.1 },
    orbital = { name = "Extra Satellite", desc = "Orbital: +1 satellite per weapon", maxLevel = 3, satellites = 1 },
    pulse   = { name = "Resonator",       desc = "Pulse: +20% radius, +25% knockback", maxLevel = 3,
                radius = 0.2, knockback = 0.25 },
}
I.weaponModPrice = 34
I.weaponModRarity = "rare"

-- Passive modules (unique; six slots).
I.modules = {
    overclock = { name = "Overclock",        icon = "firerate", rarity = "rare",   price = 50,
                  desc = "+30% attack speed, -12% damage" },
    glasscore = { name = "Glass Core",       icon = "damage",   rarity = "rare",   price = 50,
                  desc = "+40% damage, -30% max HP" },
    splitter  = { name = "Splitter",         icon = "split",    rarity = "epic",   price = 70,
                  desc = "Frost shots split on hit. Bombs drop +2 bomblets." },
    recycler  = { name = "Recycler",         icon = "recycle",  rarity = "rare",   price = 45,
                  desc = "30% chance of extra flux per enemy" },
    resonance = { name = "Resonance",        icon = "resonance", rarity = "epic",  price = 65,
                  desc = "Per extra weapon of the same element: +12% damage, +8% attack speed" },
    shield    = { name = "Emergency Shield", icon = "shield",   rarity = "rare",   price = 50,
                  desc = "Below 30% HP: invulnerable for 3 s (every 40 s)" },
    dice      = { name = "Dice Chip",       icon = "dice",     rarity = "common", price = 32,
                  desc = "1 free reroll per shop, reroll surcharge halved" },
    interest  = { name = "Interest Core",         icon = "interest", rarity = "rare",   price = 45,
                  desc = "After each wave: +10% of your flux (max 25)" },
    magnet    = { name = "Graviton Field",     icon = "magnet",   rarity = "common", price = 30,
                  desc = "+60% pickup radius, flux flies in faster" },
}
I.moduleOrder = { "overclock", "glasscore", "splitter", "recycler", "resonance", "shield", "dice", "interest", "magnet" }

-- Rare specials: immediate or run-long effects, no slot.
I.specials = {
    nanoarmor = { name = "Nano Armor",       icon = "armor",     rarity = "epic",      price = 60,
                  desc = "+20 max HP and +2 armor" },
    prototype = { name = "Prototype Core",    icon = "prototype", rarity = "epic",      price = 75,
                  desc = "Upgrades a random weapon by one tier" },
    phoenix   = { name = "Phoenix Protocol", icon = "phoenix",   rarity = "legendary", price = 90,
                  desc = "Revive once with 50% HP", unique = true },
    catalyst  = { name = "Flux Catalyst", icon = "flux",      rarity = "epic",      price = 55,
                  desc = "+20% flux from enemies (max 2)", maxStacks = 2 },
}
I.specialOrder = { "nanoarmor", "prototype", "phoenix", "catalyst" }

-- Temporary power-ups from crates.
I.powerups = {
    rapid     = { name = "Overdrive",   duration = 8, desc = "+60% attack speed", color = { 1.0, 0.8, 0.3 } },
    invuln    = { name = "Phase Shield", duration = 5, desc = "Invulnerable", color = { 0.4, 1.0, 1.0 } },
    magnet    = { name = "Flux Magnet", duration = 10, desc = "Pulls in all flux", color = { 1.0, 0.78, 0.25 } },
    slowmo    = { name = "Slow Motion", duration = 6, desc = "Enemies 60% slower", color = { 0.6, 0.6, 1.0 } },
    damage    = { name = "Overcharge",  duration = 8, desc = "+50% damage", color = { 1.0, 0.35, 0.45 } },
    shockwave = { name = "Shockwave",   duration = 0, desc = "Massive blast wave", color = { 0.72, 1.0, 0.6 } },
}
I.powerupOrder = { "rapid", "invuln", "magnet", "slowmo", "damage", "shockwave" }

return I
