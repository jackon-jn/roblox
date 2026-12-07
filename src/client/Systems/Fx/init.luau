--!strict
-- Visual effects: draws Combat.Fx, Combat.Reaction and Combat.Popup, and status chips + stagger bars above
-- characters and enemies. The frame of an effect gives its shape and the domain its material (Kits), so the
-- 144 techniques look different by domain x frame. Everything is pooled local decoration under the camera
-- (Pool); nothing here affects gameplay. Private modules: Textures, Kits, Pool, Feel, Pose, EntityFx, CharacterFx,
-- ReactionFx.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Net = require(ReplicatedStorage.Shared.Net)
local Statuses = require(ReplicatedStorage.Shared.Abilities.Statuses)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Theme = require(script.Parent.Parent.Theme)

local CharacterFx = require(script.CharacterFx)
local EntityFx = require(script.EntityFx)
local Feel = require(script.Feel)
local Kits = require(script.Kits)
local Pool = require(script.Pool)
local Pose = require(script.Pose)
local ReactionFx = require(script.ReactionFx)

local Fx = {}

local ENEMY_TAG = "Enemy"
local MAX_POPUPS = 40
local RANK_3_SCALE = 1.25 -- rank 3 techniques are drawn a little bigger
local GROUND_LIFT = 0.15 -- flat ground effects sit just above the floor
local HOLD_STAGES = 3 -- a held charge steps up this many times before it is full
local FOLLOW_BEAT = 0.2 -- seconds between the rings of a mark that follows a model
local CHANNEL_GAP = 0.45 -- a channelled beam lives this long after its last tick (ticks come every 0.2 s)
local WHITE = Color3.new(1, 1, 1)
local SIDEWAYS = CFrame.Angles(0, 0, -math.pi / 2) -- turns an emitter so a `fan` spec spreads level with the ground

type Bolt = {
	trail: Pool.TrailUnit?,
	core: Pool.Unit?,
	orb: Pool.Unit?,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	travelled: number,
	color: Color3,
	kit: Kits.Kit,
	scale: number,
	arc: number, -- peak height of a lob (0 = flies straight)
}
type Cast = {
	caster: Model,
	charge: Pool.Unit?,
	bits: Pool.Unit?,
	started: number,
	ends: number,
	twoHanded: boolean,
	color: Color3,
	big: number,
	technique: string?,
	hold: boolean, -- a Hold mechanic: the charge steps up while held and ends when the technique fires
	stage: number,
	blockFrom: number?, -- Block: from this time on the cast ends when the Blocking attribute is gone
}
-- A ground mark that follows a model: a charge growing on its caster, or a mark on a target.
type Follow = {
	model: Model,
	radius: number,
	grow: boolean,
	started: number,
	duration: number,
	next: number,
	color: Color3,
	spec: Kits.Spec,
}
type Channel = { unit: Pool.BeamUnit, serial: number, technique: any, from: Vector3 }
type Tracked = {
	gui: BillboardGui,
	chips: Frame,
	stagger: Frame,
	staggerFill: Frame,
	connections: { RBXScriptConnection },
	had: { [string]: boolean }, -- the statuses it carried at the last refresh
}

local bolts: { [any]: Bolt } = {}
local casts: { [Model]: Cast } = {}
local follows: { Follow } = {}
local channels: { Channel } = {}
local tracked: { [Model]: Tracked } = {}
local freePopups: { Part } = {}
local livePopups = 0

-- Helpers -------------------------------------------------------------------------------------------------------

-- A CFrame at `position` whose up axis is `direction` (emitters send their particles along up).
local function facing(position: Vector3, direction: Vector3): CFrame
	local hint = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAlong(position, direction, hint) * CFrame.Angles(-math.pi / 2, 0, 0)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local groundFilterAt = 0

-- The floor under a point, so rings lie on the ground and not on a head or a field disc.
local function ground(position: Vector3): Vector3
	local now = os.clock()
	if now - groundFilterAt > 0.5 then
		groundFilterAt = now
		local ignore: { Instance } = CollectionService:GetTagged(ENEMY_TAG)
		table.insert(ignore, workspace.CurrentCamera)
		table.insert(ignore, workspace:FindFirstChild("CombatEntities"))
		for _, player in Players:GetPlayers() do
			table.insert(ignore, player.Character)
		end
		groundParams.FilterDescendantsInstances = ignore
	end
	local result = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -14, 0), groundParams)
	return (if result then result.Position else position) + Vector3.new(0, GROUND_LIFT, 0)
end

local function handOf(caster: Model, twoHanded: boolean): Vector3?
	local right = caster:FindFirstChild("RightHand")
	local left = caster:FindFirstChild("LeftHand")
	if right and right:IsA("BasePart") then
		if twoHanded and left and left:IsA("BasePart") then
			return (right.Position + left.Position) / 2
		end
		return right.Position
	end
	local root = caster.PrimaryPart
	return if root then root.Position else nil
end

-- Combat.Fx -----------------------------------------------------------------------------------------------------

local function endBolt(id: any, impact: Vector3?)
	local bolt = bolts[id]
	if bolt == nil then
		return
	end
	bolts[id] = nil
	if bolt.trail then
		Pool.dropTrail(bolt.trail)
	end
	if bolt.core then
		Pool.finish(bolt.core)
	end
	if bolt.orb then
		Pool.finish(bolt.orb)
	end
	if impact then
		-- the splash flies back toward where the bolt came from
		local at = facing(impact, -bolt.direction)
		Pool.burst(bolt.kit.core, at, bolt.color, bolt.scale, 6)
		Pool.burst(bolt.kit.bits, at, bolt.color, bolt.scale, 8)
	end
end

-- (fx, colour, the domain's kit, size multiplier from the technique's rank, the technique's frame)
local handlers: { [string]: (fx: any, color: Color3, kit: Kits.Kit, big: number, frame: string?) -> () } = {}

function handlers.Bolt(fx, color, kit, big)
	if fx.direction.Magnitude == 0 then
		return
	end
	local direction = fx.direction.Unit
	local live = bolts[fx.id]
	if live then
		-- the same id again = the bolt turned (ricochet, boomerang, homing): keep it, spark where it turned
		Pool.burst(live.kit.bits, facing(fx.origin, direction), live.color, live.scale, 4)
		live.origin, live.direction, live.speed, live.range, live.travelled =
			fx.origin, direction, fx.speed, fx.range, 0
		return
	end
	-- a fake bolt (fx.fake) is drawn exactly like a real one: it is a feint
	local size = (if type(fx.size) == "number" then fx.size else 1) * big
	local scale = math.clamp(size / 2, 0.5, 1.4)
	local back = facing(fx.origin, -direction)
	local bolt: Bolt = {
		origin = fx.origin,
		direction = direction,
		speed = fx.speed,
		range = fx.range,
		travelled = 0,
		color = color,
		kit = kit,
		scale = scale,
		arc = if type(fx.arc) == "number" then fx.arc else 0,
	}
	if fx.phase == true then
		-- ghostly: pale, no hard core and a faint ribbon
		bolt.color = color:Lerp(WHITE, 0.6)
		bolt.trail = Pool.trail(fx.origin, bolt.color, size * 0.5, 0.35)
		bolt.core = Pool.stream(Kits.shared.ghost, back, bolt.color, scale, 22)
		bolt.orb = Pool.stream(Kits.shared.orb, back, bolt.color, size)
	elseif fx.homing == true then
		-- a slow glowing orb that sheds wisps
		bolt.core = Pool.stream(Kits.shared.ghost, back, color, scale * 0.8, 16)
		bolt.orb = Pool.stream(Kits.shared.orb, back, color, size * 2.4)
		bolt.trail = Pool.trail(fx.origin, color, size * 0.5, 0.5)
	else
		bolt.trail = Pool.trail(fx.origin, color, size * 0.8, if bolt.arc > 0 then 0.35 else 0.2)
		bolt.core = Pool.stream(kit.core, back, color, scale, 30)
		bolt.orb = Pool.stream(Kits.shared.orb, back, color, size * 1.4)
	end
	bolts[fx.id] = bolt
end

function handlers.BoltEnd(fx)
	endBolt(fx.id, if typeof(fx.position) == "Vector3" then fx.position else nil)
end

function handlers.Slash(fx, color, kit, big)
	if fx.direction.Magnitude == 0 then
		return
	end
	local direction = fx.direction.Unit
	local range = fx.range * big
	-- a flat crescent (its belly points away from the caster) that sweeps through the hit area
	local flat = CFrame.lookAlong(fx.origin, direction) * CFrame.Angles(0, 0, math.pi / 2)
	local look = { texture = Kits.SLASH, width = range * 2.2, jitter = 0 }
	Pool.beam(flat, flat + direction * range * 1.3, look, color, 0.18, true, direction * range * 1.5)
	local at = facing(fx.origin + direction * range * 0.6, direction)
	Pool.burst(kit.bits, at, color, 0.8 * big, 6)
	if kit ~= Kits.byDomain.Basic then
		Pool.burst(kit.core, at, color, 0.8 * big, 5)
	end
end

local function follow(model: Model, fx: any, color: Color3, spec: Kits.Spec, grow: boolean)
	table.insert(follows, {
		model = model,
		radius = fx.radius,
		grow = grow,
		started = os.clock(),
		duration = math.clamp(fx.duration, 0.15, 10),
		next = 0,
		color = color,
		spec = spec,
	})
end

function handlers.Telegraph(fx, color)
	local seconds = math.max(fx.duration, 0.15)
	if typeof(fx.caster) == "Instance" and fx.caster:IsA("Model") and fx.grow == true then
		follow(fx.caster, fx, color, Kits.shared.beat, true) -- a charge growing on its caster
		return
	elseif typeof(fx.target) == "Instance" and fx.target:IsA("Model") then
		follow(fx.target, fx, color, Kits.shared.mark, false) -- a mark that stays on its target
		return
	end
	local at = CFrame.new(ground(fx.position))
	Pool.burst(Kits.shared.rim, at, color, fx.radius, 1, seconds)
	if fx.pull == true then
		-- implode: swirls close in on the centre instead of a disc filling up
		Pool.burst(Kits.shared.inward, at, color, fx.radius, 2, seconds)
	else
		Pool.burst(Kits.shared.fill, at, color, fx.radius, 1, seconds)
	end
end

function handlers.Blast(fx, color, kit, big)
	local radius = fx.radius * big
	Pool.burst(Kits.shared.ring, CFrame.new(ground(fx.position)), color, radius, 1)
	if fx.reaction then
		return -- the reaction's own burst comes from Combat.Reaction; this ring shows how far it reached
	end
	-- the burst fills about half of the area it hits (bigger pieces, not more of them)
	local scale = math.clamp(radius / 3, 0.8, 2.2)
	local at = CFrame.new(fx.position)
	Pool.burst(kit.core, at, color, scale, math.floor(10 * big))
	Pool.burst(kit.bits, at, color, scale, math.floor(12 * big))
	Pool.flash(fx.position, color, radius * 2)
end

-- Lights strung out along a beam from its start (see Kits.shared.tracer).
local function tracers(from: Vector3, offset: Vector3, color: Color3, scale: number, amount: number)
	local pace = offset.Magnitude / 0.3 -- the fastest one just reaches the far end
	Pool.shoot(Kits.shared.tracer, facing(from, offset.Unit), color, scale, amount, pace * 0.1, pace)
end

local function nearMe(position: Vector3, range: number): boolean
	local character = Players.LocalPlayer.Character
	local root = if character then character.PrimaryPart else nil
	return root ~= nil and (root.Position - position).Magnitude <= range
end

-- Rail Burst's aim line: thin and flickering, it thickens and steadies just before the rail fires.
local function aimLine(unit: Pool.BeamUnit, t: number)
	local width = 0.1 + 0.45 * t * t
	unit.beam.Width0, unit.beam.Width1 = width, width
	unit.beam.Transparency = NumberSequence.new(0.55 * (1 - t) * (0.4 + 0.6 * math.random()))
end

-- A channelled beam holds steady with a light flicker and fades only once its ticks stop coming.
local function channelBeam(unit: Pool.BeamUnit, t: number)
	local fade = math.clamp((t - 0.5) * 2, 0, 1)
	unit.beam.Transparency = NumberSequence.new(fade + (1 - fade) * 0.15 * math.random())
end

function handlers.Beam(fx, color, kit, big)
	local offset = fx.to - fx.from
	if offset.Magnitude < 0.1 then
		return
	end
	local from = CFrame.lookAlong(fx.from, offset)
	if fx.telegraph == true then
		local seconds = if type(fx.duration) == "number" then math.clamp(fx.duration, 0.1, 5) else 0.5
		Pool.beam(
			from,
			from + offset,
			{ texture = Kits.BAR, width = 0.1, jitter = 0 },
			color,
			seconds,
			false,
			nil,
			aimLine
		)
		return
	end
	-- a reaction's arcs are chain lightning in the reaction colour
	local look = if fx.reaction then Kits.byDomain.Lightning.beam else kit.beam

	if fx.channel == true then
		-- one message per damage tick: all of them drive the same beam, so it reads as one continuous ray
		Pool.burst(kit.bits, facing(fx.to, -offset.Unit), color, 0.7 * big, 3)
		tracers(fx.from, offset, color, 0.9 * big, 5)
		for index = #channels, 1, -1 do
			local channel = channels[index]
			if channel.unit.serial ~= channel.serial or channel.unit.age >= channel.unit.life then
				table.remove(channels, index) -- it faded out
			elseif channel.technique == fx.technique and (channel.from - fx.from).Magnitude < 8 then
				channel.from = fx.from
				channel.unit.a0.WorldCFrame, channel.unit.a1.WorldCFrame = from, from + offset
				channel.unit.age = 0
				return
			end
		end
		local ray = { texture = Kits.BAR, width = 1.2 * big, jitter = 0 }
		local unit = Pool.beam(from, from + offset, ray, color, CHANNEL_GAP, false, nil, channelBeam)
		if unit then
			table.insert(channels, { unit = unit, serial = unit.serial, technique = fx.technique, from = fx.from })
			Pool.burst(kit.core, CFrame.new(fx.from), color, 0.8 * big, 4)
		end
		return
	end

	local target = fx.target
	if typeof(target) == "Instance" and target:IsA("Model") and type(fx.duration) == "number" then
		-- a tether: it stays for its duration with its far end on the snared target
		local thin = { texture = look.texture, width = look.width * 0.6, jitter = 0 }
		Pool.beam(from, from + offset, thin, color, math.clamp(fx.duration, 0.2, 10), false, nil, function(unit, t)
			local root = target.PrimaryPart
			if root then
				unit.a1.WorldPosition = root.Position
			end
			unit.beam.Transparency = NumberSequence.new(if t > 0.9 then (t - 0.9) * 10 else 0.25 * math.random())
		end)
		Pool.burst(kit.bits, CFrame.new(fx.to), color, 0.8 * big, 6)
		return
	end

	local wide = type(fx.width) == "number" and fx.width >= 2
	if wide then
		-- a rail or a corridor: as wide as what it hits, with a muzzle burst, and felt by anyone close to it
		look = { texture = Kits.BAR, width = math.min(fx.width, 8) * 0.35, jitter = 0 }
		Pool.burst(kit.core, facing(fx.from, offset.Unit), color, 1.2 * big, 8)
		tracers(fx.from, offset, color, math.min(fx.width, 8) / 3, 14)
		Pool.flash(fx.from, color, 16)
		if nearMe(fx.from, 30) then
			Feel.shake(0.5)
		end
	end
	Pool.beam(from, from + offset, look, color, if wide then 0.4 else 0.22)
	if not wide and not fx.reaction then
		tracers(fx.from, offset, color, 0.6 * big, 6)
	end
	Pool.burst(kit.bits, facing(fx.to, -offset.Unit), color, 0.8 * big, if wide then 10 else 6)
end

function handlers.Ring(fx, color, kit, big, frame)
	local radius = fx.radius * big
	local floor = ground(fx.position)
	local seconds = if type(fx.duration) == "number" then math.clamp(fx.duration, 0.1, 15) else nil
	if seconds and fx.grow == true then
		-- a ground wave rolling outward (Seismic Crown): one burst of dust puffs that fly out level with the
		-- ground as fast as the front moves, so the wall of dust is always where the wave hits
		local pace = fx.radius / seconds
		Pool.burst(Kits.shared.wave, CFrame.new(floor), color, fx.radius, 1, seconds)
		Pool.burst(Kits.shared.wall, CFrame.new(floor + Vector3.new(0, 1.2, 0)) * SIDEWAYS, color, pace, 34, seconds)
		Pool.burst(kit.bits, CFrame.new(floor), color, 1, 5)
		return
	elseif seconds then
		-- a ring that stays (cage): its rim holds for as long as the cage stands
		Pool.burst(Kits.shared.rim, CFrame.new(floor), color, fx.radius, 1, seconds)
	end
	Pool.burst(Kits.shared.ring, CFrame.new(floor), color, radius, 1)
	if frame == "Guard" then
		Pool.burst(Kits.shared.dome, CFrame.new(fx.position), color, radius * 0.9, 1)
	elseif frame == "Aid" then
		Pool.burst(kit.bits, CFrame.new(floor), color, big, 14)
		Pool.burst(kit.haze, CFrame.new(fx.position), color, big, 3)
	else
		Pool.burst(kit.core, CFrame.new(fx.position), color, 0.8 * big, 6)
	end
end

local function endCast(caster: Model)
	local cast = casts[caster]
	if cast then
		casts[caster] = nil
		if cast.charge then
			Pool.finish(cast.charge)
		end
		if cast.bits then
			Pool.finish(cast.bits)
		end
	end
end

--[[
	The windup tell: the caster takes the frame's pose and a glow sits on the hands until the release.
	By mechanic: a Hold charge steps up in size while it is held (the windup then includes the longest hold),
	a Parry is one sharp flash, and a channel keeps the hands glowing while the beam runs.
]]
function handlers.Cast(fx, color, kit, big)
	local caster: Model = fx.caster
	local mechanic = if type(fx.mechanic) == "string" then Mechanics.byId[fx.mechanic] else nil
	local hold = mechanic ~= nil and mechanic.input == "Hold"
	local windup = math.clamp(fx.windup, 0.15, 6)
	local twoHanded = Pose.twoHanded(fx.frame)
	local hand = handOf(caster, twoHanded)
	if hand == nil then
		return
	end
	local channel = if mechanic and mechanic.channel then mechanic.channel else 0
	Pose.play(caster, fx.frame, windup + channel)
	endCast(caster)
	local root = caster.PrimaryPart
	if fx.mechanic == "Parry" then
		Pool.burst(Kits.shared.impact, CFrame.new(hand), WHITE, 1.4, 2)
		Pool.burst(Kits.byDomain.Metal.core, CFrame.new(hand), color, 1, 6)
		if root then
			Pool.burst(Kits.shared.dome, CFrame.new(root.Position), color, 2.2, 1, 0.25)
		end
		return
	end
	local now = os.clock()
	casts[caster] = {
		caster = caster,
		charge = Pool.stream(Kits.shared.charge, CFrame.new(hand), color, big * (if hold then 0.7 else 1)),
		bits = Pool.stream(kit.bits, CFrame.new(hand), color, 0.6 * big, if channel > 0 then 36 else 24),
		started = now,
		ends = now + windup + channel,
		twoHanded = twoHanded,
		color = color,
		big = big,
		technique = if type(fx.technique) == "string" then fx.technique else nil,
		hold = hold,
		stage = 0,
		blockFrom = if mechanic and fx.mechanic == "Block" then now + mechanic.windup + 0.4 else nil,
	}
	if root then
		Pool.burst(Kits.shared.ring, CFrame.new(ground(root.Position)), color, 3 * big, 1)
	end
end

-- Impact feel: white flash and sparks on the target; shake for the two players involved.
function handlers.Hit(fx, color, kit)
	local strong = fx.crit == true or fx.heavy == true
	Feel.flash(fx.target)
	local at = CFrame.new(fx.position)
	Pool.burst(Kits.shared.impact, at, color, if strong then 1.6 else 1, if strong then 2 else 1)
	Pool.burst(kit.bits, at, color, if strong then 1 else 0.7, if strong then 10 else 5)

	local mine = Players.LocalPlayer.Character
	if mine and (fx.target == mine or fx.attacker == mine) then
		Feel.shake(if strong then 0.75 else 0.4)
		if strong and fx.attacker == mine then
			Feel.punch()
			Feel.impactFrame()
		end
	end
end

-- What a payload must carry before its handler runs; anything else is dropped.
local REQUIRED: { [string]: { [string]: string } } = {
	Bolt = { id = "number", origin = "Vector3", direction = "Vector3", speed = "number", range = "number" },
	BoltEnd = {},
	Slash = { origin = "Vector3", direction = "Vector3", range = "number" },
	Telegraph = { position = "Vector3", radius = "number", duration = "number" },
	Blast = { position = "Vector3", radius = "number" },
	Beam = { from = "Vector3", to = "Vector3" },
	Ring = { position = "Vector3", radius = "number" },
	Cast = { caster = "Instance", frame = "string", windup = "number" },
	CastEnd = { caster = "Instance" },
	Hit = { target = "Instance", position = "Vector3" },
}

local function onFx(fx: any)
	local required = if type(fx) == "table" then REQUIRED[fx.kind] else nil
	if required == nil then
		return
	end
	for field, kind in required do
		if typeof(fx[field]) ~= kind then
			return
		end
	end
	local technique = if type(fx.technique) == "string" then Techniques.byId[fx.technique] else nil
	if fx.kind == "CastEnd" then
		endCast(fx.caster) -- a Hold technique was released: that caster's charge ends now
		return
	end
	handlers[fx.kind](
		fx,
		if typeof(fx.color) == "Color3" then fx.color else Theme.color.text,
		Kits.byDomain[fx.domain] or Kits.byDomain.Basic,
		if technique and technique.rank == 3 then RANK_3_SCALE else 1,
		if technique then technique.frame else nil
	)
end

local function onReaction(info: any)
	if type(info) == "table" and type(info.name) == "string" and typeof(info.position) == "Vector3" then
		ReactionFx.play(info.name, info.position, ground(info.position))
	end
end

local function stepFollows(now: number)
	for index = #follows, 1, -1 do
		local mark = follows[index]
		local root = mark.model.PrimaryPart
		local progress = (now - mark.started) / mark.duration
		if root == nil or progress >= 1 then
			table.remove(follows, index)
		elseif now >= mark.next then
			mark.next = now + FOLLOW_BEAT
			local radius = if mark.grow then mark.radius * math.max(progress, 0.15) else mark.radius
			Pool.burst(mark.spec, CFrame.new(ground(root.Position)), mark.color, radius, 1)
		end
	end
end

local function step(dt: number)
	for id, bolt in bolts do
		bolt.travelled += bolt.speed * dt
		if bolt.travelled >= bolt.range then
			endBolt(id)
			continue
		end
		local position = bolt.origin + bolt.direction * bolt.travelled
		if bolt.arc > 0 then
			-- a lob: a parabola that peaks at `arc` studs half way
			local t = bolt.travelled / bolt.range
			position += Vector3.new(0, bolt.arc * 4 * t * (1 - t), 0)
		end
		if bolt.trail then
			bolt.trail.part.Position = position
		end
		if bolt.core then
			bolt.core.attachment.WorldPosition = position
		end
		if bolt.orb then
			bolt.orb.attachment.WorldPosition = position
		end
	end

	local now = os.clock()
	for caster, cast in casts do
		local hand = if caster.Parent then handOf(caster, cast.twoHanded) else nil
		local dropped = cast.blockFrom ~= nil and now >= cast.blockFrom and caster:GetAttribute("Blocking") ~= true
		if hand == nil or now >= cast.ends or dropped then
			endCast(caster)
			continue
		end
		if cast.hold then
			-- the charge steps up: a bigger glow, a flare on the hands and a ring at the feet each time
			local progress = (now - cast.started) / (cast.ends - cast.started)
			local stage = math.min(math.floor(progress * HOLD_STAGES), HOLD_STAGES - 1)
			if stage > cast.stage then
				cast.stage = stage
				if cast.charge then
					Pool.finish(cast.charge)
				end
				local size = cast.big * (0.7 + 0.65 * stage)
				cast.charge = Pool.stream(Kits.shared.charge, CFrame.new(hand), cast.color, size)
				Pool.burst(Kits.shared.impact, CFrame.new(hand), cast.color, size, 1)
				local root = caster.PrimaryPart
				if root then
					Pool.burst(Kits.shared.ring, CFrame.new(ground(root.Position)), cast.color, 2.5 + 1.5 * stage, 1)
				end
			end
		end
		if cast.charge then
			cast.charge.attachment.WorldPosition = hand
		end
		if cast.bits then
			cast.bits.attachment.WorldPosition = hand
		end
	end

	stepFollows(now)
	Pool.step(dt)
	EntityFx.step(dt)
	CharacterFx.step(dt)
end

-- Combat.Popup --------------------------------------------------------------------------------------------------

local function newPopup(): Part
	local part = Pool.part("Popup")
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(220, 48)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = 150
	local label = Theme.label(billboard, "", {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.bold,
		TextStrokeColor3 = Theme.color.ink,
		TextWrapped = false,
	})
	Instance.new("UIScale").Parent = label
	billboard.Parent = part
	return part
end

local function tween(instance: Instance, info: TweenInfo, goals: { [string]: any })
	TweenService:Create(instance, info, goals):Play()
end

local POP = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RISE = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FADE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.55)

-- Floating text. It pops in, rises and fades; a critical hit ("123!") is bigger and gold.
local function onPopup(position: any, text: any, color: any)
	if typeof(position) ~= "Vector3" or type(text) ~= "string" or livePopups >= MAX_POPUPS then
		return
	end
	local parent = Pool.folder()
	local pooled = table.remove(freePopups)
	local part = if pooled and pooled.Parent == parent then pooled else newPopup()
	livePopups += 1
	local crit = string.match(text, "^%d+!$") ~= nil
	local label = part:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
	local scale = label:FindFirstChildOfClass("UIScale") :: UIScale
	label.Text = text
	label.TextSize = if crit then 34 else 22
	label.TextColor3 = if crit then Theme.color.gold elseif typeof(color) == "Color3" then color else Theme.color.text
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.2
	scale.Scale = 0.3
	-- a small sideways offset keeps numbers that land together readable
	part.Position = position + Vector3.new(math.random() * 2 - 1, 1, math.random() * 2 - 1)
	local billboard = label.Parent :: BillboardGui
	billboard.Enabled = true
	tween(scale, POP, { Scale = 1 })
	tween(part, RISE, { Position = part.Position + Vector3.new(0, if crit then 4.5 else 3.5, 0) })
	tween(label, FADE, { TextTransparency = 1, TextStrokeTransparency = 1 })
	task.delay(0.9, function()
		livePopups -= 1
		billboard.Enabled = false
		table.insert(freePopups, part)
	end)
end

-- Status chips and stagger bars ---------------------------------------------------------------------------------

local function anchorOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local APPLY_BURST = { Silenced = true, Sealed = true, Blinded = true }

-- The moment a control status lands: a short burst in its colour on the victim; Blinded whites out the victim's
-- own screen.
local function statusApplied(model: Model, id: string)
	local status = Statuses.byId[id]
	local anchor = anchorOf(model)
	if id == "Blinded" then
		if model == Players.LocalPlayer.Character then
			Feel.whiteout(0.4)
		end
	elseif status and anchor then
		local at = CFrame.new(anchor.Position)
		Pool.burst(Kits.shared.impact, at, status.color, 1.3, 1)
		Pool.burst(Kits.byDomain.Rune.core, at, status.color, 1, 1)
		Pool.burst(Kits.byDomain.Rune.bits, at, status.color, 0.8, 6)
	end
end

local function refresh(model: Model, entry: Tracked)
	entry.gui.Adornee = anchorOf(model) :: any -- nil until a part exists

	local statuses = model:GetAttribute("Statuses")
	local stagger = model:GetAttribute("Stagger")
	local staggerValue = if type(stagger) == "number" then stagger else 0

	Theme.clear(entry.chips)
	local count = 0
	local had = entry.had
	entry.had = {}
	for _, id in string.split(if type(statuses) == "string" then statuses else "", ",") do
		if id == "" then
			continue
		end
		count += 1
		entry.had[id] = true
		if not had[id] and APPLY_BURST[id] then
			statusApplied(model, id)
		end
		-- affinity marks arrive as "~Name": muted gold, without the "~"
		local isMark = string.sub(id, 1, 1) == "~"
		local status = Statuses.byId[id]
		local color = if isMark then Theme.color.mutedGold elseif status then status.color else Theme.color.muted
		local chip = Theme.label(entry.chips, if isMark then string.sub(id, 2) else id, {
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
			TextColor3 = Theme.onColor(color),
			TextSize = 13,
			FontFace = Theme.font.bold,
			TextWrapped = false,
			LayoutOrder = count,
		})
		Theme.corner(chip, 3)
		Theme.pad(chip, 3)
	end

	entry.stagger.Visible = staggerValue > 0
	entry.staggerFill.Size = UDim2.fromScale(math.clamp(staggerValue / Statuses.STAGGER_THRESHOLD, 0, 1), 1)
	-- nothing floats over a character that is concealed from this player
	local hidden = model:GetAttribute("Concealed") == true and model ~= Players.LocalPlayer.Character
	entry.gui.Enabled = (count > 0 or staggerValue > 0) and not hidden
end

local function untrack(model: Model)
	local entry = tracked[model]
	if entry then
		tracked[model] = nil
		for _, connection in entry.connections do
			connection:Disconnect()
		end
		entry.gui:Destroy()
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or tracked[model] then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "StatusChips"
	gui.Size = UDim2.fromOffset(220, 52)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Enabled = false

	local column = Theme.list(gui, Enum.FillDirection.Vertical, 3)
	column.HorizontalAlignment = Enum.HorizontalAlignment.Center
	column.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local chips = Theme.box(gui, { Name = "Chips", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
	local row = Theme.list(chips, Enum.FillDirection.Horizontal, 3)
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.Wraps = true
	local stagger, staggerFill = Theme.bar(gui, Theme.color.stagger, {
		Name = "Stagger",
		Size = UDim2.fromOffset(80, 6),
		LayoutOrder = 2,
		Visible = false,
	})
	gui.Parent = Pool.folder()

	local entry: Tracked =
		{ gui = gui, chips = chips, stagger = stagger, staggerFill = staggerFill, connections = {}, had = {} }
	tracked[model] = entry
	local function update()
		refresh(model, entry)
	end
	entry.connections = {
		model:GetAttributeChangedSignal("Statuses"):Connect(update),
		model:GetAttributeChangedSignal("Stagger"):Connect(update),
		model:GetAttributeChangedSignal("Concealed"):Connect(update),
		model.ChildAdded:Connect(update), -- the head can arrive after the model
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(workspace) then
				untrack(model)
			end
		end),
	}
	update()
end

local function watchPlayer(player: Player)
	-- these connections end by themselves when the Player is destroyed on leave
	player.CharacterAdded:Connect(track)
	player.CharacterRemoving:Connect(untrack)
	if player.Character then
		track(player.Character)
	end
end

function Fx.start()
	Feel.start()
	Pose.start()
	EntityFx.start()
	CharacterFx.start()
	RunService.RenderStepped:Connect(step)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			untrack(instance)
		end
	end)
	for _, enemy in CollectionService:GetTagged(ENEMY_TAG) do
		track(enemy)
	end

	Net.onClient("Combat.Popup", onPopup)
	Net.onClient("Combat.Fx", onFx)
	Net.onClient("Combat.Reaction", onReaction)
end

return Fx
