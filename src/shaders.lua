-- GLSL sources (LÖVE shader dialect, GLSL ES 1.00 compatible for mobile).
-- Validate with: luajit tools/check_shaders.lua
local S = {}

-- The paper floor in one pass, drawn as a unit quad scaled to the screen.
S.background = [[
// Printed paper floor: warm paper with fine grain, a dotted grid and a few small
// geometric floor marks. Everything is anchored in world space (scrolls with the
// camera); nothing changes color or shape because of movement.
extern vec2 cam;        // world position at the screen center incl. shake, modulo 1024
extern vec2 view;       // screen size in pixels
extern float scale;     // pixels per world unit
extern vec3 paper;
extern vec3 grid;
extern vec3 ink;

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

// coverage of a dot of radius r (pixels) at the nearest point of a lattice
float dots(vec2 world, float cell, float r) {
    vec2 d = (fract(world / cell + 0.5) - 0.5) * cell * scale;
    return 1.0 - smoothstep(r - 0.7, r + 0.7, length(d));
}

// floor marks: one in some 256-unit cells (period divides the 1024 wrap)
float marks(vec2 world) {
    vec2 cell = floor(world / 256.0);
    float h = hash(cell + 17.0);
    if (h > 0.42) return 0.0;
    vec2 center = (cell + 0.25 + 0.5 * vec2(hash(cell + 3.1), hash(cell + 8.7))) * 256.0;
    vec2 p = (world - center) * scale;      // pixels
    float size = 9.0 * scale;
    float w = 1.6 * max(scale, 0.75);
    float kind = floor(h / 0.42 * 4.0);
    float d;
    if (kind < 1.0) {            // plus
        vec2 a = abs(p);
        d = min(max(a.x - size, a.y - w * 0.5), max(a.y - size, a.x - w * 0.5));
        return 1.0 - smoothstep(-0.6, 0.6, d);
    } else if (kind < 2.0) {     // ring
        d = abs(length(p) - size * 0.8) - w * 0.5;
    } else if (kind < 3.0) {     // triangle outline
        vec2 q = vec2(abs(p.x), p.y + size * 0.25);
        float tri = max(q.x * 0.866 + q.y * 0.5, -q.y) - size * 0.5;
        d = abs(tri) - w * 0.5;
    } else {                     // two short bars
        vec2 a = abs(p);
        d = max(abs(a.x - size * 0.45) - w * 0.5, a.y - size * 0.7);
    }
    return 1.0 - smoothstep(-0.6, 0.6, d);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 px = tc * view;
    vec2 offset = (px - view * 0.5) / scale;
    vec2 world = cam + offset;

    vec3 col = paper;
    // paper: fiber clouds and fine grain, both fixed to the floor
    float fiber = noise(world * 0.012) * 0.6 + noise(world * 0.05 + 4.0) * 0.4;
    col *= 0.975 + 0.03 * fiber;
    col *= 0.985 + 0.03 * hash(floor(world * scale * 0.9));

    float minor = dots(world, 32.0, 1.15 * max(scale, 0.8));
    float major = dots(world, 128.0, 2.1 * max(scale, 0.8));
    col = mix(col, grid, minor * 0.85);
    col = mix(col, mix(grid, ink, 0.22), major);
    col = mix(col, grid, marks(world) * 0.9);

    // very soft print vignette
    vec2 v = tc - 0.5;
    col *= 1.0 - dot(v, v) * 0.12;
    return vec4(col, color.a);
}
]]

-- Main menu backdrop: domain-warped color flow (violet, blue, teal), faint flowing
-- contour waves, a soft halo behind the central motif, light pulses, vignette and
-- grain. `detail` drops noise octaves and the contour layer on weak hardware.
return S
