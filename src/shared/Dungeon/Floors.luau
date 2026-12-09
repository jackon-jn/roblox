--!strict
-- Data table: what each dungeon floor holds. Ranges are contiguous and sorted; the last range has no `last`,
-- so the floors go on forever and keep scaling. Level and loot luck grow linearly inside a range:
-- level = level + (floor - first) * levelPerFloor, luck = luck + (floor - first) * luckPerFloor.
-- Numbers are starting proposals (MVP-SPEC, "Numbers").

export type Range = {
	first: number,
	last: number?,
	enemies: { { kind: string, count: number } },
	level: number,
	levelPerFloor: number,
	luck: number,
	luckPerFloor: number,
}

local ranges: { Range } = {
	{
		first = 1,
		last = 4,
		enemies = { { kind = "Bandit", count = 2 } },
		level = 1,
		levelPerFloor = 1,
		luck = 0,
		luckPerFloor = 0.05,
	},
	{
		first = 5,
		last = 9,
		enemies = { { kind = "Bandit", count = 4 } },
		level = 6,
		levelPerFloor = 2,
		luck = 0.3,
		luckPerFloor = 0.08,
	},
	{
		first = 10,
		enemies = { { kind = "Bandit", count = 6 } },
		level = 16,
		levelPerFloor = 3,
		luck = 0.8,
		luckPerFloor = 0.1,
	},
}

return { ranges = ranges }
