--!strict
-- Pure co-op formulas: enemy health multiplier, together bonus, invite and down rules. No Roblox services, so
-- `lune run test` can check them.

local Rules = require(script.Parent.Rules)

local Scaling = {}

-- `fighters` is how many players nearby are alive, not downed and in combat. Never below 1, so never below solo.
function Scaling.healthMult(fighters: number): number
	local n = math.clamp(math.floor(fighters), 1, Rules.SCALE_MAX)
	return 1 + Rules.HEALTH_PER_EXTRA * (n - 1)
end

-- `members` counts the player's party members near the kill who are alive and in combat, the player included.
function Scaling.bonusMult(members: number): number
	return 1 + math.min(Rules.BONUS_CAP, Rules.BONUS_PER_MEMBER * (math.max(1, math.floor(members)) - 1))
end

export type InviteCase = {
	partySize: number, -- the inviter's party size (1 when partyless)
	inviterIsLeader: boolean, -- true for a partyless inviter too
	targetInParty: boolean,
	targetPending: number, -- invites the target already holds
	alreadyInvited: boolean, -- this inviter already has a live invite to the target
	sameServer: boolean,
	isSelf: boolean,
}

function Scaling.canInvite(case: InviteCase): boolean
	return not case.isSelf
		and case.sameServer
		and case.inviterIsLeader
		and case.partySize < Rules.PARTY_SIZE
		and not case.targetInParty
		and not case.alreadyInvited
		and case.targetPending < Rules.MAX_PENDING
end

export type DownCase = {
	inDuel: boolean,
	pvp: boolean,
	inDungeon: boolean,
	fromPlayer: boolean,
	secondsSinceRevive: number, -- math.huge when never revived
	capableTeammate: boolean, -- another party member alive, not downed, within TEAM_RANGE
}

function Scaling.canDown(case: DownCase): boolean
	return not case.inDuel
		and not case.pvp
		and not case.inDungeon
		and not case.fromPlayer
		and case.secondsSinceRevive >= Rules.REDOWN_PROTECT
		and case.capableTeammate
end

return Scaling
