--!strict
-- Co-op (issue #66, docs/MVP-SPEC.md "Co-op"): in-game parties (invite, accept, leave, Roblox Party auto-join),
-- the downed state and revives, enemy health scaling by fighters nearby, and the together bonus on kill rewards.
-- Parties live in server memory only. The client sends ids and intent; every distance, health and membership
-- check reads server state. Combat, Enemies and Progression call nothing here: Party plugs into their hooks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Combat = require(script.Parent.Combat)
local Enemies = require(script.Parent.Enemies)
local Net = require(ReplicatedStorage.Shared.Net)
local Progression = require(script.Parent.Progression)
local Rules = require(ReplicatedStorage.Shared.Party.Rules)
local Scaling = require(ReplicatedStorage.Shared.Party.Scaling)

local Core = Combat.Core

type PartyData = { leader: Player, members: { Player } }
type DownState = { token: number, walkSpeed: number, shield: ForceField, reviver: Player? }
type Revive = { target: Player, startedAt: number, lastHealth: number }

local Party = {}

local TICK = 0.2
local DOWN_WALK_SPEED = 4

local partyOf: { [Player]: PartyData } = {}
local invites: { [Player]: { [Player]: number } } = {} -- target -> inviter -> expiry (os.clock)
local optOut: { [Player]: string } = {} -- player -> the PartyId they left by hand
local downed: { [Player]: DownState } = {}
local reviving: { [Player]: Revive } = {}
local revivedAt: { [Player]: number } = {}
local nextToken = 0

local function distance(a: Player, b: Player): number
	local rootA, rootB = Core.root(a.Character), Core.root(b.Character)
	return if rootA and rootB then (rootA.Position - rootB.Position).Magnitude else math.huge
end

local function isDowned(player: Player): boolean
	return downed[player] ~= nil
end

local function fireState(party: PartyData?, member: Player)
	if party == nil then
		Net.fire("Party.State", member, nil)
		return
	end
	local list = {}
	for _, other in party.members do
		table.insert(list, { userId = other.UserId, name = other.DisplayName })
	end
	Net.fire("Party.State", member, { leader = party.leader.UserId, members = list })
end

local function broadcast(party: PartyData)
	for _, member in party.members do
		fireState(party, member)
	end
end

local function pendingFor(target: Player): number
	local count, now = 0, os.clock()
	local pending: { [Player]: number } = invites[target] or {}
	for inviter, expires in pending do
		if expires > now and inviter.Parent == Players then
			count += 1
		end
	end
	return count
end

local function join(party: PartyData, player: Player)
	table.insert(party.members, player)
	partyOf[player] = party
	invites[player] = nil
	broadcast(party)
end

local function newParty(leader: Player): PartyData
	local party: PartyData = { leader = leader, members = { leader } }
	partyOf[leader] = party
	return party
end

local function leave(player: Player)
	local party = partyOf[player]
	if party == nil then
		return
	end
	partyOf[player] = nil
	table.remove(party.members, table.find(party.members, player))
	if player.Parent == Players then
		fireState(nil, player)
	end
	if #party.members < 2 then
		for _, last in party.members do
			partyOf[last] = nil
			fireState(nil, last)
		end
		return
	end
	if party.leader == player then
		party.leader = party.members[1]
	end
	broadcast(party)
end

-- Players who share this player's Roblox Party join one in-game party, up to the cap. Never kicks anyone.
local function autoJoin(player: Player)
	local partyId = player.PartyId
	if partyId == "" or partyOf[player] or optOut[player] == partyId then
		return
	end
	local ok, others = pcall(function()
		return SocialService:GetPlayersByPartyId(partyId)
	end)
	if not ok or type(others) ~= "table" then
		return
	end
	for _, other in others do
		if other ~= player and other.Parent == Players and other.PartyId == partyId then
			local party = partyOf[other]
			if party and #party.members < Rules.PARTY_SIZE then
				join(party, player)
				return
			elseif party == nil and optOut[other] ~= partyId then
				join(newParty(other), player)
				return
			end
		end
	end
end

-- another member of the player's party who can revive them: alive, not downed (and within `range` when given)
local function capableMember(player: Player, range: number?): boolean
	local party = partyOf[player]
	if party == nil then
		return false
	end
	for _, member in party.members do
		if
			member ~= player
			and Core.alive(member.Character)
			and not isDowned(member)
			and (range == nil or distance(player, member) <= range)
		then
			return true
		end
	end
	return false
end

local function endRevive(reviver: Player)
	local revive = reviving[reviver]
	if revive == nil then
		return
	end
	reviving[reviver] = nil
	local state = downed[revive.target]
	if state then
		state.reviver = nil
	end
	for _, side in { reviver, revive.target } do
		if side.Parent == Players then
			Net.fire("Party.Revive", side, nil)
		end
	end
end

local function clearDown(player: Player)
	local state = downed[player]
	if state == nil then
		return
	end
	downed[player] = nil
	if state.reviver then
		endRevive(state.reviver)
	end
	state.shield:Destroy()
	local character = player.Character
	if character then
		character:SetAttribute("Downed", nil)
		character:SetAttribute("DownedUntil", nil)
		local humanoid = Core.humanoid(character)
		if humanoid then
			humanoid.WalkSpeed = state.walkSpeed
		end
	end
end

local function die(player: Player)
	local humanoid = Core.humanoid(player.Character)
	clearDown(player)
	if humanoid then
		humanoid.Health = 0
	end
end

local function down(player: Player, humanoid: Humanoid)
	local character = player.Character
	if character == nil then
		return
	end
	nextToken += 1
	local shield = Instance.new("ForceField") -- Combat ignores all damage on a ForceField
	shield.Visible = false
	shield.Parent = character
	downed[player] = { token = nextToken, walkSpeed = humanoid.WalkSpeed, shield = shield, reviver = nil }
	humanoid.Health = 1
	humanoid.WalkSpeed = DOWN_WALK_SPEED
	character:SetAttribute("Downed", true)
	character:SetAttribute("DownedUntil", workspace:GetServerTimeNow() + Rules.DOWN_TIME)
	local token = nextToken
	task.delay(Rules.DOWN_TIME, function()
		local state = downed[player]
		if state and state.token == token then
			die(player)
		end
	end)
	humanoid.Died:Once(function()
		clearDown(player)
	end)
end

local function revive(target: Player)
	local humanoid = Core.humanoid(target.Character)
	clearDown(target)
	if humanoid == nil then
		return
	end
	humanoid.Health = humanoid.MaxHealth * Rules.REVIVE_HEALTH
	revivedAt[target] = os.clock()
	local protection = Instance.new("ForceField")
	protection.Visible = false
	protection.Parent = target.Character
	task.delay(Rules.REVIVE_SHIELD, function()
		protection:Destroy()
	end)
end

-- Core.downHooks: a lethal enemy hit on a player with a capable teammate nearby downs instead of killing.
local function onLethal(player: Player, humanoid: Humanoid, hit: { source: Player? }): boolean
	local party = partyOf[player]
	if party == nil or isDowned(player) then
		return false
	end
	local canDown = Scaling.canDown({
		inDuel = (Core.duels :: any)[player] ~= nil,
		pvp = player:GetAttribute("PvP") == true,
		inDungeon = player:GetAttribute("InDungeon") == true,
		fromPlayer = hit.source ~= nil,
		secondsSinceRevive = os.clock() - (revivedAt[player] or -math.huge),
		capableTeammate = capableMember(player, Rules.TEAM_RANGE),
	})
	if canDown then
		down(player, humanoid)
	end
	return canDown
end

local function reviveStillValid(reviver: Player, active: Revive): boolean
	local humanoid = Core.humanoid(reviver.Character)
	return humanoid ~= nil
		and humanoid.Health > 0
		and humanoid.Health >= active.lastHealth -- any damage breaks the hold
		and not isDowned(reviver)
		and downed[active.target] ~= nil
		and partyOf[reviver] == partyOf[active.target]
		and distance(reviver, active.target) <= Rules.REVIVE_RANGE + 2
end

local function tick()
	local now = os.clock()
	for reviver, active in table.clone(reviving) do
		if not reviveStillValid(reviver, active) then
			endRevive(reviver)
		else
			active.lastHealth = (Core.humanoid(reviver.Character) :: Humanoid).Health
			if now - active.startedAt >= Rules.REVIVE_TIME then
				endRevive(reviver)
				revive(active.target)
			end
		end
	end
	for player in table.clone(downed) do
		if not capableMember(player, nil) then
			die(player) -- wipe: nobody left who could revive
		end
	end
end

local function nearbyFighters(position: Vector3): number
	local count = 0
	for _, player in Players:GetPlayers() do
		local root = Core.root(player.Character)
		if
			root
			and Core.alive(player.Character)
			and not isDowned(player)
			and Core.inCombat(player)
			and (root.Position - position).Magnitude <= Rules.SCALE_RADIUS
		then
			count += 1
		end
	end
	return count
end

--[[
	The player's party, the player included; `{ player }` when solo.
]]
function Party.members(player: Player): { Player }
	local party = partyOf[player]
	return if party then table.clone(party.members) else { player }
end

function Party.isDowned(player: Player): boolean
	return isDowned(player)
end

--[[
	Kill-reward multiplier for `player` at `position`: party members near the kill, alive and in combat, count.
	The player counts as one because they were credited for the kill.
]]
function Party.bonusFor(player: Player, position: Vector3): number
	local party = partyOf[player]
	if party == nil then
		return 1
	end
	local members = 1
	for _, member in party.members do
		local root = Core.root(member.Character)
		if
			member ~= player
			and root
			and Core.alive(member.Character)
			and Core.inCombat(member)
			and (root.Position - position).Magnitude <= Rules.BONUS_RADIUS
		then
			members += 1
		end
	end
	return Scaling.bonusMult(members)
end

local function isUserId(value: any): boolean
	return type(value) == "number" and value == math.floor(value) and value > 0 and value < 2 ^ 53
end

function Party.start()
	Net.declare("Party.State")
	Net.declare("Party.Invited")
	Net.declare("Party.Revive")
	table.insert(Core.downHooks, onLethal)
	Enemies.setHealthScaler(function(_model, position)
		return Scaling.healthMult(nearbyFighters(position))
	end)
	Progression.setRewardMultiplier(Party.bonusFor)

	Net.on("Party.Invite", {
		check = function(_player, userId)
			return isUserId(userId)
		end,
		perSecond = 2,
	}, function(player, userId: number)
		local target = Players:GetPlayerByUserId(userId)
		if target == nil then
			return
		end
		local party = partyOf[player]
		local pending = invites[target] or {}
		local expires = pending[player]
		if
			not Scaling.canInvite({
				partySize = if party then #party.members else 1,
				inviterIsLeader = party == nil or party.leader == player,
				targetInParty = partyOf[target] ~= nil,
				targetPending = pendingFor(target),
				alreadyInvited = expires ~= nil and expires > os.clock(),
				sameServer = target.Parent == Players,
				isSelf = target == player,
			})
		then
			return
		end
		pending[player] = os.clock() + Rules.INVITE_SECONDS
		invites[target] = pending
		Net.fire("Party.Invited", target, {
			userId = player.UserId,
			name = player.DisplayName,
			expires = workspace:GetServerTimeNow() + Rules.INVITE_SECONDS,
		})
	end)

	Net.on("Party.Accept", {
		check = function(_player, userId)
			return isUserId(userId)
		end,
		perSecond = 2,
	}, function(player, userId: number)
		local inviter = Players:GetPlayerByUserId(userId)
		local expires = if inviter then (invites[player] or {})[inviter] else nil
		if inviter == nil or expires == nil or expires <= os.clock() or partyOf[player] then
			return
		end
		local party = partyOf[inviter]
		if party and #party.members >= Rules.PARTY_SIZE then
			return
		end
		join(party or newParty(inviter), player)
		if party == nil then
			fireState(partyOf[inviter], inviter)
		end
		optOut[player] = nil
	end)

	Net.on("Party.Leave", {
		check = function()
			return true
		end,
		perSecond = 2,
	}, function(player)
		optOut[player] = player.PartyId
		leave(player)
	end)

	Net.on("Party.ReviveStart", {
		check = function(_player, userId)
			return isUserId(userId)
		end,
		perSecond = 4,
	}, function(player, userId: number)
		local target = Players:GetPlayerByUserId(userId)
		local state = if target then downed[target] else nil
		if
			target == nil
			or state == nil
			or state.reviver ~= nil
			or reviving[player] ~= nil
			or target == player
			or partyOf[player] == nil
			or partyOf[player] ~= partyOf[target]
			or isDowned(player)
			or not Core.alive(player.Character)
			or distance(player, target) > Rules.REVIVE_RANGE
		then
			return
		end
		local humanoid = Core.humanoid(player.Character) :: Humanoid
		state.reviver = player
		reviving[player] = { target = target, startedAt = os.clock(), lastHealth = humanoid.Health }
		for _, side in { player, target } do
			Net.fire(
				"Party.Revive",
				side,
				{ target = target.UserId, reviver = player.UserId, duration = Rules.REVIVE_TIME }
			)
		end
	end)

	Net.on("Party.ReviveCancel", {
		check = function()
			return true
		end,
		perSecond = 4,
	}, endRevive)

	local function onPlayer(player: Player)
		player:GetPropertyChangedSignal("PartyId"):Connect(function()
			optOut[player] = nil
			autoJoin(player)
		end)
		autoJoin(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		endRevive(player)
		clearDown(player)
		leave(player)
		invites[player] = nil
		optOut[player] = nil
		revivedAt[player] = nil
		for _, pending in invites do
			pending[player] = nil
		end
	end)

	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return Party
