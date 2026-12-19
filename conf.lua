-- LÖVE configuration (runs before main.lua).
function love.conf(t)
    t.identity = "neon-survivor"
    t.version = "11.5"
    t.console = false

    t.window.title = "Neon Survivor"
    t.window.width = 1280
    t.window.height = 720
    t.window.minwidth = 640
    t.window.minheight = 360
    t.window.resizable = true
    t.window.highdpi = true
    t.window.vsync = 1
    t.window.msaa = 4

    -- Unused modules stay disabled (faster start, fewer mobile permissions).
    t.modules.physics = false
    t.modules.video = false
    t.modules.audio = false
    t.modules.sound = false
end
