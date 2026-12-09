--!strict
-- Visual effects: draws Combat.Fx, Combat.Reaction and Combat.Popup, and status chips + stagger bars above
-- characters and enemies. The frame of an effect gives its shape and the domain its material (Kits), so the
-- 144 techniques look different by domain x frame. Everything is pooled local decoration under the camera
-- (Pool); nothing here affects gameplay. A technique with a signature (Signatures/<Domain>.luau) adds or replaces
-- its own look. Bodies act out every cast and hit with full-body anime moves (Moves, MoveBook). Private modules:
-- Textures, Kits, Pool, Feel, Moves, MoveBook, Sfx, SoundBank, EntityFx, Figures, CharacterFx, ReactionFx,
-- Space, Shapes, Debris, Quality, Signatures.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Net = require(ReplicatedStorage.Shared.Net)
local Statuses = require(ReplicatedStorage.Shared.Abilities.Statuses)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Theme = require(script.Parent.Parent.Theme)

local CharMantle = require(script.Showpieces.CharMantle)
local CharacterFx = require(script.CharacterFx)
local Debris = require(script.Debris)
local EntityFx = require(script.EntityFx)
local Feel = require(script.Feel)
local Interact = require(script.Interact)
local SkyAim = require(script.SkyAim)
local Kits = require(script.Kits)
local Pool = require(script.Pool)
local MoveBook = require(script.MoveBook)
local Moves = require(script.Moves)
local Quality = require(script.Quality)
local ReactionFx = require(script.ReactionFx)
local Sfx = require(script.Sfx)
local Shapes = require(script.Shapes)
local Signatures = require(script.Signatures)
local Space = require(script.Space)

local Fx = {}

local ENEMY_TAG = "Enemy"
local MAX_POPUPS = 40
local RANK_3_SCALE = 1.25 -- rank 3 techniques are drawn a little bigger
local HOLD_STAGES = 3 -- a held charge steps up this many times before it is full
local FOLLOW_BEAT = 0.2 -- seconds between the rings of a mark that follows a model
local CHANNEL_GAP = 0.45 -- a channelled beam lives this long after its last tick (ticks come every 0.2 s)
local SLASH_WIDTH = 9 -- studs: the widest a slash crescent is drawn, however far the strike reaches
local CHARGE_WIDEN = 9 -- degrees a rank 3 wind-up widens the caster's view
local HITSTOP_LIGHT = 0.045 -- seconds both bodies freeze on a hit
local HITSTOP_STRONG = 0.11
local SLASH_TILT = math.rad(25) -- a crescent is rolled this far off level, to either side
local STRIKE_RANGE = Frames.byId.Strike.range
local CHARGE_MEMORY = 0.6 -- seconds a released charge is remembered for the strike that follows it
local RAIL_FLASH = 0.15 -- seconds a rail takes to settle from twice its width
local TRAIL_WIDE = 1.6 -- a bolt's trail is a soft strip: this much wider than the bolt, so it reads at its size
local ARMOR_SECONDS = 3 -- Stone Carapace
local MAX_GLOWS = 6 -- outlines on armored and frozen bodies, together
local WHITE = Color3.new(1, 1, 1)
local ROCK = Color3.fromRGB(125, 110, 95)
local DUST = Color3.fromRGB(175, 160, 135)
local ICE = Color3.fromRGB(175, 232, 255)
local SIDEWAYS = CFrame.Angles(0, 0, -math.pi / 2) -- turns an emitter so a `fan` spec spreads level with the ground
-- frames whose cast glows between both hands (the rest charge in the right hand)
local TWO_HANDED = { Burst = true, Field = true, Dash = true, Guard = true, Aid = true, Wall = true }

type Bolt = {
	trail: Pool.TrailUnit?,
	core: Pool.Unit?,
	orb: Pool.Unit?,
	head: Pool.Unit?,
	origin: Vector3,
	position: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	travelled: number,
	color: Color3,
	kit: Kits.Kit,
	scale: number,
	arc: number, -- peak height of a lob (0 = flies straight)
	ball: { Part }?, -- BoltLook.ball: the solid shell and core flying with it
	impact: ((at: Vector3, direction: Vector3, color: Color3, scale: number) -> ())?, -- a signature's own splash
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

-- A body with a lit outline: armored (it pulses in the domain's colour and sheds rock) or frozen (pale blue).
type Glow = { highlight: Highlight, ends: number, next: number, armor: boolean }
type Release = { at: Vector3, hold: number, time: number }
type Dash = { unit: Pool.Unit, root: BasePart, ends: number }

local bolts: { [any]: Bolt } = {}
local casts: { [Model]: Cast } = {}
local glows: { [Model]: Glow } = {}
local glowCount = 0
local releases: { [string]: Release } = {} -- the last released charge of each Hold technique
local dashes: { Dash } = {}
local follows: { Follow } = {}
local channels: { Channel } = {}
local tracked: { [Model]: Tracked } = {}
local freePopups: { Part } = {}
local livePopups = 0

-- Helpers -------------------------------------------------------------------------------------------------------

local facing = Space.facing
local ground = Space.ground
local handOf = Space.hand
local nearMe = Space.nearMe

-- A lit outline on a body until `seconds` pass or endGlow. At most MAX_GLOWS at once; more are skipped.
local function startGlow(model: Model, color: Color3, seconds: number, armor: boolean)
	local glow = glows[model]
	if glow == nil then
		if glowCount >= MAX_GLOWS then
			return
		end
		glowCount += 1
		local highlight = Instance.new("Highlight")
		highlight.Name = "BodyGlow"
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = model
		highlight.Parent = Pool.folder()
		glow = { highlight = highlight, ends = 0, next = 0, armor = armor }
		glows[model] = glow
	end
	glow.ends, glow.armor = os.clock() + seconds, armor
	glow.highlight.FillColor, glow.highlight.OutlineColor = color, color:Lerp(WHITE, 0.4)
	glow.highlight.FillTransparency = 0.55
end

local function endGlow(model: Model)
	local glow = glows[model]
	if glow then
		glows[model] = nil
		glowCount -= 1
		glow.highlight:Destroy()
	end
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
	if bolt.head then
		Pool.finish(bolt.head)
	end
	if bolt.ball then
		for _, part in bolt.ball do
			part:Destroy()
		end
	end
	if impact and bolt.impact then
		bolt.impact(impact, bolt.direction, bolt.color, bolt.scale)
	elseif impact then
		-- the splash flies back toward where the bolt came from
		local at = facing(impact, -bolt.direction)
		Pool.burst(bolt.kit.core, at, bolt.color, bolt.scale, 6)
		Pool.burst(bolt.kit.bits, at, bolt.color, bolt.scale, 8)
	end
end

-- (fx, colour, the domain's kit, size multiplier from the technique's rank, the technique's frame, the technique)
type Handler = (
	fx: any,
	color: Color3,
	kit: Kits.Kit,
	big: number,
	frame: string?,
	technique: Techniques.Technique?
) -> ()
local handlers: { [string]: Handler } = {}

function handlers.Bolt(fx, color, kit, big, _frame, technique)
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
	Sfx.play("whoosh_light", fx.origin, { volume = 0.6 })
	local size = (if type(fx.size) == "number" then fx.size else 1) * big
	local scale = math.clamp(size / 2, 0.5, 1.4)
	local back = facing(fx.origin, -direction)
	local bolt: Bolt = {
		origin = fx.origin,
		position = fx.origin,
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
		bolt.trail = Pool.trail(fx.origin, bolt.color, size * 0.5 * TRAIL_WIDE, 0.35)
		bolt.core = Pool.stream(Kits.shared.ghost, back, bolt.color, scale, 22)
		bolt.orb = Pool.stream(Kits.shared.orb, back, bolt.color, size)
	elseif fx.homing == true then
		-- a slow glowing orb that sheds wisps
		bolt.core = Pool.stream(Kits.shared.ghost, back, color, scale * 0.8, 16)
		bolt.orb = Pool.stream(Kits.shared.orb, back, color, size * 2.4)
		bolt.trail = Pool.trail(fx.origin, color, size * 0.5 * TRAIL_WIDE, 0.5)
	else
		-- a coloured streak and glow with a small white-hot head; never thinner than 0.6 studs (a full Ice Needle).
		-- A technique's signature may swap any of the three for its own look.
		local signature = if technique then Signatures.byTechnique[technique.id] else nil
		local look = if signature then signature.bolt else nil
		local width = math.max(size * 0.8, 0.6)
		local trailWidth = width * TRAIL_WIDE * (if look and look.trailWidth then look.trailWidth else 1)
		bolt.trail = Pool.trail(fx.origin, color, trailWidth, if bolt.arc > 0 then 0.35 else 0.25)
		bolt.core = Pool.stream(look and look.core or kit.core, back, color, scale, 30)
		bolt.orb = Pool.stream(look and look.orb or Kits.shared.orb, back, color, math.max(size * 1.4, 1.2))
		bolt.head = Pool.stream(look and look.head or Kits.shared.head, back, color, math.max(size * 0.4, 0.35))
		bolt.impact = if look then look.impact else nil
		if look and look.ball then
			-- a solid ball of fire: a white-hot core in an orange shell, the size the server gave the bolt
			bolt.scale = math.clamp(size / 2, 0.5, 3)
			local shell, core = Pool.part("BoltBall"), Pool.part("BoltCore")
			shell.Shape, core.Shape = Enum.PartType.Ball, Enum.PartType.Ball
			shell.Material, core.Material = Enum.Material.Neon, Enum.Material.Neon
			shell.Color, core.Color = color, Color3.fromRGB(255, 248, 215)
			shell.Transparency, core.Transparency = 0.25, 0
			shell.Size, core.Size = Vector3.one * size, Vector3.one * size * 0.6
			shell.CFrame, core.CFrame = CFrame.new(fx.origin), CFrame.new(fx.origin)
			bolt.ball = { shell, core }
		end
	end
	bolts[fx.id] = bolt
	if technique and technique.mechanic == "Hook" and fx.speed > 0 then
		-- Vine Lash: a tether runs from where it was thrown to the hook for as long as the hook flies
		local id = fx.id
		local from = CFrame.lookAlong(fx.origin, direction)
		local vine = { texture = kit.beam.texture, width = kit.beam.width * 0.5, jitter = 0, core = kit.beam.core }
		Pool.beam(from, from, vine, color, fx.range / fx.speed + 0.2, false, nil, function(unit)
			local hook = bolts[id]
			if hook then
				unit.a1.WorldPosition = hook.position
				Pool.shapeBeam(unit, 0.1)
			else
				unit.age = unit.life -- the hook landed or ran out: the tether goes with it
			end
		end)
	end
end

function handlers.BoltEnd(fx)
	endBolt(fx.id, if typeof(fx.position) == "Vector3" then fx.position else nil)
end

-- How far a Hold technique was charged (0 to 1) when its strike comes from `origin`; nil if it was not held.
local function chargeOf(techniqueId: any, origin: Vector3): number?
	local now = os.clock()
	for caster, cast in casts do
		local root = caster.PrimaryPart
		if cast.hold and cast.technique == techniqueId and root and (root.Position - origin).Magnitude < 8 then
			return math.clamp((now - cast.started) / (cast.ends - cast.started), 0, 1)
		end
	end
	local release = if type(techniqueId) == "string" then releases[techniqueId] else nil
	if release and now - release.time < CHARGE_MEMORY and (release.at - origin).Magnitude < 8 then
		return release.hold
	end
	return nil
end

function handlers.Slash(fx, color, kit, big, _frame, technique)
	if fx.direction.Magnitude == 0 then
		return
	end
	local direction = fx.direction.Unit
	local range = fx.range * big
	local hold = chargeOf(fx.technique, fx.origin)
	-- ponytail: Steel Rend's third press is told apart by its longer reach; the server sends no step number
	local finisher = fx.finisher == true
		or (technique ~= nil and technique.mechanic == "Combo" and fx.range > STRIKE_RANGE + 0.5)
	Sfx.play(if finisher then "whoosh_heavy" else "whoosh_light", fx.origin)
	-- the basic string: the body throws that hit (jab, cross, elbow, kick)
	local step = if type(fx.step) == "number" then MoveBook.string[fx.step] else nil
	if step and typeof(fx.caster) == "Instance" and fx.caster:IsA("Model") then
		Moves.play(fx.caster, step, 0)
	end
	-- under Char Mantle the string leaves black slashes instead of the domain's (Showpieces/CharMantle)
	if CharMantle.slash(fx, direction, range, finisher) then
		return
	end
	local grow = if finisher then 1.5 else 1
	-- a crescent (its belly points away from the caster) rolled a little off level, sweeping through the hit area
	local tilt = if math.random() < 0.5 then SLASH_TILT else -SLASH_TILT
	local flat = CFrame.lookAlong(fx.origin, direction) * CFrame.Angles(0, 0, math.pi / 2 + tilt)
	local look = { texture = Kits.SLASH, width = math.min(range * 2.2, SLASH_WIDTH) * grow, jitter = 0 }
	Pool.beam(flat, flat + direction * range * 1.3, look, color, 0.18 * grow, true, direction * range * 1.5)
	local at = facing(fx.origin + direction * range * 0.6, direction)
	local floor = CFrame.new(ground(fx.origin + direction * range * 0.7))
	if hold and hold > 0.3 then
		-- a charged release: a shockwave on the ground, thrown rock and a column of dust, all bigger the longer
		-- it was held
		Pool.burst(Kits.shared.ring, floor, color, 3 + 5 * hold, 1)
		Pool.burst(Kits.byDomain.Earth.core, floor, ROCK, 0.8 + 0.6 * hold, math.floor(6 + 10 * hold))
		Pool.burst(Kits.shared.column, floor, DUST, 0.8 + 0.8 * hold, math.floor(3 + 6 * hold))
		if nearMe(fx.origin, 40) then
			Feel.shake(0.3 + 0.5 * hold)
		end
		return
	end
	Pool.burst(kit.bits, at, color, 0.8 * big * grow, if finisher then 10 else 6)
	if finisher then
		Pool.burst(Kits.shared.ring, floor, color, 5, 1)
		Pool.burst(Kits.shared.impact, at, color, 2.2, 2)
	elseif kit ~= Kits.byDomain.Basic then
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
	Sfx.play("shockwave", fx.position)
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

-- A strip of light in two layers: a white core inside the domain's colour (aim lines, rails, channelled rays).
local function ray(width: number): Kits.BeamLook
	return { texture = Kits.RAY, width = width, jitter = 0, core = Kits.RAY_CORE }
end

-- Rail Burst's aim line: thin and flickering, it thickens and steadies just before the rail fires.
local function aimLine(unit: Pool.BeamUnit, t: number)
	Pool.shapeBeam(unit, 0.55 * (1 - t) * (0.4 + 0.6 * math.random()), 0.25 + 0.9 * t * t)
end

-- A channelled beam holds steady with a light flicker and fades only once its ticks stop coming.
local function channelBeam(unit: Pool.BeamUnit, t: number)
	local fade = math.clamp((t - 0.5) * 2, 0, 1)
	Pool.shapeBeam(unit, fade + (1 - fade) * 0.15 * math.random())
end

function handlers.Beam(fx, color, kit, big)
	local offset = fx.to - fx.from
	if offset.Magnitude < 0.1 then
		return
	end
	local from = CFrame.lookAlong(fx.from, offset)
	if fx.telegraph == true then
		local seconds = if type(fx.duration) == "number" then math.clamp(fx.duration, 0.1, 5) else 0.5
		Pool.beam(from, from + offset, ray(0.25), color, seconds, false, nil, aimLine)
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
		local unit = Pool.beam(from, from + offset, ray(2.6 * big), color, CHANNEL_GAP, false, nil, channelBeam)
		if unit then
			table.insert(channels, { unit = unit, serial = unit.serial, technique = fx.technique, from = fx.from })
			Pool.burst(kit.core, CFrame.new(fx.from), color, 0.8 * big, 4)
		end
		return
	end

	local target = fx.target
	if typeof(target) == "Instance" and target:IsA("Model") and type(fx.duration) == "number" then
		-- a tether: it stays for its duration with its far end on the snared target
		local thin = { texture = look.texture, width = look.width * 0.6, jitter = 0, core = look.core }
		Pool.beam(from, from + offset, thin, color, math.clamp(fx.duration, 0.2, 10), false, nil, function(unit, t)
			local root = target.PrimaryPart
			if root then
				unit.a1.WorldPosition = root.Position
			end
			Pool.shapeBeam(unit, if t > 0.9 then (t - 0.9) * 10 else 0.25 * math.random())
		end)
		Pool.burst(kit.bits, CFrame.new(fx.to), color, 0.8 * big, 6)
		return
	end

	local along = offset.Unit
	if type(fx.width) == "number" and fx.width >= 2 then
		-- a rail or a corridor: as wide as what it hits. It fires at twice its width and settles in a blink,
		-- with a ring at the muzzle and a burst at the far end, and anyone close to it feels it
		local width = math.min(fx.width, 8) * 0.7
		Pool.beam(from, from + offset, ray(width), color, 0.4, false, nil, function(unit, t)
			Pool.shapeBeam(unit, t * t, width * (1 + math.max(0, 1 - unit.age / RAIL_FLASH)))
		end)
		Pool.burst(Kits.shared.ring, facing(fx.from + along * 1.5, along), color, width * 1.4, 1)
		Pool.burst(Kits.shared.impact, CFrame.new(fx.to), color, width, 3)
		Pool.burst(kit.bits, facing(fx.to, -along), color, 0.8 * big, 10)
		Pool.flash(fx.from, color, 16)
		if nearMe(fx.from, 30) then
			Feel.shake(0.5)
		end
		return
	end
	Pool.beam(from, from + offset, look, color, 0.22)
	if not fx.reaction then
		tracers(fx.from, offset, color, 0.6 * big, 6)
	end
	Pool.burst(kit.bits, facing(fx.to, -along), color, 0.8 * big, 6)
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
		local root = caster.PrimaryPart
		if cast.hold and cast.technique and root then
			-- the strike that follows a released charge is drawn by how long it was held
			local now = os.clock()
			local hold = math.clamp((now - cast.started) / (cast.ends - cast.started), 0, 1)
			releases[cast.technique] = { at = root.Position, hold = hold, time = now }
		end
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
	By mechanic: a Hold charge steps up in size while it is held (the windup then includes the longest hold) and
	bits of its domain circle the hands from the second step on, a Parry is one flash that holds for 0.35 s,
	Armor lights the body's outline for as long as it lasts, and a channel keeps the hands glowing while the
	beam runs.
]]
function handlers.Cast(fx, color, kit, big)
	local caster: Model = fx.caster
	local mechanic = if type(fx.mechanic) == "string" then Mechanics.byId[fx.mechanic] else nil
	local hold = mechanic ~= nil and mechanic.input == "Hold"
	local windup = math.clamp(fx.windup, 0.15, 6)
	local twoHanded = TWO_HANDED[fx.frame] == true
	local hand = handOf(caster, twoHanded)
	if hand == nil then
		return
	end
	local channel = if mechanic and mechanic.channel then mechanic.channel else 0
	-- the body acts the cast out: the technique's own move, else its frame's; a recast is a quick snap
	local technique = if type(fx.technique) == "string" then Techniques.byId[fx.technique] else nil
	local move = if fx.recast == true
		then (if technique then MoveBook.recastBy[technique.id] else nil) or MoveBook.recast
		else (if technique then MoveBook.byTechnique[technique.id] else nil) or MoveBook.byFrame[fx.frame]
	if move then
		Moves.play(caster, move, windup + channel)
	end
	if fx.recast == true and caster == Players.LocalPlayer.Character and fx.technique == SkyAim.technique() then
		SkyAim.dived() -- the dive started (whatever sent it): the circle goes and the view eases back
		Feel.speedLines(0.6, 1)
	end
	if technique and technique.rank == 3 and caster == Players.LocalPlayer.Character and fx.recast ~= true then
		Feel.charge(CHARGE_WIDEN, windup) -- a big move's wind-up pulls the view wide; the release snaps it back
	end
	if type(fx.perfectAt) == "number" and caster == Players.LocalPlayer.Character then
		Interact.cue(caster, math.clamp(fx.perfectAt, 0, windup)) -- press again on this glint: the perfect version
	end
	endCast(caster)
	local root = caster.PrimaryPart
	if fx.frame == "Summon" and type(fx.technique) == "string" then
		EntityFx.noteSummon(caster, fx.technique)
	end
	if fx.mechanic == "Parry" then
		Pool.burst(Kits.shared.impact, CFrame.new(hand), WHITE, 1.8, 2, 0.35)
		Pool.burst(Kits.byDomain.Metal.core, CFrame.new(hand), color, 1.2, 8, 0.35)
		if root then
			Pool.burst(Kits.shared.dome, CFrame.new(root.Position), color, 2.8, 1, 0.35)
		end
		return
	elseif fx.mechanic == "Armor" then
		startGlow(caster, color, windup + ARMOR_SECONDS, true)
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
	Sfx.play(if strong then "hit_heavy" else "hit_light", fx.position)
	if fx.crit == true then
		Sfx.play("hit_crit_sting", fx.position)
	end
	if fx.target:IsA("Model") then
		-- the body reacts: a flinch, or a reel on a heavy hit
		Moves.play(fx.target, if strong then MoveBook.reactions.heavy else MoveBook.reactions.light, 0)
	end
	local at = CFrame.new(fx.position)
	Pool.burst(Kits.shared.impact, at, color, if strong then 1.6 else 1, if strong then 2 else 1)
	Pool.burst(kit.bits, at, color, if strong then 1 else 0.7, if strong then 10 else 5)

	local mine = Players.LocalPlayer.Character
	if mine and (fx.target == mine or fx.attacker == mine) then
		Feel.shake(if strong then 0.75 else 0.4)
		-- hitstop: both bodies hold still for a few frames so the blow lands (longer on a strong hit)
		local bodies: { Model } = { fx.target }
		if typeof(fx.attacker) == "Instance" and fx.attacker:IsA("Model") then
			table.insert(bodies, fx.attacker)
		end
		Feel.hitstop(bodies, if strong then HITSTOP_STRONG else HITSTOP_LIGHT)
		if strong and fx.attacker == mine then
			Feel.punch()
			if fx.crit == true then
				Feel.impactFrame()
			end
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
	if type(fx) == "table" and Interact.handle(fx) then
		return
	end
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
		local ended = if technique then Signatures.byTechnique[technique.id] else nil
		if ended and ended.CastEnd then
			ended.CastEnd(fx, WHITE, Kits.byDomain.Basic, 1, technique)
		end
		return
	end
	local color = if typeof(fx.color) == "Color3" then fx.color else Theme.color.text
	local kit = Kits.byDomain[fx.domain] or Kits.byDomain.Basic
	local big = if technique and technique.rank == 3 then RANK_3_SCALE else 1
	-- a technique's own look first; it may leave the rest to the generic handler
	local signature = if technique then Signatures.byTechnique[technique.id] else nil
	local own = if signature then (signature :: any)[fx.kind] else nil
	if technique and own and own(fx, color, kit, big, technique) == true then
		return
	end
	handlers[fx.kind](fx, color, kit, big, if technique then technique.frame else nil, technique)
end

local function onReaction(info: any)
	if type(info) == "table" and type(info.name) == "string" and typeof(info.position) == "Vector3" then
		ReactionFx.play(info.name, info.position, ground(info.position))
		if nearMe(info.position, 60) then
			Feel.impactFrame()
		end
	end
end

-- Combat.Move: the server moves only this player's own character this way (dodge, dash, lunge, knockback), so
-- only they see it: dust at the feet, speed lines, and a pale afterimage shed along the way.
local function onMove(direction: any, distance: any, duration: any)
	local character = Players.LocalPlayer.Character
	local root = if character then character.PrimaryPart else nil
	if typeof(direction) ~= "Vector3" or type(duration) ~= "number" or direction.Magnitude < 0.1 or root == nil then
		return
	end
	if type(distance) == "number" and distance < 4 then
		return -- a step (the basic string's lunge): no dash dressing
	end
	local unit = direction.Unit
	Sfx.ui("dash_whoosh", { volume = 0.7 })
	Feel.speedLines(math.clamp(duration, 0.15, 0.6) + 0.1, 0.45) -- the rush of a dash on your own screen
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(ground(root.Position)), DUST, 0.7, 4)
	Pool.burst(Kits.shared.lines, facing(root.Position + unit * 2, -unit), WHITE, 1, 7)
	local ghost = Pool.stream(Kits.shared.ghost, CFrame.new(root.Position), WHITE, 1.1, 30)
	if ghost then
		table.insert(dashes, { unit = ghost, root = root, ends = os.clock() + math.clamp(duration, 0.1, 0.6) })
	end
end

-- A move this client started itself (the predicted dodge) gets the same dressing.
Fx.dashed = onMove
Fx.SkyAim = SkyAim -- Hud aims and sends Sky Strike's dive through it
Fx.chaseCue = Interact.chaseCue -- Hud flies a chase at once on the click (prediction)
Fx.pocket, Fx.pocketEnd, Fx.frozen = Interact.pocket, Interact.pocketEnd, Interact.frozen -- victim screens

local function stepGlows(now: number)
	for model, glow in glows do
		if now >= glow.ends or glow.highlight.Parent == nil or not model:IsDescendantOf(workspace) then
			endGlow(model)
		elseif now >= glow.next then
			glow.next = now + 0.45
			local pivot = model:GetPivot()
			if glow.armor then
				-- Stone Carapace: the outline beats and chips of rock fall off the body
				glow.highlight.FillTransparency = 0.45
				TweenService:Create(glow.highlight, TweenInfo.new(0.45), { FillTransparency = 0.8 }):Play()
				Pool.burst(Kits.byDomain.Earth.core, pivot, ROCK, 0.5, 3)
			else
				Pool.burst(Kits.byDomain.Frost.bits, pivot, ICE, 1, 3) -- frozen: glints off the ice
			end
		end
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
		bolt.position = position
		if bolt.trail then
			bolt.trail.part.Position = position
		end
		if bolt.core then
			bolt.core.attachment.WorldPosition = position
		end
		if bolt.orb then
			bolt.orb.attachment.WorldPosition = position
		end
		if bolt.head then
			bolt.head.attachment.WorldPosition = position
		end
		if bolt.ball then
			for _, part in bolt.ball do
				part.CFrame = CFrame.new(position) * CFrame.Angles(bolt.travelled * 0.3, bolt.travelled * 0.2, 0)
			end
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
				local size = cast.big * (0.7 + 0.2 * stage) -- 2.4 studs at the last step: bigger hides the caster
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
			local orbit = Vector3.zero
			if cast.hold and cast.stage >= 1 then
				local angle, reach = now * 9, 0.9 + 0.35 * cast.stage
				orbit = Vector3.new(math.cos(angle) * reach, math.sin(angle * 1.3) * 0.4, math.sin(angle) * reach)
			end
			cast.bits.attachment.WorldPosition = hand + orbit
		end
	end

	for index = #dashes, 1, -1 do
		local dash = dashes[index]
		if now >= dash.ends or dash.root.Parent == nil then
			Pool.finish(dash.unit)
			table.remove(dashes, index)
		else
			dash.unit.attachment.WorldPosition = dash.root.Position
		end
	end
	stepFollows(now)
	stepGlows(now)
	Quality.step(dt)
	Shapes.step(dt)
	Debris.step(dt)
	Pool.step(dt)
	EntityFx.step()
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
		if not had[id] and id == "Lifted" then
			Moves.play(model, MoveBook.reactions.launch, 0) -- thrown into the air: arched back, limbs flung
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

	-- a frozen body is cased in pale blue for as long as the status lasts; ice bursts when it sets and breaks
	if entry.had.Frozen ~= had.Frozen then
		local at = model:GetPivot()
		if entry.had.Frozen then
			startGlow(model, ICE, 30, false)
			Pool.burst(Kits.reaction.freeze.spec, at, ICE, 0.6, 8)
		else
			local glow = glows[model]
			if glow and not glow.armor then
				endGlow(model)
			end
			Pool.burst(Kits.reaction.shatter.spec, at, ICE, 0.5, 6)
		end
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
		endGlow(model)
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
	Sfx.preload() -- so the first cast of the session is not silent while its sounds load
	Feel.start()
	Interact.start()
	SkyAim.start()
	Moves.start()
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
	Net.onClient("Combat.Move", onMove)
end

return Fx
