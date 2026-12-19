-- Neon shape primitives shared by world rendering and UI.
local lg = love.graphics
local cos, sin, max, floor = math.cos, math.sin, math.max, math.floor
local TWO_PI = math.pi * 2

local Shapes = {}

local SIDES = { triangle = 3, diamond = 4, pentagon = 5, hexagon = 6, heptagon = 7, octagon = 8, decagon = 10 }
local scratch = {} -- reused vertex tables, one per side count

local function regular(sides, x, y, r, rot)
    local t = scratch[sides]
    if not t then
        t = {}
        scratch[sides] = t
    end
    for i = 0, sides - 1 do
        local a = rot + i * TWO_PI / sides
        t[2 * i + 1] = x + cos(a) * r
        t[2 * i + 2] = y + sin(a) * r
    end
    return t
end

function Shapes.draw(mode, shape, x, y, r, rot)
    if shape == "circle" then
        lg.circle(mode, x, y, r, max(12, floor(r * 1.2)))
    else
        lg.polygon(mode, regular(SIDES[shape], x, y, r, rot or 0))
    end
end

-- Glowing outline shape: soft additive halo + translucent fill + bright outline.
function Shapes.neon(shape, x, y, r, rot, color, alpha, lineWidth)
    alpha = alpha or 1
    local cr, cg, cb = color[1], color[2], color[3]
    lg.setBlendMode("add")
    lg.setColor(cr, cg, cb, 0.06 * alpha)
    Shapes.draw("fill", shape, x, y, r * 2.0, rot)
    lg.setColor(cr, cg, cb, 0.10 * alpha)
    Shapes.draw("fill", shape, x, y, r * 1.4, rot)
    lg.setColor(cr, cg, cb, 0.22 * alpha)
    Shapes.draw("fill", shape, x, y, r, rot)
    lg.setColor(cr, cg, cb, alpha)
    lg.setLineWidth(lineWidth or 2.5)
    Shapes.draw("line", shape, x, y, r, rot)
    lg.setBlendMode("alpha")
end

local ship = {}
function Shapes.shipVerts(x, y, r, a)
    local ca, sa = cos(a), sin(a)
    local function p(i, lx, ly)
        ship[i] = x + lx * ca - ly * sa
        ship[i + 1] = y + lx * sa + ly * ca
    end
    p(1, r * 1.4, 0)
    p(3, -r * 0.9, r * 0.9)
    p(5, -r * 0.9, -r * 0.9)
    return ship
end

-- The player: an elongated triangle pointing at angle a.
function Shapes.neonShip(x, y, r, a, color, alpha)
    alpha = alpha or 1
    local cr, cg, cb = color[1], color[2], color[3]
    lg.setBlendMode("add")
    lg.setColor(cr, cg, cb, 0.07 * alpha)
    lg.polygon("fill", Shapes.shipVerts(x, y, r * 2.0, a))
    lg.setColor(cr, cg, cb, 0.12 * alpha)
    lg.polygon("fill", Shapes.shipVerts(x, y, r * 1.4, a))
    lg.setColor(cr, cg, cb, 0.25 * alpha)
    lg.polygon("fill", Shapes.shipVerts(x, y, r, a))
    lg.setColor(cr, cg, cb, alpha)
    lg.setLineWidth(3)
    lg.polygon("line", Shapes.shipVerts(x, y, r, a))
    lg.setColor(1, 1, 1, 0.9 * alpha)
    lg.circle("fill", x - cos(a) * r * 0.2, y - sin(a) * r * 0.2, 2.5)
    lg.setBlendMode("alpha")
end

return Shapes
