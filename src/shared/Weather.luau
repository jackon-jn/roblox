--!strict
-- Weather data and pure rules: the three types, the cycle timing, the drop table, the pick, the gap, the drop roll
-- and the any-material take. The server Weather system and Inventory call these; the spec runs them headless.
-- Numbers are starting proposals. See docs/MVP-SPEC.md, "Weather".

local Roll = require(script.Parent.Items.Roll)

export type WeatherType = {
	id: string,
	name: string,
	banner: string,
	material: string, -- the common drop
	weapon: string, -- rare gear
	armor: string,
}

local Weather = {}

Weather.order = { "Storm", "Mist", "SpiritTide" }

Weather.types = {
	Storm = {
		id = "Storm",
		name = "Storm",
		banner = "A storm is coming: rain, thunder and restless monsters.",
		material = "storm_shard",
		weapon = "stormcaller_blade",
		armor = "stormhide_mail",
	},
	Mist = {
		id = "Mist",
		name = "Mist",
		banner = "A thick mist is rolling in.",
		material = "mist_pearl",
		weapon = "veilfang",
		armor = "veil_cloak",
	},
	SpiritTide = {
		id = "SpiritTide",
		name = "Spirit Tide",
		banner = "The Spirit Tide is rising.",
		material = "tide_wisp",
		weapon = "tidecaller_staff",
		armor = "tidewoven_robe",
	},
} :: { [string]: WeatherType }

Weather.timing = {
	firstMin = 480, -- seconds after boot to the first warning
	firstMax = 720,
	gapMin = 1200, -- seconds of clear weather between two weathers
	gapMax = 1800,
	warning = 30,
	active = 300,
	fade = 10, -- the client fades in and out over this long inside `active`
}

-- Enemy kinds that drop weather items. Dummies and anything else listed nowhere drop none.
-- shortcut: the stationary Boss dummy uses the normal rates; add a boss row when a real roster exists (#68).
Weather.kinds = { Bandit = true, Scrapper = true, Boss = true } :: { [string]: boolean }

Weather.drops = {
	material = { chance = 0.2, min = 1, max = 2 },
	gear = 0.005, -- each of the weapon and the armour rolls on its own
}

Weather.FORGE_MAX = 4 -- most weather materials one forge attempt can add

-- The next type: random, never `last` (nil allows any).
function Weather.pickNext(last: string?, rand01: () -> number): string
	local pool: { string } = {}
	for _, id in Weather.order do
		if id ~= last then
			table.insert(pool, id)
		end
	end
	return pool[math.min(math.floor(rand01() * #pool) + 1, #pool)]
end

-- Seconds of clear weather before the next warning (the first one counts from boot).
function Weather.gap(rand01: () -> number, first: boolean): number
	local t = Weather.timing
	local low, high = if first then t.firstMin else t.gapMin, if first then t.firstMax else t.gapMax
	return low + rand01() * (high - low)
end

-- What one contributor gets for a kill during `typeId`: an item-to-count table. Dungeon enemies (`hasRunId`) and
-- kinds not in `kinds` get nothing. `mult` scales the chances (LiveConfig, the dev boost), capped at 1 per roll.
function Weather.roll(
	typeId: string,
	kind: string,
	hasRunId: boolean,
	mult: number,
	rand01: () -> number
): { [string]: number }
	local def = Weather.types[typeId]
	if def == nil or hasRunId or Weather.kinds[kind] ~= true then
		return {}
	end
	local common = Weather.drops.material
	return Roll.roll({
		{ item = def.material, chance = common.chance, min = common.min, max = common.max },
		{ item = def.weapon, chance = Weather.drops.gear, min = 1, max = 1 },
		{ item = def.armor, chance = Weather.drops.gear, min = 1, max = 1 },
	}, mult, rand01)
end

-- How strongly the weather shows, 0..1: nothing before `active`, 10 s fade in, full, 10 s fade out (all computed
-- by the client from the replicated end time, so nothing is sent).
function Weather.strength(phase: string, secondsLeft: number): number
	if phase ~= "active" then
		return 0
	end
	local t = Weather.timing
	return math.clamp(math.min(t.active - secondsLeft, secondsLeft) / t.fade, 0, 1)
end

-- The weather material ids, in a fixed order.
function Weather.materials(): { string }
	local list = {}
	for _, id in Weather.order do
		table.insert(list, Weather.types[id].material)
	end
	return list
end

-- Takes `n` weather materials from `counts` (item id to owned count), most plentiful first, ties by id.
-- Returns the amounts to remove, or nil when the player owns fewer than `n` in total.
function Weather.take(counts: { [string]: number }, n: number): { [string]: number }?
	local ids = Weather.materials()
	table.sort(ids, function(a, b)
		local ca, cb = counts[a] or 0, counts[b] or 0
		return if ca ~= cb then ca > cb else a < b
	end)
	local taken: { [string]: number } = {}
	local left = n
	for _, id in ids do
		local part = math.min(left, counts[id] or 0)
		if part > 0 then
			taken[id] = part
			left -= part
		end
	end
	return if left == 0 then taken else nil
end

return Weather
