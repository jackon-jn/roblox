--!strict
-- Checks the accept rules: unknown id, level gate, 3-active cap, already active, repeat cooldown.
local Quests = require(script.Parent.Quests)
local Rules = require(script.Parent.Rules)

return function()
	assert(Rules.find("nope") == nil, "unknown id has no quest")
	local quest = Rules.find("bounty_garrick")
	assert(quest, "bounty_garrick exists")
	local high = Rules.find("bounty_voss")
	assert(high and high.level > 1, "bounty_voss is gated")

	local base = { level = 1, now = 10000, activeCount = 0, isActive = false, lastDone = nil }
	local function with(change: { [string]: any }): Rules.Standing
		local copy: any = table.clone(base)
		for key, value in change do
			copy[key] = value
		end
		return copy
	end
	-- the reason a quest is refused, or nil when it can be accepted
	local function refused(q: Quests.Quest, change: { [string]: any }): string?
		local ok, reason = Rules.canAccept(q, with(change))
		return if ok then nil else reason
	end

	assert(refused(quest, {}) == nil, "fresh player can accept")
	assert(refused(quest, { isActive = true }) == "active", "already active")
	assert(refused(quest, { activeCount = Quests.MAX_ACTIVE }) == "full", "4th active quest")
	assert(refused(quest, { activeCount = Quests.MAX_ACTIVE - 1 }) == nil, "3rd is fine")
	assert(refused(high, {}) == "level", "under the level")
	assert(refused(high, { level = high.level }) == nil, "at the level")
	assert(refused(quest, { lastDone = 10000 - quest.repeatAfter + 1 }) == "cooldown", "inside the cooldown")
	assert(refused(quest, { lastDone = 10000 - quest.repeatAfter }) == nil, "cooldown passed")
end
