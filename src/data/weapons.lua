-- Weapon definitions. Behavior lives in src/combat.lua; values live here.
-- Per-tier lists are indexed by tier 1..4 (common, rare, epic, legendary).
local W = {}

W.order = { "laser", "chain", "frost", "cluster", "orbital", "pulse" }
W.tiers = { "common", "rare", "epic", "legendary" }
W.tierIndex = { common = 1, rare = 2, epic = 3, legendary = 4 }

-- Shared tier scaling for all weapons.
W.tierDamage = { 1, 1.75, 2.9, 4.6 }
W.tierCooldown = { 1, 0.9, 0.8, 0.7 }

W.elements = {
    fire      = { label = "Feuer",     color = { 1.00, 0.50, 0.20 } },
    lightning = { label = "Blitz",     color = { 0.70, 0.78, 1.00 } },
    ice       = { label = "Eis",       color = { 0.55, 0.92, 1.00 } },
    explosive = { label = "Explosion", color = { 1.00, 0.76, 0.30 } },
    energy    = { label = "Energie",   color = { 0.90, 0.45, 1.00 } },
    kinetic   = { label = "Kinetik",   color = { 0.72, 1.00, 0.60 } },
}

W.types = {
    laser = {
        name = "Plasma-Laser", element = "fire", price = 26, color = { 1.00, 0.45, 0.25 },
        desc = "Durchdringender Strahl. Setzt Gegner in Brand.",
        damage = 18, cooldown = 1.15, range = 380, width = 12,
        burnDps = 0.35, burnTime = 2.0,          -- burn: share of hit damage per second
        width_t = { 1, 1.2, 1.45, 1.8 },
    },
    chain = {
        name = "Kettenblitz", element = "lightning", price = 28, color = { 0.70, 0.78, 1.00 },
        desc = "Blitz springt zwischen Gegnern und betäubt kurz.",
        damage = 15, cooldown = 0.95, range = 320, jumpRange = 170, falloff = 0.85, stun = 0.12,
        jumps_t = { 3, 4, 5, 7 },
    },
    frost = {
        name = "Frostkanone", element = "ice", price = 24, color = { 0.55, 0.92, 1.00 },
        desc = "Verlangsamt Gegner. Drei Treffer frieren sie ein.",
        damage = 10, cooldown = 0.5, range = 360, speed = 460, radius = 5,
        freezeAt = 3, slowPerStack = 0.18, slowTime = 2.2,
        freezeTime_t = { 1.0, 1.2, 1.4, 1.7 },
    },
    cluster = {
        name = "Clusterbomben", element = "explosive", price = 30, color = { 1.00, 0.76, 0.30 },
        desc = "Bombe mit Flächenschaden, zerfällt in Bomblets.",
        damage = 24, cooldown = 1.9, range = 340, radius = 70, flight = 0.55,
        bombletDamage = 0.45, bombletRadius = 0.6,
        bomblets_t = { 3, 4, 5, 7 },
    },
    orbital = {
        name = "Orbitalsatelliten", element = "energy", price = 26, color = { 0.90, 0.45, 1.00 },
        desc = "Satelliten kreisen um dich und treffen bei Kontakt.",
        damage = 11, orbitRadius = 78, spin = 2.6, size = 9, hitInterval = 0.35, knockback = 120,
        satellites_t = { 2, 3, 4, 5 },
    },
    pulse = {
        name = "Energiepuls", element = "kinetic", price = 24, color = { 0.72, 1.00, 0.60 },
        desc = "Schockwelle um dich mit Schaden und starkem Rückstoß.",
        damage = 17, cooldown = 2.3, speed = 520, knockback = 300,
        radius_t = { 150, 170, 195, 230 },
    },
}

return W
