-- Triangle batcher: collects colored triangles into one streamed Mesh and draws them
-- with a single draw call. Used for the faceted solid shapes (hundreds of enemies,
-- each made of several shaded facets) so the CPU cost stays low on mobile.
-- Vertex data is written through FFI into a ByteData when available, else through
-- reused Lua tables (headless tests).
local lg = love.graphics

local Batch = {}

local FORMAT = { { "VertexPosition", "float", 2 }, { "VertexColor", "byte", 4 } }
local STRIDE = 12

local ffiOk, ffi = pcall(require, "ffi")
local cap, n = 0, 0
local mesh, data, ptr
local tverts -- table fallback
local floor = math.floor

if ffiOk then
    pcall(ffi.cdef, "typedef struct { float x, y; uint8_t r, g, b, a; } batch_vertex;")
end

local function alloc(size)
    cap = size
    mesh = lg.newMesh(FORMAT, cap, "triangles", "stream")
    ptr, data, tverts = nil, nil, nil
    if ffiOk and love.data and love.data.newByteData then
        local ok, d = pcall(love.data.newByteData, cap * STRIDE)
        if ok and d and d.getFFIPointer then
            data = d
            ptr = ffi.cast("batch_vertex*", d:getFFIPointer())
        end
    end
    if not ptr then
        tverts = {}
        for i = 1, cap do tverts[i] = { 0, 0, 1, 1, 1, 1 } end
    end
end

local function byte(v)
    if v <= 0 then return 0 elseif v >= 1 then return 255 end
    return floor(v * 255 + 0.5)
end

local function grow()
    -- keep what was written so far, then reallocate twice as large
    local old = {}
    for i = 0, n - 1 do
        if ptr then
            local v = ptr[i]
            old[i + 1] = { v.x, v.y, v.r / 255, v.g / 255, v.b / 255, v.a / 255 }
        else
            local v = tverts[i + 1]
            old[i + 1] = { v[1], v[2], v[3], v[4], v[5], v[6] }
        end
    end
    alloc(cap * 2)
    local keep = n
    n = 0
    for i = 1, keep do
        local v = old[i]
        Batch.vertex(v[1], v[2], v[3], v[4], v[5], v[6])
    end
end

function Batch.vertex(x, y, r, g, b, a)
    if n >= cap then grow() end
    if ptr then
        local v = ptr[n]
        v.x, v.y = x, y
        v.r, v.g, v.b, v.a = byte(r), byte(g), byte(b), byte(a)
    else
        local v = tverts[n + 1]
        v[1], v[2], v[3], v[4], v[5], v[6] = x, y, r, g, b, a
    end
    n = n + 1
end
local vertex = Batch.vertex

-- one flat-colored triangle
function Batch.tri(x1, y1, x2, y2, x3, y3, r, g, b, a)
    vertex(x1, y1, r, g, b, a)
    vertex(x2, y2, r, g, b, a)
    vertex(x3, y3, r, g, b, a)
end

-- a quad as two triangles (corners in order)
function Batch.quad(x1, y1, x2, y2, x3, y3, x4, y4, r, g, b, a)
    vertex(x1, y1, r, g, b, a); vertex(x2, y2, r, g, b, a); vertex(x3, y3, r, g, b, a)
    vertex(x1, y1, r, g, b, a); vertex(x3, y3, r, g, b, a); vertex(x4, y4, r, g, b, a)
end

-- filled ellipse (triangle fan), e.g. soft ground shadows
function Batch.ellipse(x, y, rx, ry, segs, r, g, b, a)
    local cos, sin = math.cos, math.sin
    local step = math.pi * 2 / segs
    local px, py = x + rx, y
    for i = 1, segs do
        local nx, ny = x + cos(i * step) * rx, y + sin(i * step) * ry
        vertex(x, y, r, g, b, a); vertex(px, py, r, g, b, a); vertex(nx, ny, r, g, b, a)
        px, py = nx, ny
    end
end

function Batch.count() return n end

-- Draws everything collected since the last flush with the current blend mode and
-- transform, then starts over.
function Batch.flush()
    if n == 0 then return end
    if ptr then
        mesh:setVertices(data, 1, n)
    else
        mesh:setVertices(tverts, 1, n)
    end
    mesh:setDrawRange(1, n)
    lg.setColor(1, 1, 1, 1)
    lg.draw(mesh)
    n = 0
end

function Batch.init(size)
    if not mesh then alloc(size or 8192) end
end

return Batch
