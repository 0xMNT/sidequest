-- Procedural geometric sans (capitals, digits, basic punctuation) in the spirit of
-- Bauhaus / Futura lettering: circles, straight strokes, even stroke weight.
-- Glyphs are vector paths in cap units (x right, y down, cap top 0, baseline 1),
-- rendered once per size into an ImageFont, so all text APIs keep working.
local Geo = {}

local pi = math.pi
local S = 0.17          -- stroke weight (cap units)
local o = S / 2         -- inset so strokes stay inside the glyph box
local TRACK = 0.16      -- letter spacing (editorial, slightly open)

-- Path commands: {"M", x, y}, {"L", x, y}, {"A", cx, cy, rx, ry, a1, a2}
-- (elliptical arc, sampled from a1 to a2; y down, so +angle runs clockwise).
-- A glyph: { w = width, paths = { path, ... }, dots = { {x, y}, ... } }
local G = {}
local function M(x, y) return { "M", x, y } end
local function L(x, y) return { "L", x, y } end
local function A(cx, cy, rx, ry, a1, a2) return { "A", cx, cy, rx, ry, a1, a2 } end
local function E(cx, cy, rx, ry) return { A(cx, cy, rx, ry, 0, 2 * pi) } end
local function g(ch, w, paths, dots) G[ch] = { w = w, paths = paths, dots = dots } end

-- bowl from a stem at x0 between y1 and y2, reaching right to xr (B, D, P, R)
local function bowl(x0, y1, y2, xr)
    local r = (y2 - y1) / 2
    local cx = math.max(x0 + 0.01, xr - r)
    return { M(x0, y1), L(cx, y1), A(cx, y1 + r, xr - cx, r, -pi / 2, pi / 2), L(x0, y2) }
end

g("A", 0.78, { { M(o, 1), L(0.39, o), L(0.78 - o, 1) }, { M(0.19, 0.68), L(0.59, 0.68) } })
g("B", 0.62, { { M(o, o), L(o, 1 - o) }, bowl(o, o, 0.49, 0.54), bowl(o, 0.49, 1 - o, 0.62 - o) })
g("C", 0.84, { { A(0.46, 0.5, 0.46 - o, 0.5 - o, 0.72, 2 * pi - 0.72) } })
g("D", 0.76, { { M(o, o), L(o, 1 - o) }, bowl(o, o, 1 - o, 0.76 - o) })
g("E", 0.56, { { M(0.56 - o, o), L(o, o), L(o, 1 - o), L(0.56 - o, 1 - o) }, { M(o, 0.5), L(0.48, 0.5) } })
g("F", 0.54, { { M(0.54 - o, o), L(o, o), L(o, 1 - o) }, { M(o, 0.5), L(0.46, 0.5) } })
g("G", 0.86, { { A(0.46, 0.5, 0.46 - o, 0.5 - o, -0.72, -2 * pi + 0.02) , L(0.86 - o, 0.5), L(0.5, 0.5) } })
g("H", 0.68, { { M(o, o), L(o, 1 - o) }, { M(0.68 - o, o), L(0.68 - o, 1 - o) }, { M(o, 0.5), L(0.68 - o, 0.5) } })
g("I", S, { { M(o, o), L(o, 1 - o) } })
g("J", 0.5, { { M(0.5 - o, o), L(0.5 - o, 0.7), A(0.25, 0.7, 0.25 - o, 0.3 - o, 0, pi) } })
g("K", 0.64, { { M(o, o), L(o, 1 - o) }, { M(0.64 - o, o), L(o + 0.02, 0.58) }, { M(0.24, 0.43), L(0.64 - o, 1 - o) } })
g("L", 0.5, { { M(o, o), L(o, 1 - o), L(0.5 - o, 1 - o) } })
g("M", 0.88, { { M(o, 1 - o), L(o, o), L(0.44, 0.78), L(0.88 - o, o), L(0.88 - o, 1 - o) } })
g("N", 0.7, { { M(o, 1 - o), L(o, o), L(0.7 - o, 1 - o), L(0.7 - o, o) } })
g("O", 0.96, { E(0.48, 0.5, 0.48 - o, 0.5 - o) })
g("P", 0.6, { { M(o, 1 - o), L(o, o) }, bowl(o, o, 0.56, 0.6 - o) })
g("Q", 0.96, { E(0.48, 0.5, 0.48 - o, 0.5 - o), { M(0.6, 0.66), L(0.96 - o, 1 - o) } })
g("R", 0.62, { { M(o, 1 - o), L(o, o) }, bowl(o, o, 0.56, 0.6 - o), { M(0.28, 0.56), L(0.62 - o, 1 - o) } })
g("S", 0.58, { { A(0.29, 0.265, 0.29 - o, 0.265 - o / 2, -0.25, -1.5 * pi),
                 A(0.29, 0.735, 0.29 - o, 0.265 - o / 2, -0.5 * pi, pi - 0.25) } })
g("T", 0.64, { { M(o, o), L(0.64 - o, o) }, { M(0.32, o), L(0.32, 1 - o) } })
g("U", 0.68, { { M(o, o), L(o, 0.64), A(0.34, 0.64, 0.34 - o, 0.36 - o, pi, 0), L(0.68 - o, o) } })
g("V", 0.74, { { M(o, o), L(0.37, 1 - o), L(0.74 - o, o) } })
g("W", 1.04, { { M(o, o), L(0.26, 1 - o), L(0.52, 0.24), L(0.78, 1 - o), L(1.04 - o, o) } })
g("X", 0.68, { { M(o, o), L(0.68 - o, 1 - o) }, { M(0.68 - o, o), L(o, 1 - o) } })
g("Y", 0.7, { { M(o, o), L(0.35, 0.52), L(0.7 - o, o) }, { M(0.35, 0.52), L(0.35, 1 - o) } })
g("Z", 0.62, { { M(o, o), L(0.62 - o, o), L(o, 1 - o), L(0.62 - o, 1 - o) } })

g("0", 0.64, { E(0.32, 0.5, 0.32 - o, 0.5 - o) })
g("1", 0.38, { { M(0.04, 0.2), L(0.38 - o, o), L(0.38 - o, 1 - o) } })
g("2", 0.6, { { A(0.3, 0.3, 0.3 - o, 0.3 - o, pi, 2 * pi + 0.55), L(o, 1 - o), L(0.6 - o, 1 - o) } })
g("3", 0.6, { { A(0.29, 0.27, 0.27 - o / 2, 0.27 - o / 2, pi + 0.55, 2.5 * pi) },
              { A(0.29, 0.73, 0.31 - o, 0.27 - o / 2, -0.5 * pi, pi - 0.5) } })
g("4", 0.66, { { M(0.5, 1 - o), L(0.5, o), L(o, 0.7), L(0.66 - o, 0.7) } })
g("5", 0.6, { { M(0.56, o), L(0.12, o), L(0.09, 0.47), A(0.3, 0.68, 0.3 - o, 0.32 - o, -2.35, 2.55) } })
g("6", 0.62, { E(0.31, 0.67, 0.31 - o, 0.33 - o), { M(o + 0.01, 0.62), L(0.42, o) } })
g("7", 0.6, { { M(o, o), L(0.6 - o, o), L(0.2, 1 - o) } })
g("8", 0.62, { E(0.31, 0.27, 0.25, 0.27 - o / 2), E(0.31, 0.73, 0.31 - o, 0.27 - o / 2) })
g("9", 0.62, { E(0.31, 0.33, 0.31 - o, 0.33 - o), { M(0.62 - o - 0.01, 0.38), L(0.2, 1 - o) } })

g(" ", 0.32, {})
g(".", S, {}, { { o, 1 - o } })
g(",", 0.22, { { M(0.16, 0.92), L(0.04, 1.12) } }, { { 0.13, 1 - o } })
g(":", S, {}, { { o, 0.38 }, { o, 1 - o } })
g(";", 0.22, { { M(0.16, 0.92), L(0.04, 1.12) } }, { { 0.13, 0.38 }, { 0.13, 1 - o } })
g("!", S, { { M(o, o), L(o, 0.66) } }, { { o, 1 - o } })
g("?", 0.56, { { A(0.28, 0.28, 0.28 - o, 0.28 - o, pi, 2 * pi + 0.7), L(0.28, 0.66) } }, { { 0.28, 1 - o } })
g("-", 0.44, { { M(0.06, 0.56), L(0.38, 0.56) } })
g("+", 0.6, { { M(o, 0.54), L(0.6 - o, 0.54) }, { M(0.3, 0.3), L(0.3, 0.78) } })
g("/", 0.46, { { M(0.46 - o, o), L(o, 1 - o) } })
g("%", 0.84, { E(0.18, 0.22, 0.14, 0.14), E(0.66, 0.78, 0.14, 0.14), { M(0.72, o), L(0.12, 1 - o) } })
g("(", 0.3, { { A(0.34, 0.5, 0.26, 0.56 - o, -2.2, -4.08) } })
g(")", 0.3, { { A(-0.04, 0.5, 0.26, 0.56 - o, -0.94, 0.94) } })
g("'", S, { { M(o, o), L(o, 0.3) } })
g("\"", 0.42, { { M(o, o), L(o, 0.3) }, { M(0.42 - o, o), L(0.42 - o, 0.3) } })
g("<", 0.54, { { M(0.54 - o, 0.24), L(o, 0.54), L(0.54 - o, 0.84) } })
g(">", 0.54, { { M(o, 0.24), L(0.54 - o, 0.54), L(o, 0.84) } })
g("=", 0.6, { { M(o, 0.42), L(0.6 - o, 0.42) }, { M(o, 0.68), L(0.6 - o, 0.68) } })
g("×", 0.52, { { M(0.08, 0.32), L(0.44, 0.78) }, { M(0.44, 0.32), L(0.08, 0.78) } })
g("·", S, {}, { { o, 0.56 } })
g("→", 0.78, { { M(o, 0.55), L(0.78 - o, 0.55) }, { M(0.48, 0.3), L(0.78 - o, 0.55), L(0.48, 0.8) } })
g("◆", 0.6, { { M(0.3, 0.2), L(0.6 - o, 0.55), L(0.3, 0.9), L(o, 0.55), L(0.3, 0.2) } })
g("#", 0.7, { { M(0.22, o), L(0.16, 1 - o) }, { M(0.54, o), L(0.48, 1 - o) }, { M(o, 0.34), L(0.7 - o, 0.34) },
              { M(o, 0.68), L(0.7 - o, 0.68) } })

local ORDER = {}
for ch in pairs(G) do ORDER[#ORDER + 1] = ch end
table.sort(ORDER)
Geo.CHARS = table.concat(ORDER)

local UPPER = { ["ä"] = "A", ["ö"] = "O", ["ü"] = "U", ["Ä"] = "A", ["Ö"] = "O", ["Ü"] = "U", ["ß"] = "SS",
                ["–"] = "-", ["—"] = "-", ["›"] = ">" }

-- Uppercase and drop characters the font lacks.
function Geo.prep(s)
    s = tostring(s):gsub("[\194-\244][\128-\191]+", function(c) return UPPER[c] or c end):upper()
    return (s:gsub("[%z\1-\127\194-\244][\128-\191]*", function(c) return G[c] and c or "" end))
end

-- Polyline points of a path at size px (cap height in pixels), offset ox, oy.
local function points(path, px, ox, oy)
    local pts = {}
    for _, c in ipairs(path) do
        if c[1] == "M" or c[1] == "L" then
            pts[#pts + 1] = ox + c[2] * px
            pts[#pts + 1] = oy + c[3] * px
        else
            local _, cx, cy, rx, ry, a1, a2 = unpack(c)
            local steps = math.max(8, math.floor(math.abs(a2 - a1) * math.max(rx, ry) * px / 3))
            for i = 0, steps do
                local a = a1 + (a2 - a1) * i / steps
                pts[#pts + 1] = ox + (cx + math.cos(a) * rx) * px
                pts[#pts + 1] = oy + (cy + math.sin(a) * ry) * px
            end
        end
    end
    return pts
end

-- Thick polyline: one quad per segment (flat ends), round joins at interior points.
local function stroke(pts, w)
    local lg = love.graphics
    local n = #pts / 2
    local hw = w / 2
    for i = 1, n - 1 do
        local x1, y1, x2, y2 = pts[2 * i - 1], pts[2 * i], pts[2 * i + 1], pts[2 * i + 2]
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1e-4 then
            local nx, ny = -dy / len * hw, dx / len * hw
            lg.polygon("fill", x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny)
        end
        if i > 1 then lg.circle("fill", x1, y1, hw, 16) end
    end
    local closed = n > 2 and math.abs(pts[1] - pts[#pts - 1]) < 0.5 and math.abs(pts[2] - pts[#pts]) < 0.5
    if closed then lg.circle("fill", pts[1], pts[2], hw, 16) end
end

-- Draws a glyph with vector strokes at (x, y) = cap top left, cap height px.
function Geo.drawGlyph(ch, x, y, px)
    local gl = G[ch]
    if not gl then return 0 end
    local lg = love.graphics
    for _, path in ipairs(gl.paths) do
        local pts = points(path, px, x, y)
        if #pts >= 4 then stroke(pts, S * px) end
    end
    for _, d in ipairs(gl.dots or {}) do
        local r = S * px * 0.62
        lg.rectangle("fill", x + d[1] * px - r, y + d[2] * px - r, r * 2, r * 2)
    end
    return gl.w * px
end

-- ImageFont with cap height px (cell: 1.25 cap, cap top at the cell top).
function Geo.new(px)
    local lg = love.graphics
    local pad = math.ceil(S * px * 0.5) + 1
    local cellH = math.ceil(px * 1.25)
    local widths, total = {}, 1
    for i, ch in ipairs(ORDER) do
        widths[i] = math.ceil(G[ch].w * px) + pad * 2
        total = total + widths[i] + 1
    end
    -- draw into a multisampled canvas (smooth edges), resolve into a plain one
    local limits = lg.getSystemLimits()
    local msaa = math.min(8, limits.canvasmsaa or 0)
    local ms = lg.newCanvas(total, cellH, { msaa = msaa })
    local canvas = lg.newCanvas(total, cellH)
    lg.push("all")
    lg.origin()
    lg.setCanvas(ms)
    lg.clear(1, 1, 1, 0)
    lg.setColor(1, 1, 1, 1)
    local x = 1
    for i, ch in ipairs(ORDER) do
        Geo.drawGlyph(ch, x + pad, 0, px)
        x = x + widths[i] + 1
    end
    lg.setCanvas(canvas)
    lg.clear(1, 1, 1, 0)
    lg.setBlendMode("replace", "premultiplied")
    lg.draw(ms)
    lg.pop()
    local img = canvas:newImageData()
    x = 0
    for i = 1, #ORDER do
        for y = 0, cellH - 1 do img:setPixel(x, y, 1, 0, 1, 1) end
        x = x + widths[i] + 1
    end
    for y = 0, cellH - 1 do img:setPixel(x, y, 1, 0, 1, 1) end
    local font = lg.newImageFont(img, Geo.CHARS, math.floor(TRACK * px - pad * 2 + 0.5))
    font:setFilter("linear", "linear")
    return font
end

return Geo
