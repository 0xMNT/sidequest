-- Central, data-driven configuration.
-- All balancing values live here; game code only reads them.
local config = {}

config.title = "NEON SURVIVOR"
config.virtualHeight = 720 -- logical height; logical width follows the aspect ratio
config.winTime = 600       -- seconds to survive (10 minutes)

config.colors = {
    background = { 0.02, 0.02, 0.06 },
    grid       = { 0.30, 0.40, 0.75, 0.10 },
    gridMajor  = { 0.35, 0.45, 0.85, 0.18 },
    player     = { 0.20, 1.00, 1.00 },
    projectile = { 0.80, 1.00, 1.00 },
    xp         = { 0.35, 1.00, 0.50 },
    hp         = { 1.00, 0.25, 0.42 },
    text       = { 0.90, 0.95, 1.00 },
    textDim    = { 0.55, 0.62, 0.78 },
    accent     = { 1.00, 0.85, 0.25 },
    damage     = { 1.00, 1.00, 1.00 },
    panel      = { 0.05, 0.06, 0.13, 0.94 },
}

config.player = {
    radius = 14,
    speed = 200,        -- pixels per second
    acceleration = 16,  -- higher = snappier start/stop
    maxHp = 100,
    invulnTime = 0.6,   -- seconds of invulnerability after a hit
    pickupRadius = 130, -- XP gems inside this radius fly to the player
    levelUpHeal = 0.10, -- share of max HP healed on every level-up
}

-- Starting weapon. Upgrades modify the player's copy of these values.
config.weapon = {
    damage = 15,
    cooldown = 0.5,        -- seconds between volleys
    range = 320,           -- targeting radius and projectile travel distance
    projectileSpeed = 560,
    projectileCount = 1,
    spread = 0.20,         -- radians between projectiles of one volley
    projectileRadius = 4,
    pierce = 0,            -- extra enemies a projectile passes through
    knockback = 140,
}

config.enemies = {
    grunt = {
        label = "Normal", shape = "circle", color = { 1.00, 0.27, 0.33 },
        radius = 13, hp = 15, speed = 95, damage = 10, xp = 1, mass = 1.0, spin = 0,
    },
    runner = {
        label = "Schnell", shape = "triangle", color = { 1.00, 0.58, 0.12 },
        radius = 11, hp = 7, speed = 205, damage = 6, xp = 1, mass = 0.6, faceTarget = true,
    },
    tank = {
        label = "Zäh", shape = "hexagon", color = { 0.72, 0.32, 1.00 },
        radius = 24, hp = 90, speed = 55, damage = 20, xp = 6, mass = 3.5, spin = 0.6,
    },
}
config.enemyOrder = { "grunt", "runner", "tank" } -- display order in the menu legend

config.spawner = {
    startInterval = 1.0,       -- seconds between spawns at 0:00
    endInterval = 0.14,        -- seconds between spawns at winTime (exponential curve)
    hpGrowthPerMinute = 0.20,  -- enemy HP scale = 1 + a*min + b*min^2
    hpGrowthQuadratic = 0.05,
    speedGrowthPerMinute = 0.03,
    spawnMargin = 80,          -- spawn distance beyond the visible area
    maxEnemies = 320,
    burstEvery = 60,           -- a ring of enemies every N seconds
    burstSize = 10,
    burstGrowthPerMinute = 4,
    -- Enemy mix over time. The last phase whose time has passed is active.
    phases = {
        { time = 0,   burst = "grunt",  weights = { grunt = 1 } },
        { time = 40,  burst = "grunt",  weights = { grunt = 3, runner = 1 } },
        { time = 110, burst = "grunt",  weights = { grunt = 3, runner = 2, tank = 1 } },
        { time = 300, burst = "grunt",  weights = { grunt = 3, runner = 3, tank = 2 } },
        { time = 480, burst = "runner", weights = { grunt = 2, runner = 3, tank = 3 } },
    },
}

config.xp = {
    base = 4,      -- XP needed for level n = floor(base * n ^ exponent)
    exponent = 1.3,
    magnetAccel = 1600,
}

config.effects = {
    maxParticles = 700,
    maxTexts = 120,
    textLife = 0.7,
    shakeOnHurt = 7,
}

-- Upgrades: stat + mult/add operate on player.stats. Optional maxLevel and heal.
config.upgrades = {
    { id = "damage",    name = "Mehr Schaden",           desc = "+25 % Schaden pro Projektil",
      stat = "damage", mult = 1.25 },
    { id = "firerate",  name = "Höhere Angriffsfrequenz", desc = "+18 % Schüsse pro Sekunde",
      stat = "cooldown", mult = 1 / 1.18, maxLevel = 8 },
    { id = "speed",     name = "Mehr Tempo",             desc = "+12 % Bewegungsgeschwindigkeit",
      stat = "speed", mult = 1.12, maxLevel = 5 },
    { id = "multishot", name = "Zusätzliches Projektil", desc = "+1 Projektil pro Salve",
      stat = "projectileCount", add = 1, maxLevel = 6 },
    { id = "range",     name = "Größere Reichweite",     desc = "+20 % Angriffsreichweite",
      stat = "range", mult = 1.2, maxLevel = 5 },
    { id = "maxhp",     name = "Mehr Lebenspunkte",      desc = "+25 max. LP, heilt 25 LP",
      stat = "maxHp", add = 25, heal = 25 },
}

return config
