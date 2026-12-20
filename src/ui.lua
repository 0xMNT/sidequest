-- HUD, menus, shop, inventory and overlays (screen space, virtual units).
-- Presentation only: animation state lives here and is driven by UI.update
-- and UI.event; the game state is read, never changed.
local config = require("src.config")
local Shapes = require("src.shapes")
local Typo = require("src.typo")
local Menu = require("src.menu")
local Tween = require("src.tween")
local W = require("src.data.weapons")
local Items = require("src.data.items")
local Waves = require("src.data.waves")
local Build = require("src.build")
local Economy = require("src.economy")
local Inventory = require("src.inventory")
local Shop = require("src.shop")

local lg = love.graphics
local floor, max, min, sin, cos, abs, pi = math.floor, math.max, math.min, math.sin, math.cos, math.abs, math.pi
local colors = config.colors
local P = config.palette
local INK, CARD, PAPER = P.ink, P.card, P.paper
local function ink(a) lg.setColor(INK[1], INK[2], INK[3], a or 1) end

local UI = {}

---------------------------------------------------------------- typography

-- Fonts live in src/typo.lua: pixel font for titles and numbers, smooth font for text.
UI.resize = Typo.resize
UI.text = Typo.text
UI.textCentered = Typo.textCentered
UI.textHeight = Typo.height
UI.textWidth = Typo.width
local wrap = Typo.wrap

local function centered(key, str, y, w)
    UI.text(key, str, 0, y, "center", w)
end

-- Chromatic split title: magenta/cyan offsets plus the main color.
-- One line of text, shrunk to fit maxW instead of wrapping.
local function fitText(key, str, x, y, maxW)
    local tw = UI.textWidth(key, str)
    local k = tw > maxW and maxW / tw or 1
    lg.push()
    lg.translate(x, y)
    lg.scale(k, k)
    UI.text(key, str, 0, 0)
    lg.pop()
end

-- Title with a hard offset print shadow.
local function printText(key, str, y, w, color, x)
    x = x or 0
    local a = color[4] or 1
    ink(a)
    UI.text(key, str, x + 2.5, y + 3, "center", w)
    lg.setColor(color)
    UI.text(key, str, x, y, "center", w)
end

-- Per-letter wave for big titles with a hard ink shadow; shrinks to fit narrow screens.
local function waveTitle(key, str, cy, w, color, t, amp)
    str = Typo.prep(key, str)
    local f = Typo.font(key)
    local scale = Typo.scale()
    local fit = min(1, (w - 40) / (f:getWidth(str) / scale))
    local k = fit / scale
    local total = f:getWidth(str) * k
    local x = w / 2 - total / 2
    lg.setFont(f)
    local i = 0
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local cw = f:getWidth(ch) * k
        local dy = sin(t * 2.2 + i * 0.45) * (amp or 4)
        ink(color[4] or 1)
        lg.print(ch, x + 3 * fit, cy + dy + 4 * fit, 0, k, k)
        lg.setColor(color)
        lg.print(ch, x, cy + dy, 0, k, k)
        x = x + cw
        i = i + 1
    end
end

local function formatTime(t)
    t = max(0, t)
    return string.format("%d:%02d", floor(t / 60), floor(t % 60))
end

local function dec(v, n)
    return string.format("%." .. (n or 1) .. "f", v)
end

local function inside(r, x, y)
    return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local function mix(a, b, k)
    return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

local function rarityDef(i) return config.rarity[config.rarityOrder[i]] end

---------------------------------------------------------------- item descriptions

-- Weapon values as { label, value } pairs (used for cards, popups and combine previews).
function UI.weaponFields(s)
    local f = { { "Damage", tostring(floor(s.damage + 0.5)) } }
    if s.cooldown then f[#f + 1] = { "Cooldown", dec(s.cooldown, 2) .. " s" } end
    if s.type == "laser" then
        f[#f + 1] = { "Beam width", tostring(floor(s.width + 0.5)) }
        f[#f + 1] = { "Burn", floor(s.burnDps * 100 + 0.5) .. "%/s · " .. dec(s.burnTime) .. " s" }
    elseif s.type == "chain" then
        f[#f + 1] = { "Jumps", tostring(s.jumps) }
        f[#f + 1] = { "Jump range", tostring(floor(s.jumpRange + 0.5)) }
    elseif s.type == "frost" then
        f[#f + 1] = { "Freezes after", s.freezeAt .. " hits" }
        f[#f + 1] = { "Freeze time", dec(s.freezeTime) .. " s" }
    elseif s.type == "cluster" then
        f[#f + 1] = { "Radius", tostring(floor(s.radius + 0.5)) }
        f[#f + 1] = { "Bomblets", tostring(s.bomblets) }
    elseif s.type == "orbital" then
        f[#f + 1] = { "Satellites", tostring(s.satellites) }
        f[#f + 1] = { "Hit every", dec(s.hitInterval, 2) .. " s" }
    elseif s.type == "pulse" then
        f[#f + 1] = { "Radius", tostring(floor(s.radius + 0.5)) }
        f[#f + 1] = { "Knockback", tostring(floor(s.knockback + 0.5)) }
    end
    if s.range then f[#f + 1] = { "Range", tostring(floor(s.range + 0.5)) } end
    f[#f + 1] = { "Power", tostring(floor(Build.weaponPower(s) + 0.5)) }
    return f
end

local function statText(id, value)
    local def = Items.stats[id]
    return string.format(def.fmt, value)
end

-- Everything a shop card shows about an offer.
local function offerInfo(game, o)
    local run, b = game.run, game.build
    local info = { rarity = o.rarity }
    if o.category == "weapon" then
        local d = W.types[o.id]
        info.name, info.kind, info.element, info.icon, info.desc = d.name, "Weapon", d.element, o.id, d.desc
        local f = UI.weaponFields(Build.weaponStats(b, run, { type = o.id, tier = o.rarity }))
        info.values = { f[1][1] .. " " .. f[1][2] .. (f[2][1] == "Cooldown" and (" · " .. f[2][2]) or ""),
                        f[3][1] .. " " .. f[3][2] }
    elseif o.category == "weaponmod" then
        local m = Items.weaponMods[o.id]
        local lvl = run.weaponMods[o.id] or 0
        info.name, info.kind, info.element, info.icon = m.name, "Weapon Upgrade", W.types[o.id].element, o.id
        info.desc = m.desc
        info.values = { "Level " .. (lvl + 1) .. "/" .. m.maxLevel }
        info.plus = true
    elseif o.category == "module" then
        local m = Items.modules[o.id]
        info.name, info.kind, info.icon, info.desc = m.name, "Module", m.icon, m.desc
    elseif o.category == "stat" then
        local d = Items.stats[o.id]
        info.name, info.kind, info.icon = d.name, "Stat", d.icon
        info.desc = statText(o.id, o.value)
    else
        local d = Items.specials[o.id]
        info.name, info.kind, info.icon, info.desc = d.name, "Special", d.icon, d.desc
    end
    return info
end

local STATUS_TEXT = { poor = "Not enough flux", full = "No free slot", owned = "Already owned",
                      maxed = "Max level", invalid = "Not usable" }

---------------------------------------------------------------- layout

local function menuRects(game)
    local items = game:menuItems()
    if not items or game.state == "settings" then return {} end
    if game.state == "menu" then return Menu.buttonRects(game) end
    local w, h, gap = min(320, game.viewW - 60), 54, 14
    local top = game.viewH * (game.state == "paused" and 0.4 or 0.58)
    local rects = {}
    for i = 1, #items do
        rects[i] = { x = game.viewW / 2 - w / 2, y = top + (i - 1) * (h + gap), w = w, h = h }
    end
    return rects
end
UI.menuRects = menuRects

local GROUP_TITLES = { audio = "Audio", video = "Graphics" }

-- Settings card: rows (sliders, toggle) and two buttons in one row at the bottom.
-- On the controls page only the back button is interactive.
local function settingsCard(game)
    local w, h = game.viewW, game.viewH
    local cw = min(640, w - 24)
    local narrow = cw < 520
    local card = { x = w / 2 - cw / 2, y = h * 0.15, w = cw, narrow = narrow }
    card.h = h * 0.8
    return card
end

local function settingsRects(game)
    local items = game:menuItems()
    local card = settingsCard(game)
    local pad = card.narrow and 14 or 28
    local rowH, gap = card.narrow and 38 or 40, 6
    local x, w = card.x + pad, card.w - pad * 2
    local sliderW = card.narrow and w * 0.32 or 250
    local rects, group = {}, nil
    if game.settingsPage == "controls" then
        card.h = min(game.viewH * 0.82, 64 + 10 * 32 + 140)
        local bw = min(240, w)
        rects[1] = { x = card.x + card.w / 2 - bw / 2, y = card.y + card.h - 72, w = bw, h = 50, group = "button" }
        return rects, card
    end
    local y = card.y + 26
    local buttons = {}
    for i = 1, #items do
        local it = items[i]
        if it.kind == "button" then
            buttons[#buttons + 1] = i
        else
            local g = it.group or "audio"
            if g ~= group then
                y = y + 30
                group = g
            end
            local r = { x = x, y = y, w = w, h = rowH, group = g }
            if it.kind == "slider" then
                r.slider = { x = x + w - sliderW - (card.narrow and 66 or 78), y = y + rowH / 2 - 7, w = sliderW, h = 14 }
            end
            rects[i] = r
            y = y + rowH + gap
        end
    end
    y = y + 22
    local bw = (w - 16) / 2
    for k, i in ipairs(buttons) do
        rects[i] = { x = x + (k - 1) * (bw + 16), y = y, w = bw, h = 50, group = "button" }
    end
    card.h = y + 50 + pad - card.y
    return rects, card
end

local function pauseButtonRect(game)
    return { x = game.viewW - 56, y = 16, w = 40, h = 40 }
end

-- Shop layout: wide (two inventory panels side by side) or narrow (stacked).
local function shopLayout(game)
    local w, h = game.viewW, game.viewH
    local L = { offers = {}, locks = {}, weapons = {}, modules = {}, stash = {}, buttons = {} }
    local n = #game.run.shop.offers
    local slots = config.economy.weaponSlots
    local nStash = #game.run.inv.stash
    L.narrow = w < 940
    if not L.narrow then
        local gap = 18
        local cw, ch = min(236, (w - 80 - (n - 1) * gap) / n), 262
        local x0 = w / 2 - (n * cw + (n - 1) * gap) / 2
        for i = 1, n do L.offers[i] = { x = x0 + (i - 1) * (cw + gap), y = 80, w = cw, h = ch } end
        local slot, sg = 58, 8
        local pw = slots * slot + (slots - 1) * sg
        local py = 80 + ch + 46
        local lx, rx = w / 2 - pw - 24, w / 2 + 24
        for i = 1, slots do
            L.weapons[i] = { x = lx + (i - 1) * (slot + sg), y = py, w = slot, h = slot }
            L.modules[i] = { x = rx + (i - 1) * (slot + sg), y = py, w = slot, h = slot }
        end
        L.weaponTitle, L.moduleTitle = { x = lx, y = py - 22, w = pw }, { x = rx, y = py - 22, w = pw }
        local ss, sy = 50, py + slot + 40
        local sx = w / 2 - (nStash * ss + (nStash - 1) * 8) / 2
        for i = 1, nStash do L.stash[i] = { x = sx + (i - 1) * (ss + 8), y = sy, w = ss, h = ss } end
        L.stashTitle = { x = 0, y = sy - 20, w = w }
        local bw = { 200, 150, 280 }
        local total = bw[1] + bw[2] + bw[3] + 32
        local bx = w / 2 - total / 2
        for i = 1, 3 do
            L.buttons[i] = { x = bx, y = h - 94, w = bw[i], h = 54 }
            bx = bx + bw[i] + 16
        end
    else
        local cw, ch = (w - 30) / 2, 134
        for i = 1, n do
            local col, row = (i - 1) % 2, floor((i - 1) / 2)
            L.offers[i] = { x = 10 + col * (cw + 10), y = 62 + row * (ch + 10), w = cw, h = ch }
        end
        local slot, sg = min(52, (w - 20 - (slots - 1) * 6) / slots), 6
        local pw = slots * slot + (slots - 1) * sg
        local lx = w / 2 - pw / 2
        local wy = 62 + 2 * (ch + 10) + 26
        local my = wy + slot + 28
        for i = 1, slots do
            L.weapons[i] = { x = lx + (i - 1) * (slot + sg), y = wy, w = slot, h = slot }
            L.modules[i] = { x = lx + (i - 1) * (slot + sg), y = my, w = slot, h = slot }
        end
        L.weaponTitle, L.moduleTitle = { x = lx, y = wy - 18, w = pw }, { x = lx, y = my - 18, w = pw }
        local ss, sy = 44, my + slot + 28
        local sx = w / 2 - (nStash * ss + (nStash - 1) * 6) / 2
        for i = 1, nStash do L.stash[i] = { x = sx + (i - 1) * (ss + 6), y = sy, w = ss, h = ss } end
        L.stashTitle = { x = 0, y = sy - 18, w = w }
        local bw = (w - 20 - 16) / 3
        for i = 1, 3 do L.buttons[i] = { x = 10 + (i - 1) * (bw + 8), y = h - 70, w = bw, h = 50 } end
    end
    for i, r in ipairs(L.offers) do
        L.locks[i] = { x = r.x + r.w - 38, y = r.y + 1, w = 36, h = L.narrow and 24 or 28 }
    end
    return L
end
UI.shopLayout = shopLayout

---------------------------------------------------------------- popup content

local OPTION_LABELS = {
    close = "Close", equip = "Equip", equip_locked = "Equip (no free slot)",
    sell_locked = "Sell (last weapon)",
}

local function popupContent(game)
    local pop = game.popup
    local run, inv = game.run, game.run.inv
    local c = { lines = {}, preview = {}, options = {} }
    local item
    if pop.kind == "weapon" then
        local w = inv.weapons[pop.index]
        if not w then return nil end
        local d = W.types[w.type]
        local rd = rarityDef(w.tier)
        c.title, c.color, c.sub = d.name, rd.color, rd.label .. " · " .. W.elements[d.element].label
        local fields = UI.weaponFields(Build.weaponStats(game.build, run, w))
        for _, f in ipairs(fields) do c.lines[#c.lines + 1] = f[1] .. " " .. f[2] end
        local prev = Inventory.combinePreview(inv, pop.index)
        if prev then
            c.previewTitle = "Combining gives " .. rarityDef(prev.tier).label .. ":"
            local nf = UI.weaponFields(Build.weaponStats(game.build, run, prev))
            for k, f in ipairs(nf) do
                local old = fields[k]
                if old and old[2] ~= f[2] then c.preview[#c.preview + 1] = f[1] .. " " .. old[2] .. " → " .. f[2] end
            end
        end
        c.icon, c.iconColor = w.type, d.color
        item = { sell = Economy.sellValue(w), next = prev and rarityDef(prev.tier).label }
    elseif pop.kind == "module" then
        local id = inv.modules[pop.index]
        if not id then return nil end
        local m = Items.modules[id]
        local rd = config.rarity[m.rarity]
        c.title, c.color, c.sub, c.desc = m.name, rd.color, rd.label .. " · Module", m.desc
        c.icon, c.iconColor = m.icon, rd.color
        item = { sell = max(1, floor(m.price * config.economy.sellRefund)) }
    else
        local it = inv.stash[pop.index]
        if not it then return nil end
        if it.kind == "weapon" then
            local d = W.types[it.type]
            c.title, c.color, c.sub = d.name, rarityDef(it.tier).color, rarityDef(it.tier).label .. " · Found item"
            for _, f in ipairs(UI.weaponFields(Build.weaponStats(game.build, run, it))) do
                c.lines[#c.lines + 1] = f[1] .. " " .. f[2]
            end
            c.icon, c.iconColor = it.type, d.color
        else
            local m = Items.modules[it.id]
            local rd = config.rarity[m.rarity]
            c.title, c.color, c.sub, c.desc = m.name, rd.color, rd.label .. " · Found item", m.desc
            c.icon, c.iconColor = m.icon, rd.color
        end
        item = { scrap = Economy.scrapValue(it) }
    end
    for i, opt in ipairs(pop.options) do
        local label = OPTION_LABELS[opt]
        if opt == "combine" then label = "Combine → " .. item.next
        elseif opt == "sell" or opt == "sellmodule" then label = "Sell  +" .. item.sell .. " flux"
        elseif opt == "scrap" then label = "Convert to flux  +" .. item.scrap end
        c.options[i] = { id = opt, label = label, locked = opt:find("_locked") ~= nil }
    end
    return c
end

local function popupLayout(game, c)
    local w = min(400, game.viewW - 24)
    if c.desc then c.descLines = wrap("small", c.desc, w - 40) else c.descLines = {} end
    local h = 78 + (#c.lines + #c.descLines) * 17
    if #c.preview > 0 then h = h + 26 + #c.preview * 17 end
    local optTop = h
    h = h + #c.options * 50 + 12
    local x, y = game.viewW / 2 - w / 2, max(10, game.viewH / 2 - h / 2)
    local opts = {}
    for i = 1, #c.options do
        opts[i] = { x = x + 16, y = y + optTop + (i - 1) * 50, w = w - 32, h = 42 }
    end
    return { x = x, y = y, w = w, h = h }, opts
end

-- Returns a hit for the element under (x, y), or nil.
function UI.hitTest(game, x, y)
    local st = game.state
    if st == "playing" then
        if inside(pauseButtonRect(game), x, y) then return { kind = "pause" } end
    elseif st == "shop" then
        if game.popup then
            local c = popupContent(game)
            if c then
                local _, opts = popupLayout(game, c)
                for i, r in ipairs(opts) do
                    if inside(r, x, y) then return { kind = "popup", index = i } end
                end
            end
            return { kind = "popupbg" }
        end
        if game.showStats then return { kind = "statsbg" } end
        if inside(pauseButtonRect(game), x, y) then return { kind = "pause" } end
        local L = shopLayout(game)
        local inv = game.run.inv
        for i, r in ipairs(L.locks) do
            if inside(r, x, y) and not game.run.shop.offers[i].sold then return { kind = "lock", index = i } end
        end
        for i, r in ipairs(L.offers) do
            if inside(r, x, y) then return { kind = "offer", index = i } end
        end
        for i = 1, #inv.weapons do
            if inside(L.weapons[i], x, y) then return { kind = "weapons", index = i } end
        end
        for i = 1, #inv.modules do
            if inside(L.modules[i], x, y) then return { kind = "modules", index = i } end
        end
        for i, r in ipairs(L.stash) do
            if inside(r, x, y) then return { kind = "stash", index = i } end
        end
        for i, r in ipairs(L.buttons) do
            if inside(r, x, y) then return { kind = "shopbtn", index = i } end
        end
    elseif st == "settings" then
        for i, r in ipairs(settingsRects(game)) do
            if inside(r, x, y) then
                local frac
                local sl = r.slider
                if sl and x >= sl.x - 20 then frac = max(0, min(1, (x - sl.x) / sl.w)) end
                return { kind = "setting", index = i, frac = frac }
            end
        end
    else
        for i, r in ipairs(menuRects(game)) do
            if inside(r, x, y) then return { kind = "menu", index = i } end
        end
    end
    return nil
end

---------------------------------------------------------------- animation state

local function newCardAnim(i)
    local c = { y = Tween.spring(420 + i * 60, 120, 14), rot = Tween.spring((i - 2.5) * 0.4, 110, 11),
                hover = Tween.spring(0, 260, 20), flip = Tween.spring(1, 160, 15), pop = Tween.spring(1, 320, 12),
                shake = Tween.spring(0, 500, 14), lock = Tween.spring(1, 400, 12), delay = i * 0.06, uid = nil,
                soldK = 0 }
    c.y.target, c.rot.target = 0, 0
    return c
end

local anim = {
    state = nil,
    stateTime = 0,
    time = 0,
    dim = Tween.spring(0, 120, 22),
    hudY = Tween.spring(-90, 140, 17),
    banner = Tween.spring(0, 260, 14),
    fluxPop = Tween.spring(1, 400, 14),
    fluxShown = 0,
    buttons = {},
    cards = {},
    slots = { weapons = {}, modules = {}, stash = {}, buttons = {} },
    popupK = Tween.spring(0, 260, 18),
    popupShake = Tween.spring(0, 500, 14),
    statsK = Tween.spring(0, 220, 20),
    floats = {},
    toasts = {},
    waveBanner = nil,
    pendingDeny = nil,
    hpShown = 1, hpLag = 1, lagDelay = 0,
}

local DIM = { menu = 0, playing = 0, waveclear = 0.15, shop = 0.8, paused = 0.66, gameover = 0.62, victory = 0.55 }

local function enterButtons(n)
    anim.buttons = {}
    for i = 1, n do
        local b = { sel = Tween.spring(0, 220, 20), off = Tween.spring(36 + i * 16, 150, 16), press = Tween.spring(0, 420, 18) }
        b.off.target = 0
        anim.buttons[i] = b
    end
end

local function slotAnim(row, i)
    local list = anim.slots[row]
    if not list[i] then list[i] = { pop = Tween.spring(1, 360, 13), sel = Tween.spring(0, 260, 20) } end
    return list[i]
end

local function toast(text, color)
    table.insert(anim.toasts, 1, { text = text, color = color or colors.text, t = 0 })
    if #anim.toasts > 4 then anim.toasts[#anim.toasts] = nil end
end

local function float(text, x, y, color)
    anim.floats[#anim.floats + 1] = { text = text, x = x, y = y, color = color, t = 0 }
end

local function onEnter(game, new, old)
    anim.stateTime = 0
    local items = game:menuItems()
    enterButtons(items and #items or 0)
    if new == "gameover" or new == "victory" or new == "waveclear" then
        anim.banner:set(0)
        anim.banner.target = 1
    end
    if new == "shop" and old ~= "paused" and old ~= "settings" then
        anim.cards = {}
        anim.popupK:set(0)
        anim.statsK:set(0)
    end
    if (new == "playing" or new == "shop") and (old == "menu" or old == "gameover" or old == "victory" or old == nil) then
        anim.hudY:set(-90)
        anim.fluxShown = game.run.flux
    end
end

local CRATE_TEXT = { heal = "Repair", flux = "Flux cache" }

function UI.event(name, a)
    a = a or {}
    if name == "flux" then
        anim.fluxPop:kick(2.5)
    elseif name == "buy" then
        anim.fluxPop:kick(-4)
        local c = anim.cards[a.index]
        if c then c.pop:kick(4) end
        anim.lastBuy = a
    elseif name == "deny" then
        anim.pendingDeny = a
    elseif name == "reroll" then
        anim.fluxPop:kick(-3)
        local b = slotAnim("buttons", 1)
        b.pop:kick(3)
    elseif name == "lock" then
        local c = anim.cards[a.index]
        if c then c.lock:kick(6) end
    elseif name == "sell" then
        anim.fluxPop:kick(4)
        toast("+" .. (a.value or 0) .. " flux", colors.flux)
    elseif name == "combine" then
        toast(W.types[a.type].name .. " → " .. rarityDef(a.tier).label .. "!", rarityDef(a.tier).color)
        anim.combined = true
    elseif name == "equip" then
        toast("Equipped", colors.player)
        anim.combined = true
    elseif name == "crate" then
        if a.powerup then
            local d = Items.powerups[a.powerup]
            toast(d.name .. ": " .. d.desc, d.color)
        elseif a.kind == "weapon" or a.kind == "module" then
            local it = a.item
            local label = it.kind == "weapon" and (W.types[it.type].name .. " (" .. rarityDef(it.tier).label .. ")")
                or Items.modules[it.id].name
            local where = a.result == "equipped" and "equipped" or a.result == "stashed" and "→ found items"
                or ("→ +" .. (a.amount or 0) .. " flux")
            toast(label .. " " .. where, a.result == "equipped" and colors.player or colors.accent)
        elseif a.kind == "heal" then
            toast(CRATE_TEXT.heal .. " +" .. (a.amount or 0) .. " HP", colors.xp)
        else
            toast(CRATE_TEXT.flux .. " +" .. (a.amount or 0), colors.flux)
        end
    elseif name == "wavestart" then
        anim.waveBanner = { t = 0, title = "Wave " .. a.wave, sub = a.boss and ("Boss: " .. a.boss)
            or ("Survive " .. formatTime(a.duration)), color = a.boss and colors.magenta or colors.player,
            k = Tween.spring(0.3, 260, 14) }
        anim.waveBanner.k.target = 1
    elseif name == "bossenrage" then
        toast("The boss is enraged!", colors.hp)
    elseif name == "shield" then
        toast("Emergency shield active", colors.accent)
    elseif name == "revive" then
        toast("Phoenix Protocol: revived!", colors.accent)
    elseif name == "shopopen" then
        anim.toasts = {}
    elseif name == "menu_confirm" or name == "resume" or name == "start" then
        anim.pressPending = true
    end
end

function UI.update(dt, game)
    anim.time = anim.time + dt
    anim.stateTime = anim.stateTime + dt

    local st = game.state
    local page = (game.menuPage or "") .. (game.settingsPage or "")
    if st ~= anim.state or page ~= anim.page then
        onEnter(game, st, anim.state)
        anim.state, anim.page = st, page
    end

    local dimTarget = DIM[st] or 0
    if st == "settings" then dimTarget = game.settingsReturn == "menu" and 0.25 or 0.75 end
    if st == "paused" and game.pauseReturn == "shop" then dimTarget = 0.85 end
    anim.dim.target = dimTarget
    anim.dim:update(dt)
    anim.hudY.target = (st == "menu" or (st == "settings" and game.settingsReturn == "menu")) and -90 or 0
    anim.hudY:update(dt)
    anim.banner:update(dt)
    anim.fluxPop:update(dt)
    anim.fluxShown = Tween.approach(anim.fluxShown, game.run.flux, 10, dt)
    if abs(anim.fluxShown - game.run.flux) < 0.5 then anim.fluxShown = game.run.flux end

    if anim.pressPending then
        anim.pressPending = false
        local b = anim.buttons[game.menuIndex]
        if b then b.press:kick(14) end
    end
    for i, b in ipairs(anim.buttons) do
        b.sel.target = (i == game.menuIndex) and 1 or 0
        b.sel:update(dt)
        b.off:update(dt)
        b.press.target = 0
        b.press:update(dt)
    end

    -- shop cards: enter animation, flip on new offer (reroll / next wave), sold fade
    if st == "shop" or (st == "paused" and game.pauseReturn == "shop") or (st == "settings" and game.settingsReturn == "paused") then
        local offers = game.run.shop.offers
        local f = game.shopFocus
        for i, o in ipairs(offers) do
            local c = anim.cards[i]
            if not c then
                c = newCardAnim(i)
                c.uid = o.uid
                anim.cards[i] = c
            elseif c.uid ~= o.uid then
                c.uid = o.uid
                c.flip:set(-1)
                c.flip.target = 1
                c.delay = (i - 1) * 0.05
            end
            if c.delay > 0 then
                c.delay = c.delay - dt
            else
                c.y:update(dt)
                c.rot:update(dt)
                c.flip:update(dt)
            end
            c.hover.target = (f.row == "offers" and f.col == i and not game.popup) and 1 or 0
            c.hover:update(dt)
            c.pop:update(dt)
            c.shake:update(dt)
            c.lock:update(dt)
            c.soldK = o.sold and min(1, c.soldK + dt * 4) or 0
        end
        for _, row in ipairs({ "weapons", "modules", "stash", "buttons" }) do
            for i = 1, 6 do
                local s = slotAnim(row, i)
                s.sel.target = (f.row == row and f.col == i and not game.popup) and 1 or 0
                s.sel:update(dt)
                s.pop:update(dt)
            end
        end
        if anim.combined then
            anim.combined = false
            local s = slotAnim(f.row == "stash" and "weapons" or f.row, f.col)
            s.pop:kick(5)
        end
        if anim.lastBuy then
            local L = shopLayout(game)
            local r = L.offers[anim.lastBuy.index]
            local o = offers[anim.lastBuy.index]
            if r and o then float("-" .. o.price .. " ◆", r.x + r.w / 2, r.y + r.h - 40, colors.flux) end
            if anim.lastBuy.category == "weapon" then slotAnim("weapons", #game.run.inv.weapons).pop:kick(6) end
            if anim.lastBuy.category == "module" then slotAnim("modules", #game.run.inv.modules).pop:kick(6) end
            anim.lastBuy = nil
        end
        if anim.pendingDeny then
            local a = anim.pendingDeny
            if game.popup then
                anim.popupShake:kick(220)
            elseif a.action == "reroll" then
                slotAnim("buttons", 1).pop:kick(-3)
            elseif f.row == "offers" and anim.cards[f.col] then
                anim.cards[f.col].shake:kick(260)
            end
            anim.pendingDeny = nil
        end
    end
    anim.popupK.target = game.popup and 1 or 0
    anim.popupK:update(dt)
    anim.popupShake:update(dt)
    anim.statsK.target = (st == "shop" and game.showStats) and 1 or 0
    anim.statsK:update(dt)

    for _, fl in ipairs(anim.floats) do fl.t = fl.t + dt end
    for i = #anim.floats, 1, -1 do
        if anim.floats[i].t > 1 then table.remove(anim.floats, i) end
    end
    for _, t in ipairs(anim.toasts) do t.t = t.t + dt end
    for i = #anim.toasts, 1, -1 do
        if anim.toasts[i].t > 3 then table.remove(anim.toasts, i) end
    end
    if anim.waveBanner then
        anim.waveBanner.t = anim.waveBanner.t + dt
        anim.waveBanner.k:update(dt)
        if anim.waveBanner.t > 2.4 then anim.waveBanner = nil end
    end

    -- HUD values: smooth fill, delayed "damage chunk" on the HP bar
    local p = game.player
    local hpFrac = max(0, p.hp / p.stats.maxHp)
    if hpFrac < anim.hpShown - 0.001 then anim.lagDelay = 0.35 end
    anim.hpShown = Tween.approach(anim.hpShown, hpFrac, 18, dt)
    anim.lagDelay = anim.lagDelay - dt
    if anim.lagDelay <= 0 or anim.hpLag < anim.hpShown then
        anim.hpLag = Tween.approach(anim.hpLag, anim.hpShown, 6, dt)
    end
end

---------------------------------------------------------------- widgets

-- Printed card: hard ink shadow, card stock, ink frame. `sel` lifts the card (the
-- shadow grows) and adds an accent rule at the top in the `edge` color.
local function panel(x, y, w, h, edge, sel, alpha)
    alpha = alpha or 1
    sel = sel or 0
    local lift = 2 * sel
    x, y = x - lift, y - lift
    ink(0.9 * alpha)
    lg.rectangle("fill", x + 4 + lift * 1.5, y + 5 + lift * 1.5, w, h)
    lg.setColor(CARD[1], CARD[2], CARD[3], alpha)
    lg.rectangle("fill", x, y, w, h)
    if sel > 0.01 then
        lg.setColor(edge[1], edge[2], edge[3], alpha * min(1, sel * 1.5))
        lg.rectangle("fill", x, y, w, 5)
    end
    ink(alpha)
    lg.setLineWidth(2 + sel)
    lg.rectangle("line", x, y, w, h)
end

local function bar(x, y, w, h, frac, color, lag)
    lg.setColor(P.deep)
    lg.rectangle("fill", x, y, w, h)
    if lag and lag > frac then
        lg.setColor(P.ochre)
        lg.rectangle("fill", x + w * frac, y, w * (lag - frac), h)
    end
    if frac > 0 then
        lg.setColor(color)
        lg.rectangle("fill", x, y, w * min(1, frac), h)
    end
    ink(1)
    lg.setLineWidth(1.6)
    lg.rectangle("line", x, y, w, h)
end

local function drawButtons(game)
    local items = game:menuItems()
    if not items then return end
    for i, r in ipairs(menuRects(game)) do
        local b = anim.buttons[i]
        local off = b and b.off.x or 0
        Menu.button(r.x, r.y + off, r.w, r.h, items[i].label, {
            sel = b and b.sel.x or 0, press = b and b.press.x or 0, alpha = max(0, min(1, 1 - off / 90)),
            primary = i == 1,
        })
    end
end

-- Paper veil over the scene behind overlays (pause, shop popups, end screens).
local function dim(game, a)
    a = a or anim.dim.x
    if a <= 0.003 then return end
    lg.setColor(PAPER[1], PAPER[2], PAPER[3], a * 0.82)
    lg.rectangle("fill", 0, 0, game.viewW, game.viewH)
end

local function fluxIcon(x, y, s, alpha)
    local c = colors.flux
    alpha = alpha or 1
    lg.setColor(c[1], c[2], c[3], alpha)
    lg.polygon("fill", x, y - s * 1.1, x + s * 0.75, y, x, y + s * 1.1, x - s * 0.75, y)
    ink(alpha)
    lg.setLineWidth(1.6)
    lg.polygon("line", x, y - s * 1.1, x + s * 0.75, y, x, y + s * 1.1, x - s * 0.75, y)
end

---------------------------------------------------------------- icons

-- Weapon icons: one recognizable glyph per weapon type.
local function drawWeaponIcon(id, x, y, s, c, t)
    lg.setColor(c)
    lg.setLineWidth(2.5)
    if id == "laser" then
        lg.line(x - s, y + s * 0.5, x + s, y - s * 0.5)
        lg.setLineWidth(1.2)
        lg.line(x - s, y + s * 0.5 + 4, x + s, y - s * 0.5 + 4)
        Shapes.draw("fill", "diamond", x - s * 0.7, y + s * 0.35, s * 0.25, 0)
    elseif id == "chain" then
        lg.line(x - s * 0.3, y - s, x + s * 0.25, y - s * 0.15, x - s * 0.2, y + s * 0.05, x + s * 0.35, y + s)
        lg.circle("fill", x - s * 0.8, y - s * 0.4, 3)
        lg.circle("fill", x + s * 0.8, y + s * 0.4, 3)
    elseif id == "frost" then
        for k = 0, 2 do
            local a = k * pi / 3 + t * 0.3
            lg.line(x - cos(a) * s, y - sin(a) * s, x + cos(a) * s, y + sin(a) * s)
        end
        lg.circle("line", x, y, s * 0.3, 8)
    elseif id == "cluster" then
        lg.circle("line", x, y, s * 0.5, 12)
        for k = 0, 3 do
            local a = k * pi / 2 + t
            lg.circle("fill", x + cos(a) * s * 0.85, y + sin(a) * s * 0.85, 2.5)
        end
    elseif id == "orbital" then
        lg.circle("fill", x, y, s * 0.25, 10)
        lg.setLineWidth(1.2)
        lg.circle("line", x, y, s * 0.8, 20)
        lg.setLineWidth(2.5)
        for k = 0, 1 do
            local a = t * 2 + k * pi
            Shapes.draw("fill", "diamond", x + cos(a) * s * 0.8, y + sin(a) * s * 0.8, s * 0.28, a)
        end
    else -- pulse
        lg.circle("fill", x, y, s * 0.2, 8)
        local p = (t * 0.9) % 1
        for k = 0, 1 do
            local r = s * (0.45 + 0.5 * ((p + k * 0.5) % 1))
            lg.setColor(c[1], c[2], c[3], (c[4] or 1) * (1 - (p + k * 0.5) % 1))
            lg.circle("line", x, y, r, 20)
        end
    end
end

-- Generic icons for stats, modules and specials.
local function drawIcon(id, x, y, s, c, t)
    if W.types[id] then return drawWeaponIcon(id, x, y, s, c, t) end
    lg.setColor(c)
    lg.setLineWidth(2.5)
    if id == "damage" then
        lg.polygon("line", x, y - s, x + s * 0.35, y + s * 0.4, x - s * 0.35, y + s * 0.4)
        lg.line(x - s * 0.6, y + s * 0.4, x + s * 0.6, y + s * 0.4)
        lg.line(x, y + s * 0.4, x, y + s)
    elseif id == "firerate" then
        local shift = (t * 1.5) % 1 * s * 0.35
        for k = -1, 1 do
            local cx = x + k * s * 0.45 + shift - s * 0.15
            lg.line(cx - s * 0.2, y - s * 0.5, cx + s * 0.15, y, cx - s * 0.2, y + s * 0.5)
        end
    elseif id == "speed" then
        lg.polygon("line", x + s * 0.8, y, x + s * 0.1, y - s * 0.45, x + s * 0.1, y + s * 0.45)
        for k = -1, 1 do
            local len = s * (0.5 + 0.2 * sin(t * 8 + k))
            lg.line(x - s * 0.1 - len, y + k * s * 0.3, x - s * 0.1, y + k * s * 0.3)
        end
    elseif id == "range" then
        local p = (t * 0.8) % 1
        lg.circle("line", x, y, s * 0.9, 28)
        lg.setColor(c[1], c[2], c[3], (c[4] or 1) * (1 - p))
        lg.circle("line", x, y, s * (0.3 + 0.6 * p), 28)
        lg.setColor(c)
        lg.circle("fill", x, y, 3.5)
    elseif id == "maxhp" or id == "regen" then
        local a, b = s * 0.28, s * 0.85
        lg.polygon("line", x - a, y - b, x + a, y - b, x + a, y - a, x + b, y - a, x + b, y + a, x + a, y + a,
            x + a, y + b, x - a, y + b, x - a, y + a, x - b, y + a, x - b, y - a, x - a, y - a)
        if id == "regen" then lg.circle("line", x, y, s * (1 + 0.1 * sin(t * 4)), 20) end
    elseif id == "armor" or id == "shield" then
        lg.polygon("line", x, y - s, x + s * 0.8, y - s * 0.6, x + s * 0.7, y + s * 0.3, x, y + s,
            x - s * 0.7, y + s * 0.3, x - s * 0.8, y - s * 0.6)
        if id == "shield" then lg.line(x, y - s * 0.5, x, y + s * 0.5) end
    elseif id == "magnet" then
        lg.arc("line", "open", x, y - s * 0.1, s * 0.6, 0, pi, 12)
        lg.line(x - s * 0.6, y - s * 0.1, x - s * 0.6, y - s * 0.8)
        lg.line(x + s * 0.6, y - s * 0.1, x + s * 0.6, y - s * 0.8)
        fluxIcon(x, y + s * 0.75 + sin(t * 4) * 2, s * 0.22, c[4])
    elseif id == "luck" or id == "dice" then
        lg.rectangle("line", x - s * 0.7, y - s * 0.7, s * 1.4, s * 1.4)
        lg.circle("fill", x - s * 0.35, y - s * 0.35, 2.5)
        lg.circle("fill", x, y, 2.5)
        lg.circle("fill", x + s * 0.35, y + s * 0.35, 2.5)
    elseif id == "split" then
        lg.line(x - s, y, x - s * 0.1, y)
        lg.line(x - s * 0.1, y, x + s * 0.8, y - s * 0.7)
        lg.line(x - s * 0.1, y, x + s * 0.8, y + s * 0.7)
        lg.line(x - s * 0.1, y, x + s, y)
    elseif id == "recycle" then
        for k = 0, 2 do
            local a = k * pi * 2 / 3 + t
            lg.arc("line", "open", x, y, s * 0.75, a, a + 1.6, 8)
            Shapes.draw("fill", "triangle", x + cos(a + 1.6) * s * 0.75, y + sin(a + 1.6) * s * 0.75, 4, a + 1.6 + pi / 2)
        end
    elseif id == "resonance" then
        for k = 1, 3 do lg.circle("line", x, y, s * k * 0.3 * (1 + 0.06 * sin(t * 5 + k)), 16) end
    elseif id == "interest" or id == "flux" then
        fluxIcon(x, y, s * 0.55, c[4])
        lg.setColor(c)
        lg.line(x + s * 0.55, y - s * 0.2, x + s * 0.9, y - s * 0.75)
        lg.line(x + s * 0.9, y - s * 0.75, x + s * 0.6, y - s * 0.75)
    elseif id == "prototype" then
        Shapes.draw("line", "hexagon", x, y, s * 0.85, t * 0.5)
        lg.line(x, y + s * 0.4, x, y - s * 0.4)
        lg.line(x - s * 0.3, y - s * 0.1, x, y - s * 0.4, x + s * 0.3, y - s * 0.1)
    elseif id == "phoenix" then
        lg.polygon("line", x, y - s, x + s * 0.9, y + s * 0.2, x + s * 0.3, y, x, y + s, x - s * 0.3, y,
            x - s * 0.9, y + s * 0.2)
    else
        Shapes.draw("line", "hexagon", x, y, s * 0.8, 0)
    end
end

local function itemIcon(item)
    if item.kind == "weapon" then return item.type, W.types[item.type].color end
    local m = Items.modules[item.id]
    return m.icon, config.rarity[m.rarity].color
end

---------------------------------------------------------------- HUD

local function drawFlux(game, y)
    local w = game.viewW
    local fp = anim.fluxPop.x
    local label = tostring(floor(anim.fluxShown + 0.5))
    local rx = w - 72
    local lw = UI.textWidth("hud", label) * fp
    local bw = max(70, lw + 44)
    panel(rx - bw + 8, y - 16, bw, 32, colors.flux, 0, 1)
    ink(1)
    UI.textCentered("hud", label, rx - 4 - lw / 2, y, fp)
    fluxIcon(rx - lw - 20, y, 8)
    return rx
end

local function drawHUD(game)
    local p, w, run = game.player, game.viewW, game.run
    lg.push()
    lg.translate(0, anim.hudY.x)
    if game.state == "shop" then
        drawFlux(game, 36)
        lg.pop()
        return
    end

    -- HP bar with delayed damage chunk
    local hx, hy, hw, hh = 20, 18, min(230, w * 0.42), 16
    local hpColor = colors.hp
    if anim.hpShown < 0.3 then
        local k = 0.65 + 0.35 * sin(anim.time * 10)
        hpColor = { colors.hp[1], colors.hp[2] * k, colors.hp[3] * k }
    end
    local nW = #(game.weapons or {})
    panel(hx - 8, hy - 8, max(hw, nW * 30 - 4) + 16, nW > 0 and 66 or 32, colors.hp, 0, 1)
    bar(hx, hy, hw, hh, anim.hpShown, hpColor, anim.hpLag)
    ink(1)
    UI.text("hudSmall", string.format("%d/%d", math.ceil(p.hp), floor(p.stats.maxHp)), hx, hy + (hh - UI.textHeight("hudSmall")) / 2, "right", hw - 6)

    -- weapon slots (mini) with cooldown fill
    local t = anim.time
    for i, inst in ipairs(game.weapons or {}) do
        local x, y = hx + (i - 1) * 30, hy + 24
        local rc = rarityDef(inst.w.tier).color
        lg.setColor(CARD)
        lg.rectangle("fill", x, y, 26, 26)
        if inst.s.cooldown and inst.timer > 0 then
            local k = min(1, inst.timer / inst.s.cooldown)
            lg.setColor(P.deep)
            lg.rectangle("fill", x, y + 26 * (1 - k), 26, 26 * k)
        end
        lg.setColor(rc)
        lg.rectangle("fill", x, y + 22, 26, 4)
        ink(1)
        lg.setLineWidth(1.5)
        lg.rectangle("line", x, y, 26, 26)
        drawWeaponIcon(inst.w.type, x + 13, y + 13, 8, W.types[inst.w.type].color, t)
    end

    -- active power-ups
    local py = hy + 58
    for _, id in ipairs(Items.powerupOrder) do
        local left = game.powerups[id]
        if left then
            local d = Items.powerups[id]
            lg.setColor(d.color)
            UI.text("small", d.name, hx, py)
            bar(hx + 112, py + 2, 80, 8, left / (game.powerupMax[id] or left), d.color)
            py = py + 18
        end
    end

    -- wave and timer (or boss bar)
    local narrow = w < 700
    local cy = narrow and 80 or 12
    local def = game.waveDef
    local boss = game.boss
    if not (boss and not boss.dead) and not boss then
        panel(w / 2 - 80, cy - 6, 160, 70, colors.player, 0, 1)
    elseif boss and not boss.dead then
        local bw = min(420, w - 40)
        panel(w / 2 - bw / 2 - 10, cy - 6, bw + 20, 72, boss.def.color, 0, 1)
    end
    ink(0.75)
    UI.textCentered("hudSmall", "Wave " .. run.wave .. "/" .. Waves.count, w / 2, cy + 6)
    if boss and not boss.dead then
        local bw = min(420, w - 40)
        local bx = w / 2 - bw / 2
        local by = cy + 20
        local bc = boss.def.color
        lg.setColor(boss.enraged and colors.hp or bc)
        centered("normal", boss.def.name, by, w)
        bar(bx, by + 24, bw, 12, max(0, boss.hp / boss.maxHp), boss.enraged and colors.hp or bc)
    elseif not boss then
        local remaining = def.duration - game.waveTime
        local tc, ts = colors.text, 1
        if remaining < 10 then
            local k = 0.5 + 0.5 * sin(anim.time * 8)
            tc, ts = mix(colors.text, colors.accent, k), 1 + 0.05 * k
        end
        lg.setColor(tc)
        UI.textCentered("large", formatTime(remaining + 0.99), w / 2, cy + 20 + UI.textHeight("large") / 2, ts)
        local pw = 150
        local px, ppy = w / 2 - pw / 2, cy + 26 + UI.textHeight("large")
        ppy = ppy - 4
        lg.setColor(P.deep)
        lg.rectangle("fill", px + 10, ppy, pw - 20, 5)
        lg.setColor(colors.player)
        lg.rectangle("fill", px + 10, ppy, (pw - 20) * min(1, game.waveTime / def.duration), 5)
    end

    -- flux counter (right)
    local rx = drawFlux(game, 36)
    if game.state == "playing" or game.state == "waveclear" then
        lg.setColor(colors.textDim)
        UI.text("hudSmall", run.kills .. " kills", 0, 60, "right", rx)
    end

    -- toasts
    local ty = narrow and 150 or 100
    for i, to in ipairs(anim.toasts) do
        local a = min(1, to.t * 6) * min(1, (3 - to.t) * 2)
        local slide = (1 - min(1, to.t * 5)) * 20
        lg.setColor(to.color[1], to.color[2], to.color[3], a)
        centered("small", to.text, ty + (i - 1) * 20 - slide, w)
    end
    lg.pop()
end

local function drawPauseButton(game)
    local r = pauseButtonRect(game)
    local y = r.y + anim.hudY.x
    panel(r.x, y, r.w, r.h, colors.player, 0, 1)
    ink(1)
    lg.rectangle("fill", r.x + 13, y + 11, 5, 18)
    lg.rectangle("fill", r.x + 22, y + 11, 5, 18)
end

-- Low health: a pulsing red print frame around the screen.
local function drawLowHpVignette(game)
    local p = game.player
    local frac = p.hp / p.stats.maxHp
    if frac >= 0.3 or p.hp <= 0 or game.state == "shop" then return end
    local k = (1 - frac / 0.3) * (0.55 + 0.45 * sin(anim.time * 5))
    lg.setColor(P.red[1], P.red[2], P.red[3], 0.75 * k)
    local b = 10
    lg.rectangle("fill", 0, 0, game.viewW, b)
    lg.rectangle("fill", 0, game.viewH - b, game.viewW, b)
    lg.rectangle("fill", 0, 0, b, game.viewH)
    lg.rectangle("fill", game.viewW - b, 0, b, game.viewH)
end

local function drawJoystick(input)
    local t = input.touch
    if not t then return end
    local R = input.JOYSTICK_RADIUS
    ink(0.35)
    lg.setLineWidth(2)
    lg.circle("line", t.ox, t.oy, R, 40)
    local dx, dy = t.x - t.ox, t.y - t.oy
    local d = math.sqrt(dx * dx + dy * dy)
    if d > R then dx, dy = dx / d * R, dy / d * R end
    ink(0.6)
    lg.circle("fill", t.ox + dx + 3, t.oy + dy + 4, 18, 24)
    lg.setColor(colors.player)
    lg.circle("fill", t.ox + dx, t.oy + dy, 18, 24)
    ink(1)
    lg.circle("line", t.ox + dx, t.oy + dy, 18, 24)
end

-- Wave clear: slowly turning ink sunburst rays (print motif).
local function drawRays(cx, cy, color, alpha, t)
    lg.setColor(color[1], color[2], color[3], 0.16 * alpha)
    local n = 12
    for i = 0, n - 1 do
        local a = t * 0.15 + i / n * pi * 2
        lg.polygon("fill", cx, cy, cx + cos(a - 0.09) * 900, cy + sin(a - 0.09) * 900,
            cx + cos(a + 0.09) * 900, cy + sin(a + 0.09) * 900)
    end
end

local function drawWaveBanner(game)
    local b = anim.waveBanner
    if not b then return end
    local w, h = game.viewW, game.viewH
    local a = min(1, b.t * 5) * min(1, (2.4 - b.t) * 2.5)
    local k = b.k.x
    lg.push()
    lg.translate(w / 2, h * 0.32)
    lg.scale(k, k)
    lg.translate(-w / 2, 0)
    local c = b.color
    -- printed strip: ink shadow, card band, colored rule
    ink(0.9 * a)
    lg.rectangle("fill", 6, -40, w, 92)
    lg.setColor(CARD[1], CARD[2], CARD[3], a)
    lg.rectangle("fill", 0, -46, w, 92)
    lg.setColor(c[1], c[2], c[3], a)
    lg.rectangle("fill", 0, -46, w, 8)
    ink(a)
    lg.setLineWidth(2)
    lg.line(0, -46, w, -46)
    lg.line(0, 46, w, 46)
    printText("large", b.title, -26, w, { c[1], c[2], c[3], a })
    lg.setColor(colors.text[1], colors.text[2], colors.text[3], a)
    centered("normal", b.sub, 16, w)
    lg.pop()
end

local function drawWaveClear(game)
    local w, h = game.viewW, game.viewH
    local k = anim.banner.x
    drawRays(w / 2, h * 0.36, colors.accent, min(1, anim.stateTime * 2), anim.time)
    lg.push()
    lg.translate(w / 2, h * 0.36)
    lg.scale(k, k)
    lg.translate(-w / 2, 0)
    ink(0.9)
    lg.rectangle("fill", 6, -36, w, 92)
    lg.setColor(CARD)
    lg.rectangle("fill", 0, -42, w, 92)
    lg.setColor(colors.accent)
    lg.rectangle("fill", 0, -42, w, 8)
    ink(1)
    lg.setLineWidth(2)
    lg.line(0, -42, w, -42)
    lg.line(0, 50, w, 50)
    printText("large", game.waveDef.boss and "Boss defeated!" or "Wave cleared!", -UI.textHeight("large") / 2 - 6, w,
        colors.accent)
    lg.setColor(colors.textDim)
    centered("small", "Collecting flux …", 24, w)
    lg.pop()
end

---------------------------------------------------------------- shop

local function drawLockIcon(x, y, locked, c, s)
    s = s or 1
    lg.setColor(c)
    lg.setLineWidth(2)
    lg.rectangle("fill", x - 6 * s, y - 1 * s, 12 * s, 9 * s)
    if locked then
        lg.arc("line", "open", x, y - 1 * s, 4.5 * s, pi, 2 * pi, 8)
    else
        lg.arc("line", "open", x + 5 * s, y - 2 * s, 4.5 * s, pi, 2 * pi - 0.4, 8)
    end
end

local function drawOffer(game, L, i, o, a)
    local r = L.offers[i]
    local info = offerInfo(game, o)
    local status = Shop.offerStatus(game.run, i)
    local rd = rarityDef(info.rarity)
    local rc = rd.color
    local hover = a.hover.x
    local t = anim.time
    local w, h = r.w, r.h
    local compact = L.narrow
    local alpha = 1 - a.soldK * 0.55
    local flip = a.flip.x
    if abs(flip) < 0.02 then flip = 0.02 end

    lg.push()
    lg.translate(r.x + w / 2 + a.shake.x * 0.04, r.y + h / 2 + a.y.x - hover * 10)
    lg.rotate(a.rot.x + sin(t * 1.3 + i) * 0.006 * (1 - hover))
    local sc = (1 + hover * 0.04) * a.pop.x
    lg.scale(sc * abs(flip), sc)

    local x, y = -w / 2, -h / 2
    local tier = info.rarity - 1
    -- hard ink shadow; it grows as the card lifts on hover (physical card on paper)
    local lift = 3 + hover * 6
    ink(0.9 * alpha)
    lg.rectangle("fill", x + lift, y + lift + 2, w, h)
    if flip < 0 then
        -- card back while flipping in: printed geometric pattern
        lg.setColor(rc)
        lg.rectangle("fill", x, y, w, h)
        lg.setColor(CARD)
        lg.circle("fill", 0, 0, min(w, h) * 0.26, 40)
        ink(1)
        Shapes.draw("fill", "triangle", 0, 0, min(w, h) * 0.16, -pi / 2)
        lg.setLineWidth(2)
        lg.rectangle("line", x, y, w, h)
        lg.rectangle("line", x + 8, y + 8, w - 16, h - 16)
        lg.pop()
        return
    end

    -- card stock
    lg.setColor(CARD[1], CARD[2], CARD[3], 1)
    lg.rectangle("fill", x, y, w, h)

    -- rarity band: number, rarity, lock
    local bandH = compact and 24 or 30
    lg.setColor(rc[1], rc[2], rc[3], alpha)
    lg.rectangle("fill", x, y, w, bandH)
    -- legendary cards get a printed ochre corner triangle that slowly breathes
    if info.rarity == 4 then
        local k = 14 + 3 * sin(t * 3)
        ink(alpha)
        lg.polygon("fill", x + w, y + bandH, x + w, y + bandH + k, x + w - k, y + bandH)
    end
    local onBand = (info.rarity == 1) and INK or CARD
    lg.setColor(onBand[1], onBand[2], onBand[3], alpha)
    local by = y + (bandH - UI.textHeight("hudSmall")) / 2
    UI.text("hudSmall", i .. " · " .. rd.label, x + 10, by)
    local lk = a.lock.x
    drawLockIcon(x + w - 19, y + bandH / 2 - 2, o.locked, { onBand[1], onBand[2], onBand[3], alpha }, lk)

    ink(1)
    lg.setLineWidth(o.locked and 3.5 or (2 + hover))
    lg.rectangle("line", x, y, w, h)
    lg.line(x, y + bandH, x + w, y + bandH)
    if o.locked then
        lg.setColor(colors.player)
        lg.setLineWidth(2)
        lg.rectangle("line", x + 5, y + bandH + 5, w - 10, h - bandH - 10)
    end

    local textC = { colors.text[1], colors.text[2], colors.text[3], alpha }
    local dimC = { colors.textDim[1], colors.textDim[2], colors.textDim[3], alpha }
    local el = info.element and W.elements[info.element]
    local kindLine = info.kind .. (el and (" · " .. el.label) or "")
    local preview = (not o.sold) and Shop.preview(game.run, i) or {}
    local iconC = info.category == "weapon" and W.types[o.id].color or rc
    if o.category == "weapon" or o.category == "weaponmod" then iconC = W.types[o.id].color end

    if compact then
        drawIcon(info.icon, x + 24, y + bandH + 26, 13, { iconC[1], iconC[2], iconC[3], alpha }, t)
        lg.setColor(textC)
        fitText("small", info.name, x + 46, y + bandH + 8, w - 52)
        lg.setColor(el and el.color or dimC)
        fitText("small", kindLine, x + 46, y + bandH + 24, w - 52)
        lg.setColor(dimC)
        local lines = wrap("small", info.desc, w - 16)
        for k = 1, min(preview[1] and 1 or 2, #lines) do UI.text("small", lines[k], x + 8, y + bandH + 44 + (k - 1) * 14) end
        if preview[1] then
            lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], alpha)
            fitText("small", preview[1], x + 8, y + h - 40, w - 16)
        end
    else
        local iy = y + bandH + 36
        -- icon on a printed disc
        lg.setColor(P.deep[1], P.deep[2], P.deep[3], alpha)
        lg.circle("fill", 0, iy, 28, 32)
        ink(alpha)
        lg.setLineWidth(1.5)
        lg.circle("line", 0, iy, 28, 32)
        drawIcon(info.icon, 0, iy, 17, { iconC[1], iconC[2], iconC[3], alpha }, t)
        if info.plus then
            lg.setColor(colors.accent)
            UI.text("normal", "+", 18, iy - 26)
        end
        lg.setColor(textC)
        UI.text("normal", info.name, x + 8, y + bandH + 74, "center", w - 16)
        lg.setColor(el and { el.color[1], el.color[2], el.color[3], alpha } or dimC)
        UI.text("small", kindLine, x + 8, y + bandH + 98, "center", w - 16)
        local ly = y + bandH + 118
        lg.setColor(dimC)
        local lines = wrap("small", info.desc, w - 20)
        for k = 1, min(2, #lines) do
            UI.text("small", lines[k], x + 10, ly, "center", w - 20)
            ly = ly + 15
        end
        lg.setColor(textC)
        for _, v in ipairs(info.values or {}) do
            UI.text("small", v, x + 10, ly, "center", w - 20)
            ly = ly + 15
        end
        lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], alpha)
        local limit = y + h - ((status ~= "ok" and not o.sold) and 70 or 50)
        for k = 1, min(2, #preview) do
            if ly < limit then
                UI.text("small", preview[k], x + 8, ly + 2, "center", w - 16)
                ly = ly + 15
            end
        end
    end

    -- price / status footer
    local fy = y + h - (compact and 22 or 30)
    if o.sold then
        lg.setColor(colors.textDim)
        UI.text("small", "Bought", x, fy + 4, "center", w)
    else
        local poor = status == "poor"
        local blocked = status ~= "ok" and not poor
        local pcol = poor and colors.hp or colors.flux
        local label = tostring(o.price)
        local lw = UI.textWidth("normal", label)
        local px = blocked and (x + w - lw - 14) or (-lw / 2 + 8)
        fluxIcon(px - 12, fy + 8, 6, blocked and 0.5 or 1)
        lg.setColor(pcol[1], pcol[2], pcol[3], blocked and 0.5 or 1)
        UI.text("normal", label, px, fy)
        if status ~= "ok" then
            lg.setColor(colors.hp)
            if blocked then
                UI.text("small", STATUS_TEXT[status] or status, x + 10, fy + 3)
            elseif not compact then
                UI.text("small", STATUS_TEXT.poor, x, fy - 16, "center", w)
            end
        end
    end
    if o.locked and not compact then
        lg.setColor(colors.player)
        UI.text("small", "Locked", x + 8, y + bandH + 6)
    end

    -- sold stamp
    if a.soldK > 0 then
        lg.push()
        local k = Tween.outBack(a.soldK)
        lg.scale(k, k)
        lg.rotate(-0.25)
        local sc2 = colors.hp
        lg.setColor(sc2[1], sc2[2], sc2[3], 0.92 * a.soldK)
        lg.setLineWidth(4)
        lg.rectangle("line", -w * 0.38, -20, w * 0.76, 40)
        lg.setLineWidth(1.5)
        lg.rectangle("line", -w * 0.38 + 4, -16, w * 0.76 - 8, 32)
        UI.textCentered("large", "Sold", 0, 0)
        lg.pop()
    end
    lg.pop()
end

local function drawSlot(game, r, row, i, item, empty)
    local s = slotAnim(row, i)
    local sel, pop = s.sel.x, s.pop.x
    local t = anim.time
    local cx, cy = r.x + r.w / 2, r.y + r.h / 2
    lg.push()
    lg.translate(cx, cy)
    lg.scale(pop * (1 + sel * 0.06), pop * (1 + sel * 0.06))
    local x, y = -r.w / 2, -r.h / 2
    if empty then
        lg.setColor(P.deep)
        lg.rectangle("fill", x, y, r.w, r.h)
        ink(0.45)
        lg.setLineWidth(1.2)
        for k = 0, 3 do -- dashed frame: an empty socket
            local ex, ey = (k % 2 == 0) and x or x + r.w, (k < 2) and y or y + r.h
            lg.line(ex, ey, ex + ((k % 2 == 0) and 8 or -8), ey)
            lg.line(ex, ey, ex, ey + ((k < 2) and 8 or -8))
        end
        if sel > 0.01 then
            ink(sel)
            lg.setLineWidth(2)
            lg.rectangle("line", x, y, r.w, r.h)
        end
        lg.pop()
        return
    end
    local rc, icon, ic, tier
    if item.kind == "weapon" then
        tier = item.tier
        rc = rarityDef(tier).color
        icon, ic = item.type, W.types[item.type].color
    else
        local m = Items.modules[item.id]
        tier = config.rarityOrder and ({ common = 1, rare = 2, epic = 3, legendary = 4 })[m.rarity] or 1
        rc = config.rarity[m.rarity].color
        icon, ic = m.icon, rc
    end
    local lift = 2 + sel * 3
    ink(0.9)
    lg.rectangle("fill", x + lift, y + lift, r.w, r.h)
    lg.setColor(CARD)
    lg.rectangle("fill", x, y, r.w, r.h)
    lg.setColor(rc)
    lg.rectangle("fill", x, y + r.h - 6, r.w, 6)
    ink(1)
    lg.setLineWidth(1.8 + sel * 1.2)
    lg.rectangle("line", x, y, r.w, r.h)
    drawIcon(icon, 0, -2, r.w * 0.24, ic, t)
    -- tier pips
    if item.kind == "weapon" then
        for k = 1, tier do
            ink(1)
            lg.rectangle("fill", x + 5 + (k - 1) * 7, y + 5, 4, 4)
        end
        if row == "weapons" and Inventory.combinePartner(game.run.inv, i) then
            local bob = sin(t * 5) * 2
            lg.setColor(colors.accent)
            Shapes.draw("fill", "triangle", x + r.w - 8, y + 9 + bob, 5, -pi / 2)
            ink(1)
            lg.setLineWidth(1)
            Shapes.draw("line", "triangle", x + r.w - 8, y + 9 + bob, 5, -pi / 2)
        end
    end
    if row == "stash" then
        lg.setColor(colors.accent)
        UI.text("small", "!", x + r.w - 9, y + 3)
    end
    lg.pop()
end

local BUTTON_LABELS = { stats = "Stats" }

local function drawShopButtons(game, L)
    local run = game.run
    local f = game.shopFocus
    for i, r in ipairs(L.buttons) do
        local id = game.SHOP_BUTTONS[i]
        local s = slotAnim("buttons", i)
        local sel = s.sel.x
        local pop = s.pop.x
        lg.push()
        lg.translate(r.x + r.w / 2, r.y + r.h / 2)
        lg.scale(pop, pop)
        local x, y = -r.w / 2, -r.h / 2
        local edge = id == "start" and colors.accent or colors.player
        panel(x, y, r.w, r.h, edge, sel)
        if id == "start" then
            local lift = 2 * sel
            lg.setColor(colors.accent)
            lg.rectangle("fill", x - lift, y - lift, r.w, r.h)
            ink(1)
            lg.setLineWidth(2 + sel)
            lg.rectangle("line", x - lift, y - lift, r.w, r.h)
        end
        local ty = y + (r.h - UI.textHeight("normal")) / 2
        local tc = mix(colors.textDim, colors.text, max(sel, id == "start" and 1 or 0.6))
        lg.setColor(tc)
        if id == "reroll" then
            local cost = Shop.rerollCost(run)
            local label = "Reroll"
            local cw = UI.textWidth("normal", tostring(cost))
            UI.text(L.narrow and "small" or "normal", label, x + 12, L.narrow and (y + 8) or ty)
            if cost == 0 then
                lg.setColor(colors.xp)
                UI.text("small", "Free", x, y + r.h - 20, "right", r.w - 10)
            else
                local poor = run.flux < cost
                local cc = poor and colors.hp or colors.flux
                local px = x + r.w - cw - 12
                local py = L.narrow and (y + r.h - 24) or ty
                fluxIcon(px - 12, py + 8, 6)
                lg.setColor(cc)
                UI.text("normal", tostring(cost), px, py)
            end
        elseif id == "stats" then
            UI.text(L.narrow and "small" or "normal", BUTTON_LABELS.stats, x, L.narrow and (y + r.h / 2 - 6) or ty, "center", r.w)
        else
            local label = L.narrow and ("Wave " .. run.wave) or ("Start wave " .. run.wave)
            ink(1)
            UI.text(L.narrow and "small" or "normal", label, x, L.narrow and (y + r.h / 2 - 6) or ty, "center", r.w)
        end
        lg.pop()
    end
    if f.row == "buttons" and game.SHOP_BUTTONS[f.col] == "reroll" and not L.narrow then
        lg.setColor(colors.textDim)
        local r = L.buttons[1]
        UI.text("small", "Locked offers stay", r.x - 40, r.y - 18, "center", r.w + 80)
    end
end

-- Small detail panel for the focused inventory slot.
local function drawTooltip(game, L)
    local f = game.shopFocus
    if game.popup or game.showStats then return end
    local inv = game.run.inv
    local r, title, color, lines
    if f.row == "weapons" and inv.weapons[f.col] then
        local w = inv.weapons[f.col]
        r = L.weapons[f.col]
        title, color = W.types[w.type].name .. " · " .. rarityDef(w.tier).label, rarityDef(w.tier).color
        lines = {}
        local fields = UI.weaponFields(Build.weaponStats(game.build, game.run, w))
        for k = 1, min(3, #fields) do lines[#lines + 1] = fields[k][1] .. " " .. fields[k][2] end
        if Inventory.combinePartner(inv, f.col) then lines[#lines + 1] = "Can be combined!" end
    elseif f.row == "modules" and inv.modules[f.col] then
        local m = Items.modules[inv.modules[f.col]]
        r = L.modules[f.col]
        title, color = m.name, config.rarity[m.rarity].color
        lines = wrap("small", m.desc, 236)
    elseif f.row == "stash" and inv.stash[f.col] then
        local it = inv.stash[f.col]
        r = L.stash[f.col]
        if it.kind == "weapon" then
            title, color = W.types[it.type].name .. " · " .. rarityDef(it.tier).label, rarityDef(it.tier).color
        else
            title, color = Items.modules[it.id].name, config.rarity[Items.modules[it.id].rarity].color
        end
        lines = { "Found item: equip or convert" }
    end
    if not r then return end
    local w = 260
    local h = 30 + #lines * 16
    local x = max(8, min(game.viewW - w - 8, r.x + r.w / 2 - w / 2))
    local y = r.y - h - 10
    panel(x, y, w, h, color, 0.6, 0.97)
    lg.setColor(color)
    UI.text("small", title, x + 10, y + 8)
    lg.setColor(colors.textDim)
    for k, line in ipairs(lines) do UI.text("small", line, x + 10, y + 26 + (k - 1) * 16) end
end

local function drawPopup(game)
    local k = anim.popupK.x
    if k < 0.01 or not game.popup then return end
    local c = popupContent(game)
    if not c then return end
    local pr, opts = popupLayout(game, c)
    dim(game, 0.5 * k)
    lg.push()
    lg.translate(pr.x + pr.w / 2 + anim.popupShake.x * 0.04, pr.y + pr.h / 2)
    lg.scale(k, k)
    lg.translate(-(pr.x + pr.w / 2), -(pr.y + pr.h / 2))
    panel(pr.x, pr.y, pr.w, pr.h, c.color, 1)
    drawIcon(c.icon, pr.x + 34, pr.y + 34, 16, c.iconColor, anim.time)
    lg.setColor(c.color)
    UI.text("normal", c.title, pr.x + 64, pr.y + 16)
    lg.setColor(colors.textDim)
    UI.text("small", c.sub, pr.x + 64, pr.y + 42)
    local y = pr.y + 70
    lg.setColor(colors.text)
    for _, line in ipairs(c.descLines) do
        UI.text("small", line, pr.x + 20, y)
        y = y + 17
    end
    for _, line in ipairs(c.lines) do
        UI.text("small", line, pr.x + 20, y)
        y = y + 17
    end
    if #c.preview > 0 then
        y = y + 8
        lg.setColor(colors.accent)
        UI.text("small", c.previewTitle, pr.x + 20, y)
        y = y + 18
        for _, line in ipairs(c.preview) do
            UI.text("small", line, pr.x + 28, y)
            y = y + 17
        end
    end
    for i, r in ipairs(opts) do
        local o = c.options[i]
        local sel = (i == game.popup.sel) and 1 or 0
        local edge = o.id == "combine" and colors.accent or (o.id == "close" and colors.panelEdge or colors.player)
        panel(r.x, r.y, r.w, r.h, edge, sel)
        local tc = o.locked and colors.textDim or mix(colors.textDim, colors.text, sel)
        lg.setColor(tc)
        UI.text("small", o.label, r.x, r.y + r.h / 2 - 6, "center", r.w)
    end
    lg.pop()
end

local function drawStats(game)
    local k = anim.statsK.x
    if k < 0.01 then return end
    local w, h = game.viewW, game.viewH
    dim(game, 0.6 * k)
    local pw, ph = min(680, w - 24), min(600, h - 30)
    local px, py = w / 2 - pw / 2, h / 2 - ph / 2 + (1 - k) * 40
    lg.push()
    lg.translate(0, 0)
    panel(px, py, pw, ph, colors.player, 0.8, k)
    lg.setColor(colors.player[1], colors.player[2], colors.player[3], k)
    UI.text("normal", "Build stats", px, py + 14, "center", pw)
    local b = game.build
    local narrow = pw < 560
    local colW = narrow and (pw - 40) or (pw / 2 - 30)
    local y = py + 48
    for _, row in ipairs(Build.ROWS) do
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], k)
        UI.text("small", row.label, px + 20, y)
        lg.setColor(colors.text[1], colors.text[2], colors.text[3], k)
        UI.text("small", Build.format(row, b[row.key]), px + 20, y, "right", colW)
        y = y + 18
    end
    lg.setColor(colors.flux[1], colors.flux[2], colors.flux[3], k)
    UI.text("small", "Flux bonus", px + 20, y)
    UI.text("small", floor(b.fluxMult * 100 + 0.5) .. "%", px + 20, y, "right", colW)
    y = y + 18
    lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], k)
    UI.text("small", "Power", px + 20, y)
    UI.text("small", tostring(floor(Build.power(game.run, b) + 0.5)), px + 20, y, "right", colW)
    y = y + 18
    if (game.run.specials.phoenix or 0) > 0 then
        UI.text("small", "Phoenix Protocol ready", px + 20, y)
        y = y + 18
    end

    local sx, sy = narrow and (px + 20) or (px + pw / 2 + 10), narrow and (y + 14) or (py + 48)
    lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], k)
    UI.text("small", "Synergies", sx, sy)
    sy = sy + 20
    for _, syn in ipairs(Build.SYNERGIES) do
        local on = b.synergies[syn.id]
        local c = on and colors.xp or colors.textDim
        lg.setColor(c[1], c[2], c[3], k)
        UI.text("small", (on and "[x] " or "[ ] ") .. syn.name .. " · " .. syn.label, sx, sy)
        sy = sy + 16
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], k * (on and 1 or 0.6))
        for _, line in ipairs(wrap("small", syn.desc, colW - 10)) do
            UI.text("small", line, sx + 10, sy)
            sy = sy + 15
        end
        sy = sy + 6
    end
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], k)
    UI.text("small", "Tab / click to close", px, py + ph - 24, "center", pw)
    lg.pop()
end

local function drawShop(game)
    local w, h = game.viewW, game.viewH
    local run = game.run
    local L = shopLayout(game)
    local t = anim.time

    -- header
    local head = L.narrow and "Shop" or ("Shop · before wave " .. run.wave)
    printText(L.narrow and "heading" or "large", head, 14, w, colors.player)
    local lr = game.lastReward
    if lr then
        local parts = { "+" .. lr.reward .. " bonus" }
        if not L.narrow then table.insert(parts, 1, "Wave " .. lr.wave .. " cleared") end
        if lr.interest > 0 then parts[#parts + 1] = "+" .. lr.interest .. " interest" end
        if not L.narrow then parts[#parts + 1] = lr.flux .. " collected" end
        lg.setColor(colors.textDim)
        centered("small", table.concat(parts, " · "), L.narrow and 44 or 56, w)
    end
    local nextDef = Waves.get(run.wave)
    if not L.narrow then
        lg.setColor(nextDef.boss and colors.magenta or colors.textDim)
        UI.text("small", nextDef.boss and ("Next wave: boss " .. nextDef.boss.name)
            or ("Next wave: " .. formatTime(nextDef.duration)), 20, 22)
    end

    for i, o in ipairs(run.shop.offers) do
        local a = anim.cards[i]
        if a then drawOffer(game, L, i, o, a) end
    end

    -- inventory
    local inv = run.inv
    local ec = config.economy
    lg.setColor(colors.textDim)
    UI.text("small", "Weapons " .. #inv.weapons .. "/" .. ec.weaponSlots, L.weaponTitle.x, L.weaponTitle.y)
    UI.text("small", "Modules " .. #inv.modules .. "/" .. ec.moduleSlots, L.moduleTitle.x, L.moduleTitle.y)
    if Inventory.anyCombine(inv) then
        lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], 0.7 + 0.3 * sin(t * 4))
        UI.text("small", "Combine available", L.weaponTitle.x, L.weaponTitle.y, "right", L.weaponTitle.w)
    end
    for i, r in ipairs(L.weapons) do
        local wpn = inv.weapons[i]
        drawSlot(game, r, "weapons", i, wpn and { kind = "weapon", type = wpn.type, tier = wpn.tier }, not wpn)
    end
    for i, r in ipairs(L.modules) do
        local m = inv.modules[i]
        drawSlot(game, r, "modules", i, m and { kind = "module", id = m }, not m)
    end
    if #inv.stash > 0 then
        lg.setColor(colors.accent)
        centered("small", "Found items · equip or convert to flux", L.stashTitle.y, w)
        for i, r in ipairs(L.stash) do drawSlot(game, r, "stash", i, inv.stash[i]) end
    end

    drawShopButtons(game, L)

    if not L.narrow then
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.8)
        centered("small", "1-4 buy · L lock · R reroll · Tab stats · N next wave · right click locks · pad: X / Y / LB / RB",
            h - 26, w)
    end

    drawTooltip(game, L)

    for _, fl in ipairs(anim.floats) do
        local a = 1 - fl.t
        lg.setColor(fl.color[1], fl.color[2], fl.color[3], a)
        UI.textCentered("normal", fl.text, fl.x, fl.y - fl.t * 50, 1 + (1 - a) * 0.2)
    end
end

---------------------------------------------------------------- screens

local CONTROLS = {
    { "Move", "WASD / arrow keys", "Stick / d-pad", "Drag" },
    { "Attack", "Automatic", "Automatic", "Automatic" },
    { "Pause", "Esc / P", "Start", "Pause button" },
    { "Buy offer", "1-4 / Enter", "A", "Tap card" },
    { "Lock offer", "L / right click", "X", "Lock icon" },
    { "Reroll", "R", "Y", "Reroll button" },
    { "Build stats", "Tab", "LB", "Stats button" },
    { "Next wave", "N", "RB", "Start button" },
    { "Back", "Esc / Backspace", "B", "Tap outside" },
    { "Fullscreen", "F11 / Alt+Enter", "-", "-" },
}


local function settingsCardBg(card, a)
    panel(card.x, card.y, card.w, card.h, colors.player, 0, a)
end

local function drawControls(game, card, a)
    local pal = Menu.palette
    local pad = card.narrow and 14 or 28
    local x, w = card.x + pad, card.w - pad * 2
    -- narrow screens: touch first, keyboard hidden
    local cols = card.narrow and { 1, 4, 3 } or { 1, 2, 3, 4 }
    local heads = { "Action", "Keyboard", "Controller", "Touch" }
    local widths = card.narrow and { 0.34, 0.33, 0.33 } or { 0.22, 0.28, 0.26, 0.24 }
    local y = card.y + 34
    local cx = x
    lg.setColor(pal.dim[1], pal.dim[2], pal.dim[3], 0.8 * a)
    for k, c in ipairs(cols) do
        UI.text("hudSmall", heads[c], cx, y)
        cx = cx + w * widths[k]
    end
    y = y + 30
    for i, row in ipairs(CONTROLS) do
        if i % 2 == 1 then
            lg.setColor(P.deep[1], P.deep[2], P.deep[3], 0.6 * a)
            lg.rectangle("fill", x - 8, y - 9, w + 16, 30)
        end
        cx = x
        for k, c in ipairs(cols) do
            local tc = k == 1 and colors.text or pal.dim
            lg.setColor(tc[1], tc[2], tc[3], a)
            UI.text("small", row[c], cx, y, "left", w * widths[k] - 6)
            cx = cx + w * widths[k]
        end
        y = y + 32
    end
    lg.setColor(pal.dim[1], pal.dim[2], pal.dim[3], 0.65 * a)
    UI.text("small", "Weapons fire on their own. Survive, collect flux, build in the shop.", x, y + 8, "center", w)
end

local function drawSettings(game)
    local w, h = game.viewW, game.viewH
    local items = game:menuItems()
    local values = game.settings
    local pal = Menu.palette
    local rects, card = settingsRects(game)
    local controls = game.settingsPage == "controls"
    local enter = Tween.outCubic(min(1, anim.stateTime / 0.35))
    local a = enter
    lg.push()
    lg.translate((1 - enter) * 40, 0)
    lg.setColor(colors.text[1], colors.text[2], colors.text[3], a)
    UI.text("large", controls and "Controls" or "Settings", 0, card.y - 52, "center", w)
    settingsCardBg(card, a)
    if controls then drawControls(game, card, a) end

    local lastGroup
    for i, r in ipairs(rects) do
        local item = items[i]
        local b = anim.buttons[i]
        local s = b and b.sel.x or 0
        local off = b and b.off.x * 0.35 or 0
        local ra = a * max(0, min(1, 1 - off / 40))
        local ry = r.y + off
        if r.group ~= lastGroup and GROUP_TITLES[r.group] then
            lg.setColor(pal.dim[1], pal.dim[2], pal.dim[3], 0.75 * ra)
            UI.text("hudSmall", GROUP_TITLES[r.group], r.x + 10, ry - 20)
        end
        lastGroup = r.group
        if item.kind == "button" then
            Menu.button(r.x, ry, r.w, r.h, item.label, { sel = s, press = b and b.press.x or 0, alpha = ra, marker = false })
        else
            -- row highlight
            if s > 0.01 then
                lg.setColor(P.deep[1], P.deep[2], P.deep[3], s * ra)
                lg.rectangle("fill", r.x, ry, r.w, r.h)
                lg.setColor(colors.player[1], colors.player[2], colors.player[3], s * ra)
                lg.rectangle("fill", r.x, ry, 6, r.h)
            end
            local c = mix(pal.dim, colors.text, s)
            lg.setColor(c[1], c[2], c[3], ra)
            UI.text("normal", item.label, r.x + 16, ry + (r.h - UI.textHeight("normal")) / 2)
            if item.kind == "slider" then
                local sl, v = r.slider, values[item.id]
                local muted = item.group ~= "video" and values.mute
                local fc = muted and P.soft or colors.player
                local cy = ry + r.h / 2
                lg.setColor(P.deep[1], P.deep[2], P.deep[3], ra)
                lg.rectangle("fill", sl.x, cy - 4, sl.w, 8)
                if v > 0 then
                    lg.setColor(fc[1], fc[2], fc[3], ra)
                    lg.rectangle("fill", sl.x, cy - 4, sl.w * v, 8)
                end
                ink(ra)
                lg.setLineWidth(1.5)
                lg.rectangle("line", sl.x, cy - 4, sl.w, 8)
                local kx = sl.x + sl.w * v
                local kr = 7 + 2 * s
                ink(ra)
                lg.rectangle("fill", kx - kr + 2, cy - kr + 3, kr * 2, kr * 2)
                lg.setColor(s > 0.5 and colors.accent or CARD)
                lg.rectangle("fill", kx - kr, cy - kr, kr * 2, kr * 2)
                ink(ra)
                lg.setLineWidth(2)
                lg.rectangle("line", kx - kr, cy - kr, kr * 2, kr * 2)
                lg.setColor(c[1], c[2], c[3], ra)
                UI.text("small", string.format("%d%%", floor(v * 100 + 0.5)), sl.x + sl.w + 8,
                    cy - UI.textHeight("small") / 2, "right", r.x + r.w - (sl.x + sl.w + 8) - 12)
            elseif item.kind == "toggle" then
                local on = values[item.id]
                local tw, th = 46, 24
                local tx, ty = r.x + r.w - tw - 14, ry + r.h / 2 - th / 2
                local tc = on and colors.hp or P.deep
                lg.setColor(tc[1], tc[2], tc[3], ra)
                lg.rectangle("fill", tx, ty, tw, th)
                ink(ra)
                lg.setLineWidth(2)
                lg.rectangle("line", tx, ty, tw, th)
                local kx = on and (tx + tw - th + 3) or (tx + 3)
                lg.setColor(CARD[1], CARD[2], CARD[3], ra)
                lg.rectangle("fill", kx, ty + 3, th - 6, th - 6)
                ink(ra)
                lg.rectangle("line", kx, ty + 3, th - 6, th - 6)
                lg.setColor(c[1], c[2], c[3], 0.8 * ra)
                UI.text("small", on and "On" or "Off", tx - 60, ry + (r.h - UI.textHeight("small")) / 2, "right", 50)
            end
        end
    end
    lg.pop()
end

local function dropTitle(game, title, color, y)
    local w = game.viewW
    local str = Typo.prep("title", title)
    local f = Typo.font("title")
    local scale = Typo.scale()
    local fit = min(1, (w - 40) / (f:getWidth(str) / scale))
    local k = fit / scale
    local x = w / 2 - f:getWidth(str) * k / 2
    lg.setFont(f)
    local i = 0
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local e = Tween.outBack(max(0, min(1, (anim.stateTime - i * 0.05) / 0.45)))
        local dy = (1 - e) * -90
        local a = min(1, e * 1.5)
        ink(a)
        lg.print(ch, x + 4 * fit, y + dy + 5 * fit, 0, k, k)
        lg.setColor(color[1], color[2], color[3], a)
        lg.print(ch, x, y + dy, 0, k, k)
        x = x + f:getWidth(ch) * k
        i = i + 1
    end
end

local function drawEnd(game, title, color, victory)
    local w, h = game.viewW, game.viewH
    local run = game.run
    dropTitle(game, title, color, h * 0.16)
    local k = Tween.outCubic(min(1, max(0, anim.stateTime - 0.4) / 1.0))
    local y = h * 0.16 + UI.textHeight("title") + 30
    lg.setColor(colors.text[1], colors.text[2], colors.text[3], min(1, k * 2))
    centered("normal", victory and "All 20 waves survived!" or ("Wave " .. run.wave .. " of " .. Waves.count), y, w)
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], min(1, k * 2))
    centered("small", string.format("Kills %d  ·  Bosses %d  ·  Flux earned %d  ·  Purchases %d",
        floor(run.kills * k + 0.5), run.bossesKilled, floor(run.earned * k + 0.5), run.bought), y + 30, w)
    if anim.stateTime > 0.5 then drawButtons(game) end
end

function UI.draw(game, input)
    local st = game.state
    local fromMenu = st == "settings" and game.settingsReturn == "menu"

    if st == "menu" or fromMenu then
        dim(game)
        Menu.drawFront(game)
        if fromMenu then drawSettings(game) end
        return
    end

    local inShop = st == "shop" or (st == "paused" and game.pauseReturn == "shop")
        or (st == "settings" and game.settingsReturn == "paused" and game.pauseReturn == "shop")
    drawLowHpVignette(game)
    if not inShop then drawHUD(game) end
    if st == "playing" then
        drawPauseButton(game)
        drawJoystick(input)
        drawWaveBanner(game)
    end
    dim(game)

    if st == "shop" then
        drawShop(game)
        drawHUD(game)
        drawPauseButton(game)
        if game.popup or game.showStats then
            drawStats(game)
            drawPopup(game)
        end
    elseif st == "waveclear" then
        drawWaveClear(game)
    elseif st == "paused" then
        waveTitle("title", "Pause", game.viewH * 0.14, game.viewW, colors.player, anim.time, 3)
        drawButtons(game)
    elseif st == "settings" then
        drawSettings(game)
    elseif st == "gameover" then
        drawEnd(game, "Game over", colors.hp)
    elseif st == "victory" then
        drawEnd(game, "Survived!", colors.xp, true)
    end
    if Menu.amount() > 0 then Menu.drawFront(game) end -- logo flying out after "Play"
end

return UI
