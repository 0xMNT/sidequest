-- Persistent player settings (save directory, plain key=value lines).
local Settings = {}

local FILE = "settings.txt"

local function clamp01(v)
    return math.max(0, math.min(1, v))
end

function Settings.load(defaults)
    local s = {}
    for k, v in pairs(defaults) do s[k] = v end
    if not (love.filesystem and love.filesystem.getInfo and love.filesystem.getInfo(FILE)) then return s end
    for line in love.filesystem.lines(FILE) do
        local k, v = line:match("^(%w+)=(.-)%s*$")
        if k and s[k] ~= nil then
            if type(s[k]) == "boolean" then
                s[k] = v == "true"
            else
                local n = tonumber(v)
                if n then s[k] = clamp01(n) end
            end
        end
    end
    return s
end

function Settings.save(s)
    local keys = {}
    for k in pairs(s) do keys[#keys + 1] = k end
    table.sort(keys)
    local lines = {}
    for _, k in ipairs(keys) do lines[#lines + 1] = k .. "=" .. tostring(s[k]) end
    return love.filesystem.write(FILE, table.concat(lines, "\n") .. "\n")
end

return Settings
