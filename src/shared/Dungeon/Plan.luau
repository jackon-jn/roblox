--!strict
-- Pure lookup: the enemies, enemy level and loot luck of a dungeon floor, from Dungeon/Floors.

local Floors = require(script.Parent.Floors)

export type FloorPlan = { enemies: { { kind: string, count: number } }, level: number, luck: number }

local Plan = {}

function Plan.forFloor(floor: number): FloorPlan
	local found = Floors.ranges[1]
	for _, range in Floors.ranges do
		if floor >= range.first then
			found = range
		end
	end
	local into = math.max(floor - found.first, 0)
	return {
		enemies = found.enemies,
		level = found.level + into * found.levelPerFloor,
		luck = found.luck + into * found.luckPerFloor,
	}
end

return Plan
