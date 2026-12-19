-- Typography: two families, both without asset files.
-- * pixel:  the procedural retro font (src/font.lua) for titles, logo and big numbers.
-- * smooth: LÖVE's built-in TrueType font (Bitstream Vera Sans) for readable UI text.
-- All positions are virtual units. `y` is the top of the capital letters for both
-- families, so layouts can mix them without per-font offsets.
local Font = require("src.font")

local lg = love.graphics
local floor, max = math.floor, math.max

local Typo = {}

-- pixel: cap height in virtual units (glyph dots snap to whole pixels)
-- smooth: font size in virtual units
local STYLES = {
    small    = { smooth = 15 },
    normal   = { smooth = 19 },
    button   = { smooth = 21 },
    heading  = { smooth = 26 },
    large    = { pixel = 32 },
    title    = { pixel = 70 },
    logo     = { pixel = 44 },
    hudSmall = { pixel = 12 },
    hud      = { pixel = 18 },
}
Typo.STYLES = STYLES

local CAP = 0.729 -- Vera Sans cap height per em

local fonts, info = {}, {}
local pixelCache, smoothCache = {}, {}
local scale = 1

-- Glyphs the smooth font lacks.
local SUBST = { ["→"] = "›", ["◆"] = "flux" }

function Typo.resize(s)
    scale = s
    for key, st in pairs(STYLES) do
        if st.pixel then
            local k = max(1, floor(st.pixel * s / 7 + 0.5))
            pixelCache[k] = pixelCache[k] or Font.new(k)
            fonts[key] = pixelCache[k]
            info[key] = { pixel = true, dots = k, cap = 7 * k / s, line = 10 * k / s }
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
    if info[key].pixel then return Font.upper(str) end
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
    local oy = i.pixel and 3.5 * i.dots or (i.top + i.cap / 2) * scale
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
