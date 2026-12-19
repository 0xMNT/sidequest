-- Procedural audio synthesis: oscillators, noise, ADSR, FM, filters, effects.
-- Pure Lua working on float buffers (1-based tables). Only toSoundData touches
-- LÖVE, so this module also runs inside the music thread and in tools/.
local sin, tan, exp, log, floor, abs, min, max, sqrt, pi =
    math.sin, math.tan, math.exp, math.log, math.floor, math.abs, math.min, math.max, math.sqrt, math.pi
local TWO_PI = pi * 2
local LN2_12 = log(2) / 12

local Synth = {}

function Synth.mtof(m)
    return 440 * 2 ^ ((m - 69) / 12)
end

function Synth.buffer(n)
    local b = {}
    for i = 1, n do b[i] = 0 end
    return b
end

-- Deterministic noise (Park–Miller), so every start sounds identical.
function Synth.noise(seed)
    local s = (seed or 12345) % 2147483646 + 1
    return function()
        s = (s * 16807) % 2147483647
        return s / 1073741823.5 - 1
    end
end

---------------------------------------------------------------- oscillators

-- Band-limiting correction for discontinuities (removes most aliasing).
local function polyblep(t, dt)
    if t < dt then
        t = t / dt
        return t + t - t * t - 1
    elseif t > 1 - dt then
        t = (t - 1) / dt
        return t * t + t + t + 1
    end
    return 0
end

local function osc(wave, ph, dt, width)
    if wave == "sine" then
        return sin(ph * TWO_PI)
    elseif wave == "saw" then
        return 2 * ph - 1 - polyblep(ph, dt)
    elseif wave == "pulse" then
        local v = ph < width and 1 or -1
        return v + polyblep(ph, dt) - polyblep((ph - width) % 1, dt)
    else -- "tri"
        return 1 - 4 * abs(ph - 0.5)
    end
end

---------------------------------------------------------------- filter

-- Zero-delay-feedback state-variable filter (stable under modulation).
local Filter = {}
Filter.__index = Filter

function Synth.filter(kind, cutoff, q, sr)
    local f = setmetatable({ kind = kind or "lp", q = q or 0.707, sr = sr, ic1 = 0, ic2 = 0 }, Filter)
    f:set(cutoff)
    return f
end

function Filter:set(cutoff)
    cutoff = min(max(cutoff, 20), self.sr * 0.45)
    local g = tan(pi * cutoff / self.sr)
    local k = 1 / self.q
    self.k = k
    self.a1 = 1 / (1 + g * (g + k))
    self.a2 = g * self.a1
    self.a3 = g * self.a2
end

function Filter:process(x)
    local v3 = x - self.ic2
    local v1 = self.a1 * self.ic1 + self.a2 * v3
    local v2 = self.ic2 + self.a2 * self.ic1 + self.a3 * v3
    self.ic1 = 2 * v1 - self.ic1
    self.ic2 = 2 * v2 - self.ic2
    local kind = self.kind
    if kind == "lp" then return v2 end
    if kind == "bp" then return v1 * self.k end -- unity gain at the peak
    return x - self.k * v1 - v2                 -- "hp"
end

---------------------------------------------------------------- note

local function envAt(t, a, d, s)
    if t < a then return t / a end
    return s + (1 - s) * exp(-(t - a) * 5 / d)
end

--[[ Renders one voice into buf, starting at sample index `start` (0-based).
Options (o):
  wave      "sine" | "saw" | "pulse" | "tri" | "noise"
  freq      Hz; freqEnd + glide: exponential pitch glide over `glide` seconds
  detune    list of cents, one oscillator each (default {0})
  width     pulse width (default 0.5)
  dur       gate length in seconds (default a + d)
  a,d,s,r   ADSR: attack s, decay time constant s, sustain level, release s
  gain      linear gain
  filter    { kind = "lp"|"bp"|"hp", cutoff, q, env = Hz added at onset, envDecay = s }
  fm        { ratio, index, decay } sine phase modulation of the carrier
  vibrato   { rate = Hz, depth = semitones, delay = s }
  wrap      loop length in samples: writes wrap around (seamless music loops)
  pump      function(sampleIndex) -> gain multiplier (sidechain feel)
  seed      noise seed
]]
function Synth.note(buf, sr, start, o)
    local a, d, s, r = o.a or 0.005, o.d or 0.1, o.s or 0, max(o.r or 0.05, 0.002)
    a = max(a, 0.0005)
    local dur = o.dur or (a + d)
    local len = floor((dur + r) * sr)
    local wrap, n = o.wrap, #buf
    local gain = o.gain or 1
    local wave = o.wave or "sine"
    local width = o.width or 0.5
    local noise = wave == "noise" and Synth.noise(o.seed or (start * 7 + 13))
    local f0 = o.freq or 440
    local logRatio = o.freqEnd and log(o.freqEnd / f0) or nil
    local glide = o.glide or 0.1
    local detune = o.detune or { 0 }
    local nosc = #detune
    local ratios, phases = {}, {}
    for j = 1, nosc do
        ratios[j] = 2 ^ (detune[j] / 1200)
        phases[j] = nosc > 1 and ((j - 1) * 0.381966) % 1 or 0
    end
    local oscNorm = 1 / nosc ^ 0.7
    local fo = o.filter
    local flt, cutoff, fenv, fdecay
    if fo then
        cutoff, fenv, fdecay = fo.cutoff or 2000, fo.env or 0, fo.envDecay or 0.1
        flt = Synth.filter(fo.kind, cutoff + fenv, fo.q, sr)
    end
    local fm = o.fm
    local fmPhase = 0
    local vib = o.vibrato
    local pump = o.pump
    local relLevel = dur < a and dur / a or envAt(dur, a, d, s)
    local invSr = 1 / sr

    for i = 0, len - 1 do
        local idx = start + i
        if wrap then
            idx = idx % wrap
        elseif idx >= n then
            break
        end
        local t = i * invSr

        local e
        if t > dur then
            local x = (t - dur) / r
            e = relLevel * (1 - x) * (1 - x)
        else
            e = envAt(t, a, d, s)
        end

        local v
        if noise then
            v = noise()
        else
            local f = f0
            if logRatio then f = f0 * exp(logRatio * min(t / glide, 1)) end
            if vib and t > (vib.delay or 0) then
                local ramp = min((t - (vib.delay or 0)) * 4, 1)
                f = f * exp(vib.depth * ramp * sin(TWO_PI * vib.rate * t) * LN2_12)
            end
            local dt = f * invSr
            v = 0
            if fm then
                local index = fm.index * (fm.decay and exp(-t / fm.decay) or 1)
                fmPhase = (fmPhase + dt * fm.ratio) % 1
                local mod = index * sin(fmPhase * TWO_PI)
                for j = 1, nosc do
                    local ph = (phases[j] + dt * ratios[j]) % 1
                    phases[j] = ph
                    v = v + sin(ph * TWO_PI + mod)
                end
            else
                for j = 1, nosc do
                    local odt = dt * ratios[j]
                    local ph = phases[j] + odt
                    if ph >= 1 then ph = ph - 1 end
                    phases[j] = ph
                    v = v + osc(wave, ph, odt, width)
                end
            end
            v = v * oscNorm
        end

        if flt then
            if fenv ~= 0 and i % 16 == 0 then flt:set(cutoff + fenv * exp(-t / fdecay)) end
            v = flt:process(v)
        end

        v = v * e * gain
        if pump then v = v * pump(start + i) end
        buf[idx + 1] = buf[idx + 1] + v
    end
end

---------------------------------------------------------------- effects
-- loop = true processes the buffer twice and keeps only the second pass,
-- so tails from the end of a loop continue seamlessly at its start.

function Synth.delay(buf, n, sr, time, feedback, mix, damp, loop)
    local dn = max(1, floor(time * sr))
    local line = Synth.buffer(dn)
    local pos, lp = 1, 0
    damp = damp or 0.3
    local passes = loop and 2 or 1
    for pass = 1, passes do
        local write = pass == passes
        for i = 1, n do
            local x = buf[i]
            local y = line[pos]
            lp = lp + (y - lp) * (1 - damp)
            line[pos] = x + lp * feedback
            pos = pos + 1
            if pos > dn then pos = 1 end
            if write then buf[i] = x + y * mix end
        end
    end
end

-- Small Schroeder/Freeverb-style reverb: 4 damped combs + 2 allpasses.
function Synth.reverb(buf, n, sr, mix, size, damp, loop)
    local scale = sr / 44100
    local combs, alls = {}, {}
    for i, len in ipairs({ 1116, 1188, 1277, 1356 }) do
        local l = floor(len * scale)
        combs[i] = { line = Synth.buffer(l), len = l, pos = 1, store = 0 }
    end
    for i, len in ipairs({ 556, 441 }) do
        local l = floor(len * scale)
        alls[i] = { line = Synth.buffer(l), len = l, pos = 1 }
    end
    size, damp = size or 0.8, damp or 0.3
    local passes = loop and 2 or 1
    for pass = 1, passes do
        local write = pass == passes
        for i = 1, n do
            local x = buf[i]
            local out = 0
            for c = 1, 4 do
                local cb = combs[c]
                local y = cb.line[cb.pos]
                cb.store = y * (1 - damp) + cb.store * damp
                cb.line[cb.pos] = x + cb.store * size
                cb.pos = cb.pos + 1
                if cb.pos > cb.len then cb.pos = 1 end
                out = out + y
            end
            out = out * 0.25
            for c = 1, 2 do
                local ap = alls[c]
                local b = ap.line[ap.pos]
                ap.line[ap.pos] = out + b * 0.5
                ap.pos = ap.pos + 1
                if ap.pos > ap.len then ap.pos = 1 end
                out = b - out
            end
            if write then buf[i] = x + out * mix end
        end
    end
end

-- Smooth saturation (Padé tanh). Rounds peaks instead of hard clipping.
function Synth.saturate(buf, n, drive)
    for i = 1, n do
        local x = buf[i] * drive
        if x > 3 then x = 3 elseif x < -3 then x = -3 end
        buf[i] = x * (27 + x * x) / (27 + 9 * x * x)
    end
end

function Synth.mix(dst, src, n, gain)
    gain = gain or 1
    for i = 1, n do dst[i] = dst[i] + src[i] * gain end
end

--[[ Final mastering of a buffer:
  - DC blocker (two passes for loops, so the seam stays continuous)
  - optional short fade-in/out (one-shots) against clicks
  - peak normalization to `peak` (headroom for polyphony) ]]
function Synth.finish(buf, n, peak, loop)
    local x1, y1 = 0, 0
    local passes = loop and 2 or 1
    for pass = 1, passes do
        local write = pass == passes
        for i = 1, n do
            local x = buf[i]
            local y = x - x1 + 0.9985 * y1
            x1, y1 = x, y
            if write then buf[i] = y end
        end
    end
    if not loop then
        local fin = min(n, 64)
        for i = 1, fin do buf[i] = buf[i] * (i - 1) / fin end
        local fout = min(n, 400)
        for i = 0, fout - 1 do
            local k = i / fout
            buf[n - i] = buf[n - i] * k * k
        end
    end
    local p = 0
    for i = 1, n do
        local v = abs(buf[i])
        if v > p then p = v end
    end
    if p > 0 then
        local g = peak / p
        for i = 1, n do buf[i] = buf[i] * g end
    end
end

-- Statistics for tests/tools: peak, rms, dc, biggest sample step, loop seam step.
function Synth.analyze(buf, n)
    local p, sum, dc, step = 0, 0, 0, 0
    for i = 1, n do
        local v = buf[i]
        if abs(v) > p then p = abs(v) end
        sum = sum + v * v
        dc = dc + v
        if i > 1 and abs(v - buf[i - 1]) > step then step = abs(v - buf[i - 1]) end
    end
    return { peak = p, rms = sqrt(sum / n), dc = dc / n, step = step, seam = abs(buf[1] - buf[n]) }
end

function Synth.toSoundData(buf, n, sr)
    local sd = love.sound.newSoundData(n, sr, 16, 1)
    for i = 1, n do
        local v = buf[i]
        if v > 1 then v = 1 elseif v < -1 then v = -1 end
        sd:setSample(i - 1, v)
    end
    return sd
end

return Synth
