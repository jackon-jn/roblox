--!strict
-- Server-simulated projectiles: one Heartbeat loop moves every bolt with a stepped Spherecast. Clients draw the
-- bolt from a single spawn message and remove it on the end message; positions are never streamed.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Core = require(script.Parent.Core)

export type Bolt = {
	id: number,
	owner: Player?, -- the caster (PvP: a bolt hits only enemies and its owner's opponents)
	position: Vector3,
	velocity: Vector3,
	radius: number,
	remaining: number,
	pierce: number,
	hit: { [Model]: boolean },
	onHit: (target: Model, position: Vector3, index: number) -> (),
	onEnd: ((position: Vector3) -> ())?,
	hits: number,
	color: Color3,
	style: { [string]: any },
	phase: boolean, -- ignores world geometry
	wallBounces: number,
	enemyBounces: number,
	homing: number, -- turn rate in radians per second toward the nearest enemy (0 = straight)
	returnTo: BasePart?, -- boomerang: flies back to this part when the outbound leg ends
	returning: boolean,
	lastFx: number,
	fxDirection: Vector3,
	homingTarget: BasePart?, -- the enemy root a homing bolt is turning toward
	nextRetarget: number, -- when it next looks for the nearest enemy (HOMING_RETARGET apart)
}

-- Everything Projectiles.launch accepts. Only the first block is required.
export type Spec = {
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	color: Color3,
	style: { [string]: any }, -- domain / technique tags the client uses to pick the effect
	onHit: (target: Model, position: Vector3, index: number) -> (),

	onEnd: ((position: Vector3) -> ())?,
	pierce: number?, -- passes through this many extra enemies
	phase: boolean?, -- passes through walls
	wallBounces: number?, -- reflects off world geometry this many times
	enemyBounces: number?, -- after a hit, jumps to the nearest enemy not hit yet, this many times
	homing: number?, -- turn rate (radians per second) toward the nearest enemy
	returnTo: BasePart?, -- boomerang: returns to this part and can hit again on the way back
	ignore: { [Model]: boolean }?, -- enemies this bolt never hits (split shards skip the first target)
	fake: boolean?, -- drawn like a real bolt but never hits (onHit is not called)
	owner: Player?, -- the caster: their class bonus (Lightning Attuned) makes the bolt fly faster
}

local Projectiles = {}

local MAX_LIVE = 200
local BOUNCE_RANGE = 16
local HOMING_RANGE = 45
local HOMING_RETARGET = 1 / 8 -- seconds between target searches of a homing bolt (it still steers every frame)
local FX_INTERVAL = 0.12 -- curved bolts re-send their heading at most this often
local live: { Bolt } = {}
local nextId = 0
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
local phaseParams = RaycastParams.new() -- phase bolts only ever touch enemies
phaseParams.FilterType = Enum.RaycastFilterType.Include
phaseParams.FilterDescendantsInstances = { Core.enemyFolder }
table.insert(Core.fightersChanged, function()
	phaseParams.FilterDescendantsInstances = Core.targetRoots()
end)

-- Bolts pass through players, except PvP fighters (a fighter not hostile to the bolt's owner is flown through).
local function refreshFilter()
	local exclude: { Instance } = { Core.entityFolder }
	for _, player in Players:GetPlayers() do
		if player.Character and not Core.isTarget(player.Character) then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
end

-- Tells clients where the bolt is and where it is heading. Re-sending an id redirects the drawn bolt.
local function sendFx(bolt: Bolt, extra: { [string]: any }?)
	local fx: { [string]: any } = {
		kind = "Bolt",
		id = bolt.id,
		origin = bolt.position,
		direction = bolt.velocity.Unit,
		speed = bolt.velocity.Magnitude,
		range = bolt.remaining,
		size = bolt.radius * 1.6,
		color = bolt.color,
		domain = bolt.style.domain,
		technique = bolt.style.technique,
	}
	if extra then
		for key, value in extra do
			fx[key] = value
		end
	end
	bolt.lastFx = os.clock()
	bolt.fxDirection = fx.direction
	Core.fx(fx)
end

local function finish(bolt: Bolt, index: number, position: Vector3)
	Core.fx({ kind = "BoltEnd", id = bolt.id, position = position })
	if bolt.onEnd then
		bolt.onEnd(position)
	end
	local last = #live
	live[index] = live[last]
	live[last] = nil
end

local function nearestEnemy(bolt: Bolt, range: number): BasePart?
	local best, bestDistance = nil, range
	for _, model in Core.combatants() do
		if not bolt.hit[model] and Core.hostileTo(bolt.owner, model) and Core.alive(model) then
			local root = Core.root(model)
			local distance = if root then (root.Position - bolt.position).Magnitude else math.huge
			if root and distance < bestDistance then
				best, bestDistance = root, distance
			end
		end
	end
	return best
end

-- Turns the bolt toward a point, keeping its speed. The turn is sideways (yaw) by at most `maxAngle` radians;
-- climb and dive follow the target directly, so a target behind the bolt never steers it into the ground.
local function steer(bolt: Bolt, toward: Vector3, maxAngle: number)
	local offset = toward - bolt.position
	if offset.Magnitude < 0.1 then
		return
	end
	local current = bolt.velocity.Unit
	local wanted = offset.Unit
	local yaw = math.atan2(current.X, current.Z)
	local delta = (math.atan2(wanted.X, wanted.Z) - yaw + math.pi) % (2 * math.pi) - math.pi
	yaw += math.clamp(delta, -maxAngle, maxAngle)
	local flat = math.sqrt(1 - wanted.Y * wanted.Y)
	bolt.velocity = Vector3.new(math.sin(yaw) * flat, wanted.Y, math.cos(yaw) * flat) * bolt.velocity.Magnitude
end

-- Boomerang: the outbound leg is over, fly back to the thrower and allow every enemy to be hit again.
local function turnBack(bolt: Bolt): boolean
	local home = bolt.returnTo
	if home == nil or bolt.returning or home.Parent == nil then
		return false
	end
	bolt.returning = true
	bolt.hit = {}
	bolt.hits = 0
	local offset = home.Position - bolt.position
	bolt.remaining = offset.Magnitude + 30
	if offset.Magnitude > 0.1 then
		bolt.velocity = offset.Unit * bolt.velocity.Magnitude
	end
	sendFx(bolt)
	return true
end

local function curve(bolt: Bolt, dt: number)
	if bolt.returning then
		local home = bolt.returnTo
		if home and home.Parent then
			steer(bolt, home.Position, math.pi)
		end
	elseif bolt.homing > 0 then
		local now = os.clock()
		if now >= bolt.nextRetarget then
			bolt.nextRetarget = now + HOMING_RETARGET
			bolt.homingTarget = nearestEnemy(bolt, HOMING_RANGE)
		end
		local target = bolt.homingTarget
		if target and target.Parent then
			steer(bolt, target.Position, bolt.homing * dt)
		end
	else
		return
	end
	if os.clock() - bolt.lastFx >= FX_INTERVAL and bolt.fxDirection:Dot(bolt.velocity.Unit) < 0.999 then
		sendFx(bolt)
	end
end

-- Flies on through whatever was touched, staying on the flight line (the contact point can be far off it).
local function passThrough(bolt: Bolt, distance: number)
	bolt.remaining -= distance + 0.5
	bolt.position += bolt.velocity.Unit * (distance + 0.5)
end

local function step(dt: number)
	for index = #live, 1, -1 do
		local bolt = live[index]
		if bolt.remaining <= 0 then
			if not turnBack(bolt) then
				finish(bolt, index, bolt.position)
			end
			continue
		end
		curve(bolt, dt)
		local home = bolt.returnTo
		if
			bolt.returning and (home == nil or home.Parent == nil or (home.Position - bolt.position).Magnitude < 2.5)
		then
			finish(bolt, index, bolt.position)
			continue
		end
		local travel = math.min(bolt.velocity.Magnitude * dt, bolt.remaining)
		local direction = bolt.velocity.Unit * travel
		local result =
			workspace:Spherecast(bolt.position, bolt.radius, direction, if bolt.phase then phaseParams else params)
		if result == nil then
			bolt.position += direction
			bolt.remaining -= travel
			continue
		end
		local model = Core.modelFromPart(result.Instance)
		local fair = model ~= nil and (Core.isEnemy(model) or Core.hostileTo(bolt.owner, model))
		if model and fair and not bolt.hit[model] then
			bolt.hit[model] = true
			bolt.hits += 1
			bolt.nextRetarget = 0 -- a homing bolt that flies on picks a new target at once
			bolt.onHit(model, result.Position, bolt.hits)
			if bolt.enemyBounces > 0 then
				local nextTarget = nearestEnemy(bolt, BOUNCE_RANGE)
				if nextTarget then
					bolt.enemyBounces -= 1
					bolt.position = result.Position
					local offset = nextTarget.Position - bolt.position
					bolt.velocity = offset.Unit * bolt.velocity.Magnitude
					bolt.remaining = offset.Magnitude + 4
					sendFx(bolt)
					continue
				end
			elseif bolt.hits <= bolt.pierce then
				passThrough(bolt, result.Distance)
				continue
			end
		elseif model then
			-- an enemy already hit (or one this bolt ignores): fly on through it
			passThrough(bolt, result.Distance)
			continue
		elseif bolt.wallBounces > 0 then
			bolt.wallBounces -= 1
			local unit = bolt.velocity.Unit
			local reflected = unit - 2 * unit:Dot(result.Normal) * result.Normal
			bolt.remaining -= (result.Position - bolt.position).Magnitude
			bolt.position = result.Position + result.Normal * (bolt.radius + 0.2)
			bolt.velocity = reflected.Unit * bolt.velocity.Magnitude
			sendFx(bolt)
			continue
		end
		if not turnBack(bolt) then
			finish(bolt, index, result.Position)
		end
	end
end

local function noHit() end

--[[
	Launches a bolt from a Spec. onHit runs once per enemy hit; the bolt stops at the first hit past its pierce /
	bounce count or at world geometry (unless it phases or bounces). Returns the bolt id (nil if not launched).
]]
function Projectiles.launch(spec: Spec): number?
	if #live >= MAX_LIVE or spec.direction.Magnitude < 0.01 then
		return nil
	end
	nextId += 1
	local unit = spec.direction.Unit
	local bolt: Bolt = {
		id = nextId,
		owner = spec.owner,
		position = spec.origin,
		velocity = unit * spec.speed * (1 + Core.mod(spec.owner, "boltSpeed")),
		radius = spec.radius,
		remaining = spec.range,
		pierce = spec.pierce or 0,
		hit = if spec.ignore then table.clone(spec.ignore) else {},
		onHit = if spec.fake then noHit else spec.onHit,
		onEnd = spec.onEnd,
		hits = 0,
		color = spec.color,
		style = spec.style,
		phase = spec.phase == true,
		wallBounces = spec.wallBounces or 0,
		enemyBounces = spec.enemyBounces or 0,
		homing = spec.homing or 0,
		returnTo = spec.returnTo,
		returning = false,
		lastFx = 0,
		fxDirection = unit,
		homingTarget = nil,
		nextRetarget = 0,
	}
	table.insert(live, bolt)
	sendFx(bolt, {
		fake = spec.fake,
		phase = spec.phase,
		homing = if spec.homing then true else nil,
		boomerang = if spec.returnTo then true else nil,
	})
	return bolt.id
end

--[[
	Launches a plain straight bolt (the original entry point; see Projectiles.launch for the variants).
]]
function Projectiles.fire(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	color: Color3,
	style: { [string]: any }, -- domain / technique tags the client uses to pick the effect
	onHit: (target: Model, position: Vector3, index: number) -> (),
	onEnd: ((position: Vector3) -> ())?,
	owner: Player?
)
	Projectiles.launch({
		owner = owner,
		origin = origin,
		direction = direction,
		speed = speed,
		range = range,
		radius = radius,
		pierce = pierce,
		color = color,
		style = style,
		onHit = onHit,
		onEnd = onEnd,
	})
end

--[[
	An arcing throw that cannot be blocked in flight: clients draw it from one message (extra fields `arc` = peak
	height and `to` = landing point), and onLand runs after `duration` seconds.
]]
function Projectiles.lob(
	origin: Vector3,
	target: Vector3,
	duration: number,
	color: Color3,
	style: { [string]: any },
	onLand: (position: Vector3) -> ()
)
	local offset = target - origin
	if offset.Magnitude < 0.1 then
		onLand(target)
		return
	end
	nextId += 1
	local id = nextId
	Core.fx({
		kind = "Bolt",
		id = id,
		origin = origin,
		direction = offset.Unit,
		speed = offset.Magnitude / duration,
		range = offset.Magnitude,
		size = style.size or 1.6,
		color = color,
		domain = style.domain,
		technique = style.technique,
		arc = math.max(4, offset.Magnitude * 0.3),
		to = target,
	})
	task.delay(duration, function()
		Core.fx({ kind = "BoltEnd", id = id, position = target })
		onLand(target)
	end)
end

function Projectiles.start()
	refreshFilter()
	local function watch(player: Player)
		player.CharacterAdded:Connect(refreshFilter)
		player.CharacterRemoving:Connect(function()
			task.defer(refreshFilter)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshFilter)
	end)
	RunService.Heartbeat:Connect(step)
end

return Projectiles
