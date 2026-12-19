-- Game state and simulation. Pure logic: no drawing, no direct input polling.
-- States: menu, settings, playing, waveclear, shop, paused, gameover, victory
-- Run flow: wave -> waveclear (collect flux, reward) -> shop -> next wave ... wave 20 -> victory
local config = require("src.config")
local Player = require("src.player")
local Spawner = require("src.spawner")
local Enemy = require("src.enemy")
local Waves = require("src.data.waves")
local Combat = require("src.combat")
local Boss = require("src.boss")
local Crates = require("src.crates")
local Build = require("src.build")
local Economy = require("src.economy")
local Inventory = require("src.inventory")
local Shop = require("src.shop")
local Run = require("src.run")

local sqrt, cos, sin, min, max, floor, pi = math.sqrt, math.cos, math.sin, math.min, math.max, math.floor, math.pi
local random = love.math.random
local compact = Combat.compact

local Game = {}
Game.__index = Game

local MENUS = {
    paused   = { { id = "resume", label = "Resume" }, { id = "settings", label = "Settings" },
                 { id = "restart", label = "New Run" }, { id = "mainmenu", label = "Main Menu" } },
    settings = { { id = "master", label = "Master Volume", kind = "slider" },
                 { id = "music", label = "Music", kind = "slider" },
                 { id = "sfx", label = "Sound Effects", kind = "slider" },
                 { id = "mute", label = "Mute", kind = "toggle" },
                 { id = "crt", label = "Screen Effects", kind = "slider", group = "video" },
                 { id = "bloom", label = "Bloom", kind = "slider", group = "video" },
                 { id = "shake", label = "Screen Shake", kind = "slider", group = "video" },
                 { id = "particles", label = "Particles", kind = "slider", group = "video" },
                 { id = "controls", label = "Controls", kind = "button" },
                 { id = "back", label = "Back", kind = "button" } },
    controls = { { id = "controlsback", label = "Back", kind = "button" } },
    gameover = { { id = "restart", label = "New Run" }, { id = "mainmenu", label = "Main Menu" } },
}
MENUS.victory = MENUS.gameover

Game.SHOP_BUTTONS = { "reroll", "stats", "start" }

function Game.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Game)
    self.canQuit = opts.canQuit ~= false
    self.settings = opts.settings or { master = 1, music = 1, sfx = 1, mute = false }
    self.settingsReturn = "menu"
    self.pauseReturn = "playing"
    self.events = {} -- gameplay events for presentation, drained by main.lua
    self.viewW, self.viewH = 1280, config.virtualHeight
    self.menuTime = 0
    self.clock = 0
    self.quitRequested = false
    self:newRun()
    self:refreshSave()
    self.state = "menu"
    self.menuIndex = 1
    return self
end

-- Queues an event for presentation layers. Logic never plays sounds or draws.
function Game:emit(name, arg)
    self.events[#self.events + 1] = { name = name, arg = arg }
end

function Game:setState(state)
    self.state = state
    self.menuIndex = 1
    self.menuPage = "main"     -- main menu: "main" or "play" (continue / new run)
    self.settingsPage = nil    -- settings: nil or "controls"
end

function Game:setView(w, h)
    self.viewW, self.viewH = w, h
end

function Game:menuItems()
    if self.state == "menu" then
        if self.menuPage == "play" and self.savedRun then
            return { { id = "continue", label = "Continue", detail = "Wave " .. self.savedRun.wave, primary = true },
                     { id = "start", label = "New Run" },
                     { id = "menuback", label = "Back" } }
        end
        local items = { { id = "play", label = "Play", primary = true },
                        { id = "settings", label = "Settings" } }
        if self.canQuit then items[#items + 1] = { id = "quit", label = "Quit" } end
        return items
    end
    if self.state == "settings" and self.settingsPage == "controls" then return MENUS.controls end
    return MENUS[self.state]
end

local function indexOf(items, id)
    for i, it in ipairs(items or {}) do
        if it.id == id then return i end
    end
    return 1
end

---------------------------------------------------------------- run lifecycle

function Game:refreshSave()
    local ok, run = pcall(Run.load)
    self.savedRun = (ok and run) and { wave = run.wave } or nil
end

function Game:saveRun()
    local ok = pcall(Run.save, self.run)
    if ok then self.savedRun = { wave = self.run.wave } end
end

function Game:resetField()
    self.enemies, self.projectiles, self.bombs, self.pulses = {}, {}, {}, {}
    self.beams, self.bolts, self.bullets, self.shards = {}, {}, {}, {}
    self.satellites, self.pendingBlasts = {}, {}
    self.powerups, self.powerupMax = {}, {}
    self.boss, self.bossDefeated = nil, false
    Crates.reset(self)
end

function Game:newRun(run)
    self.run = run or Run.new()
    self.player = Player.new(0, 0)
    self.camX, self.camY = 0, 0
    self.lookX, self.lookY = 0, 0
    self.waveDef = Waves.get(self.run.wave)
    self.waveTime = 0
    self.weapons = nil
    self.lastReward = nil
    self.popup, self.showStats = nil, false
    self.shopFocus = { row = "offers", col = 1 }
    self:resetField()
    self:refreshBuild()
    self.player.hp = self.player.stats.maxHp
end

-- Recomputes derived stats and weapon instances after any build change.
function Game:refreshBuild()
    local b = Build.compute(self.run)
    self.build = b
    local p = self.player
    p.stats = { speed = b.speed, maxHp = b.maxHp, pickupRadius = b.pickup, regen = b.regen, armor = b.armor }
    if p.hp > b.maxHp then p.hp = b.maxHp end
    Combat.setup(self)
    self.frostShardStats = Combat.defaultShardStats
    for _, inst in ipairs(self.weapons) do
        if inst.w.type == "frost" then self.frostShardStats = inst.s end
    end
    p.stats.range = Combat.maxRange(self)
end

function Game:startWave()
    local run = self.run
    local def = Waves.get(run.wave)
    self.waveDef = def
    self.spawner = Spawner.new(def)
    self.waveTime = 0
    self.waveKills, self.waveFlux, self.fluxCarry = 0, 0, 0
    self.shieldCd, self.shieldTime = 0, 0
    self.popup, self.showStats = nil, false
    self:resetField()
    self:refreshBuild()
    local p = self.player
    p.hp = p.stats.maxHp
    p.invuln = 1
    if def.boss then
        local a = random() * pi * 2
        self.boss = Enemy.newBoss(def.boss, p.x + cos(a) * 420, p.y + sin(a) * 420, def)
        self.enemies[1] = self.boss
        self:emit("bossspawn", { name = def.boss.name, x = self.boss.x, y = self.boss.y })
    end
    self:emit("wavestart", { wave = run.wave, boss = def.boss and def.boss.name, duration = def.duration })
    self:setState("playing")
end

function Game:endWave()
    local list = {}
    for i, e in ipairs(self.enemies) do
        list[i] = { x = e.x, y = e.y, shape = e.def.shape, color = e.def.color, radius = e.radius, rot = e.rot }
    end
    self.enemies, self.bullets, self.bombs, self.projectiles, self.pulses, self.crates = {}, {}, {}, {}, {}, {}
    self.powerups, self.powerupMax = {}, {}
    self.clearTimer = 0
    self:emit("waveclear", { wave = self.run.wave, enemies = list, x = self.player.x, y = self.player.y })
    self:setState("waveclear")
end

function Game:finishWave()
    local run = self.run
    local boss = self.waveDef.boss ~= nil
    local reward = Economy.waveReward(run.wave, boss)
    local interest = self.build.modules.interest and Economy.interest(run) or 0
    Economy.earn(run, reward + interest)
    self.lastReward = { wave = run.wave, reward = reward, interest = interest, kills = self.waveKills,
                        flux = self.waveFlux, boss = boss }
    if run.wave >= Waves.count then
        Run.clear()
        self.savedRun = nil
        self:emit("victory", { x = self.player.x, y = self.player.y })
        self:setState("victory")
        return
    end
    run.wave = run.wave + 1
    Shop.newPhase(run)
    self:saveRun()
    self:setState("shop")
    self.shopFocus = { row = "offers", col = 1 }
    self.popup, self.showStats = nil, false
    self:emit("shopopen", self.lastReward)
end

---------------------------------------------------------------- update

function Game:update(dt, moveX, moveY)
    dt = min(dt, 1 / 20) -- avoid tunneling after hitches

    local st = self.state
    if st == "menu" then
        self.menuTime = self.menuTime + dt
        self.camX = self.menuTime * 35
        self.camY = sin(self.menuTime * 0.25) * 80
        return
    elseif st == "waveclear" then
        self:updateWaveClear(dt)
        return
    elseif st ~= "playing" then
        return -- shop / paused / end screens freeze the world
    end

    self.clock = self.clock + dt
    self.waveTime = self.waveTime + dt
    local def, p = self.waveDef, self.player

    p:update(dt, moveX or 0, moveY or 0)
    if p.stats.regen > 0 and p.hp > 0 then p:heal(p.stats.regen * dt) end
    if self.powerups.invuln then p.invuln = max(p.invuln, 0.05) end
    self:followCamera(dt)

    if not self.bossDefeated then self:spawnEnemies(dt) end
    if self.boss and not self.boss.dead and self.waveTime > def.duration and not self.boss.enraged then
        self.boss.enraged = true
        self:emit("bossenrage", { x = self.boss.x, y = self.boss.y })
    end
    self:updateEnemies(dt)
    Combat.update(self, dt)
    self:updateBullets(dt)
    self:updateShards(dt, false)
    Crates.update(self, dt)

    compact(self.enemies)
    compact(self.shards)
    compact(self.bullets)
    compact(self.crates)

    self:updateShield(dt)
    if p.hp <= 0 then
        if (self.run.specials.phoenix or 0) > 0 then
            self.run.specials.phoenix = nil
            self:refreshBuild()
            p.hp = p.stats.maxHp * 0.5
            p.invuln = 2.5
            Combat.shockwave(self, 40 * def.hp)
            self:emit("revive", { x = p.x, y = p.y })
        else
            Run.clear()
            self.savedRun = nil
            self:emit("gameover", { x = p.x, y = p.y, angle = p.angle, radius = p.radius })
            self:setState("gameover")
            return
        end
    end

    if (def.boss and self.bossDefeated) or (not def.boss and self.waveTime >= def.duration) then
        self:endWave()
    end
end

-- Camera: two first-order smoothing stages (look-ahead offset, then follow), which
-- cannot overshoot. The look-ahead leads slightly in the movement direction, so the
-- player sits a little behind the screen center while moving. View only: gameplay
-- never reads the camera.
function Game:followCamera(dt)
    local p = self.player
    local cc = config.camera
    local lx, ly = p.vx * cc.lookAhead, p.vy * cc.lookAhead
    local len = math.sqrt(lx * lx + ly * ly)
    if len > cc.lookMax then lx, ly = lx / len * cc.lookMax, ly / len * cc.lookMax end
    local lk = min(1, dt * cc.lookSpeed)
    self.lookX = (self.lookX or 0) + (lx - (self.lookX or 0)) * lk
    self.lookY = (self.lookY or 0) + (ly - (self.lookY or 0)) * lk
    local follow = min(1, dt * cc.follow)
    self.camX = self.camX + (p.x + self.lookX - self.camX) * follow
    self.camY = self.camY + (p.y + self.lookY - self.camY) * follow
end

function Game:updateWaveClear(dt)
    self.clock = self.clock + dt
    self.clearTimer = self.clearTimer + dt
    self.player:update(dt, 0, 0)
    self:followCamera(dt)
    Combat.update(self, dt)
    self:updateShards(dt, true)
    compact(self.shards)
    if (self.clearTimer >= 1.6 and #self.shards == 0) or self.clearTimer > 3.5 then
        for _, s in ipairs(self.shards) do Economy.earn(self.run, s.value) end
        self.shards = {}
        self:finishWave()
    end
end

function Game:updateShield(dt)
    local p = self.player
    self.shieldCd = max(0, (self.shieldCd or 0) - dt)
    self.shieldTime = max(0, (self.shieldTime or 0) - dt)
    if self.build.modules.shield and self.shieldCd <= 0 and p.hp > 0 and p.hp < p.stats.maxHp * 0.3 then
        self.shieldCd, self.shieldTime = 40, 3
        p.invuln = max(p.invuln, 3)
        self:emit("shield", { x = p.x, y = p.y })
    end
end

function Game:spawnEnemies(dt)
    local radius = sqrt(self.viewW ^ 2 + self.viewH ^ 2) / 2 + config.spawner.spawnMargin
    local p = self.player
    local progress = self.waveTime / self.waveDef.duration
    local spawned, burst = self.spawner:update(dt, progress, #self.enemies, p.x, p.y, radius)
    for i = 1, #spawned do self.enemies[#self.enemies + 1] = spawned[i] end
    if burst then self:emit("wave") end
end

function Game:updateEnemies(dt)
    local p = self.player
    local enemies = self.enemies
    local slow = self.powerups.slowmo and 0.4 or 1
    local slowPerStack = self.frostShardStats.slowPerStack

    for i = 1, #enemies do
        local e = enemies[i]
        local mul = e:slowFactor(slowPerStack) * slow
        if e.isBoss then mul = mul * Boss.update(self, e, dt * slow) end
        e:update(dt, p.x, p.y, mul)
    end
    local n = #enemies -- summons added this frame join next frame

    -- Soft separation so enemies form a crowd instead of a single dot.
    for i = 1, n do
        local a = enemies[i]
        for j = i + 1, n do
            local b = enemies[j]
            local minDist = a.radius + b.radius
            local dx = b.x - a.x
            if dx < minDist and dx > -minDist then
                local dy = b.y - a.y
                local d2 = dx * dx + dy * dy
                if d2 < minDist * minDist and d2 > 0.0001 then
                    local d = sqrt(d2)
                    local push = (minDist - d) * 0.5 / d
                    local total = a.mass + b.mass
                    local pa, pb = push * b.mass / total, push * a.mass / total
                    a.x, a.y = a.x - dx * pa, a.y - dy * pa
                    b.x, b.y = b.x + dx * pb, b.y + dy * pb
                end
            end
        end
    end

    -- Contact damage (frozen enemies are harmless)
    for i = 1, n do
        local e = enemies[i]
        if not e.dead and e.frozen <= 0 then
            local dx, dy = e.x - p.x, e.y - p.y
            local r = e.radius + p.radius * 0.8
            if dx * dx + dy * dy < r * r then
                local dealt = p:takeDamage(e.damage)
                if dealt then self:onPlayerHurt(dealt) end
            end
        end
    end
end

function Game:updateBullets(dt)
    local p = self.player
    local slow = self.powerups.slowmo and 0.4 or 1
    for _, b in ipairs(self.bullets) do
        b.x, b.y = b.x + b.vx * dt * slow, b.y + b.vy * dt * slow
        b.life = b.life - dt
        if b.life <= 0 then b.dead = true end
        local dx, dy = b.x - p.x, b.y - p.y
        local r = b.r + p.radius * 0.7
        if not b.dead and dx * dx + dy * dy < r * r then
            b.dead = true
            local dealt = p:takeDamage(b.damage)
            if dealt then self:onPlayerHurt(dealt) end
        end
    end
end

function Game:onPlayerHurt(amount)
    local p = self.player
    self:emit("hurt", { x = p.x, y = p.y, amount = amount, hp = p.hp, maxHp = p.stats.maxHp })
end

-- Called by Combat.damage for every kill.
function Game:onKill(e)
    self.run.kills = self.run.kills + 1
    self.waveKills = (self.waveKills or 0) + 1
    Combat.onKill(self, e)
    local scale = e.isBoss and 1 or (self.waveDef.fluxScale or 1)
    local value = e.flux * scale * self.build.fluxMult + (self.fluxCarry or 0)
    if self.build.modules.recycler and random() < 0.3 then value = value + 1 end
    local whole = floor(value)
    self.fluxCarry = value - whole
    if e.isBoss then
        self.bossDefeated = true
        self.run.bossesKilled = self.run.bossesKilled + 1
        self:emit("bosskill", { x = e.x, y = e.y, radius = e.radius, color = e.def.color })
    end
    if whole <= 0 then return end
    local n = min(whole, e.isBoss and 14 or 4)
    local each, rest = floor(whole / n), whole % n
    for k = 1, n do
        local a = random() * pi * 2
        local s = 40 + random() * (e.isBoss and 260 or 90)
        self.shards[#self.shards + 1] = { x = e.x, y = e.y, vx = cos(a) * s, vy = sin(a) * s,
                                          value = each + (k <= rest and 1 or 0), speed = 0, magnet = false,
                                          phase = random() * pi * 2, rot = random() * pi }
    end
end

function Game:updateShards(dt, collectAll)
    local p = self.player
    local pickup = p.stats.pickupRadius
    local all = collectAll or self.powerups.magnet
    local accel = self.build.modules.magnet and 2600 or 1700
    for _, g in ipairs(self.shards) do
        g.phase = g.phase + dt * 4
        local drag = max(0, 1 - dt * 5)
        g.vx, g.vy = g.vx * drag, g.vy * drag
        g.x, g.y = g.x + g.vx * dt, g.y + g.vy * dt
        local dx, dy = p.x - g.x, p.y - g.y
        local d = sqrt(dx * dx + dy * dy)
        if not g.magnet and (all or d < pickup) then
            g.magnet = true
            g.speed = collectAll and 300 or 120
        end
        if g.magnet and d > 0.001 then
            g.speed = g.speed + accel * dt * (collectAll and 2 or 1)
            local step = min(d, g.speed * dt)
            g.x, g.y = g.x + dx / d * step, g.y + dy / d * step
            d = d - step
        end
        if d < p.radius + 6 then
            g.dead = true
            Economy.earn(self.run, g.value)
            self.waveFlux = (self.waveFlux or 0) + g.value
            self:emit("flux", { x = p.x, y = p.y, value = g.value, total = self.run.flux })
        end
    end
end

---------------------------------------------------------------- shop

function Game:shopRows()
    local inv = self.run.inv
    local rows = { { id = "offers", n = #self.run.shop.offers }, { id = "weapons", n = #inv.weapons } }
    if #inv.modules > 0 then rows[#rows + 1] = { id = "modules", n = #inv.modules } end
    if #inv.stash > 0 then rows[#rows + 1] = { id = "stash", n = #inv.stash } end
    rows[#rows + 1] = { id = "buttons", n = #Game.SHOP_BUTTONS }
    return rows
end

-- Keeps the focus on an existing element after inventory changes.
function Game:fixFocus()
    local f = self.shopFocus
    local rows = self:shopRows()
    for _, r in ipairs(rows) do
        if r.id == f.row then
            f.col = max(1, min(f.col, r.n))
            return
        end
    end
    f.row, f.col = "weapons", 1
end

function Game:moveFocus(dx, dy)
    local rows = self:shopRows()
    local f = self.shopFocus
    local ri = 1
    for i, r in ipairs(rows) do
        if r.id == f.row then ri = i end
    end
    local row = rows[ri]
    if dx ~= 0 then
        f.col = (f.col - 1 + dx) % row.n + 1
    else
        local nri = max(1, min(#rows, ri + dy))
        if nri == ri then return end
        local nrow = rows[nri]
        -- keep the horizontal position proportional between rows of different length
        f.col = max(1, min(nrow.n, floor((f.col - 0.5) / row.n * nrow.n) + 1))
        f.row = nrow.id
    end
    self:emit("menu_move")
end

function Game:popupOptions(kind, i)
    local inv = self.run.inv
    local opts = {}
    if kind == "weapon" then
        if Inventory.combinePartner(inv, i) then opts[#opts + 1] = "combine" end
        opts[#opts + 1] = #inv.weapons > 1 and "sell" or "sell_locked"
    elseif kind == "module" then
        opts[#opts + 1] = "sellmodule"
    elseif kind == "stash" then
        opts[#opts + 1] = Inventory.stashCanEquip(inv, i) and "equip" or "equip_locked"
        opts[#opts + 1] = "scrap"
    end
    opts[#opts + 1] = "close"
    return opts
end

function Game:openPopup(kind, i)
    self.popup = { kind = kind, index = i, options = self:popupOptions(kind, i), sel = 1 }
    self:emit("menu_confirm")
end

function Game:closePopup()
    if self.popup then
        self.popup = nil
        self:emit("menu_back")
    end
end

-- Every shop transaction: validated by src/shop.lua, saved on success.
function Game:transaction(name, ok, res, arg)
    if ok then
        arg = arg or {}
        arg.result = res
        self:refreshBuild()
        self:fixFocus()
        self:saveRun()
        self:emit(name, arg)
    else
        self:emit("deny", { reason = res, action = name })
    end
    return ok
end

function Game:buyOffer(i)
    local o = self.run.shop.offers[i]
    if not o then return false end
    self.shopFocus.row, self.shopFocus.col = "offers", i
    local ok, res = Shop.buy(self.run, i)
    return self:transaction("buy", ok, res, ok and { index = i, category = o.category, rarity = o.rarity, id = o.id })
end

function Game:reroll()
    local ok, res = Shop.reroll(self.run)
    return self:transaction("reroll", ok, res, { cost = res })
end

function Game:toggleLock(i)
    local ok, locked = Shop.toggleLock(self.run, i)
    if ok then
        self:saveRun()
        self:emit("lock", { index = i, locked = locked })
    else
        self:emit("deny", { reason = "sold", action = "lock" })
    end
end

function Game:popupExec(opt)
    local pop = self.popup
    if not pop then return end
    local i = pop.index
    local ok
    if opt == "close" then
        self:closePopup()
        return
    elseif opt == "combine" then
        local w = self.run.inv.weapons[i]
        local typeId, tier = w.type, w.tier
        local res
        ok, res = Shop.combine(self.run, i)
        self:transaction("combine", ok, res, { type = typeId, tier = tier + 1 })
        if ok then self.shopFocus.row, self.shopFocus.col = "weapons", res end
    elseif opt == "sell" then
        local res
        ok, res = Shop.sellWeapon(self.run, i)
        self:transaction("sell", ok, res, { value = res })
    elseif opt == "sellmodule" then
        local res
        ok, res = Shop.sellModule(self.run, i)
        self:transaction("sell", ok, res, { value = res })
    elseif opt == "equip" then
        local res
        ok, res = Shop.stashEquip(self.run, i)
        self:transaction("equip", ok, res)
    elseif opt == "scrap" then
        local res
        ok, res = Shop.stashScrap(self.run, i)
        self:transaction("sell", ok, res, { value = res })
    else -- locked option
        self:emit("deny", { reason = opt, action = "popup" })
        return
    end
    if ok then self.popup = nil end
end

function Game:shopButton(id)
    if id == "reroll" then
        self:reroll()
    elseif id == "stats" then
        self.showStats = not self.showStats
        self:emit(self.showStats and "menu_confirm" or "menu_back")
    elseif id == "start" then
        self:startWave()
    end
end

function Game:shopConfirm()
    local f = self.shopFocus
    if f.row == "offers" then
        self:buyOffer(f.col)
    elseif f.row == "weapons" then
        self:openPopup("weapon", f.col)
    elseif f.row == "modules" then
        self:openPopup("module", f.col)
    elseif f.row == "stash" then
        self:openPopup("stash", f.col)
    else
        self:shopButton(Game.SHOP_BUTTONS[f.col])
    end
end

function Game:shopAction(a)
    local pop = self.popup
    if pop then
        if a == "up" or a == "left" then
            pop.sel = (pop.sel - 2) % #pop.options + 1
            self:emit("menu_move")
        elseif a == "down" or a == "right" then
            pop.sel = pop.sel % #pop.options + 1
            self:emit("menu_move")
        elseif a == "confirm" then
            self:popupExec(pop.options[pop.sel])
        elseif a == "back" or a == "pause" then
            self:closePopup()
        end
        return
    end
    local digit = tonumber(a:match("^choice(%d)$"))
    if a == "up" then self:moveFocus(0, -1)
    elseif a == "down" then self:moveFocus(0, 1)
    elseif a == "left" then self:moveFocus(-1, 0)
    elseif a == "right" then self:moveFocus(1, 0)
    elseif a == "confirm" then self:shopConfirm()
    elseif digit then self:buyOffer(digit)
    elseif a == "reroll" then self:reroll()
    elseif a == "lock" then
        if self.shopFocus.row == "offers" then self:toggleLock(self.shopFocus.col) end
    elseif a == "stats" then self:shopButton("stats")
    elseif a == "next" then self:startWave()
    elseif a == "back" and self.showStats then self:shopButton("stats")
    elseif a == "pause" or a == "back" then
        self.pauseReturn = "shop"
        self:emit("pause")
        self:setState("paused")
    end
end

---------------------------------------------------------------- input actions

-- Abstract actions: up, down, left, right, confirm, back, pause, choice1..4,
-- reroll, lock, stats, next
function Game:action(a)
    local st = self.state
    if st == "playing" then
        if a == "pause" or a == "back" then
            self.pauseReturn = "playing"
            self:emit("pause")
            self:setState("paused")
        end
        return
    elseif st == "shop" then
        self:shopAction(a)
        return
    elseif st == "waveclear" then
        return
    end

    local items = self:menuItems()
    if not items then return end
    local item = items[self.menuIndex]
    if a == "up" then
        self.menuIndex = (self.menuIndex - 2) % #items + 1
        self:emit("menu_move")
    elseif a == "down" then
        self.menuIndex = self.menuIndex % #items + 1
        self:emit("menu_move")
    elseif st == "settings" and (a == "left" or a == "right") then
        self:adjustSetting(item, a == "left" and -0.1 or 0.1)
    elseif a == "confirm" then
        self:activate(item.id)
    elseif a == "pause" or a == "back" then
        if st == "paused" then
            self:activate("resume")
        elseif st == "settings" then
            self:activate(self.settingsPage == "controls" and "controlsback" or "back")
        elseif st == "menu" and self.menuPage == "play" then
            self:activate("menuback")
        end
    end
end

function Game:activate(id)
    if id == "play" then
        if not self.savedRun then return self:activate("start") end
        self.menuPage = "play"
        self.menuIndex = 1
        self:emit("menu_confirm")
    elseif id == "menuback" then
        self.menuPage = "main"
        self.menuIndex = 1
        self:emit("menu_back")
    elseif id == "controls" then
        self.settingsPage = "controls"
        self.menuIndex = 1
        self:emit("menu_confirm")
    elseif id == "controlsback" then
        self.settingsPage = nil
        self.menuIndex = indexOf(self:menuItems(), "controls")
        self:emit("menu_back")
    elseif id == "start" or id == "restart" then
        Run.clear()
        self.savedRun = nil
        self:newRun()
        self:emit("start")
        self:startWave()
    elseif id == "continue" then
        local run = Run.load()
        if not run then
            self.savedRun = nil
            self:emit("deny", { reason = "save" })
            return
        end
        self:newRun(run)
        self:emit("start")
        self:setState("shop")
        self:emit("shopopen", nil)
    elseif id == "resume" then
        self:emit("resume")
        self:setState(self.pauseReturn)
    elseif id == "mainmenu" then
        self:newRun()
        self:refreshSave()
        self:emit("menu_back")
        self:setState("menu")
    elseif id == "settings" then
        self.settingsReturn = self.state
        self:emit("menu_confirm")
        self:setState("settings")
    elseif id == "back" then
        local target = self.settingsReturn
        self:emit("menu_back")
        self:setState(target)
        self.menuIndex = indexOf(self:menuItems(), "settings")
    elseif id == "mute" then
        self.settings.mute = not self.settings.mute
        self:emit("settings")
        self:emit("menu_confirm")
    elseif self.settings[id] ~= nil and type(self.settings[id]) == "number" then
        self:emit("menu_move")
    elseif id == "quit" then
        self.quitRequested = true
    end
end

-- Sliders: delta in [-1, 1]; toggles flip on any delta.
function Game:adjustSetting(item, delta)
    if item.kind == "slider" then
        self:setSetting(item.id, self.settings[item.id] + delta)
    elseif item.kind == "toggle" then
        self:activate(item.id)
    end
end

function Game:setSetting(id, value)
    value = floor(max(0, min(1, value)) * 20 + 0.5) / 20 -- 5 % steps
    if self.settings[id] == value then return end
    self.settings[id] = value
    self:emit("settings")
    self:emit("menu_move")
end

-- hit: result of UI.hitTest. alt: secondary button (right click locks offers).
function Game:pointerSelect(hit, alt)
    local k = hit.kind
    if k == "pause" then
        if self.state == "playing" or self.state == "shop" then self:action("pause") end
    elseif k == "offer" then
        if alt then self:toggleLock(hit.index) else self:buyOffer(hit.index) end
    elseif k == "lock" then
        self.shopFocus.row, self.shopFocus.col = "offers", hit.index
        self:toggleLock(hit.index)
    elseif k == "weapons" or k == "modules" or k == "stash" then
        self.shopFocus.row, self.shopFocus.col = k, hit.index
        self:openPopup(k == "weapons" and "weapon" or k == "modules" and "module" or "stash", hit.index)
    elseif k == "shopbtn" then
        self.shopFocus.row, self.shopFocus.col = "buttons", hit.index
        self:shopButton(Game.SHOP_BUTTONS[hit.index])
    elseif k == "popup" then
        if self.popup then
            self.popup.sel = hit.index
            self:popupExec(self.popup.options[hit.index])
        end
    elseif k == "popupbg" then
        self:closePopup()
    elseif k == "statsbg" then
        self:shopButton("stats")
    elseif k == "menu" or k == "setting" then
        local items = self:menuItems()
        local item = items and items[hit.index]
        if not item then return end
        self.menuIndex = hit.index
        if item.kind == "slider" then
            if hit.frac then self:setSetting(item.id, hit.frac) end
        else
            self:activate(item.id)
        end
    end
end

-- Mouse/finger drag on a settings slider.
function Game:pointerDrag(hit)
    if hit.kind ~= "setting" or not hit.frac then return end
    local item = self:menuItems()[hit.index]
    if item and item.kind == "slider" then
        self.menuIndex = hit.index
        self:setSetting(item.id, hit.frac)
    end
end

function Game:pointerHover(hit)
    local k = hit.kind
    if k == "offer" or k == "weapons" or k == "modules" or k == "stash" or k == "shopbtn" or k == "lock" then
        local row = (k == "offer" or k == "lock") and "offers" or k == "shopbtn" and "buttons" or k
        local f = self.shopFocus
        if not self.popup and (f.row ~= row or f.col ~= hit.index) then
            f.row, f.col = row, hit.index
            self:emit("menu_move")
        end
    elseif k == "popup" and self.popup and self.popup.sel ~= hit.index then
        self.popup.sel = hit.index
        self:emit("menu_move")
    elseif (k == "menu" or k == "setting") and self.menuIndex ~= hit.index then
        self.menuIndex = hit.index
        self:emit("menu_move")
    end
end

function Game:onFocusLost()
    if self.state == "playing" or self.state == "shop" then self:action("pause") end
end

return Game
