--!strict
-- Level table (code-free data): XP needed per level, small stat growth per level, skill points per level.
-- Values are starting proposals. `growth` keys are Combat/Core `Stats` keys; values are fractions per level above 1.

return {
	MAX_LEVEL = 20,
	-- xpToNext[n] = XP to go from level n to n + 1
	xpToNext = {
		100,
		150,
		215,
		295,
		390,
		500,
		625,
		765,
		920,
		1090,
		1275,
		1475,
		1690,
		1920,
		2165,
		2425,
		2700,
		2990,
		3295,
	},
	growth = { maxHealth = 0.01, power = 0.01 } :: { [string]: number },
	skillPointsPerLevel = 1,
}
