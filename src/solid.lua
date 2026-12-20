-- Print-style solids for world objects, written into the triangle batch:
-- flat filled shapes, hard offset drop shadows and two-tone facets (the side facing
-- the light keeps the base color, the far side gets a darker ink-mixed tone).
-- No gradients, no glow. Outlines are drawn by the caller with plain lines.
local config = require("src.config")
local Batch = require("src.batch")

local cos, sin, sqrt = math.cos, math.sin, math.sqrt
local TWO_PI = math.pi * 2
local P = config.palette

local Solid = {}

-- light from the top left (for the facet split)
local LX, LY = -0.62, -0.78
-- hard shadow offset in world units (down right, like a print)
Solid.SHADOW_X, Solid.SHADOW_Y = 4, 5

Solid.SIDES = { circle = 20, triangle = 3, diamond = 4, pentagon = 5, hexagon = 6, heptagon = 7,
                octagon = 8, decagon = 10, square = 4 }

local PX, PY = {}, {}   -- scratch outline (reused)
local LIT = {}          -- per edge: facing the light (> 0) or away (< 0)
Solid.PX, Solid.PY = PX, PY

-- Fills the scratch outline with a regular polygon; returns the vertex count.
-- sx, sy: squash and stretch factors along the screen axes (default 1).
function Solid.regular(shape, x, y, r, rot, sx, sy)
    local n = Solid.SIDES[shape] or 6
    rot = rot or 0
    if shape == "square" then rot = rot + math.pi / 4 end
    sx, sy = sx or 1, sy or 1
    for i = 1, n do
        local a = rot + (i - 1) * TWO_PI / n
        PX[i], PY[i] = x + cos(a) * r * sx, y + sin(a) * r * sy
    end
    return n
end

-- Copies an arbitrary convex outline {x1, y1, x2, y2, ...} into the scratch buffers.
function Solid.fromList(list)
    local n = #list / 2
    for i = 1, n do PX[i], PY[i] = list[2 * i - 1], list[2 * i] end
    return n
end

local function centroid(n)
    local cx, cy = 0, 0
    for i = 1, n do cx, cy = cx + PX[i], cy + PY[i] end
    return cx / n, cy / n
end

-- Hard drop shadow of the scratch outline (draw all shadows before the bodies).
function Solid.shadow(n, alpha, ox, oy)
    ox, oy = ox or Solid.SHADOW_X, oy or Solid.SHADOW_Y
    local c = P.shadow
    local cx, cy = centroid(n)
    local a = alpha or 0.24
    for i = 1, n do
        local j = i % n + 1
        Batch.tri(cx + ox, cy + oy, PX[i] + ox, PY[i] + oy, PX[j] + ox, PY[j] + oy, c[1], c[2], c[3], a)
    end
end

-- Flat fill of the scratch outline.
function Solid.fill(n, c, alpha)
    local cx, cy = centroid(n)
    local r, g, b, a = c[1], c[2], c[3], alpha or 1
    for i = 1, n do
        local j = i % n + 1
        Batch.tri(cx, cy, PX[i], PY[i], PX[j], PY[j], r, g, b, a)
    end
end

-- Edge orientation towards the light (used for the facet split).
function Solid.light(n)
    local area = 0
    for i = 1, n do
        local j = i % n + 1
        area = area + PX[i] * PY[j] - PX[j] * PY[i]
    end
    local sgn = area >= 0 and 1 or -1
    for i = 1, n do
        local j = i % n + 1
        local ex, ey = PX[j] - PX[i], PY[j] - PY[i]
        local len = sqrt(ex * ex + ey * ey) + 1e-6
        LIT[i] = (ey / len * sgn) * LX + (-ex / len * sgn) * LY
    end
end

-- Two-tone facets: triangles from a center point (cx, cy) to every edge; edges that
-- face the light use `c`, the others `dark`. Flat colors only.
function Solid.facets(n, cx, cy, c, dark, alpha)
    Solid.light(n)
    local a = alpha or 1
    for i = 1, n do
        local j = i % n + 1
        local col = LIT[i] > -0.05 and c or dark
        Batch.tri(cx, cy, PX[i], PY[i], PX[j], PY[j], col[1], col[2], col[3], a)
    end
end

-- Outline of the scratch polygon as a flat list (for lg.polygon("line", ...)).
local OUT = {}
function Solid.outline(n)
    for i = 1, n do OUT[2 * i - 1], OUT[2 * i] = PX[i], PY[i] end
    for k = 2 * n + 1, #OUT do OUT[k] = nil end
    return OUT
end

-- Darker tone of a palette color for facets.
local darkCache = setmetatable({}, { __mode = "k" })
function Solid.dark(c)
    local d = darkCache[c]
    if not d then
        d = config.mix(c, P.ink, 0.3)
        darkCache[c] = d
    end
    return d
end

return Solid
