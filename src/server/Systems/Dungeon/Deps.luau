--!strict
-- What Dungeon needs from other systems (MVP-SPEC "Server functions between systems"). Enemies, Progression and
-- PlayerData are real. Inventory is stubbed until #69 merges: delete the stub branches below then and call
-- Inventory directly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Enemies = require(script.Parent.Parent.Enemies)
local PlayerData = require(script.Parent.Parent.PlayerData)
local Progression = require(script.Parent.Parent.Progression)
local Rewards = require(ReplicatedStorage.Shared.Progression.Rewards)

local Deps = {}

local Inventory: any = nil
do
	local found = script.Parent.Parent:FindFirstChild("Inventory")
	if found then
		Inventory = (require :: any)(found)
	end
end

function Deps.goldFor(kind: string): number
	local entry = Rewards[kind]
	return if entry then math.random(entry.gold.min, entry.gold.max) else 0
end

function Deps.addGold(player: Player, amount: number)
	Progression.addGold(player, amount, "Dungeon")
end

function Deps.addItem(player: Player, itemId: string, count: number)
	if Inventory then
		Inventory.add(player, itemId, count)
	else
		-- stub: until #69 merges
		local key = `StubItem_{itemId}`
		local current = player:GetAttribute(key)
		player:SetAttribute(key, (if type(current) == "number" then current else 0) + count)
	end
end

function Deps.rollLoot(kind: string, luck: number): { [string]: number }
	if Inventory then
		return Inventory.rollLoot(kind, luck)
	end
	-- stub: until #69 merges
	return if math.random() < 0.3 + luck then { StubOre = 1 } else {}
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
