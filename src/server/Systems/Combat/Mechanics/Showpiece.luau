--!strict
--[[
	Showpiece mechanics (docs/SHOWPIECES.md): interactive anime moves with their own rules.
	- Horizon (Event Horizon): a black hole pulls enemies in and swallows the ones that reach it into a pocket
	  dimension (hidden at the orb, anchored, untargetable; a player sees the void on their own screen). The
	  recast tears a rift where the caster points and spits them out there, launched (the chase can follow).
	- Drag (Ground Drag): lunge, pin the first enemy touched face-down, and drag it where the caster steers,
	  bowling other enemies over; the recast flings it (launched), a wall ends it in a wall slam.
	- TimeStop (Zero Hour): a dome where time stops. Frozen enemies are anchored; every hit the caster lands on
	  them waits in Core's time queue and they all land, one after another, when time resumes.
	Nothing here teleports a player across the map: the swallowed stay at the orb, only their client shows the
	void (research: streaming and ownership risks).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

-- Ground Drag -----------------------------------------------------------------------------------------------------

local LUNGE = 12
local LUNGE_TIME = 0.22
local CATCH = 5 -- studs: the first enemy this close to the caster during the lunge is pinned
local DRAG_TIME = 1.5
local DRAG_SPEED = 42
local BOWL_RADIUS = 4.5
local WALL_REACH = 4.5

local function stopRunning(cast: Hit.Cast, look: Vector3)
	Net.fire("Combat.Move", cast.player, look, 0.5, 0.05, false) -- a tiny braking move replaces the sprint
end

local function fling(cast: Hit.Cast, data: { [string]: any }, strong: boolean)
	if data.done then
		return
	end
	data.done = true
	local target: Model = data.target
	if data.handle then
		Hold.release(data.handle, data.look * (if strong then 60 else 30))
	end
	stopRunning(cast, data.look)
	Hit.apply(cast, target, if strong then 1 else 0.6)
	Status.launch(target, cast.player, if strong then 90 else 60)
	Core.fx({ kind = "DragFling", caster = cast.player.Character, target = target, strong = strong })
end

handlers.Drag = function(cast, character, root, aim, context)
	local kit = context.kit
	if context.phase == "Recast" then
		local data = (context.recast :: any).data
		context.closeRecast()
		fling(cast, data, true)
		return true
	end
	local look = kit.flatLook(root, aim)
	local data: { [string]: any } = { done = false, look = look }
	Net.fire("Combat.Move", cast.player, look, LUNGE, LUNGE_TIME, false)
	fx(cast, kit, { kind = "DragLunge", caster = character, direction = look })
	task.spawn(function()
		-- the server sees the lunge late: watch a little longer than it lasts
		local deadline = os.clock() + LUNGE_TIME + 0.35
		local target: Model? = nil
		while os.clock() < deadline and Core.alive(character) and target == nil do
			task.wait()
			for _, enemy in ReactionEngine.enemiesNear(root.Position, CATCH, nil, cast.player) do
				if not Core.isBoss(enemy) then
					target = enemy
					break
				end
			end
		end
		if target == nil then
			return
		end
		local pinned = target :: Model
		data.target = pinned
		Hit.apply(cast, pinned, 0.4)
		data.handle = Hold.grab(character, pinned, DRAG_TIME + 0.2, Vector3.new(0, -2.3, -3.2))
		if data.handle == nil then
			return -- too heavy to drag (a boss, armored): the lunge just hit it
		end
		fx(cast, kit, { kind = "DragPin", caster = character, target = pinned })
		Net.fire("Combat.Move", cast.player, look, DRAG_SPEED * DRAG_TIME, DRAG_TIME, true) -- steer the drag
		context.openRecast(data)
		local bowled: { [Model]: boolean } = { [pinned] = true }
		local ends = os.clock() + DRAG_TIME
		local nextTick = 0
		while os.clock() < ends and not data.done and Core.alive(character) and Core.alive(pinned) do
			task.wait(0.1)
			local pinnedRoot = Core.root(pinned)
			if pinnedRoot == nil then
				break
			end
			local heading = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
			if heading.Magnitude > 1 then
				data.look = heading.Unit
			end
			Core.fx({ kind = "DragTrail", position = pinnedRoot.Position, direction = data.look })
			if os.clock() >= nextTick then
				nextTick = os.clock() + 0.3
				Hit.apply(cast, pinned, 0.12)
			end
			for _, other in ReactionEngine.enemiesNear(pinnedRoot.Position, BOWL_RADIUS, pinned, cast.player) do
				if not bowled[other] then
					bowled[other] = true -- bowled over by the body being dragged through them
					Hit.apply(cast, other, 0.5)
					Status.launch(other, cast.player, 60)
				end
			end
			-- a wall ahead: the drag ends with the body slammed into it
			worldOnly({ character, pinned })
			local wall = workspace:Raycast(root.Position, data.look * WALL_REACH, worldParams)
			if wall then
				data.done = true
				Hold.release(data.handle, nil)
				stopRunning(cast, data.look)
				Hit.apply(cast, pinned, 1)
				Core.addStagger(pinned, 40)
				Core.fx({
					kind = "WallSlam",
					position = wall.Position,
					normal = wall.Normal,
					color = kit.colorOf(cast),
					delay = 0,
				})
				context.closeRecast()
				break
			end
		end
		if not data.done then
			context.closeRecast()
			fling(cast, data, false) -- not flung in time: a weaker toss at the end of the drag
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
