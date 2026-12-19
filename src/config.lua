-- Central, data-driven configuration.
-- All balancing values live here; game code only reads them.
local config = {}

config.title = "NEON SURVIVOR"
config.virtualHeight = 720 -- logical height; logical width follows the aspect ratio
config.winTime = 600       -- seconds to survive (10 minutes)

-- Palette: deep indigo night, cyan player, warm enemies, lime XP, gold reward.
config.colors = {
    background = { 0.03, 0.025, 0.08 },
    player     = { 0.25, 0.95, 1.00 },
    projectile = { 0.80, 1.00, 1.00 },
    xp         = { 0.45, 1.00, 0.55 },
    hp         = { 1.00, 0.28, 0.45 },
    text       = { 0.93, 0.95, 1.00 },
    textDim    = { 0.52, 0.56, 0.76 },
    accent     = { 1.00, 0.80, 0.30 },
    magenta    = { 1.00, 0.32, 0.82 },
    damage     = { 1.00, 1.00, 1.00 },
    panel      = { 0.06, 0.05, 0.13, 0.94 },
    panelEdge  = { 0.32, 0.30, 0.58 },
}

-- Upgrade card rarity: purely visual classification (does not change odds or values).
-- "legendary" is shown when a pick reaches an upgrade's final stage.
config.rarity = {
    common    = { label = "Gewöhnlich", color = { 0.58, 0.70, 0.98 } },
    rare      = { label = "Selten",     color = { 0.25, 0.92, 1.00 } },
    epic      = { label = "Episch",     color = { 1.00, 0.36, 0.86 } },
    legendary = { label = "Legendär",   color = { 1.00, 0.80, 0.30 } },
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
        label = "Normal", shape = "circle", color = { 1.00, 0.30, 0.42 },
        radius = 13, hp = 15, speed = 95, damage = 10, xp = 1, mass = 1.0, spin = 0,
    },
    runner = {
        label = "Schnell", shape = "triangle", color = { 1.00, 0.62, 0.20 },
        radius = 11, hp = 7, speed = 205, damage = 6, xp = 1, mass = 0.6, faceTarget = true,
    },
    tank = {
        label = "Zäh", shape = "hexagon", color = { 0.66, 0.40, 1.00 },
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

-- Visual effects (presentation only).
config.effects = {
    maxParticles = 900,  -- scaled by the "particles" setting
    maxTexts = 60,
    textLife = 0.75,
    maxShake = 11,       -- pixels at full trauma, scaled by the "shake" setting
    traumaDecay = 1.6,
}

config.video = {
    bloomThreshold = 0.5, -- brightness where glow starts
    bloomStrength = 1.15, -- at bloom setting 100 %
    bloomDownscale = 4,   -- bloom canvases are 1/4 resolution (cheap on mobile)
    scanlineSpacing = 3,  -- screen pixels per scanline at 720p
}

-- Defaults of all persistent settings (0..1 or boolean).
config.settingsDefaults = {
    master = 0.8, music = 0.6, sfx = 0.8, mute = false,
    crt = 0.6, bloom = 0.7, shake = 1.0, particles = 1.0,
}

-- Upgrades: stat + mult/add operate on player.stats. Optional maxLevel and heal.
config.upgrades = {
    { id = "damage",    name = "Mehr Schaden",           desc = "+25 % Schaden pro Projektil",
      stat = "damage", mult = 1.25, rarity = "rare" },
    { id = "firerate",  name = "Höhere Angriffsfrequenz", desc = "+18 % Schüsse pro Sekunde",
      stat = "cooldown", mult = 1 / 1.18, maxLevel = 8, rarity = "rare" },
    { id = "speed",     name = "Mehr Tempo",             desc = "+12 % Bewegungsgeschwindigkeit",
      stat = "speed", mult = 1.12, maxLevel = 5, rarity = "common" },
    { id = "multishot", name = "Zusätzliches Projektil", desc = "+1 Projektil pro Salve",
      stat = "projectileCount", add = 1, maxLevel = 6, rarity = "epic" },
    { id = "range",     name = "Größere Reichweite",     desc = "+20 % Angriffsreichweite",
      stat = "range", mult = 1.2, maxLevel = 5, rarity = "common" },
    { id = "maxhp",     name = "Mehr Lebenspunkte",      desc = "+25 max. LP, heilt 25 LP",
      stat = "maxHp", add = 25, heal = 25, rarity = "common" },
}

-- Audio: playback configuration. Sound design lives in src/audio/sfx.lua,
-- composition in src/audio/music.lua.
config.audio = {
    sampleRate = 44100,      -- sound effects
    musicSampleRate = 44100, -- music stems; 22050 halves render time and memory on weak devices
    maxVoices = 16,          -- simultaneous effects; priority >= 4 may exceed it
    densityDecay = 6,        -- sounds repeated in quick succession get quieter (1/sqrt(1 + density/2))

    -- volume: base gain; pitchVar: random +- pitch; pool: max sources;
    -- minInterval: seconds between two starts; priority: 1 (filler) .. 5 (UI/stingers)
    sounds = {
        shoot        = { volume = 0.20, pitchVar = 0.05, pool = 3, minInterval = 0.045, priority = 1 },
        shoot_multi  = { volume = 0.22, pitchVar = 0.04, pool = 3, minInterval = 0.05, priority = 1 },
        hit          = { volume = 0.22, pitchVar = 0.10, pool = 3, minInterval = 0.07,  priority = 1 },
        kill         = { volume = 0.32, pitchVar = 0.08, pool = 3, minInterval = 0.05, priority = 2 },
        explode      = { volume = 0.55, pitchVar = 0.06, pool = 2, minInterval = 0.12, priority = 3 },
        hurt         = { volume = 0.55, pitchVar = 0.04, pool = 1, minInterval = 0.2, priority = 4 },
        pickup       = { volume = 0.22, pitchVar = 0, pool = 3, minInterval = 0.03, priority = 2 },
        levelup      = { volume = 0.55, pool = 1, priority = 5 },
        upgrade      = { volume = 0.5, pool = 1, priority = 5 },
        wave         = { volume = 0.55, pool = 1, priority = 4 },
        menu_move    = { volume = 0.3, pool = 2, minInterval = 0.03, priority = 5 },
        menu_confirm = { volume = 0.4, pool = 1, priority = 5 },
        menu_back    = { volume = 0.4, pool = 1, priority = 5 },
        start        = { volume = 0.55, pool = 1, priority = 5 },
        victory      = { volume = 0.6, pool = 1, priority = 5 },
        gameover     = { volume = 0.6, pool = 1, priority = 5 },
    },

    -- Pickup combo: consecutive pickups climb this pentatonic scale (semitones).
    pickupScale = { 0, 2, 4, 7, 9, 12 },
    pickupComboWindow = 0.4,

    music = {
        fadeIn = 0.8,     -- track gain per second
        fadeOut = 1.2,
        duck = 0.45,      -- music level while paused / choosing an upgrade
        duckSpeed = 4,
        -- Stem gain over game time: { seconds, gain } points, linear in between.
        intensity = {
            base  = { { 0, 1 } },
            drive = { { 0, 0.5 }, { 90, 1 } },
            lead  = { { 0, 0 }, { 150, 0 }, { 210, 0.8 }, { 480, 1 } },
        },
    },
}

return config
