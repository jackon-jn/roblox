--!strict
-- Kill drops per enemy kind (starting proposals). Each entry rolls on its own: `chance` 0-1, then `min`-`max` items.
-- `luck` (Dungeon floors) multiplies each chance, capped at 1.

export type Drop = { item: string, chance: number, min: number, max: number }

local byKind: { [string]: { Drop } } = {
	Dummy = {
		{ item = "iron_ore", chance = 0.2, min = 1, max = 1 },
	},
	Bandit = {
		{ item = "iron_ore", chance = 0.5, min = 1, max = 2 },
		{ item = "spirit_shard", chance = 0.1, min = 1, max = 1 },
		{ item = "iron_sword", chance = 0.04, min = 1, max = 1 },
		{ item = "leather_vest", chance = 0.04, min = 1, max = 1 },
	},
	Boss = {
		{ item = "iron_ore", chance = 1, min = 3, max = 5 },
		{ item = "spirit_shard", chance = 0.6, min = 1, max = 2 },
		{ item = "steel_blade", chance = 0.15, min = 1, max = 1 },
		{ item = "chain_mail", chance = 0.15, min = 1, max = 1 },
		{ item = "swift_charm", chance = 0.1, min = 1, max = 1 },
	},
}

return byKind
