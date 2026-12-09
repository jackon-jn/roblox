--!strict
-- World director data and pure rules: the event table (code-free numbers) plus the picker, count scaling and
-- reward split. The server WorldDirector calls these; the spec runs them headless. See docs/MVP-SPEC.md, "World director".

export type Def = {
	id: string,
	size: "big" | "small", -- at most one big and one small event at a time
	weight: number,
	duration: number, -- seconds, hard limit
	cooldown: number, -- seconds before the same event can start again
	tag: string, -- world tag of the sites it may use
	kind: string, -- Enemies kind
	count: number,
	perPlayer: number,
	cap: number,
	level: number,
	radius: number, -- studs around the site where hits count
	growEvery: number?, -- seconds between one extra enemy (Growing camp)
	needsWeather: string?, -- picked only while workspace Weather is this type and active (see Weather)
	reward: { xp: number, gold: number },
	banner: string,
}

local WorldEvents = {}

WorldEvents.WARMUP = 180 -- no event in a server's first 3 minutes
WorldEvents.GAP_MIN = 360
WorldEvents.GAP_MAX = 600
WorldEvents.NEAR = 150 -- players within this many studs of a site count as "near" when it starts
WorldEvents.MAX_PER_EVENT = 12
WorldEvents.CONTRIBUTION_SLACK = 10 -- studs added to `radius` when a hit counts
-- Places that accept the dev trigger attributes (the dev places and local files), never Test or the live game.
WorldEvents.DEV_PLACE_IDS = { [90407164298886] = true, [138182319051292] = true, [81973621804992] = true, [0] = true }

WorldEvents.defs = {
	Raid = {
		id = "Raid",
		size = "small",
		weight = 3,
		duration = 150,
		cooldown = 480,
		tag = "RaidPoint",
		kind = "Bandit",
		count = 4,
		perPlayer = 1,
		cap = 8,
		level = 3,
		radius = 60,
		reward = { xp = 60, gold = 40 },
		banner = "Bandits are raiding a village!",
	},
	GrowingCamp = {
		id = "GrowingCamp",
		size = "small",
		weight = 2,
		duration = 600,
		cooldown = 900,
		tag = "GrowCamp",
		kind = "Bandit",
		count = 2,
		perPlayer = 1,
		cap = 8,
		level = 3,
		radius = 40,
		growEvery = 150,
		reward = { xp = 80, gold = 50 },
		banner = "A camp is growing: clear it before it gets bigger!",
	},
	Storm = {
		id = "Storm",
		size = "big",
		weight = 2,
		duration = 240,
		cooldown = 1500,
		tag = "StormSite",
		kind = "Scrapper",
		count = 6,
		perPlayer = 2,
		cap = 12,
		level = 4,
		radius = 60,
		needsWeather = "Storm",
		reward = { xp = 70, gold = 45 },
		banner = "A storm rolls in: scrappers are on the move!",
	},
	-- Dungeon kinds do not exist before #97, so the Breach uses open-world kinds for now.
	Breach = {
		id = "Breach",
		size = "big",
		weight = 2,
		duration = 300,
		cooldown = 1200,
		tag = "BreachSite",
		kind = "Bandit",
		count = 5,
		perPlayer = 2,
		cap = 12,
		level = 5,
		radius = 60,
		reward = { xp = 100, gold = 70 },
		banner = "The cave mouth is breached!",
	},
} :: { [string]: Def }

-- Enemies to spawn for `near` players (0 counts as 1). A solo player gets the base count.
function WorldEvents.count(def: Def, near: number): number
	local extra = def.perPlayer * (math.max(near, 1) - 1)
	return math.min(def.cap, WorldEvents.MAX_PER_EVENT, def.count + extra)
end

export type PickState = {
	bootAt: number, -- when the server started
	nextStart: number, -- not before this time
	lastId: string?,
	cooldownUntil: { [string]: number },
	bigBusy: boolean,
	smallBusy: boolean,
}

-- The id of the event to start now, or nil. `available` has the ids whose site tag has a part; `rand()` is 0..1.
function WorldEvents.pick(now: number, state: PickState, available: { [string]: boolean }, rand: () -> number): string?
	if now - state.bootAt < WorldEvents.WARMUP or now < state.nextStart then
		return nil
	end
	local pool: { Def } = {}
	local total = 0
	for id, def in WorldEvents.defs do
		local busy = if def.size == "big" then state.bigBusy else state.smallBusy
		if available[id] and not busy and id ~= state.lastId and now >= (state.cooldownUntil[id] or 0) then
			table.insert(pool, def)
			total += def.weight
		end
	end
	if total <= 0 then
		return nil
	end
	table.sort(pool, function(a, b)
		return a.id < b.id
	end)
	local roll = rand() * total
	for _, def in pool do
		roll -= def.weight
		if roll < 0 then
			return def.id
		end
	end
	return pool[#pool].id
end

WorldEvents.WEATHER_MIN_LEFT = 90 -- a weather event needs at least this many seconds of its weather left

-- Whether `def` may start now: an event with `needsWeather` only runs while that weather is active with time left.
function WorldEvents.allowed(def: Def, weather: string, phase: string, secondsLeft: number): boolean
	return def.needsWeather == nil
		or (def.needsWeather == weather and phase == "active" and secondsLeft >= WorldEvents.WEATHER_MIN_LEFT)
end

function WorldEvents.nextGap(rand: () -> number): number
	return WorldEvents.GAP_MIN + rand() * (WorldEvents.GAP_MAX - WorldEvents.GAP_MIN)
end

-- Each key's share of the reward (0..1): `min(contribution / total * participants, 1)`. Keys with 0 get nothing.
function WorldEvents.split(contribution: { [any]: number }): { [any]: number }
	local total, participants = 0, 0
	for _, value in contribution do
		if value > 0 then
			total += value
			participants += 1
		end
	end
	local shares: { [any]: number } = {}
	for key, value in contribution do
		if value > 0 then
			shares[key] = math.min(value / total * participants, 1)
		end
	end
	return shares
end

return WorldEvents
