--!strict
-- Duels: the only way players fight each other outside the Test-panel toggle. A player challenges another near
-- them; once accepted, the two are each other's PvP opponents (Core.duels) until one dies, they drift apart,
-- one forfeits or leaves. The Test-panel toggle sets the player attribute "PvP" (every toggled player may fight
-- every other toggled player). Combat's target queries and hits read both through Core.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Combat = require(script.Parent.Combat)
local Net = require(ReplicatedStorage.Shared.Net)

local Core = Combat.Core

local Duel = {}

local INVITE_RANGE = 60 -- studs between the two to send an invite
local INVITE_SECONDS = 12 -- an invite expires after this
local LEASH = 180 -- studs apart for LEASH_SECONDS ends the duel
local LEASH_SECONDS = 5
local TOGGLE_LOCKOUT = 5 -- seconds between Test-panel PvP changes

-- target player -> the player who invited them, and when it runs out
local invites: { [Player]: { from: Player, expires: number } } = {}

local function distance(a: Player, b: Player): number
	local rootA, rootB = Core.root(a.Character), Core.root(b.Character)
	return if rootA and rootB then (rootA.Position - rootB.Position).Magnitude else math.huge
end

local function finish(player: Player, reason: string, winner: Player?)
	local opponent: Player? = (Core.duels :: any)[player]
	if not opponent then
		return
	end
	Core.duels[player] = nil
	if Core.duels[opponent] == player then
		Core.duels[opponent] = nil
	end
	Core.refreshFighters()
	for _, side in { player, opponent } do
		if side.Parent then
			Net.fire("Duel.Ended", side, if winner then (if winner == side then "won" else "lost") else reason)
		end
	end
end

local function start(a: Player, b: Player)
	Core.duels[a] = b
	Core.duels[b] = a
	Core.refreshFighters()
	Net.fire("Duel.Started", a, b)
	Net.fire("Duel.Started", b, a)
	for _, side in { a, b } do
		local humanoid = Core.humanoid(side.Character)
		if humanoid then
			humanoid.Died:Once(function()
				if Core.duels[side] then
					finish(side, "died", Core.duels[side])
				end
			end)
		end
	end
	-- drifting apart ends it (checked once a second)
	task.spawn(function()
		local apart = 0
		while Core.duels[a] == b do
			task.wait(1)
			apart = if distance(a, b) > LEASH then apart + 1 else 0
			if apart >= LEASH_SECONDS then
				finish(a, "too far apart")
			end
		end
	end)
end

local function isPlayer(value: any): boolean
	return typeof(value) == "Instance" and value:IsA("Player") and value.Parent == Players
end

function Duel.start()
	for _, name in { "Duel.Invited", "Duel.Started", "Duel.Ended" } do
		Net.declare(name)
	end
	Net.on("Duel.Invite", {
		check = function(player, target)
			return isPlayer(target) and target ~= player
		end,
		perSecond = 1,
	}, function(player: Player, target: Player)
		if Core.duels[player] or Core.duels[target] or distance(player, target) > INVITE_RANGE then
			return
		end
		local pending = invites[target]
		if pending and pending.from ~= player and pending.expires > os.clock() then
			return -- keep the first unexpired invite; a second inviter cannot replace it
		end
		invites[target] = { from = player, expires = os.clock() + INVITE_SECONDS }
		Net.fire("Duel.Invited", target, player)
	end)
	Net.on("Duel.Respond", {
		check = function(_player, from, accept)
			return isPlayer(from) and type(accept) == "boolean"
		end,
		perSecond = 2,
	}, function(player: Player, from: Player, accept: boolean)
		local invite = invites[player]
		if invite == nil or invite.from ~= from or invite.expires < os.clock() then
			return
		end
		invites[player] = nil
		local mine, theirs = Core.humanoid(player.Character), Core.humanoid(from.Character)
		if
			accept
			and not Core.duels[player]
			and not Core.duels[from]
			and mine
			and theirs
			and mine.Health > 0
			and theirs.Health > 0
			and distance(player, from) <= INVITE_RANGE
		then
			start(from, player)
		end
	end)
	Net.on("Duel.Forfeit", {
		check = function()
			return true
		end,
		perSecond = 1,
	}, function(player: Player)
		finish(player, "forfeit", Core.duels[player])
	end)
	-- the Test-panel toggle: every toggled player can fight every other toggled player
	if RunService:IsStudio() then -- Studio only; live servers ignore it
		local lockedUntil: { [Player]: number } = {}
		Net.on("Duel.TestPvP", {
			check = function(_player, on)
				return type(on) == "boolean"
			end,
			perSecond = 2,
		}, function(player: Player, on: boolean)
			if Core.inCombat(player) or (lockedUntil[player] or 0) > os.clock() then
				return -- no toggling away from a fight, and a lockout after each change
			end
			lockedUntil[player] = os.clock() + TOGGLE_LOCKOUT
			player:SetAttribute("PvP", on)
		end)
		Players.PlayerRemoving:Connect(function(player)
			lockedUntil[player] = nil
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		invites[player] = nil
		finish(player, "left")
	end)
end

return Duel
