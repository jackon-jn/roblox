--!strict
-- Checks the quest table: unique ids, levels 1-20 with some above 10, all three types present, sane goals and rewards.
local Quests = require(script.Parent.Quests)

return function()
	local seen: { [string]: boolean } = {}
	local types: { [string]: boolean } = {}
	for _, quest in Quests.list do
		assert(not seen[quest.id], `duplicate quest id {quest.id}`)
		seen[quest.id] = true
		types[quest.type] = true
		assert(quest.level >= 1 and quest.level <= 20, `{quest.id}: level outside 1-20`)
		assert(quest.enemyLevel >= 1 and quest.enemyLevel <= 20, `{quest.id}: enemyLevel outside 1-20`)
		assert(quest.goal >= 1 and quest.goal == math.floor(quest.goal), `{quest.id}: goal must be a whole number`)
		assert(quest.repeatAfter > 0, `{quest.id}: repeatAfter must be positive`)
		assert(quest.rewards.xp > 0 and quest.rewards.gold >= 0, `{quest.id}: bad reward`)
		for itemId, count in quest.rewards.items do
			assert(type(itemId) == "string" and count >= 1, `{quest.id}: bad reward item`)
		end
		if quest.type == "Bounty" then
			assert(quest.goal == 1 and quest.target, `{quest.id}: a bounty is one named target`)
		elseif quest.type == "Rescue" then
			assert(quest.goal >= 2, `{quest.id}: a rescue needs a guard and the captive`)
		end
	end
	local late = 0
	for _, quest in Quests.list do
		if quest.level > 10 then
			late += 1
		end
	end
	assert(late >= 3, "the board has quests above level 10")
	assert(types.Bounty and types.Survival and types.Rescue, "needs one quest of each type")
	assert(Quests.MAX_ACTIVE == 3, "at most 3 active quests")
end
