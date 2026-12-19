-- Background thread: renders all music stems so loading never blocks the game.
-- Sends pairs on the channel: "track:stem" followed by its SoundData; "done" at the end.
require("love.filesystem") -- enables require() of game files inside the thread
require("love.sound")

local Synth = require("src.audio.synth")
local Music = require("src.audio.music")

local sampleRate = ...
local channel = love.thread.getChannel("audio_music")

for _, job in ipairs(Music.jobs()) do
    local buf, n = Music.renderStem(job.track, job.stem, sampleRate)
    channel:push(job.track .. ":" .. job.stem)
    channel:push(Synth.toSoundData(buf, n, sampleRate))
end
channel:push("done")
