--!strict
-- The bandit raid event: every Quests.RAID.interval seconds a group of bandits attacks a random RaidPoint village,
-- and any still alive after RAID.lifetime seconds are removed. XP and loot for kills come from the normal kill path.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Quests = require(ReplicatedStorage.Shared.Quests.Quests)
local Deps = require(script.Parent.Deps)

local Raid = {}

local RING_RADIUS = 10

local function raiders(): { Model }
	local alive = {}
	for _, model in CollectionService:GetTagged("Enemy") do
		if model:IsA("Model") and model:GetAttribute("Raid") == true then
			table.insert(alive, model)
		end
	end
	return alive
end

-- Spawns one raid at a random RaidPoint. False when there is no point, a raid is still on, or nothing spawned.
function Raid.run(): boolean
	local config = Quests.RAID
	local points = {}
	for _, instance in CollectionService:GetTagged("RaidPoint") do
		if instance:IsA("BasePart") then
			table.insert(points, instance)
		end
	end
	if #points == 0 or #raiders() > 0 then
		return false
	end
	local point = points[math.random(#points)]
	local spawned: { Model } = {}
	for index = 1, config.size do
		local angle = index / config.size * math.pi * 2
		local at = point.CFrame + Vector3.new(math.cos(angle) * RING_RADIUS, 0, math.sin(angle) * RING_RADIUS)
		local model =
			Deps.Enemies.spawn("Bandit", at, { respawn = false, level = config.level, attributes = { Raid = true } })
		if model then
			table.insert(spawned, model)
		end
	end
	task.delay(config.lifetime, function()
		for _, model in spawned do
			model:Destroy() -- no-op for models already gone
		end
	end)
	return #spawned > 0
end

function Raid.start()
	task.spawn(function()
		while true do
			task.wait(Quests.RAID.interval)
			Raid.run()
		end
	end)
end

return Raid
