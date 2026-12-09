--!strict
-- Headless spec for Weather: data sanity, the pick (never repeats), gap ranges, drop rolls (dungeon and dummy
-- excluded) and the any-material take (`lune run test`).
local Items = require(script.Parent.Items.Items)
local Weather = require(script.Parent.Weather)

return function()
	assert(#Weather.order == 3, "three weather types")
	for _, id in Weather.order do
		local def = Weather.types[id]
		assert(def and def.id == id and #def.banner > 0, `{id}: id and banner`)
		for _, itemId in { def.material, def.weapon, def.armor } do
			assert(Items.byId[itemId] ~= nil, `{id}: unknown item {itemId}`)
		end
		assert(Items.byId[def.material].slot == "Material", `{id}: material slot`)
		assert(Items.byId[def.weapon].slot == "Weapon" and Items.byId[def.armor].slot == "Armor", `{id}: gear slots`)
	end
	local t = Weather.timing
	assert(t.firstMin <= t.firstMax and t.gapMin <= t.gapMax, "timing ranges")
	assert(t.fade * 2 < t.active, "fades fit inside the active phase")

	-- pickNext never repeats and reaches every type
	local seen: { [string]: boolean } = {}
	local last: string? = nil
	for _ = 1, 300 do
		local nextId = Weather.pickNext(last, math.random)
		assert(nextId ~= last, "never the same weather twice in a row")
		seen[nextId] = true
		last = nextId
	end
	for _, id in Weather.order do
		assert(seen[id], `{id} is picked sometimes`)
	end
	assert(Weather.pickNext(nil, function()
		return 0.999999
	end) == "SpiritTide", "the first pick is free")

	-- gaps stay in range
	for _ = 1, 100 do
		local first, gap = Weather.gap(math.random, true), Weather.gap(math.random, false)
		assert(first >= t.firstMin and first <= t.firstMax, "first gap in range")
		assert(gap >= t.gapMin and gap <= t.gapMax, "gap in range")
	end

	-- drops: a sure roll gives the material (and both gear pieces); dungeon, dummy and unknown get nothing
	local sure = function()
		return 0
	end
	local got = Weather.roll("Storm", "Bandit", false, 1, sure)
	assert(
		got.storm_shard == 1 and got.stormcaller_blade == 1 and got.stormhide_mail == 1,
		"a sure roll drops all three"
	)
	assert(next(Weather.roll("Storm", "Bandit", true, 1, sure)) == nil, "dungeon enemies drop nothing")
	assert(next(Weather.roll("Storm", "Dummy", false, 1, sure)) == nil, "dummies drop nothing")
	assert(next(Weather.roll("Storm", "Mystery", false, 1, sure)) == nil, "unknown kinds drop nothing")
	assert(next(Weather.roll("clear", "Bandit", false, 1, sure)) == nil, "clear weather drops nothing")
	assert(Weather.roll("Mist", "Boss", false, 1, sure).mist_pearl == 1, "the Boss dummy drops at normal rates")
	local never = function()
		return 0.99
	end
	assert(next(Weather.roll("Storm", "Bandit", false, 1, never)) == nil, "a high roll drops nothing")
	assert(next(Weather.roll("Storm", "Bandit", false, 0, sure)) == nil, "a zero multiplier drops nothing")
	local drops, kills = 0, 20000
	for _ = 1, kills do
		if Weather.roll("Storm", "Bandit", false, 1, math.random).storm_shard then
			drops += 1
		end
	end
	assert(math.abs(drops / kills - 0.2) < 0.02, "the material drops about 20% of the time")

	-- strength: 0 outside active, ramps over `fade`, full in the middle
	assert(Weather.strength("warning", 20) == 0 and Weather.strength("clear", 0) == 0, "no strength before active")
	assert(Weather.strength("active", t.active) == 0 and Weather.strength("active", 0) == 0, "zero at both ends")
	assert(
		Weather.strength("active", t.active - t.fade / 2) == 0.5 and Weather.strength("active", t.fade / 2) == 0.5,
		"half way"
	)
	assert(Weather.strength("active", t.active / 2) == 1, "full in the middle")

	-- take: most plentiful first, ties by id, nil when short
	local taken = Weather.take({ storm_shard = 1, mist_pearl = 3, tide_wisp = 3 }, 4)
	assert(
		taken and taken.mist_pearl == 3 and taken.tide_wisp == 1 and taken.storm_shard == nil,
		"most plentiful first"
	)
	assert(Weather.take({ storm_shard = 1 }, 2) == nil, "short of materials gives nil")
	local none = Weather.take({}, 0)
	assert(none and next(none) == nil, "taking zero takes nothing")
	assert(Weather.take({ iron_ore = 9 }, 1) == nil, "other materials do not count")
end
