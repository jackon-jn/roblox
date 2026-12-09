--!strict
-- Mechanic handlers (Movement): Dash, Fuse, Steer, Charges, Blink, Grapple, Jump, Air, PhaseStep, Recall.
-- Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled (see FrameRunner.Context).
-- Players are moved by their own client (Combat.Move: direction, distance, duration, steer); a direction with a
-- vertical part moves in 3D. Teleports are done here with PivotTo, only to a checked clear standing point.

local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = require(script.Parent.Parent.Core)
local Entities = require(script.Parent.Parent.Entities)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Parent.Hit)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Fuse = require(ReplicatedStorage.Shared.Abilities.Fuse)
local Predict = require(ReplicatedStorage.Shared.Abilities.Predict)
local Net = require(ReplicatedStorage.Shared.Net)
local ReactionEngine = require(script.Parent.Parent.ReactionEngine)
local Status = require(script.Parent.Parent.Status)

type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

-- Per-technique numbers (studs, seconds, fractions).
local PARAMS: { [string]: { [string]: number } } = {
	-- Fuse: eruptions of `radius` every `spacing` studs along the fuse (when: Shared.Abilities.Fuse), each `blast` x
	-- the cast's power; the dash itself hits what it passes through at `contact` x
	["Fire.BlazingStep"] = {
		speed = Predict.Fuse.speed, -- studs/s: about twice a run
		run = Predict.Fuse.run, -- seconds of steered sprint (the client steers with the movement keys or the camera)
		sample = 0.25, -- seconds between two fuse points
		spacing = 5, -- studs between two blasts along the fuse
		maxBlasts = 20,
		radius = 3.5,
		blast = 0.5,
		contact = 0.3,
	},
	["Frost.SkatersPath"] = { distance = 14, time = 0.25, trailLife = 3, laneSpeed = 0.2 },
	["Shadow.VeilStep"] = { distance = 14, time = 0.25 },
	["Force.MomentumDash"] = { distance = 14, time = 0.25, carry = 1 },
	["Illusion.MirrorStep"] = { distance = 14, time = 0.25, conceal = 0.5, decoyLife = 4 },
	["Water.CurrentRide"] = { speed = 28, time = 1.2 },
	["Lightning.Flashstep"] = { distance = 8, time = 0.15 },
	["Metal.MagnetAnchor"] = { dragRadius = 6, drag = 5, pullSpeed = 45 },
	["Beast.PredatorLeap"] = { time = 0.5, height = 6, huntedRange = 1.5, land = 0.85, radius = 4 },
	["Wind.SkyStrike"] = { -- the client predicts this move with the same numbers (Shared.Abilities.Predict)
		up = Predict.SkyDrop.up,
		time = Predict.SkyDrop.time,
		hover = Predict.SkyDrop.hover, -- seconds aiming from above (the client dives by itself at the end)
		reach = Predict.SkyDrop.reach,
		diveSpeed = Predict.SkyDrop.diveSpeed,
		radius = 9,
		coefScale = 1.35,
	},
	["Gravity.Lightfall"] = { rise = 12, float = 1, crash = 0.2, radius = 6, coefScale = 1.35 },
	["Spirit.SpectralStep"] = { distance = 14, time = 0.3 },
}

local FLAT = Vector3.new(1, 0, 1)
local STAND = Vector3.new(0, 3, 0) -- root height above the ground it stands on
local CONTACT = Frames.byId.Dash.radius
local LAG = 0.35 -- the server sees the caster's own movement this much later (measured in Studio: about 0.25 s)

-- Spectral Step: the caster and the enemies near the path stop colliding with each other for the step.
local PHASING, PHASED = "CombatPhasing", "CombatPhased"
PhysicsService:RegisterCollisionGroup(PHASING)
PhysicsService:RegisterCollisionGroup(PHASED)
PhysicsService:CollisionGroupSetCollidable(PHASING, PHASED, false)

local worldParams = RaycastParams.new() -- the world only: no characters, enemies or combat entities
worldParams.FilterType = Enum.RaycastFilterType.Exclude
local enemyOverlap = OverlapParams.new() -- enemies only, for the contact check of a moving caster
enemyOverlap.FilterType = Enum.RaycastFilterType.Include
enemyOverlap.FilterDescendantsInstances = { Core.enemyFolder }
table.insert(Core.fightersChanged, function()
	enemyOverlap.FilterDescendantsInstances = Core.targetRoots()
end)
local spotParams = OverlapParams.new()
spotParams.FilterType = Enum.RaycastFilterType.Exclude
spotParams.RespectCanCollide = true

local function worldOnly(character: Model)
	local ignore: { Instance } = { character, Core.entityFolder, Core.enemyFolder }
	worldParams.FilterDescendantsInstances = ignore
	spotParams.FilterDescendantsInstances = ignore
end

local function fx(cast: Hit.Cast, kit: any, fields: { [string]: any })
	fields.color = kit.colorOf(cast)
	fields.domain = cast.domain
	fields.technique = cast.technique.id
	Core.fx(fields)
end

--[[
	How far the caster can travel along a flat direction: stops 2 studs before a wall, and before the ground ends.
]]
local function clearDistance(character: Model, from: Vector3, direction: Vector3, distance: number): number
	worldOnly(character)
	local wall = workspace:Raycast(from, direction * distance, worldParams)
	local reach = if wall then math.max(0, (wall.Position - from).Magnitude - 2) else distance
	local down = Vector3.new(0, -40, 0)
	while reach > 2 and workspace:Raycast(from + direction * reach + Vector3.new(0, 2, 0), down, worldParams) == nil do
		reach -= 2
	end
	return reach
end

-- The ground point at a position if a character fits standing there, else nil.
local function standingPoint(position: Vector3): Vector3?
	local ground = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -16, 0), worldParams)
	if ground == nil then
		return nil
	end
	local box = CFrame.new(ground.Position + Vector3.new(0, 3.3, 0))
	if #workspace:GetPartBoundsInBox(box, Vector3.new(3, 5, 3), spotParams) > 0 then
		return nil
	end
	return ground.Position
end

--[[
	Where a teleport toward `to` may land: a clear standing point with no wall between it and `from`. Steps back
	toward `from` 2 studs at a time unless `exact`. Nil when there is no such point.
	ponytail: the fit check sees parts only, not Terrain; add a terrain read if blinks end inside hills.
]]
local function teleportPoint(character: Model, from: Vector3, to: Vector3, exact: boolean?): Vector3?
	worldOnly(character)
	local offset = to - from
	local steps = if exact or offset.Magnitude < 0.1 then 0 else math.floor(offset.Magnitude / 2)
	for step = 0, steps do
		local point = standingPoint(if step == 0 then to else to - offset.Unit * (step * 2))
		if point and workspace:Raycast(from, point + STAND - from, worldParams) == nil then
			return point
		end
	end
	return nil
end

local function teleport(cast: Hit.Cast, kit: any, character: Model, root: BasePart, point: Vector3)
	fx(cast, kit, { kind = "Ring", position = root.Position, radius = 3 })
	character:PivotTo(CFrame.new(point + STAND) * root.CFrame.Rotation)
	fx(cast, kit, { kind = "Ring", position = point + STAND, radius = 3 })
end

--[[
	Asks the caster's client to move, and calls onTouch once for each enemy the caster comes within reach of
	while moving (checked here on the server, for `watch` seconds, default the move time).
]]
local function travel(
	cast: Hit.Cast,
	character: Model,
	root: BasePart,
	direction: Vector3,
	distance: number,
	duration: number,
	onTouch: (enemy: Model) -> (),
	steer: boolean?,
	watch: number?,
	stop: boolean?, -- brake at the end even going up
	quiet: boolean? -- the caster's client predicted this move: only watch for contacts
)
	if not quiet then
		Net.fire("Combat.Move", cast.player, direction, distance, duration, steer == true, stop == true)
	end
	local touched: { [Model]: boolean } = {}
	local finishAt = os.clock() + (watch or duration) + LAG
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if os.clock() > finishAt or not Core.alive(character) then
			connection:Disconnect()
			return
		end
		-- a spatial query around the caster, not a walk over every enemy in the game each frame
		for _, part in workspace:GetPartBoundsInRadius(root.Position, CONTACT, enemyOverlap) do
			local enemy = Core.modelFromPart(part)
			if enemy and not touched[enemy] and Core.alive(enemy) and Core.hostileTo(cast.player, enemy) then
				touched[enemy] = true
				onTouch(enemy)
			end
		end
	end)
end

-- Skater's Path: allies standing on the lane (within 3 studs of the dash line) move faster while it lasts.
local function speedLane(kit: any, from: Vector3, direction: Vector3, length: number, life: number, boost: number)
	task.spawn(function()
		local finish = os.clock() + life
		while os.clock() < finish do
			for _, ally in kit.allies(from + direction * (length / 2), length / 2 + 3) do
				local offset = ((Core.root(ally) :: BasePart).Position - from) * FLAT
				local along = math.clamp(offset:Dot(direction), 0, length)
				if (offset - direction * along).Magnitude <= 3 then
					Status.boostFor(ally, boost, 0.6)
				end
			end
			task.wait(0.25)
		end
	end)
end

local function setGroup(model: Model, group: string, duration: number)
	local parts = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CollisionGroup == "Default" then
			part.CollisionGroup = group
			table.insert(parts, part)
		end
	end
	task.delay(duration, function()
		for _, part in parts do
			if part.CollisionGroup == group then
				part.CollisionGroup = "Default"
			end
		end
	end)
end

local handlers: { [string]: Handler } = {}

-- Blazing Step (trail), Skater's Path (ice lane), Veil Step (conceal), Momentum Dash (carry), Mirror Step (decoy).
function handlers.Dash(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit, options = context.kit, cast.options
	local start = root.Position
	local direction = kit.flatLook(root, aim)
	local distance = clearDistance(character, start, direction, p.distance)
	local carried = false
	travel(cast, character, root, direction, distance, p.time, function(enemy)
		Hit.apply(cast, enemy)
		if p.carry and not carried then
			carried = true -- bulldoze: the first enemy hit is shoved along the rest of the dash
			Status.shove(enemy, direction * math.max(distance - ((root.Position - start) * FLAT).Magnitude, 0))
		end
	end)
	if options.trail then
		local trailCast = table.clone(cast)
		trailCast.coef = cast.coef * 0.5
		for step = 1, 3 do
			Entities.field(trailCast, start + direction * (distance * step / 3), 2.5, p.trailLife, "Trail")
		end
		if p.laneSpeed then
			speedLane(kit, start, direction, distance, p.trailLife, p.laneSpeed)
		end
	end
	if options.decoy then
		Entities.decoy(cast.player, start, p.decoyLife)
		local state = Core.state(character)
		state.ambushUntil = math.max(state.ambushUntil, os.clock() + 1) -- Illusion Devoted: hit out of a decoy swap
	end
	local hidden = options.conceal or p.conceal
	if hidden then
		kit.conceal(character, hidden)
	end
	return true
end

--[[
	Blazing Step ("Matchstrike"): a 4.5 s fire sprint the player steers, laying a fuse along the path that everyone
	sees as a burning line. The recast is the match strike: the caster skids to a stop with their back to the line
	and stamps a heel (Fuse.STRIKE seconds, played by the clients), a spark races the fuse from the caster's end and
	the blasts fall after it like dominoes toward the far end. Not set off in time, the fuse burns down by itself.
	The line is sampled here from the caster's real position, never sent by the client; the blast points and times
	are planned here (Shared.Abilities.Fuse) and sent once (fx "Choreo") for the clients to draw.
]]
function handlers.Fuse(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit = context.kit
	local window = Mechanics.byId.Fuse.recastWindow or p.run + 2
	local opened = os.clock()
	local maxStep = p.speed * p.sample * 1.5 + 2 -- the client owns its position: no sample jumps further
	-- adds where the caster stands now to the fuse, and shows the new piece
	local function sample(data: { [string]: any })
		local previous = data.points[#data.points]
		local at = kit.groundBelow(root.Position, character)
		local step = at - previous
		if step.Magnitude > maxStep then
			at = previous + step.Unit * maxStep
		end
		if step.Magnitude > 0.5 then
			table.insert(data.points, at)
			fx(cast, kit, {
				kind = "Beam",
				caster = character,
				from = previous,
				to = at,
				telegraph = true,
				duration = math.max(data.opened + window - os.clock(), 0.2),
				segment = #data.points - 1, -- 1 = a new fuse begins
			})
		end
	end
	-- `struck`: the caster set it off (the heel strike plays first); else it burnt down by itself
	local function blow(data: { [string]: any }, struck: boolean)
		if data.blown then
			return
		end
		data.blown = true
		local strike = if struck then Fuse.STRIKE else 0
		local nodes, times = Fuse.plan(data.points, p.spacing, p.maxBlasts, strike)
		if nodes == nil then
			return
		end
		local blastCast = table.clone(cast)
		blastCast.coef = cast.coef * p.blast
		fx(cast, kit, {
			kind = "Choreo",
			move = "Matchstrike",
			caster = character,
			t0 = workspace:GetServerTimeNow(),
			struck = struck,
			points = data.points,
			nodes = nodes,
			times = times,
			radius = p.radius,
		})
		for index, point in nodes do
			task.delay(times[index], kit.burst, blastCast, point, p.radius)
		end
	end
	if context.phase == "Recast" then
		local data = (context.recast :: any).data
		context.closeRecast()
		if not data.blown then
			if not data.stopped and Core.alive(character) then
				sample(data) -- the fuse reaches the caster's heel
			end
			data.stopped = true
			-- the strike ends the sprint: a tiny braking move replaces the steered one on the caster's client
			-- (their client then plays the skid itself)
			Net.fire("Combat.Move", cast.player, kit.flatLook(root, aim), 0.5, 0.05, false)
		end
		blow(data, true)
		return true
	end
	local direction = kit.flatLook(root, aim)
	local contactCast = table.clone(cast)
	contactCast.coef = cast.coef * p.contact
	travel(cast, character, root, direction, p.speed * p.run, p.run, function(enemy)
		Hit.apply(contactCast, enemy)
	end, true, nil, nil, context.predicted)
	local data = {
		points = { kit.groundBelow(root.Position, character) },
		opened = opened,
		blown = false,
		stopped = false,
	}
	context.openRecast(data)
	task.spawn(function()
		local finish = opened + p.run + LAG
		while os.clock() < finish and not data.stopped and not data.blown and Core.alive(character) do
			task.wait(p.sample)
			if not data.stopped and not data.blown then
				sample(data)
			end
		end
	end)
	-- not set off in time: the fuse burns down and goes off by itself
	task.delay(window, function()
		if not data.blown and Core.alive(character) then
			blow(data, false)
		end
	end)
	return true
end

-- Current Ride: a surf the player steers; wets enemies touched.
function handlers.Steer(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	travel(cast, character, root, context.kit.flatLook(root, aim), p.speed * p.time, p.time, function(enemy)
		Hit.apply(cast, enemy)
	end, true)
	if cast.options.speedBoost then
		task.delay(p.time, Status.boostFor, character, cast.options.speedBoost, 2)
	end
	return true
end

-- Flashstep: two very short dashes; the second is the recast.
function handlers.Charges(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local direction = context.kit.flatLook(root, aim)
	local distance = clearDistance(character, root.Position, direction, p.distance)
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 2 })
	travel(cast, character, root, direction, distance, p.time, function(enemy)
		Hit.apply(cast, enemy)
	end)
	if context.phase == "Recast" then
		context.closeRecast()
	else
		context.openRecast()
	end
	return true
end

-- Space Blink: instant teleport to a clear point, a ring at both ends.
function handlers.Blink(cast, character, root, aim, context)
	local point = teleportPoint(character, root.Position, aim)
	if point then
		teleport(cast, context.kit, character, root, point)
	else
		Core.notice(cast.player, "No clear space to blink to")
	end
	return true
end

-- Magnet Anchor: throw an anchor; the recast pulls the caster to it and drags nearby enemies toward it.
function handlers.Grapple(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	if context.phase == "Recast" then
		local anchor: BasePart = context.recast.data.part
		context.closeRecast()
		if anchor.Parent == nil then
			return true
		end
		local position = anchor.Position
		anchor:Destroy()
		fx(cast, context.kit, { kind = "Beam", from = root.Position, to = position })
		local offset = (position - root.Position) * FLAT
		if offset.Magnitude > 3 then
			local distance = clearDistance(character, root.Position, offset.Unit, offset.Magnitude - 2)
			Net.fire("Combat.Move", cast.player, offset.Unit, distance, math.max(0.15, distance / p.pullSpeed), false)
		end
		local drag = p.drag * (1 + Core.mod(cast.player, "displacement"))
		for _, enemy in ReactionEngine.enemiesNear(position + Vector3.new(0, 2, 0), p.dragRadius, nil, cast.player) do
			local toAnchor = (position - (Core.root(enemy) :: BasePart).Position) * FLAT
			Status.shove(enemy, toAnchor.Unit * math.min(toAnchor.Magnitude, drag))
		end
		return true
	end
	local part = Instance.new("Part")
	part.Name = "GrappleAnchor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(1.5, 1.5, 1.5)
	part.Position = aim + Vector3.new(0, 1, 0)
	part.Color = context.kit.colorOf(cast)
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute("OwnerId", cast.player.UserId)
	part:SetAttribute("EntityKind", "GrappleAnchor")
	part.Parent = Core.entityFolder
	Debris:AddItem(part, Mechanics.byId.Grapple.recastWindow or 4)
	fx(cast, context.kit, { kind = "Beam", from = root.Position, to = part.Position })
	context.openRecast({ part = part })
	return true
end

-- Predator Leap: leap to the aim point (+50% range onto a Hunted enemy in the aim direction), hit on landing.
function handlers.Jump(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit = context.kit
	local range = Frames.byId.Dash.range
	local start = root.Position
	local look = kit.flatLook(root, aim)
	local target = aim
	if ((aim - start) * FLAT).Magnitude > range - 2 then
		for _, enemy in ReactionEngine.enemiesNear(start, range * p.huntedRange, nil, cast.player) do
			local offset = ((Core.root(enemy) :: BasePart).Position - start) * FLAT
			if Status.has(enemy, "Hunted") and offset.Magnitude > range and offset.Unit:Dot(look) > 0.95 then
				target = start + offset - offset.Unit * 3
				look = offset.Unit
				break
			end
		end
	end
	local distance = clearDistance(character, start, look, ((target - start) * FLAT).Magnitude)
	local landing = kit.groundBelow(start + look * distance, character)
	fx(cast, kit, { kind = "Telegraph", position = landing, radius = p.radius, duration = p.land })
	-- up and forward for the first half, then forward only: gravity brings the caster down
	local rise = look * (distance / 2) + Vector3.new(0, p.height, 0)
	Net.fire("Combat.Move", cast.player, rise.Unit, rise.Magnitude, p.time / 2, false)
	task.delay(p.time / 2, Net.fire, "Combat.Move", cast.player, look, distance / 2, p.time / 2, false)
	task.delay(p.land, function()
		if Core.alive(character) then
			for _, enemy in ReactionEngine.enemiesNear(root.Position, p.radius, nil, cast.player) do
				Hit.apply(cast, enemy)
			end
		end
	end)
	return true
end

-- Sky Strike: launch up and forward, lifting enemies touched. Lightfall: float up, then crash down at the aim.
function handlers.Air(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit = context.kit
	if p.float == nil then
		local look = kit.flatLook(root, aim)
		local launch = look * clearDistance(character, root.Position, look, p.forward) + Vector3.new(0, p.up, 0)
		travel(cast, character, root, launch.Unit, launch.Magnitude, p.time, function(enemy)
			Hit.apply(cast, enemy)
		end, false, p.watch)
		return true
	end
	Net.fire("Combat.Move", cast.player, Vector3.yAxis, p.rise, p.float, false)
	fx(cast, kit, { kind = "Telegraph", position = aim, radius = p.radius, duration = p.float + p.crash })
	task.delay(p.float, function()
		if not Core.alive(character) then
			return
		end
		local dive = aim + STAND - root.Position
		Net.fire("Combat.Move", cast.player, dive.Unit, dive.Magnitude, p.crash, false)
		task.delay(p.crash + LAG, function()
			if not Core.alive(character) then
				return
			end
			local landed = kit.groundBelow(root.Position, character)
			fx(cast, kit, { kind = "Blast", position = landed, radius = p.radius })
			for _, enemy in ReactionEngine.enemiesNear(landed, p.radius, nil, cast.player) do
				Hit.apply(cast, enemy, p.coefScale)
			end
		end)
	end)
	return true
end

--[[
	Sky Strike: shoot straight up (what stands there is lifted) and hang in the sky with a bird's-eye view; the
	caster's client shows a circle on the ground (Fx SkyAim) and the recast dive-bombs it: a slam that launches
	what it hits, which the chase can follow.
]]
function handlers.SkyDrop(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit = context.kit
	if context.phase == "Recast" then
		context.closeRecast();
		(context.recast :: any).data.dived = true
		local offset = (aim - root.Position) * FLAT
		if offset.Magnitude > p.reach then
			offset = offset.Unit * p.reach
		end
		-- the ground straight under the (clamped) circle, looked for from the caster's height down: the caster is
		-- far above it, so a short ground check from their height would find nothing and dive sideways or up
		worldOnly(character)
		local column = root.Position + offset
		local hit = workspace:Raycast(column, Vector3.new(0, -(p.up + 60), 0), worldParams)
		local landing = if hit then hit.Position else Vector3.new(column.X, aim.Y, column.Z)
		local dive = landing + STAND - root.Position
		local seconds = math.clamp(dive.Magnitude / p.diveSpeed, 0.15, 0.5)
		Core.state(character).dodgeUntil = os.clock() + seconds
		if not context.predicted then -- a predicting client is already diving at its own circle
			Net.fire("Combat.Move", cast.player, dive.Unit, dive.Magnitude, seconds, false)
		end
		fx(cast, kit, { kind = "Telegraph", position = landing, radius = p.radius, duration = seconds })
		task.delay(seconds + LAG * 0.5, function()
			if not Core.alive(character) then
				return
			end
			Core.fx({
				kind = "Slam",
				caster = character,
				position = landing,
				color = kit.colorOf(cast),
				domain = cast.domain,
			})
			for _, enemy in ReactionEngine.enemiesNear(landing, p.radius, nil, cast.player) do
				Hit.apply(cast, enemy, p.coefScale) -- Sky Strike's options lift: the slam launches them
			end
		end)
		return true
	end
	-- straight up, then hang still while the player aims (a near-zero upward move holds the body in place)
	worldOnly(character)
	local ceiling = workspace:Raycast(root.Position, Vector3.new(0, p.up + 3, 0), worldParams)
	local up = if ceiling then math.max(ceiling.Distance - 4, 0) else p.up
	local flight = { dived = false }
	travel(cast, character, root, Vector3.yAxis, up, p.time, function(enemy)
		Hit.apply(cast, enemy)
	end, false, nil, true, context.predicted) -- stops dead at the top
	task.delay(p.time, function()
		if Core.alive(character) and not flight.dived and not context.predicted then
			Net.fire("Combat.Move", cast.player, Vector3.yAxis, 0.01, p.hover, false)
		end
	end)
	Core.fx({
		kind = "SkyAim",
		caster = character,
		rise = p.time,
		seconds = p.hover,
		reach = p.reach,
		radius = p.radius,
		technique = cast.technique.id,
		color = kit.colorOf(cast),
	})
	context.openRecast(flight)
	return true
end

-- Spectral Step: a dash that passes through enemies and marks them; projectiles cannot hit the caster meanwhile.
function handlers.PhaseStep(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local direction = context.kit.flatLook(root, aim)
	local distance = clearDistance(character, root.Position, direction, p.distance)
	local window = p.time + LAG + Core.mod(cast.player, "phaseSeconds") -- Spirit Devoted
	setGroup(character, PHASING, window)
	for _, enemy in ReactionEngine.enemiesNear(root.Position, distance + 6, nil, cast.player) do
		setGroup(enemy, PHASED, window)
	end
	-- For enemy projectiles (none exist yet): they must skip a target whose phaseUntil is in the future.
	local phaseUntil = os.clock() + window;
	(Core.state(character) :: any).phaseUntil = phaseUntil
	character:SetAttribute("Phasing", true)
	task.delay(window, function()
		if (Core.state(character) :: any).phaseUntil == phaseUntil then
			character:SetAttribute("Phasing", nil)
		end
	end)
	travel(cast, character, root, direction, distance, p.time, function(enemy)
		Hit.apply(cast, enemy)
	end)
	return true
end

-- Time Anchor: the cast drops an anchor where the caster stands; the recast returns the caster to it.
function handlers.Recall(cast, character, root, _aim, context)
	if context.phase == "Recast" then
		context.closeRecast()
		local anchor = Entities.takeAnchor(cast.player)
		-- the anchor may have been built over since it was set: stand there only if the spot is still clear
		-- (checked from the anchor itself, so walls between the caster and the anchor do not matter)
		local point = if anchor then teleportPoint(character, anchor + STAND, anchor, true) else nil
		if anchor and point == nil then
			Core.notice(cast.player, "The anchor is blocked")
		elseif point then
			teleport(cast, context.kit, character, root, point)
			local energy = character:GetAttribute("Energy")
			if Core.perk(cast.player, "RecallEnergy") and type(energy) == "number" then
				character:SetAttribute("Energy", math.min(100, energy + 10)) -- Time Devoted
			end
		end
		return true
	end
	local window = Mechanics.byId.Recall.recastWindow or 12
	Entities.setAnchor(cast.player, context.kit.groundBelow(root.Position, character), window)
	context.openRecast()
	return true
end

-- FrameRunner registers every plain key of this table as a handler; helpers for the other mechanic modules sit
-- behind __index so they are not mistaken for one.
return setmetatable(handlers, { __index = { teleportPoint = teleportPoint, LAG = LAG } })
