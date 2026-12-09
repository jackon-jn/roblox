--!strict
-- Checks the dungeon floor table: contiguous ranges, endless last range, and floors that get harder.
local Floors = require(script.Parent.Floors)
local Plan = require(script.Parent.Plan)

return function()
	local ranges = Floors.ranges
	assert(#ranges >= 1 and ranges[1].first == 1, "the first range starts at floor 1")
	for index, range in ranges do
		assert(#range.enemies >= 1, "every range has enemies")
		for _, entry in range.enemies do
			assert(type(entry.kind) == "string" and entry.count >= 1, "enemy entries have a kind and a count")
		end
		assert(range.level >= 1 and range.levelPerFloor > 0 and range.luck >= 0 and range.luckPerFloor >= 0, "numbers")
		local last = range.last
		if index == #ranges then
			assert(last == nil, "the last range is endless")
		else
			assert(last ~= nil and last >= range.first, "a middle range has an end")
			assert(ranges[index + 1].first == last + 1, "ranges have no gap and no overlap")
		end
	end

	local previous = Plan.forFloor(1)
	for floor = 2, 60 do
		local now = Plan.forFloor(floor)
		assert(now.level > previous.level, `floor {floor} is harder than {floor - 1}`)
		assert(now.luck >= previous.luck, `floor {floor} luck never drops`)
		previous = now
	end
	for floor = 1, 60 do
		assert(
			math.abs(Plan.forFloor(floor).luck - (1 + 0.1 * (floor - 1))) < 1e-9,
			`floor {floor} luck is 1 + 0.1 per floor`
		)
	end
	assert(Plan.forFloor(0).level == Plan.forFloor(1).level, "floor 0 is treated as floor 1")
	assert(Plan.forFloor(10000).level > Plan.forFloor(100).level, "floors are endless")
end
