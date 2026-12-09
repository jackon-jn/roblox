--!strict
-- Headless spec for the Gate Surge waves and Rules (`lune run test`).
local Rules = require(script.Parent.Rules)
local Waves = require(script.Parent.Waves)

return function()
	assert(#Waves.waves == 4, "three waves and a guardian")
	assert(Waves.firstMin <= Waves.firstMax and Waves.firstMax < Waves.intervalMin, "the first surge comes early")
	assert(Waves.intervalMin <= Waves.intervalMax, "interval range")
	for _, wave in Waves.waves do
		assert(Rules.count(wave, 1) == wave.base, "a solo player gets the base count")
		assert(Rules.count(wave, 0) == wave.base, "no player counts as one")
		assert(Rules.count(wave, 1000) == wave.cap, "count is capped")
		assert(Rules.count(wave, 5) >= Rules.count(wave, 2), "more players, no fewer enemies")
		assert(Rules.count(wave, 1, 1) == wave.base, "a multiplier of 1 changes nothing")
		assert(Rules.count(wave, 1, 0.5) >= 1, "a wave is never empty")
		assert(Rules.count(wave, 1, 2) == math.floor(wave.base * 2 + 0.5), "the multiplier scales the count")
		assert(Rules.healthMult(wave, 1) == (wave.healthBase or 1), "solo health is the base health")
		assert(Rules.healthMult(wave, 1000) == 3 * (wave.healthBase or 1), "health scaling is capped at 3")
	end

	local solo = Rules.payouts({ a = 1 })
	assert(
		solo.a.xp >= Waves.reward.minXp and solo.a.gold >= Waves.reward.minGold,
		"a participant gets at least the minimum"
	)
	assert(next(Rules.payouts({ a = 0 })) == nil, "no contribution, no reward")

	local full = Waves.reward.minXp + Waves.reward.poolXp
	assert(solo.a.xp == full, "solo earns the minimum plus one full pool part")

	local pair = Rules.payouts({ a = 9, b = 1, c = 0 })
	assert(pair.c == nil, "an idle player gets nothing")
	assert(pair.a.xp > pair.b.xp, "a bigger contribution earns more")

	-- an alt with one hit never raises the main's pay above what the main earns solo
	local carry = Rules.payouts({ main = 0.99, alt = 0.01 })
	assert(carry.main.xp == solo.a.xp and carry.main.gold == solo.a.gold, "main with a one-hit alt equals solo")
	assert(carry.alt.xp < Waves.reward.minXp + 5, "a one-hit alt gets about the minimum")
	local many = { main = 0.99 }
	for i = 1, 50 do
		many["alt" .. i] = 0.01
	end
	assert(Rules.payouts(many).main.xp <= full, "any number of alts leaves the main at most one full part")

	local three = Rules.payouts({ a = 1, b = 1, c = 1 })
	assert(three.a.xp == full and three.b.xp == full and three.c.xp == full, "equal players each earn the solo amount")
end
