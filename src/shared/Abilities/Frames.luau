--!strict
-- The 10 combat frames (Ability GDD section 9): baseline values every technique starts from.
-- magnitude is a coefficient of the caster's Power (Power 100 and Bolt 0.85 = 85 damage).

export type Frame = {
	id: string,
	energy: number,
	cooldown: number,
	range: number,
	radius: number,
	windup: number,
	life: number,
	magnitude: number,
	kind: "Damage" | "Shield" | "Heal" | "Construct" | "Summon",
}

local LIST: { Frame } = {
	{
		id = "Bolt",
		energy = 12,
		cooldown = 4,
		range = 35,
		radius = 1,
		windup = 0.25,
		life = 0,
		magnitude = 0.85,
		kind = "Damage",
	},
	{
		id = "Strike",
		energy = 10,
		cooldown = 3,
		range = 6,
		radius = 3,
		windup = 0.3,
		life = 0,
		magnitude = 0.95,
		kind = "Damage",
	},
	{
		id = "Burst",
		energy = 24,
		cooldown = 12,
		range = 25,
		radius = 7,
		windup = 0.85,
		life = 0,
		magnitude = 1.35,
		kind = "Damage",
	},
	{
		id = "Field",
		energy = 22,
		cooldown = 14,
		range = 25,
		radius = 6,
		windup = 0.5,
		life = 5,
		magnitude = 0.9,
		kind = "Damage",
	},
	{
		id = "Dash",
		energy = 16,
		cooldown = 7,
		range = 18,
		radius = 4,
		windup = 0.2,
		life = 0,
		magnitude = 0.45,
		kind = "Damage",
	},
	{
		id = "Guard",
		energy = 20,
		cooldown = 14,
		range = 0,
		radius = 0,
		windup = 0.25,
		life = 5,
		magnitude = 0.8,
		kind = "Shield",
	},
	{
		id = "Aid",
		energy = 18,
		cooldown = 10,
		range = 25,
		radius = 6,
		windup = 0.4,
		life = 0,
		magnitude = 0.8,
		kind = "Heal",
	},
	{
		id = "Wall",
		energy = 22,
		cooldown = 16,
		range = 15,
		radius = 5,
		windup = 0.6,
		life = 8,
		magnitude = 1.8,
		kind = "Construct",
	},
	{
		id = "Summon",
		energy = 28,
		cooldown = 22,
		range = 15,
		radius = 0,
		windup = 0.7,
		life = 12,
		magnitude = 1.5,
		kind = "Summon",
	},
	{
		id = "Trap",
		energy = 16,
		cooldown = 10,
		range = 25,
		radius = 3,
		windup = 0.4,
		life = 8,
		magnitude = 0.7,
		kind = "Damage",
	},
}

local byId: { [string]: Frame } = {}
for _, entry in LIST do
	byId[entry.id] = entry
end

return {
	list = LIST,
	byId = byId,
	BOLT_SPEED = 110,
	SUMMON_HIT = 0.22,
	SUMMON_PERIOD = 2,
	AID_SHIELD = 0.5,
	BASIC_ATTACK = 0.4,
	BASIC_RECOVERY = 0.65,
	SLOTS = 10, -- techniques a player equips, cast with the number keys 1-9 and 0 (user, 2026-12-08)
	DODGE_DISTANCE = 12, -- the client runs the dodge on key press (prediction); the server checks and pays it
	DODGE_TIME = 0.25,
}
