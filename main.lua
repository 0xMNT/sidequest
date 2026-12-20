-- Entry point: wires LÖVE callbacks to input, game logic and rendering.
local config = require("src.config")
local Game = require("src.game")
local Input = require("src.input")
local Render = require("src.render")
local UI = require("src.ui")
local Audio = require("src.audio.manager")
local Settings = require("src.settings")
local FX = require("src.fx")
local Post = require("src.post")
local Menu = require("src.menu")

local game
local settings
local scale = 1 -- real pixels per virtual unit

local function updateScale()
    local w, h = love.graphics.getDimensions()
    scale = h / config.virtualHeight
    game:setView(w / scale, config.virtualHeight)
    UI.resize(scale)
    Post.resize(w, h)
end

local function toVirtual(x, y)
    return x / scale, y / scale
end

local function pointerPressed(x, y, alt)
    local hit = UI.hitTest(game, x, y)
    if hit then game:pointerSelect(hit, alt) end
    return hit ~= nil
end

function love.load()
    love.graphics.setDefaultFilter("linear", "linear")
    love.graphics.setLineStyle("smooth")
    local platform = love.system.getOS()
    settings = Settings.load(config.settingsDefaults)
    game = Game.new({ canQuit = platform ~= "iOS" and platform ~= "Web", settings = settings })
    FX.setSettings(settings)
    Post.init()
    Menu.load()
    updateScale()
    Audio.load(settings)
    if os.getenv("NEON_SHOTS") then require("tools.shots")(function() return game end) end
end

function love.resize()
    updateScale()
end

function love.update(dt)
    local mx, my = Input.getMove()
    -- hit-stop: the simulation nearly freezes for a few frames on heavy impacts
    local gdt = dt
    if FX.hitStop > 0 then
        FX.hitStop = math.max(0, FX.hitStop - dt)
        if game.state == "playing" then gdt = dt * 0.06 end
    end
    game:update(gdt, mx, my)

    -- Presentation reacts to gameplay events; the logic never calls audio directly.
    local settingsChanged = false
    for _, ev in ipairs(game.events) do
        if ev.name == "settings" then
            settingsChanged = true
        else
            Audio.event(ev.name, ev.arg)
            FX.event(ev.name, ev.arg)
            UI.event(ev.name, ev.arg)
            Menu.event(ev.name, game)
        end
    end
    game.events = {}
    if settingsChanged then
        Audio.applySettings(settings)
        Settings.save(settings)
    end
    Audio.update(dt, game)
    FX.update(dt, game)
    UI.update(dt, game)
    Menu.update(dt, game, settings)
    if game.state ~= "playing" then Input.clearTouch() end
    if game.quitRequested then love.event.quit() end
end

function love.draw()
    local lg = love.graphics
    Post.begin(settings)
    if not Menu.covering() then
        Post.background(game, FX, scale, settings)
        lg.push()
        lg.scale(scale)
        Render.draw(game, FX, settings)
        lg.pop()
    end
    Menu.drawScene(game, scale, settings) -- menu backdrop and motif (also fades out into the game)
    Post.bloomPass(settings) -- no-op in the print style
    lg.push()
    lg.scale(scale)
    UI.draw(game, Input)
    lg.pop()
    Post.finish(settings, FX, scale)
end

function love.keypressed(key, scancode)
    if key == "f11" or (key == "return" and love.keyboard.isDown("lalt", "ralt")) then
        love.window.setFullscreen(not love.window.getFullscreen())
        updateScale()
        return
    end
    local action = Input.keyAction(key, scancode)
    if action then game:action(action) end
end

function love.gamepadpressed(_, button)
    local action = Input.gamepadAction(button)
    if action then game:action(action) end
end

function love.mousepressed(x, y, button, istouch)
    if istouch or (button ~= 1 and button ~= 2) then return end -- touches are handled in touchpressed
    local vx, vy = toVirtual(x, y)
    pointerPressed(vx, vy, button == 2) -- right click: lock offers
end

function love.mousemoved(x, y, _, _, istouch)
    if istouch then return end
    local hit = UI.hitTest(game, toVirtual(x, y))
    if hit then
        if love.mouse.isDown(1) then game:pointerDrag(hit) end
        game:pointerHover(hit)
    end
end

function love.touchpressed(id, x, y)
    local vx, vy = toVirtual(x, y)
    if not pointerPressed(vx, vy) and game.state == "playing" then
        Input.touchPressed(id, vx, vy)
    end
end

function love.touchmoved(id, x, y)
    local vx, vy = toVirtual(x, y)
    if game.state == "settings" then
        local hit = UI.hitTest(game, vx, vy)
        if hit then game:pointerDrag(hit) end
    end
    Input.touchMoved(id, vx, vy)
end

function love.touchreleased(id)
    Input.touchReleased(id)
end

function love.focus(focused)
    if not focused then
        game:onFocusLost()
        Input.clearTouch()
    end
end
