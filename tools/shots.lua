-- Visual check: plays a scripted sequence in the real game and saves screenshots.
-- Usage: NEON_SHOTS=1 love .   (PNG files land in the LÖVE save folder under shots/)
-- Optional: NEON_SHOTS_SIZE=720x1280 for portrait.
return function(getGame)
    local steps = {}
    local function at(t, fn, shot) steps[#steps + 1] = { t = t, fn = fn, shot = shot } end
    local function key(k) return function() love.keypressed(k, k) end end
    local function press(fn) return fn end

    at(0.25, nil, "01_boot")
    at(1.2, nil, "02_menu_intro")
    at(3.0, nil, "03_menu")
    at(3.1, key("down"))
    at(3.6, nil, "04_menu_focus_settings")
    at(3.7, key("return"))
    at(4.6, nil, "05_settings")
    at(4.7, press(function()
        local g = getGame()
        for i, it in ipairs(g:menuItems()) do if it.id == "controls" then g.menuIndex = i end end
        love.keypressed("return", "return")
    end))
    at(5.4, nil, "06_controls")
    at(5.5, key("escape"))
    at(5.7, key("escape"))
    at(6.3, key("up"))
    at(6.6, key("return"))
    at(7.3, nil, "07_transition")
    at(9.9, press(function() -- crates: off-screen in several directions, one visible
        local g = getGame()
        local p = g.player
        for _, o in ipairs({ { 900, -40 }, { -700, -600 }, { 120, 900 }, { -1200, 200 }, { 0, -900 }, { 180, 90 } }) do
            g.crates[#g.crates + 1] = { x = p.x + o[1], y = p.y + o[2], life = 30, maxLife = 30, phase = #g.crates }
        end
    end))
    at(10.5, nil, "08_wave")
    -- movement: scripted stick input (camera lead, trail, motes, stretch and bank)
    local move = { 0, 0 }
    local Input = require("src.input")
    local getMove = Input.getMove
    Input.getMove = function(...)
        if move[1] ~= 0 or move[2] ~= 0 then return move[1], move[2] end
        return getMove(...)
    end
    at(10.55, press(function() move[1], move[2] = 0.8, -0.6 end))
    at(11.2, nil, "08b_moving")
    at(11.6, press(function() move[1], move[2] = -0.9, 0.45 end))
    at(11.72, nil, "08c_turning")
    at(12.1, press(function() move[1], move[2] = 0, 0 end))
    at(12.15, press(function()
        local g = getGame()
        g:emit("explosion", { x = g.player.x + 140, y = g.player.y + 40, radius = 90, kind = "bomb" })
    end))
    at(12.35, nil, "08d_ripple")
    at(12.9, nil, "08e_stopped")
    at(12.4, press(function() -- crowd: all enemy types around the player for a depth check
        local g = getGame()
        local Enemy = require("src.enemy")
        local p = g.player
        local types = { "grunt", "runner", "tank" }
        for i = 1, tonumber(os.getenv("NEON_SHOTS_CROWD") or 70) do
            local a, d = i * 2.4, 90 + (i % 10) * 28
            g.enemies[#g.enemies + 1] = Enemy.new(types[i % 3 + 1], p.x + math.cos(a) * d, p.y + math.sin(a) * d, g.waveDef)
        end
    end))
    at(12.95, nil, "08f_crowd")
    at(13.0, press(function() local g = getGame(); g.waveTime = g.waveDef.duration end))
    at(13.6, nil, "09_waveclear")
    at(17.9, nil, "10_shop")
    at(18.0, press(function() local g = getGame(); g:pointerSelect({ kind = "weapons", index = 1 }) end))
    at(18.6, nil, "11_popup")
    at(18.7, key("escape"))
    at(19.0, key("tab"))
    at(19.6, nil, "12_stats")
    at(19.7, key("tab"))
    at(19.9, key("escape"))
    at(20.5, nil, "13_pause")
    at(20.6, press(function() getGame():activate("mainmenu") end))
    at(21.9, nil, "14_menu_with_save")
    at(22.0, key("return"))
    at(22.7, nil, "15_playmenu")
    at(23.0, function() love.event.quit() end)

    local size = os.getenv("NEON_SHOTS_SIZE")
    if size then
        local sw, sh = size:match("(%d+)x(%d+)")
        love.window.setMode(tonumber(sw), tonumber(sh), { resizable = true })
        love.resize(tonumber(sw), tonumber(sh))
    end
    local prefix = size and (size .. "_") or ""
    love.filesystem.createDirectory("shots")
    love.filesystem.remove("run.lua")
    getGame():refreshSave()
    -- CPU time of love.draw (printed at the end): a rough cost check for crowded scenes
    local draw, drawCpu, drawFrames = love.draw, 0, 0
    love.draw = function()
        local t0 = os.clock()
        draw()
        if #getGame().enemies >= 200 then -- crowded frames only
            drawCpu, drawFrames = drawCpu + os.clock() - t0, drawFrames + 1
        end
    end
    local quit = love.event.quit
    love.event.quit = function(...)
        if drawFrames > 0 then print(string.format("draw cpu with 200+ enemies: %.2f ms avg over %d frames", drawCpu / drawFrames * 1000, drawFrames)) end
        return quit(...)
    end
    local clock, idx = 0, 1
    local update = love.update
    love.update = function(dt)
        update(dt)
        clock = clock + dt
        while steps[idx] and clock >= steps[idx].t do
            local s = steps[idx]
            if s.fn then s.fn() end
            if s.shot then
                local name = s.shot
                love.graphics.captureScreenshot(function(img) img:encode("png", "shots/" .. prefix .. name .. ".png") end)
            end
            idx = idx + 1
        end
    end
end
