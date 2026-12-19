-- HUD, menus and overlays (screen space, virtual units).
-- Fonts are rasterized at the real pixel size, then drawn at 1/scale,
-- so text stays sharp at every resolution.
local config = require("src.config")
local Shapes = require("src.shapes")

local lg = love.graphics
local floor, max, min, sin = math.floor, math.max, math.min, math.sin
local colors = config.colors

local UI = {}

local SIZES = { small = 14, normal = 20, large = 34, title = 76 }
local fonts = {}
local scale = 1

function UI.resize(s)
    scale = s
    for key, size in pairs(SIZES) do
        fonts[key] = lg.newFont(max(6, floor(size * s + 0.5)))
    end
end

function UI.textHeight(key) return fonts[key]:getHeight() / scale end

-- Draws text in virtual units. With align, the text is wrapped into `width`.
function UI.text(key, str, x, y, align, width)
    lg.setFont(fonts[key])
    if align then
        lg.printf(str, x, y, width * scale, align, 0, 1 / scale, 1 / scale)
    else
        lg.print(str, x, y, 0, 1 / scale, 1 / scale)
    end
end

local function centered(key, str, y, w)
    UI.text(key, str, 0, y, "center", w)
end

local function glowText(key, str, y, w, color)
    lg.setBlendMode("add")
    lg.setColor(color[1], color[2], color[3], 0.12)
    for _, o in ipairs({ { -3, 0 }, { 3, 0 }, { 0, -3 }, { 0, 3 } }) do
        UI.text(key, str, o[1], y + o[2], "center", w)
    end
    lg.setBlendMode("alpha")
    lg.setColor(color)
    centered(key, str, y, w)
end

local function formatTime(t)
    return string.format("%02d:%02d", floor(t / 60), floor(t % 60))
end

local function inside(r, x, y)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

---------------------------------------------------------------- layout

local function menuRects(game)
    local items = game:menuItems()
    if not items then return {} end
    local w, h, gap = 300, 52, 14
    local top = game.viewH * (game.state == "menu" and 0.52 or game.state == "paused" and 0.45 or 0.55)
    local rects = {}
    for i = 1, #items do
        rects[i] = { x = game.viewW / 2 - w / 2, y = top + (i - 1) * (h + gap), w = w, h = h }
    end
    return rects
end

local function cardRects(game)
    local n = game.choices and #game.choices or 0
    local w, h, gap = 270, 190, 28
    local rects = {}
    local total = n * w + (n - 1) * gap
    if total <= game.viewW - 40 then
        local x0, y = game.viewW / 2 - total / 2, game.viewH / 2 - h / 2 + 30
        for i = 1, n do rects[i] = { x = x0 + (i - 1) * (w + gap), y = y, w = w, h = h } end
    else -- narrow (portrait) screens: stack vertically
        w, h, gap = min(440, game.viewW - 40), 120, 16
        local y0 = game.viewH / 2 - (n * h + (n - 1) * gap) / 2 + 40
        for i = 1, n do rects[i] = { x = game.viewW / 2 - w / 2, y = y0 + (i - 1) * (h + gap), w = w, h = h } end
    end
    return rects
end

-- Settings rows: label on the left, slider/value on the right.
local SLIDER_W = 260

local function settingsRects(game)
    local items = game:menuItems()
    local w, h, gap = 560, 50, 12
    local top = game.viewH * 0.3
    local rects = {}
    for i = 1, #items do
        local r = { x = game.viewW / 2 - w / 2, y = top + (i - 1) * (h + gap), w = w, h = h }
        if items[i].kind == "slider" then
            r.slider = { x = r.x + w - SLIDER_W - 70, y = r.y + h / 2 - 5, w = SLIDER_W, h = 10 }
        end
        rects[i] = r
    end
    return rects
end

local function pauseButtonRect(game)
    return { x = game.viewW - 58, y = 18, w = 40, h = 40 }
end

-- Returns { kind, index } for the element under (x, y), or nil.
function UI.hitTest(game, x, y)
    local st = game.state
    if st == "playing" then
        if inside(pauseButtonRect(game), x, y) then return { kind = "pause" } end
    elseif st == "levelup" then
        for i, r in ipairs(cardRects(game)) do
            if inside(r, x, y) then return { kind = "choice", index = i } end
        end
    elseif st == "settings" then
        for i, r in ipairs(settingsRects(game)) do
            if inside(r, x, y) then
                local frac
                local sl = r.slider
                if sl and x >= sl.x - 20 then frac = math.max(0, math.min(1, (x - sl.x) / sl.w)) end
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

---------------------------------------------------------------- widgets

local function panel(r, selected, color)
    color = color or colors.player
    lg.setColor(colors.panel)
    lg.rectangle("fill", r.x, r.y, r.w, r.h, 8, 8)
    if selected then
        lg.setBlendMode("add")
        lg.setColor(color[1], color[2], color[3], 0.12)
        lg.rectangle("fill", r.x - 4, r.y - 4, r.w + 8, r.h + 8, 10, 10)
        lg.setBlendMode("alpha")
        lg.setColor(color)
        lg.setLineWidth(2.5)
    else
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.35)
        lg.setLineWidth(1.5)
    end
    lg.rectangle("line", r.x, r.y, r.w, r.h, 8, 8)
end

local function drawMenu(game)
    local items = game:menuItems()
    for i, r in ipairs(menuRects(game)) do
        local selected = i == game.menuIndex
        panel(r, selected)
        lg.setColor(selected and colors.text or colors.textDim)
        UI.text("normal", items[i].label, r.x, r.y + (r.h - UI.textHeight("normal")) / 2, "center", r.w)
    end
end

local function dim(game, a)
    lg.setColor(0, 0, 0, a or 0.6)
    lg.rectangle("fill", 0, 0, game.viewW, game.viewH)
end

local function bar(x, y, w, h, frac, color)
    lg.setColor(0, 0, 0, 0.55)
    lg.rectangle("fill", x, y, w, h, 3, 3)
    if frac > 0 then
        lg.setColor(color)
        lg.rectangle("fill", x, y, w * min(1, frac), h, 3, 3)
        lg.setBlendMode("add")
        lg.setColor(color[1], color[2], color[3], 0.25)
        lg.rectangle("fill", x, y - 2, w * min(1, frac), h + 4, 3, 3)
        lg.setBlendMode("alpha")
    end
    lg.setColor(1, 1, 1, 0.25)
    lg.setLineWidth(1)
    lg.rectangle("line", x, y, w, h, 3, 3)
end

---------------------------------------------------------------- screens

local function drawHUD(game)
    local p, w = game.player, game.viewW

    -- XP bar across the top edge
    local need = game:xpToNext(p.level)
    bar(0, 0, w, 8, p.xp / need, colors.xp)

    -- HP
    local hpFrac = p.hp / p.stats.maxHp
    local hpColor = colors.hp
    if hpFrac < 0.3 then
        local k = 0.6 + 0.4 * sin(love.timer.getTime() * 10)
        hpColor = { colors.hp[1], colors.hp[2] * k, colors.hp[3] * k }
    end
    bar(20, 22, 240, 18, hpFrac, hpColor)
    lg.setColor(colors.text)
    UI.text("small", string.format("%d / %d", math.ceil(p.hp), floor(p.stats.maxHp)), 20, 23, "center", 240)
    lg.setColor(colors.accent)
    UI.text("normal", "Level " .. p.level, 20, 46)

    -- Time (moved below the HP bar on narrow screens)
    local ty = w < 700 and 80 or 16
    lg.setColor(colors.text)
    centered("large", formatTime(game.time), ty, w)
    lg.setColor(colors.textDim)
    centered("small", "Ziel " .. formatTime(config.winTime), ty + UI.textHeight("large"), w)

    -- Kills
    lg.setColor(colors.text)
    UI.text("normal", "Kills " .. game.kills, w - 280, 26, "right", 200)
end

local function drawPauseButton(game)
    local r = pauseButtonRect(game)
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.6)
    lg.setLineWidth(1.5)
    lg.rectangle("line", r.x, r.y, r.w, r.h, 6, 6)
    lg.rectangle("fill", r.x + 13, r.y + 11, 5, 18)
    lg.rectangle("fill", r.x + 22, r.y + 11, 5, 18)
end

local function drawJoystick(input)
    local t = input.touch
    if not t then return end
    local R = input.JOYSTICK_RADIUS
    local c = colors.player
    lg.setColor(c[1], c[2], c[3], 0.25)
    lg.setLineWidth(2)
    lg.circle("line", t.ox, t.oy, R)
    local dx, dy = t.x - t.ox, t.y - t.oy
    local d = math.sqrt(dx * dx + dy * dy)
    if d > R then dx, dy = dx / d * R, dy / d * R end
    lg.setColor(c[1], c[2], c[3], 0.5)
    lg.circle("fill", t.ox + dx, t.oy + dy, 22)
end

local function drawMainMenu(game)
    local w, h = game.viewW, game.viewH
    glowText("title", config.title, h * 0.17, w, colors.player)
    lg.setColor(colors.textDim)
    centered("normal", "Überlebe 10 Minuten.", h * 0.17 + UI.textHeight("title") + 4, w)

    -- enemy legend
    local order = config.enemyOrder
    local spacing = 150
    local x0 = w / 2 - (#order - 1) * spacing / 2
    local y = h * 0.42
    for i, id in ipairs(order) do
        local def = config.enemies[id]
        local x = x0 + (i - 1) * spacing
        local rot = def.faceTarget and -math.pi / 2 or love.timer.getTime() * (def.spin or 0)
        Shapes.neon(def.shape, x, y - 6, def.radius, rot, def.color)
        lg.setColor(colors.textDim)
        UI.text("small", def.label, x - 60, y + 26, "center", 120)
    end

    drawMenu(game)

    lg.setColor(colors.textDim)
    centered("small", "Bewegen: WASD / Pfeiltasten / Stick / Touch   ·   Angriff: automatisch   ·   Pause: Esc / P / Start",
        h - 40, w)
end

local function drawLevelUp(game)
    dim(game, 0.65)
    local w, h = game.viewW, game.viewH
    local rects = cardRects(game)
    local top = rects[1] and rects[1].y or h / 2
    glowText("large", "LEVEL UP!", top - 110, w, colors.accent)
    lg.setColor(colors.textDim)
    centered("normal", "Wähle ein Upgrade", top - 60, w)

    local levels = game.player.upgradeLevels
    for i, r in ipairs(rects) do
        local u = game.choices[i]
        local selected = i == game.choiceIndex
        panel(r, selected, colors.accent)
        local pad = 16
        lg.setColor(colors.textDim)
        UI.text("small", tostring(i), r.x + pad, r.y + pad)
        lg.setColor(selected and colors.accent or colors.text)
        UI.text("normal", u.name, r.x + pad, r.y + pad + 22, "left", r.w - pad * 2)
        lg.setColor(colors.text)
        UI.text("small", u.desc, r.x + pad, r.y + r.h * 0.5, "left", r.w - pad * 2)
        local lvl = levels[u.id] or 0
        local stage = "Stufe " .. (lvl + 1) .. (u.maxLevel and (" / " .. u.maxLevel) or "")
        lg.setColor(colors.textDim)
        UI.text("small", stage, r.x + pad, r.y + r.h - pad - UI.textHeight("small"))
    end

    lg.setColor(colors.textDim)
    centered("small", "1–3 · Pfeiltasten + Enter · Klick / Tippen · Steuerkreuz + A", h - 40, w)
end

local function drawSettings(game)
    local w, h = game.viewW, game.viewH
    local items = game:menuItems()
    local values = game.settings
    glowText("large", "EINSTELLUNGEN", h * 0.13, w, colors.player)

    for i, r in ipairs(settingsRects(game)) do
        local item = items[i]
        local selected = i == game.menuIndex
        panel(r, selected)
        local ty = r.y + (r.h - UI.textHeight("normal")) / 2
        lg.setColor(selected and colors.text or colors.textDim)
        if item.kind == "button" then
            UI.text("normal", item.label, r.x, ty, "center", r.w)
        else
            UI.text("normal", item.label, r.x + 20, ty)
        end

        if item.kind == "slider" then
            local sl, v = r.slider, values[item.id]
            local muted = values.mute
            bar(sl.x, sl.y, sl.w, sl.h, v, muted and colors.textDim or colors.player)
            lg.setColor(colors.text)
            lg.circle("fill", sl.x + sl.w * v, sl.y + sl.h / 2, selected and 9 or 7)
            UI.text("normal", string.format("%d %%", math.floor(v * 100 + 0.5)), sl.x + sl.w + 10, ty, "right", 58)
        elseif item.kind == "toggle" then
            local on = values[item.id]
            lg.setColor(on and colors.hp or colors.textDim)
            UI.text("normal", on and "An" or "Aus", r.x, ty, "right", r.w - 20)
        end
    end

    lg.setColor(colors.textDim)
    centered("small", "Hoch/Runter: wählen   ·   Links/Rechts: ändern   ·   Enter: umschalten   ·   Esc: zurück",
        h - 40, w)
end

local function drawStats(game, y)
    local p = game.player
    lg.setColor(colors.text)
    centered("normal", string.format("Zeit %s   ·   Level %d   ·   Kills %d",
        formatTime(game.time), p.level, game.kills), y, game.viewW)
end

local function drawEnd(game, title, color)
    dim(game, 0.6)
    local h = game.viewH
    glowText("title", title, h * 0.2, game.viewW, color)
    drawStats(game, h * 0.2 + UI.textHeight("title") + 16)
    drawMenu(game)
end

function UI.draw(game, input)
    local st = game.state
    if st == "menu" then
        drawMainMenu(game)
        return
    elseif st == "settings" and game.settingsReturn == "menu" then
        dim(game, 0.35)
        drawSettings(game)
        return
    end

    drawHUD(game)

    local p = game.player
    if p.hurtFlash > 0 then
        lg.setColor(colors.hp[1], colors.hp[2], colors.hp[3], p.hurtFlash * 0.5)
        lg.rectangle("fill", 0, 0, game.viewW, game.viewH)
    end

    if st == "playing" then
        drawPauseButton(game)
        drawJoystick(input)
    elseif st == "levelup" then
        drawLevelUp(game)
    elseif st == "paused" then
        dim(game, 0.6)
        glowText("title", "PAUSE", game.viewH * 0.16, game.viewW, colors.player)
        drawMenu(game)
    elseif st == "settings" then
        dim(game, 0.6)
        drawSettings(game)
    elseif st == "gameover" then
        drawEnd(game, "GAME OVER", colors.hp)
    elseif st == "victory" then
        drawEnd(game, "ÜBERLEBT!", colors.xp)
    end
end

return UI
