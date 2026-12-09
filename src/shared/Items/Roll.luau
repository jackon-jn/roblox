--!strict
-- The pure loot roll: a drop list, a luck factor and a 0-1 random source in, an item-to-count table out.
-- Reads the drop list and changes nothing, so the same inputs and the same random numbers give the same result.

local Roll = {}

function Roll.roll(
	drops: { { item: string, chance: number, min: number, max: number } },
	luck: number?,
	rand01: () -> number
): { [string]: number }
	local factor = math.max(luck or 1, 0)
	local result: { [string]: number } = {}
	for _, drop in drops do
		if rand01() < math.min(drop.chance * factor, 1) then
			local count = math.min(drop.min + math.floor(rand01() * (drop.max - drop.min + 1)), drop.max)
			result[drop.item] = (result[drop.item] or 0) + count
		end
	end
	return result
end

return Roll
