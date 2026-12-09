--!strict
-- Pure quest rules shared by the server (which enforces them) and the client (which only displays): lookup by id and
-- the accept check on the numbers (level, active count, cooldown). Distance to the board is the server's own check.

local Quests = require(script.Parent.Quests)

export type Standing = {
	level: number,
	now: number,
	activeCount: number,
	isActive: boolean,
	lastDone: number?, -- os.time() of the last completion, from the saved Done table
}

local Rules = {}

function Rules.find(id: string): Quests.Quest?
	for _, quest in Quests.list do
		if quest.id == id then
			return quest
		end
	end
	return nil
end

-- True, or false and the reason.
function Rules.canAccept(quest: Quests.Quest, standing: Standing): (boolean, string?)
	if standing.isActive then
		return false, "active"
	elseif standing.activeCount >= Quests.MAX_ACTIVE then
		return false, "full"
	elseif standing.level < quest.level then
		return false, "level"
	elseif standing.lastDone and standing.now < standing.lastDone + quest.repeatAfter then
		return false, "cooldown"
	end
	return true, nil
end

return Rules
