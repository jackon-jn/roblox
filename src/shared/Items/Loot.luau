--!strict
-- Kill drops per enemy kind (starting proposals). Each entry rolls on its own: `chance` 0-1, then `min`-`max` items.
-- `luck` (Dungeon floors) multiplies each chance, capped at 1.

export type Drop = { item: string, chance: number, min: number, max: number }

local byKind: { [string]: { Drop } } = {
	Bandit = {
		{ item = "iron_ore", chance = 0.5, min = 1, max = 2 },
		{ item = "spirit_shard", chance = 0.1, min = 1, max = 1 },
		{ item = "iron_sword", chance = 0.04, min = 1, max = 1 },
		{ item = "leather_vest", chance = 0.04, min = 1, max = 1 },
		{ item = "steel_blade", chance = 0.02, min = 1, max = 1 },
		{ item = "chain_mail", chance = 0.02, min = 1, max = 1 },
		{ item = "swift_charm", chance = 0.03, min = 1, max = 1 },
		{ item = "mender_bead", chance = 0.02, min = 1, max = 1 },
		{ item = "essence_fire", chance = 0.03, min = 1, max = 1 },
		{ item = "essence_frost", chance = 0.03, min = 1, max = 1 },
		{ item = "charm_forge", chance = 0.01, min = 1, max = 1 },
	},
	Scrapper = {
		{ item = "iron_ore", chance = 0.6, min = 1, max = 2 },
		{ item = "spirit_shard", chance = 0.05, min = 1, max = 1 },
	},
	-- Extra roll for every dungeon kill on floor 10 and deeper (the level-9 gear).
	DeepFloor = {
		{ item = "ember_katana", chance = 0.03, min = 1, max = 1 },
		{ item = "warden_plate", chance = 0.03, min = 1, max = 1 },
	},
}

return byKind
