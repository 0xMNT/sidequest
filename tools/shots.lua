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
    at(10.5, nil, "08_wave")
    at(10.6, press(function() local g = getGame(); g.waveTime = g.waveDef.duration end))
    at(11.2, nil, "09_waveclear")
    at(15.5, nil, "10_shop")
    at(15.6, press(function() local g = getGame(); g:pointerSelect({ kind = "weapons", index = 1 }) end))
    at(16.2, nil, "11_popup")
    at(16.3, key("escape"))
    at(16.6, key("tab"))
    at(17.2, nil, "12_stats")
    at(17.3, key("tab"))
    at(17.5, key("escape"))
    at(18.1, nil, "13_pause")
    at(18.2, press(function() getGame():activate("mainmenu") end))
    at(19.5, nil, "14_menu_with_save")
    at(19.6, key("return"))
    at(20.3, nil, "15_playmenu")
    at(20.6, function() love.event.quit() end)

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
