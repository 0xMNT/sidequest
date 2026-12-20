-- Background shader (paper floor) and the frame hooks around it. The print art
-- style uses no post-processing: no bloom, no CRT, no chromatic aberration, no
-- canvases. The hooks stay so main.lua's frame order does not change.
-- If the shader fails to compile, a plain paper fill is drawn instead.
local config = require("src.config")
local Shaders = require("src.shaders")

local lg = love.graphics

local Post = {}

local shader
local unit -- 1x1 white image: a quad with texcoords 0..1
local width, height = 0, 0

local function send(name, value)
    if shader:hasUniform(name) then shader:send(name, value) end
end

function Post.init()
    local img = love.image.newImageData(1, 1)
    img:setPixel(0, 0, 1, 1, 1, 1)
    unit = lg.newImage(img)
    local ok, sh = pcall(lg.newShader, Shaders.background)
    if ok then shader = sh else print("shader background: " .. tostring(sh)) end
    Post.resize(lg.getDimensions())
end

function Post.resize(w, h)
    width, height = w, h
end

function Post.begin(settings)
    lg.clear(config.palette.paper)
end

local function floor(camX, camY, scale, alpha)
    local P = config.palette
    if not shader then
        lg.setColor(P.paper[1], P.paper[2], P.paper[3], alpha)
        lg.rectangle("fill", 0, 0, width, height)
        return
    end
    send("cam", { camX % 1024, camY % 1024 })
    send("view", { width, height })
    send("scale", scale)
    send("paper", P.paper)
    send("grid", P.grid)
    send("ink", P.ink)
    lg.setShader(shader)
    lg.setColor(1, 1, 1, alpha)
    lg.draw(unit, 0, 0, 0, width, height)
    lg.setShader()
end

-- Paper floor anchored to the world (moves with the camera, including shake).
function Post.background(game, fx, scale, settings)
    floor(game.camX - fx.shakeX, game.camY - fx.shakeY, scale, 1)
end

-- Main menu backdrop: the same paper, slowly drifting, faded in over whatever was
-- drawn before. p: fade, time, drift {x, y}.
function Post.menuBackground(p, settings)
    if p.fade <= 0.001 then return end
    lg.push("all")
    lg.origin()
    floor(p.time * 6 + p.drift[1] * 120, p.time * 3 + p.drift[2] * 120, height / 720, p.fade)
    lg.pop()
end

-- Kept as no-ops: the print style has no bloom and no screen composite.
function Post.bloomPass(settings) end
function Post.finish(settings, fx, scale) end

return Post
