-- Renders the soundtrack offline to assets/music/*.ogg (stereo, seamless loops).
-- Original composition: dark / space ambient with hypnotic electronic layers in
-- D minor (Phrygian colors). Everything is synthesized here; no samples.
-- Usage (from the project root): luajit tools/render_music.lua [track ...]
-- Needs ffmpeg with libvorbis. Writes WAV to a temp dir, then encodes to OGG.
package.path = "./?.lua;./tools/?.lua;" .. package.path
local D = require("music.dsp")

local floor = math.floor
local SR = 44100
local OUT = "assets/music"
local QUALITY = 4 -- vorbis quality (about 128 kbit/s stereo)

---------------------------------------------------------------- instruments

-- Slow analog pad: three detuned saws spread wide, four-pole low-pass that blooms
-- open during the attack (CS-80 like), gentle vibrato and drift.
local function pad(T, notes, t0, dur, o)
    o = o or {}
    for k, m in ipairs(notes) do
        D.note(T, t0 + (k - 1) * (o.strum or 0.06), {
            note = m, dur = dur, a = o.a or 3.5, d = o.d or 4, s = o.s or 0.8, r = o.r or 5,
            osc = { { wave = "saw", detune = -11, pan = -0.8 }, { wave = "saw", detune = 9, pan = 0.8 },
                    { wave = "pulse", width = 0.32, detune = 2, pan = 0, gain = 0.6 } },
            filter = { cutoff = o.cutoff or 420, q = 0.9, poles = 4, env = o.bloom or 1.3, envA = o.envA or 3,
                       envD = o.envD or 6, lfo = { rate = 0.07, depth = 0.25 } },
            vibrato = { rate = 4.6, depth = 0.06, delay = 1.5 }, drift = 5,
            gain = (o.gain or 0.05), width = o.width or 1, seed = floor(t0 * 100) + m,
        })
    end
end

-- Glass bell: FM sine with a fast-decaying index; long ring.
local function bell(T, m, t0, o)
    o = o or {}
    D.note(T, t0, {
        note = m, a = 0.003, d = o.d or 2.2, s = 0, r = 1.5, dur = 0.01,
        osc = { { wave = "fm", ratio = 3.5, index = o.index or 1.8, indexDecay = 0.25, pan = -0.25 },
                { wave = "fm", ratio = 3.51, index = (o.index or 1.8) * 0.7, indexDecay = 0.4, detune = 4, pan = 0.25 } },
        gain = o.gain or 0.09, pan = o.pan or 0,
    })
end

-- Pluck for sequences: saw + pulse, filter snaps open and closes fast.
local function pluck(T, m, t0, o)
    o = o or {}
    D.note(T, t0, {
        note = m, a = 0.002, d = o.d or 0.22, s = 0, r = 0.15, dur = 0.01,
        osc = { { wave = "saw", detune = -6, pan = -0.3 }, { wave = "pulse", width = 0.4, detune = 6, pan = 0.3, gain = 0.7 } },
        filter = { cutoff = o.cutoff or 260, q = 1.6, env = o.env or 3.2, envA = 0.002, envD = o.envD or 0.09 },
        gain = o.gain or 0.07, pan = o.pan or 0, drive = 1.3,
    })
end

-- Warm, slightly distorted saw bass with a sine sub.
local function bass(T, m, t0, dur, o)
    o = o or {}
    D.note(T, t0, {
        note = m, a = 0.004, d = o.d or 0.18, s = o.s or 0.35, r = 0.08, dur = dur,
        osc = { { wave = "saw", detune = -5, pan = -0.15 }, { wave = "saw", detune = 5, pan = 0.15 },
                { wave = "sine", octave = -1, gain = 0.9 } },
        filter = { cutoff = o.cutoff or 180, q = 1.1, env = o.env or 2.4, envA = 0.003, envD = o.envD or 0.1 },
        drive = o.drive or 2.2, gain = o.gain or 0.16,
    })
end

-- Brass lead: long notes, filter swell and late vibrato, restrained.
local function lead(T, m, t0, dur, o)
    o = o or {}
    D.note(T, t0, {
        note = m, dur = dur, a = o.a or 0.35, d = 1.5, s = 0.75, r = o.r or 2.2, from = o.from and D.mtof(o.from), glide = 0.25,
        osc = { { wave = "saw", detune = -7, pan = -0.35 }, { wave = "saw", detune = 7, pan = 0.35 },
                { wave = "pulse", width = 0.25, pan = 0, gain = 0.5 } },
        filter = { cutoff = o.cutoff or 700, q = 1.2, poles = 4, env = 1.4, envA = 0.4, envD = 1.6 },
        vibrato = { rate = 5.1, depth = 0.12, delay = 0.6 }, drift = 4, gain = o.gain or 0.05,
    })
end

local function kick(T, t0, vel, o)
    o = o or {}
    D.note(T, t0, { freq = o.low or 44, from = o.high or 130, glide = o.glide or 0.07, a = 0.001, d = o.d or 0.28, s = 0, r = 0.08,
        dur = 0.01, osc = { { wave = "sine" } }, gain = 0.55 * vel, drive = o.drive or 1.4, phaseRandom = false })
    D.note(T, t0, { freq = 1000, a = 0.0005, d = 0.006, s = 0, r = 0.004, dur = 0.002,
        osc = { { wave = "pulse", width = 0.5 } }, filter = { cutoff = 2500, q = 0.7 }, gain = 0.08 * vel })
end

-- Noise hit helper (snares, hats, shakers) via a bandpassed noise layer note.
local noiseSeed = 1
local function noiseHit(T, t0, o)
    noiseSeed = noiseSeed + 1
    local rnd = D.noise(noiseSeed * 31)
    local sr, n = T.sr, T.n
    local len = floor((o.d * 6 + 0.01) * sr)
    local start = floor(t0 * sr + 0.5)
    local fl = D.svf(o.kind or "bp", o.freq, o.q or 0.8, sr)
    local fr = D.svf(o.kind or "bp", o.freq, o.q or 0.8, sr)
    local gl, gr = math.cos((o.pan or 0) * math.pi / 4 + math.pi / 4), math.sin((o.pan or 0) * math.pi / 4 + math.pi / 4)
    for i = 0, len - 1 do
        local t = i / sr
        local e = (t < 0.001 and t / 0.001 or math.exp(-(t - 0.001) * 5 / o.d)) * o.gain
        local x = rnd()
        local idx = (start + i) % n
        T.L[idx] = T.L[idx] + fl:process(x) * e * gl * 1.41
        T.R[idx] = T.R[idx] + fr:process(rnd()) * e * gr * 1.41
    end
end

local function snare(T, t0, vel)
    noiseHit(T, t0, { freq = 1900, q = 0.7, d = 0.16, gain = 0.22 * vel })
    noiseHit(T, t0, { kind = "hp", freq = 5500, d = 0.07, gain = 0.12 * vel })
    D.note(T, t0, { freq = 175, from = 230, glide = 0.03, a = 0.001, d = 0.09, s = 0, r = 0.05, dur = 0.01,
        osc = { { wave = "tri" } }, gain = 0.2 * vel })
    -- metallic ring: industrial flavor
    D.note(T, t0, { freq = 330, a = 0.001, d = 0.14, s = 0, r = 0.1, dur = 0.01,
        osc = { { wave = "fm", ratio = 1.48, index = 2.5, indexDecay = 0.05 } }, gain = 0.05 * vel })
end

local function hat(T, t0, vel, open, pan)
    noiseHit(T, t0, { kind = "hp", freq = 7500, d = open and 0.16 or 0.028, gain = 0.09 * vel, pan = pan or 0.2 })
end

local function clank(T, t0, vel, pan)
    D.note(T, t0, { freq = 196, a = 0.001, d = 0.5, s = 0, r = 0.3, dur = 0.01, pan = pan or -0.3,
        osc = { { wave = "fm", ratio = 2.76, index = 4, indexDecay = 0.04 }, { wave = "fm", ratio = 1.41, index = 2, indexDecay = 0.08, detune = 13 } },
        gain = 0.05 * vel })
end

local function tom(T, t0, m, vel)
    D.note(T, t0, { note = m, from = D.mtof(m + 7), glide = 0.06, a = 0.001, d = 0.3, s = 0, r = 0.1, dur = 0.01,
        osc = { { wave = "sine" } }, gain = 0.32 * vel, drive = 1.3 })
    noiseHit(T, t0, { freq = 900, q = 1, d = 0.05, gain = 0.06 * vel })
end

-- Riser: noise swell through a rising band-pass (tension builder).
local function riser(T, t0, len, gain)
    local sr, n = T.sr, T.n
    local rnd = D.noise(floor(t0 * 1000))
    local fl, fr = D.svf("bp", 300, 2.5, sr), D.svf("bp", 300, 2.5, sr)
    local start = floor(t0 * sr)
    for i = 0, floor(len * sr) - 1 do
        local k = i / (len * sr)
        if i % 32 == 0 then fl:set(250 * 2 ^ (k * 4)); fr:copyCoeffs(fl) end
        local e = k * k * gain
        local idx = (start + i) % n
        T.L[idx] = T.L[idx] + fl:process(rnd()) * e
        T.R[idx] = T.R[idx] + fr:process(rnd()) * e
    end
end

---------------------------------------------------------------- harmony (D minor)

local CH = {
    Dm  = { root = 38, pad = { 50, 57, 60, 65, 69 }, arp = { 62, 65, 69, 72 } },
    Bb  = { root = 34, pad = { 46, 53, 57, 62, 65 }, arp = { 58, 62, 65, 69 } },
    Gm  = { root = 31, pad = { 43, 50, 58, 62, 69 }, arp = { 55, 58, 62, 69 } },
    A   = { root = 33, pad = { 45, 52, 57, 61, 64 }, arp = { 57, 61, 64, 69 } },
    Asus= { root = 33, pad = { 45, 52, 57, 62, 64 }, arp = { 57, 62, 64, 69 } },
    Eb  = { root = 39, pad = { 51, 58, 62, 67, 70 }, arp = { 63, 67, 70, 74 } },
    C   = { root = 36, pad = { 48, 55, 60, 64, 67 }, arp = { 60, 64, 67, 72 } },
    Dm9 = { root = 38, pad = { 50, 57, 64, 65, 69 }, arp = { 62, 64, 65, 69 } },
}

-- merges equal neighbours into { chord, startBar, bars }
local function spans(prog)
    local out = {}
    for i, c in ipairs(prog) do
        local last = out[#out]
        if last and last.chord == c then last.bars = last.bars + 1
        else out[#out + 1] = { chord = c, bar = i - 1, bars = 1 } end
    end
    return out
end

---------------------------------------------------------------- tracks

local tracks = {}

-- MENU: dark ambient, 60 bpm, 24 bars (96 s). Drones, slow chords, glass motif, rain.
tracks.menu = function()
    local beat = 1.0
    local bar = 4 * beat
    local T = D.track(24 * bar, SR)
    D.drone(T, { voices = { { note = 26, detune = -6, pan = -0.4 }, { note = 26, detune = 6, pan = 0.4 },
                            { note = 33, detune = 0, pan = 0, gain = 0.6, wave = "tri" }, { note = 26, wave = "sine", gain = 0.9 } },
                 cutoff = 150, q = 1.1, lfo = { rate = 1 / 48, depth = 0.6, rate2 = 1 / 19.2, depth2 = 0.25 }, gain = 0.11, drive = 1.2 })
    local prog = { "Dm9", "Dm9", "Dm9", "Dm9", "Bb", "Bb", "Bb", "Bb", "Gm", "Gm", "Gm", "Gm",
                   "Eb", "Eb", "Eb", "Eb", "Dm", "Dm", "Dm", "Dm", "Asus", "Asus", "A", "A" }
    for _, sp in ipairs(spans(prog)) do
        local c = CH[sp.chord]
        pad(T, c.pad, sp.bar * bar, sp.bars * bar - 1, { a = 5, r = 7, cutoff = 360, bloom = 1.5, envA = 5, envD = 8, gain = 0.045 })
    end
    -- a single distant brass swell over the Eb section
    lead(T, 67, 12 * bar + 1, 6, { a = 2.5, r = 5, cutoff = 500, gain = 0.03 })
    lead(T, 70, 14 * bar + 2, 5, { a = 2, r = 5, cutoff = 500, gain = 0.025, from = 69 })
    -- glass motif, sparse and unresolved
    local motif = { { 0.5, 69 }, { 3.2, 65 }, { 5.0, 64 }, { 9.5, 72 }, { 11.0, 69 }, { 13.4, 67 },
                    { 16.5, 74 }, { 18.2, 69 }, { 21.0, 73 }, { 22.6, 69 } }
    for _, ev in ipairs(motif) do bell(T, ev[2], ev[1] * bar, { gain = 0.07, pan = (ev[2] % 3 - 1) * 0.5 }) end
    -- slow heartbeat sub
    for b = 0, 23, 2 do kick(T, b * bar, 0.35, { low = 38, high = 70, d = 0.5, drive = 1 }) end
    D.delay(T, { time = 0.75, feedback = 0.55, mix = 0.35, pingpong = true, tone = 2500, lowcut = 300 })
    D.noiseBed(T, { cutoff = 2800, q = 0.5, hp = 900, gain = 0.04, seed = 11,
                    lfo = { rate = 1 / 24, depth = 0.4, amp = 0.5 }, drops = { rate = 9, freq = 3200, gain = 0.16 } })
    D.noiseBed(T, { kind = "lp", cutoff = 220, q = 0.7, gain = 0.05, seed = 23, lfo = { rate = 1 / 32, depth = 0.5, amp = 0.6 } })
    D.reverb(T, { time = 9, size = 2.2, damp = 3200, mix = 0.55, pre = 0.04 })
    return { main = T }
end

-- GAME: 96 bpm, 32 bars (80 s). Four synced stems mixed by intensity in the game:
-- ambient (always, shop uses it alone), pulse (early), bass (mid), seq (late).
local GAME_PROG = { "Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A", "A", "Dm", "Eb", "Bb", "C", "Gm", "Bb", "A", "A",
                    "Dm", "Dm", "Bb", "Bb", "Gm", "Gm", "A", "A", "Dm", "Eb", "Bb", "C", "Gm", "Bb", "A", "A" }

tracks.game = function()
    local beat = 60 / 96
    local bar, s16 = 4 * beat, beat / 4
    local len = #GAME_PROG * bar
    local amb, pul, bas, seq = D.track(len, SR), D.track(len, SR), D.track(len, SR), D.track(len, SR)

    -- ambient: drone, dark pads, air, sparse glass
    D.drone(amb, { voices = { { note = 26, detune = -7, pan = -0.5 }, { note = 26, detune = 7, pan = 0.5 },
                              { note = 33, wave = "tri", gain = 0.5 } },
                   cutoff = 170, q = 1, lfo = { rate = 1 / 40, depth = 0.5 }, gain = 0.09, drive = 1.3 })
    for _, sp in ipairs(spans(GAME_PROG)) do
        pad(amb, CH[sp.chord].pad, sp.bar * bar, sp.bars * bar - 0.4,
            { a = 2.2, r = 3.5, cutoff = 340, bloom = 1.2, envA = 2.5, envD = 5, gain = 0.04 })
    end
    for b = 2, 31, 4 do bell(amb, CH[GAME_PROG[b + 1]].arp[4] + 12, b * bar + beat * 1.5, { gain = 0.045, pan = (b % 8 < 4) and -0.5 or 0.5 }) end
    D.noiseBed(amb, { cutoff = 3000, q = 0.5, hp = 1200, gain = 0.012, seed = 5, lfo = { rate = 1 / 20, depth = 0.4, amp = 0.5 } })
    D.delay(amb, { time = beat * 1.5, feedback = 0.45, mix = 0.3, pingpong = true, tone = 2400, lowcut = 300 })
    D.reverb(amb, { time = 7, size = 2, damp = 3500, mix = 0.5 })

    -- pulse: soft four-on-the-floor thump, offbeat pulse bass, quiet shaker
    for b = 0, #GAME_PROG - 1 do
        local root = CH[GAME_PROG[b + 1]].root
        for q = 0, 3 do
            local t = b * bar + q * beat
            kick(pul, t, 0.55, { low = 46, high = 105, d = 0.22, drive = 1.2 })
            D.note(pul, t + beat / 2, { note = root + 12, a = 0.003, d = 0.12, s = 0, r = 0.06, dur = 0.01,
                osc = { { wave = "pulse", width = 0.45, detune = -4 }, { wave = "pulse", width = 0.45, detune = 4 } },
                filter = { cutoff = 240, q = 1.4, env = 1.6, envA = 0.002, envD = 0.05 }, gain = 0.09 })
        end
        for st = 0, 15 do
            local acc = (st % 4 == 2) and 1 or 0.45
            noiseHit(pul, b * bar + st * s16, { freq = 6500, q = 0.9, d = 0.022, gain = 0.03 * acc, pan = (st % 2 == 0) and -0.4 or 0.4 })
        end
    end
    D.pump(pul, beat, 0.3, 0.09)
    D.reverb(pul, { time = 1.6, size = 1, damp = 4000, mix = 0.18 })

    -- bass: driving 16th ostinato with octave and fifth leaps
    local hits = { 1, 0, 1, 1, 1, 0, 1, 0, 1, 1, 0, 1, 1, 0, 1, 1 }
    local offs = { 0, 0, 12, 0, 0, 0, 7, 0, 0, 12, 0, 10, 0, 0, 7, 12 }
    for b = 0, #GAME_PROG - 1 do
        local root = CH[GAME_PROG[b + 1]].root
        for st = 0, 15 do
            if hits[st + 1] == 1 then
                local accent = (st % 4 == 0) and 1.15 or 0.85
                bass(bas, root + offs[st + 1], b * bar + st * s16, s16 * 0.8,
                    { gain = 0.13 * accent, cutoff = 150 + (b % 8) * 12, env = 2.2 + (st % 4 == 0 and 0.6 or 0) })
            end
        end
    end
    D.reverb(bas, { time = 1.2, size = 0.8, damp = 3000, mix = 0.1, lowcut = 250 })

    -- seq: dark pluck sequence, industrial drums, restrained lead motif (second half)
    local order = { 1, 2, 3, 4, 3, 2, 4, 1, 2, 3, 1, 4, 3, 1, 2, 4 }
    for b = 0, #GAME_PROG - 1 do
        local arp = CH[GAME_PROG[b + 1]].arp
        for st = 0, 15 do
            local m = arp[order[st + 1]] + ((b % 2 == 1 and st >= 8) and 12 or 0)
            pluck(seq, m, b * bar + st * s16, { gain = 0.05 * ((st % 4 == 0) and 1.2 or 0.8), pan = (st % 2 == 0) and -0.35 or 0.35,
                cutoff = 220 + 40 * math.sin(b / 32 * math.pi * 2) })
        end
        snare(seq, b * bar + beat, 0.8)
        snare(seq, b * bar + 3 * beat, 0.9)
        for q = 0, 7 do hat(seq, b * bar + q * 2 * s16 + s16 * 2, q % 2 == 1 and 0.9 or 0.6, q == 7 and b % 4 == 3, (q % 2 == 0) and 0.3 or -0.3) end
        if b % 2 == 1 then clank(seq, b * bar + 3.5 * beat, 0.9, (b % 4 == 1) and -0.5 or 0.5) end
        if b % 8 == 7 then
            for k, m in ipairs({ 50, 47, 45, 43 }) do tom(seq, b * bar + 3 * beat + (k - 1) * s16, m, 0.7) end
        end
    end
    local motif = { { 16, 74, 2 }, { 18, 77, 1 }, { 19, 76, 1 }, { 20, 74, 2 }, { 22, 73, 2 },
                    { 24, 69, 1 }, { 25, 70, 1 }, { 26, 77, 1 }, { 27, 76, 1 }, { 28, 74, 1 }, { 29, 77, 1 }, { 30, 76, 2 } }
    for _, ev in ipairs(motif) do lead(seq, ev[2], ev[1] * bar, ev[3] * bar - 0.3, { gain = 0.04 }) end
    D.delay(seq, { time = s16 * 3, feedback = 0.35, mix = 0.25, pingpong = true, tone = 3000, lowcut = 400 })
    D.reverb(seq, { time = 2.8, size = 1.4, damp = 4500, mix = 0.28 })

    D.scale(pul, 1.4) -- stem balance: pulse and seq carry transients, low rms
    D.scale(seq, 1.6)
    return { ambient = amb, pulse = pul, bass = bas, seq = seq }
end

-- BOSS: 96 bpm, 16 bars (40 s), Phrygian menace: heavy drums, distorted ostinato,
-- dissonant brass stabs, tremolo strings and risers.
tracks.boss = function()
    local beat = 60 / 96
    local bar, s16 = 4 * beat, beat / 4
    local prog = { "Dm", "Eb", "Dm", "Eb", "Bb", "A", "Gm", "A", "Dm", "Eb", "Dm", "Eb", "Bb", "C", "A", "A" }
    local T = D.track(#prog * bar, SR)
    D.drone(T, { voices = { { note = 26, detune = -9, pan = -0.5 }, { note = 26, detune = 9, pan = 0.5 }, { note = 27, gain = 0.35 } },
                 cutoff = 260, q = 1.4, lfo = { rate = 1 / 10, depth = 0.6 }, gain = 0.08, drive = 2.5 })
    for b = 0, #prog - 1 do
        local c = CH[prog[b + 1]]
        -- ostinato
        for st = 0, 15 do
            local off = (st == 6 or st == 14) and 12 or ((st == 11) and 1 or 0)
            bass(T, c.root + off, b * bar + st * s16, s16 * 0.85, { gain = 0.14, cutoff = 220, env = 2.8, drive = 3.2 })
        end
        -- drums
        for q = 0, 3 do kick(T, b * bar + q * beat, 1, { low = 42, high = 150, d = 0.32, drive = 2 }) end
        if b % 2 == 1 then kick(T, b * bar + 3.75 * beat, 0.7, { low = 42, high = 140, d = 0.2, drive = 2 }) end
        snare(T, b * bar + beat, 1.1)
        snare(T, b * bar + 3 * beat, 1.2)
        for st = 0, 15 do hat(T, b * bar + st * s16, (st % 2 == 1) and 0.8 or 0.45, false, (st % 4 < 2) and 0.35 or -0.35) end
        for k, m in ipairs({ 45, 43 }) do tom(T, b * bar + (1.5 + k) * beat + s16 * 2, m, 0.8) end
        -- stabs on the bar
        for _, m in ipairs(c.pad) do
            D.note(T, b * bar, { note = m + 12, a = 0.005, d = 0.35, s = 0.1, r = 0.4, dur = 0.3,
                osc = { { wave = "saw", detune = -10, pan = -0.7 }, { wave = "saw", detune = 10, pan = 0.7 } },
                filter = { cutoff = 500, q = 1.2, env = 2.5, envA = 0.004, envD = 0.12 }, drive = 1.8, gain = 0.03 })
        end
        -- tremolo minor-second cluster, high and thin
        if b % 4 >= 2 then
            for st = 0, 15 do
                for _, m in ipairs({ 74, 75 }) do
                    D.note(T, b * bar + st * s16, { note = m, a = 0.005, d = 0.08, s = 0.3, r = 0.05, dur = s16 * 0.7,
                        osc = { { wave = "saw", detune = -8, pan = -0.6 }, { wave = "saw", detune = 8, pan = 0.6 } },
                        filter = { cutoff = 1800, q = 0.8 }, gain = 0.012 })
                end
            end
        end
        if b % 4 == 0 then riser(T, (b + 2) * bar, 2 * bar, 0.08) end
    end
    D.delay(T, { time = s16 * 3, feedback = 0.3, mix = 0.15, pingpong = true, tone = 2500, lowcut = 500 })
    D.reverb(T, { time = 2.4, size = 1.5, damp = 4000, mix = 0.25 })
    D.saturate(T, 1.4)
    return { main = T }
end

-- GAME OVER: 26 s, not looping. Chords sink, glass notes fall, everything dissolves.
tracks.gameover = function()
    local T = D.track(26, SR, false)
    D.drone(T, { voices = { { note = 26, detune = -5, pan = -0.4 }, { note = 26, detune = 5, pan = 0.4 } },
                 cutoff = 140, lfo = { rate = 0.05, depth = 0.5 }, gain = 0.1, fade = 0 })
    pad(T, CH.Dm9.pad, 0.2, 7, { a = 1.5, r = 6, cutoff = 420, gain = 0.05 })
    pad(T, CH.Bb.pad, 6.5, 6, { a = 3, r = 6, cutoff = 360, gain = 0.045 })
    pad(T, CH.Gm.pad, 12, 5, { a = 3, r = 7, cutoff = 300, gain = 0.04 })
    pad(T, { 38, 45, 50, 53, 57 }, 17, 3, { a = 3, r = 6, cutoff = 240, gain = 0.04 })
    for k, m in ipairs({ 69, 65, 64, 62, 57 }) do bell(T, m, 0.4 + (k - 1) * 2.8, { gain = 0.07 - k * 0.008, pan = (k % 2 == 0) and 0.4 or -0.4 }) end
    D.delay(T, { time = 0.9, feedback = 0.5, mix = 0.35, pingpong = true, tone = 2200, lowcut = 300 })
    D.reverb(T, { time = 10, size = 2.4, damp = 2800, mix = 0.6 })
    D.fadeOut(T, 9)
    return { main = T }
end

---------------------------------------------------------------- export

local function sh(cmd)
    local ok = os.execute(cmd)
    return ok == true or ok == 0
end

local function decodeLength(path)
    local p = io.popen("ffmpeg -v error -i '" .. path .. "' -f s16le -ac 2 - | wc -c")
    local bytes = tonumber(p:read("*a"))
    p:close()
    return bytes and floor(bytes / 4) or -1
end

local want = {}
for _, a in ipairs(arg) do want[a] = true end
os.execute("mkdir -p " .. OUT)
local tmp = os.getenv("TMPDIR") or "/tmp"
for _, name in ipairs({ "menu", "game", "boss", "gameover" }) do
    if not next(want) or want[name] then
        local t0 = os.clock()
        local stems = tracks[name]()
        -- shared mastering gain: the full mix (all stems) peaks at -1.5 dBFS
        local names = {}
        for k in pairs(stems) do names[#names + 1] = k end
        table.sort(names)
        local first = stems[names[1]]
        local sum = D.track(first.n / SR, SR, first.loop)
        for _, k in ipairs(names) do D.dcblock(stems[k]); D.mixInto(sum, stems[k]) end
        local st = D.stats(sum)
        local g = 0.84 / st.peak
        io.write(string.format("%-9s %5.1fs  mix peak %.3f rms %.1f dB -> %.1f dB  width %.2f  (%.1fs cpu)\n",
            name, first.n / SR, st.peak, st.db, st.db + 20 * math.log10(g), st.width, os.clock() - t0))
        for _, k in ipairs(names) do
            local s = D.stats(stems[k])
            local wav = string.format("%s/neon_%s_%s.wav", tmp, name, k)
            local ogg = string.format("%s/%s_%s.ogg", OUT, name, k)
            D.writeWav(stems[k], wav, g)
            assert(sh(string.format("ffmpeg -v error -y -i '%s' -c:a libvorbis -q:a %d '%s'", wav, QUALITY, ogg)), "ffmpeg failed")
            os.remove(wav)
            local decoded = decodeLength(ogg)
            io.write(string.format("  %-22s rms %6.1f dB  peak %.2f  samples %d (decoded %d)%s\n", ogg,
                s.db + 20 * math.log10(g), s.peak * g, stems[k].n, decoded, decoded == stems[k].n and "" or "  LENGTH MISMATCH"))
        end
    end
end
