--!strict
-- The world side of a quest: spawns the enemies (and the rescue captive) for one player's quest at a tagged site,
-- counts the player's kills, and cleans everything up when the quest ends, is abandoned, or the player leaves.
-- It only reports progress through the callback; the Quests system owns the saved numbers.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Quests.Quests)
local Deps = require(script.Parent.Deps)

type Run = {
	models: { [Model]: boolean },
	stopped: boolean,
	onKill: (Model) -> (),
	stop: () -> (),
}

local Encounters = {}

local SITE_TAG = { Bounty = "BountySpawn", Survival = "SurvivalArena", Rescue = "RescueSite" }
local RING_RADIUS = 8
local WAVE_CHECK = 1

local runs: { [Player]: { [string]: Run } } = {}
local gone: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any -- players who left: no new runs for them

local function pickSite(questType: string): BasePart?
	local sites = {}
	for _, instance in CollectionService:GetTagged(SITE_TAG[questType]) do
		if instance:IsA("BasePart") then
			table.insert(sites, instance)
		end
	end
	return if #sites > 0 then sites[math.random(#sites)] else nil
end

-- Spawns one quest enemy on a ring around the site. Nil when Enemies is at its cap or the run already ended.
local function spawnAt(
	run: Run,
	player: Player,
	quest: Quests.Quest,
	site: BasePart,
	index: number,
	count: number
): Model?
	local angle = index / count * math.pi * 2
	local at = site.CFrame + Vector3.new(math.cos(angle) * RING_RADIUS, 0, math.sin(angle) * RING_RADIUS)
	local model = Deps.Enemies.spawn(quest.kind, at, {
		respawn = false,
		level = quest.enemyLevel,
		attributes = { QuestId = quest.id, QuestOwner = player.UserId },
	})
	if model == nil then
		return nil
	end
	if run.stopped then
		model:Destroy() -- the quest ended while Enemies.spawn was yielding
		return nil
	end
	run.models[model] = true
	model.Destroying:Once(function()
		run.models[model] = nil
	end)
	return model
end

local function makeCaptive(site: BasePart, onFreed: (Player) -> ()): (Part, ProximityPrompt)
	local captive = Instance.new("Part")
	captive.Name = "Captive"
	captive.Size = Vector3.new(2, 5, 2)
	captive.Color = Color3.fromRGB(190, 160, 110)
	captive.Anchored = true
	captive.CanCollide = false
	captive.Position = site.Position + Vector3.new(0, 3, 0)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Free"
	prompt.ObjectText = "Captive"
	prompt.HoldDuration = 1
	prompt.MaxActivationDistance = 10
	prompt.Enabled = false -- opens when the guards are down
	prompt.Triggered:Connect(onFreed)
	prompt.Parent = captive
	captive.Parent = workspace
	return captive, prompt
end

-- Starts the quest's encounter. `advance(n)` is called for each point of progress. False when nothing could start
-- (no tagged site, Enemies at its cap, or the quest was stopped meanwhile); nothing is left behind then.
function Encounters.begin(player: Player, quest: Quests.Quest, advance: (number) -> ()): boolean
	local site = pickSite(quest.type)
	if site == nil or gone[player] then
		return false
	end
	Encounters.stop(player, quest.id) -- never two runs for one quest: the older one would leak enemies
	local extra: { Instance } = {}
	local run: Run
	run = {
		models = {},
		stopped = false,
		onKill = function()
			advance(1)
		end,
		stop = function()
			run.stopped = true
			for model in run.models do
				model:Destroy()
			end
			for _, instance in extra do
				instance:Destroy()
			end
			if runs[player] and runs[player][quest.id] == run then
				runs[player][quest.id] = nil
			end
		end,
	}
	runs[player] = runs[player] or {}
	runs[player][quest.id] = run

	if quest.type == "Bounty" then
		local model = spawnAt(run, player, quest, site, 0, 1)
		local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
		if model and humanoid then
			model.Name = quest.target or model.Name
			humanoid.DisplayName = quest.target or humanoid.DisplayName
		end
	elseif quest.type == "Survival" then
		local spawned = 0
		local function wave()
			local count = math.min(Quests.WAVE_SIZE, quest.goal - spawned)
			for index = 1, count do
				if spawnAt(run, player, quest, site, index, count) then
					spawned += 1
				end
			end
		end
		wave()
		task.spawn(function()
			while not run.stopped and spawned < quest.goal do
				task.wait(WAVE_CHECK)
				if not run.stopped and next(run.models) == nil then
					wave()
				end
			end
		end)
	else
		local guards = quest.goal - 1
		local guardsDown = 0
		local captive, prompt = makeCaptive(site, function(freedBy: Player)
			if freedBy == player and not run.stopped and guardsDown >= guards then
				run.stop() -- one reward per quest: the captive is gone before progress is counted
				advance(1)
			end
		end)
		table.insert(extra, captive)
		run.onKill = function()
			guardsDown += 1
			advance(1)
			if guardsDown >= guards then
				prompt.Enabled = true
			end
		end
		for index = 1, guards do
			spawnAt(run, player, quest, site, index, guards)
		end
	end

	if run.stopped or gone[player] or next(run.models) == nil then
		run.stop()
		return false
	end
	return true
end

function Encounters.isRunning(player: Player, questId: string): boolean
	return runs[player] ~= nil and runs[player][questId] ~= nil
end

function Encounters.stop(player: Player, questId: string)
	local run = runs[player] and runs[player][questId]
	if run then
		run.stop()
	end
end

function Encounters.stopAll(player: Player)
	gone[player] = true
	local mine = runs[player]
	if mine then
		for _, run in mine do
			run.stop() -- removes itself from `mine`; clearing a field while iterating is allowed
		end
	end
	runs[player] = nil
end

function Encounters.start()
	Deps.Enemies.onKilled(function(_kind, model, _credit)
		local ownerId, questId = model:GetAttribute("QuestOwner"), model:GetAttribute("QuestId")
		local owner = if type(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
		-- Counts for the owner whoever landed the last hit: the enemy exists only for them, so there is nothing to farm.
		if owner == nil or type(questId) ~= "string" then
			return
		end
		local run = runs[owner] and runs[owner][questId]
		if run and run.models[model] then
			run.models[model] = nil
			run.onKill(model)
		end
	end)
	Players.PlayerRemoving:Connect(Encounters.stopAll)
end

return Encounters
