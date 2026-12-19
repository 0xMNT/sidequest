-- Checks the rendered soundtrack: exact loop length, click-free loop seam, levels.
-- Usage: luajit tools/check_music.lua   (needs ffmpeg)
local ffi = require("ffi")
local files = io.popen("ls assets/music/*.ogg"):read("*a")
local bad = 0
for path in files:gmatch("[^\n]+") do
    local p = io.popen("ffmpeg -v error -i '" .. path .. "' -f s16le -ac 2 -")
    local raw = p:read("*a"); p:close()
    local n = #raw / 4
    local s = ffi.cast("const int16_t*", raw)
    local function at(i, c) return s[(i % n) * 2 + c] / 32768 end
    -- typical sample step (99.9th percentile approximated by a histogram)
    local hist, steps = {}, 0
    local sum, peak = 0, 0
    for i = 1, n - 1 do
        for c = 0, 1 do
            local v = at(i, c)
            sum = sum + v * v
            if math.abs(v) > peak then peak = math.abs(v) end
            local d = math.floor(math.abs(v - at(i - 1, c)) * 2000)
            hist[d] = (hist[d] or 0) + 1
            steps = steps + 1
        end
    end
    local acc, p999 = 0, 0
    for d = 0, 4000 do
        acc = acc + (hist[d] or 0)
        if acc >= steps * 0.999 then p999 = d / 2000; break end
    end
    local seam = math.max(math.abs(at(0, 0) - at(n - 1, 0)), math.abs(at(0, 1) - at(n - 1, 1)))
    local loop = not path:find("gameover")
    local ok = (not loop) or seam <= p999
    if not ok then bad = bad + 1 end
    print(string.format("%-32s %6.1fs  rms %6.1f dB  peak %.2f  seam %.4f (p99.9 step %.4f) %s", path, n / 44100,
        10 * math.log10(sum / (2 * n)), peak, seam, p999, loop and (ok and "ok" or "CLICK") or "one-shot"))
end
os.exit(bad == 0 and 0 or 1)
