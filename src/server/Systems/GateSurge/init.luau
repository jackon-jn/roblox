--!strict
-- Gate Surge (server only, no remotes): every 40-60 minutes the World Gate surges, three waves and a guardian spill
-- from the rift, and everyone in the ring fights them. A win pays the players who hit something; a loss costs nothing
-- but damages the plaza and cools the forge until players repair it. Clients read attributes on the tagged parts.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Enemies = require(script.Parent.Enemies)
local Inventory = require(script.Parent.Inventory)
local LiveConfig = require(script.Parent.LiveConfig)
local Progression = require(script.Parent.Progression)
local Rules = require(ReplicatedStorage.Shared.GateSurge.Rules)
local Waves = require(ReplicatedStorage.Shared.GateSurge.Waves)

local GateSurge = {}

local DEV_PLACE_IDS = { [90407164298886] = true, [138182319051292] = true, [81973621804992] = true, [0] = true }
local TICK = 0.5
local EDGE_SLACK = 5 -- an enemy this far past the ring is moved back
local CREDIT_SLACK = 10 -- a hit only counts while the hitter is this close to the ring edge
local PROMPT_DISTANCE = 10
local HOLD_SLACK = 2
local SPAWN_RETRY = 5
local SPAWN_GIVE_UP = 60

type Surge = {
	id: number,
	wave: number,
	contribution: { [Player]: number },
	alive: { [Model]: CFrame }, -- spawned enemies and where each came from
	retryAt: number?, -- the current wave spawned nothing: try again at this time
	giveUpAt: number?,
}

local gate: BasePart? = nil
local surge: Surge? = nil
local surgeCount = 0
local nextAt = 0
local damageUntil = 0
local repairLeft: { [BasePart]: number } = {}
local holders: { [ProximityPrompt]: { [Player]: boolean } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function gap(first: boolean?): number
	local low, high = Waves.intervalMin, Waves.intervalMax
	if first then
		low, high = Waves.firstMin, Waves.firstMax
	end
	return (low + math.random() * (high - low)) * LiveConfig.number("GateSurge.intervalMult")
end

local function setState(state: string, wave: number, endsAt: number)
	if gate then
		gate:SetAttribute("SurgeState", state)
		gate:SetAttribute("SurgeWave", wave)
		gate:SetAttribute("SurgeEndsAt", endsAt)
	end
end

local function radius(): number
	return if gate then (gate:GetAttribute("Radius") :: number?) or 36 else 36
end

local function planarDistance(a: Vector3, b: Vector3): number
	return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function playersInRing(slack: number): { Player }
	local found = {}
	if gate == nil then
		return found
	end
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and planarDistance(root.Position, gate.Position) <= radius() + slack then
			table.insert(found, player)
		end
	end
	return found
end

local function setDamaged(damaged: boolean)
	for _, part in CollectionService:GetTagged("PlazaDamage") do
		part:SetAttribute("Damaged", damaged)
	end
	if gate then
		gate:SetAttribute("ForgeCold", damaged)
	end
	for _, point in CollectionService:GetTagged("RepairPoint") do
		if point:IsA("BasePart") then
			repairLeft[point] = if damaged then Waves.repairNeeded else 0
			point:SetAttribute("RepairLeft", repairLeft[point])
			local prompt = point:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = damaged
			end
		end
	end
	if damaged then
		damageUntil = now() + Waves.damageLasts
	end
end

local function clearEnemies(current: Surge)
	for model in current.alive do
		model:Destroy()
	end
	table.clear(current.alive)
end

local function finish(won: boolean)
	local current = surge
	if current == nil then
		return
	end
	surge = nil
	clearEnemies(current)
	nextAt = now() + gap()
	if won then
		setDamaged(false)
		setState("idle", 0, 0)
		local material = Waves.material
		local rewardMult = LiveConfig.number("GateSurge.rewardMult")
		for player, pay in Rules.payouts(current.contribution) do
			if player.Parent == Players then
				pay = { xp = math.floor(pay.xp * rewardMult), gold = math.floor(pay.gold * rewardMult) }
				local items: { [string]: number }? = nil
				if math.random() < material.chance then
					items = { [material.item] = math.random(material.min, material.max) }
				end
				Progression.grant(player, pay.xp, pay.gold, "GateSurge", items)
				if items then
					for id, amount in items do
						Inventory.add(player, id, amount)
					end
				end
			end
		end
	else
		setDamaged(true)
		setState("failed", 0, 0)
	end
end

local function spawnWave(current: Surge)
	local spawns = CollectionService:GetTagged("RiftSpawn")
	local wave = Waves.waves[current.wave]
	if gate == nil or wave == nil or #spawns == 0 then
		return
	end
	local ring = playersInRing(0)
	local inRing = #ring
	local total = 0
	for _, player in ring do
		total += Progression.level(player)
	end
	local level = if inRing > 0 then math.max(1, math.floor(total / inRing + 0.5)) else wave.level
	local mult = Rules.healthMult(wave, inRing)
	for index = 1, Rules.count(wave, inRing, LiveConfig.number("GateSurge.enemyCountMult")) do
		local marker = spawns[(index - 1) % #spawns + 1] :: BasePart
		local at = marker.CFrame
		local model =
			Enemies.spawn(wave.kind, at, { respawn = false, level = level, attributes = { SurgeId = current.id } })
		if model then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.MaxHealth *= mult
				humanoid.Health = humanoid.MaxHealth
			end
			current.alive[model] = at
		end
	end
end

-- Starts the next wave. A wave that cannot spawn (the global enemy cap is full) is retried every SPAWN_RETRY seconds
-- for up to SPAWN_GIVE_UP seconds, then the surge fails with no pay; it never counts as won.
local function nextWave(current: Surge)
	local clock = now()
	if current.retryAt then
		if clock < current.retryAt then
			return
		end
	else
		current.wave += 1
		if current.wave > #Waves.waves then
			finish(true)
			return
		end
		current.giveUpAt = clock + SPAWN_GIVE_UP
	end
	setState("active", current.wave, (gate and gate:GetAttribute("SurgeEndsAt") :: number) or 0)
	spawnWave(current)
	if next(current.alive) ~= nil then
		current.retryAt = nil
	elseif clock >= (current.giveUpAt or 0) then
		finish(false)
	else
		current.retryAt = clock + SPAWN_RETRY
	end
end

local function begin()
	if gate == nil or #CollectionService:GetTagged("RiftSpawn") == 0 or not LiveConfig.flag("GateSurge.enabled") then
		nextAt = now() + 60
		return
	end
	surgeCount += 1
	surge = { id = surgeCount, wave = 0, contribution = {}, alive = {} }
	setState("warning", 0, now() + Waves.warning)
end

local function onKilled(_kind: string, model: Model, credit: { [Player]: number })
	local current = surge
	if current == nil or model:GetAttribute("SurgeId") ~= current.id then
		return
	end
	current.alive[model] = nil
	local edge = gate
	for player, share in credit do
		local root = rootOf(player)
		if edge and root and planarDistance(root.Position, edge.Position) <= radius() + CREDIT_SLACK then
			current.contribution[player] = (current.contribution[player] or 0) + share
		end
	end
end

local function updateRepair()
	for point, left in repairLeft do
		local prompt = point:FindFirstChildOfClass("ProximityPrompt")
		local active = prompt and holders[prompt]
		if left > 0 and active then
			for player in active do
				local root = rootOf(player)
				if root and (root.Position - point.Position).Magnitude <= PROMPT_DISTANCE + HOLD_SLACK then
					left = math.max(0, left - TICK)
				else
					active[player] = nil
				end
			end
			repairLeft[point] = left
			point:SetAttribute("RepairLeft", left)
		end
	end
end

local function repairDone(): boolean
	local any = false
	for _, left in repairLeft do
		any = true
		if left > 0 then
			return false
		end
	end
	return any
end

local function tick()
	local edge = gate
	if edge == nil then
		return
	end
	local state = edge:GetAttribute("SurgeState")
	local clock = now()
	local damaged = edge:GetAttribute("ForgeCold") == true
	if damaged then
		updateRepair()
		if repairDone() or clock >= damageUntil then
			setDamaged(false)
			if state == "failed" then
				setState("idle", 0, 0)
			end
		end
	end
	local current = surge
	if current == nil then
		local triggered = DEV_PLACE_IDS[game.PlaceId] == true and edge:GetAttribute("SurgeTrigger") == true
		if triggered then
			edge:SetAttribute("SurgeTrigger", nil)
		end
		if (triggered or clock >= nextAt) and #Players:GetPlayers() > 0 then
			begin()
		end
	elseif state == "warning" then
		if clock >= (edge:GetAttribute("SurgeEndsAt") :: number) then
			edge:SetAttribute("SurgeEndsAt", clock + Waves.active)
			nextWave(current)
		end
	elseif state == "active" then
		for model, at in current.alive do
			local part = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if model.Parent == nil then
				current.alive[model] = nil -- removed without dying (void, another script): the wave must still advance
			elseif part and planarDistance(part.Position, edge.Position) > radius() + EDGE_SLACK then
				model:PivotTo(at)
			end
		end
		if clock >= (edge:GetAttribute("SurgeEndsAt") :: number) then
			finish(false)
		elseif next(current.alive) == nil then
			nextWave(current)
		end
	end
end

local function watchPrompt(point: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Repair"
	prompt.ObjectText = "Gate damage"
	prompt.HoldDuration = 3600 -- never triggers: the server sums the hold time itself
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.Enabled = false
	prompt.Parent = point
	holders[prompt] = {}
	prompt.PromptButtonHoldBegan:Connect(function(player)
		local root = rootOf(player)
		if root and (root.Position - point.Position).Magnitude <= PROMPT_DISTANCE + HOLD_SLACK then
			holders[prompt][player] = true
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		holders[prompt][player] = nil
	end)
end

function GateSurge.isForgeCold(): boolean
	return gate ~= nil and gate:GetAttribute("ForgeCold") == true
end

function GateSurge.start()
	gate = CollectionService:GetTagged("WorldGate")[1] :: BasePart?
	if gate == nil then
		CollectionService:GetInstanceAddedSignal("WorldGate"):Once(function()
			GateSurge.start()
		end)
		return
	end
	setState("idle", 0, 0)
	setDamaged(false)
	for _, point in CollectionService:GetTagged("RepairPoint") do
		if point:IsA("BasePart") then
			watchPrompt(point)
		end
	end
	nextAt = now() + gap(true)
	Enemies.onKilled(onKilled)
	Players.PlayerRemoving:Connect(function(player)
		for _, list in holders do
			list[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return GateSurge
