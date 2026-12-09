--!strict
-- Gate Surge numbers (code-free data, starting proposals): timings, the four waves and the reward formula inputs.

export type Wave = {
	kind: string,
	base: number, -- enemies with one player in the ring
	perPlayer: number, -- extra enemies for each further player
	cap: number,
	level: number,
	healthPerPlayer: number, -- health multiplier grows by this for each further player (Rules caps the sum at 3)
	healthBase: number?, -- guardian: multiplies on top of the player scaling
}

return {
	firstMin = 720, -- the first surge after a server starts: 12-18 minutes
	firstMax = 1080,
	intervalMin = 2400, -- seconds between surges (random in the range)
	intervalMax = 3600,
	warning = 60,
	active = 360,
	damageLasts = 1800, -- how long the plaza stays damaged and the forge cold if nobody repairs
	repairNeeded = 20, -- seconds of holding per repair point
	waves = {
		{ kind = "Bandit", base = 6, perPlayer = 2, cap = 24, level = 5, healthPerPlayer = 0.5 },
		{ kind = "Bandit", base = 8, perPlayer = 2, cap = 24, level = 6, healthPerPlayer = 0.5 },
		{ kind = "Bandit", base = 10, perPlayer = 2, cap = 24, level = 7, healthPerPlayer = 0.5 },
		{ kind = "Bandit", base = 1, perPlayer = 0, cap = 1, level = 10, healthPerPlayer = 0.5, healthBase = 10 },
	} :: { Wave },
	reward = { minXp = 60, minGold = 40, poolXp = 120, poolGold = 80 },
	material = { item = "iron_ore", chance = 0.5, min = 1, max = 3 },
}
