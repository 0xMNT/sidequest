-- Procedural music: composition data + instruments. Renders seamless loops.
-- Runs inside the music thread (see music_thread.lua); no LÖVE calls here.
--
-- Key: A minor. Gameplay track: 112 BPM synthwave/chiptune, 16 bars, three
-- stems that the audio manager fades in with rising difficulty.
-- Menu track: 80 BPM ambient synthwave, 8 bars, one stem.
local Synth = require("src.audio.synth")

local note, mtof = Synth.note, Synth.mtof
local floor, exp = math.floor, math.exp

local Music = {}

local CHORDS = {
    -- gameplay (triads)
    Am = { root = 45, pad = { 57, 60, 64 }, arp = { 69, 72, 76 } },
    F  = { root = 41, pad = { 57, 60, 65 }, arp = { 69, 72, 77 } },
    C  = { root = 48, pad = { 55, 60, 64 }, arp = { 67, 72, 76 } },
    G  = { root = 43, pad = { 55, 59, 62 }, arp = { 67, 71, 74 } },
    Dm = { root = 38, pad = { 57, 62, 65 }, arp = { 69, 74, 77 } },
    E  = { root = 40, pad = { 56, 59, 64 }, arp = { 68, 71, 76 } },
    -- menu (sevenths, softer colors)
    Am7    = { root = 45, pad = { 57, 60, 64, 67 }, arp = { 69, 72, 76, 79 } },
    Fmaj7  = { root = 41, pad = { 53, 57, 60, 64 }, arp = { 65, 69, 72, 76 } },
    Cmaj7  = { root = 48, pad = { 55, 59, 60, 64 }, arp = { 67, 71, 72, 76 } },
    G6     = { root = 43, pad = { 55, 59, 62, 64 }, arp = { 67, 71, 74, 76 } },
    Dm7    = { root = 38, pad = { 57, 60, 62, 65 }, arp = { 69, 72, 74, 77 } },
    Em7    = { root = 40, pad = { 55, 59, 62, 64 }, arp = { 67, 71, 74, 76 } },
}

---------------------------------------------------------------- context

local function newContext(track, sr)
    local spb = sr * 60 / track.bpm
    local ctx = { sr = sr, spb = spb, beat = 60 / track.bpm, track = track }
    ctx.n = floor(track.bars * 4 * spb + 0.5)
    function ctx.at(b) return floor(b * spb + 0.5) % ctx.n end
    function ctx.chord(bar) return CHORDS[track.chords[bar % #track.chords + 1]] end
    -- sidechain-style ducking on every beat
    function ctx.pump(depth)
        return function(i)
            local ph = (i % spb) / spb
            return 1 - depth * exp(-ph * 9)
        end
    end
    return ctx
end

---------------------------------------------------------------- drums

local function kick(b, ctx, beat, vel)
    local s = ctx.at(beat)
    note(b, ctx.sr, s, { wave = "sine", freq = 160, freqEnd = 46, glide = 0.08, a = 0.001, d = 0.32, r = 0.04,
        gain = 0.95 * vel, wrap = ctx.n })
    note(b, ctx.sr, s, { wave = "noise", a = 0.0005, d = 0.01, r = 0.005, gain = 0.2 * vel,
        filter = { kind = "lp", cutoff = 4000 }, wrap = ctx.n, seed = 101 })
end

local function snare(b, ctx, beat, vel)
    local s = ctx.at(beat)
    note(b, ctx.sr, s, { wave = "noise", a = 0.001, d = 0.15, r = 0.06, gain = 0.33 * vel,
        filter = { kind = "bp", cutoff = 1900, q = 0.7 }, wrap = ctx.n, seed = 202 })
    note(b, ctx.sr, s, { wave = "sine", freq = 215, freqEnd = 170, glide = 0.05, a = 0.001, d = 0.07, r = 0.03,
        gain = 0.24 * vel, wrap = ctx.n })
    note(b, ctx.sr, s, { wave = "noise", a = 0.001, d = 0.05, r = 0.03, gain = 0.1 * vel,
        filter = { kind = "hp", cutoff = 6000 }, wrap = ctx.n, seed = 203 })
end

local function hat(b, ctx, beat, vel, open)
    note(b, ctx.sr, ctx.at(beat), { wave = "noise", a = 0.0008, d = open and 0.2 or 0.028, r = open and 0.06 or 0.015,
        gain = 0.2 * vel, filter = { kind = "hp", cutoff = 7500, q = 0.8 }, wrap = ctx.n,
        seed = floor(beat * 4) + 300 })
end

local function tom(b, ctx, beat, midi, vel)
    local f = mtof(midi)
    note(b, ctx.sr, ctx.at(beat), { wave = "sine", freq = f * 1.5, freqEnd = f, glide = 0.06, a = 0.001, d = 0.2, r = 0.06,
        gain = 0.5 * vel, wrap = ctx.n })
end

local function perc(b, ctx, beat, vel)
    note(b, ctx.sr, ctx.at(beat), { wave = "sine", freq = 1650, a = 0.0008, d = 0.03, r = 0.02, gain = 0.15 * vel,
        fm = { ratio = 1.48, index = 2.2, decay = 0.015 }, wrap = ctx.n })
end

---------------------------------------------------------------- gameplay parts

local game = {}

function game.kick(b, ctx)
    for bar = 0, ctx.track.bars - 1 do
        for beat = 0, 3 do
            if not (bar == 15 and beat == 3) then kick(b, ctx, bar * 4 + beat, 1) end
        end
    end
end

local BASS_A = { 0, 12, 0, 12, 0, 12, 0, 12 }
local BASS_B = { 0, 0, 12, 0, 0, 12, 0, 7 }

function game.bass(b, ctx)
    local pump = ctx.pump(0.35)
    for bar = 0, ctx.track.bars - 1 do
        local ch = ctx.chord(bar)
        local pat = bar < 8 and BASS_A or BASS_B
        for k = 1, 8 do
            local m = ch.root + pat[k]
            local s = ctx.at(bar * 4 + (k - 1) * 0.5)
            note(b, ctx.sr, s, { wave = "saw", freq = mtof(m), a = 0.003, d = 0.15, s = 0.35, dur = ctx.beat * 0.4,
                r = 0.05, gain = 0.45, filter = { kind = "lp", cutoff = 240, env = 1500, envDecay = 0.08, q = 1.4 },
                wrap = ctx.n, pump = pump })
            note(b, ctx.sr, s, { wave = "sine", freq = mtof(ch.root - 12 + (pat[k] == 7 and 7 or 0)), a = 0.004, d = 0.2,
                s = 0.6, dur = ctx.beat * 0.42, r = 0.05, gain = 0.3, wrap = ctx.n, pump = pump })
        end
    end
end

function game.pad(b, ctx)
    local pump = ctx.pump(0.55)
    local barSec = ctx.beat * 4
    for bar = 0, ctx.track.bars - 1 do
        local ch = ctx.chord(bar)
        local cutoff = bar < 8 and 1100 or 1600
        for _, m in ipairs(ch.pad) do
            note(b, ctx.sr, ctx.at(bar * 4), { wave = "saw", detune = { -7, 7 }, freq = mtof(m), a = 0.12, d = 1.2, s = 0.8,
                dur = barSec - 0.1, r = 0.3, gain = 0.12, filter = { kind = "lp", cutoff = cutoff, q = 0.8 },
                wrap = ctx.n, pump = pump })
        end
    end
end

function game.backbeat(b, ctx)
    for bar = 0, ctx.track.bars - 1 do
        snare(b, ctx, bar * 4 + 1, 1)
        if bar % 8 ~= 7 then snare(b, ctx, bar * 4 + 3, 1) end
    end
end

local HAT_VEL = { 0.6, 0.25, 0.9, 0.3 }

function game.hats(b, ctx)
    for bar = 0, ctx.track.bars - 1 do
        local fillBar = bar % 8 == 7
        for step = 0, 15 do
            local beat = bar * 4 + step * 0.25
            if not (fillBar and step >= 12) then
                local open = bar >= 8 and step % 4 == 2
                hat(b, ctx, beat, HAT_VEL[step % 4 + 1] * (open and 0.8 or 1), open)
            end
        end
        if bar >= 8 and bar % 2 == 1 then
            perc(b, ctx, bar * 4 + 1.75, 1)
            perc(b, ctx, bar * 4 + 3.5, 0.7)
        end
    end
end

function game.fills(b, ctx)
    -- bar 8: snare roll; bar 16: descending toms into the loop start
    for k = 0, 3 do snare(b, ctx, 7 * 4 + 3 + k * 0.25, 0.4 + k * 0.2) end
    local toms = { 57, 52, 48, 45 }
    for k = 0, 3 do tom(b, ctx, 15 * 4 + 3 + k * 0.25, toms[k + 1], 0.8 + k * 0.07) end
end

local ARP_STEPS = { 1, 2, 3, 4, 3, 2, 1, 2, 1, 2, 3, 4, 3, 2, 4, 3 }

function game.arp(b, ctx)
    local tmp = Synth.buffer(ctx.n)
    for bar = 0, ctx.track.bars - 1 do
        local ch = ctx.chord(bar)
        local tones = { ch.arp[1], ch.arp[2], ch.arp[3], ch.arp[1] + 12 }
        for step = 0, 15 do
            local m = tones[ARP_STEPS[step + 1]]
            note(tmp, ctx.sr, ctx.at(bar * 4 + step * 0.25), { wave = "pulse", width = 0.3, freq = mtof(m),
                a = 0.002, d = 0.1, s = 0.1, dur = 0.07, r = 0.04, gain = 0.24,
                filter = { kind = "lp", cutoff = 1100, env = 2400, envDecay = 0.045, q = 1.0 }, wrap = ctx.n })
        end
    end
    Synth.delay(tmp, ctx.n, ctx.sr, ctx.beat * 0.75, 0.35, 0.35, 0.4, true)
    Synth.mix(b, tmp, ctx.n)
end

-- { bar, beat, midi, beats }
local LEAD = {
    { 0, 0, 76, 1.5 }, { 0, 1.5, 74, 0.5 }, { 0, 2, 72, 1 }, { 0, 3, 69, 1 },
    { 1, 0, 72, 1.5 }, { 1, 1.5, 74, 0.5 }, { 1, 2, 72, 1 }, { 1, 3, 69, 1 },
    { 2, 0, 79, 1.5 }, { 2, 1.5, 76, 0.5 }, { 2, 2, 74, 1 }, { 2, 3, 72, 1 },
    { 3, 0, 74, 2.5 }, { 3, 3, 71, 0.5 }, { 3, 3.5, 74, 0.5 },
    { 4, 0, 76, 1.5 }, { 4, 1.5, 74, 0.5 }, { 4, 2, 72, 1 }, { 4, 3, 76, 1 },
    { 5, 0, 77, 1.5 }, { 5, 1.5, 76, 0.5 }, { 5, 2, 72, 1 }, { 5, 3, 69, 1 },
    { 6, 0, 74, 1 }, { 6, 1, 77, 1 }, { 6, 2, 81, 1.5 }, { 6, 3.5, 79, 0.5 },
    { 7, 0, 76, 2 }, { 7, 2, 71, 1 }, { 7, 3, 68, 1 },
    { 8, 0, 81, 2 }, { 8, 2, 79, 1 }, { 8, 3, 77, 1 },
    { 9, 0, 79, 2 }, { 9, 2, 74, 1 }, { 9, 3, 71, 1 },
    { 10, 0, 72, 1 }, { 10, 1, 76, 1 }, { 10, 2, 81, 2 },
    { 11, 0, 79, 1 }, { 11, 1, 76, 1 }, { 11, 2, 74, 1 }, { 11, 3, 72, 1 },
    { 12, 0, 74, 1.5 }, { 12, 1.5, 77, 0.5 }, { 12, 2, 81, 2 },
    { 13, 0, 84, 1.5 }, { 13, 1.5, 81, 0.5 }, { 13, 2, 77, 2 },
    { 14, 0, 80, 2 }, { 14, 2, 83, 1 }, { 14, 3, 80, 1 },
    { 15, 0, 76, 3 },
}

function game.lead(b, ctx)
    local tmp = Synth.buffer(ctx.n)
    for _, ev in ipairs(LEAD) do
        local s = ctx.at(ev[1] * 4 + ev[2])
        local dur = ev[4] * ctx.beat * 0.9
        local f = mtof(ev[3])
        local vib = { rate = 5.5, depth = 0.18, delay = 0.18 }
        note(tmp, ctx.sr, s, { wave = "pulse", width = 0.25, freq = f, a = 0.01, d = 0.25, s = 0.6, dur = dur, r = 0.12,
            gain = 0.2, vibrato = vib, filter = { kind = "lp", cutoff = 3200, q = 0.7 }, wrap = ctx.n })
        note(tmp, ctx.sr, s, { wave = "tri", freq = f, a = 0.01, d = 0.3, s = 0.7, dur = dur, r = 0.12,
            gain = 0.14, vibrato = vib, wrap = ctx.n })
    end
    Synth.delay(tmp, ctx.n, ctx.sr, ctx.beat * 0.75, 0.38, 0.32, 0.45, true)
    Synth.reverb(tmp, ctx.n, ctx.sr, 0.18, 0.8, 0.35, true)
    Synth.mix(b, tmp, ctx.n)
end

---------------------------------------------------------------- menu parts

local menu = {}

function menu.pad(b, ctx)
    local barSec = ctx.beat * 4
    for bar = 0, ctx.track.bars - 1 do
        local ch = ctx.chord(bar)
        for _, m in ipairs(ch.pad) do
            note(b, ctx.sr, ctx.at(bar * 4), { wave = "saw", detune = { -10, 10 }, freq = mtof(m), a = 0.9, d = 2.0, s = 0.85,
                dur = barSec - 0.4, r = 1.2, gain = 0.09, filter = { kind = "lp", cutoff = 850, q = 0.7 }, wrap = ctx.n })
        end
    end
end

function menu.sub(b, ctx)
    local barSec = ctx.beat * 4
    for bar = 0, ctx.track.bars - 1 do
        local ch = ctx.chord(bar)
        note(b, ctx.sr, ctx.at(bar * 4), { wave = "sine", freq = mtof(ch.root), a = 0.25, d = 1.5, s = 0.8,
            dur = barSec - 0.3, r = 0.5, gain = 0.32, wrap = ctx.n })
        note(b, ctx.sr, ctx.at(bar * 4), { wave = "tri", freq = mtof(ch.root + 12), a = 0.3, d = 1.5, s = 0.6,
            dur = barSec - 0.3, r = 0.5, gain = 0.08, wrap = ctx.n })
    end
end

local MENU_ARP = { 1, 2, 3, 4, 3, 2, 3, 4 }

function menu.arp(b, ctx)
    local tmp = Synth.buffer(ctx.n)
    for bar = 0, ctx.track.bars - 1 do
        local tones = ctx.chord(bar).arp
        for step = 0, 7 do
            local m = tones[MENU_ARP[step + 1]]
            note(tmp, ctx.sr, ctx.at(bar * 4 + step * 0.5), { wave = "tri", freq = mtof(m), a = 0.003, d = 0.3, s = 0,
                r = 0.2, gain = 0.15, filter = { kind = "lp", cutoff = 1800, env = 1500, envDecay = 0.08 }, wrap = ctx.n })
        end
    end
    Synth.delay(tmp, ctx.n, ctx.sr, ctx.beat * 0.75, 0.45, 0.4, 0.5, true)
    Synth.mix(b, tmp, ctx.n)
end

local BELL = {
    { 0, 0, 76, 3 }, { 1, 2, 72, 2 }, { 2, 0, 79, 3 }, { 3, 2, 74, 2 },
    { 4, 0, 76, 2 }, { 4, 2, 79, 1 }, { 5, 0, 72, 3 }, { 6, 0, 74, 2 }, { 6, 2, 77, 2 }, { 7, 0, 71, 4 },
}

function menu.bell(b, ctx)
    for _, ev in ipairs(BELL) do
        note(b, ctx.sr, ctx.at(ev[1] * 4 + ev[2]), { wave = "sine", freq = mtof(ev[3]), a = 0.002, d = 1.0, s = 0,
            dur = ev[4] * ctx.beat, r = 0.6, gain = 0.11, fm = { ratio = 3.5, index = 1.6, decay = 0.25 }, wrap = ctx.n })
    end
end

function menu.rhythm(b, ctx)
    for bar = 0, ctx.track.bars - 1 do
        kick(b, ctx, bar * 4, 0.35)
        kick(b, ctx, bar * 4 + 2, 0.25)
        if bar >= 4 then
            for step = 0, 7 do hat(b, ctx, bar * 4 + step * 0.5, step % 2 == 1 and 0.35 or 0.18, false) end
        end
    end
end

---------------------------------------------------------------- tracks

Music.tracks = {
    menu = {
        bpm = 80, bars = 8,
        chords = { "Am7", "Fmaj7", "Cmaj7", "G6", "Am7", "Fmaj7", "Dm7", "Em7" },
        stems = {
            { name = "main", parts = { menu.pad, menu.sub, menu.arp, menu.bell, menu.rhythm },
              peak = 0.7, reverb = { mix = 0.32, size = 0.84, damp = 0.35 } },
        },
    },
    game = {
        bpm = 112, bars = 16,
        chords = { "Am", "F", "C", "G", "Am", "F", "Dm", "E", "F", "G", "Am", "Am", "Dm", "F", "E", "E" },
        -- peaks sum to < 1, so all stems together cannot clip
        stems = {
            { name = "base",  parts = { game.kick, game.bass, game.pad }, peak = 0.45, saturate = 1.15 },
            { name = "drive", parts = { game.backbeat, game.hats, game.fills, game.arp }, peak = 0.28, saturate = 1.8 },
            { name = "lead",  parts = { game.lead }, peak = 0.24 },
        },
    },
}

-- Ordered list of render jobs (menu first: it is needed immediately).
function Music.jobs()
    local jobs = {}
    for _, trackName in ipairs({ "menu", "game" }) do
        for _, stem in ipairs(Music.tracks[trackName].stems) do
            jobs[#jobs + 1] = { track = trackName, stem = stem.name }
        end
    end
    return jobs
end

-- Renders one stem as a mastered, seamlessly looping float buffer.
function Music.renderStem(trackName, stemName, sr)
    local track = Music.tracks[trackName]
    local stem
    for _, s in ipairs(track.stems) do
        if s.name == stemName then stem = s end
    end
    local ctx = newContext(track, sr)
    local b = Synth.buffer(ctx.n)
    for _, part in ipairs(stem.parts) do part(b, ctx) end
    if stem.reverb then
        Synth.reverb(b, ctx.n, sr, stem.reverb.mix, stem.reverb.size, stem.reverb.damp, true)
    end
    if stem.saturate then Synth.saturate(b, ctx.n, stem.saturate) end
    Synth.finish(b, ctx.n, stem.peak, true)
    return b, ctx.n
end

return Music
