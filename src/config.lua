-- Central, data-driven configuration.
-- All balancing values live here; game code only reads them.
local config = {}

config.title = "NEON SURVIVOR"
config.virtualHeight = 720 -- logical height; logical width follows the aspect ratio

-- Palette (Bauhaus / editorial print): the only place where colors are defined.
-- Everything else derives from these swatches with config.mix.
local function hex(h)
    return { tonumber(h:sub(2, 3), 16) / 255, tonumber(h:sub(4, 5), 16) / 255, tonumber(h:sub(6, 7), 16) / 255 }
end
function config.mix(a, b, k, alpha)
    return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, alpha }
end
local P = {
    paper  = hex("#EDE5D2"), -- background
    ink    = hex("#292820"), -- outlines, text, shadows
    blue   = hex("#315D78"), -- player
    red    = hex("#C74E42"), -- regular enemies, damage
    ochre  = hex("#D9A441"), -- fast enemies, accents
    violet = hex("#806B98"), -- elite enemies
    green  = hex("#4F8569"), -- flux and resources
    grid   = hex("#C9C0AA"), -- secondary surfaces, grid
}
P.white  = { 1, 1, 1 }
P.card   = config.mix(P.paper, P.white, 0.55)   -- printed card stock
P.deep   = config.mix(P.paper, P.grid, 0.55)    -- recessed paper
P.soft   = config.mix(P.ink, P.paper, 0.42)     -- secondary text
P.shadow = config.mix(P.ink, P.paper, 0.18)     -- hard drop shadows
P.sky    = config.mix(P.blue, P.paper, 0.38)    -- ice, light blue
P.orange = config.mix(P.red, P.ochre, 0.5)      -- explosions
config.palette = P

config.colors = {
    background = P.paper,
    player     = P.blue,
    projectile = P.sky,
    xp         = P.green,
    flux       = P.green,
    hp         = P.red,
    text       = P.ink,
    textDim    = P.soft,
    accent     = P.ochre,
    magenta    = P.red,     -- boss / warning accent
    crateIndicator = P.ink, -- ink plate: distinct from flux green and all enemy colors
    damage     = P.ink,
    panel      = { P.card[1], P.card[2], P.card[3], 1 },
    panelEdge  = P.ink,
}

-- Rarity / weapon tier labels and colors (index 1..4 = common..legendary).
config.rarityOrder = { "common", "rare", "epic", "legendary" }
config.rarity = {
    common    = { label = "Common",     color = config.mix(P.grid, P.ink, 0.55) },
    rare      = { label = "Rare",       color = P.blue },
    epic      = { label = "Epic",       color = P.violet },
    legendary = { label = "Legendary",  color = P.ochre },
}

config.player = {
    radius = 14,
    speed = 200,        -- pixels per second
    acceleration = 16,  -- higher = snappier start/stop
    maxHp = 100,
    invulnTime = 0.6,   -- seconds of invulnerability after a hit
    pickupRadius = 130, -- flux shards inside this radius fly to the player
}

config.enemies = {
    grunt = {
        label = "Drone", shape = "circle", color = P.red,
        radius = 13, hp = 15, speed = 95, damage = 10, flux = 1, mass = 1.0, spin = 0,
    },
    runner = {
        label = "Dart", shape = "triangle", color = P.ochre,
        radius = 11, hp = 7, speed = 205, damage = 6, flux = 1, mass = 0.6, faceTarget = true,
    },
    tank = {
        label = "Bulwark", shape = "hexagon", color = P.violet,
        radius = 24, hp = 90, speed = 55, damage = 20, flux = 3, mass = 3.5, spin = 0.6,
    },
}
config.enemyOrder = { "grunt", "runner", "tank" } -- display order in the menu legend

config.spawner = {
    spawnMargin = 80, -- spawn distance beyond the visible area
}


-- Economy: all prices, rewards and odds in one place.
config.economy = {
    startFlux = 15,
    waveBonusBase = 8,        -- flux for clearing a wave: base + perWave * wave
    waveBonusPerWave = 2,
    bossBonus = 40,
    inflationPerWave = 0.06,  -- shop prices grow linearly: 1 + rate * (wave - 1)
    sellRefund = 0.5,         -- share of the (non-inflated) value refunded when selling
    scrapRefund = 0.35,       -- share when converting a stashed find into flux
    reroll = { base = 5, step = 3 },  -- cost = base + step * rerolls this shop (resets each wave)
    offers = 4,
    weaponSlots = 6,
    moduleSlots = 6,
    stashSize = 4,
    -- price multiplier per rarity for weapons (about 2x per tier, matching combine)
    weaponRarityPrice = { 1, 2.1, 4.3, 8.8 },
    statBasePrice = 12,
    statRarityPrice = { 1, 1.9, 2.9, 4.4 },
    -- offer rarity weights at wave 1 and wave 20 (linear in between); luck shifts weight upward
    rarityStart = { 72, 23, 5, 0 },
    rarityEnd = { 30, 36, 24, 10 },
    luckShift = 0.02,         -- per luck point: share of common weight moved to higher tiers
    categoryWeights = { weapon = 34, weaponmod = 14, module = 18, stat = 28, special = 6 },
}

config.crates = {
    interval = { 18, 30 },   -- seconds between crates during a wave
    lifetime = 25,
    distance = { 220, 480 }, -- spawn ring around the player
    contents = { flux = 30, heal = 18, weapon = 10, module = 6, powerup = 36 },
    fluxBase = 8, fluxPerWave = 2,
    heal = 0.35,             -- share of max HP
    shockwaveDamage = 60,    -- scaled with wave HP scaling
}

-- Visual effects (presentation only).
config.effects = {
    maxParticles = 900,  -- scaled by the "particles" setting
    maxTexts = 60,
    textLife = 0.75,
    maxShake = 11,       -- pixels at full trauma, scaled by the "shake" setting
    traumaDecay = 1.6,
}

-- Camera feel (view only; does not change gameplay).
config.camera = {
    follow = 9,       -- follow rate per second (higher = tighter)
    lookAhead = 0.2,  -- seconds of velocity the view leads by
    lookMax = 52,     -- maximum lead in world units
    lookSpeed = 3.5,  -- how fast the lead builds up and settles
}

-- Defaults of all persistent settings (0..1 or boolean). crt and bloom have no
-- effect in the print style; they stay so existing save files load unchanged.
config.settingsDefaults = {
    master = 0.8, music = 0.6, sfx = 0.8, mute = false,
    crt = 0.6, bloom = 0.7, shake = 1.0, particles = 1.0,
}


-- Audio: playback configuration. Sound design lives in src/audio/sfx.lua,
-- soundtrack composition in tools/render_music.lua (rendered to assets/music).
config.audio = {
    sampleRate = 44100,      -- sound effects
    maxVoices = 16,          -- simultaneous effects; priority >= 4 may exceed it
    densityDecay = 6,        -- sounds repeated in quick succession get quieter (1/sqrt(1 + density/2))

    -- volume: base gain; pitchVar: random +- pitch; pool: max sources;
    -- minInterval: seconds between two starts; priority: 1 (filler) .. 5 (UI/stingers)
    sounds = {
        hit          = { volume = 0.22, pitchVar = 0.10, pool = 3, minInterval = 0.07,  priority = 1 },
        kill         = { volume = 0.32, pitchVar = 0.08, pool = 3, minInterval = 0.05, priority = 2 },
        explode      = { volume = 0.55, pitchVar = 0.06, pool = 2, minInterval = 0.12, priority = 3 },
        hurt         = { volume = 0.55, pitchVar = 0.04, pool = 1, minInterval = 0.2, priority = 4 },
        pickup       = { volume = 0.22, pitchVar = 0, pool = 3, minInterval = 0.03, priority = 2 },
        wave         = { volume = 0.55, pool = 1, priority = 4 },
        menu_move    = { volume = 0.26, pool = 2, minInterval = 0.03, priority = 5 },
        menu_confirm = { volume = 0.4, pool = 1, priority = 5 },
        menu_back    = { volume = 0.4, pool = 1, priority = 5 },
        start        = { volume = 0.55, pool = 1, priority = 5 },
        victory      = { volume = 0.6, pool = 1, priority = 5 },
        gameover     = { volume = 0.6, pool = 1, priority = 5 },
        laser        = { volume = 0.26, pitchVar = 0.05, pool = 3, minInterval = 0.06, priority = 2 },
        zap          = { volume = 0.26, pitchVar = 0.08, pool = 3, minInterval = 0.06, priority = 2 },
        frost        = { volume = 0.2, pitchVar = 0.08, pool = 3, minInterval = 0.05, priority = 1 },
        bomb         = { volume = 0.3, pitchVar = 0.06, pool = 2, minInterval = 0.08, priority = 2 },
        blast        = { volume = 0.34, pitchVar = 0.1, pool = 4, minInterval = 0.04, priority = 2 },
        pulse        = { volume = 0.36, pitchVar = 0.04, pool = 2, minInterval = 0.1, priority = 3 },
        freeze       = { volume = 0.22, pitchVar = 0.1, pool = 2, minInterval = 0.08, priority = 2 },
        shatter      = { volume = 0.34, pitchVar = 0.1, pool = 2, minInterval = 0.06, priority = 3 },
        buy          = { volume = 0.5, pool = 2, priority = 5 },
        sell         = { volume = 0.45, pool = 2, priority = 5 },
        reroll       = { volume = 0.45, pool = 2, priority = 5 },
        lock         = { volume = 0.4, pool = 2, priority = 5 },
        deny         = { volume = 0.4, pool = 1, minInterval = 0.08, priority = 5 },
        combine      = { volume = 0.55, pool = 1, priority = 5 },
        crate        = { volume = 0.5, pool = 1, priority = 4 },
        powerup      = { volume = 0.5, pool = 1, priority = 4 },
        boss         = { volume = 0.6, pool = 1, priority = 5 },
        bossfire     = { volume = 0.35, pool = 2, minInterval = 0.15, priority = 3 },
        waveclear    = { volume = 0.55, pool = 1, priority = 5 },
        shield       = { volume = 0.5, pool = 1, priority = 4 },
    },

    -- Pickup combo: consecutive pickups climb this pentatonic scale (semitones).
    pickupScale = { 0, 2, 4, 7, 9, 12 },
    pickupComboWindow = 0.4,

    -- Soundtrack: pre-rendered OGG stems from tools/render_music.lua, streamed.
    music = {
        dir = "assets/music",
        tracks = {
            menu     = { stems = { "main" }, loop = true, volume = 0.8, fadeIn = 0.35 },
            game     = { stems = { "ambient", "pulse", "bass", "seq" }, loop = true, volume = 1 },
            boss     = { stems = { "main" }, loop = true, volume = 0.85, fadeIn = 0.6, fadeOut = 0.4 },
            gameover = { stems = { "main" }, loop = false, volume = 0.9, fadeIn = 1, fadeOut = 0.5 },
        },
        fadeIn = 0.4,     -- track gain per second (2.5 s crossfades)
        fadeOut = 0.3,
        stemFade = 0.35,  -- game layer gain per second
        duck = 0.45,      -- music level while paused / in settings
        duckSpeed = 4,
        -- Game layers by run level (wave - 1 + wave progress); the shop keeps only "ambient".
        layers = {
            ambient = { { 0, 1 } },
            pulse   = { { 0, 0.6 }, { 2, 1 } },
            bass    = { { 1.5, 0 }, { 4, 0.85 }, { 8, 1 } },
            seq     = { { 5, 0 }, { 8, 0.7 }, { 12, 1 } },
        },
    },
}

return config
