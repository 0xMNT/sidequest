-- Main menu presentation: flowing backdrop, floating shapes, dust, the energy core
-- motif, the logo, page transitions and the shared button widget (also used by the
-- pause, settings and end screens). Reads game state only; never changes it.
local config = require("src.config")
local Font = require("src.font")
local Typo = require("src.typo")
local Tween = require("src.tween")
local Post = require("src.post")

local lg = love.graphics
local sin, cos, pi, min, max, abs, floor, exp = math.sin, math.cos, math.pi, math.min, math.max, math.abs, math.floor, math.exp

local Menu = {}

---------------------------------------------------------------- palette

local P = {
    cyan    = { 0.32, 0.92, 1.00 },
    teal    = { 0.18, 0.78, 0.82 },
    violet  = { 0.55, 0.42, 1.00 },
    magenta = { 1.00, 0.38, 0.84 },
    gold    = { 1.00, 0.80, 0.36 },
    ink     = { 0.04, 0.035, 0.11 },
    text    = { 0.93, 0.94, 1.00 },
    dim     = { 0.62, 0.62, 0.84 },
}
Menu.palette = P

local function mix(a, b, k)
    return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

local function clamp01(x) return x < 0 and 0 or (x > 1 and 1 or x) end
local function smooth(x) x = clamp01(x); return x * x * (3 - 2 * x) end

---------------------------------------------------------------- resources

local glowImg -- radial falloff, drawn additively for soft light
local sheen   -- unit quad, white at the top fading to transparent

local function buildGlow()
    local n = 64
    local data = love.image.newImageData(n, n)
    for y = 0, n - 1 do
        for x = 0, n - 1 do
            local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
            local d = math.sqrt(dx * dx + dy * dy)
            local a = clamp01(1 - d)
            data:setPixel(x, y, 1, 1, 1, a * a * a)
        end
    end
    glowImg = lg.newImage(data)
    glowImg:setFilter("linear", "linear")
    -- fades out to the bottom and towards both sides (no hard edges at the corners)
    local v = {}
    local top = { { 0, 0 }, { 0.1, 1 }, { 0.9, 1 }, { 1, 0 } }
    for i = 1, 3 do
        local a, b = top[i], top[i + 1]
        for _, q in ipairs({ { a[1], 0, a[2] }, { b[1], 0, b[2] }, { b[1], 1, 0 }, { a[1], 0, a[2] }, { b[1], 1, 0 }, { a[1], 1, 0 } }) do
            v[#v + 1] = { q[1], q[2], 0, 0, 1, 1, 1, q[3] }
        end
    end
    sheen = lg.newMesh(v, "triangles", "static")
end

local function glow(x, y, r, c, a, sx)
    local iw = glowImg:getWidth()
    lg.setColor(c[1], c[2], c[3], a)
    lg.draw(glowImg, x, y, 0, 2 * r * (sx or 1) / iw, 2 * r / iw, iw / 2, iw / 2)
end

---------------------------------------------------------------- scene state

local S = {
    time = 0,
    seen = false,          -- menu was shown at least once (boot intro)
    introT = 0,            -- time since the menu (re)appeared
    amount = 0,            -- 1 = menu scene fully covers the game
    outro = nil,           -- { t, from = { x, y, r } } while flying into the game
    page = nil,
    pageT = 0,
    parallax = { x = 0, y = 0 },
    pulseAge = -1,
    nextPulse = 3.5,
    shapes = {},
    dust = {},
    buttons = {},
    sceneK = Tween.spring(0, 90, 16),   -- motif presence (shrinks on settings pages)
    logoK = Tween.spring(0, 120, 16),   -- logo presence
}

local function rand(a, b) return a + love.math.random() * (b - a) end

local SHAPE_KINDS = { 3, 4, 6, 4, 3 }

local function spawnShape(w, h, anywhere)
    local depth = ({ 0.35, 0.6, 1.0 })[love.math.random(1, 3)]
    local c = ({ P.violet, P.cyan, P.magenta, P.violet })[love.math.random(1, 4)]
    return {
        x = rand(-40, w + 40), y = anywhere and rand(-40, h + 40) or h + 70,
        vx = rand(-4, 4), vy = -rand(3, 9) * (0.5 + depth),
        r = rand(8, 34) * (0.55 + depth * 0.7), rot = rand(0, 2 * pi), spin = rand(-0.25, 0.25),
        sides = SHAPE_KINDS[love.math.random(1, #SHAPE_KINDS)], depth = depth, color = c,
        alpha = rand(0.07, 0.16) * (0.5 + depth * 0.6), filled = love.math.random() < 0.25,
    }
end

local function spawnDust(w, h, anywhere)
    return {
        x = rand(0, w), y = anywhere and rand(0, h) or h + 5,
        vy = -rand(4, 14), sway = rand(4, 16), phase = rand(0, 2 * pi),
        size = rand(0.8, 2.0), tw = rand(0.6, 2.0), depth = rand(0.3, 1),
    }
end

function Menu.load()
    buildGlow()
end

---------------------------------------------------------------- layout

-- Positions of logo, motif and buttons for the main menu pages.
function Menu.layout(game)
    local w, h = game.viewW, game.viewH
    local L = {}
    L.wide = w / h >= 1.3
    if L.wide then
        local col = max(250, min(w * 0.3, w * 0.5 - 200))
        L.col = col
        L.logo = { x = col, y = h * 0.24, maxW = 2 * col - 40 }
        L.motif = { x = min(w * 0.69, w - h * 0.32), y = h * 0.5, r = h * 0.25 }
        L.buttonsY, L.buttonW = h * 0.47, 300
    else
        L.col = w / 2
        L.logo = { x = w / 2, y = h * 0.14, maxW = w - 40 }
        L.motif = { x = w / 2, y = h * 0.395, r = min(w * 0.36, h * 0.15) }
        L.buttonsY, L.buttonW = h * 0.6, min(300, w - 60)
    end
    return L
end

-- Button rectangles for the current menu page.
function Menu.buttonRects(game)
    local items = game:menuItems() or {}
    local L = Menu.layout(game)
    local rects, y = {}, L.buttonsY
    for i, it in ipairs(items) do
        local h = it.primary and 62 or 50
        rects[i] = { x = L.col - L.buttonW / 2, y = y, w = L.buttonW, h = h }
        y = y + h + 12
    end
    return rects
end

---------------------------------------------------------------- button widget

local FACE = {
    primary   = { idle = { 0.09, 0.38, 0.46 }, focus = { 0.36, 0.93, 0.97 }, alpha = 1,
                  textIdle = { 0.80, 0.97, 1.00 }, textFocus = { 0.03, 0.06, 0.15 } },
    secondary = { idle = { 0.10, 0.09, 0.20 }, focus = { 0.46, 0.36, 0.95 }, alpha = 0.86,
                  textIdle = { 0.64, 0.64, 0.86 }, textFocus = { 1.00, 1.00, 1.00 } },
    danger    = { idle = { 0.10, 0.09, 0.20 }, focus = { 0.95, 0.30, 0.45 }, alpha = 0.86,
                  textIdle = { 0.64, 0.64, 0.86 }, textFocus = { 1.00, 1.00, 1.00 } },
}

local function rrect(mode, x, y, w, h, r)
    lg.rectangle(mode, x, y, w, h, r, r, 8)
end

-- Draws a raised button. o: sel (0..1 focus), press (0..1), alpha, primary, style,
-- detail (small right-aligned text), font, marker (focus chevron, default on).
function Menu.button(x, y, w, h, label, o)
    o = o or {}
    local s, a = clamp01(o.sel or 0), o.alpha or 1
    if a <= 0.004 then return end
    local press = o.press or 0
    local pal = FACE[o.style or (o.primary and "primary" or "secondary")]
    local k = 1 + 0.04 * s - 0.035 * press
    local cx, cy = x + w / 2, y + h / 2
    w, h = w * k, h * k
    x, y = cx - w / 2, cy - h / 2
    local rad = min(12, h * 0.26)
    local depth = 5
    local push = press * 3

    -- soft drop shadow
    lg.setColor(0, 0, 0, 0.25 * a)
    rrect("fill", x + 1, y + depth + 4, w, h, rad + 2)
    -- focus glow (only the selected button lights up)
    local face = mix(pal.idle, pal.focus, s)
    if s > 0.01 then
        lg.setBlendMode("add")
        glow(cx, cy + 2, max(w, h) * 0.62, face, 0.22 * s * a, 1)
        lg.setColor(face[1], face[2], face[3], 0.12 * s * a)
        rrect("fill", x - 5 * s, y - 5 * s, w + 10 * s, h + 10 * s, rad + 5 * s)
        lg.setBlendMode("alpha")
    end
    -- lip (depth) and face
    local fa = pal.alpha + (1 - pal.alpha) * s
    lg.setColor(face[1] * 0.45, face[2] * 0.45, face[3] * 0.5, fa * a)
    rrect("fill", x, y + depth, w, h, rad)
    lg.setColor(face[1], face[2], face[3], fa * a)
    rrect("fill", x, y + push, w, h, rad)
    -- top sheen: soft vertical gradient
    lg.setColor(1, 1, 1, (0.07 + 0.16 * s) * a)
    lg.draw(sheen, x + 3, y + push + 1.5, 0, w - 6, h * 0.55)
    lg.setColor(1, 1, 1, (0.08 + 0.22 * s) * a)
    lg.setLineWidth(1)
    rrect("line", x + 0.5, y + push + 0.5, w - 1, h - 1, rad)

    local font = o.font or (o.primary and "heading" or "button")
    local tc = mix(pal.textIdle, pal.textFocus, s)
    local ty = y + push + (h - Typo.height(font)) / 2
    if o.detail then
        lg.setColor(tc[1], tc[2], tc[3], a)
        Typo.text(font, label, x + 22, ty)
        lg.setColor(tc[1], tc[2], tc[3], a * 0.7)
        Typo.text("small", o.detail, x, y + push + (h - Typo.height("small")) / 2, "right", w - 22)
    else
        lg.setColor(tc[1], tc[2], tc[3], a)
        Typo.text(font, label, x, ty, "center", w)
    end

    -- focus chevron outside the button: clear focus for controller navigation
    if o.marker ~= false and s > 0.02 then
        local mx = x - 14 - (1 - s) * 16 + sin(S.time * 5) * 2
        local my = cy + push / 2
        lg.setColor(face[1], face[2], face[3], s * a)
        lg.polygon("fill", mx - 6, my - 7, mx + 3, my, mx - 6, my + 7)
    end
end

---------------------------------------------------------------- update

local function currentPage(game)
    if game.state == "menu" then return game.menuPage == "play" and "play" or "main" end
    if game.state == "settings" and game.settingsReturn == "menu" then
        return game.settingsPage == "controls" and "controls" or "settings"
    end
    return nil
end

local function enterButtons(n)
    S.buttons = {}
    for i = 1, n do
        local b = { sel = Tween.spring(0, 240, 20), off = Tween.spring(26, 150, 15), press = Tween.spring(0, 420, 18),
                    delay = (i - 1) * 0.06, a = 0 }
        S.buttons[i] = b
    end
end

-- Menu-relevant presentation events (button press feedback).
function Menu.event(name, game)
    if (name == "menu_confirm" or name == "start") and S.buttons[game.menuIndex] then
        S.buttons[game.menuIndex].press:kick(14)
    end
end

function Menu.update(dt, game, settings)
    S.time = S.time + dt
    local w, h = game.viewW, game.viewH
    local page = currentPage(game)

    -- leaving the menu: fly the motif into the player ship
    if page then
        if S.outro then S.outro = nil end
        if not S.page then
            S.introT = 0
            if not S.seen then S.amount = 0 end
            S.seen = true
            S.sceneK:set(0)
            S.logoK:set(0)
        end
        S.amount = min(1, S.amount + dt / (S.introT < 2 and 1.4 or 0.4))
    elseif S.page and (game.state == "playing" or game.state == "shop") then
        local L = Menu.layout(game)
        S.outro = { t = 0, from = { x = L.motif.x + S.parallax.x * 8, y = L.motif.y, r = L.motif.r * S.sceneK.x } }
    end
    if not page then
        if S.outro then
            S.outro.t = S.outro.t + dt
            S.amount = 1 - smooth(S.outro.t / 1.0)
            if S.outro.t >= 1.0 then S.outro = nil; S.amount = 0 end
        else
            S.amount = 0
        end
    end

    if page ~= S.page then
        if page then
            local items = game:menuItems()
            enterButtons(items and #items or 0)
            if page == "main" and (S.page == nil) then
                for _, b in ipairs(S.buttons) do b.delay = b.delay + 0.95 end
            end
        end
        S.page, S.pageT = page, 0
    end
    S.introT = S.introT + dt
    S.pageT = S.pageT + dt

    -- motif and logo presence per page
    local onMain = page == "main" or page == "play"
    if page and S.introT > 0.25 then S.sceneK.target = onMain and 1 or 0.3 end
    S.sceneK:update(dt)
    S.logoK.target = onMain and 1 or 0
    S.logoK:update(dt)

    for i, b in ipairs(S.buttons) do
        b.sel.target = (i == game.menuIndex) and 1 or 0
        b.sel:update(dt)
        b.press.target = 0
        b.press:update(dt)
        if b.delay > 0 then
            b.delay = b.delay - dt
        else
            b.off.target = 0
            b.off:update(dt)
            b.a = min(1, b.a + dt * 4)
        end
    end

    -- pointer parallax (mouse), with a slow autonomous drift
    local px, py = 0, 0
    if love.mouse and love.window.hasMouseFocus and love.window.hasMouseFocus() then
        local mx, my = love.mouse.getPosition()
        local sw, sh = lg.getDimensions()
        px, py = (mx / sw - 0.5) * 2, (my / sh - 0.5) * 2
    end
    px = px + sin(S.time * 0.11) * 0.35
    py = py + cos(S.time * 0.08) * 0.25
    S.parallax.x = Tween.approach(S.parallax.x, px, 2.2, dt)
    S.parallax.y = Tween.approach(S.parallax.y, py, 2.2, dt)

    -- occasional light pulse from the core
    if S.pulseAge >= 0 then S.pulseAge = S.pulseAge + dt end
    if S.pulseAge > 2.4 then S.pulseAge = -1 end
    S.nextPulse = S.nextPulse - dt
    if S.nextPulse <= 0 and page then
        S.pulseAge = 0
        S.nextPulse = rand(6, 9)
    end

    if S.amount <= 0 then return end
    -- floating shapes and dust (counts follow the particle setting)
    local want = floor(14 * (0.4 + 0.6 * settings.particles))
    while #S.shapes < want do S.shapes[#S.shapes + 1] = spawnShape(w, h, true) end
    while #S.shapes > want do S.shapes[#S.shapes] = nil end
    for i, s in ipairs(S.shapes) do
        s.x, s.y, s.rot = s.x + s.vx * dt, s.y + s.vy * dt, s.rot + s.spin * dt
        if s.y < -80 or s.x < -100 or s.x > w + 100 then S.shapes[i] = spawnShape(w, h, false) end
    end
    local wantDust = floor(70 * settings.particles)
    while #S.dust < wantDust do S.dust[#S.dust + 1] = spawnDust(w, h, true) end
    while #S.dust > wantDust do S.dust[#S.dust] = nil end
    for i, d in ipairs(S.dust) do
        d.y = d.y + d.vy * dt
        if d.y < -10 then S.dust[i] = spawnDust(w, h, false) end
    end
end

function Menu.amount() return S.amount end
-- True while a menu page is shown: the gameplay layer is hidden (the backdrop fades
-- in from black on boot). During the outro the game shows through.
function Menu.covering() return S.page ~= nil end

---------------------------------------------------------------- drawing: scene

local function polygon(mode, x, y, r, sides, rot)
    local v = {}
    for i = 0, sides - 1 do
        local a = rot + i * 2 * pi / sides
        v[#v + 1] = x + cos(a) * r
        v[#v + 1] = y + sin(a) * r
    end
    lg.polygon(mode, v)
end

local ORBITS = {
    { a = 1.00, b = 0.30, tilt = -0.32, speed = 0.42, sats = { 0, pi }, color = P.cyan, size = 1.0 },
    { a = 0.80, b = 0.46, tilt = 0.62, speed = -0.62, sats = { 1.3 }, color = P.magenta, size = 0.85 },
    { a = 0.64, b = 0.22, tilt = 1.45, speed = 0.9, sats = { 2.4 }, color = P.gold, size = 0.7 },
}

local function orbitPoint(o, r, th)
    local ex, ey = cos(th) * o.a * r, sin(th) * o.b * r
    local ct, st = cos(o.tilt), sin(o.tilt)
    return ex * ct - ey * st, ex * st + ey * ct, sin(th)
end

local function drawOrbitHalf(cx, cy, r, o, front, a)
    local pts = {}
    local from = front and 0 or pi
    for i = 0, 32 do
        local x, y = orbitPoint(o, r, from + i / 32 * pi)
        pts[#pts + 1] = cx + x
        pts[#pts + 1] = cy + y
    end
    lg.setColor(o.color[1], o.color[2], o.color[3], (front and 0.32 or 0.11) * a)
    lg.setLineWidth(front and 1.4 or 1)
    lg.line(pts)
end

local function drawSatellites(cx, cy, r, a, t, front)
    for _, o in ipairs(ORBITS) do
        for _, ph in ipairs(o.sats) do
            local th = t * o.speed + ph
            local x, y, z = orbitPoint(o, r, th)
            if (z >= 0) == front then
                local depth = 0.78 + 0.3 * z
                local c = o.color
                -- trail
                lg.setBlendMode("add")
                for k = 1, 7 do
                    local tx, ty = orbitPoint(o, r, th - k * 0.07 * (o.speed > 0 and 1 or -1))
                    lg.setColor(c[1], c[2], c[3], (0.22 - k * 0.028) * a * depth)
                    lg.circle("fill", cx + tx, cy + ty, r * 0.022 * o.size * depth * (1 - k * 0.09))
                end
                glow(cx + x, cy + y, r * 0.2 * o.size * depth, c, 0.32 * a * depth)
                lg.setBlendMode("alpha")
                local sr = r * 0.05 * o.size * depth
                lg.setColor(c[1] * 0.25, c[2] * 0.25, c[3] * 0.3, a)
                polygon("fill", cx + x, cy + y, sr, 4, t * 1.5 + ph)
                lg.setColor(c[1], c[2], c[3], a * (0.6 + 0.4 * depth))
                lg.setLineWidth(1.6)
                polygon("line", cx + x, cy + y, sr, 4, t * 1.5 + ph)
                lg.setColor(1, 1, 1, 0.8 * a * depth)
                lg.circle("fill", cx + x, cy + y, sr * 0.28)
            end
        end
    end
end

local function drawCore(cx, cy, r, a, t, flare)
    local b = 1 + 0.03 * sin(t * 1.3)
    local R0, R1 = r * 0.34 * b, r * 0.2 * b
    lg.setBlendMode("add")
    glow(cx, cy, r * 1.25, P.teal, 0.22 * a)
    glow(cx, cy, r * 0.62, P.cyan, (0.26 + 0.3 * flare) * a)
    lg.setBlendMode("alpha")

    -- hexagon shell with facets
    local rot = t * 0.22
    lg.setColor(0.035, 0.03, 0.10, 0.92 * a)
    polygon("fill", cx, cy, R0, 6, rot)
    lg.setColor(P.violet[1], P.violet[2], P.violet[3], 0.14 * a)
    polygon("fill", cx, cy, R0 * 0.8, 6, -rot * 0.6)
    lg.setLineWidth(1)
    for i = 0, 5 do
        local an = rot + i * pi / 3
        lg.setColor(P.cyan[1], P.cyan[2], P.cyan[3], (i % 2 == 0 and 0.22 or 0.1) * a)
        lg.line(cx, cy, cx + cos(an) * R0, cy + sin(an) * R0)
    end
    lg.setColor(P.cyan[1], P.cyan[2], P.cyan[3], 0.95 * a)
    lg.setLineWidth(2.2)
    polygon("line", cx, cy, R0, 6, rot)
    lg.setColor(P.cyan[1], P.cyan[2], P.cyan[3], 0.25 * a)
    lg.setLineWidth(1)
    polygon("line", cx, cy, R0 * 1.12, 6, rot)

    -- counter-rotating inner triangle
    local rot2 = -t * 0.55
    lg.setColor(P.magenta[1], P.magenta[2], P.magenta[3], 0.16 * a)
    polygon("fill", cx, cy, R1, 3, rot2)
    lg.setColor(P.magenta[1], P.magenta[2], P.magenta[3], 0.85 * a)
    lg.setLineWidth(1.8)
    polygon("line", cx, cy, R1, 3, rot2)

    -- nucleus
    local nr = r * 0.048 * (1 + 0.12 * sin(t * 3.1) + 0.5 * flare)
    lg.setBlendMode("add")
    glow(cx, cy, nr * 5, P.cyan, 0.55 * a)
    lg.setColor(0.85, 1, 1, a)
    lg.circle("fill", cx, cy, nr)
    lg.setBlendMode("alpha")
end

-- The whole motif; r = orbit radius.
local function drawMotif(cx, cy, r, a, t)
    local flare = S.pulseAge >= 0 and max(0, 1 - S.pulseAge / 0.6) or 0
    for _, o in ipairs(ORBITS) do drawOrbitHalf(cx, cy, r, o, false, a) end
    drawSatellites(cx, cy, r, a, t, false)
    drawCore(cx, cy, r, a, t, flare)
    for _, o in ipairs(ORBITS) do drawOrbitHalf(cx, cy, r, o, true, a) end
    drawSatellites(cx, cy, r, a, t, true)
    if S.pulseAge >= 0 and S.pulseAge < 1.8 then
        local k = S.pulseAge / 1.8
        lg.setBlendMode("add")
        lg.setColor(P.cyan[1], P.cyan[2], P.cyan[3], (1 - k) * 0.45 * a)
        lg.setLineWidth(2)
        polygon("line", cx, cy, r * (0.36 + k * 1.5), 6, t * 0.22)
        lg.setBlendMode("alpha")
    end
end

local function drawShapes(game, a)
    for _, s in ipairs(S.shapes) do
        local px, py = S.parallax.x * 14 * s.depth, S.parallax.y * 10 * s.depth
        local c = s.color
        if s.filled then
            lg.setColor(c[1], c[2], c[3], s.alpha * 0.35 * a)
            polygon("fill", s.x - px, s.y - py, s.r, s.sides, s.rot)
        end
        lg.setColor(c[1], c[2], c[3], s.alpha * a)
        lg.setLineWidth(0.8 + s.depth)
        polygon("line", s.x - px, s.y - py, s.r, s.sides, s.rot)
    end
end

local function drawDust(a)
    lg.setBlendMode("add")
    for _, d in ipairs(S.dust) do
        local x = d.x + sin(S.time * 0.5 + d.phase) * d.sway - S.parallax.x * 6 * d.depth
        local tw = 0.5 + 0.5 * sin(S.time * d.tw + d.phase)
        lg.setColor(0.7, 0.85, 1, (0.08 + 0.22 * tw) * d.depth * a)
        lg.circle("fill", x, d.y - S.parallax.y * 4 * d.depth, d.size)
    end
    lg.setBlendMode("alpha")
end

-- Draws the backdrop (screen space) and the motif scene. Call between the world
-- and the bloom pass, so the motif gets bloom while the UI stays crisp.
function Menu.drawScene(game, scale, settings)
    if S.amount <= 0 then return end
    local w, h = game.viewW, game.viewH
    local L = Menu.layout(game)
    local mx, my, mr = L.motif.x + S.parallax.x * 8, L.motif.y + S.parallax.y * 6, L.motif.r
    local k = S.sceneK.x
    local motifA = clamp01(k * 1.4)
    local bgFade = smooth(S.amount)
    if S.page == "settings" or S.page == "controls" then
        -- motif steps aside behind the settings card
        mx = L.wide and (w * 0.5 + (mx - w * 0.5) * 1.3) or mx
    end
    local r = mr * (0.55 + 0.45 * k)
    if S.outro then
        local e = smooth(S.outro.t / 0.9)
        local f = S.outro.from
        mx = f.x + (w / 2 - f.x) * e
        my = f.y + (h / 2 - f.y) * e
        r = f.r + (config.player.radius * 1.6 - f.r) * e
        motifA = 1 - smooth((S.outro.t - 0.55) / 0.4)
    end

    local shaded = Post.menuBackground({
        fade = bgFade, time = S.time,
        core = { mx / w, my / h }, coreRadius = r / h,
        drift = { S.parallax.x * 0.08, S.parallax.y * 0.06 },
        pulse = S.pulseAge,
    }, settings)
    if not shaded then -- shader unavailable: plain backdrop
        local bg = config.colors.background
        lg.setColor(bg[1], bg[2], bg[3], bgFade)
        lg.rectangle("fill", 0, 0, lg.getDimensions())
    end

    lg.push()
    lg.scale(scale)
    local sceneA = S.amount * (S.outro and 1 or smooth(S.introT / 1.0))
    drawShapes(game, sceneA)
    drawDust(sceneA)
    if motifA > 0.003 then
        local pop = Tween.outBack(clamp01((S.introT - 0.25) / 0.9))
        if S.outro then pop = 1 end
        drawMotif(mx, my, r * pop, motifA, S.time)
    end
    lg.pop()
end

---------------------------------------------------------------- drawing: logo

-- Title in the original style: pixel font, per-letter wave, light magenta/cyan split.
-- Letters drop in one by one on intro. cx = center, top = cap top, maxW = width limit.
-- Drawn at the font's native dot size (crisp), shrunk only when it does not fit.
function Menu.drawLogo(cx, top, maxW, alpha, t, introT)
    if alpha <= 0.003 then return end
    local str = Font.upper(config.title)
    local f = Typo.font("logo")
    local scale = Typo.scale()
    local k = min(1, maxW / (f:getWidth(str) / scale)) / scale
    local total = f:getWidth(str) * k
    local size = Typo.height("logo") * k * scale
    local x = cx - total / 2
    lg.setBlendMode("add")
    glow(cx, top + size / 2, total * 0.6, P.cyan, 0.1 * alpha * smooth((introT - 0.3) / 0.8), 0.9)
    lg.setBlendMode("alpha")
    lg.setFont(f)
    local i = 0
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local e = Tween.outBack(clamp01((introT - 0.3 - i * 0.045) / 0.5))
        local a = alpha * clamp01(e * 1.6)
        local dy = (1 - e) * -60 + sin(t * 2.2 + i * 0.45) * 3 * clamp01(introT - 0.9)
        local y = top + dy
        lg.setBlendMode("add")
        lg.setColor(P.magenta[1], P.magenta[2], P.magenta[3], 0.3 * a)
        lg.print(ch, x - 1.5, y, 0, k, k)
        lg.setColor(P.cyan[1], P.cyan[2], P.cyan[3], 0.3 * a)
        lg.print(ch, x + 1.5, y, 0, k, k)
        lg.setBlendMode("alpha")
        local c = config.colors.player
        lg.setColor(c[1], c[2], c[3], a)
        lg.print(ch, x, y, 0, k, k)
        x = x + f:getWidth(ch) * k
        i = i + 1
    end
end

---------------------------------------------------------------- drawing: front

-- Logo and buttons of the main menu pages (drawn by the UI layer, no bloom).
function Menu.drawFront(game)
    local L = Menu.layout(game)
    local logoA = S.logoK.x
    local outroK = S.outro and smooth(S.outro.t / 0.4) or 0
    if S.outro then logoA = 1 - outroK end
    local px = S.parallax.x * 3
    local slide = (1 - S.logoK.x) * -40 - outroK * 50
    Menu.drawLogo(L.logo.x + px, L.logo.y + slide, L.logo.maxW, logoA, S.time, S.introT)

    if S.outro or game.state ~= "menu" then return end
    local items = game:menuItems()
    for i, r in ipairs(Menu.buttonRects(game)) do
        local b = S.buttons[i]
        local it = items[i]
        if b and it then
            Menu.button(r.x, r.y + b.off.x, r.w, r.h, it.label, {
                sel = b.sel.x, press = b.press.x, alpha = b.a, primary = it.primary, detail = it.detail,
            })
        end
    end
end

-- Test hook.
function Menu._state() return S end

return Menu
