-- Supply crates: spawn at reachable positions around the player during a wave
-- and grant flux, healing, weapons, modules or temporary power-ups.
-- Finds that do not fit go to the stash (decided in the shop), never replacing gear.
local config = require("src.config")
local W = require("src.data.weapons")
local Items = require("src.data.items")
local Economy = require("src.economy")
local Inventory = require("src.inventory")
local Shop = require("src.shop")

local cos, sin, floor, pi = math.cos, math.sin, math.floor, math.pi
local random = love.math.random
local cfg = config.crates

local Crates = {}

local function between(r) return r[1] + random() * (r[2] - r[1]) end

local function pick(weights)
    local total = 0
    for _, v in pairs(weights) do total = total + v end
    local r = random() * total
    for k, v in pairs(weights) do
        r = r - v
        if r <= 0 then return k end
    end
    return next(weights)
end

function Crates.reset(game)
    game.crates = {}
    game.crateTimer = between(cfg.interval) * 0.6
end

-- Places an item: equip if possible, else stash, else convert to flux.
local function grant(game, item)
    local inv = game.run.inv
    local ok
    if item.kind == "weapon" then
        ok = Inventory.addWeapon(inv, item.type, item.tier)
    else
        ok = Inventory.addModule(inv, item.id)
    end
    if ok then
        game:refreshBuild()
        return "equipped"
    end
    if Inventory.stashAdd(inv, item) then return "stashed" end
    local value = Economy.scrapValue(item)
    Economy.earn(game.run, value)
    return "scrapped", value
end

function Crates.open(game, crate)
    local run, p = game.run, game.player
    local kind = pick(cfg.contents)
    local ev = { x = crate.x, y = crate.y, kind = kind }
    if kind == "module" then
        local list = {}
        for _, id in ipairs(Items.moduleOrder) do
            if not Inventory.hasModule(run.inv, id) then list[#list + 1] = id end
        end
        if #list == 0 then kind, ev.kind = "flux", "flux" else
            ev.item = { kind = "module", id = list[floor(random() * #list) + 1] }
            ev.result, ev.amount = grant(game, ev.item)
        end
    end
    if kind == "weapon" then
        local weights = Shop.rarityWeights(run, game.build.luck)
        local tier = pick({ weights[1], weights[2], weights[3], weights[4] })
        ev.item = { kind = "weapon", type = W.order[floor(random() * #W.order) + 1], tier = tier }
        ev.result, ev.amount = grant(game, ev.item)
    elseif kind == "flux" then
        ev.amount = Economy.earn(run, cfg.fluxBase + cfg.fluxPerWave * run.wave)
    elseif kind == "heal" then
        ev.amount = floor(p.stats.maxHp * cfg.heal)
        p:heal(ev.amount)
    elseif kind == "powerup" then
        local id = Items.powerupOrder[floor(random() * #Items.powerupOrder) + 1]
        ev.powerup = id
        local def = Items.powerups[id]
        if def.duration > 0 then
            game.powerups[id] = def.duration
            game.powerupMax[id] = def.duration
        else
            require("src.combat").shockwave(game, cfg.shockwaveDamage * game.waveDef.hp)
        end
    end
    game:emit("crate", ev)
end

function Crates.update(game, dt)
    local p = game.player
    game.crateTimer = game.crateTimer - dt
    if game.crateTimer <= 0 then
        game.crateTimer = between(cfg.interval)
        local a = random() * pi * 2
        local d = between(cfg.distance)
        game.crates[#game.crates + 1] = { x = p.x + cos(a) * d, y = p.y + sin(a) * d, life = cfg.lifetime,
                                          maxLife = cfg.lifetime, phase = random() * pi * 2 }
        game:emit("cratespawn", {})
    end
    for _, c in ipairs(game.crates) do
        c.life = c.life - dt
        c.phase = c.phase + dt
        local dx, dy = c.x - p.x, c.y - p.y
        if dx * dx + dy * dy < (p.radius + 18) ^ 2 then
            c.dead = true
            Crates.open(game, c)
        elseif c.life <= 0 then
            c.dead = true
        end
    end
    for id, t in pairs(game.powerups) do
        t = t - dt
        game.powerups[id] = t > 0 and t or nil
    end
end

return Crates
