-- Wave definitions: 20 waves, a boss every fifth wave.
-- Generated from a few curves so balancing stays in one place.
local Waves = {}

Waves.count = 20

Waves.bosses = {
    { name = "Oktagon-Wächter", shape = "octagon", radius = 46, hp = 1400, speed = 62, damage = 25, flux = 40,
      color = { 1.00, 0.32, 0.82 },
      attacks = { { kind = "charge", cooldown = 5.0 }, { kind = "summon", cooldown = 7.0, count = 6, enemy = "grunt" } } },
    { name = "Prisma-Koloss", shape = "pentagon", radius = 52, hp = 4500, speed = 66, damage = 30, flux = 60,
      color = { 1.00, 0.62, 0.20 },
      attacks = { { kind = "charge", cooldown = 4.5 }, { kind = "ring", cooldown = 3.6, count = 12, speed = 210 },
                  { kind = "summon", cooldown = 8.0, count = 6, enemy = "runner" } } },
    { name = "Heptagon-Matrix", shape = "heptagon", radius = 56, hp = 14000, speed = 70, damage = 35, flux = 80,
      color = { 0.55, 0.92, 1.00 },
      attacks = { { kind = "ring", cooldown = 3.0, count = 16, speed = 230 }, { kind = "spiral", cooldown = 7.0, count = 30, speed = 200 },
                  { kind = "summon", cooldown = 8.0, count = 4, enemy = "tank" } } },
    { name = "Singularität", shape = "decagon", radius = 64, hp = 36000, speed = 74, damage = 40, flux = 120,
      color = { 1.00, 0.85, 0.30 },
      attacks = { { kind = "charge", cooldown = 4.0 }, { kind = "ring", cooldown = 2.6, count = 20, speed = 250 },
                  { kind = "spiral", cooldown = 6.0, count = 40, speed = 220 },
                  { kind = "summon", cooldown = 7.0, count = 8, enemy = "runner" } } },
}

local function lerp(a, b, k) return a + (b - a) * k end

-- Returns the definition of wave w (1..count).
function Waves.get(w)
    local k = (w - 1) / (Waves.count - 1)
    local m = w - 1
    local def = {
        index = w,
        duration = math.floor(lerp(30, 90, k) + 0.5),
        spawnInterval = 0.6 * (0.11 / 0.6) ^ k,
        hp = 1 + 0.25 * m + 0.045 * m * m,
        speed = 1 + 0.025 * m,
        damage = 1 + 0.08 * m,
        fluxScale = 1 / (1 + 0.05 * m), -- flux per kill shrinks as enemy counts grow (anti-inflation)
        bossHp = 1,
        burstEvery = 18,
        burstSize = math.floor(10 + w * 1.5),
        maxEnemies = math.floor(lerp(140, 340, k)),
        weights = { grunt = 1 },
    }
    if w >= 3 then def.weights = { grunt = 3, runner = 1 } end
    if w >= 4 then def.weights = { grunt = 3, runner = 2, tank = 1 } end
    if w >= 9 then def.weights = { grunt = 3, runner = 3, tank = 2 } end
    if w >= 15 then def.weights = { grunt = 2, runner = 3, tank = 3 } end
    def.burstType = (w >= 7 and w % 2 == 1) and "runner" or "grunt"
    if w % 5 == 0 then
        def.boss = Waves.bosses[w / 5]
        def.spawnInterval = def.spawnInterval * 1.6 -- fewer adds during boss fights
    end
    return def
end

return Waves
