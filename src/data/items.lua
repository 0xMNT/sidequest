-- Shop items besides weapons: attribute upgrades, weapon upgrades, passive
-- modules, rare specials; plus temporary power-ups from crates.
local I = {}

-- Attribute upgrades: value scales with the rolled rarity (rarityValue).
I.rarityValue = { 1, 2, 3.2, 5 }
I.stats = {
    maxHp       = { name = "Reaktorkern",      icon = "maxhp",  base = 15,  fmt = "+%d max. LP" },
    regen       = { name = "Nanoreparatur",    icon = "regen",  base = 0.6, fmt = "+%.1f LP/s Regeneration" },
    armor       = { name = "Panzerplatten",    icon = "armor",  base = 1,   fmt = "+%d Panzerung" },
    speed       = { name = "Hyperantrieb",     icon = "speed",  base = 6,   fmt = "+%d %% Tempo" },
    damage      = { name = "Fokusmatrix",      icon = "damage", base = 8,   fmt = "+%d %% Schaden" },
    attackSpeed = { name = "Taktgeber",        icon = "firerate", base = 8, fmt = "+%d %% Angriffstempo" },
    area        = { name = "Feldverstärker",   icon = "range",  base = 8,   fmt = "+%d %% Fläche und Reichweite" },
    pickup      = { name = "Magnetspule",      icon = "magnet", base = 20,  fmt = "+%d %% Sammelradius" },
    luck        = { name = "Glücksprozessor",  icon = "luck",   base = 5,   fmt = "+%d Glück (bessere Angebote)" },
}
I.statOrder = { "maxHp", "regen", "armor", "speed", "damage", "attackSpeed", "area", "pickup", "luck" }

-- Weapon upgrades: apply to every weapon of that type. Offered only for owned types.
I.weaponMods = {
    laser   = { name = "Fokuslinse",     desc = "Laser: +40 % Strahlbreite, +15 % Schaden", maxLevel = 3,
                width = 0.4, damage = 0.15 },
    chain   = { name = "Kondensator",    desc = "Kettenblitz: +1 Sprung, +15 % Sprungweite", maxLevel = 3,
                jumps = 1, jumpRange = 0.15 },
    frost   = { name = "Kryo-Kern",      desc = "Frost: friert einen Treffer früher ein, +0,3 s Frostdauer",
                maxLevel = 2, freezeAt = -1, freezeTime = 0.3 },
    cluster = { name = "Splitterladung", desc = "Cluster: +2 Bomblets, +10 % Radius", maxLevel = 3,
                bomblets = 2, radius = 0.1 },
    orbital = { name = "Zusatzsatellit", desc = "Orbital: +1 Satellit pro Waffe", maxLevel = 3, satellites = 1 },
    pulse   = { name = "Resonator",      desc = "Puls: +20 % Radius, +25 % Rückstoß", maxLevel = 3,
                radius = 0.2, knockback = 0.25 },
}
I.weaponModPrice = 34
I.weaponModRarity = "rare"

-- Passive modules (unique; six slots).
I.modules = {
    overclock = { name = "Overclock",        icon = "firerate", rarity = "rare",   price = 50,
                  desc = "+30 % Angriffstempo, -12 % Schaden" },
    glasscore = { name = "Glass Core",       icon = "damage",   rarity = "rare",   price = 50,
                  desc = "+40 % Schaden, -30 % max. LP" },
    splitter  = { name = "Splitter",         icon = "split",    rarity = "epic",   price = 70,
                  desc = "Frostgeschosse teilen sich beim Treffer. Bomben +2 Bomblets." },
    recycler  = { name = "Recycler",         icon = "recycle",  rarity = "rare",   price = 45,
                  desc = "30 % Chance auf zusätzliches Flux pro Gegner" },
    resonance = { name = "Resonance",        icon = "resonance", rarity = "epic",  price = 65,
                  desc = "Pro weiterer Waffe gleichen Elements: +12 % Schaden, +8 % Angriffstempo" },
    shield    = { name = "Emergency Shield", icon = "shield",   rarity = "rare",   price = 50,
                  desc = "Unter 30 % LP: 3 s unverwundbar (alle 40 s)" },
    dice      = { name = "Würfelchip",       icon = "dice",     rarity = "common", price = 32,
                  desc = "1 Gratis-Reroll pro Shop, Reroll-Aufschlag halbiert" },
    interest  = { name = "Zinskern",         icon = "interest", rarity = "rare",   price = 45,
                  desc = "Nach jeder Welle +10 % deines Flux (max. 25)" },
    magnet    = { name = "Gravitonfeld",     icon = "magnet",   rarity = "common", price = 30,
                  desc = "+60 % Sammelradius, Flux fliegt schneller" },
}
I.moduleOrder = { "overclock", "glasscore", "splitter", "recycler", "resonance", "shield", "dice", "interest", "magnet" }

-- Rare specials: immediate or run-long effects, no slot.
I.specials = {
    nanoarmor = { name = "Nanopanzer",       icon = "armor",     rarity = "epic",      price = 60,
                  desc = "+20 max. LP und +2 Panzerung" },
    prototype = { name = "Prototyp-Kern",    icon = "prototype", rarity = "epic",      price = 75,
                  desc = "Wertet eine zufällige Waffe um eine Stufe auf" },
    phoenix   = { name = "Phönix-Protokoll", icon = "phoenix",   rarity = "legendary", price = 90,
                  desc = "Einmalige Wiederbelebung mit 50 % LP", unique = true },
    catalyst  = { name = "Flux-Katalysator", icon = "flux",      rarity = "epic",      price = 55,
                  desc = "+20 % Flux von Gegnern (max. 2-mal)", maxStacks = 2 },
}
I.specialOrder = { "nanoarmor", "prototype", "phoenix", "catalyst" }

-- Temporary power-ups from crates.
I.powerups = {
    rapid     = { name = "Overdrive",   duration = 8, desc = "+60 % Angriffstempo", color = { 1.0, 0.8, 0.3 } },
    invuln    = { name = "Phasenschild", duration = 5, desc = "Unverwundbar", color = { 0.4, 1.0, 1.0 } },
    magnet    = { name = "Flux-Magnet", duration = 10, desc = "Zieht alles Flux an", color = { 1.0, 0.78, 0.25 } },
    slowmo    = { name = "Zeitlupe",    duration = 6, desc = "Gegner 60 % langsamer", color = { 0.6, 0.6, 1.0 } },
    damage    = { name = "Überladung",  duration = 8, desc = "+50 % Schaden", color = { 1.0, 0.35, 0.45 } },
    shockwave = { name = "Schockwelle", duration = 0, desc = "Gewaltige Druckwelle", color = { 0.72, 1.0, 0.6 } },
}
I.powerupOrder = { "rapid", "invuln", "magnet", "slowmo", "damage", "shockwave" }

return I
