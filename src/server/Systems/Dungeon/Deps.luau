--!strict
-- What Dungeon needs from other systems (MVP-SPEC "Server functions between systems").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Enemies = require(script.Parent.Parent.Enemies)
local Inventory = require(script.Parent.Parent.Inventory)
local PlayerData = require(script.Parent.Parent.PlayerData)
local Progression = require(script.Parent.Parent.Progression)
local Rewards = require(ReplicatedStorage.Shared.Progression.Rewards)

local Deps = {}

function Deps.goldFor(kind: string): number
	local entry = Rewards[kind]
	return if entry then math.random(entry.gold.min, entry.gold.max) else 0
end

function Deps.addGold(player: Player, amount: number)
	Progression.addGold(player, amount, "Dungeon")
end

function Deps.addItem(player: Player, itemId: string, count: number)
	Inventory.add(player, itemId, count)
end

function Deps.rollLoot(kind: string, luck: number): { [string]: number }
	return Inventory.rollLoot(kind, luck)
end

function Deps.saved(player: Player): { BestFloor: number }?
	local data = PlayerData.get(player)
	return if data then data.Dungeon else nil
end

function Deps.onKilled(callback: (kind: string, model: Model, credit: { [Player]: number }) -> ())
	Enemies.onKilled(callback)
end

function Deps.spawn(kind: string, at: CFrame, level: number, runId: string): Model?
	return Enemies.spawn(kind, at, { respawn = false, level = level, attributes = { RunId = runId } })
end

return Deps
