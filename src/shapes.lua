-- Regular shape primitives shared by world rendering and UI.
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

return Shapes
