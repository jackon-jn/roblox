--!strict
-- The three volume settings (master, music, effects), each 0-1. The server saves them (Audio.SetVolumes) and
-- publishes them as the player attributes MasterVolume, MusicVolume and EffectsVolume, which load() reads.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local Settings = {}

export type Values = { master: number, music: number, sfx: number }

local ATTRIBUTE = { master = "MasterVolume", music = "MusicVolume", sfx = "EffectsVolume" }

local values: Values = { master = 1, music = 1, sfx = 1 }
local event = Instance.new("BindableEvent")
Settings.changed = event.Event

function Settings.get(): Values
	return values
end

function Settings.set(name: "master" | "music" | "sfx", value: number)
	values[name] = math.clamp(value, 0, 1)
	event:Fire()
end

-- Called when a slider is released, not on every drag frame.
function Settings.save()
	Net.fireServer("Audio.SetVolumes", values.master, values.music, values.sfx)
end

-- Takes the saved values as the server publishes them (they arrive after the profile loads).
function Settings.load()
	local player = Players.LocalPlayer
	for name, attribute in ATTRIBUTE do
		local function read()
			local saved = player:GetAttribute(attribute)
			if type(saved) == "number" then
				values[name] = saved
				event:Fire()
			end
		end
		player:GetAttributeChangedSignal(attribute):Connect(read)
		read()
	end
end

return Settings
