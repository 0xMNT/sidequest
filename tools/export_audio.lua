-- Renders all sound effects and music stems to WAV files (no LÖVE needed).
-- Usage (from the project root): luajit tools/export_audio.lua [outdir]
-- Also prints peak/RMS/DC and the loop seam step for every file.
package.path = "./?.lua;" .. package.path

local Synth = require("src.audio.synth")
local SFX = require("src.audio.sfx")
local Music = require("src.audio.music")
local config = require("src.config")

local outdir = arg[1] or "audio_export"
os.execute("mkdir -p '" .. outdir .. "'")

local floor = math.floor

local function u32(v)
    return string.char(v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216) % 256)
end
local function u16(v) return string.char(v % 256, floor(v / 256) % 256) end

local function writeWav(path, buf, n, sr, loops)
    local f = assert(io.open(path, "wb"))
    local total = n * (loops or 1)
    f:write("RIFF", u32(36 + total * 2), "WAVE", "fmt ", u32(16), u16(1), u16(1), u32(sr), u32(sr * 2), u16(2), u16(16),
        "data", u32(total * 2))
    local chunk = {}
    for _ = 1, loops or 1 do
        for i = 1, n do
            local v = math.max(-1, math.min(1, buf[i]))
            local s = floor(v * 32767 + 0.5)
            if s < 0 then s = s + 65536 end
            chunk[#chunk + 1] = u16(s)
            if #chunk >= 4096 then f:write(table.concat(chunk)); chunk = {} end
        end
    end
    f:write(table.concat(chunk))
    f:close()
end

local function report(name, buf, n, sr)
    local a = Synth.analyze(buf, n)
    print(string.format("%-22s %6.2fs  peak %.2f  rms %.3f  dc %+.4f  seam %.4f", name, n / sr, a.peak, a.rms, a.dc, a.seam))
end

local sr = config.audio.sampleRate
for _, name in ipairs(SFX.names) do
    local buf, n = SFX.render(name, sr)
    writeWav(outdir .. "/sfx_" .. name .. ".wav", buf, n, sr)
    report("sfx_" .. name, buf, n, sr)
end

local msr = config.audio.musicSampleRate
for _, job in ipairs(Music.jobs()) do
    local buf, n = Music.renderStem(job.track, job.stem, msr)
    local name = "music_" .. job.track .. "_" .. job.stem
    writeWav(outdir .. "/" .. name .. ".wav", buf, n, msr, 2) -- two loops: listen for the seam
    report(name, buf, n, msr)
end

-- Full gameplay mix at maximum intensity (all stems summed), two loops.
local mix, mixN
for _, stem in ipairs(Music.tracks.game.stems) do
    local buf, n = Music.renderStem("game", stem.name, msr)
    if not mix then mix, mixN = Synth.buffer(n), n end
    Synth.mix(mix, buf, n)
end
writeWav(outdir .. "/music_game_fullmix.wav", mix, mixN, msr, 2)
report("music_game_fullmix", mix, mixN, msr)
print("written to " .. outdir .. "/")
