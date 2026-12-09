--!strict
-- XP, level, gold and skill points. The server owns every number: values live in the player's saved `Progression`
-- table and are mirrored to player attributes (Level, Xp, Gold, SkillPoints) for the client to read. Kills give XP and
-- gold through Enemies.onKilled, split by each player's damage credit. Nothing here is callable by a client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Enemies = require(script.Parent.Enemies)
local Levels = require(ReplicatedStorage.Shared.Progression.Levels)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)
local Rewards = require(ReplicatedStorage.Shared.Progression.Rewards)

local Progression = {}

local GOLD_CAP = 1e9
local levelUpCallbacks: { (player: Player) -> () } = {}

local function data(player: Player)
	local saved = PlayerData.get(player)
	return if saved then saved.Progression else nil
end

local function publish(player: Player)
	local progression = data(player)
	if progression then
		player:SetAttribute("Level", progression.Level)
		player:SetAttribute("Xp", progression.Xp)
		player:SetAttribute("Gold", progression.Gold)
		player:SetAttribute("SkillPoints", progression.SkillPoints)
	end
end

local function fireLevelChanged(player: Player)
	for _, callback in levelUpCallbacks do
		task.spawn(callback, player)
	end
end

-- A whole number of at least 1, or nil: every amount a caller passes is checked here.
local function wholeAmount(amount: number): number?
	if type(amount) ~= "number" or amount ~= amount or amount < 1 or amount == math.huge then
		return nil
	end
	return math.floor(amount)
end

function Progression.level(player: Player): number
	local progression = data(player)
	return if progression then progression.Level else 1
end

--[[
	Adds XP and levels up as needed (skill points per level). Returns how many levels were gained.
	At MAX_LEVEL XP stops counting.
]]
function Progression.addXp(player: Player, amount: number, _source: string): number
	local progression = data(player)
	local whole = wholeAmount(amount)
	if progression == nil or whole == nil then
		return 0
	end
	local gained = 0
	if progression.Level < Levels.MAX_LEVEL then
		progression.Xp += whole
		while progression.Level < Levels.MAX_LEVEL and progression.Xp >= Levels.xpToNext[progression.Level] do
			progression.Xp -= Levels.xpToNext[progression.Level]
			progression.Level += 1
			progression.SkillPoints += Levels.skillPointsPerLevel
			gained += 1
		end
		if progression.Level >= Levels.MAX_LEVEL then
			progression.Xp = 0
		end
	end
	publish(player)
	if gained > 0 then
		fireLevelChanged(player)
	end
	return gained
end

function Progression.addGold(player: Player, amount: number, _source: string)
	local progression = data(player)
	local whole = wholeAmount(amount)
	if progression == nil or whole == nil then
		return
	end
	progression.Gold = math.min(GOLD_CAP, progression.Gold + whole)
	publish(player)
end

--[[
	Takes gold, or takes nothing and returns false when the player is short. Gold never goes negative.
]]
function Progression.spendGold(player: Player, amount: number, _reason: string): boolean
	local progression = data(player)
	local whole = wholeAmount(amount)
	if progression == nil or whole == nil or progression.Gold < whole then
		return false
	end
	progression.Gold -= whole
	publish(player)
	return true
end

function Progression.spendSkillPoint(player: Player): boolean
	local progression = data(player)
	if progression == nil or progression.SkillPoints < 1 then
		return false
	end
	progression.SkillPoints -= 1
	publish(player)
	return true
end

--[[
	Gives XP and gold together and shows the reward popup (`items` is only shown; whoever grants them adds them).
]]
function Progression.grant(player: Player, xp: number, gold: number, source: string, items: { [string]: number }?)
	local levels = Progression.addXp(player, xp, source)
	Progression.addGold(player, gold, source)
	Net.fire("Progression.Reward", player, {
		xp = math.max(0, math.floor(xp)),
		gold = math.max(0, math.floor(gold)),
		items = items,
		levelUp = if levels > 0 then Progression.level(player) else nil,
	})
end

-- Calls `callback(player)` after the level changes (Stats subscribes; Progression never requires Stats).
function Progression.onLevelChanged(callback: (player: Player) -> ())
	table.insert(levelUpCallbacks, callback)
end

local FADE_PER_LEVEL = 0.25 -- share of a reward lost per level above its `fadeAbove`

-- Co-op: Party sets this; it returns the kill-reward multiplier (at least 1) for a player. None set means 1.
local rewardMultiplier: ((player: Player, position: Vector3) -> number)? = nil

function Progression.setRewardMultiplier(multiplier: (player: Player, position: Vector3) -> number)
	rewardMultiplier = multiplier
end

local function onKilled(kind: string, model: Model, credit: { [Player]: number })
	local reward = Rewards[kind]
	if reward == nil then
		return
	end
	-- Dungeon enemies (RunId) pay their gold into the run bag, not to the player.
	local gold = if model:GetAttribute("RunId") ~= nil then 0 else math.random(reward.gold.min, reward.gold.max)
	for player, share in credit do
		if player.Parent == Players and type(share) == "number" and share > 0 then
			local fraction = math.min(share, 1)
			if reward.fadeAbove then
				fraction *= math.clamp(1 - FADE_PER_LEVEL * (Progression.level(player) - reward.fadeAbove), 0, 1)
			end
			if rewardMultiplier then
				fraction *= math.max(1, rewardMultiplier(player, model:GetPivot().Position))
			end
			local xpGain, goldGain = math.floor(reward.xp * fraction), math.floor(gold * fraction)
			if xpGain > 0 or goldGain > 0 then
				Progression.grant(player, xpGain, goldGain, `kill:{kind}`)
			end
		end
	end
end

function Progression.start()
	Net.declare("Progression.Reward")
	local function onPlayer(player: Player)
		if PlayerData.whenLoaded(player) then
			publish(player)
			fireLevelChanged(player) -- a saved level-10 player gets level-10 stats from the first build
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Enemies.onKilled(onKilled)
end

return Progression
