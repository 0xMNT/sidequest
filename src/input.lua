-- Input mapping: keyboard, gamepad and a floating touch joystick.
-- Produces a movement vector and abstract actions for the game.
local sqrt, min = math.sqrt, math.min

local Input = {}

Input.JOYSTICK_RADIUS = 60
local DEADZONE = 0.2

-- Scancodes keep WASD on the same physical keys on QWERTZ/AZERTY layouts.
local scancodeActions = {
    w = "up", a = "left", s = "down", d = "right",
    ["1"] = "choice1", ["2"] = "choice2", ["3"] = "choice3", ["4"] = "choice4",
}
local keyActions = {
    up = "up", down = "down", left = "left", right = "right",
    ["return"] = "confirm", kpenter = "confirm", space = "confirm",
    escape = "pause", p = "pause", backspace = "back",
    kp1 = "choice1", kp2 = "choice2", kp3 = "choice3", kp4 = "choice4",
    r = "reroll", l = "lock", tab = "stats", n = "next",
}
local gamepadActions = {
    dpup = "up", dpdown = "down", dpleft = "left", dpright = "right",
    a = "confirm", b = "back", start = "pause", back = "pause",
    x = "lock", y = "reroll", leftshoulder = "stats", rightshoulder = "next",
}

Input.touch = nil -- active joystick: { id, ox, oy, x, y }

function Input.keyAction(key, scancode)
    return scancodeActions[scancode] or keyActions[key]
end

function Input.gamepadAction(button)
    return gamepadActions[button]
end

function Input.getMove()
    local x, y = 0, 0
    local isKey, isScan = love.keyboard.isDown, love.keyboard.isScancodeDown
    if isScan("a") or isKey("left") then x = x - 1 end
    if isScan("d") or isKey("right") then x = x + 1 end
    if isScan("w") or isKey("up") then y = y - 1 end
    if isScan("s") or isKey("down") then y = y + 1 end

    for _, js in ipairs(love.joystick.getJoysticks()) do
        if js:isGamepad() then
            local ax, ay = js:getGamepadAxis("leftx"), js:getGamepadAxis("lefty")
            local len = sqrt(ax * ax + ay * ay)
            if len > DEADZONE then
                local k = (min(len, 1) - DEADZONE) / (1 - DEADZONE) / len
                x, y = x + ax * k, y + ay * k
            end
            if js:isGamepadDown("dpleft") then x = x - 1 end
            if js:isGamepadDown("dpright") then x = x + 1 end
            if js:isGamepadDown("dpup") then y = y - 1 end
            if js:isGamepadDown("dpdown") then y = y + 1 end
        end
    end

    local t = Input.touch
    if t then
        x = x + (t.x - t.ox) / Input.JOYSTICK_RADIUS
        y = y + (t.y - t.oy) / Input.JOYSTICK_RADIUS
    end

    local len = sqrt(x * x + y * y)
    if len > 1 then x, y = x / len, y / len end
    return x, y
end

-- Touch coordinates are in virtual (logical) units.
function Input.touchPressed(id, x, y)
    if not Input.touch then
        Input.touch = { id = id, ox = x, oy = y, x = x, y = y }
    end
end

function Input.touchMoved(id, x, y)
    local t = Input.touch
    if not t or t.id ~= id then return end
    t.x, t.y = x, y
    -- Drag the joystick base along when the finger moves far away.
    local maxD = Input.JOYSTICK_RADIUS * 1.5
    local dx, dy = x - t.ox, y - t.oy
    local d = sqrt(dx * dx + dy * dy)
    if d > maxD then
        t.ox, t.oy = x - dx / d * maxD, y - dy / d * maxD
    end
end

function Input.touchReleased(id)
    if Input.touch and Input.touch.id == id then Input.touch = nil end
end

function Input.clearTouch()
    Input.touch = nil
end

return Input
