-- Sound effect design. Every recipe renders a short one-shot into a float buffer.
-- Shared tonal center: A minor / A major, so effects fit the music.
local Synth = require("src.audio.synth")

local note, mtof, floor = Synth.note, Synth.mtof, math.floor

local SFX = {}
local recipes = {}

local function new(sr, seconds)
    local n = floor(seconds * sr)
    return Synth.buffer(n), n
end

-- Short "pew": falling pulse, airy transient, small low thump.
recipes.shoot = function(sr)
    local b, n = new(sr, 0.14)
    note(b, sr, 0, { wave = "pulse", width = 0.35, freq = 1250, freqEnd = 420, glide = 0.07,
        a = 0.001, d = 0.05, r = 0.03, gain = 0.5,
        filter = { kind = "lp", cutoff = 1800, env = 3500, envDecay = 0.03, q = 0.9 } })
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.012, r = 0.01, gain = 0.16,
        filter = { kind = "bp", cutoff = 3000, q = 0.7 }, seed = 3 })
    note(b, sr, 0, { wave = "sine", freq = 220, freqEnd = 90, glide = 0.05, a = 0.001, d = 0.04, r = 0.02, gain = 0.3 })
    return b, n
end

-- Heavier volley (3+ projectiles): detuned body plus a fifth, lower and wider.
recipes.shoot_multi = function(sr)
    local b, n = new(sr, 0.18)
    note(b, sr, 0, { wave = "saw", detune = { -12, 12 }, freq = 900, freqEnd = 300, glide = 0.08,
        a = 0.001, d = 0.06, r = 0.04, gain = 0.45,
        filter = { kind = "lp", cutoff = 1200, env = 3000, envDecay = 0.035, q = 1.1 } })
    note(b, sr, 0, { wave = "pulse", width = 0.25, freq = 1350, freqEnd = 450, glide = 0.08,
        a = 0.001, d = 0.05, r = 0.03, gain = 0.25, filter = { kind = "lp", cutoff = 3500 } })
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.02, r = 0.01, gain = 0.25,
        filter = { kind = "bp", cutoff = 4000, q = 0.8 }, seed = 5 })
    note(b, sr, 0, { wave = "sine", freq = 160, freqEnd = 60, glide = 0.07, a = 0.001, d = 0.06, r = 0.03, gain = 0.45 })
    return b, n
end

-- Enemy hit: glassy FM tick with a tiny click.
recipes.hit = function(sr)
    local b, n = new(sr, 0.08)
    note(b, sr, 0, { wave = "sine", freq = 900, freqEnd = 600, glide = 0.04, a = 0.001, d = 0.03, r = 0.02,
        gain = 0.5, fm = { ratio = 2.01, index = 1.6, decay = 0.012 } })
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.006, r = 0.004, gain = 0.2,
        filter = { kind = "bp", cutoff = 2200, q = 1.2 }, seed = 9 })
    local f = Synth.filter("lp", 4500, 0.7, sr)
    for i = 1, n do b[i] = f:process(b[i]) end
    return b, n
end

-- Enemy defeated: round "pop" with a short crunchy burst.
recipes.kill = function(sr)
    local b, n = new(sr, 0.24)
    note(b, sr, 0, { wave = "sine", freq = 560, freqEnd = 120, glide = 0.11, a = 0.001, d = 0.09, r = 0.05, gain = 0.55 })
    note(b, sr, 0, { wave = "pulse", width = 0.5, freq = 280, freqEnd = 70, glide = 0.09, a = 0.001, d = 0.05, r = 0.04,
        gain = 0.22, filter = { kind = "lp", cutoff = 900, env = 1800, envDecay = 0.04 } })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.07, r = 0.05, gain = 0.35,
        filter = { kind = "lp", cutoff = 1200, env = 4000, envDecay = 0.05, q = 0.8 }, seed = 17 })
    return b, n
end

-- Tough enemy defeated: deep boom with a filtered noise tail.
recipes.explode = function(sr)
    local b, n = new(sr, 0.95)
    note(b, sr, 0, { wave = "sine", freq = 130, freqEnd = 36, glide = 0.35, a = 0.002, d = 0.35, r = 0.25, gain = 0.85 })
    note(b, sr, 0, { wave = "noise", a = 0.002, d = 0.35, r = 0.35, gain = 0.6,
        filter = { kind = "lp", cutoff = 250, env = 2600, envDecay = 0.12, q = 0.9 }, seed = 23 })
    note(b, sr, 0, { wave = "saw", detune = { -20, 20 }, freq = 90, freqEnd = 40, glide = 0.3, a = 0.002, d = 0.2, r = 0.2,
        gain = 0.3, filter = { kind = "lp", cutoff = 400, env = 900, envDecay = 0.1 } })
    Synth.saturate(b, n, 1.6)
    Synth.reverb(b, n, sr, 0.18, 0.7, 0.4)
    return b, n
end

-- Player takes damage: warm, slightly saturated downward growl.
recipes.hurt = function(sr)
    local b, n = new(sr, 0.36)
    note(b, sr, 0, { wave = "saw", detune = { -15, 15 }, freq = 300, freqEnd = 95, glide = 0.2, a = 0.002, d = 0.16, r = 0.08,
        gain = 0.5, filter = { kind = "lp", cutoff = 700, env = 2200, envDecay = 0.06, q = 2.0 } })
    note(b, sr, 0, { wave = "pulse", width = 0.5, freq = 150, freqEnd = 50, glide = 0.2, a = 0.002, d = 0.15, r = 0.08,
        gain = 0.3, filter = { kind = "lp", cutoff = 600 } })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.06, r = 0.04, gain = 0.3,
        filter = { kind = "bp", cutoff = 1100, q = 0.9 }, seed = 31 })
    Synth.saturate(b, n, 2.2)
    return b, n
end

-- XP pickup: small glass bell. The manager raises its pitch along a pentatonic scale for combos.
recipes.pickup = function(sr)
    local b, n = new(sr, 0.2)
    note(b, sr, 0, { wave = "sine", freq = mtof(81), a = 0.002, d = 0.09, r = 0.06, gain = 0.5,
        fm = { ratio = 2, index = 1.2, decay = 0.03 } })
    note(b, sr, 0, { wave = "tri", freq = mtof(93), a = 0.002, d = 0.05, r = 0.04, gain = 0.18 })
    return b, n
end

-- Level up: rising A major arpeggio with echoes and a shimmering chord.
recipes.levelup = function(sr)
    local b, n = new(sr, 1.5)
    local step = 0.07
    for i, m in ipairs({ 69, 73, 76, 81, 85 }) do
        local start = floor((i - 1) * step * sr)
        note(b, sr, start, { wave = "pulse", width = 0.25, freq = mtof(m), a = 0.003, d = 0.12, s = 0.25, dur = 0.1, r = 0.08,
            gain = 0.3, filter = { kind = "lp", cutoff = 2500, env = 2500, envDecay = 0.05 } })
        note(b, sr, start, { wave = "tri", freq = mtof(m), a = 0.003, d = 0.2, r = 0.1, gain = 0.25 })
    end
    local t = floor(5 * step * sr)
    for _, m in ipairs({ 69, 76, 81, 85 }) do
        note(b, sr, t, { wave = "saw", detune = { -8, 8 }, freq = mtof(m), a = 0.02, d = 0.5, s = 0.4, dur = 0.45, r = 0.4,
            gain = 0.12, filter = { kind = "lp", cutoff = 1600, env = 2500, envDecay = 0.2 } })
    end
    Synth.delay(b, n, sr, 0.16, 0.35, 0.35, 0.35)
    Synth.reverb(b, n, sr, 0.25, 0.8, 0.3)
    return b, n
end

-- Upgrade chosen: confident two-note FM chime plus an airy swish.
recipes.upgrade = function(sr)
    local b, n = new(sr, 0.8)
    note(b, sr, 0, { wave = "sine", freq = mtof(76), a = 0.002, d = 0.3, r = 0.2, gain = 0.45,
        fm = { ratio = 3, index = 1.5, decay = 0.08 } })
    note(b, sr, floor(0.09 * sr), { wave = "sine", freq = mtof(81), a = 0.002, d = 0.45, r = 0.3, gain = 0.5,
        fm = { ratio = 3, index = 1.5, decay = 0.1 } })
    note(b, sr, 0, { wave = "noise", a = 0.08, d = 0.1, dur = 0.12, r = 0.1, gain = 0.15,
        filter = { kind = "bp", cutoff = 800, env = 5000, envDecay = 0.1, q = 1.5 }, seed = 41 })
    Synth.reverb(b, n, sr, 0.25, 0.8, 0.3)
    return b, n
end

-- Wave / boss warning: two low detuned horn swells, filter opening and closing.
recipes.wave = function(sr)
    local b, n = new(sr, 1.4)
    for k = 0, 1 do
        local start = floor(k * 0.42 * sr)
        note(b, sr, start, { wave = "saw", detune = { -10, 0, 10 }, freq = mtof(45), a = 0.03, d = 0.4, s = 0.6, dur = 0.3,
            r = 0.15, gain = 0.5, filter = { kind = "lp", cutoff = 300, env = 1600, envDecay = 0.15, q = 1.6 } })
        note(b, sr, start, { wave = "pulse", width = 0.5, freq = mtof(33), a = 0.03, d = 0.4, s = 0.6, dur = 0.3, r = 0.15,
            gain = 0.35, filter = { kind = "lp", cutoff = 400 } })
        note(b, sr, start, { wave = "sine", freq = 90, freqEnd = 45, glide = 0.2, a = 0.002, d = 0.25, r = 0.1, gain = 0.5 })
    end
    Synth.saturate(b, n, 1.5)
    Synth.reverb(b, n, sr, 0.22, 0.82, 0.35)
    return b, n
end

-- Menu sounds: soft triangle blips.
recipes.menu_move = function(sr)
    local b, n = new(sr, 0.07)
    note(b, sr, 0, { wave = "tri", freq = mtof(76), a = 0.001, d = 0.025, r = 0.02, gain = 0.5,
        filter = { kind = "lp", cutoff = 3000 } })
    return b, n
end

recipes.menu_confirm = function(sr)
    local b, n = new(sr, 0.22)
    note(b, sr, 0, { wave = "tri", freq = mtof(76), a = 0.001, d = 0.04, r = 0.03, gain = 0.45 })
    note(b, sr, floor(0.055 * sr), { wave = "tri", freq = mtof(83), a = 0.001, d = 0.08, r = 0.06, gain = 0.5 })
    note(b, sr, floor(0.055 * sr), { wave = "sine", freq = mtof(95), a = 0.001, d = 0.05, r = 0.04, gain = 0.12 })
    return b, n
end

recipes.menu_back = function(sr)
    local b, n = new(sr, 0.2)
    note(b, sr, 0, { wave = "tri", freq = mtof(83), a = 0.001, d = 0.04, r = 0.03, gain = 0.45 })
    note(b, sr, floor(0.055 * sr), { wave = "tri", freq = mtof(76), a = 0.001, d = 0.07, r = 0.05, gain = 0.45 })
    return b, n
end

-- Game start: filtered noise riser into a wide A minor stab with a kick.
recipes.start = function(sr)
    local b, n = new(sr, 1.8)
    local hit = floor(0.55 * sr)
    note(b, sr, 0, { wave = "noise", a = 0.5, d = 0.1, s = 1, dur = 0.55, r = 0.02, gain = 0.25,
        filter = { kind = "bp", cutoff = 300, q = 2.0 }, seed = 51 })
    note(b, sr, 0, { wave = "saw", detune = { -10, 10 }, freq = mtof(45), freqEnd = mtof(57), glide = 0.55,
        a = 0.4, d = 0.2, s = 1, dur = 0.55, r = 0.03, gain = 0.15, filter = { kind = "lp", cutoff = 600 } })
    for _, m in ipairs({ 57, 64, 69, 72, 76 }) do
        note(b, sr, hit, { wave = "saw", detune = { -9, 9 }, freq = mtof(m), a = 0.004, d = 0.35, s = 0.25, dur = 0.4, r = 0.5,
            gain = 0.12, filter = { kind = "lp", cutoff = 900, env = 3500, envDecay = 0.12, q = 1.0 } })
    end
    note(b, sr, hit, { wave = "sine", freq = 150, freqEnd = 45, glide = 0.09, a = 0.001, d = 0.3, r = 0.05, gain = 0.8 })
    Synth.delay(b, n, sr, 0.27, 0.3, 0.3, 0.4)
    Synth.reverb(b, n, sr, 0.3, 0.84, 0.3)
    return b, n
end

-- Victory: bright fanfare arpeggio resolving into a held A major chord.
recipes.victory = function(sr)
    local b, n = new(sr, 3.2)
    local step = 0.13
    local melody = { 69, 73, 76, 81, 76, 81, 85, 88 }
    for i, m in ipairs(melody) do
        local start = floor((i - 1) * step * sr)
        note(b, sr, start, { wave = "pulse", width = 0.25, freq = mtof(m), a = 0.004, d = 0.15, s = 0.4, dur = 0.11, r = 0.1,
            gain = 0.28, filter = { kind = "lp", cutoff = 3000, env = 2000, envDecay = 0.06 } })
    end
    local t = floor(#melody * step * sr)
    for _, m in ipairs({ 57, 64, 69, 73, 76, 81 }) do
        note(b, sr, t, { wave = "saw", detune = { -9, 9 }, freq = mtof(m), a = 0.03, d = 1.2, s = 0.5, dur = 1.2, r = 0.8,
            gain = 0.1, filter = { kind = "lp", cutoff = 1400, env = 2500, envDecay = 0.4 } })
    end
    note(b, sr, t, { wave = "sine", freq = mtof(93), a = 0.004, d = 0.8, r = 0.6, gain = 0.25,
        fm = { ratio = 3, index = 1.2, decay = 0.2 } })
    note(b, sr, t, { wave = "sine", freq = 140, freqEnd = 45, glide = 0.1, a = 0.001, d = 0.3, r = 0.05, gain = 0.6 })
    Synth.delay(b, n, sr, 0.39, 0.3, 0.3, 0.4)
    Synth.reverb(b, n, sr, 0.3, 0.85, 0.3)
    return b, n
end

-- Game over: slow falling A minor line, filters closing, low drone fading out.
recipes.gameover = function(sr)
    local b, n = new(sr, 3.0)
    local step = 0.24
    for i, m in ipairs({ 76, 72, 69, 64 }) do
        local start = floor((i - 1) * step * sr)
        note(b, sr, start, { wave = "pulse", width = 0.4, freq = mtof(m), a = 0.005, d = 0.25, s = 0.3, dur = 0.2, r = 0.2,
            gain = 0.28, filter = { kind = "lp", cutoff = 2200 - i * 350, env = 800, envDecay = 0.1 } })
    end
    local t = floor(4 * step * sr)
    for _, m in ipairs({ 45, 52, 57, 60 }) do
        note(b, sr, t, { wave = "saw", detune = { -12, 12 }, freq = mtof(m), freqEnd = mtof(m) * 0.97, glide = 1.5,
            a = 0.05, d = 1.0, s = 0.5, dur = 1.0, r = 0.9, gain = 0.13,
            filter = { kind = "lp", cutoff = 300, env = 900, envDecay = 0.5 } })
    end
    Synth.delay(b, n, sr, 0.36, 0.35, 0.3, 0.5)
    Synth.reverb(b, n, sr, 0.35, 0.86, 0.4)
    return b, n
end

SFX.names = {}
for name in pairs(recipes) do SFX.names[#SFX.names + 1] = name end
table.sort(SFX.names)

-- Returns a mastered float buffer and its length.
function SFX.render(name, sr)
    local b, n = recipes[name](sr)
    Synth.finish(b, n, 0.89, false)
    return b, n
end

return SFX
