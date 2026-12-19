-- Entry point: wires LÖVE callbacks to input, game logic and rendering.
local config = require("src.config")
local Game = require("src.game")
local Input = require("src.input")
local Render = require("src.render")
local UI = require("src.ui")

local game
local scale = 1 -- real pixels per virtual unit

local function updateScale()
    local w, h = love.graphics.getDimensions()
    scale = h / config.virtualHeight
    game:setView(w / scale, config.virtualHeight)
    UI.resize(scale)
end

local function toVirtual(x, y)
    return x / scale, y / scale
end

local function pointerPressed(x, y)
    local hit = UI.hitTest(game, x, y)
    if hit then game:pointerSelect(hit) end
    return hit ~= nil
end

function love.load()
    love.graphics.setDefaultFilter("linear", "linear")
    love.graphics.setLineStyle("smooth")
    local os = love.system.getOS()
    game = Game.new({ canQuit = os ~= "iOS" and os ~= "Web" })
    updateScale()
end

function love.resize()
    updateScale()
end

function love.update(dt)
    local mx, my = Input.getMove()
    game:update(dt, mx, my)
    if game.state ~= "playing" then Input.clearTouch() end
    if game.quitRequested then love.event.quit() end
end

function love.draw()
    love.graphics.push()
    love.graphics.scale(scale)
    Render.draw(game)
    UI.draw(game, Input)
    love.graphics.pop()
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
    if istouch or button ~= 1 then return end -- touches are handled in touchpressed
    pointerPressed(toVirtual(x, y))
end

function love.mousemoved(x, y, _, _, istouch)
    if istouch then return end
    local hit = UI.hitTest(game, toVirtual(x, y))
    if hit then game:pointerHover(hit) end
end

function love.touchpressed(id, x, y)
    local vx, vy = toVirtual(x, y)
    if not pointerPressed(vx, vy) and game.state == "playing" then
        Input.touchPressed(id, vx, vy)
    end
end

function love.touchmoved(id, x, y)
    Input.touchMoved(id, toVirtual(x, y))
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
