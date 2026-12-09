--!strict
-- Audio (server half): keeps each player's saved volumes (Master, Music, Effects, 0-1) in their own `Audio` key
-- and mirrors them to the player attributes MasterVolume, MusicVolume and EffectsVolume for the client to read.
-- The client sends Audio.SetVolumes only when a slider is released; the server checks the numbers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)

local Audio = {}

local KEYS = { "Master", "Music", "Effects" }

local function validVolume(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value <= 1
end

local function publish(player: Player, saved: { [string]: number })
	for _, key in KEYS do
		player:SetAttribute(`{key}Volume`, saved[key])
	end
end

local function onPlayerAdded(player: Player)
	local data = PlayerData.whenLoaded(player)
	if data then
		publish(player, data.Audio)
	end
end

function Audio.start()
	Net.on("Audio.SetVolumes", {
		perSecond = 2,
		check = function(_player: Player, master: any, music: any, effects: any, ...: any)
			return validVolume(master) and validVolume(music) and validVolume(effects) and select("#", ...) == 0
		end,
	}, function(player: Player, master: number, music: number, effects: number)
		local data = PlayerData.get(player)
		if data then
			data.Audio.Master, data.Audio.Music, data.Audio.Effects = master, music, effects
			publish(player, data.Audio)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return Audio
