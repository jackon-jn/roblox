--!strict
--[[
	Showpiece mechanics (docs/SHOWPIECES.md): interactive anime moves with their own rules.
	- Horizon (Event Horizon): a black hole pulls enemies in and swallows the ones that reach it into a pocket
	  dimension (hidden at the orb, anchored, untargetable; a player sees the void on their own screen). The
	  recast tears a rift where the caster points and spits them out there, launched (the chase can follow).
	- Reaper (Wire Reaper): one press on an enemy plays a whole choreography (Shared.Abilities.Choreo): a wall
	  erupts behind the caster, a kick off it, a cable, a spinning slash pass, a drag through a spark trench and
	  a smash into a second wall.
	- TimeStop (Zero Hour): a dome where time stops. Frozen enemies are anchored; every hit the caster lands on
	  them waits in Core's time queue and they all land, one after another, when time resumes.
	Nothing here teleports a player across the map: the swallowed stay at the orb, only their client shows the
	void (research: streaming and ownership risks).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Choreo = require(ReplicatedStorage.Shared.Abilities.Choreo)
local Core = require(script.Parent.Parent.Core)
local Hit = require(script.Parent.Parent.Hit)
local Hold = require(script.Parent.Parent.Hold)
local Net = require(ReplicatedStorage.Shared.Net)
local ReactionEngine = require(script.Parent.Parent.ReactionEngine)
local Status = require(script.Parent.Parent.Status)

type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

local handlers: { [string]: Handler } = {}

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude
worldParams.RespectCanCollide = true -- invisible markers and effects are not walls

local function worldOnly(ignore: { Instance })
	local list: { Instance } = { Core.entityFolder, Core.enemyFolder }
	for _, item in ignore do
		table.insert(list, item)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	worldParams.FilterDescendantsInstances = list
end

local function fx(cast: Hit.Cast, kit: any, fields: { [string]: any })
	fields.color = kit.colorOf(cast)
	fields.domain = cast.domain
	fields.technique = cast.technique.id
	Core.fx(fields)
end

-- Event Horizon ---------------------------------------------------------------------------------------------------

local PULL_RADIUS = 15
local PULL_TIME = 1.2
local PULL_SPEED = 26 -- studs/s toward the orb, growing as they get closer
local PULL_STEP = 1.6 -- studs per tick a player is shoved toward the orb (their client moves them)
local PULL_TICK = 0.05
local SWALLOW_RADIUS = 6.5
local MAX_SWALLOW = 3
local INSIDE = 3 -- seconds in the pocket (players: INSIDE_PVP)
local INSIDE_PVP = 2
local EXIT_REACH = 60 -- studs from the orb the rift may open
local EJECT = 95 -- studs/s up out of the rift
local SWALLOWED = "Swallowed" -- tag: every client hides the body; Hit and Core skip it

local function swallow(cast: Hit.Cast, kit: any, enemy: Model, data: { [string]: any })
	local root = Core.root(enemy)
	if root == nil then
		return
	end
	local player = Players:GetPlayerFromCharacter(enemy)
	local inside = if player then INSIDE_PVP else INSIDE
	Hit.apply(cast, enemy, 0.35)
	fx(cast, kit, { kind = "HorizonSwallow", target = enemy, position = data.orb })
	root.Anchored = true
	enemy:PivotTo(CFrame.new(data.orb))
	enemy:SetAttribute(SWALLOWED, true)
	CollectionService:AddTag(enemy, SWALLOWED)
	Core.state(enemy).heldUntil = os.clock() + inside + 0.5
	if player then
		Net.fire("Combat.Displace", player, "pocket", { seconds = inside })
	end
	table.insert(data.victims, enemy)
end

-- Spits every swallowed body out at `aim` (clamped to EXIT_REACH and onto open ground), or at the orb.
local function spit(cast: Hit.Cast, kit: any, data: { [string]: any }, aim: Vector3?)
	if data.spat then
		return
	end
	data.spat = true
	local exit = data.orb
	if aim then
		local offset = (aim - data.orb) * Vector3.new(1, 0, 1)
		if offset.Magnitude > EXIT_REACH then
			offset = offset.Unit * EXIT_REACH
		end
		worldOnly({})
		local column = data.orb + offset + Vector3.new(0, 30, 0)
		local ground = workspace:Raycast(column, Vector3.new(0, -90, 0), worldParams)
		if ground then
			local spot = ground.Position + Vector3.new(0, 3.5, 0)
			local blocked = #workspace:GetPartBoundsInBox(CFrame.new(spot), Vector3.new(3, 4, 3)) > 0
			exit = if blocked then exit else spot
		end
	end
	fx(cast, kit, { kind = "HorizonExit", position = exit, from = data.orb })
	for index, enemy in data.victims do
		local root = Core.root(enemy)
		CollectionService:RemoveTag(enemy, SWALLOWED)
		enemy:SetAttribute(SWALLOWED, nil)
		Core.state(enemy).heldUntil = 0
		if root == nil or not Core.alive(enemy) then
			continue
		end
		root.Anchored = false
		enemy:PivotTo(CFrame.new(exit + Vector3.new((index - 2) * 2.5, 0, 0)))
		local player = Players:GetPlayerFromCharacter(enemy)
		if player then
			Net.fire("Combat.Displace", player, "pocketEnd", {})
		end
		Hit.apply(cast, enemy, 0.9)
		Status.launch(enemy, cast.player, EJECT)
	end
end

handlers.Horizon = function(cast, character, _root, aim, context)
	local kit = context.kit
	if context.phase == "Recast" then
		local data = (context.recast :: any).data
		context.closeRecast()
		spit(cast, kit, data, aim)
		return true
	end
	local orb = aim + Vector3.new(0, 3.5, 0)
	local data: { [string]: any } = { victims = {}, orb = orb, spat = false }
	fx(cast, kit, {
		kind = "HorizonOpen",
		caster = character,
		position = orb,
		radius = PULL_RADIUS,
		seconds = PULL_TIME,
	})
	task.spawn(function()
		local ends = os.clock() + PULL_TIME
		while os.clock() < ends and Core.alive(character) do
			task.wait(PULL_TICK)
			for _, enemy in ReactionEngine.enemiesNear(orb, PULL_RADIUS, nil, cast.player) do
				local enemyRoot = Core.root(enemy)
				if enemyRoot and not Core.isBoss(enemy) and not enemy:GetAttribute(SWALLOWED) then
					local toward = (orb - enemyRoot.Position) * Vector3.new(1, 0, 1)
					if toward.Magnitude > 1 and Players:GetPlayerFromCharacter(enemy) then
						Status.shove(enemy, toward.Unit * math.min(PULL_STEP, toward.Magnitude))
					elseif toward.Magnitude > 1 and not enemyRoot.Anchored then
						-- an NPC is dragged in step by step (its humanoid brakes against plain velocity), faster
						-- the nearer it gets
						local speed = PULL_SPEED * (1.6 - math.min(toward.Magnitude / PULL_RADIUS, 1) * 0.8)
						local step = toward.Unit * math.min(speed * PULL_TICK, toward.Magnitude - 0.5)
						enemy:PivotTo(enemy:GetPivot() + step)
					end
				end
			end
		end
		if not Core.alive(character) then
			return
		end
		for _, enemy in ReactionEngine.enemiesNear(orb, SWALLOW_RADIUS, nil, cast.player) do
			if #data.victims >= MAX_SWALLOW then
				break
			end
			if not Core.isBoss(enemy) and not Hold.isHeld(enemy) and not enemy:GetAttribute(SWALLOWED) then
				swallow(cast, kit, enemy, data)
			end
		end
		if #data.victims == 0 then
			fx(cast, kit, { kind = "HorizonClose", position = orb })
			return
		end
		context.openRecast(data)
		local inside = INSIDE
		for _, enemy in data.victims do
			if Players:GetPlayerFromCharacter(enemy) then
				inside = INSIDE_PVP
			end
		end
		task.delay(inside, function()
			if not data.spat then
				context.closeRecast()
				spit(cast, kit, data, nil) -- not aimed in time: they fall back out where they went in
			end
		end)
	end)
	return true
end

-- Wire Reaper ------------------------------------------------------------------------------------------------------

-- A lock-on move needs no aim to land, so its pay-off (a long drag) is paid for with a short reach and a dodge window
local REAPER_REACH = 14 -- studs: the target must be this close
local AIM_PICK = 9 -- an enemy this close to the aim point is the target, else the nearest ahead
local FAR_WALL = 32 -- studs past the target where the second wall rises (a real wall nearer is used instead)
local R = Choreo.REAPER

-- Moves an NPC along its path on the server (anchored, kinematic) from `t0` (server time) to the end.
local function drive(model: Model, path: Choreo.Path, t0: number, seconds: number, onEnd: () -> ())
	local root = Core.root(model)
	if root == nil then
		onEnd()
		return
	end
	root.Anchored = true
	Core.state(model).heldUntil = os.clock() + seconds + 0.3
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local age = workspace:GetServerTimeNow() - t0
		if age >= seconds or root.Parent == nil or not Core.alive(model) then
			connection:Disconnect()
			onEnd()
			return
		end
		model:PivotTo(Choreo.sample(path, age))
	end)
end

-- The target: the enemy nearest the pointer, else the best one ahead, else the nearest one anywhere in reach.
local function pickTarget(player: Player, root: BasePart, aim: Vector3): Model?
	for _, enemy in ReactionEngine.enemiesNear(aim, AIM_PICK, nil, player) do
		local enemyRoot = Core.root(enemy)
		local free = not Core.isBoss(enemy) and not Hold.isHeld(enemy)
		if enemyRoot and free and (enemyRoot.Position - root.Position).Magnitude <= REAPER_REACH then
			return enemy
		end
	end
	local toAim = (aim - root.Position) * Vector3.new(1, 0, 1)
	local look = if toAim.Magnitude > 0.5 then toAim.Unit else root.CFrame.LookVector
	local best, bestScore = nil, -math.huge
	local nearest = nil
	for _, enemy in ReactionEngine.enemiesNear(root.Position, REAPER_REACH, nil, player) do
		local enemyRoot = Core.root(enemy)
		if enemyRoot and not Core.isBoss(enemy) and not Hold.isHeld(enemy) then
			nearest = nearest or enemy -- the list is sorted nearest first
			local offset = (enemyRoot.Position - root.Position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > 0.5 then
				local facing = offset.Unit:Dot(look)
				local score = facing - offset.Magnitude / REAPER_REACH
				if facing > 0.3 and score > bestScore then
					best, bestScore = enemy, score
				end
			end
		end
	end
	return best or nearest
end

Core.castChecks.Reaper = function(player, root, aim)
	if pickTarget(player, root, aim) == nil then
		return `Wire Reaper: no enemy within {REAPER_REACH} studs`
	end
	return nil
end

--[[
	Wire Reaper: one press on an enemy plays the whole choreography (Shared.Abilities.Choreo.REAPER). The server
	picks the geometry and sends it once (fx "Choreo"); the caster's client flies its own body along the caster
	path, an NPC target is driven along its path here, a player target's own client drives itself. Hits land on
	the beats; the caster cannot be hit while it plays.
]]
handlers.Reaper = function(cast, character, root, aim, context)
	local kit = context.kit
	local target = pickTarget(cast.player, root, aim)
	local targetRoot = if target then Core.root(target) else nil
	if target == nil or targetRoot == nil or Core.isBoss(target) or Hold.isHeld(target) then
		Core.notice(cast.player, "Wire Reaper: no enemy in reach")
		return true
	end
	-- counterplay: a target dodging (Shift) as the windup ends slips the cable; the cast is spent
	if Core.state(target).dodgeUntil > os.clock() then
		Core.notice(cast.player, "Wire Reaper: dodged")
		return true
	end
	local flat = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
	local forward = if flat.Magnitude > 0.5 then flat.Unit else kit.flatLook(root, aim)
	worldOnly({ character, target })
	local below = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), worldParams)
	local ground = if below then below.Position.Y else root.Position.Y - R.standY
	-- a real wall in the way ends the drag against it; else a conjured one rises FAR_WALL past the target
	local ahead = workspace:Raycast(targetRoot.Position, forward * (FAR_WALL + 1), worldParams)
	local realWall = ahead ~= nil and ahead.Distance >= 6
	local wallFar = if ahead and realWall
		then ahead.Position + forward * 0.7 -- like a conjured wall's middle: the body is buried in its face
		else targetRoot.Position + forward * FAR_WALL
	local geo: Choreo.Geometry = {
		caster = root.Position,
		target = targetRoot.Position,
		forward = forward,
		ground = ground,
		wallFar = wallFar,
	}
	local t0 = workspace:GetServerTimeNow()
	Core.state(character).dodgeUntil = os.clock() + R.slam + 0.1 -- untouchable while it plays
	Core.fx({
		kind = "Choreo",
		move = "WireReaper",
		caster = character,
		target = target,
		t0 = t0,
		caster0 = geo.caster,
		target0 = geo.target,
		forward = forward,
		ground = ground,
		wallFar = wallFar,
		realWall = realWall,
		color = kit.colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	local victimPlayer = Players:GetPlayerFromCharacter(target)
	if not victimPlayer then
		drive(target, Choreo.reaperVictim(geo), t0, R.ends, function()
			local after = Core.root(target)
			if after and after.Parent then
				after.Anchored = false -- it slid down the wall onto its face: let it lie there
				after.AssemblyLinearVelocity = Vector3.zero
				local humanoid = Core.humanoid(target)
				if humanoid then
					humanoid:ChangeState(Enum.HumanoidStateType.FallingDown)
				end
			end
		end)
	else
		Core.state(target).heldUntil = os.clock() + R.ends
	end
	-- the hits, on the beats
	local function beat(at: number, callback: () -> ())
		task.delay(math.max(at - (workspace:GetServerTimeNow() - t0), 0), function()
			if Core.alive(character) and Core.alive(target) then
				callback()
			end
		end)
	end
	for index = 1, 3 do
		beat(R.spinFrom + 0.05 * index, function()
			Hit.apply(cast, target, 0.18)
		end)
	end
	beat(R.hook, function()
		Hit.apply(cast, target, 0.12)
	end)
	for tick = 1, 4 do
		beat(R.dragFrom + tick * (R.brake - R.dragFrom) / 5, function()
			Hit.apply(cast, target, 0.06)
		end)
	end
	beat(R.slam, function()
		Hit.apply(cast, target, 0.75)
		Core.addStagger(target, 45)
		-- bystanders at the impact are hit by the wall breaking
		for _, other in ReactionEngine.enemiesNear(wallFar, 7, target, cast.player) do
			Hit.apply(cast, other, 0.35)
		end
	end)
	-- the caster's own client flew the path: if it ended somewhere else (lag, cheat), put it at the path's end
	task.delay(R.ends + 0.2, function()
		local here = Core.root(character)
		if here and Core.alive(character) then
			local finish = Choreo.sample(Choreo.reaperCaster(geo), R.ends)
			if (here.Position - finish.Position).Magnitude > 14 then
				character:PivotTo(finish)
			end
		end
	end)
	return true
end

-- Zero Hour --------------------------------------------------------------------------------------------------------

local DOME = 18
local STOP = 2.5
local STOP_PVP = 2
local RESUME_GAP = 0.06 -- seconds between the queued hits landing

handlers.TimeStop = function(cast, character, root, _aim, context)
	local kit = context.kit
	local center = root.Position
	local frozen: { [Model]: boolean } = {}
	local seconds = STOP
	for _, enemy in ReactionEngine.enemiesNear(center, DOME, nil, cast.player) do
		local enemyRoot = Core.root(enemy)
		if enemyRoot and not Core.isBoss(enemy) and not enemyRoot.Anchored then
			frozen[enemy] = true
			enemyRoot.AssemblyLinearVelocity = Vector3.zero
			enemyRoot.Anchored = true
			enemy:SetAttribute("TimeFrozen", cast.player.UserId)
			local player = Players:GetPlayerFromCharacter(enemy)
			if player then
				seconds = STOP_PVP
			end
		end
	end
	for enemy in frozen do
		Core.state(enemy).frozenUntil = os.clock() + seconds
		local player = Players:GetPlayerFromCharacter(enemy)
		if player then
			Net.fire("Combat.Displace", player, "freeze", { seconds = seconds })
		end
	end
	fx(cast, kit, { kind = "TimeStop", caster = character, position = center, radius = DOME, seconds = seconds })
	task.delay(seconds, function()
		fx(cast, kit, { kind = "TimeResume", position = center, radius = DOME })
		for enemy in frozen do
			local enemyRoot = Core.root(enemy)
			if enemyRoot then
				enemyRoot.Anchored = false
			end
			enemy:SetAttribute("TimeFrozen", nil)
			Core.state(enemy).frozenUntil = 0
			-- every hit landed meanwhile lands now, one after another
			for index, hit in Core.takeTimeQueue(enemy) do
				task.delay(index * RESUME_GAP, function()
					if Core.alive(enemy) then
						Core.damage(enemy, hit)
					end
				end)
			end
		end
	end)
	return true
end

return handlers
