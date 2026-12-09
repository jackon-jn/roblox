--!strict
-- Loads and saves each player's profile with ProfileStore (session-locked, autosaved, saved on leave and shutdown).
-- One top-level key per system; only that system writes its key. Dev places, local files and any Studio session
-- use their own store so they never touch real player data.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)

local DEV_PLACE_IDS = { [90407164298886] = true, [138182319051292] = true, [81973621804992] = true, [0] = true }
local IS_SANDBOX = DEV_PLACE_IDS[game.PlaceId] == true or RunService:IsStudio()
local STORE_NAME = if IS_SANDBOX then `PlayerData_Dev_{game.PlaceId}` else "PlayerData"

local TEMPLATE = {
	Avatar = { Body = "", Look = nil :: any, Outfits = {} :: { [string]: boolean } },
	Affinity = { Active = "Unbound" },
	Abilities = { Loadout = { "", "", "", "", "", "", "", "", "", "" } }, -- Frames.SLOTS
	Progression = { Xp = 0, Level = 1, Gold = 0, SkillPoints = 0 },
	Inventory = {
		Items = {} :: { [string]: number },
		Equipped = { Weapon = "", Armor = "", Relic = "" },
		Upgrades = {} :: { [string]: number },
	},
	Quests = { Active = {} :: { [string]: number }, Done = {} :: { [string]: number } },
	Dungeon = { BestFloor = 0 },
	Story = { Chapter = "", Step = 0, Count = 0, Done = {} :: { [string]: number } },
	Audio = { Master = 1, Music = 1, Effects = 1 },
}

export type Data = typeof(TEMPLATE)

local store = ProfileStore.New(STORE_NAME, TEMPLATE)
local profiles: { [Player]: any } = {}
local waiting: { [Player]: { thread } } = {}

local PlayerData = {}

local function resumeWaiting(player: Player)
	local threads = waiting[player]
	waiting[player] = nil
	if threads then
		for _, thread in threads do
			task.spawn(thread)
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		player:Kick("Your data could not be loaded. Please rejoin.")
		resumeWaiting(player)
		return
	end
	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Your data was opened on another server. Please rejoin.")
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		resumeWaiting(player)
		return
	end
	profiles[player] = profile
	resumeWaiting(player)
end

--[[
	The player's live data table, or nil if it is not loaded (yet) or the player left.
]]
function PlayerData.get(player: Player): Data?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

--[[
	Yields until the player's data is loaded and returns it, or nil if the player left first.
]]
function PlayerData.whenLoaded(player: Player): Data?
	if profiles[player] == nil and player.Parent == Players then
		local list = waiting[player] or {}
		waiting[player] = list
		table.insert(list, coroutine.running())
		coroutine.yield()
	end
	return PlayerData.get(player)
end

local leavingHooks: { (Player) -> () } = {}

--[[
	Registers a callback that runs when a player leaves, before their session ends, so it can still write to their data.
]]
function PlayerData.onLeaving(callback: (Player) -> ())
	table.insert(leavingHooks, callback)
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			for _, callback in leavingHooks do
				local ok, err = pcall(callback :: any, player)
				if not ok then
					warn(`[PlayerData] leaving hook failed: {err}`)
				end
			end
		end
		profiles[player] = nil
		resumeWaiting(player)
		if profile then
			profile:EndSession()
		end
	end)
end

return PlayerData
