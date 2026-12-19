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

-- Flux pickup: small glass bell. The manager raises its pitch along a pentatonic scale for combos.
recipes.pickup = function(sr)
    local b, n = new(sr, 0.2)
    note(b, sr, 0, { wave = "sine", freq = mtof(81), a = 0.002, d = 0.09, r = 0.06, gain = 0.5,
        fm = { ratio = 2, index = 1.2, decay = 0.03 } })
    note(b, sr, 0, { wave = "tri", freq = mtof(93), a = 0.002, d = 0.05, r = 0.04, gain = 0.18 })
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

-- Menu sounds: soft, rounded "glass bead" ticks with a short room tail.
recipes.menu_move = function(sr)
    local b, n = new(sr, 0.16)
    note(b, sr, 0, { wave = "sine", freq = mtof(81), a = 0.002, d = 0.035, r = 0.03, gain = 0.42,
        fm = { ratio = 2.0, index = 0.6, decay = 0.015 } })
    note(b, sr, 0, { wave = "tri", freq = mtof(69), a = 0.002, d = 0.03, r = 0.02, gain = 0.18,
        filter = { kind = "lp", cutoff = 1800 } })
    Synth.reverb(b, n, sr, 0.16, 0.6, 0.5)
    return b, n
end

recipes.menu_confirm = function(sr)
    local b, n = new(sr, 0.42)
    note(b, sr, 0, { wave = "sine", freq = mtof(76), a = 0.002, d = 0.06, r = 0.05, gain = 0.38,
        fm = { ratio = 2.0, index = 0.8, decay = 0.03 } })
    note(b, sr, floor(0.06 * sr), { wave = "sine", freq = mtof(83), a = 0.002, d = 0.12, r = 0.1, gain = 0.4,
        fm = { ratio = 2.0, index = 0.8, decay = 0.05 } })
    note(b, sr, floor(0.06 * sr), { wave = "tri", freq = mtof(88), a = 0.004, d = 0.1, r = 0.1, gain = 0.1,
        filter = { kind = "lp", cutoff = 2600 } })
    Synth.reverb(b, n, sr, 0.22, 0.7, 0.45)
    return b, n
end

recipes.menu_back = function(sr)
    local b, n = new(sr, 0.36)
    note(b, sr, 0, { wave = "sine", freq = mtof(83), a = 0.002, d = 0.05, r = 0.04, gain = 0.36,
        fm = { ratio = 2.0, index = 0.6, decay = 0.03 } })
    note(b, sr, floor(0.06 * sr), { wave = "sine", freq = mtof(76), a = 0.002, d = 0.09, r = 0.08, gain = 0.34,
        fm = { ratio = 2.0, index = 0.5, decay = 0.04 } })
    Synth.reverb(b, n, sr, 0.2, 0.7, 0.45)
    return b, n
end

-- Game start: soft airy swell into a warm A minor chord with a round low thump.
recipes.start = function(sr)
    local b, n = new(sr, 1.8)
    local hit = floor(0.55 * sr)
    note(b, sr, 0, { wave = "noise", a = 0.5, d = 0.1, s = 1, dur = 0.55, r = 0.08, gain = 0.12,
        filter = { kind = "bp", cutoff = 300, q = 2.0 }, seed = 51 })
    note(b, sr, 0, { wave = "saw", detune = { -10, 10 }, freq = mtof(45), freqEnd = mtof(57), glide = 0.55,
        a = 0.4, d = 0.2, s = 1, dur = 0.55, r = 0.03, gain = 0.15, filter = { kind = "lp", cutoff = 600 } })
    for _, m in ipairs({ 57, 64, 69, 72, 76 }) do
        note(b, sr, hit, { wave = "saw", detune = { -9, 9 }, freq = mtof(m), a = 0.03, d = 0.4, s = 0.3, dur = 0.45, r = 0.6,
            gain = 0.1, filter = { kind = "lp", cutoff = 700, env = 1800, envDecay = 0.2, q = 0.8 } })
    end
    note(b, sr, hit, { wave = "sine", freq = 120, freqEnd = 45, glide = 0.12, a = 0.004, d = 0.3, r = 0.08, gain = 0.5 })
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

---------------------------------------------------------------- weapons

-- Plasma laser: bright descending sizzle with a hot noise crackle.
recipes.laser = function(sr)
    local b, n = new(sr, 0.26)
    note(b, sr, 0, { wave = "saw", detune = { -14, 14 }, freq = 1900, freqEnd = 700, glide = 0.18, a = 0.001, d = 0.12,
        r = 0.08, gain = 0.32, filter = { kind = "lp", cutoff = 2400, env = 3000, envDecay = 0.05, q = 2.2 } })
    note(b, sr, 0, { wave = "sine", freq = 880, freqEnd = 440, glide = 0.15, a = 0.001, d = 0.1, r = 0.06, gain = 0.25,
        fm = { ratio = 1.5, index = 2.5, decay = 0.06 } })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.1, r = 0.08, gain = 0.18,
        filter = { kind = "hp", cutoff = 3500, q = 0.7 }, seed = 61 })
    return b, n
end

-- Chain lightning: harsh FM buzz with a crackling noise burst.
recipes.zap = function(sr)
    local b, n = new(sr, 0.24)
    note(b, sr, 0, { wave = "pulse", width = 0.15, freq = 220, freqEnd = 160, glide = 0.15, a = 0.001, d = 0.1, r = 0.08,
        gain = 0.3, fm = { ratio = 7.1, index = 4, decay = 0.08 }, filter = { kind = "lp", cutoff = 4200, q = 1.2 } })
    for k = 0, 3 do
        note(b, sr, floor(k * 0.028 * sr), { wave = "noise", a = 0.0005, d = 0.018, r = 0.01, gain = 0.3,
            filter = { kind = "bp", cutoff = 2500 + k * 900, q = 1.4 }, seed = 63 + k })
    end
    Synth.saturate(b, n, 1.8)
    return b, n
end

-- Frost cannon: glassy high ping with a cold airy hiss.
recipes.frost = function(sr)
    local b, n = new(sr, 0.22)
    note(b, sr, 0, { wave = "sine", freq = mtof(93), freqEnd = mtof(88), glide = 0.08, a = 0.001, d = 0.08, r = 0.06,
        gain = 0.35, fm = { ratio = 3.5, index = 1.4, decay = 0.04 } })
    note(b, sr, 0, { wave = "noise", a = 0.002, d = 0.07, r = 0.05, gain = 0.16,
        filter = { kind = "hp", cutoff = 5000, q = 0.8 }, seed = 71 })
    return b, n
end

-- Cluster bomb launch: hollow "thoonk" mortar.
recipes.bomb = function(sr)
    local b, n = new(sr, 0.3)
    note(b, sr, 0, { wave = "sine", freq = 240, freqEnd = 110, glide = 0.12, a = 0.001, d = 0.12, r = 0.08, gain = 0.6 })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.05, r = 0.04, gain = 0.25,
        filter = { kind = "bp", cutoff = 700, q = 1.5 }, seed = 73 })
    note(b, sr, floor(0.05 * sr), { wave = "tri", freq = 520, freqEnd = 900, glide = 0.18, a = 0.01, d = 0.12, r = 0.06,
        gain = 0.08 })
    return b, n
end

-- Small explosion (bomb, bomblet, wildfire): punchy noise pop.
recipes.blast = function(sr)
    local b, n = new(sr, 0.45)
    note(b, sr, 0, { wave = "sine", freq = 160, freqEnd = 45, glide = 0.18, a = 0.001, d = 0.18, r = 0.12, gain = 0.7 })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.16, r = 0.15, gain = 0.55,
        filter = { kind = "lp", cutoff = 500, env = 3500, envDecay = 0.06, q = 0.8 }, seed = 79 })
    Synth.saturate(b, n, 1.8)
    return b, n
end

-- Energy pulse: deep sub whoomp with a rising airy shell.
recipes.pulse = function(sr)
    local b, n = new(sr, 0.55)
    note(b, sr, 0, { wave = "sine", freq = 95, freqEnd = 38, glide = 0.3, a = 0.002, d = 0.3, r = 0.15, gain = 0.85 })
    note(b, sr, 0, { wave = "noise", a = 0.01, d = 0.25, r = 0.15, gain = 0.28,
        filter = { kind = "bp", cutoff = 400, env = 2200, envDecay = 0.18, q = 1.8 }, seed = 83 })
    note(b, sr, 0, { wave = "tri", freq = mtof(57), freqEnd = mtof(69), glide = 0.2, a = 0.01, d = 0.2, r = 0.1, gain = 0.12 })
    Synth.saturate(b, n, 1.4)
    return b, n
end

-- Enemy frozen solid: crystalline crack.
recipes.freeze = function(sr)
    local b, n = new(sr, 0.3)
    for k, m in ipairs({ 100, 95, 103 }) do
        note(b, sr, floor((k - 1) * 0.02 * sr), { wave = "sine", freq = mtof(m), a = 0.001, d = 0.1, r = 0.1, gain = 0.22,
            fm = { ratio = 2.76, index = 2, decay = 0.05 } })
    end
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.02, r = 0.01, gain = 0.3,
        filter = { kind = "hp", cutoff = 4000 }, seed = 89 })
    Synth.reverb(b, n, sr, 0.2, 0.6, 0.3)
    return b, n
end

-- Ice + explosion: glass shattering into a sparkle cloud.
recipes.shatter = function(sr)
    local b, n = new(sr, 0.6)
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.12, r = 0.2, gain = 0.45,
        filter = { kind = "hp", cutoff = 2500, env = 4000, envDecay = 0.05, q = 1.0 }, seed = 97 })
    for k = 0, 6 do
        note(b, sr, floor(k * 0.035 * sr), { wave = "sine", freq = mtof(96 + (k * 5) % 12), a = 0.001, d = 0.06, r = 0.05,
            gain = 0.14, fm = { ratio = 3.1, index = 1.5, decay = 0.03 } })
    end
    note(b, sr, 0, { wave = "sine", freq = 200, freqEnd = 70, glide = 0.1, a = 0.001, d = 0.1, r = 0.05, gain = 0.4 })
    Synth.reverb(b, n, sr, 0.25, 0.7, 0.3)
    return b, n
end

---------------------------------------------------------------- shop and pickups

-- Purchase: coin-like double chime climbing a fifth.
recipes.buy = function(sr)
    local b, n = new(sr, 0.6)
    note(b, sr, 0, { wave = "sine", freq = mtof(81), a = 0.001, d = 0.12, r = 0.1, gain = 0.4,
        fm = { ratio = 2, index = 1.8, decay = 0.05 } })
    note(b, sr, floor(0.07 * sr), { wave = "sine", freq = mtof(88), a = 0.001, d = 0.3, r = 0.2, gain = 0.45,
        fm = { ratio = 2, index = 1.8, decay = 0.08 } })
    note(b, sr, 0, { wave = "sine", freq = 160, freqEnd = 70, glide = 0.06, a = 0.001, d = 0.08, r = 0.03, gain = 0.35 })
    Synth.reverb(b, n, sr, 0.2, 0.7, 0.3)
    return b, n
end

-- Sell / scrap: descending coin chime.
recipes.sell = function(sr)
    local b, n = new(sr, 0.5)
    note(b, sr, 0, { wave = "sine", freq = mtof(88), a = 0.001, d = 0.1, r = 0.08, gain = 0.4,
        fm = { ratio = 2, index = 1.5, decay = 0.05 } })
    note(b, sr, floor(0.07 * sr), { wave = "sine", freq = mtof(81), a = 0.001, d = 0.1, r = 0.08, gain = 0.35,
        fm = { ratio = 2, index = 1.5, decay = 0.05 } })
    note(b, sr, floor(0.14 * sr), { wave = "sine", freq = mtof(76), a = 0.001, d = 0.2, r = 0.12, gain = 0.3,
        fm = { ratio = 2, index = 1.5, decay = 0.05 } })
    return b, n
end

-- Reroll: quick shuffling ticks into a whoosh.
recipes.reroll = function(sr)
    local b, n = new(sr, 0.45)
    for k = 0, 5 do
        note(b, sr, floor(k * 0.035 * sr), { wave = "tri", freq = mtof(72 + k * 2), a = 0.001, d = 0.02, r = 0.015,
            gain = 0.3 })
    end
    note(b, sr, 0, { wave = "noise", a = 0.12, d = 0.12, r = 0.1, gain = 0.2,
        filter = { kind = "bp", cutoff = 600, env = 5000, envDecay = 0.15, q = 2.0 }, seed = 101 })
    return b, n
end

-- Lock: mechanical click (pitch differs for lock and unlock).
recipes.lock = function(sr)
    local b, n = new(sr, 0.15)
    note(b, sr, 0, { wave = "pulse", width = 0.3, freq = 900, freqEnd = 500, glide = 0.02, a = 0.0005, d = 0.02, r = 0.01,
        gain = 0.35, filter = { kind = "lp", cutoff = 3000 } })
    note(b, sr, floor(0.04 * sr), { wave = "pulse", width = 0.3, freq = 1300, a = 0.0005, d = 0.02, r = 0.02,
        gain = 0.3, filter = { kind = "lp", cutoff = 4000 } })
    note(b, sr, 0, { wave = "noise", a = 0.0005, d = 0.01, r = 0.005, gain = 0.25,
        filter = { kind = "bp", cutoff = 2000, q = 1.2 }, seed = 103 })
    return b, n
end

-- Not possible: low double buzz.
recipes.deny = function(sr)
    local b, n = new(sr, 0.26)
    for k = 0, 1 do
        note(b, sr, floor(k * 0.11 * sr), { wave = "pulse", width = 0.5, freq = 140, a = 0.002, d = 0.06, r = 0.03,
            gain = 0.35, filter = { kind = "lp", cutoff = 900, q = 1.5 } })
    end
    return b, n
end

-- Combine: two tones merging into a rising shimmer chord.
recipes.combine = function(sr)
    local b, n = new(sr, 1.2)
    note(b, sr, 0, { wave = "saw", detune = { -10, 10 }, freq = mtof(64), freqEnd = mtof(69), glide = 0.25, a = 0.01,
        d = 0.25, r = 0.1, gain = 0.15, filter = { kind = "lp", cutoff = 1200, env = 2000, envDecay = 0.2 } })
    note(b, sr, 0, { wave = "saw", detune = { -10, 10 }, freq = mtof(76), freqEnd = mtof(73), glide = 0.25, a = 0.01,
        d = 0.25, r = 0.1, gain = 0.15, filter = { kind = "lp", cutoff = 1200, env = 2000, envDecay = 0.2 } })
    local t = floor(0.26 * sr)
    for _, m in ipairs({ 69, 73, 76, 81, 88 }) do
        note(b, sr, t, { wave = "sine", freq = mtof(m), a = 0.003, d = 0.5, r = 0.4, gain = 0.16,
            fm = { ratio = 3, index = 1.2, decay = 0.15 } })
    end
    note(b, sr, t, { wave = "sine", freq = 150, freqEnd = 50, glide = 0.1, a = 0.001, d = 0.2, r = 0.05, gain = 0.5 })
    Synth.delay(b, n, sr, 0.12, 0.3, 0.3, 0.4)
    Synth.reverb(b, n, sr, 0.25, 0.8, 0.3)
    return b, n
end

-- Crate opened: wooden-ish thunk plus sparkle.
recipes.crate = function(sr)
    local b, n = new(sr, 0.6)
    note(b, sr, 0, { wave = "tri", freq = 180, freqEnd = 90, glide = 0.05, a = 0.001, d = 0.08, r = 0.04, gain = 0.5 })
    note(b, sr, 0, { wave = "noise", a = 0.001, d = 0.04, r = 0.03, gain = 0.3,
        filter = { kind = "bp", cutoff = 900, q = 1.3 }, seed = 107 })
    for k, m in ipairs({ 81, 85, 88, 93 }) do
        note(b, sr, floor((0.05 + k * 0.04) * sr), { wave = "sine", freq = mtof(m), a = 0.001, d = 0.08, r = 0.06,
            gain = 0.18, fm = { ratio = 2, index = 1, decay = 0.03 } })
    end
    Synth.reverb(b, n, sr, 0.2, 0.7, 0.3)
    return b, n
end

-- Power-up: fast rising sweep into a bright stab.
recipes.powerup = function(sr)
    local b, n = new(sr, 0.7)
    note(b, sr, 0, { wave = "pulse", width = 0.25, freq = mtof(57), freqEnd = mtof(81), glide = 0.22, a = 0.002, d = 0.22,
        r = 0.05, gain = 0.3, filter = { kind = "lp", cutoff = 1500, env = 3500, envDecay = 0.2 } })
    local t = floor(0.22 * sr)
    for _, m in ipairs({ 69, 76, 81 }) do
        note(b, sr, t, { wave = "saw", detune = { -8, 8 }, freq = mtof(m), a = 0.003, d = 0.25, r = 0.2, gain = 0.12,
            filter = { kind = "lp", cutoff = 2500, env = 2000, envDecay = 0.1 } })
    end
    Synth.reverb(b, n, sr, 0.25, 0.75, 0.3)
    return b, n
end

-- Boss arrives: very low detuned roar with a metallic FM edge.
recipes.boss = function(sr)
    local b, n = new(sr, 2.0)
    note(b, sr, 0, { wave = "saw", detune = { -18, 0, 18 }, freq = mtof(33), freqEnd = mtof(28), glide = 1.4, a = 0.15,
        d = 0.8, s = 0.5, dur = 1.0, r = 0.6, gain = 0.45,
        filter = { kind = "lp", cutoff = 200, env = 1400, envDecay = 0.5, q = 2.5 } })
    note(b, sr, 0, { wave = "sine", freq = mtof(45), a = 0.1, d = 0.8, s = 0.4, dur = 0.9, r = 0.6, gain = 0.25,
        fm = { ratio = 1.41, index = 3, decay = 0.6 } })
    note(b, sr, 0, { wave = "noise", a = 0.3, d = 0.6, r = 0.5, gain = 0.15,
        filter = { kind = "lp", cutoff = 300, env = 900, envDecay = 0.4 }, seed = 109 })
    Synth.saturate(b, n, 2.0)
    Synth.reverb(b, n, sr, 0.35, 0.88, 0.4)
    return b, n
end

-- Boss bullet ring: dull whump.
recipes.bossfire = function(sr)
    local b, n = new(sr, 0.3)
    note(b, sr, 0, { wave = "pulse", width = 0.4, freq = 300, freqEnd = 120, glide = 0.1, a = 0.001, d = 0.1, r = 0.08,
        gain = 0.4, filter = { kind = "lp", cutoff = 1000, env = 1500, envDecay = 0.05 } })
    note(b, sr, 0, { wave = "sine", freq = 110, freqEnd = 55, glide = 0.1, a = 0.001, d = 0.12, r = 0.05, gain = 0.4 })
    return b, n
end

-- Wave cleared: bright resolving cadence with a soft riser.
recipes.waveclear = function(sr)
    local b, n = new(sr, 1.8)
    local step = 0.1
    for i, m in ipairs({ 69, 72, 76, 79, 81 }) do
        note(b, sr, floor((i - 1) * step * sr), { wave = "pulse", width = 0.3, freq = mtof(m), a = 0.003, d = 0.12,
            r = 0.1, gain = 0.25, filter = { kind = "lp", cutoff = 2800 } })
    end
    local t = floor(5 * step * sr)
    for _, m in ipairs({ 57, 64, 69, 73, 76 }) do
        note(b, sr, t, { wave = "saw", detune = { -8, 8 }, freq = mtof(m), a = 0.02, d = 0.7, s = 0.3, dur = 0.5, r = 0.5,
            gain = 0.1, filter = { kind = "lp", cutoff = 1500, env = 2000, envDecay = 0.3 } })
    end
    Synth.delay(b, n, sr, 0.2, 0.3, 0.3, 0.4)
    Synth.reverb(b, n, sr, 0.3, 0.84, 0.3)
    return b, n
end

-- Emergency shield / revive: shimmering energy dome.
recipes.shield = function(sr)
    local b, n = new(sr, 1.0)
    note(b, sr, 0, { wave = "saw", detune = { -12, 0, 12 }, freq = mtof(57), freqEnd = mtof(69), glide = 0.3, a = 0.05,
        d = 0.4, r = 0.4, gain = 0.2, filter = { kind = "bp", cutoff = 800, env = 3000, envDecay = 0.3, q = 2 } })
    note(b, sr, 0, { wave = "sine", freq = mtof(81), a = 0.05, d = 0.6, r = 0.3, gain = 0.25,
        fm = { ratio = 1.5, index = 2, decay = 0.4 } })
    Synth.reverb(b, n, sr, 0.35, 0.85, 0.3)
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
