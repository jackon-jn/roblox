--!strict
-- Quest data table (code-free): the quests on the board and the numbers the Quests system and its raid event use.
-- Starting proposals. `kind` is the Enemies kind to spawn; `goal` is kills (Bounty, Survival) or guards + 1 (Rescue).

export type Quest = {
	id: string,
	name: string,
	type: "Bounty" | "Survival" | "Rescue",
	level: number,
	goal: number,
	kind: string,
	enemyLevel: number,
	target: string?, -- Bounty only: the named target's name
	rewards: { xp: number, gold: number, items: { [string]: number } },
	repeatAfter: number, -- seconds before the quest can be taken again
}

return {
	MAX_ACTIVE = 3,
	BOARD_RANGE = 12, -- studs from a QuestBoard to accept
	WAVE_SIZE = 3, -- Survival: enemies per wave
	RAID = { interval = 240, size = 4, lifetime = 150, level = 3 }, -- seconds, enemies, seconds, enemy level
	list = {
		{
			id = "bounty_garrick",
			name = "Bounty: Scout Garrick",
			type = "Bounty",
			level = 1,
			goal = 1,
			kind = "Bandit",
			enemyLevel = 1,
			target = "Scout Garrick",
			rewards = { xp = 60, gold = 40, items = {} },
			repeatAfter = 600,
		},
		{
			id = "bounty_voss",
			name = "Bounty: Captain Voss",
			type = "Bounty",
			level = 5,
			goal = 1,
			kind = "Bandit",
			enemyLevel = 5,
			target = "Captain Voss",
			rewards = { xp = 220, gold = 160, items = {} },
			repeatAfter = 900,
		},
		{
			id = "survive_yard",
			name = "Hold the Yard",
			type = "Survival",
			level = 2,
			goal = 6,
			kind = "Bandit",
			enemyLevel = 2,
			rewards = { xp = 120, gold = 80, items = {} },
			repeatAfter = 600,
		},
		{
			id = "survive_siege",
			name = "Break the Siege",
			type = "Survival",
			level = 8,
			goal = 12,
			kind = "Bandit",
			enemyLevel = 8,
			rewards = { xp = 400, gold = 300, items = {} },
			repeatAfter = 1200,
		},
		{
			id = "rescue_miller",
			name = "Free the Miller",
			type = "Rescue",
			level = 3,
			goal = 4,
			kind = "Bandit",
			enemyLevel = 3,
			rewards = { xp = 150, gold = 100, items = {} },
			repeatAfter = 900,
		},
		{
			id = "rescue_envoy",
			name = "Free the Envoy",
			type = "Rescue",
			level = 10,
			goal = 6,
			kind = "Bandit",
			enemyLevel = 10,
			rewards = { xp = 500, gold = 350, items = {} },
			repeatAfter = 1500,
		},
	} :: { Quest },
}
