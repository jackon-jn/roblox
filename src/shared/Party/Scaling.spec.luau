--!strict
-- Headless spec for the co-op formulas (`lune run test`).
local Rules = require(script.Parent.Rules)
local Scaling = require(script.Parent.Scaling)

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

return function()
	-- health: solo (and nonsense) is exactly 1, grows 0.6 per fighter, caps at SCALE_MAX
	assert(Scaling.healthMult(1) == 1, "solo is never scaled")
	assert(Scaling.healthMult(0) == 1 and Scaling.healthMult(-3) == 1, "below 1 counts as solo")
	assert(near(Scaling.healthMult(2), 1.6), "two fighters give 1.6")
	assert(near(Scaling.healthMult(Rules.SCALE_MAX), 1 + 0.6 * (Rules.SCALE_MAX - 1)), "cap value")
	assert(Scaling.healthMult(50) == Scaling.healthMult(Rules.SCALE_MAX), "never above the cap")

	-- bonus: +10% each extra member, capped at +30%
	assert(Scaling.bonusMult(1) == 1 and Scaling.bonusMult(0) == 1, "solo gets no bonus")
	assert(near(Scaling.bonusMult(2), 1.1), "two members give +10%")
	assert(near(Scaling.bonusMult(4), 1.3), "four members give +30%")
	assert(near(Scaling.bonusMult(99), 1.3), "bonus is capped")

	-- invites
	local base: Scaling.InviteCase = {
		partySize = 1,
		inviterIsLeader = true,
		targetInParty = false,
		targetPending = 0,
		alreadyInvited = false,
		sameServer = true,
		isSelf = false,
	}
	assert(Scaling.canInvite(base), "a plain invite passes")
	local function with(change: string, value: any): Scaling.InviteCase
		local copy = table.clone(base) :: any
		copy[change] = value
		return copy
	end
	assert(not Scaling.canInvite(with("isSelf", true)), "no self invite")
	assert(not Scaling.canInvite(with("sameServer", false)), "same server only")
	assert(not Scaling.canInvite(with("inviterIsLeader", false)), "leader only")
	assert(not Scaling.canInvite(with("partySize", Rules.PARTY_SIZE)), "full party")
	assert(Scaling.canInvite(with("partySize", Rules.PARTY_SIZE - 1)), "room for one more")
	assert(not Scaling.canInvite(with("targetInParty", true)), "target already in a party")
	assert(not Scaling.canInvite(with("alreadyInvited", true)), "one pending invite per target")
	assert(not Scaling.canInvite(with("targetPending", Rules.MAX_PENDING)), "target holds too many invites")

	-- downing
	local down: Scaling.DownCase = {
		inDuel = false,
		pvp = false,
		inDungeon = false,
		fromPlayer = false,
		secondsSinceRevive = math.huge,
		capableTeammate = true,
	}
	assert(Scaling.canDown(down), "an enemy hit with a teammate near downs")
	local function downWith(change: string, value: any): Scaling.DownCase
		local copy = table.clone(down) :: any
		copy[change] = value
		return copy
	end
	assert(not Scaling.canDown(downWith("capableTeammate", false)), "solo dies as today")
	assert(not Scaling.canDown(downWith("inDuel", true)), "no downing in a duel")
	assert(not Scaling.canDown(downWith("pvp", true)), "no downing when PvP-flagged")
	assert(not Scaling.canDown(downWith("inDungeon", true)), "no downing in a run")
	assert(not Scaling.canDown(downWith("fromPlayer", true)), "no downing by a player hit")
	assert(not Scaling.canDown(downWith("secondsSinceRevive", Rules.REDOWN_PROTECT - 1)), "re-down protection")
	assert(Scaling.canDown(downWith("secondsSinceRevive", Rules.REDOWN_PROTECT)), "protection ends")
end
