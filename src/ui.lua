-- HUD, menus, upgrade cards and overlays (screen space, virtual units).
-- Presentation only: animation state lives here and is driven by UI.update
-- and UI.event; the game state is read, never changed.
local config = require("src.config")
local Shapes = require("src.shapes")
local Font = require("src.font")
local Tween = require("src.tween")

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

local function centered(key, str, y, w)
    UI.text(key, str, 0, y, "center", w)
end

-- Chromatic split title: magenta/cyan offsets plus the main color.
local function glowText(key, str, y, w, color)
    lg.setBlendMode("add")
    lg.setColor(colors.magenta[1], colors.magenta[2], colors.magenta[3], 0.45)
    UI.text(key, str, -2, y, "center", w)
    lg.setColor(colors.player[1], colors.player[2], colors.player[3], 0.45)
    UI.text(key, str, 2, y, "center", w)
    lg.setBlendMode("alpha")
    lg.setColor(color)
    centered(key, str, y, w)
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
    return string.format("%02d:%02d", floor(t / 60), floor(t % 60))
end

local function inside(r, x, y)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local function mix(a, b, k)
    return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

---------------------------------------------------------------- layout

local function menuRects(game)
    local items = game:menuItems()
    if not items or game.state == "settings" then return {} end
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
    local w, h, gap = 250, 300, 26
    local rects = {}
    local total = n * w + (n - 1) * gap
    if total <= game.viewW - 40 then
        local x0, y = game.viewW / 2 - total / 2, game.viewH / 2 - h / 2 + 40
        for i = 1, n do rects[i] = { x = x0 + (i - 1) * (w + gap), y = y, w = w, h = h } end
    else -- narrow (portrait) screens: compact cards stacked vertically
        w, h, gap = min(440, game.viewW - 40), 120, 16
        local y0 = game.viewH / 2 - (n * h + (n - 1) * gap) / 2 + 40
        for i = 1, n do rects[i] = { x = game.viewW / 2 - w / 2, y = y0 + (i - 1) * (h + gap), w = w, h = h } end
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
    for i = 1, #items do
        local g = items[i].kind == "button" and "button" or (items[i].group or "audio")
        if g ~= group then
            y = y + (g == "button" and 14 or 26)
            group = g
        end
        local r = { x = game.viewW / 2 - w / 2, y = y, w = w, h = h, group = g }
        if items[i].kind == "slider" then
            r.slider = { x = r.x + w - SLIDER_W - 70, y = r.y + h / 2 - 6, w = SLIDER_W, h = 12 }
        end
        rects[i] = r
        y = y + h + gap
    end
    return rects
end

local function pauseButtonRect(game)
    return { x = game.viewW - 56, y = 16, w = 40, h = 40 }
end

-- Returns { kind, index, frac } for the element under (x, y), or nil.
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

local anim = {
    state = nil,
    stateTime = 0,
    time = 0,
    dim = Tween.spring(0, 120, 22),
    hudY = Tween.spring(-90, 140, 17),
    banner = Tween.spring(0, 260, 14),
    levelPop = Tween.spring(1, 300, 12),
    killPop = Tween.spring(1, 400, 14),
    buttons = {},
    cards = {},
    choices = nil,
    chosenId = nil,
    outro = nil,
    hpShown = 1, hpLag = 1, lagDelay = 0,
    xpShown = 0, xpLevel = 1, xpFlash = 0,
}

local DIM = { menu = 0, playing = 0, levelup = 0.72, paused = 0.66, gameover = 0.62, victory = 0.55 }

local function enterButtons(n)
    anim.buttons = {}
    for i = 1, n do
        local b = { sel = Tween.spring(0, 220, 20), off = Tween.spring(36 + i * 16, 150, 16) }
        b.off.target = 0
        anim.buttons[i] = b
    end
end

local function enterCards(n)
    anim.cards = {}
    for i = 1, n do
        local c = { y = Tween.spring(520 + i * 70, 120, 13), rot = Tween.spring((i - (n + 1) / 2) * 0.6, 110, 11),
                    hover = Tween.spring(0, 260, 20) }
        c.y.target, c.rot.target = 0, 0
        anim.cards[i] = c
    end
end

local function onEnter(game, new, old)
    anim.stateTime = 0
    local items = game:menuItems()
    enterButtons(items and #items or 0)
    if new == "levelup" then
        anim.banner:set(0.2)
        anim.banner.target = 1
    elseif new == "gameover" or new == "victory" then
        anim.banner:set(0)
        anim.banner.target = 1
    end
    if (new == "playing" or new == "levelup") and (old == "menu" or old == "gameover" or old == "victory" or old == nil) then
        anim.hudY:set(-90)
    end
end

local function startOutro()
    if not anim.choices then return end
    local chosen
    for i, u in ipairs(anim.choices) do
        if u.id == anim.chosenId then chosen = i end
    end
    anim.outro = { choices = anim.choices, cards = anim.cards, chosen = chosen, t = 0,
                   levels = anim.outroLevels }
    anim.choices = nil
end

function UI.event(name, a)
    if name == "levelup" then
        anim.levelPop:kick(9)
    elseif name == "kill" then
        anim.killPop:kick(3)
    elseif name == "pickup" then
        anim.xpFlash = 1
    elseif name == "upgrade" then
        anim.chosenId = a and a.id
    end
end

function UI.update(dt, game)
    anim.time = anim.time + dt
    anim.stateTime = anim.stateTime + dt

    local st = game.state
    if st ~= anim.state then
        if anim.state == "levelup" then startOutro() end
        onEnter(game, st, anim.state)
        anim.state = st
    end

    -- new set of choices (also when several level-ups are queued)
    if st == "levelup" and game.choices ~= anim.choices then
        if anim.choices then startOutro() end
        anim.choices = game.choices
        local levels = {}
        for k, v in pairs(game.player.upgradeLevels) do levels[k] = v end
        anim.outroLevels = levels
        enterCards(#game.choices)
    end

    local dimTarget = DIM[st] or 0
    if st == "settings" then dimTarget = game.settingsReturn == "menu" and 0.3 or 0.7 end
    anim.dim.target = dimTarget
    anim.dim:update(dt)
    anim.hudY.target = (st == "menu" or (st == "settings" and game.settingsReturn == "menu")) and -90 or 0
    anim.hudY:update(dt)
    anim.banner:update(dt)
    anim.levelPop:update(dt)
    anim.killPop:update(dt)

    for i, b in ipairs(anim.buttons) do
        b.sel.target = (i == game.menuIndex) and 1 or 0
        b.sel:update(dt)
        b.off:update(dt)
    end
    for i, c in ipairs(anim.cards) do
        c.hover.target = (i == game.choiceIndex) and 1 or 0
        c.y:update(dt)
        c.rot:update(dt)
        c.hover:update(dt)
    end
    if anim.outro then
        anim.outro.t = anim.outro.t + dt
        if anim.outro.t > 0.45 then anim.outro = nil end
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
    local xpFrac = p.xp / game:xpToNext(p.level)
    if p.level ~= anim.xpLevel then
        anim.xpLevel = p.level
        anim.xpShown = 0
    end
    anim.xpShown = Tween.approach(anim.xpShown, xpFrac, 12, dt)
    anim.xpFlash = max(0, anim.xpFlash - dt * 4)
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

local function dim(game)
    local a = anim.dim.x
    if a <= 0.003 then return end
    lg.setColor(0.01, 0.005, 0.03, a)
    lg.rectangle("fill", 0, 0, game.viewW, game.viewH)
end

---------------------------------------------------------------- upgrade icons

local function drawIcon(id, x, y, s, c, t)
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
    elseif id == "multishot" then
        for k = -1, 1 do
            local a = -pi / 2 + k * 0.45
            Shapes.draw("line", "triangle", x + cos(a) * s * 0.55, y + s * 0.3 + sin(a) * s * 0.55, s * 0.28, a)
        end
        lg.circle("fill", x, y + s * 0.35, 3)
    elseif id == "range" then
        local p = (t * 0.8) % 1
        lg.circle("line", x, y, s * 0.9, 28)
        lg.setColor(c[1], c[2], c[3], 1 - p)
        lg.circle("line", x, y, s * (0.3 + 0.6 * p), 28)
        lg.setColor(c)
        lg.circle("fill", x, y, 3.5)
    else -- maxhp
        local a, b = s * 0.28, s * 0.85
        lg.polygon("line", x - a, y - b, x + a, y - b, x + a, y - a, x + b, y - a, x + b, y + a, x + a, y + a,
            x + a, y + b, x - a, y + b, x - a, y + a, x - b, y + a, x - b, y - a, x - a, y - a)
    end
end

---------------------------------------------------------------- upgrade cards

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

local function rarityOf(u, level)
    if u.maxLevel and level + 1 >= u.maxLevel then return "legendary" end
    return u.rarity or "common"
end

local function drawCard(r, u, level, index, a, alpha, extraScale)
    local key = rarityOf(u, level)
    local rar = config.rarity[key]
    local rc = rar.color
    local hover = a.hover.x
    local t = anim.time
    local w, h = r.w, r.h
    local compact = h < 150

    lg.push()
    lg.translate(r.x + w / 2, r.y + h / 2 + a.y.x - hover * 14)
    lg.rotate(a.rot.x + sin(t * 1.3 + index) * 0.006 * (1 - hover))
    local sc = (1 + hover * 0.05) * (extraScale or 1)
    lg.scale(sc, sc)

    local x, y = -w / 2, -h / 2
    -- outer glow, stronger for higher rarity and when selected
    local tier = ({ common = 0, rare = 1, epic = 2, legendary = 3 })[key]
    lg.setBlendMode("add")
    local pulse = key == "legendary" and (0.5 + 0.5 * sin(t * 4)) or 0
    lg.setColor(rc[1], rc[2], rc[3], (0.05 + tier * 0.03 + hover * 0.12 + pulse * 0.08) * alpha)
    lg.polygon("fill", chamfer(x - 8, y - 8, w + 16, h + 16, 14))
    lg.setBlendMode("alpha")

    local pc = colors.panel
    lg.setColor(pc[1], pc[2], pc[3], 0.97 * alpha)
    lg.polygon("fill", chamfer(x, y, w, h, 10))

    -- rarity band
    local bandH = compact and 22 or 26
    lg.setColor(rc[1], rc[2], rc[3], 0.9 * alpha)
    lg.polygon("fill", x + 10, y, x + w - 10, y, x + w, y + 10, x + w, y + bandH, x, y + bandH, x, y + 10)
    lg.setColor(0.04, 0.03, 0.1, alpha)
    local by = y + (bandH - UI.textHeight("small")) / 2
    UI.text("small", tostring(index), x + 12, by)
    UI.text("small", rar.label, x, by, "right", w - 12)

    lg.setColor(rc[1], rc[2], rc[3], alpha)
    lg.setLineWidth(2 + hover)
    lg.polygon("line", chamfer(x, y, w, h, 10))

    -- travelling light along the border (rare and above)
    if tier >= 1 then
        lg.setBlendMode("add")
        for k = 0, tier - 1 do
            local p = t * 0.25 + k / tier + index * 0.13
            for tail = 0, 5 do
                local px, py = perimeterPoint(w, h, p - tail * 0.006)
                lg.setColor(1, 1, 1, (1 - tail / 6) * 0.6 * alpha)
                lg.circle("fill", px, py, 3 - tail * 0.35, 8)
            end
        end
        lg.setBlendMode("alpha")
    end
    -- sparkles (epic and legendary)
    if tier >= 2 then
        lg.setBlendMode("add")
        for k = 1, tier * 2 do
            local ph = t * 1.3 + k * 1.7 + index
            local tw = max(0, sin(ph * 2.1))
            local px, py = perimeterPoint(w + 18, h + 18, k / (tier * 2) + t * 0.03)
            lg.setColor(rc[1], rc[2], rc[3], tw * alpha)
            Shapes.draw("fill", "diamond", px, py, 2 + tw * 3, 0)
        end
        lg.setBlendMode("alpha")
    end

    local stageText
    if u.maxLevel then stageText = "Stufe " .. (level + 1) .. "/" .. u.maxLevel else stageText = "Stufe " .. (level + 1) end

    if compact then
        drawIcon(u.id, x + 42, y + bandH + (h - bandH) / 2, 20, rc, t)
        lg.setColor(colors.text[1], colors.text[2], colors.text[3], alpha)
        UI.text("normal", u.name, x + 80, y + bandH + 12, "left", w - 96)
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], alpha)
        UI.text("small", u.desc, x + 80, y + bandH + 40, "left", w - 96)
        UI.text("small", stageText, x, y + h - 20, "right", w - 14)
    else
        local iy = y + bandH + 54
        lg.setBlendMode("add")
        lg.setColor(rc[1], rc[2], rc[3], 0.08 * alpha)
        lg.circle("fill", 0, iy, 44, 24)
        lg.setBlendMode("alpha")
        drawIcon(u.id, 0, iy, 26, { rc[1], rc[2], rc[3], alpha }, t)

        lg.setColor(colors.text[1], colors.text[2], colors.text[3], alpha)
        UI.text("normal", u.name, x + 14, y + bandH + 112, "center", w - 28)
        lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], alpha)
        UI.text("small", u.desc, x + 18, y + bandH + 172, "center", w - 36)

        -- stage pips
        local py = y + h - 30
        if u.maxLevel then
            local n, size, gap = u.maxLevel, 10, 6
            local px = -(n * size + (n - 1) * gap) / 2
            for i = 1, n do
                local cx = px + (i - 1) * (size + gap)
                if i <= level then
                    lg.setColor(rc[1], rc[2], rc[3], alpha)
                    lg.rectangle("fill", cx, py, size, size)
                elseif i == level + 1 then
                    local blink = 0.5 + 0.5 * sin(t * 8)
                    lg.setColor(1, 1, 1, (0.4 + 0.6 * blink) * alpha)
                    lg.rectangle("fill", cx, py, size, size)
                else
                    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], 0.6 * alpha)
                    lg.setLineWidth(1)
                    lg.rectangle("line", cx, py, size, size)
                end
            end
        else
            lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], alpha)
            UI.text("small", stageText, x, py, "center", w)
        end
    end
    lg.pop()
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

local function drawLevelUp(game)
    local w, h = game.viewW, game.viewH
    local rects = cardRects(game)
    local top = rects[1] and rects[1].y or h / 2
    local b = anim.banner.x
    drawRays(w / 2, top - 70, colors.accent, min(1, anim.stateTime * 2), anim.time)

    lg.push()
    lg.translate(w / 2, top - 82)
    lg.scale(b, b)
    lg.translate(-w / 2, 0)
    glowText("large", "Level up!", -UI.textHeight("large") / 2, w, colors.accent)
    lg.pop()
    lg.setColor(colors.textDim)
    centered("small", "Wähle ein Upgrade", top - 44, w)

    local levels = game.player.upgradeLevels
    for i, r in ipairs(rects) do
        local a = anim.cards[i]
        if a then drawCard(r, game.choices[i], levels[game.choices[i].id] or 0, i, a, 1) end
    end

    lg.setColor(colors.textDim)
    centered("small", "1-3 · Pfeiltasten + Enter · Klick / Tippen · Steuerkreuz + A", h - 34, w)
end

-- After a pick: the chosen card swells and fades, the others fall away.
local function drawOutro(game)
    local o = anim.outro
    if not o or not o.cards then return end
    local k = o.t / 0.45
    local saved = game.choices
    game.choices = o.choices -- layout only
    local rects = cardRects(game)
    game.choices = saved
    for i, r in ipairs(rects) do
        local a = o.cards[i]
        if a then
            local u = o.choices[i]
            local lvl = (o.levels and o.levels[u.id]) or 0
            if i == o.chosen then
                drawCard(r, u, lvl, i, a, (1 - k) ^ 1.5, 1 + Tween.outCubic(k) * 0.25)
            else
                local y0 = a.y.x
                a.y.x = y0 + 500 * k * k -- temporary offset, restored below
                drawCard(r, u, lvl, i, a, (1 - k) ^ 2 * 0.8)
                a.y.x = y0
            end
        end
    end
end

---------------------------------------------------------------- HUD

local function drawHUD(game)
    local p, w = game.player, game.viewW
    lg.push()
    lg.translate(0, anim.hudY.x)

    -- level badge
    local bs = anim.levelPop.x
    local bx, by = 40, 38
    Shapes.neon("hexagon", bx, by, 22 * bs, pi / 6, colors.accent, 1, 2.5)
    lg.setColor(colors.text)
    UI.textCentered("normal", tostring(p.level), bx, by, bs)

    -- HP bar with delayed damage chunk and segment ticks
    local hx, hy, hw, hh = 72, 20, 210, 16
    local hpColor = colors.hp
    if anim.hpShown < 0.3 then
        local k = 0.65 + 0.35 * sin(anim.time * 10)
        hpColor = { colors.hp[1], colors.hp[2] * k, colors.hp[3] * k }
    end
    bar(hx, hy, hw, hh, anim.hpShown, hpColor, anim.hpLag)
    lg.setColor(0, 0, 0, 0.45)
    local seg = 25 / p.stats.maxHp
    local s = seg
    while s < 0.999 do
        lg.rectangle("fill", hx + hw * s, hy, 1, hh)
        s = s + seg
    end
    lg.setColor(colors.text)
    UI.text("small", string.format("%d/%d", math.ceil(p.hp), floor(p.stats.maxHp)), hx, hy + 2, "right", hw - 6)

    -- XP bar
    local xc = colors.xp
    local fl = anim.xpFlash
    bar(hx, hy + 22, hw, 7, anim.xpShown, { xc[1] + (1 - xc[1]) * fl, xc[2], xc[3] + (1 - xc[3]) * fl })

    -- timer: biggest element; last minute pulses gold
    local narrow = w < 700
    local ty = narrow and 76 or 12
    local remaining = config.winTime - game.time
    local tc = colors.text
    local ts = 1
    if remaining < 60 then
        local k = 0.5 + 0.5 * sin(anim.time * 6)
        tc = mix(colors.text, colors.accent, k)
        ts = 1 + 0.04 * k
    end
    lg.setColor(tc)
    UI.textCentered("large", formatTime(game.time), w / 2, ty + UI.textHeight("large") / 2, ts)
    local pw = 150
    local px, py = w / 2 - pw / 2, ty + UI.textHeight("large") + 8
    lg.setColor(1, 1, 1, 0.15)
    lg.rectangle("fill", px, py, pw, 3)
    lg.setColor(colors.player)
    lg.rectangle("fill", px, py, pw * min(1, game.time / config.winTime), 3)

    -- kills with a small enemy glyph
    local kp = anim.killPop.x
    local kx = w - 78
    lg.setColor(colors.text)
    local label = tostring(game.kills)
    local lw = UI.textWidth("normal", label) * kp
    UI.textCentered("normal", label, kx - lw / 2, 36, kp)
    local ec = config.enemies.grunt.color
    lg.setColor(ec)
    lg.setLineWidth(2)
    lg.circle("line", kx - lw - 16, 36, 7, 12)
    lg.line(kx - lw - 21, 31, kx - lw - 11, 41)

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
    if frac >= 0.3 or p.hp <= 0 then return end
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

---------------------------------------------------------------- screens

local function drawMainMenu(game)
    local w, h = game.viewW, game.viewH
    local t = anim.time
    local intro = Tween.outBack(min(1, anim.stateTime / 0.6))
    waveTitle("title", config.title, h * 0.13 - (1 - intro) * 60, w, colors.player, t, 4)

    local blink = 0.6 + 0.4 * sin(t * 2.5)
    lg.setColor(colors.textDim[1], colors.textDim[2], colors.textDim[3], blink)
    centered("normal", "Überlebe 10 Minuten", h * 0.13 + UI.textHeight("title") + 22, w)

    local order = config.enemyOrder
    local spacing = 150
    local x0 = w / 2 - (#order - 1) * spacing / 2
    local y = h * 0.4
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
    centered("small", "WASD / Pfeile / Stick / Touch · Angriff automatisch · Pause Esc / P / Start", h - 34, w)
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
            UI.text("normal", item.label, r.x + 18, ty)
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

local function drawEnd(game, title, color)
    local w, h = game.viewW, game.viewH
    local p = game.player
    dropTitle(game, title, color, h * 0.18)
    local k = Tween.outCubic(min(1, max(0, anim.stateTime - 0.4) / 1.0))
    local y = h * 0.18 + UI.textHeight("title") + 30
    lg.setColor(colors.text[1], colors.text[2], colors.text[3], min(1, k * 2))
    centered("normal", string.format("Zeit %s  ·  Level %d  ·  Kills %d",
        formatTime(game.time * k), floor(p.level * k + 0.5), floor(game.kills * k + 0.5)), y, w)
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

    drawLowHpVignette(game)
    drawHUD(game)
    if st == "playing" then
        drawPauseButton(game)
        drawJoystick(input)
    end
    drawOutro(game)
    dim(game)

    if st == "levelup" then
        drawLevelUp(game)
    elseif st == "paused" then
        waveTitle("title", "Pause", game.viewH * 0.16, game.viewW, colors.player, anim.time, 3)
        drawButtons(game)
    elseif st == "settings" then
        drawSettings(game)
    elseif st == "gameover" then
        drawEnd(game, "Game over", colors.hp)
    elseif st == "victory" then
        drawEnd(game, "Überlebt!", colors.xp)
    end
end

return UI
