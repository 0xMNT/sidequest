-- Offline stereo DSP for the soundtrack (LuaJIT + FFI). Not loaded by the game.
-- A track is { L, R, n, sr }: two double buffers of n samples that form a seamless
-- loop. Notes wrap around the loop end, effects run twice over the loop so their
-- tails continue at the start, continuous layers are crossfaded into themselves.
local ffi = require("ffi")

local sin, cos, exp, log, floor, abs, min, max, sqrt, pi, tanh =
    math.sin, math.cos, math.exp, math.log, math.floor, math.abs, math.min, math.max, math.sqrt, math.pi,
    nil
local TWO_PI = 2 * pi

local D = {}

local function buf(n) return ffi.new("double[?]", n) end
D.buf = buf

function D.track(seconds, sr, loop)
    sr = sr or 44100
    local n = floor(seconds * sr + 0.5)
    return { L = buf(n), R = buf(n), n = n, sr = sr, loop = loop ~= false }
end

function D.mtof(m) return 440 * 2 ^ ((m - 69) / 12) end

-- Deterministic noise (xorshift32), [-1, 1).
function D.noise(seed)
    local s = ffi.new("uint32_t[1]", (seed or 1) * 2654435761 % 4294967296)
    if s[0] == 0 then s[0] = 1 end
    return function()
        local x = s[0]
        x = bit.bxor(x, bit.lshift(x, 13))
        x = bit.bxor(x, bit.rshift(x, 17))
        x = bit.bxor(x, bit.lshift(x, 5))
        s[0] = x
        return s[0] / 2147483648 - 1
    end
end

local function softclip(x)
    if x > 3 then x = 3 elseif x < -3 then x = -3 end
    return x * (27 + x * x) / (27 + 9 * x * x)
end
D.softclip = softclip

local function panGains(p) -- equal power, p in [-1, 1]
    local a = (p + 1) * pi / 4
    return cos(a), sin(a)
end

---------------------------------------------------------------- filter

-- Zero-delay-feedback state-variable filter. kind: lp, hp, bp.
local SVF = {}
SVF.__index = SVF
function D.svf(kind, cutoff, q, sr)
    local f = setmetatable({ kind = kind, q = q or 0.707, sr = sr, ic1 = 0, ic2 = 0 }, SVF)
    f:set(cutoff)
    return f
end
function SVF:set(cutoff)
    cutoff = min(max(cutoff, 15), self.sr * 0.45)
    local g = math.tan(pi * cutoff / self.sr)
    local k = 1 / self.q
    self.k = k
    self.a1 = 1 / (1 + g * (g + k))
    self.a2 = g * self.a1
    self.a3 = g * self.a2
end
function SVF:process(x)
    local v3 = x - self.ic2
    local v1 = self.a1 * self.ic1 + self.a2 * v3
    local v2 = self.ic2 + self.a2 * self.ic1 + self.a3 * v3
    self.ic1 = 2 * v1 - self.ic1
    self.ic2 = 2 * v2 - self.ic2
    local kind = self.kind
    if kind == "lp" then return v2 end
    if kind == "bp" then return v1 * self.k end
    return x - self.k * v1 - v2
end
-- shares coefficients with `other` (stereo pairs)
function SVF:copyCoeffs(o) self.k, self.a1, self.a2, self.a3 = o.k, o.a1, o.a2, o.a3 end

---------------------------------------------------------------- oscillators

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

local function oscSample(o, ph, dt)
    local w = o.wave
    if w == "saw" then
        return 2 * ph - 1 - polyblep(ph, dt)
    elseif w == "pulse" then
        local pw = o.width or 0.5
        local v = ph < pw and 1 or -1
        return v + polyblep(ph, dt) - polyblep((ph - pw) % 1, dt)
    elseif w == "tri" then
        return 1 - 4 * abs(ph - 0.5)
    end
    return sin(ph * TWO_PI)
end

---------------------------------------------------------------- notes

--[[ Renders one note into track T at time t0 (s). Options:
  freq / note (midi), from (start freq, glides to freq over `glide` s)
  osc      list of { wave = saw|pulse|tri|sine|fm, detune = cents, octave, pan, gain, width,
                     ratio, index, indexDecay (fm) }
  a, d, s, r, dur   envelope (linear attack, exponential decay/release)
  filter   { kind, cutoff, q, env (octaves at peak), envA, envD, lfo = { rate, depth (oct) }, poles = 2|4 }
  vibrato  { rate, depth (semitones), delay }
  drift    cents of slow random pitch wander (analog feel)
  drive    saturation amount before the envelope
  gain, pan, width (stereo spread multiplier for osc pans), seed ]]
function D.note(T, t0, o)
    local sr, n, L, R = T.sr, T.n, T.L, T.R
    local a, d, s, r = max(o.a or 0.005, 0.0005), o.d or 0.2, o.s or 1, max(o.r or 0.2, 0.003)
    local dur = o.dur or (a + d)
    local len = floor((dur + r * 1.5) * sr)
    local start = floor(t0 * sr + 0.5)
    local f0 = o.freq or D.mtof(o.note or 60)
    local from = o.from
    local glide = o.glide or 0.1
    local oscs = o.osc or { { wave = "saw" } }
    local spread = o.width or 1
    local basePan = o.pan or 0
    local ratio, gl, gr, phase, mph = {}, {}, {}, {}, {}
    local rnd = D.noise(o.seed or (start % 99991 + 7))
    for j, oc in ipairs(oscs) do
        ratio[j] = 2 ^ ((oc.detune or 0) / 1200) * 2 ^ (oc.octave or 0)
        local p = max(-1, min(1, basePan + (oc.pan or 0) * spread))
        local l, rr = panGains(p)
        local g = oc.gain or 1
        gl[j], gr[j] = l * g, rr * g
        phase[j] = o.phaseRandom == false and 0 or (rnd() * 0.5 + 0.5)
        mph[j] = 0
    end
    local nosc = #oscs
    local flt = o.filter
    local fl, fr
    if flt then
        fl = D.svf(flt.kind or "lp", flt.cutoff, flt.q, sr)
        fr = D.svf(flt.kind or "lp", flt.cutoff, flt.q, sr)
        if flt.poles == 4 then
            fl.b = D.svf(flt.kind or "lp", flt.cutoff, 0.6, sr)
            fr.b = D.svf(flt.kind or "lp", flt.cutoff, 0.6, sr)
        end
    end
    local vib = o.vibrato
    local driftAmt = (o.drift or 0) / 1200
    local drift, driftTarget = 0, 0
    local drive = o.drive
    local gain = o.gain or 1
    local wrap = T.loop
    local relLevel
    local fenvA, fenvD = flt and (flt.envA or 0.005), flt and (flt.envD or 0.3)
    for i = 0, len - 1 do
        local t = i / sr
        -- amplitude envelope
        local e
        if t < dur then
            if t < a then e = t / a else e = s + (1 - s) * exp(-(t - a) * 5 / d) end
            relLevel = e
        else
            e = relLevel * exp(-(t - dur) * 5 / r)
            local tail = (t - dur) / (r * 1.5)
            if tail > 0.8 then e = e * (1 - tail) * 5 end
        end
        -- pitch
        local f = f0
        if from then
            local k = min(1, t / glide)
            f = from * (f0 / from) ^ k
        end
        if vib then
            local vd = vib.delay or 0
            if t > vd then
                local ramp = min(1, (t - vd) / 0.6)
                f = f * 2 ^ (sin(TWO_PI * vib.rate * t) * vib.depth * ramp / 12)
            end
        end
        if driftAmt > 0 then
            if i % 2048 == 0 then driftTarget = rnd() * driftAmt end
            drift = drift + (driftTarget - drift) * 0.0004
            f = f * (1 + drift)
        end
        local sl, sr_ = 0, 0
        for j = 1, nosc do
            local oc = oscs[j]
            local inc = f * ratio[j] / sr
            local ph = phase[j] + inc
            if ph >= 1 then ph = ph - floor(ph) end
            phase[j] = ph
            local v
            if oc.wave == "fm" then
                local mp = mph[j] + inc * (oc.ratio or 2)
                if mp >= 1 then mp = mp - floor(mp) end
                mph[j] = mp
                local idx = (oc.index or 1) * exp(-t / (oc.indexDecay or 1e9))
                v = sin(TWO_PI * ph + idx * sin(TWO_PI * mp))
            else
                v = oscSample(oc, ph, inc)
            end
            sl = sl + v * gl[j]
            sr_ = sr_ + v * gr[j]
        end
        if flt then
            if i % 16 == 0 then
                local oct = 0
                if flt.env then
                    local fe = t < fenvA and t / fenvA or exp(-(t - fenvA) / fenvD)
                    oct = oct + flt.env * fe
                end
                if flt.lfo then oct = oct + sin(TWO_PI * flt.lfo.rate * (t0 + t)) * flt.lfo.depth end
                if flt.track then oct = oct + log(f / 261.6) / log(2) * flt.track end
                local c = flt.cutoff * 2 ^ oct
                fl:set(c); fr:copyCoeffs(fl)
                if fl.b then fl.b:set(c); fr.b:copyCoeffs(fl.b) end
            end
            sl, sr_ = fl:process(sl), fr:process(sr_)
            if fl.b then sl, sr_ = fl.b:process(sl), fr.b:process(sr_) end
        end
        if drive then sl, sr_ = softclip(sl * drive), softclip(sr_ * drive) end
        local idx = start + i
        if idx >= n then
            if not wrap then break end
            idx = idx % n
        end
        local g = e * gain
        L[idx] = L[idx] + sl * g
        R[idx] = R[idx] + sr_ * g
    end
end

---------------------------------------------------------------- continuous layers

-- Renders fn(i, t) -> l, r for n + fade samples and folds the overhang into the
-- start with an equal-power crossfade (seamless loop for non-periodic signals).
function D.layer(T, gain, fn, fade)
    local n, sr = T.n, T.sr
    fade = floor((fade or 2) * sr)
    if not T.loop then fade = 0 end
    local tl, tr = buf(n + fade), buf(n + fade)
    for i = 0, n + fade - 1 do
        local l, r = fn(i, i / sr)
        tl[i], tr[i] = l, r
    end
    for i = 0, fade - 1 do
        local k = i / fade
        local gin, gout = sin(k * pi / 2), cos(k * pi / 2)
        tl[i] = tl[i] * gin + tl[n + i] * gout
        tr[i] = tr[i] * gin + tr[n + i] * gout
    end
    for i = 0, n - 1 do
        T.L[i] = T.L[i] + tl[i] * gain
        T.R[i] = T.R[i] + tr[i] * gain
    end
end

-- Drone: detuned oscillators through a slowly breathing low-pass. Frequencies
-- given as midi notes; slow LFOs keep it moving.
function D.drone(T, o)
    local sr = T.sr
    local voices = {}
    for _, v in ipairs(o.voices) do
        local l, r = panGains(v.pan or 0)
        voices[#voices + 1] = { inc = D.mtof(v.note) * 2 ^ ((v.detune or 0) / 1200) / sr, ph = (v.phase or 0),
                                wave = v.wave or "saw", gl = l * (v.gain or 1), gr = r * (v.gain or 1), width = v.width }
    end
    local fl = D.svf("lp", o.cutoff, o.q or 0.8, sr)
    local fr = D.svf("lp", o.cutoff, o.q or 0.8, sr)
    local lfo = o.lfo or { rate = 0.05, depth = 0.5 }
    local amp = o.ampLfo
    D.layer(T, o.gain or 1, function(i, t)
        local l, r = 0, 0
        for _, v in ipairs(voices) do
            local ph = v.ph + v.inc
            if ph >= 1 then ph = ph - 1 end
            v.ph = ph
            local s = oscSample(v, ph, v.inc)
            l, r = l + s * v.gl, r + s * v.gr
        end
        if i % 32 == 0 then
            local c = o.cutoff * 2 ^ (sin(TWO_PI * lfo.rate * t) * lfo.depth
                + (lfo.rate2 and sin(TWO_PI * lfo.rate2 * t + 1.3) * (lfo.depth2 or 0) or 0))
            fl:set(c); fr:copyCoeffs(fl)
        end
        l, r = fl:process(l), fr:process(r)
        if o.drive then l, r = softclip(l * o.drive), softclip(r * o.drive) end
        if amp then
            local g = 1 - amp.depth * (0.5 + 0.5 * sin(TWO_PI * amp.rate * t))
            l, r = l * g, r * g
        end
        return l, r
    end, o.fade or 3)
end

-- Filtered stereo noise bed (rain, air, tape hiss) with optional droplets.
function D.noiseBed(T, o)
    local sr = T.sr
    local nl, nr = D.noise(o.seed or 3), D.noise((o.seed or 3) + 101)
    local fl = D.svf(o.kind or "bp", o.cutoff, o.q or 0.7, sr)
    local fr = D.svf(o.kind or "bp", o.cutoff, o.q or 0.7, sr)
    local hl = o.hp and D.svf("hp", o.hp, 0.7, sr)
    local hr = o.hp and D.svf("hp", o.hp, 0.7, sr)
    local lfo = o.lfo
    local drops = o.drops
    local dl, dr = 0, 0
    local dropRnd = D.noise((o.seed or 3) + 999)
    local dfl = drops and D.svf("bp", drops.freq or 2500, 4, sr)
    local dfr = drops and D.svf("bp", drops.freq or 2500, 4, sr)
    D.layer(T, o.gain or 1, function(i, t)
        if lfo and i % 64 == 0 then
            local c = o.cutoff * 2 ^ (sin(TWO_PI * lfo.rate * t) * lfo.depth)
            fl:set(c); fr:copyCoeffs(fl)
        end
        local l, r = fl:process(nl()), fr:process(nr())
        if hl then l, r = hl:process(l), hr:process(r) end
        if lfo and lfo.amp then
            local g = 1 - lfo.amp * (0.5 + 0.5 * sin(TWO_PI * lfo.rate * 0.7 * t + 2))
            l, r = l * g, r * g
        end
        if drops then
            if dropRnd() > 1 - 2 * drops.rate / sr then
                local amp = 0.3 + 0.7 * (dropRnd() * 0.5 + 0.5)
                if dropRnd() > 0 then dl = dl + amp else dr = dr + amp end
                if i % 3 == 0 then dfl:set((drops.freq or 2500) * (0.6 + 0.8 * (dropRnd() * 0.5 + 0.5))); dfr:copyCoeffs(dfl) end
            end
            l = l + dfl:process(dl) * drops.gain
            r = r + dfr:process(dr) * drops.gain
            dl, dr = dl * 0.92, dr * 0.92
        end
        return l, r
    end, o.fade or 2)
end

---------------------------------------------------------------- effects

-- Runs fn(i) over the loop; twice when looping so state wraps around the seam.
local function passes(T, fn)
    local n = T.n
    if T.loop then
        for i = 0, n - 1 do fn(i, false) end
    end
    for i = 0, n - 1 do fn(i, true) end
end

-- Stereo delay. pingpong alternates the repeats between channels.
function D.delay(T, o)
    local sr = T.sr
    local dn = max(1, floor(o.time * sr))
    local ll, lr = buf(dn), buf(dn)
    local pos = 0
    local fb, mix = o.feedback or 0.4, o.mix or 0.3
    local hl, hr = D.svf("lp", o.tone or 3500, 0.6, sr), D.svf("lp", o.tone or 3500, 0.6, sr)
    local cl, cr = D.svf("hp", o.lowcut or 150, 0.6, sr), D.svf("hp", o.lowcut or 150, 0.6, sr)
    local L, R = T.L, T.R
    passes(T, function(i, write)
        local xl, xr = L[i], R[i]
        local yl, yr = ll[pos], lr[pos]
        local fl_, fr_ = hl:process(yl), hr:process(yr)
        fl_, fr_ = cl:process(fl_), cr:process(fr_)
        if o.pingpong then
            ll[pos] = (xl + xr) * 0.5 + fr_ * fb
            lr[pos] = fl_ * fb
        else
            ll[pos] = xl + fl_ * fb
            lr[pos] = xr + fr_ * fb
        end
        pos = pos + 1
        if pos >= dn then pos = 0 end
        if write then L[i], R[i] = xl + yl * mix, xr + yr * mix end
    end)
end

-- 8-line feedback delay network reverb with input diffusion and damping.
-- o: time (T60 s), size (room scale), damp (Hz), mix, pre (s), lowcut (Hz)
function D.reverb(T, o)
    local sr = T.sr
    local size = o.size or 1
    local base = { 1427, 1637, 1871, 2063, 2269, 2459, 2693, 2903 }
    local lines, len, pos, g, lp = {}, {}, {}, {}, {}
    for k = 1, 8 do
        len[k] = floor(base[k] * size * sr / 44100)
        lines[k] = buf(len[k])
        pos[k] = 0
        g[k] = 10 ^ (-3 * len[k] / (sr * (o.time or 3)))
        lp[k] = 0
    end
    local da = exp(-TWO_PI * (o.damp or 5000) / sr)
    local diff, dlen, dpos = {}, { 142, 107, 379, 277 }, {}
    for k = 1, 4 do
        dlen[k] = floor(dlen[k] * sr / 44100)
        diff[k] = buf(dlen[k]); dpos[k] = 0
    end
    local pren = max(1, floor((o.pre or 0.02) * sr))
    local pre, ppos = buf(pren), 0
    local lc = D.svf("hp", o.lowcut or 120, 0.7, sr)
    local mix = o.mix or 0.3
    local L, R = T.L, T.R
    local y = {}
    passes(T, function(i, write)
        local xl, xr = L[i], R[i]
        local x = pre[ppos]
        pre[ppos] = lc:process((xl + xr) * 0.5)
        ppos = ppos + 1
        if ppos >= pren then ppos = 0 end
        for k = 1, 4 do -- allpass diffusion
            local d = diff[k]
            local b = d[dpos[k]]
            local v = x + b * 0.6
            d[dpos[k]] = v
            x = b - v * 0.6
            dpos[k] = dpos[k] + 1
            if dpos[k] >= dlen[k] then dpos[k] = 0 end
        end
        local sum = 0
        for k = 1, 8 do
            y[k] = lines[k][pos[k]]
            sum = sum + y[k]
        end
        sum = sum * 0.25
        for k = 1, 8 do
            local f = (y[k] - sum) * g[k]
            lp[k] = f + (lp[k] - f) * da
            local input = (k % 2 == 1) and x or -x
            lines[k][pos[k]] = input * 0.35 + lp[k]
            pos[k] = pos[k] + 1
            if pos[k] >= len[k] then pos[k] = 0 end
        end
        if write then
            local wl = y[1] - y[3] + y[5] - y[7] + 0.5 * (y[2] + y[6])
            local wr = y[2] - y[4] + y[6] - y[8] + 0.5 * (y[1] + y[5])
            L[i] = xl + wl * mix * 0.5
            R[i] = xr + wr * mix * 0.5
        end
    end)
end

-- Whole-track filter (tone shaping).
function D.filter(T, kind, cutoff, q)
    local fl, fr = D.svf(kind, cutoff, q or 0.7, T.sr), D.svf(kind, cutoff, q or 0.7, T.sr)
    local L, R = T.L, T.R
    passes(T, function(i, write)
        local l, r = fl:process(L[i]), fr:process(R[i])
        if write then L[i], R[i] = l, r end
    end)
end

function D.saturate(T, drive)
    for i = 0, T.n - 1 do
        T.L[i] = softclip(T.L[i] * drive) / drive
        T.R[i] = softclip(T.R[i] * drive) / drive
    end
end

-- Sidechain-style ducking: gain dips after each beat time in `beats` (seconds list,
-- repeating every `period` seconds).
function D.pump(T, period, depth, release)
    local sr, n = T.sr, T.n
    for i = 0, n - 1 do
        local t = (i / sr) % period
        local g = 1 - depth * exp(-t / release)
        T.L[i] = T.L[i] * g
        T.R[i] = T.R[i] * g
    end
end

-- Mid/side width: >1 wider, <1 narrower.
function D.width(T, w)
    for i = 0, T.n - 1 do
        local m, s = (T.L[i] + T.R[i]) * 0.5, (T.L[i] - T.R[i]) * 0.5 * w
        T.L[i], T.R[i] = m + s, m - s
    end
end

function D.mixInto(dst, src, gain)
    gain = gain or 1
    for i = 0, dst.n - 1 do
        dst.L[i] = dst.L[i] + src.L[i] * gain
        dst.R[i] = dst.R[i] + src.R[i] * gain
    end
end

function D.scale(T, g)
    for i = 0, T.n - 1 do T.L[i], T.R[i] = T.L[i] * g, T.R[i] * g end
end

-- DC blocker (two passes for loops).
function D.dcblock(T)
    local xl, yl, xr, yr = 0, 0, 0, 0
    local L, R = T.L, T.R
    passes(T, function(i, write)
        local l, r = L[i], R[i]
        local ol = l - xl + 0.9995 * yl
        local orr = r - xr + 0.9995 * yr
        xl, yl, xr, yr = l, ol, r, orr
        if write then L[i], R[i] = ol, orr end
    end)
end

function D.fadeOut(T, seconds)
    local fn = floor(seconds * T.sr)
    for k = 0, fn - 1 do
        local i = T.n - 1 - k
        local g = (k / fn) ^ 2
        T.L[i], T.R[i] = T.L[i] * g, T.R[i] * g
    end
end

function D.stats(T)
    local p, sum, sumS, sumM = 0, 0, 0, 0
    for i = 0, T.n - 1 do
        local l, r = T.L[i], T.R[i]
        p = max(p, abs(l), abs(r))
        sum = sum + l * l + r * r
        local m, s = (l + r) * 0.5, (l - r) * 0.5
        sumM, sumS = sumM + m * m, sumS + s * s
    end
    local rms = sqrt(sum / (2 * T.n))
    return { peak = p, rms = rms, db = 20 * math.log10(max(rms, 1e-9)), width = sqrt(sumS / max(sumM, 1e-12)) }
end

-- 16-bit PCM WAV with TPDF dither.
function D.writeWav(T, path, gain)
    gain = gain or 1
    local n = T.n
    local data = ffi.new("int16_t[?]", n * 2)
    local rnd = D.noise(77)
    for i = 0, n - 1 do
        for c = 0, 1 do
            local v = (c == 0 and T.L[i] or T.R[i]) * gain
            v = v * 32767 + (rnd() + rnd()) * 0.5
            if v > 32767 then v = 32767 elseif v < -32768 then v = -32768 end
            data[i * 2 + c] = floor(v + 0.5)
        end
    end
    local f = assert(io.open(path, "wb"))
    local bytes = n * 4
    local function u32(x) return string.char(x % 256, floor(x / 256) % 256, floor(x / 65536) % 256, floor(x / 16777216) % 256) end
    local function u16(x) return string.char(x % 256, floor(x / 256) % 256) end
    f:write("RIFF", u32(36 + bytes), "WAVE", "fmt ", u32(16), u16(1), u16(2), u32(T.sr), u32(T.sr * 4), u16(4), u16(16),
        "data", u32(bytes))
    f:write(ffi.string(data, bytes))
    f:close()
end

return D
