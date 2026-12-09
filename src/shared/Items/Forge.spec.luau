--!strict
-- Checks the forge maths: odds table, pity, strike windows, crack chances and the caps.
local Forge = require(script.Parent.Forge)
local Items = require(script.Parent.Items)

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

return function()
	assert(#Forge.odds == 10 and Forge.odds[1] == 1 and Forge.odds[10] == 0.2, "odds table")
	for level = 2, 10 do
		assert(Forge.odds[level] < Forge.odds[level - 1], "odds fall with the level")
	end
	for _, item in Items.list do
		assert(item.maxUpgrade <= #Forge.odds, `{item.id}: maxUpgrade beyond the odds table`)
	end
	for essence in Forge.essences do
		assert(Items.byId[essence] and Items.byId[essence].slot == "Material", `{essence} is not an item`)
	end
	assert(Items.byId[Forge.CHARM], "charm item")

	assert(Forge.pityNeeded(1) == 0 and Forge.pityNeeded(2) == 2 and Forge.pityNeeded(7) == 2, "pity 1-7")
	assert(Forge.pityNeeded(8) == 3 and Forge.pityNeeded(9) == 4 and Forge.pityNeeded(10) == 5, "pity 8-10")

	assert(Forge.chance(1, 0.15, true) == 1, "a 100% base stays 100%")
	assert(near(Forge.chance(5, 0, false), 0.7), "plain chance")
	assert(near(Forge.chance(5, 0.5, false), 0.85), "strike bonus is capped at +15%")
	assert(near(Forge.chance(2, 0.15, true), 0.95), "chance is capped at 95%")

	assert(near(Forge.chance(5, 0, false, 2), 0.8), "each weather material adds 5%")
	assert(near(Forge.chance(5, 0.15, true, 4), 0.95), "weather materials stay under the 95% cap")
	assert(Forge.chance(1, 0, false, 4) == 1, "a 100% base stays 100% with weather materials")

	assert(Forge.quality(0.9, 5.2) == "Perfect" and Forge.quality(1.0, 5.2) == "Perfect", "on a beat")
	assert(Forge.quality(1.1, 5.2) == "Good" and Forge.quality(1.35, 5.2) == "Miss", "good and miss")
	assert(Forge.quality(0.1, 5.2) == "Miss", "the first beat is at BEAT, not 0")
	assert(
		Forge.quality(5.6, 5.2) == "Miss" and Forge.quality(5.6, 6.0) == "Good",
		"after the hot window; bellows extend it"
	)
	assert(Forge.quality(-1, 5.2) == "Miss", "before the start")

	assert(
		Forge.strikeBonus("Perfect") == 0.03 and Forge.strikeBonus("Good") == 0.015 and Forge.strikeBonus("Miss") == 0,
		"bonuses"
	)

	for strikes = 1, Forge.SAFE_STRIKES do
		assert(Forge.crackChance(strikes, true, false) == 0, "safe strikes never crack")
	end
	assert(
		near(Forge.crackChance(4, false, false), 0.06) and near(Forge.crackChance(4, true, false), 0.1),
		"4th strike"
	)
	assert(near(Forge.crackChance(5, false, true), 0.09), "a charm lowers it by a quarter")
	assert(Forge.crackChance(12, true, false) <= 1, "never above 1")
end
