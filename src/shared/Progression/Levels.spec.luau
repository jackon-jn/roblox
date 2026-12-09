--!strict
-- Headless spec for the Levels and Rewards tables (`lune run test`).
local Levels = require(script.Parent.Levels)
local Rewards = require(script.Parent.Rewards)

local STAT_KEYS = {
	maxHealth = true,
	power = true,
	crit = true,
	speed = true,
	defense = true,
	regen = true,
	energyRegen = true,
	cooldown = true,
	stamina = true,
	staggerResist = true,
	healing = true,
}

local function wholeNumber(value: any): boolean
	return type(value) == "number" and value == math.floor(value) and value >= 0
end

return function()
	assert(wholeNumber(Levels.MAX_LEVEL) and Levels.MAX_LEVEL >= 2, "MAX_LEVEL must be a whole number of at least 2")
	assert(#Levels.xpToNext == Levels.MAX_LEVEL - 1, "xpToNext needs one entry per level below MAX_LEVEL")
	local previous = 0
	for level, xp in Levels.xpToNext do
		assert(wholeNumber(xp) and xp > previous, `xpToNext[{level}] must be a whole number above the previous one`)
		previous = xp
	end
	assert(wholeNumber(Levels.skillPointsPerLevel), "skillPointsPerLevel must be a whole number")
	for key, fraction in Levels.growth do
		assert(STAT_KEYS[key], `growth has unknown stat key {key}`)
		assert(type(fraction) == "number" and fraction >= 0, `growth.{key} must be a number of at least 0`)
		assert(fraction * (Levels.MAX_LEVEL - 1) <= 0.5, `growth.{key} adds more than 50% at MAX_LEVEL`)
	end

	-- Dummies regenerate and respawn: a reward would let players farm them forever.
	assert(Rewards.Dummy == nil and Rewards.Boss == nil, "Dummy and Boss must give no reward")
	for kind, reward in Rewards do
		assert(wholeNumber(reward.xp), `Rewards.{kind}.xp must be a whole number`)
		assert(
			reward.fadeAbove == nil or wholeNumber(reward.fadeAbove),
			`Rewards.{kind}.fadeAbove must be a whole number`
		)
		assert(wholeNumber(reward.gold.min), `Rewards.{kind}.gold.min must be a whole number`)
		assert(
			wholeNumber(reward.gold.max) and reward.gold.max >= reward.gold.min,
			`Rewards.{kind}.gold.max is below min`
		)
	end
end
