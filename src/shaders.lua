-- GLSL sources (LÖVE shader dialect, GLSL ES 1.00 compatible for mobile).
-- Validate with: luajit tools/check_shaders.lua
local S = {}

-- Animated backdrop in one pass: gradient, drifting nebula, world grid,
-- level-up pulse ring and vignette. Drawn as a unit quad scaled to the screen.
S.background = [[
extern vec2 cam;        // world position at the screen center, modulo 1024 (grid period
                        // divides 1024; keeps numbers small for mediump GPUs)
extern vec2 nebula;     // slow parallax offset for the nebula, precomputed on the CPU
extern vec2 view;       // screen size in pixels
extern float scale;     // pixels per world unit
extern float time;
extern vec3 pulse;      // offset from screen center (world units) x, y, age in s (< 0: off)
extern float detail;    // 0..1 nebula strength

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
    vec2 world = cam + offset;

    vec3 col = mix(vec3(0.085, 0.035, 0.17), vec3(0.018, 0.018, 0.06), tc.y);
    col += vec3(0.05, 0.02, 0.09) * (1.0 - length(tc - vec2(0.5, 0.35)) * 1.4);

    // nebula with parallax (moves slower than the world)
    vec2 np = nebula + offset * 0.0021 + vec2(time * 0.012, time * 0.007);
    float n = noise(np) * 0.62 + noise(np * 2.03 + 7.1) * 0.38;
    n = smoothstep(0.42, 0.95, n) * detail;
    vec3 tint = mix(vec3(0.42, 0.08, 0.50), vec3(0.04, 0.30, 0.50), noise(np * 0.45 + 13.0));
    col += tint * n * 0.32;

    float minor = gridLine(world, 64.0, 1.1);
    float major = gridLine(world, 256.0, 1.6);
    float grid = minor * 0.055 + major * 0.09;

    if (pulse.z >= 0.0) {
        float r = pulse.z * 950.0;
        float d = abs(length(offset - pulse.xy) - r);
        float ring = exp(-d * 0.018) * max(0.0, 1.0 - pulse.z / 1.3);
        grid += ring * (minor + major) * 0.9;
        col += vec3(1.0, 0.8, 0.35) * ring * 0.07;
    }
    col += vec3(0.35, 0.48, 1.0) * grid;

    vec2 v = tc - 0.5;
    col *= 1.0 - dot(v, v) * 0.55;
    return vec4(col, 1.0);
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
    float ca = (0.0025 * crt + chroma) * r2 * 4.0;
    vec3 c;
    c.r = Texel(tex, tc + p * ca).r;
    c.g = Texel(tex, tc).g;
    c.b = Texel(tex, tc - p * ca).b;

    c += Texel(bloom, tc).rgb * bloomStrength;

    float y = tc.y * res.y;
    float scan = 0.5 + 0.5 * cos(6.2831853 * y / lineSpacing);
    c *= 1.0 - crt * 0.16 * scan;

    float g = hash(floor(tc * res) + floor(time * 24.0) * vec2(17.0, 13.0));
    c += (g - 0.5) * 0.055 * crt;

    c *= 1.0 - r2 * (0.25 + 0.45 * crt);
    c += flash.rgb * flash.a;
    return vec4(c, 1.0);
}
]]

return S
