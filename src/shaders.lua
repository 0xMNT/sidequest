-- GLSL sources (LÖVE shader dialect, GLSL ES 1.00 compatible for mobile).
-- Validate with: luajit tools/check_shaders.lua
local S = {}

-- Animated backdrop in one pass: gradient, drifting nebula, world grid,
-- level-up pulse ring and vignette. Drawn as a unit quad scaled to the screen.
S.background = [[
// Two layers in one pass:
//  far:  dark gradient + nebula, animated by time only (never by camera or player)
//  floor: world-anchored grid that scrolls with the camera (spatial reference),
//         lit by a few local lights and bent by short-lived shock ripples.
extern vec2 cam;        // world position at the screen center incl. shake, modulo 1024
extern vec2 nebula;     // time drift of the nebula, modulo 512
extern vec2 view;       // screen size in pixels
extern float scale;     // pixels per world unit
extern float detail;    // 0..1 nebula strength
extern vec3 pulse;      // wave-clear ring: offset from screen center (world), age (< 0: off)
extern vec4 ripples[6]; // offset from screen center (world) xy, age, strength (0: off)
extern vec4 lights[6];  // offset xy, radius, intensity (0: off)
extern vec3 lightCol[6];

float hash(vec2 p) {
    p = fract(p * vec2(0.1031, 0.1030));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float gridLine(vec2 world, float cell, float width) {
    vec2 d = abs(fract(world / cell - 0.5) - 0.5) * cell * scale; // distance in pixels
    return 1.0 - smoothstep(0.0, width, min(d.x, d.y));
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 px = tc * view;
    vec2 offset = (px - view * 0.5) / scale;

    // far layer: deep, dark gradient; nebula drifts with time only
    vec3 col = mix(vec3(0.030, 0.014, 0.068), vec3(0.006, 0.007, 0.022), tc.y);
    vec2 np = nebula + (px / view.y) * 1.6;
    float n = noise(np) * 0.62 + noise(np * 2.03 + 7.1) * 0.38;
    n = smoothstep(0.5, 0.97, n) * detail;
    vec3 tint = mix(vec3(0.30, 0.06, 0.40), vec3(0.03, 0.22, 0.40), noise(np * 0.45 + 13.0));
    col += tint * n * 0.16;

    // floor: shock ripples bend the grid locally and light it up
    vec2 warp = vec2(0.0);
    float rippleGlow = 0.0;
    for (int i = 0; i < 6; i++) {
        vec4 r = ripples[i];
        if (r.w > 0.0) {
            vec2 dv = offset - r.xy;
            float d = length(dv) + 0.001;
            float radius = r.z * 520.0;
            float band = exp(-abs(d - radius) * 0.035) * max(0.0, 1.0 - r.z / 0.75) * r.w;
            warp += dv / d * band * 7.0;
            rippleGlow += band;
        }
    }
    vec2 world = cam + offset - warp;

    float minor = gridLine(world, 64.0, 1.1);
    float major = gridLine(world, 256.0, 1.6);
    float grid = minor * 0.07 + major * 0.12;

    // local lights: brighten the grid (and a little of the floor) around them
    vec3 lit = vec3(0.0);
    float lightAmt = 0.0;
    for (int i = 0; i < 6; i++) {
        vec4 l = lights[i];
        if (l.w > 0.0) {
            vec2 dv = (offset - l.xy) / l.z;
            float k = l.w * exp(-dot(dv, dv) * 2.2);
            lit += lightCol[i] * k;
            lightAmt += k;
        }
    }
    float lineBoost = 1.0 + lightAmt * 3.0 + rippleGlow * 4.0;

    if (pulse.z >= 0.0) {
        float r = pulse.z * 950.0;
        float d = abs(length(offset - pulse.xy) - r);
        float ring = exp(-d * 0.018) * max(0.0, 1.0 - pulse.z / 1.3);
        grid += ring * (minor + major) * 0.9;
        col += vec3(1.0, 0.8, 0.35) * ring * 0.05;
    }
    vec3 lineCol = mix(vec3(0.30, 0.42, 1.0), lit / max(lightAmt, 0.001), min(0.6, lightAmt));
    col += lineCol * grid * lineBoost;
    col += lit * 0.035 + vec3(0.25, 0.4, 1.0) * rippleGlow * 0.025;

    vec2 v = tc - 0.5;
    col *= 1.0 - dot(v, v) * 0.7;
    return vec4(col, 1.0);
}
]]

-- Main menu backdrop: domain-warped color flow (violet, blue, teal), faint flowing
-- contour waves, a soft halo behind the central motif, light pulses, vignette and
-- grain. `detail` drops noise octaves and the contour layer on weak hardware.
S.menu = [[
extern vec2 view;       // screen size in pixels
extern float time;
extern float fade;      // 0..1 opacity over the gameplay backdrop
extern float detail;    // 0..1
extern vec2 core;       // motif center, 0..1 screen coordinates
extern float coreRadius;// motif radius relative to screen height
extern vec2 drift;      // parallax offset (pointer), in screen heights
extern float pulse;     // age of the last light pulse in s (< 0: none)
extern float grain;     // 0..1

float hash(vec2 p) {
    p = fract(p * vec2(0.1031, 0.1030));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p, float octaves) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        if (float(i) >= octaves) break;
        v += a * noise(p);
        p = p * 2.03 + vec2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    float aspect = view.x / view.y;
    vec2 uv = vec2(tc.x * aspect, tc.y);
    float oct = 2.0 + floor(detail * 2.0 + 0.5);
    float t = time;

    // slow organic flow (domain warping)
    vec2 p = uv * 1.6 + drift * 0.35;
    vec2 q = vec2(fbm(p + vec2(0.0, t * 0.035), oct), fbm(p + vec2(5.2, 1.3) - vec2(t * 0.028, 0.0), oct));
    vec2 r = vec2(fbm(p + 2.2 * q + vec2(1.7, 9.2) + t * 0.018, oct),
                  fbm(p + 2.2 * q + vec2(8.3, 2.8) - t * 0.015, oct));
    float n = fbm(p + 2.6 * r, oct);

    vec3 deep   = vec3(0.022, 0.016, 0.060);
    vec3 violet = vec3(0.230, 0.070, 0.360);
    vec3 blue   = vec3(0.060, 0.120, 0.380);
    vec3 teal   = vec3(0.020, 0.330, 0.380);
    vec3 col = mix(deep, violet, smoothstep(0.25, 0.85, n));
    col = mix(col, blue, clamp(q.y * q.y * 1.4, 0.0, 1.0) * 0.75);
    col = mix(col, teal, smoothstep(0.5, 0.95, r.x) * 0.7);
    col *= 0.9;

    // hypnotic contour waves riding on the flow
    float w = sin(n * 34.0 - t * 0.55);
    float lines = smoothstep(0.93, 1.0, w) * (0.4 + 0.6 * smoothstep(0.35, 0.75, n));
    col += vec3(0.30, 0.42, 0.90) * lines * 0.07 * detail;

    // halo behind the motif, breathing
    vec2 c = vec2(core.x * aspect, core.y);
    float d = length(uv - c) / max(coreRadius, 0.001);
    float breathe = 0.85 + 0.15 * sin(t * 1.3);
    col += vec3(0.10, 0.34, 0.46) * exp(-d * 1.15) * 0.42 * breathe;
    col += vec3(0.26, 0.10, 0.40) * exp(-d * 0.45) * 0.16;

    // expanding light pulse from the core
    if (pulse >= 0.0 && pulse < 2.2) {
        float rr = pulse * 1.15;
        float ring = exp(-abs(d * coreRadius - rr) * 22.0) * (1.0 - pulse / 2.2);
        col += vec3(0.35, 0.75, 0.95) * ring * 0.16;
    }

    // gentle analog: slow rolling brightness band, vignette, grain
    col *= 1.0 + 0.025 * sin(tc.y * 5.0 - t * 0.6);
    vec2 v = (tc - 0.5) * vec2(aspect, 1.0);
    col *= 1.0 - dot(v, v) * 0.75;
    float g = hash(sc + floor(t * 24.0) * vec2(37.0, 91.0)) - 0.5;
    col += g * 0.03 * grain;

    return vec4(max(col, vec3(0.0)), fade);
}
]]

-- Bright pass + 4-tap downsample for bloom.
S.bright = [[
extern vec2 texel;      // 1 / source size
extern float threshold;

vec3 bright(Image tex, vec2 uv) {
    vec3 c = Texel(tex, uv).rgb;
    float b = max(c.r, max(c.g, c.b));
    return c * smoothstep(threshold, threshold + 0.35, b);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec3 c = bright(tex, tc + texel * vec2(-1.0, -1.0)) + bright(tex, tc + texel * vec2(1.0, -1.0))
           + bright(tex, tc + texel * vec2(-1.0, 1.0)) + bright(tex, tc + texel * vec2(1.0, 1.0));
    return vec4(c * 0.25, 1.0);
}
]]

-- Separable 9-tap Gaussian using linear filtering (5 fetches).
S.blur = [[
extern vec2 dir; // texel size * direction

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec3 c = Texel(tex, tc).rgb * 0.2270270270;
    c += Texel(tex, tc + dir * 1.3846153846).rgb * 0.3162162162;
    c += Texel(tex, tc - dir * 1.3846153846).rgb * 0.3162162162;
    c += Texel(tex, tc + dir * 3.2307692308).rgb * 0.0702702703;
    c += Texel(tex, tc - dir * 3.2307692308).rgb * 0.0702702703;
    return vec4(c, 1.0);
}
]]

-- Final composite: bloom, chromatic aberration, scanlines, grain, vignette, flash.
S.composite = [[
extern Image bloom;
extern float bloomStrength;
extern float crt;          // 0..1
extern float time;
extern vec2 res;           // output size in pixels
extern float lineSpacing;  // scanline period in pixels
extern float chroma;       // extra aberration (hurt / level-up pulses)
extern vec4 flash;         // additive color flash: rgb, amount

float hash(vec2 p) {
    p = fract(p * vec2(0.1031, 0.1030));
    p += dot(p, p.yx + 33.33);
    return fract((p.x + p.y) * p.x);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 p = tc - 0.5;
    float r2 = dot(p, p);
    float ca = (0.0008 * crt + chroma) * r2 * 4.0;
    vec3 c;
    c.r = Texel(tex, tc + p * ca).r;
    c.g = Texel(tex, tc).g;
    c.b = Texel(tex, tc - p * ca).b;

    c += Texel(bloom, tc).rgb * bloomStrength;

    float y = tc.y * res.y;
    float scan = 0.5 + 0.5 * cos(6.2831853 * y / lineSpacing);
    c *= 1.0 - crt * 0.10 * scan;

    float g = hash(floor(tc * res) + floor(time * 24.0) * vec2(17.0, 13.0));
    c += (g - 0.5) * 0.03 * crt;

    c *= 1.0 - r2 * (0.25 + 0.45 * crt);
    c += flash.rgb * flash.a;
    return vec4(c, 1.0);
}
]]

return S
