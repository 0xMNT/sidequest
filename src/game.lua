-- Game state and simulation. Pure logic: no drawing, no direct input polling.
-- States: menu, settings, playing, levelup, paused, gameover, victory
local config = require("src.config")
local Player = require("src.player")
local Spawner = require("src.spawner")
local Projectile = require("src.projectile")
local Upgrades = require("src.upgrades")

local atan2 = math.atan2 or math.atan
local sqrt, cos, sin, min, max, floor, pi = math.sqrt, math.cos, math.sin, math.min, math.max, math.floor, math.pi
local random = love.math.random
local colors = config.colors
local fx = config.effects

local Game = {}
Game.__index = Game

local MENUS = {
    menu     = { { id = "start", label = "Spielen" }, { id = "settings", label = "Einstellungen" },
                 { id = "quit", label = "Beenden" } },
    paused   = { { id = "resume", label = "Weiter" }, { id = "settings", label = "Einstellungen" },
                 { id = "restart", label = "Neustart" }, { id = "mainmenu", label = "Hauptmenü" } },
    settings = { { id = "master", label = "Master-Lautstärke", kind = "slider" },
                 { id = "music", label = "Musik", kind = "slider" },
                 { id = "sfx", label = "Soundeffekte", kind = "slider" },
                 { id = "mute", label = "Stumm", kind = "toggle" },
                 { id = "back", label = "Zurück", kind = "button" } },
    gameover = { { id = "restart", label = "Nochmal" }, { id = "mainmenu", label = "Hauptmenü" } },
}
MENUS.victory = MENUS.gameover

-- Removes entries flagged `dead` in place, keeping order.
local function compact(list)
    local n, j = #list, 1
    for i = 1, n do
        local v = list[i]
        if not v.dead then
            list[j] = v
            j = j + 1
        end
    end
    for i = j, n do list[i] = nil end
end

function Game.new(opts)
    opts = opts or {}
    local self = setmetatable({}, Game)
    self.canQuit = opts.canQuit ~= false
    self.settings = opts.settings or { master = 1, music = 1, sfx = 1, mute = false }
    self.settingsReturn = "menu"
    self.events = {} -- gameplay events for audio etc., drained by main.lua
    self.viewW, self.viewH = 1280, config.virtualHeight
    self.menuTime = 0
    self.quitRequested = false
    self:reset()
    self.state = "menu"
    return self
end

function Game:reset()
    self.player = Player.new(0, 0)
    self.enemies, self.projectiles, self.gems = {}, {}, {}
    self.particles, self.texts = {}, {}
    self.spawner = Spawner.new()
    self.time = 0
    self.kills = 0
    self.shake = 0
    self.camX, self.camY = 0, 0
    self.choices = nil
    self.choiceIndex = 1
    self.pendingLevels = 0
    self.menuIndex = 1
end

-- Queues an event for presentation layers (audio). Logic never plays sounds itself.
function Game:emit(name, arg)
    self.events[#self.events + 1] = { name = name, arg = arg }
end

function Game:setState(state)
    self.state = state
    self.menuIndex = 1
end

function Game:setView(w, h)
    self.viewW, self.viewH = w, h
end

function Game:xpToNext(level)
    return floor(config.xp.base * level ^ config.xp.exponent)
end

function Game:menuItems()
    local items = MENUS[self.state]
    if self.state == "menu" and not self.canQuit then return { items[1], items[2] } end
    return items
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
    elseif st == "gameover" or st == "victory" then
        self:updateEffects(dt)
        return
    elseif st ~= "playing" then
        return -- paused / levelup freeze the world
    end

    self.time = self.time + dt
    if self.time >= config.winTime then
        self.time = config.winTime
        self:ring(self.player.x, self.player.y, colors.xp, 400, 1.2)
        self:emit("victory")
        self:setState("victory")
        return
    end

    local p = self.player
    p:update(dt, moveX or 0, moveY or 0)

    local follow = min(1, dt * 10)
    self.camX = self.camX + (p.x - self.camX) * follow
    self.camY = self.camY + (p.y - self.camY) * follow

    self:spawnEnemies(dt)
    self:updateEnemies(dt)
    self:updateWeapon()
    self:updateProjectiles(dt)
    self:updateGems(dt)
    self:updateEffects(dt)
    self.shake = max(0, self.shake - dt * 30)

    compact(self.enemies)
    compact(self.projectiles)
    compact(self.gems)

    if p.hp <= 0 then
        self:burst(p.x, p.y, colors.player, 50, 380, 3, 1.0)
        self:ring(p.x, p.y, colors.player, 160, 0.8)
        self.shake = 14
        self:emit("gameover")
        self:setState("gameover")
        return
    end

    self:checkLevelUp()
end

function Game:spawnEnemies(dt)
    local radius = sqrt(self.viewW ^ 2 + self.viewH ^ 2) / 2 + config.spawner.spawnMargin
    local p = self.player
    local spawned, burst = self.spawner:update(dt, self.time, #self.enemies, p.x, p.y, radius)
    for i = 1, #spawned do self.enemies[#self.enemies + 1] = spawned[i] end
    if burst then self:emit("wave") end
end

function Game:updateEnemies(dt)
    local p = self.player
    local enemies = self.enemies
    local n = #enemies

    for i = 1, n do enemies[i]:update(dt, p.x, p.y) end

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

    -- Contact damage
    for i = 1, n do
        local e = enemies[i]
        local dx, dy = e.x - p.x, e.y - p.y
        local r = e.radius + p.radius * 0.8
        if dx * dx + dy * dy < r * r and p:takeDamage(e.damage) then
            self:onPlayerHurt(e.damage)
        end
    end
end

function Game:onPlayerHurt(amount)
    local p = self.player
    self.shake = fx.shakeOnHurt
    self:emit("hurt")
    self:floatText(p.x, p.y - 24, "-" .. amount, colors.hp)
    self:burst(p.x, p.y, colors.hp, 14, 220, 2, 0.4)
end

function Game:updateWeapon()
    local p = self.player
    if p.fireTimer > 0 then return end

    local s = p.stats
    local target, best = nil, s.range * s.range
    for _, e in ipairs(self.enemies) do
        local dx, dy = e.x - p.x, e.y - p.y
        local d2 = dx * dx + dy * dy
        if d2 < best then best, target = d2, e end
    end
    if not target then return end

    local angle = atan2(target.y - p.y, target.x - p.x)
    local n = s.projectileCount
    for i = 1, n do
        local a = angle + (i - (n + 1) / 2) * s.spread
        self.projectiles[#self.projectiles + 1] =
            Projectile.new(p.x + cos(a) * p.radius, p.y + sin(a) * p.radius, a, s)
    end
    p.fireTimer = s.cooldown
    self:emit("shoot", n)
    self:burst(p.x + cos(angle) * p.radius, p.y + sin(angle) * p.radius, colors.projectile, 3, 120, 1.5, 0.15)
end

function Game:updateProjectiles(dt)
    local enemies = self.enemies
    for _, pr in ipairs(self.projectiles) do
        pr:update(dt)
        if not pr.dead then
            for _, e in ipairs(enemies) do
                if not e.dead and not pr.hits[e] then
                    local dx, dy = e.x - pr.x, e.y - pr.y
                    local r = e.radius + pr.radius
                    if dx * dx + dy * dy < r * r then
                        pr.hits[e] = true
                        self:damageEnemy(e, pr.damage, pr.vx / pr.speed, pr.vy / pr.speed, pr.knockback)
                        pr.pierce = pr.pierce - 1
                        if pr.pierce < 0 then
                            pr.dead = true
                            break
                        end
                    end
                end
            end
        end
    end
end

function Game:damageEnemy(e, baseDamage, nx, ny, knockback)
    local dmg = max(1, floor(baseDamage * (0.85 + random() * 0.3) + 0.5))
    local killed = e:hit(dmg, nx, ny, knockback)
    if not killed then self:emit("hit", e.typeId) end
    self:floatText(e.x, e.y - e.radius, dmg, colors.damage)
    self:burst(e.x - nx * e.radius, e.y - ny * e.radius, e.def.color, 4, 160, 1.5, 0.25)

    if killed then
        self:emit("kill", e.typeId)
        e.dead = true
        self.kills = self.kills + 1
        self.gems[#self.gems + 1] = { x = e.x, y = e.y, value = e.xp, speed = 0, magnet = false,
                                      phase = random() * pi * 2, dead = false }
        self:burst(e.x, e.y, e.def.color, 10 + floor(e.radius / 2), 260, 2.5, 0.6)
        self:ring(e.x, e.y, e.def.color, e.radius * 2.6, 0.35)
    end
end

function Game:updateGems(dt)
    local p = self.player
    local pickup = p.stats.pickupRadius
    for _, g in ipairs(self.gems) do
        g.phase = g.phase + dt * 4
        local dx, dy = p.x - g.x, p.y - g.y
        local d = sqrt(dx * dx + dy * dy)
        if not g.magnet and d < pickup then
            g.magnet = true
            g.speed = 120
        end
        if g.magnet and d > 0.001 then
            g.speed = g.speed + config.xp.magnetAccel * dt
            local step = min(d, g.speed * dt)
            g.x, g.y = g.x + dx / d * step, g.y + dy / d * step
            d = d - step
        end
        if d < p.radius + 6 then
            g.dead = true
            p.xp = p.xp + g.value
            self:emit("pickup")
            self:burst(p.x, p.y, colors.xp, 3, 90, 1.5, 0.25)
        end
    end
end

function Game:checkLevelUp()
    local p = self.player
    local need = self:xpToNext(p.level)
    while p.xp >= need do
        p.xp = p.xp - need
        p.level = p.level + 1
        p:heal(p.stats.maxHp * config.player.levelUpHeal)
        self.pendingLevels = self.pendingLevels + 1
        need = self:xpToNext(p.level)
    end
    if self.pendingLevels > 0 then
        self:ring(p.x, p.y, colors.accent, 220, 0.6)
        self:emit("levelup")
        self:openLevelUp()
    end
end

function Game:openLevelUp()
    self.choices = Upgrades.roll(self.player.upgradeLevels, 3)
    self.choiceIndex = 1
    self:setState("levelup")
end

function Game:chooseUpgrade(index)
    local u = self.choices and self.choices[index]
    if not u then return end
    local p = self.player
    Upgrades.apply(p, u)
    self:emit("upgrade")
    self.pendingLevels = self.pendingLevels - 1
    if self.pendingLevels > 0 then
        self:openLevelUp()
    else
        self.choices = nil
        p.invuln = max(p.invuln, 0.4) -- short grace period after the pause
        self:setState("playing")
    end
end

---------------------------------------------------------------- effects

function Game:addParticle(p)
    if #self.particles < fx.maxParticles then self.particles[#self.particles + 1] = p end
end

function Game:burst(x, y, color, count, speed, size, life)
    for _ = 1, count do
        local a = random() * 2 * pi
        local s = speed * (0.3 + random() * 0.7)
        local l = life * (0.5 + random() * 0.5)
        self:addParticle({ kind = "spark", x = x, y = y, vx = cos(a) * s, vy = sin(a) * s,
                           life = l, maxLife = l, size = size, color = color, drag = 4 })
    end
end

function Game:ring(x, y, color, radius, life)
    self:addParticle({ kind = "ring", x = x, y = y, vx = 0, vy = 0, radius = radius,
                       life = life, maxLife = life, color = color, drag = 0 })
end

function Game:floatText(x, y, text, color)
    if #self.texts >= fx.maxTexts then return end
    self.texts[#self.texts + 1] = { x = x + (random() - 0.5) * 12, y = y, vy = -70, text = tostring(text),
                                    life = fx.textLife, maxLife = fx.textLife, color = color }
end

function Game:updateEffects(dt)
    for _, p in ipairs(self.particles) do
        p.life = p.life - dt
        if p.life <= 0 then
            p.dead = true
        else
            local d = max(0, 1 - p.drag * dt)
            p.vx, p.vy = p.vx * d, p.vy * d
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
        end
    end
    compact(self.particles)

    for _, t in ipairs(self.texts) do
        t.life = t.life - dt
        t.y = t.y + t.vy * dt
        t.vy = t.vy * max(0, 1 - 3 * dt)
        if t.life <= 0 then t.dead = true end
    end
    compact(self.texts)
end

---------------------------------------------------------------- input actions

-- Abstract actions: up, down, left, right, confirm, back, pause, choice1..3
function Game:action(a)
    local st = self.state
    if st == "playing" then
        if a == "pause" or a == "back" then
            self:emit("pause")
            self:setState("paused")
        end
        return
    end

    if st == "levelup" then
        local n = #self.choices
        local digit = tonumber(a:match("^choice(%d)$"))
        if digit then
            self:chooseUpgrade(digit)
        elseif a == "left" or a == "up" then
            self.choiceIndex = (self.choiceIndex - 2) % n + 1
            self:emit("menu_move")
        elseif a == "right" or a == "down" then
            self.choiceIndex = self.choiceIndex % n + 1
            self:emit("menu_move")
        elseif a == "confirm" then
            self:chooseUpgrade(self.choiceIndex)
        end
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
            self:activate("back")
        end
    end
end

function Game:activate(id)
    if id == "start" or id == "restart" then
        self:reset()
        self:emit("start")
        self:setState("playing")
    elseif id == "resume" then
        self:emit("resume")
        self:setState("playing")
    elseif id == "mainmenu" then
        self:reset()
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
        self.menuIndex = 2 -- "Einstellungen" in both menus
    elseif id == "mute" then
        self.settings.mute = not self.settings.mute
        self:emit("settings")
        self:emit("menu_confirm")
    elseif id == "master" or id == "music" or id == "sfx" then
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
    value = math.floor(math.max(0, math.min(1, value)) * 20 + 0.5) / 20 -- 5 % steps
    if self.settings[id] == value then return end
    self.settings[id] = value
    self:emit("settings")
    self:emit("menu_move")
end

-- hit: result of UI.hitTest ({kind = "menu"|"choice"|"pause"|"setting", index = n, frac = 0..1})
function Game:pointerSelect(hit)
    if hit.kind == "pause" then
        if self.state == "playing" then self:action("pause") end
    elseif hit.kind == "choice" then
        self:chooseUpgrade(hit.index)
    elseif hit.kind == "menu" or hit.kind == "setting" then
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
    if hit.kind == "choice" and self.choiceIndex ~= hit.index then
        self.choiceIndex = hit.index
        self:emit("menu_move")
    elseif (hit.kind == "menu" or hit.kind == "setting") and self.menuIndex ~= hit.index then
        self.menuIndex = hit.index
        self:emit("menu_move")
    end
end

function Game:onFocusLost()
    if self.state == "playing" then self:action("pause") end
end

return Game
