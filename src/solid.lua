-- Faceted pseudo-3D solids for world objects, written into the triangle batch.
-- One world-fixed light from the top left: every polygon edge becomes a facet whose
-- brightness follows the edge normal, fading into a bright energy core in the center.
-- Edges facing down get an extruded side wall (depth), and objects cast a soft ground
-- shadow. Lines (dark rim, lit highlight edges) are drawn by the caller afterwards.
local Batch = require("src.batch")

local cos, sin, sqrt, min, max = math.cos, math.sin, math.sqrt, math.min, math.max
local TWO_PI = math.pi * 2

local Solid = {}

-- direction towards the light (top left, slightly from the viewer)
local LX, LY = -0.62, -0.78
Solid.LX, Solid.LY = LX, LY

Solid.SIDES = { circle = 12, triangle = 3, diamond = 4, pentagon = 5, hexagon = 6, heptagon = 7,
                octagon = 8, decagon = 10, square = 4 }

local PX, PY = {}, {}   -- scratch outline (reused)
local LIT = {}          -- per edge: light factor 0..1
Solid.PX, Solid.PY = PX, PY

-- Fills the scratch outline with a regular polygon; returns the vertex count.
function Solid.regular(shape, x, y, r, rot)
    local n = Solid.SIDES[shape] or 6
    if shape == "square" then rot = (rot or 0) + math.pi / 4 end
    rot = rot or 0
    for i = 1, n do
        local a = rot + (i - 1) * TWO_PI / n
        PX[i], PY[i] = x + cos(a) * r, y + sin(a) * r
    end
    return n
end

-- Copies an arbitrary convex outline {x1, y1, x2, y2, ...} into the scratch buffers.
function Solid.fromList(list)
    local n = #list / 2
    for i = 1, n do PX[i], PY[i] = list[2 * i - 1], list[2 * i] end
    return n
end

-- Soft ground shadow under an object (draw all shadows before the solids).
function Solid.shadow(x, y, r, alpha, lift)
    lift = lift or 1
    Batch.ellipse(x + r * 0.22 * lift, y + r * 0.62 * lift, r * 1.02, r * 0.5, 12, 0, 0, 0.02, (alpha or 0.42))
end

-- Light factor per edge of the scratch outline (also done by Solid.draw).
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
        LIT[i] = max(0, (ey / len * sgn) * LX + (-ex / len * sgn) * LY)
    end
end

-- Draws the current scratch outline (n vertices, convex, any winding) as a lit solid.
-- cx, cy: center of the top face; c: base color; depth: extrusion in world units;
-- core: brightness of the center (energy core), alpha: overall opacity,
-- lo: brightness of facets facing away from the light (default 0.3).
function Solid.draw(n, cx, cy, c, depth, alpha, core, lo)
    local cr, cg, cb = c[1], c[2], c[3]
    alpha = alpha or 1
    core = core or 1
    -- winding: make normals point outwards
    local area = 0
    for i = 1, n do
        local j = i % n + 1
        area = area + PX[i] * PY[j] - PX[j] * PY[i]
    end
    local sgn = area >= 0 and 1 or -1

    -- side walls of the edges that face down (extrusion towards +y)
    if depth and depth > 0 then
        for i = 1, n do
            local j = i % n + 1
            local ex, ey = PX[j] - PX[i], PY[j] - PY[i]
            local len = sqrt(ex * ex + ey * ey) + 1e-6
            local nx, ny = ey / len * sgn, -ex / len * sgn
            if ny > 0.02 then
                local k = 0.2 + 0.16 * max(0, nx * LX) + 0.1 * ny
                Batch.quad(PX[i], PY[i], PX[j], PY[j], PX[j], PY[j] + depth, PX[i], PY[i] + depth,
                    cr * k, cg * k, cb * k, alpha)
            end
        end
    end

    -- top facets: flat light per edge, gradient into the bright core
    local kr, kg, kb = min(1, cr * 0.75 + 0.25 * core), min(1, cg * 0.75 + 0.25 * core), min(1, cb * 0.75 + 0.25 * core)
    for i = 1, n do
        local j = i % n + 1
        local ex, ey = PX[j] - PX[i], PY[j] - PY[i]
        local len = sqrt(ex * ex + ey * ey) + 1e-6
        local nx, ny = ey / len * sgn, -ex / len * sgn
        local lit = max(0, nx * LX + ny * LY)
        LIT[i] = lit
        local base = lo or 0.3
        local k = base + (0.95 - base) * lit
        local r, g, b = cr * k, cg * k, cb * k
        Batch.vertex(cx, cy, kr, kg, kb, alpha)
        Batch.vertex(PX[i], PY[i], r, g, b, alpha)
        Batch.vertex(PX[j], PY[j], r, g, b, alpha)
    end
end

-- Light factor of edge i of the last drawn solid (for highlight lines).
function Solid.lit(i) return LIT[i] end

-- Polyline {x1, y1, x2, y2, ...} along the edges facing the light (one contiguous arc
-- on a convex shape) into `out`; returns the number of points (0 or >= 2).
function Solid.litEdges(n, out, threshold)
    threshold = threshold or 0.35
    local start
    for i = 1, n do
        local prev = (i - 2) % n + 1
        if LIT[i] > threshold and LIT[prev] <= threshold then start = i break end
    end
    local m = 0
    if start then
        local i = start
        out[1], out[2] = PX[i], PY[i]
        m = 2
        for _ = 1, n do
            if LIT[i] <= threshold then break end
            local j = i % n + 1
            out[m + 1], out[m + 2] = PX[j], PY[j]
            m = m + 2
            i = j
        end
    end
    for k = m + 1, #out do out[k] = nil end
    return m / 2
end

-- Outline of the scratch polygon as a flat list (for lg.polygon("line", ...)).
local OUT = {}
function Solid.outline(n)
    for i = 1, n do OUT[2 * i - 1], OUT[2 * i] = PX[i], PY[i] end
    for k = 2 * n + 1, #OUT do OUT[k] = nil end
    return OUT
end

return Solid
