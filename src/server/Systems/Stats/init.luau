--!strict
-- Stat bonuses from level growth plus equipped gear, as Combat/Core `Stats` fractions. Affinity adds `Stats.bonuses`
-- to its own stats and rebuilds them on `Stats.onChanged`. Dependencies run one way: Stats requires Progression
-- and Inventory; they never require Stats, they only offer change callbacks that Stats subscribes to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Levels = require(ReplicatedStorage.Shared.Progression.Levels)
local Inventory = require(script.Parent.Inventory)
local Progression = require(script.Parent.Progression)

local Stats = {}

local changedCallbacks: { (player: Player) -> () } = {}

function Stats.bonuses(player: Player): { [string]: number }
	local result: { [string]: number } = {}
	local levelsAboveOne = Progression.level(player) - 1
	for key, fraction in Levels.growth do
		result[key] = fraction * levelsAboveOne
	end
	for key, fraction in Inventory.bonuses(player) do
		result[key] = (result[key] or 0) + fraction
	end
	return result
end

-- Calls `callback(player)` after a level change or an equip change.
function Stats.onChanged(callback: (player: Player) -> ())
	table.insert(changedCallbacks, callback)
end

function Stats.start()
	local function changed(player: Player)
		for _, callback in changedCallbacks do
			task.spawn(callback, player)
		end
	end
	Progression.onLevelChanged(changed)
	Inventory.onEquipChanged(changed)
end

return Stats
