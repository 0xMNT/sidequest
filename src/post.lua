-- Background shader and post-processing chain (bloom + CRT).
-- Frame: begin() -> background() -> world -> bloomPass() -> UI -> finish().
-- With CRT and bloom at 0 no canvases are used (cheapest path for weak devices).
-- If a shader fails to compile, that effect is skipped instead of crashing.
local config = require("src.config")
local Shaders = require("src.shaders")

local lg = love.graphics
local video = config.video

local Post = {}

local shaders = {}
local unit          -- 1x1 white image: a quad with texcoords 0..1
local scene, bloomA, bloomB
local width, height = 0, 0
local active = false

local function compile(name)
    local ok, result = pcall(lg.newShader, Shaders[name])
    if ok then return result end
    print("shader '" .. name .. "' disabled: " .. tostring(result))
    return nil
end

local function send(shader, name, ...)
    if shader:hasUniform(name) then shader:send(name, ...) end
end

function Post.init()
    for _, name in ipairs({ "background", "menu", "bright", "blur", "composite" }) do
        shaders[name] = compile(name)
    end
    local data = love.image.newImageData(1, 1)
    data:setPixel(0, 0, 1, 1, 1, 1)
    unit = lg.newImage(data)
end

function Post.resize(w, h)
    width, height = w, h
    local limits = lg.getSystemLimits()
    local msaa = math.min(4, limits.canvasmsaa or 0)
    scene = lg.newCanvas(w, h, { msaa = msaa })
    local d = video.bloomDownscale
    local bw, bh = math.max(1, math.floor(w / d)), math.max(1, math.floor(h / d))
    bloomA = lg.newCanvas(bw, bh)
    bloomB = lg.newCanvas(bw, bh)
end

local function wantsPost(settings)
    return shaders.composite ~= nil and (settings.crt > 0 or settings.bloom > 0)
end

-- Starts the frame: renders into the scene canvas when effects are enabled.
function Post.begin(settings)
    active = wantsPost(settings)
    if active then
        lg.setCanvas(scene)
        lg.clear(0, 0, 0, 1)
    else
        local bg = config.colors.background
        lg.clear(bg[1], bg[2], bg[3], 1)
    end
    return active
end

-- Full-screen animated backdrop (screen pixels, no transform).
function Post.background(game, fx, scale, settings)
    local sh = shaders.background
    if not sh then return end
    send(sh, "cam", { game.camX % 1024, game.camY % 1024 })
    send(sh, "nebula", { (game.camX * 0.2 * 0.0021) % 512, (game.camY * 0.2 * 0.0021) % 512 })
    send(sh, "view", { width, height })
    send(sh, "scale", scale)
    send(sh, "time", fx.time)
    send(sh, "pulse", { fx.pulse.x - game.camX, fx.pulse.y - game.camY, fx.pulse.age })
    send(sh, "detail", 0.35 + 0.65 * math.max(settings.particles, settings.bloom))
    lg.setShader(sh)
    lg.setColor(1, 1, 1, 1)
    lg.draw(unit, 0, 0, 0, width, height)
    lg.setShader()
end

-- Main menu backdrop over everything drawn so far. p: fade, time, core {x, y} (0..1),
-- coreRadius, drift {x, y}, pulse. Returns false when the shader is unavailable.
function Post.menuBackground(p, settings)
    local sh = shaders.menu
    if not sh or p.fade <= 0.001 then return sh ~= nil end
    send(sh, "view", { width, height })
    send(sh, "time", p.time)
    send(sh, "fade", p.fade)
    send(sh, "detail", 0.25 + 0.75 * math.max(settings.particles, settings.bloom))
    send(sh, "core", p.core)
    send(sh, "coreRadius", p.coreRadius)
    send(sh, "drift", p.drift)
    send(sh, "pulse", p.pulse)
    send(sh, "grain", 0.4 + 0.6 * settings.crt)
    lg.push("all")
    lg.origin()
    lg.setShader(sh)
    lg.setColor(1, 1, 1, 1)
    lg.draw(unit, 0, 0, 0, width, height)
    lg.pop()
    return true
end

-- Extracts and blurs bright parts of what has been drawn so far (the world).
function Post.bloomPass(settings)
    if not active or settings.bloom <= 0 or not (shaders.bright and shaders.blur) then return end
    local bw, bh = bloomA:getDimensions()
    lg.push("all")
    lg.origin()
    lg.setColor(1, 1, 1, 1)
    lg.setCanvas(bloomA)
    lg.clear(0, 0, 0, 1)
    send(shaders.bright, "texel", { 1 / width, 1 / height })
    send(shaders.bright, "threshold", video.bloomThreshold)
    lg.setShader(shaders.bright)
    lg.draw(scene, 0, 0, 0, bw / width, bh / height)
    for pass = 1, 2 do
        local spread = pass
        lg.setShader(shaders.blur)
        lg.setCanvas(bloomB)
        lg.clear(0, 0, 0, 1)
        send(shaders.blur, "dir", { spread / bw, 0 })
        lg.draw(bloomA)
        lg.setCanvas(bloomA)
        lg.clear(0, 0, 0, 1)
        send(shaders.blur, "dir", { 0, spread / bh })
        lg.draw(bloomB)
    end
    lg.pop()
    lg.setCanvas(scene)
end

-- Composites the scene to the screen with bloom and CRT treatment.
-- Without post-processing the flash is drawn as a plain additive overlay.
function Post.finish(settings, fx, scale)
    local f = fx.flash
    if not active then
        if f[4] > 0 then
            lg.setBlendMode("add")
            lg.setColor(f[1] * f[4], f[2] * f[4], f[3] * f[4], 1)
            lg.rectangle("fill", 0, 0, width, height)
            lg.setBlendMode("alpha")
        end
        return
    end
    lg.setCanvas()
    local sh = shaders.composite
    local bloomOn = settings.bloom > 0 and shaders.bright and shaders.blur
    send(sh, "bloom", bloomA)
    send(sh, "bloomStrength", bloomOn and settings.bloom * video.bloomStrength or 0)
    send(sh, "crt", settings.crt)
    send(sh, "time", fx.time)
    send(sh, "res", { width, height })
    send(sh, "lineSpacing", math.max(2, video.scanlineSpacing * scale))
    send(sh, "chroma", fx.chroma * settings.crt * 0.35)
    send(sh, "flash", { f[1], f[2], f[3], f[4] })
    lg.setShader(sh)
    lg.setColor(1, 1, 1, 1)
    lg.draw(scene)
    lg.setShader()
end

return Post
