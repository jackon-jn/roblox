--!strict
-- Headless spec for the Gate Surge waves and Rules (`lune run test`).
local Rules = require(script.Parent.Rules)
local Waves = require(script.Parent.Waves)

return function()
	assert(#Waves.waves == 4, "three waves and a guardian")
	assert(Waves.intervalMin <= Waves.intervalMax, "interval range")
	for _, wave in Waves.waves do
		assert(Rules.count(wave, 1) == wave.base, "a solo player gets the base count")
		assert(Rules.count(wave, 0) == wave.base, "no player counts as one")
		assert(Rules.count(wave, 1000) == wave.cap, "count is capped")
		assert(Rules.count(wave, 5) >= Rules.count(wave, 2), "more players, no fewer enemies")
		assert(Rules.healthMult(wave, 1) == (wave.healthBase or 1), "solo health is the base health")
		assert(Rules.healthMult(wave, 1000) == 3 * (wave.healthBase or 1), "health scaling is capped at 3")
	end

	local solo = Rules.payouts({ a = 1 })
	assert(
		solo.a.xp >= Waves.reward.minXp and solo.a.gold >= Waves.reward.minGold,
		"a participant gets at least the minimum"
	)
	assert(next(Rules.payouts({ a = 0 })) == nil, "no contribution, no reward")

	local pair = Rules.payouts({ a = 9, b = 1, c = 0 })
	assert(pair.c == nil, "an idle player gets nothing")
	assert(pair.a.xp > pair.b.xp, "a bigger contribution earns more")
	-- the cap: a's share is limited to maxShare of the pool, so a and b together cannot take more than the whole pool
	local pool = Waves.reward.poolXp * 2
	assert(pair.a.xp - Waves.reward.minXp <= pool * Waves.reward.maxShare, "share is capped")
end
