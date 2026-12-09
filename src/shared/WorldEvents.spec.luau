--!strict
-- Headless spec for the World director rules: data sanity, picker (weights, warmup, gap, cooldown, no repeat,
-- one big and one small), count scaling and the reward split (`lune run test`).
local WorldEvents = require(script.Parent.WorldEvents)

for id, def in WorldEvents.defs do
	assert(def.id == id, id .. " id matches its key")
	assert(def.size == "big" or def.size == "small", id .. " size")
	assert(def.weight > 0 and def.duration > 0 and def.cooldown >= def.duration, id .. " numbers")
	assert(def.count >= 1 and def.cap >= def.count, id .. " count within cap")
	assert(def.level >= 1 and def.radius > 0, id .. " level and radius")
	assert(def.reward.xp >= 0 and def.reward.gold >= 0 and #def.banner > 0, id .. " reward and banner")
end

-- count: solo gets the base, each extra player adds, capped (and never above MAX_PER_EVENT)
local raid = WorldEvents.defs.Raid
assert(WorldEvents.count(raid, 0) == raid.count, "0 near counts as 1")
assert(WorldEvents.count(raid, 1) == raid.count, "solo gets the base count")
assert(WorldEvents.count(raid, 3) == raid.count + 2 * raid.perPlayer, "extra players add")
assert(WorldEvents.count(raid, 100) == raid.cap, "capped")
assert(WorldEvents.count({ cap = 99, count = 1, perPlayer = 50 } :: any, 5) == WorldEvents.MAX_PER_EVENT, "hard max")

local function state(): WorldEvents.PickState
	return { bootAt = 0, nextStart = 0, lastId = nil, cooldownUntil = {}, bigBusy = false, smallBusy = false }
end
local all = { Raid = true, GrowingCamp = true, Storm = true, Breach = true }
local first = function()
	return 0
end
local last = function()
	return 0.999999
end
local NOW = 1000

assert(WorldEvents.pick(100, state(), all, first) == nil, "nothing in the first 3 minutes")
local early = state()
early.nextStart = 2000
assert(WorldEvents.pick(NOW, early, all, first) == nil, "nothing before the gap has passed")
assert(WorldEvents.pick(NOW, state(), {}, first) == nil, "no site tags means no event")

-- sorted ids: Breach, GrowingCamp, Raid, Storm; weights 2, 2, 3, 2
assert(WorldEvents.pick(NOW, state(), all, first) == "Breach", "first of the sorted pool")
assert(WorldEvents.pick(NOW, state(), all, last) == "Storm", "last of the sorted pool")
local weighted = function()
	return 4.5 / 9 -- past Breach (2) and GrowingCamp (2), inside Raid (3)
end
assert(WorldEvents.pick(NOW, state(), all, weighted) == "Raid", "weights decide")

local noRepeat = state()
noRepeat.lastId = "Breach"
assert(WorldEvents.pick(NOW, noRepeat, all, first) == "GrowingCamp", "never the same event twice in a row")

local cooling = state()
cooling.cooldownUntil = { Breach = NOW + 1, GrowingCamp = NOW + 1 }
assert(WorldEvents.pick(NOW, cooling, all, first) == "Raid", "an event on cooldown is skipped")
cooling.cooldownUntil = { Breach = NOW }
assert(WorldEvents.pick(NOW, cooling, all, first) == "Breach", "cooldown ends exactly at its time")

local bigBusy = state()
bigBusy.bigBusy = true
for _ = 1, 20 do
	local id = WorldEvents.pick(NOW, bigBusy, all, math.random)
	assert(id == "Raid" or id == "GrowingCamp", "only small events while a big one runs")
end
local both = state()
both.bigBusy, both.smallBusy = true, true
assert(WorldEvents.pick(NOW, both, all, first) == nil, "one big and one small at a time")

for _ = 1, 50 do
	local gap = WorldEvents.nextGap(math.random)
	assert(gap >= WorldEvents.GAP_MIN and gap <= WorldEvents.GAP_MAX, "gap in range")
end

-- allowed: Storm needs its weather, active, with time left; other events never care
local storm, raidDef = WorldEvents.defs.Storm, WorldEvents.defs.Raid
assert(WorldEvents.allowed(raidDef, "clear", "clear", 0), "events without needsWeather always pass")
assert(WorldEvents.allowed(storm, "Storm", "active", 200), "Storm runs in the Storm weather")
assert(not WorldEvents.allowed(storm, "clear", "clear", 0), "no Storm in clear weather")
assert(not WorldEvents.allowed(storm, "Mist", "active", 200), "no Storm in another weather")
assert(not WorldEvents.allowed(storm, "Storm", "warning", 300), "no Storm during the warning")
assert(not WorldEvents.allowed(storm, "Storm", "active", 30), "no Storm with too little time left")

-- split: a solo player gets all of it, an equal group the same per head, a one-hit alt almost nothing
local solo = WorldEvents.split({ a = 5 })
assert(solo.a == 1, "solo gets the full share")
local equal = WorldEvents.split({ a = 3, b = 3, c = 3 })
assert(equal.a == 1 and equal.b == 1 and equal.c == 1, "an equal group gets the same per head")
local alt = WorldEvents.split({ main = 9, alt = 1 })
assert(alt.main == 1, "the main player is capped at the full share")
assert(alt.alt < 0.25, "a one-hit alt earns little")
local none = WorldEvents.split({ a = 0, b = 0 })
assert(next(none) == nil, "zero contribution gets nothing")
local added = WorldEvents.split({ main = 9 })
assert(alt.main == added.main, "an alt never raises the main player's share")

return function() end
