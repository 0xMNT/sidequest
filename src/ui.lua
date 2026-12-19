-- HUD, menus, shop, inventory and overlays (screen space, virtual units).
-- Presentation only: animation state lives here and is driven by UI.update
-- and UI.event; the game state is read, never changed.
local config = require("src.config")
local Shapes = require("src.shapes")
local Font = require("src.font")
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

local UI = {}

---------------------------------------------------------------- typography

-- Approximate cap heights in virtual units; glyph dots snap to whole pixels.
local SIZES = { small = 12, normal = 18, large = 32, title = 70 }
local fonts, dots = {}, {}
local cache = {}
local scale = 1

function UI.resize(s)
    scale = s
    for key, size in pairs(SIZES) do
        local k = max(1, floor(size * s / 7 + 0.5))
        cache[k] = cache[k] or Font.new(k)
        fonts[key], dots[key] = cache[k], k
    end
end

function UI.textHeight(key) return 7 * dots[key] / scale end
function UI.textWidth(key, str) return fonts[key]:getWidth(Font.upper(str)) / scale end

local function snap(v) return floor(v * scale + 0.5) / scale end

-- Draws text in virtual units. With align, the text is wrapped into `width`.
function UI.text(key, str, x, y, align, width)
    str = Font.upper(str)
    lg.setFont(fonts[key])
    if align then
        lg.printf(str, snap(x), snap(y), width * scale, align, 0, 1 / scale, 1 / scale)
    else
        lg.print(str, snap(x), snap(y), 0, 1 / scale, 1 / scale)
    end
end

-- Draws text centered on (x, y) with an extra scale factor (pop animations).
function UI.textCentered(key, str, x, y, s)
    str = Font.upper(str)
    local f = fonts[key]
    local k = (s or 1) / scale
    lg.setFont(f)
    lg.print(str, x, y, 0, k, k, f:getWidth(str) / 2, 3.5 * dots[key])
end

-- Greedy word wrap into lines that fit `width` (virtual units).
local function wrap(key, str, width)
    local lines, cur = {}, ""
    for word in str:gmatch("%S+") do
        local try = cur == "" and word or (cur .. " " .. word)
        if UI.textWidth(key, try) <= width or cur == "" then
            cur = try
        else
            lines[#lines + 1] = cur
            cur = word
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    return lines
end

local function centered(key, str, y, w)
    UI.text(key, str, 0, y, "center", w)
end

-- Chromatic split title: magenta/cyan offsets plus the main color.
local function glowText(key, str, y, w, color, x)
    x = x or 0
    lg.setBlendMode("add")
    lg.setColor(colors.magenta[1], colors.magenta[2], colors.magenta[3], 0.45)
    UI.text(key, str, x - 2, y, "center", w)
    lg.setColor(colors.player[1], colors.player[2], colors.player[3], 0.45)
    UI.text(key, str, x + 2, y, "center", w)
    lg.setBlendMode("alpha")
    lg.setColor(color)
    UI.text(key, str, x, y, "center", w)
end

-- Per-letter wave for big titles; shrinks to fit narrow screens.
local function waveTitle(key, str, cy, w, color, t, amp)
    str = Font.upper(str)
    local f = fonts[key]
    local fit = min(1, (w - 40) / (f:getWidth(str) / scale))
    local k = fit / scale
    local total = f:getWidth(str) * k
    local x = w / 2 - total / 2
    lg.setFont(f)
    local i = 0
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local cw = f:getWidth(ch) * k
        local dy = sin(t * 2.2 + i * 0.45) * (amp or 4)
        lg.setBlendMode("add")
        lg.setColor(colors.magenta[1], colors.magenta[2], colors.magenta[3], 0.5)
        lg.print(ch, x - 3 * fit, cy + dy, 0, k, k)
        lg.setColor(colors.player[1], colors.player[2], colors.player[3], 0.5)
        lg.print(ch, x + 3 * fit, cy + dy, 0, k, k)
        lg.setBlendMode("alpha")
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

-- German decimal comma.
local function dec(v, n)
    return (string.format("%." .. (n or 1) .. "f", v):gsub("%.", ","))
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
    local f = { { "Schaden", tostring(floor(s.damage + 0.5)) } }
    if s.cooldown then f[#f + 1] = { "Abklingzeit", dec(s.cooldown, 2) .. " s" } end
    if s.type == "laser" then
        f[#f + 1] = { "Strahlbreite", tostring(floor(s.width + 0.5)) }
        f[#f + 1] = { "Brand", floor(s.burnDps * 100 + 0.5) .. " %/s · " .. dec(s.burnTime) .. " s" }
    elseif s.type == "chain" then
        f[#f + 1] = { "Sprünge", tostring(s.jumps) }
        f[#f + 1] = { "Sprungweite", tostring(floor(s.jumpRange + 0.5)) }
    elseif s.type == "frost" then
        f[#f + 1] = { "Frost nach", s.freezeAt .. " Treffern" }
        f[#f + 1] = { "Frostdauer", dec(s.freezeTime) .. " s" }
    elseif s.type == "cluster" then
        f[#f + 1] = { "Radius", tostring(floor(s.radius + 0.5)) }
        f[#f + 1] = { "Bomblets", tostring(s.bomblets) }
    elseif s.type == "orbital" then
        f[#f + 1] = { "Satelliten", tostring(s.satellites) }
        f[#f + 1] = { "Treffer alle", dec(s.hitInterval, 2) .. " s" }
    elseif s.type == "pulse" then
        f[#f + 1] = { "Radius", tostring(floor(s.radius + 0.5)) }
        f[#f + 1] = { "Rückstoß", tostring(floor(s.knockback + 0.5)) }
    end
    if s.range then f[#f + 1] = { "Reichweite", tostring(floor(s.range + 0.5)) } end
    f[#f + 1] = { "Kampfkraft", tostring(floor(Build.weaponPower(s) + 0.5)) }
    return f
end

local function statText(id, value)
    local def = Items.stats[id]
    return (string.format(def.fmt, value):gsub("(%d)%.(%d)", "%1,%2"))
end

-- Everything a shop card shows about an offer.
local function offerInfo(game, o)
    local run, b = game.run, game.build
    local info = { rarity = o.rarity }
    if o.category == "weapon" then
        local d = W.types[o.id]
        info.name, info.kind, info.element, info.icon, info.desc = d.name, "Waffe", d.element, o.id, d.desc
        local f = UI.weaponFields(Build.weaponStats(b, run, { type = o.id, tier = o.rarity }))
        info.values = { f[1][1] .. " " .. f[1][2] .. (f[2][1] == "Abklingzeit" and (" · " .. f[2][2]) or ""),
                        f[3][1] .. " " .. f[3][2] }
    elseif o.category == "weaponmod" then
        local m = Items.weaponMods[o.id]
        local lvl = run.weaponMods[o.id] or 0
        info.name, info.kind, info.element, info.icon = m.name, "Waffen-Upgrade", W.types[o.id].element, o.id
        info.desc = m.desc
        info.values = { "Stufe " .. (lvl + 1) .. "/" .. m.maxLevel }
        info.plus = true
    elseif o.category == "module" then
        local m = Items.modules[o.id]
        info.name, info.kind, info.icon, info.desc = m.name, "Modul", m.icon, m.desc
    elseif o.category == "stat" then
        local d = Items.stats[o.id]
        info.name, info.kind, info.icon = d.name, "Attribut", d.icon
        info.desc = statText(o.id, o.value)
    else
        local d = Items.specials[o.id]
        info.name, info.kind, info.icon, info.desc = d.name, "Spezial", d.icon, d.desc
    end
    return info
end

local STATUS_TEXT = { poor = "Zu wenig Flux", full = "Kein Slot frei", owned = "Schon vorhanden",
                      maxed = "Maximalstufe", invalid = "Nicht nutzbar" }

---------------------------------------------------------------- layout

local function menuRects(game)
    local items = game:menuItems()
    if not items or game.state == "settings" then return {} end
    local w, h, gap = 320, 52, 14
    local top = game.viewH * (game.state == "menu" and 0.5 or game.state == "paused" and 0.42 or 0.58)
    local rects = {}
    for i = 1, #items do
        rects[i] = { x = game.viewW / 2 - w / 2, y = top + (i - 1) * (h + gap), w = w, h = h }
    end
    return rects
end

local SLIDER_W = 260
local GROUP_TITLES = { audio = "Audio", video = "Grafik" }

local function settingsRects(game)
    local items = game:menuItems()
    local w, h, gap = min(600, game.viewW - 30), 40, 8
    local y = game.viewH * 0.2
    local rects, group = {}, nil
    local sliderW = min(SLIDER_W, w - 250)
    for i = 1, #items do
        local g = items[i].kind == "button" and "button" or (items[i].group or "audio")
        if g ~= group then
            y = y + (g == "button" and 14 or 26)
            group = g
        end
        local r = { x = game.viewW / 2 - w / 2, y = y, w = w, h = h, group = g }
        if items[i].kind == "slider" then
            r.slider = { x = r.x + w - sliderW - 70, y = r.y + h / 2 - 6, w = sliderW, h = 12 }
        end
        rects[i] = r
        y = y + h + gap
    end
    return rects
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
    close = "Schließen", equip = "Ausrüsten", equip_locked = "Ausrüsten (kein Slot frei)",
    sell_locked = "Verkaufen (letzte Waffe)",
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
            c.previewTitle = "Kombinieren ergibt " .. rarityDef(prev.tier).label .. ":"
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
        c.title, c.color, c.sub, c.desc = m.name, rd.color, rd.label .. " · Modul", m.desc
        c.icon, c.iconColor = m.icon, rd.color
        item = { sell = max(1, floor(m.price * config.economy.sellRefund)) }
    else
        local it = inv.stash[pop.index]
        if not it then return nil end
        if it.kind == "weapon" then
            local d = W.types[it.type]
            c.title, c.color, c.sub = d.name, rarityDef(it.tier).color, rarityDef(it.tier).label .. " · Fundstück"
            for _, f in ipairs(UI.weaponFields(Build.weaponStats(game.build, run, it))) do
                c.lines[#c.lines + 1] = f[1] .. " " .. f[2]
            end
            c.icon, c.iconColor = it.type, d.color
        else
            local m = Items.modules[it.id]
            local rd = config.rarity[m.rarity]
            c.title, c.color, c.sub, c.desc = m.name, rd.color, rd.label .. " · Fundstück", m.desc
            c.icon, c.iconColor = m.icon, rd.color
        end
        item = { scrap = Economy.scrapValue(it) }
    end
    for i, opt in ipairs(pop.options) do
        local label = OPTION_LABELS[opt]
        if opt == "combine" then label = "Kombinieren → " .. item.next
        elseif opt == "sell" or opt == "sellmodule" then label = "Verkaufen  +" .. item.sell .. " ◆"
        elseif opt == "scrap" then label = "In Flux umwandeln  +" .. item.scrap .. " ◆" end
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
        local b = { sel = Tween.spring(0, 220, 20), off = Tween.spring(36 + i * 16, 150, 16) }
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

local CRATE_TEXT = { heal = "Reparatur", flux = "Flux-Kiste" }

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
        toast("+" .. (a.value or 0) .. " ◆", colors.flux)
    elseif name == "combine" then
        toast(W.types[a.type].name .. " → " .. rarityDef(a.tier).label .. "!", rarityDef(a.tier).color)
        anim.combined = true
    elseif name == "equip" then
        toast("Ausgerüstet", colors.player)
        anim.combined = true
    elseif name == "crate" then
        if a.powerup then
            local d = Items.powerups[a.powerup]
            toast(d.name .. ": " .. d.desc, d.color)
        elseif a.kind == "weapon" or a.kind == "module" then
            local it = a.item
            local label = it.kind == "weapon" and (W.types[it.type].name .. " (" .. rarityDef(it.tier).label .. ")")
                or Items.modules[it.id].name
            local where = a.result == "equipped" and "ausgerüstet" or a.result == "stashed" and "→ Fundstücke"
                or ("→ +" .. (a.amount or 0) .. " ◆")
            toast(label .. " " .. where, a.result == "equipped" and colors.player or colors.accent)
        elseif a.kind == "heal" then
            toast(CRATE_TEXT.heal .. " +" .. (a.amount or 0) .. " LP", colors.xp)
        else
            toast(CRATE_TEXT.flux .. " +" .. (a.amount or 0) .. " ◆", colors.flux)
        end
    elseif name == "wavestart" then
        anim.waveBanner = { t = 0, title = "Welle " .. a.wave, sub = a.boss and ("Boss: " .. a.boss)
            or ("Überlebe " .. formatTime(a.duration)), color = a.boss and colors.magenta or colors.player,
            k = Tween.spring(0.3, 260, 14) }
        anim.waveBanner.k.target = 1
    elseif name == "bossenrage" then
        toast("Der Boss rastet aus!", colors.hp)
    elseif name == "shield" then
        toast("Notfallschild aktiv", colors.accent)
    elseif name == "revive" then
        toast("Phönix-Protokoll: wiederbelebt!", colors.accent)
    elseif name == "shopopen" then
        anim.toasts = {}
    end
end

function UI.update(dt, game)
    anim.time = anim.time + dt
    anim.stateTime = anim.stateTime + dt

    local st = game.state
    if st ~= anim.state then
        onEnter(game, st, anim.state)
        anim.state = st
    end

    local dimTarget = DIM[st] or 0
    if st == "settings" then dimTarget = game.settingsReturn == "menu" and 0.3 or 0.75 end
    if st == "paused" and game.pauseReturn == "shop" then dimTarget = 0.85 end
    anim.dim.target = dimTarget
    anim.dim:update(dt)
    anim.hudY.target = (st == "menu" or (st == "settings" and game.settingsReturn == "menu")) and -90 or 0
    anim.hudY:update(dt)
    anim.banner:update(dt)
    anim.fluxPop:update(dt)
    anim.fluxShown = Tween.approach(anim.fluxShown, game.run.flux, 10, dt)
    if abs(anim.fluxShown - game.run.flux) < 0.5 then anim.fluxShown = game.run.flux end

    for i, b in ipairs(anim.buttons) do
        b.sel.target = (i == game.menuIndex) and 1 or 0
        b.sel:update(dt)
        b.off:update(dt)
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

local function chamfer(x, y, w, h, c)
    return { x + c, y, x + w - c, y, x + w, y + c, x + w, y + h - c, x + w - c, y + h, x + c, y + h, x, y + h - c, x, y + c }
end

local function panel(x, y, w, h, edge, sel, alpha)
    alpha = alpha or 1
    sel = sel or 0
    local c = 8
    if sel > 0.01 then
        lg.setBlendMode("add")
        lg.setColor(edge[1], edge[2], edge[3], 0.14 * sel * alpha)
        lg.polygon("fill", chamfer(x - 5, y - 5, w + 10, h + 10, c + 3))
        lg.setBlendMode("alpha")
    end
    local pc = colors.panel
    lg.setColor(pc[1], pc[2], pc[3], pc[4] * alpha)
    lg.polygon("fill", chamfer(x, y, w, h, c))
    local e = mix(colors.panelEdge, edge, sel)
    lg.setColor(e[1], e[2], e[3], alpha)
    lg.setLineWidth(1.5 + sel)
    lg.polygon("line", chamfer(x, y, w, h, c))
end

local function bar(x, y, w, h, frac, color, lag)
    lg.setColor(0, 0, 0, 0.6)
    lg.rectangle("fill", x, y, w, h)
    if lag and lag > frac then
        lg.setColor(1, 1, 1, 0.75)
        lg.rectangle("fill", x + w * frac, y, w * (lag - frac), h)
    end
    if frac > 0 then
        local fw = w * min(1, frac)
        lg.setColor(color)
        lg.rectangle("fill", x, y, fw, h)
        lg.setColor(1, 1, 1, 0.22)
        lg.rectangle("fill", x, y, fw, max(1, h * 0.3))
        lg.setBlendMode("add")
        lg.setColor(color[1], color[2], color[3], 0.25)
        lg.rectangle("fill", x, y - 2, fw, h + 4)
        lg.setBlendMode("alpha")
    end
    lg.setColor(1, 1, 1, 0.3)
    lg.setLineWidth(1)
    lg.rectangle("line", x, y, w, h)
end

local function drawButtons(game)
    local items = game:menuItems()
    if not items then return end
    for i, r in ipairs(menuRects(game)) do
        local b = anim.buttons[i]
        local s = b and b.sel.x or 0
        local off = b and b.off.x or 0
        local alpha = max(0, min(1, 1 - off / 90))
        local grow = 10 * s
        local x, y, w, h = r.x - grow / 2, r.y + off, r.w + grow, r.h
        panel(x, y, w, h, colors.player, s, alpha)
        local c = mix(colors.textDim, colors.text, s)
        lg.setColor(c[1], c[2], c[3], alpha)
        local ty = y + (h - UI.textHeight("normal")) / 2
        UI.text("normal", items[i].label, x, ty, "center", w)
        if s > 0.05 then
            local pc = colors.player
            local dx = 22 + (1 - s) * 20 + sin(anim.time * 6) * 2
            lg.setColor(pc[1], pc[2], pc[3], s * alpha)
            UI.text("normal", ">", x + dx - 10, ty)
            UI.text("normal", "<", x + w - dx - 2, ty)
        end
    end
end

local function dim(game, a)
    a = a or anim.dim.x
    if a <= 0.003 then return end
    lg.setColor(0.01, 0.005, 0.03, a)
    lg.rectangle("fill", 0, 0, game.viewW, game.viewH)
end

local function fluxIcon(x, y, s, alpha)
    local c = colors.flux
    lg.setBlendMode("add")
    lg.setColor(c[1], c[2], c[3], 0.25 * (alpha or 1))
    Shapes.draw("fill", "diamond", x, y, s * 1.7, 0)
    lg.setBlendMode("alpha")
    lg.setColor(c[1] * 0.3, c[2] * 0.25, c[3] * 0.1, alpha or 1)
    Shapes.draw("fill", "diamond", x, y, s, 0)
    lg.setColor(c[1], c[2], c[3], alpha or 1)
    lg.setLineWidth(2)
    Shapes.draw("line", "diamond", x, y, s, 0)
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
    local lw = UI.textWidth("normal", label) * fp
    lg.setColor(colors.flux)
    UI.textCentered("normal", label, rx - lw / 2, y, fp)
    fluxIcon(rx - lw - 16, y, 8)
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
    bar(hx, hy, hw, hh, anim.hpShown, hpColor, anim.hpLag)
    lg.setColor(colors.text)
    UI.text("small", string.format("%d/%d", math.ceil(p.hp), floor(p.stats.maxHp)), hx, hy + 2, "right", hw - 6)

    -- weapon slots (mini) with cooldown fill
    local t = anim.time
    for i, inst in ipairs(game.weapons or {}) do
        local x, y = hx + (i - 1) * 30, hy + 24
        local rc = rarityDef(inst.w.tier).color
        lg.setColor(0, 0, 0, 0.5)
        lg.rectangle("fill", x, y, 26, 26)
        if inst.s.cooldown and inst.timer > 0 then
            local k = min(1, inst.timer / inst.s.cooldown)
            lg.setColor(1, 1, 1, 0.08)
            lg.rectangle("fill", x, y + 26 * (1 - k), 26, 26 * k)
        end
        lg.setColor(rc[1], rc[2], rc[3], 0.9)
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
    lg.setColor(colors.textDim)
    centered("small", "Welle " .. run.wave .. "/" .. Waves.count, cy, w)
    local boss = game.boss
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
        lg.setColor(1, 1, 1, 0.15)
        lg.rectangle("fill", px, ppy, pw, 3)
        lg.setColor(colors.player)
        lg.rectangle("fill", px, ppy, pw * min(1, game.waveTime / def.duration), 3)
    end

    -- flux counter (right)
    local rx = drawFlux(game, 36)
    if game.state == "playing" or game.state == "waveclear" then
        lg.setColor(colors.textDim)
        UI.text("small", run.kills .. " Kills", 0, 54, "right", rx)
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
    panel(r.x, y, r.w, r.h, colors.player, 0, 0.9)
    lg.setColor(colors.textDim)
    lg.rectangle("fill", r.x + 13, y + 11, 5, 18)
    lg.rectangle("fill", r.x + 22, y + 11, 5, 18)
end

local function drawLowHpVignette(game)
    local p = game.player
    local frac = p.hp / p.stats.maxHp
    if frac >= 0.3 or p.hp <= 0 or game.state == "shop" then return end
    local k = (1 - frac / 0.3) * (0.6 + 0.4 * sin(anim.time * 5))
    local c = colors.hp
    lg.setBlendMode("add")
    for i = 0, 5 do
        lg.setColor(c[1], c[2] * 0.3, c[3] * 0.4, k * 0.05 * (6 - i) / 6)
        lg.setLineWidth(14)
        lg.rectangle("line", i * 12, i * 12, game.viewW - i * 24, game.viewH - i * 24)
    end
    lg.setBlendMode("alpha")
end

local function drawJoystick(input)
    local t = input.touch
    if not t then return end
    local R = input.JOYSTICK_RADIUS
    local c = colors.player
    lg.setColor(c[1], c[2], c[3], 0.3)
    lg.setLineWidth(2)
    lg.circle("line", t.ox, t.oy, R, 32)
    local dx, dy = t.x - t.ox, t.y - t.oy
    local d = math.sqrt(dx * dx + dy * dy)
    if d > R then dx, dy = dx / d * R, dy / d * R end
    Shapes.neon("circle", t.ox + dx, t.oy + dy, 18, 0, c, 0.6)
end

local function drawRays(cx, cy, color, alpha, t)
    lg.setBlendMode("add")
    lg.setColor(color[1], color[2], color[3], 0.05 * alpha)
    local n = 14
    for i = 0, n - 1 do
        local a = t * 0.25 + i / n * pi * 2
        lg.polygon("fill", cx, cy, cx + cos(a - 0.08) * 900, cy + sin(a - 0.08) * 900,
            cx + cos(a + 0.08) * 900, cy + sin(a + 0.08) * 900)
    end
    lg.setBlendMode("alpha")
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
    lg.setColor(0.02, 0.01, 0.05, 0.55 * a)
    lg.rectangle("fill", 0, -46, w, 96)
    lg.setColor(c[1], c[2], c[3], 0.8 * a)
    lg.rectangle("fill", 0, -46, w, 2)
    lg.rectangle("fill", 0, 48, w, 2)
    glowText("large", b.title, -34, w, { c[1], c[2], c[3], a })
    lg.setColor(colors.text[1], colors.text[2], colors.text[3], a)
    centered("normal", b.sub, 12, w)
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
    glowText("large", game.waveDef.boss and "Boss besiegt!" or "Welle geschafft!", -UI.textHeight("large") / 2, w,
        colors.accent)
    lg.pop()
    lg.setColor(colors.textDim)
    centered("small", "Flux wird eingesammelt ...", h * 0.36 + 40, w)
end

---------------------------------------------------------------- shop

local function perimeterPoint(w, h, p)
    local per = 2 * (w + h)
    local d = (p % 1) * per
    if d < w then return -w / 2 + d, -h / 2 end
    d = d - w
    if d < h then return w / 2, -h / 2 + d end
    d = d - h
    if d < w then return w / 2 - d, h / 2 end
    d = d - w
    return -w / 2, h / 2 - d
end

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
    if flip < 0 then
        -- card back while flipping in
        lg.setColor(0.08, 0.06, 0.18, 0.97)
        lg.polygon("fill", chamfer(x, y, w, h, 10))
        lg.setColor(rc)
        lg.setLineWidth(2)
        lg.polygon("line", chamfer(x, y, w, h, 10))
        Shapes.draw("line", "hexagon", 0, 0, min(w, h) * 0.25, t)
        lg.pop()
        return
    end

    -- outer glow, stronger for higher rarity, when selected and when locked
    lg.setBlendMode("add")
    local pulse = info.rarity == 4 and (0.5 + 0.5 * sin(t * 4)) or 0
    local gc = o.locked and colors.player or rc
    lg.setColor(gc[1], gc[2], gc[3], (0.05 + tier * 0.03 + hover * 0.12 + pulse * 0.08 + (o.locked and 0.08 or 0)) * alpha)
    lg.polygon("fill", chamfer(x - 8, y - 8, w + 16, h + 16, 14))
    lg.setBlendMode("alpha")

    local pc = colors.panel
    lg.setColor(pc[1], pc[2], pc[3], 0.97)
    lg.polygon("fill", chamfer(x, y, w, h, 10))

    -- rarity band: number, rarity, type
    local bandH = compact and 24 or 28
    lg.setColor(rc[1], rc[2], rc[3], 0.9 * alpha)
    lg.polygon("fill", x + 10, y, x + w - 10, y, x + w, y + 10, x + w, y + bandH, x, y + bandH, x, y + 10)
    lg.setColor(0.04, 0.03, 0.1, alpha)
    local by = y + (bandH - UI.textHeight("small")) / 2
    UI.text("small", i .. " · " .. rd.label, x + 10, by)
    local lk = a.lock.x
    drawLockIcon(x + w - 19, y + bandH / 2 - 2, o.locked, { 0.04, 0.03, 0.1, alpha }, lk)

    lg.setColor(o.locked and colors.player or rc)
    lg.setLineWidth(2 + hover + (o.locked and 1 or 0))
    lg.polygon("line", chamfer(x, y, w, h, 10))

    -- travelling light along the border (rare and above)
    if tier >= 1 and not o.sold then
        lg.setBlendMode("add")
        for k = 0, tier - 1 do
            local p = t * 0.25 + k / tier + i * 0.13
            for tail = 0, 5 do
                local px, py = perimeterPoint(w, h, p - tail * 0.006)
                lg.setColor(1, 1, 1, (1 - tail / 6) * 0.6)
                lg.circle("fill", px, py, 3 - tail * 0.35, 8)
            end
        end
        lg.setBlendMode("alpha")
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
        UI.text("small", info.name, x + 46, y + bandH + 8, "left", w - 52)
        lg.setColor(el and el.color or dimC)
        UI.text("small", kindLine, x + 46, y + bandH + 24, "left", w - 52)
        lg.setColor(dimC)
        local lines = wrap("small", info.desc, w - 16)
        for k = 1, min(2, #lines) do UI.text("small", lines[k], x + 8, y + bandH + 44 + (k - 1) * 14) end
        if preview[1] then
            lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], alpha)
            UI.text("small", preview[1], x + 8, y + h - 38, "left", w - 16)
        end
    else
        local iy = y + bandH + 36
        lg.setBlendMode("add")
        lg.setColor(iconC[1], iconC[2], iconC[3], 0.1 * alpha)
        lg.circle("fill", 0, iy, 30, 24)
        lg.setBlendMode("alpha")
        drawIcon(info.icon, 0, iy, 18, { iconC[1], iconC[2], iconC[3], alpha }, t)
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
        for k = 1, min(2, #preview) do
            if ly < y + h - 50 then
                UI.text("small", preview[k], x + 8, ly + 2, "center", w - 16)
                ly = ly + 15
            end
        end
    end

    -- price / status footer
    local fy = y + h - (compact and 22 or 30)
    if o.sold then
        lg.setColor(colors.textDim)
        UI.text("small", "Gekauft", x, fy + 4, "center", w)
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
        UI.text("small", "Gesperrt", x + 8, y + bandH + 6)
    end

    -- sold stamp
    if a.soldK > 0 then
        lg.push()
        local k = Tween.outBack(a.soldK)
        lg.scale(k, k)
        lg.rotate(-0.25)
        local sc2 = colors.xp
        lg.setColor(sc2[1], sc2[2], sc2[3], 0.9 * a.soldK)
        lg.setLineWidth(3)
        lg.rectangle("line", -w * 0.38, -18, w * 0.76, 36)
        UI.textCentered("normal", "Verkauft", 0, 0)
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
        lg.setColor(1, 1, 1, 0.05)
        lg.polygon("fill", chamfer(x, y, r.w, r.h, 6))
        lg.setColor(colors.panelEdge[1], colors.panelEdge[2], colors.panelEdge[3], 0.5)
        lg.setLineWidth(1)
        lg.polygon("line", chamfer(x, y, r.w, r.h, 6))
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
    if sel > 0.01 then
        lg.setBlendMode("add")
        lg.setColor(rc[1], rc[2], rc[3], 0.2 * sel)
        lg.polygon("fill", chamfer(x - 5, y - 5, r.w + 10, r.h + 10, 9))
        lg.setBlendMode("alpha")
    end
    local pc = colors.panel
    lg.setColor(pc[1], pc[2], pc[3], 0.95)
    lg.polygon("fill", chamfer(x, y, r.w, r.h, 6))
    lg.setColor(rc)
    lg.setLineWidth(1.5 + sel * 1.5)
    lg.polygon("line", chamfer(x, y, r.w, r.h, 6))
    drawIcon(icon, 0, -2, r.w * 0.24, ic, t)
    -- tier pips
    if item.kind == "weapon" then
        for k = 1, tier do
            lg.setColor(rc)
            lg.rectangle("fill", x + 5 + (k - 1) * 7, y + r.h - 8, 5, 4)
        end
        if row == "weapons" and Inventory.combinePartner(game.run.inv, i) then
            local bob = sin(t * 5) * 2
            lg.setColor(colors.accent)
            Shapes.draw("fill", "triangle", x + r.w - 8, y + 9 + bob, 5, -pi / 2)
        end
    end
    if row == "stash" then
        lg.setColor(colors.accent)
        UI.text("small", "!", x + r.w - 9, y + 3)
    end
    lg.pop()
end

local BUTTON_LABELS = { stats = "Werte" }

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
        panel(x, y, r.w, r.h, edge, max(sel, id == "start" and (0.3 + 0.2 * sin(anim.time * 3)) or 0))
        local ty = y + (r.h - UI.textHeight("normal")) / 2
        local tc = mix(colors.textDim, colors.text, max(sel, id == "start" and 0.8 or 0))
        lg.setColor(tc)
        if id == "reroll" then
            local cost = Shop.rerollCost(run)
            local label = L.narrow and "Reroll" or "Neu würfeln"
            local cw = UI.textWidth("normal", tostring(cost))
            UI.text(L.narrow and "small" or "normal", label, x + 12, L.narrow and (y + 8) or ty)
            if cost == 0 then
                lg.setColor(colors.xp)
                UI.text("small", "Gratis", x, y + r.h - 20, "right", r.w - 10)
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
            local label = L.narrow and ("Welle " .. run.wave) or ("Welle " .. run.wave .. " starten  →")
            lg.setColor(colors.accent)
            UI.text(L.narrow and "small" or "normal", label, x, L.narrow and (y + r.h / 2 - 6) or ty, "center", r.w)
        end
        lg.pop()
    end
    if f.row == "buttons" and game.SHOP_BUTTONS[f.col] == "reroll" and not L.narrow then
        lg.setColor(colors.textDim)
        local r = L.buttons[1]
        UI.text("small", "Gesperrte Angebote bleiben", r.x - 40, r.y - 18, "center", r.w + 80)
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
        if Inventory.combinePartner(inv, f.col) then lines[#lines + 1] = "Kombinierbar!" end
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
        lines = { "Fundstück: ausrüsten oder umwandeln" }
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
    UI.text("normal", "Build · Werte", px, py + 14, "center", pw)
    local b = game.build
    local narrow = pw < 560
    local colW = narrow and (pw - 40) or (pw / 2 - 30)
    local y = py + 48
    for _, row in ipairs(Build.ROWS) do
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], k)
        UI.text("small", row.label, px + 20, y)
        lg.setColor(colors.text[1], colors.text[2], colors.text[3], k)
        UI.text("small", (Build.format(row, b[row.key]):gsub("(%d)%.(%d)", "%1,%2")), px + 20, y, "right", colW)
        y = y + 18
    end
    lg.setColor(colors.flux[1], colors.flux[2], colors.flux[3], k)
    UI.text("small", "Flux-Bonus", px + 20, y)
    UI.text("small", floor(b.fluxMult * 100 + 0.5) .. "%", px + 20, y, "right", colW)
    y = y + 18
    lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], k)
    UI.text("small", "Kampfkraft", px + 20, y)
    UI.text("small", tostring(floor(Build.power(game.run, b) + 0.5)), px + 20, y, "right", colW)
    y = y + 18
    if (game.run.specials.phoenix or 0) > 0 then
        UI.text("small", "Phönix-Protokoll bereit", px + 20, y)
        y = y + 18
    end

    local sx, sy = narrow and (px + 20) or (px + pw / 2 + 10), narrow and (y + 14) or (py + 48)
    lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], k)
    UI.text("small", "Synergien", sx, sy)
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
    UI.text("small", "Tab / Klick schließt", px, py + ph - 24, "center", pw)
    lg.pop()
end

local function drawShop(game)
    local w, h = game.viewW, game.viewH
    local run = game.run
    local L = shopLayout(game)
    local t = anim.time

    -- header
    local head = L.narrow and "Shop" or ("Shop · vor Welle " .. run.wave)
    glowText(L.narrow and "normal" or "large", head, L.narrow and 14 or 14, w, colors.player)
    local lr = game.lastReward
    if lr then
        local parts = { "Welle " .. lr.wave .. " geschafft", "+" .. lr.reward .. " Bonus" }
        if lr.interest > 0 then parts[#parts + 1] = "+" .. lr.interest .. " Zinsen" end
        parts[#parts + 1] = lr.flux .. " gesammelt"
        lg.setColor(colors.textDim)
        centered("small", table.concat(parts, " · "), L.narrow and 38 or 52, w)
    end
    local nextDef = Waves.get(run.wave)
    if not L.narrow then
        lg.setColor(nextDef.boss and colors.magenta or colors.textDim)
        UI.text("small", nextDef.boss and ("Nächste Welle: Boss " .. nextDef.boss.name)
            or ("Nächste Welle: " .. formatTime(nextDef.duration)), 20, 22)
    end

    for i, o in ipairs(run.shop.offers) do
        local a = anim.cards[i]
        if a then drawOffer(game, L, i, o, a) end
    end

    -- inventory
    local inv = run.inv
    local ec = config.economy
    lg.setColor(colors.textDim)
    UI.text("small", "Waffen " .. #inv.weapons .. "/" .. ec.weaponSlots, L.weaponTitle.x, L.weaponTitle.y)
    UI.text("small", "Module " .. #inv.modules .. "/" .. ec.moduleSlots, L.moduleTitle.x, L.moduleTitle.y)
    if Inventory.anyCombine(inv) then
        lg.setColor(colors.accent[1], colors.accent[2], colors.accent[3], 0.7 + 0.3 * sin(t * 4))
        UI.text("small", "Kombinieren möglich", L.weaponTitle.x, L.weaponTitle.y, "right", L.weaponTitle.w)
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
        centered("small", "Fundstücke · ausrüsten oder in Flux umwandeln", L.stashTitle.y, w)
        for i, r in ipairs(L.stash) do drawSlot(game, r, "stash", i, inv.stash[i]) end
    end

    drawShopButtons(game, L)

    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.8)
    centered("small", L.narrow and "Tippen kauft · Schloss sperrt"
        or "1-4 kaufen · L sperren · R neu würfeln · Tab Werte · N Welle starten · Rechtsklick sperrt · Pad: X/Y/LB/RB",
        h - 26, w)

    drawTooltip(game, L)

    for _, fl in ipairs(anim.floats) do
        local a = 1 - fl.t
        lg.setColor(fl.color[1], fl.color[2], fl.color[3], a)
        UI.textCentered("normal", fl.text, fl.x, fl.y - fl.t * 50, 1 + (1 - a) * 0.2)
    end
end

---------------------------------------------------------------- screens

local function drawMainMenu(game)
    local w, h = game.viewW, game.viewH
    local t = anim.time
    local intro = Tween.outBack(min(1, anim.stateTime / 0.6))
    waveTitle("title", config.title, h * 0.11 - (1 - intro) * 60, w, colors.player, t, 4)

    local blink = 0.6 + 0.4 * sin(t * 2.5)
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], blink)
    centered("normal", "20 Wellen · 4 Bosse · baue deinen Build", h * 0.11 + UI.textHeight("title") + 22, w)

    local order = config.enemyOrder
    local spacing = min(150, (w - 60) / #order)
    local x0 = w / 2 - (#order - 1) * spacing / 2
    local y = h * 0.37
    for i, id in ipairs(order) do
        local def = config.enemies[id]
        local x = x0 + (i - 1) * spacing
        local bob = sin(t * 2 + i) * 4
        local rot = def.faceTarget and -pi / 2 or t * (def.spin or 0)
        Shapes.neon(def.shape, x, y - 8 + bob, def.radius, rot, def.color)
        lg.setColor(colors.textDim)
        UI.text("small", def.label, x - 60, y + 24, "center", 120)
    end

    drawButtons(game)

    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.8)
    centered("small", "WASD / Pfeile / Stick / Touch · Waffen feuern automatisch · Pause Esc / P / Start", h - 34, w)
end

local function drawSettings(game)
    local w, h = game.viewW, game.viewH
    local items = game:menuItems()
    local values = game.settings
    glowText("large", "Einstellungen", h * 0.07, w, colors.player)

    local lastGroup
    for i, r in ipairs(settingsRects(game)) do
        local item = items[i]
        if r.group ~= lastGroup and GROUP_TITLES[r.group] then
            lg.setColor(colors.accent)
            UI.text("small", GROUP_TITLES[r.group], r.x + 4, r.y - 18)
        end
        lastGroup = r.group
        local b = anim.buttons[i]
        local s = b and b.sel.x or 0
        local off = b and b.off.x * 0.4 or 0
        local alpha = max(0, min(1, 1 - off / 60))
        local ry = r.y + off
        panel(r.x, ry, r.w, r.h, colors.player, s, alpha)
        local ty = ry + (r.h - UI.textHeight("normal")) / 2
        local c = mix(colors.textDim, colors.text, s)
        lg.setColor(c[1], c[2], c[3], alpha)
        if item.kind == "button" then
            UI.text("normal", item.label, r.x, ty, "center", r.w)
        else
            UI.text(r.w < 500 and "small" or "normal", item.label, r.x + 18, r.w < 500 and (ry + r.h / 2 - 6) or ty)
        end

        if item.kind == "slider" then
            local sl, v = r.slider, values[item.id]
            local off2 = item.group ~= "video" and values.mute
            local segs = 20
            local sw = sl.w / segs
            local fc = off2 and colors.textDim or colors.player
            for k = 0, segs - 1 do
                local filled = (k + 0.5) / segs <= v
                if filled then
                    lg.setColor(fc[1], fc[2], fc[3], alpha)
                else
                    lg.setColor(1, 1, 1, 0.12 * alpha)
                end
                lg.rectangle("fill", sl.x + k * sw + 1, ry + r.h / 2 - 6, sw - 2, 12)
            end
            lg.setColor(c[1], c[2], c[3], alpha)
            UI.text("normal", string.format("%d%%", floor(v * 100 + 0.5)), sl.x + sl.w + 6, ty, "right", 62)
        elseif item.kind == "toggle" then
            local on = values[item.id]
            local tc = on and colors.hp or colors.textDim
            lg.setColor(tc[1], tc[2], tc[3], alpha)
            UI.text("normal", on and "[ An ]" or "[ Aus ]", r.x, ty, "right", r.w - 18)
        end
    end

    lg.setColor(colors.textDim)
    centered("small", "Hoch/Runter wählen · Links/Rechts ändern · Enter umschalten · Esc zurück", h - 34, w)
end

local function dropTitle(game, title, color, y)
    local w = game.viewW
    local str = Font.upper(title)
    local f = fonts.title
    local fit = min(1, (w - 40) / (f:getWidth(str) / scale))
    local k = fit / scale
    local x = w / 2 - f:getWidth(str) * k / 2
    lg.setFont(f)
    local i = 0
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local e = Tween.outBack(max(0, min(1, (anim.stateTime - i * 0.05) / 0.45)))
        local dy = (1 - e) * -90
        local a = min(1, e * 1.5)
        lg.setBlendMode("add")
        lg.setColor(colors.magenta[1], colors.magenta[2], colors.magenta[3], 0.45 * a)
        lg.print(ch, x - 3 * fit, y + dy, 0, k, k)
        lg.setColor(colors.player[1], colors.player[2], colors.player[3], 0.45 * a)
        lg.print(ch, x + 3 * fit, y + dy, 0, k, k)
        lg.setBlendMode("alpha")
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
    centered("normal", victory and "Alle 20 Wellen überstanden!" or ("Welle " .. run.wave .. " von " .. Waves.count), y, w)
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], min(1, k * 2))
    centered("small", string.format("Kills %d  ·  Bosse %d  ·  Flux verdient %d  ·  Käufe %d",
        floor(run.kills * k + 0.5), run.bossesKilled, floor(run.earned * k + 0.5), run.bought), y + 30, w)
    if anim.stateTime > 0.5 then drawButtons(game) end
end

function UI.draw(game, input)
    local st = game.state
    local fromMenu = st == "settings" and game.settingsReturn == "menu"

    if st == "menu" or fromMenu then
        dim(game)
        if fromMenu then drawSettings(game) else drawMainMenu(game) end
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
        drawEnd(game, "Überlebt!", colors.xp, true)
    end
end

return UI
