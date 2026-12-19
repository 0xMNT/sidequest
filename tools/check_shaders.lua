-- Compiles every shader in src/shaders.lua with glslangValidator, wrapped in a
-- header that mimics LÖVE 11 (GLSL ES 1.00 for mobile and GLSL 1.20 for desktop).
-- Usage (from the project root): luajit tools/check_shaders.lua
package.path = "./?.lua;" .. package.path
local S = require("src.shaders")

local headers = {
    es = [[
#version 100
precision highp float;
#define Image sampler2D
#define extern uniform
#define Texel texture2D
uniform sampler2D MainTex;
varying vec4 VaryingTexCoord;
varying vec4 VaryingColor;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc);
void main() { gl_FragColor = effect(VaryingColor, MainTex, VaryingTexCoord.st, gl_FragCoord.xy); }
]],
    desktop = [[
#version 120
#define Image sampler2D
#define extern uniform
#define Texel texture2D
uniform sampler2D MainTex;
varying vec4 VaryingTexCoord;
varying vec4 VaryingColor;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc);
void main() { gl_FragColor = effect(VaryingColor, MainTex, VaryingTexCoord.st, gl_FragCoord.xy); }
]],
}

local tmp = os.tmpname() .. ".frag"
local failed = false
local names = {}
for name in pairs(S) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
    for target, header in pairs(headers) do
        local f = assert(io.open(tmp, "w"))
        f:write(header, "\n#line 1\n", S[name])
        f:close()
        local p = io.popen("glslangValidator " .. tmp .. " 2>&1")
        local out = p:read("*a")
        local ok = p:close()
        if out:find("ERROR") or not ok then
            failed = true
            print(("FAIL %-10s %-7s\n%s"):format(name, target, out))
        else
            print(("ok   %-10s %s"):format(name, target))
        end
    end
end
os.remove(tmp)
os.exit(failed and 1 or 0)
