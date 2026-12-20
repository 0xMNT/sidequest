-- Typography: two families, both without asset files.
-- * display: a procedural geometric sans (src/geofont.lua, capitals) for titles,
--   headings, buttons, labels and numbers.
-- * smooth: LÖVE's built-in TrueType font (Bitstream Vera Sans) for body text.
-- All positions are virtual units. `y` is the top of the capital letters for both
-- families, so layouts can mix them without per-font offsets.
local Geo = require("src.geofont")

local lg = love.graphics
local floor, max = math.floor, math.max

local Typo = {}

-- pixel (display family): cap height in virtual units
-- smooth: font size in virtual units
local STYLES = {
    small    = { smooth = 15 },
    normal   = { smooth = 19 },
    button   = { pixel = 15 },
    heading  = { pixel = 20 },
    large    = { pixel = 30 },
    title    = { pixel = 60 },
    logo     = { pixel = 50 },
    hudSmall = { pixel = 11 },
    hud      = { pixel = 17 },
}
Typo.STYLES = STYLES

local CAP = 0.729 -- Vera Sans cap height per em

local fonts, info = {}, {}
local geoCache, smoothCache = {}, {}
local scale = 1

-- Glyphs the smooth font lacks.
local SUBST = { ["→"] = "›", ["◆"] = "flux" }

function Typo.resize(s)
    scale = s
    for key, st in pairs(STYLES) do
        if st.pixel then
            local px = max(6, floor(st.pixel * s + 0.5))
            geoCache[px] = geoCache[px] or Geo.new(px)
            fonts[key] = geoCache[px]
            info[key] = { pixel = true, px = px, cap = px / s, line = px * 1.7 / s }
        else
            local px = max(6, floor(st.smooth * s + 0.5))
            if not smoothCache[px] then
                local f = lg.newFont(px, "normal")
                f:setFilter("linear", "linear")
                smoothCache[px] = f
            end
            local f = smoothCache[px]
            local cap = CAP * px
            info[key] = { pixel = false, cap = cap / s, top = (f:getAscent() - cap) / s, line = f:getHeight() / s }
            fonts[key] = f
        end
    end
end

function Typo.scale() return scale end
function Typo.font(key) return fonts[key] end
function Typo.isPixel(key) return info[key].pixel end

-- Text as it will be printed: capitals for the pixel font, glyph fallbacks for the smooth one.
function Typo.prep(key, str)
    str = tostring(str)
    if info[key].pixel then return Geo.prep(str) end
    return (str:gsub("[\226][\128-\191][\128-\191]", SUBST))
end

-- Height of capital letters (layout unit for vertical centering).
function Typo.height(key) return info[key].cap end
-- Distance between wrapped lines.
function Typo.lineHeight(key) return info[key].line end
function Typo.width(key, str) return fonts[key]:getWidth(Typo.prep(key, str)) / scale end

local function snap(v) return floor(v * scale + 0.5) / scale end

-- Draws text with its cap top at y. With align, wraps into `width`.
function Typo.text(key, str, x, y, align, width)
    str = Typo.prep(key, str)
    local i = info[key]
    lg.setFont(fonts[key])
    if not i.pixel then y = y - i.top end
    if align then
        lg.printf(str, snap(x), snap(y), width * scale, align, 0, 1 / scale, 1 / scale)
    else
        lg.print(str, snap(x), snap(y), 0, 1 / scale, 1 / scale)
    end
end

-- Draws text centered on (x, y) with an extra scale factor (pop animations).
function Typo.textCentered(key, str, x, y, s)
    str = Typo.prep(key, str)
    local f, i = fonts[key], info[key]
    local k = (s or 1) / scale
    lg.setFont(f)
    local oy = i.pixel and i.px / 2 or (i.top + i.cap / 2) * scale
    lg.print(str, x, y, 0, k, k, f:getWidth(str) / 2, oy)
end

-- Greedy word wrap into lines that fit `width`.
function Typo.wrap(key, str, width)
    local lines, cur = {}, ""
    for word in tostring(str):gmatch("%S+") do
        local try = cur == "" and word or (cur .. " " .. word)
        if Typo.width(key, try) <= width or cur == "" then
            cur = try
        else
            lines[#lines + 1] = cur
            cur = word
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    return lines
end

return Typo
