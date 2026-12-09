--!strict
--[[
	Cinder Rain on screen, "Skybrand" (references/fire-research section 7: the sky itself burns). The server's
	Barrage handler times everything and sends "Choreo" events; this file draws them:
	- Skybrand: the caster punches upward and a flare climbs (their own camera tilts up after it, under 0.5 s);
	  at OPEN_AT the flare blooms into a burning ring high over the circle (white core, flame body, black twin,
	  tongues of fire, soot) and the world warms.
	- SkybrandDrop: the ring and the brand on the ground follow the circle; a meteor (white core, cone tail, black
	  twin and smoke trail) falls from the ring while its shadow shrinks onto the landing point, then bursts.
	- SkybrandFinale: the caster closes the fist, the ring falls in on itself and comes down as one large meteor:
	  the largest shadow, a quiet fall, then the blast (crater, impact frame, kick), ash for 2 s, glowing craters.
	- SkybrandEnd: the caster died; the ring just goes out.
	Meteor bodies are capped by Fx/Quality; the shadow and the burst (the tell and the hit) always draw.
]]

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Choreo = require(script.Parent.Parent.Choreo)
local Debris = require(script.Parent.Parent.Debris)
local Feel = require(script.Parent.Parent.Feel)
local Kits = require(script.Parent.Parent.Kits)
local Moves = require(script.Parent.Parent.Moves)
local Pool = require(script.Parent.Parent.Pool)
local Quality = require(script.Parent.Parent.Quality)
local Sfx = require(script.Parent.Parent.Sfx)
local Shapes = require(script.Parent.Parent.Shapes)
local Space = require(script.Parent.Parent.Space)
local T = require(script.Parent.Parent.Textures)

local WHITE_HOT = Color3.fromRGB(255, 248, 215)
local YELLOW = Color3.fromRGB(255, 205, 70)
local ORANGE = Color3.fromRGB(255, 110, 30)
local SOOT = Color3.fromRGB(22, 14, 12)
local ASH_GREY = Color3.fromRGB(120, 112, 108)
local SKY_FIRE = Color3.fromRGB(255, 120, 35) -- laid over the sky while the ring burns
local UP = Vector3.yAxis
local FLAT = Enum.ParticleOrientation.VelocityPerpendicular
local PARALLEL = Enum.ParticleOrientation.VelocityParallel

local OPEN_AT = 0.5 -- seconds after the cast: the flare reaches the sky and the ring opens
local OPEN_TIME = 0.35 -- the ring pops open over this long
local COLLAPSE = 0.25 -- the ring falls in on itself; then the last meteor leaves
local RING = 17 -- the sky ring's radius, studs
local LATE = 2 -- frames the black twin trails its bright layer
local FOLLOW = 45 -- studs/s the drawn ring may move to catch up with the server's circle
local MAX_BODIES = 8 -- meteor bodies in the air at once on a full-quality device
local SKY_RANGE = 150 -- the sky changes colour for players this close to the circle
local ASH_TIME = 2

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "Skybrand." .. key
	return props :: any
end

-- Emitter looks (sizes in studs at scale 1) ----------------------------------------------------------------------

-- the meteor's burning skin: short-lived flame puffs shed along the fall
local FLAME = spec("flame", {
	texture = T.flameLoop,
	size = { 3, 2.4, 0.4 },
	life = { 0.18, 0.3 },
	speed = { 0, 2 },
	rot = { 0, 360 },
	rotSpeed = { -300, 300 },
	emission = 0.7,
	brightness = 3,
	tint = ORANGE,
	shades = { 0.4, 0, -0.5 },
	alpha = { 0, 0.1, 1 },
	flipbook = false,
	rate = 90,
})
-- the black smoke it drags (normal blending: additive black is invisible)
local SOOT_TRAIL = spec("sootTrail", {
	texture = T.smokeToon,
	size = { 2.2, 3.4, 4.2 },
	life = { 0.5, 0.8 },
	speed = { 0, 2 },
	rot = { 0, 360 },
	rotSpeed = { -60, 60 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.1, 0, 0 },
	alpha = { 0.3, 0.5, 1 },
	zOffset = -1,
	rate = 60,
})
local GLARE = spec("glare", {
	texture = T.flare,
	size = { 5, 4 },
	life = { 0.05, 0.08 },
	speed = { 0, 0 },
	rot = { 0, 360 },
	emission = 1,
	brightness = 8,
	tint = WHITE_HOT,
	shades = { 0, 0.3 },
	alpha = { 0.1, 0.6 },
	locked = true,
	rate = 40,
})
local BURST = spec("burst", {
	texture = T.fireBurst,
	size = { 1.5, 2.6, 3 },
	life = { 0.4, 0.45 },
	speed = { 0, 0.5 },
	rot = { 0, 360 },
	emission = 0.85,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.7, 0.1, -0.55 },
	alpha = { 0, 0, 1 },
})
local STAR = spec("star", {
	texture = T.impactStar,
	size = { 0.6, 3, 3.4 },
	life = { 0.08, 0.12 },
	speed = { 0, 0 },
	rot = { 0, 360 },
	emission = 1,
	brightness = 12,
	tint = YELLOW,
	shades = { 0.8, 0.4 },
	alpha = { 0, 0, 1 },
})
local SHOCK = spec("shock", {
	texture = T.shockRing,
	size = { 0.3, 1.8, 2 },
	life = { 0.3, 0.3 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = FLAT,
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0.1 },
	alpha = { 0, 0.2, 1 },
})
local SPARKS = spec("sparks", {
	texture = T.emberStreak,
	size = { 0.45, 0.35, 0 },
	life = { 0.35, 0.7 },
	speed = { 25, 50 },
	spread = 70,
	drag = 3,
	accel = Vector3.new(0, -30, 0),
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0, -0.3 },
	orient = PARALLEL,
})
local SMOKE = spec("smoke", {
	texture = T.smokeToon,
	size = { 1.5, 3.2, 4.2 },
	life = { 0.8, 1.3 },
	speed = { 2, 7 },
	drag = 1.5,
	accel = Vector3.new(0, 5, 0),
	rot = { 0, 360 },
	rotSpeed = { -40, 40 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.15, 0, -0.1 },
	alpha = { 0.2, 0.4, 1 },
	zOffset = -1,
})
-- tongues of fire licking off the sky ring (seen from 80 studs below, so they are large)
local SKY_FLAME = spec("skyFlame", {
	texture = T.flameLoop,
	size = { 5, 8, 2.5 },
	life = { 0.45, 0.7 },
	speed = { 7, 13 },
	spread = 18,
	rot = { -20, 20 },
	emission = 0.6,
	brightness = 3,
	tint = ORANGE,
	shades = { 0.5, 0, -0.55 },
	alpha = { 0, 0.1, 1 },
	flipbook = false,
	rate = 9,
})
-- soot rolling off the ring: the black accent against the bright sky
local SKY_SOOT = spec("skySoot", {
	texture = T.smokeToon,
	size = { 6, 11, 14 },
	life = { 1.1, 1.6 },
	speed = { 2, 5 },
	spread = 40,
	rot = { 0, 360 },
	rotSpeed = { -25, 25 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.1, 0, 0 },
	alpha = { 0.35, 0.5, 1 },
	zOffset = -3,
	rate = 3,
})
-- the sky inside the ring glows: one wide flat disc of light that rides the ring
local SKY_GLOW = spec("skyGlow", {
	texture = T.disc,
	size = { 2, 2.1 },
	life = { 0.5, 0.5 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = FLAT,
	locked = true,
	emission = 1,
	brightness = 2,
	tint = ORANGE,
	shades = { 0.3, 0.1 },
	alpha = { 1, 0.72, 1 },
	zOffset = -4,
	rate = 6,
})
-- embers raining out of the ring between the meteors
local SKY_EMBER = spec("skyEmber", {
	texture = T.emberStreak,
	size = { 0.45, 0.35, 0 },
	life = { 0.9, 1.5 },
	speed = { 20, 45 },
	spread = 25,
	accel = Vector3.new(0, -30, 0),
	emission = 1,
	brightness = 4,
	tint = ORANGE,
	shades = { 0.3, 0, -0.4 },
	orient = PARALLEL,
	rate = 14,
})
-- low flames left in a crater
local CRATER_FLAME = spec("craterFlame", {
	texture = T.flameLoop,
	size = { 1.2, 1.9, 0.4 },
	life = { 0.35, 0.6 },
	speed = { 1, 4 },
	spread = 25,
	accel = Vector3.new(0, 7, 0),
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
	rate = 14,
})
-- ash: grey flakes drifting down, no glow
local ASH = spec("ash", {
	texture = T.debris,
	size = { 0.28, 0.28, 0.2 },
	life = { 3, 4 },
	speed = { 2.5, 5 },
	spread = 25,
	drag = 0.4,
	rot = { 0, 360 },
	rotSpeed = { -120, 120 },
	emission = 0,
	brightness = 1,
	tint = ASH_GREY,
	shades = { 0.25, 0, -0.3 },
	alpha = { 1, 0.1, 0.1, 1 },
})
-- a few flakes still glow
local ASH_EMBER = spec("ashEmber", {
	texture = T.dot,
	size = { 0.22, 0.16, 0 },
	life = { 2, 3 },
	speed = { 2, 4 },
	spread = 30,
	drag = 0.4,
	emission = 1,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.5, 0, -0.4 },
})

-- Poses (Fx/Moves; hands are studs from the shoulder in the chest's frame: right, up, back) ----------------------

-- coiled: the right fist cocked at the hip, weight low
local COIL: Moves.Pose = {
	drop = 0.7,
	root = { -10, -12, 0 },
	waist = { -12, -25, 0 },
	neck = { -5, 20, 0 },
	rHand = { 0.5, -0.7, 0.5 },
	lHand = { -0.4, 0.4, -1.1 },
	lFoot = { -0.4, 0, -0.5 },
	rFoot = { 0.5, 0, 0.5 },
}
-- the punch at the sky: right fist straight up, left fist ripped back to the hip, back arched, eyes up
local PUNCH: Moves.Pose = {
	drop = 0.1,
	root = { 10, 10, -4 },
	waist = { 22, 18, 0 },
	neck = { 32, -8, 0 },
	rHand = { 0.2, 2.5, -0.1 },
	rWrist = { -15, 0, 0 },
	lHand = { -0.5, -0.9, 0.5 },
	lElbow = { -0.6, -0.2, 1 },
	lFoot = { -0.6, 0, -0.5 },
	rFoot = { 0.6, 0, 0.6 },
	rToe = -15,
}
-- the hand opens: the arm eases out to the side of the head, palm to the sky, the ring answers
local OPEN: Moves.Pose = {
	drop = 0.2,
	root = { 6, 6, 0 },
	waist = { 14, 10, 0 },
	neck = { 26, -6, 0 },
	rHand = { 0.9, 2.1, -0.3 },
	rWrist = { -55, 0, 20 },
	lHand = { -0.7, -0.8, 0.2 },
	lFoot = { -0.6, 0, -0.4 },
	rFoot = { 0.6, 0, 0.5 },
}
-- the reach before the fist closes: arm high, palm open (upper body only: the caster may be running)
local REACH: Moves.Pose = {
	waist = { 12, 10, 0 },
	neck = { 22, -6, 0 },
	rHand = { 0.7, 2.3, -0.4 },
	rWrist = { -50, 0, 15 },
}
-- the fist closes and drags the sky down: elbow whipped down to the ribs, shoulders dropped over it
local CLENCH: Moves.Pose = {
	waist = { -14, -14, 0 },
	neck = { -10, 8, 0 },
	rHand = { 0.5, 0.1, -0.9 },
	rElbow = { 0.8, -1, 0.2 },
	rWrist = { 35, 0, 0 },
	lHand = { -0.6, -0.8, 0.3 },
}
local PUNCH_UP: Moves.Move = {
	keys = {
		{ s = 0, pose = COIL },
		{ s = 0.07, pose = PUNCH, ease = "whip" }, -- the punch: 4 frames, hard stop
		{ s = 0.45, pose = PUNCH, ease = "linear" }, -- held while the flare climbs
		{ s = 0.55, pose = OPEN, ease = "pop" }, -- the hand opens as the ring does
		{ s = 0.85, pose = OPEN, ease = "linear" },
	},
}
local FIST_CLOSE: Moves.Move = {
	legs = 0,
	keys = {
		{ s = 0, pose = REACH },
		{ s = 0.1, pose = REACH, ease = "out" },
		{ s = 0.17, pose = CLENCH, ease = "whip" }, -- the fist drops: the ring is already falling in
		{ s = 0.6, pose = CLENCH, ease = "linear" }, -- held until the last meteor is nearly down
	},
}

-- The sky's colour (one post effect on this client): warm false day, the blast, then ash ---------------------------

local sky: ColorCorrectionEffect? = nil
local skyTween: Tween? = nil
local NEUTRAL = { TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0, Contrast = 0 }
local WARM = { TintColor = Color3.fromRGB(255, 226, 198), Brightness = 0.04, Saturation = 0.15, Contrast = 0.08 }
local BLAST = { TintColor = Color3.fromRGB(255, 236, 200), Brightness = 0.28, Saturation = 0.1, Contrast = 0.2 }
local ASHEN = { TintColor = Color3.fromRGB(226, 214, 210), Brightness = 0, Saturation = -0.3, Contrast = 0.05 }

local function skyTo(look: { [string]: any }, seconds: number, delay: number?)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	local effect = if sky and sky.Parent == camera then sky else Instance.new("ColorCorrectionEffect")
	effect.Name = "SkybrandSky"
	effect.Parent = camera
	sky = effect
	if skyTween then
		skyTween:Cancel()
	end
	if seconds <= 0 then
		for property, value in look do
			(effect :: any)[property] = value
		end
		return
	end
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0)
	local tween = TweenService:Create(effect, info, look)
	skyTween = tween
	tween:Play()
end

-- The sky itself: a dome far beyond the map, see-through, that lays its colour over the skybox (a post effect
-- can only multiply the blue; this turns it to fire). `alpha` are its transparency keys over `life`. The dome
-- mesh has a jagged skirt, so it sits 40% sunk: the skirt is under the horizon.
local DOME = 3000
local function skyDome(center: Vector3, color: Color3, life: number, alpha: { number }): Part?
	if GuiService.ReducedMotionEnabled then
		return nil
	end
	return Shapes.play("dome", {
		cframe = CFrame.new(center - UP * DOME * 0.4),
		base = true,
		from = Vector3.new(DOME * 2, DOME, DOME * 2),
		to = Vector3.new(DOME * 2, DOME, DOME * 2),
		color = color,
		life = life,
		alpha = alpha,
	})
end

-- A circle of fire: four quarter-arc beams round a centre part, facing the camera ---------------------------------

type Circle = { part: Part, attachments: { Attachment }, beams: { Beam } }
local ARC = 0.5523 -- control-point distance of a quarter circle, as a share of the radius

local function circle(texture: string, color: Color3, emission: number, brightness: number, speed: number): Circle
	local part = Pool.part("SkybrandCircle")
	local attachments: { Attachment } = {}
	for index = 1, 4 do
		local attachment = Instance.new("Attachment")
		attachment.Parent = part
		attachments[index] = attachment
	end
	local beams: { Beam } = {}
	for index = 1, 4 do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = attachments[index], attachments[index % 4 + 1]
		beam.FaceCamera = true
		beam.Segments = 18
		beam.Texture = texture
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureSpeed = speed
		beam.Color = ColorSequence.new(color)
		beam.LightEmission = emission
		beam.LightInfluence = 0
		beam.Brightness = brightness
		beam.Parent = part
		beams[index] = beam
	end
	return { part = part, attachments = attachments, beams = beams }
end

-- Puts a circle at `center` with this radius, ribbon width and transparency.
local function shapeCircle(ring: Circle, center: Vector3, radius: number, width: number, alpha: number)
	ring.part.CFrame = CFrame.new(center)
	for index, attachment in ring.attachments do
		local angle = (index - 1) * math.pi / 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		-- its X axis runs along the circle: a beam leaves and arrives along it (CurveSize)
		attachment.CFrame = CFrame.fromMatrix(out * radius, Vector3.new(-out.Z, 0, out.X), UP)
	end
	for _, beam in ring.beams do
		beam.CurveSize0, beam.CurveSize1 = radius * ARC, radius * ARC
		beam.Width0, beam.Width1 = width, width
		local arc = radius * math.pi / 2
		beam.TextureLength = math.max(arc / math.max(math.floor(arc / (width * 2.5) + 0.5), 1), 0.5)
		beam.Transparency = NumberSequence.new(alpha)
	end
end

-- Things that fly: the flare (up) and the meteors (down) -----------------------------------------------------------

type Flight = {
	t0: number, -- server time of the event
	leaves: number, -- seconds after t0 the body appears at `from`
	lands: number, -- seconds after t0 it reaches `to`
	from: Vector3,
	to: Vector3,
	size: number, -- 1 = a storm meteor
	body: boolean, -- false: over the Quality cap, only the shadow and the landing draw
	flying: boolean,
	flame: Pool.Unit?,
	soot: Pool.Unit?,
	glare: Pool.Unit?,
	trail: Pool.TrailUnit?,
	shadow: Part?,
	shadowFrom: number, -- the shadow's radius at t0 ...
	shadowTo: number, -- ... and as it lands
	onLand: () -> (),
}

type Storm = {
	caster: Model,
	target: Vector3, -- the circle's centre on the ground, from the server
	shown: Vector3, -- where the ring is drawn (it follows `target`)
	height: number,
	radius: number,
	opened: number, -- os.clock() when the ring opened
	closing: number?, -- os.clock() when it began to fall in
	finale: boolean, -- it closes into the last meteor (else it just goes out)
	deadline: number, -- os.clock() by which it is gone whatever happened (a lost event)
	near: boolean, -- this client's sky changes colour
	core: Circle,
	body: Circle,
	black: Circle,
	brand: Circle,
	trace: { Vector3 }, -- the last few drawn centres: the black twin runs LATE frames behind
	units: { { unit: Pool.Unit, angle: number } }, -- flame tongues, soot, embers round the ring
	dome: Part?, -- the burning sky
	glow: Pool.Unit?,
	loop: Sfx.Handle,
	pulseAt: number,
}

local flights: { Flight } = {}
local storms: { [Model]: Storm } = {}
local bodies = 0
local stepping: RBXScriptConnection? = nil

local function rumble(at: Vector3, amount: number, range: number)
	if Space.nearMe(at, range) then
		Feel.shake(amount)
	end
end

-- A three-layer shape: the bright one now, its black twin 110% the size LATE frames later.
local function twinned(kind: Shapes.Kind, options: Shapes.Options)
	Shapes.play(kind, options)
	task.delay(LATE / 60, function()
		local twin = table.clone(options)
		twin.from, twin.to = options.from * 1.1, options.to * 1.1
		twin.color = SOOT
		twin.material = Enum.Material.SmoothPlastic
		twin.life = math.max(options.life - LATE / 60, 0.03)
		Shapes.play(kind, twin)
	end)
end

-- The flying body for the rest of a flight: white core, cone tail (apex trailing), black twin, flame and smoke.
local function launch(flight: Flight, age: number)
	local left = flight.lands - age
	local path = flight.to - flight.from
	if left <= 0.03 or path.Magnitude < 1 then
		return
	end
	local velocity = path / (flight.lands - flight.leaves)
	local at = flight.to - velocity * left
	local direction = path.Unit
	local size = flight.size
	flight.flying = true
	bodies += 1
	Shapes.play("ball", {
		cframe = CFrame.new(at),
		from = Vector3.one * 2 * size,
		to = Vector3.one * 2 * size,
		color = WHITE_HOT,
		life = left,
		alpha = { 0, 0 },
		drift = velocity,
	})
	-- the cones open along +Z (the way it flies), so the apex trails; a cone's centre sits half its length
	-- behind the head. A short yellow one inside a long orange one, and the orange one's black twin.
	local function tail(length: number, width: number, color: Color3, alpha: number, twin: boolean)
		local options: Shapes.Options = {
			cframe = CFrame.lookAlong(at - direction * length * 0.42, -direction),
			from = Vector3.new(width, width, length),
			to = Vector3.new(width, width, length),
			color = color,
			life = left,
			alpha = { alpha, alpha },
			drift = velocity,
		}
		if twin then
			twinned("cone", options)
		else
			Shapes.play("cone", options)
		end
	end
	tail(8 * size, 2 * size, YELLOW, 0.1, false)
	tail(15 * size, 2.7 * size, ORANGE, 0.35, true)
	flight.flame = Pool.stream(FLAME, CFrame.new(at), ORANGE, size, 90)
	flight.soot = Pool.stream(SOOT_TRAIL, CFrame.new(at), SOOT, size, 60)
	flight.glare = Pool.stream(GLARE, CFrame.new(at), WHITE_HOT, size, 40)
	flight.trail = Pool.trail(at, ORANGE, 3 * size, 0.35)
end

local function land(flight: Flight)
	if flight.flying then
		flight.flying = false
		bodies -= 1
	end
	if flight.flame then
		Pool.finish(flight.flame)
	end
	if flight.soot then
		Pool.finish(flight.soot)
	end
	if flight.glare then
		Pool.finish(flight.glare)
	end
	if flight.trail then
		Pool.dropTrail(flight.trail)
	end
	if flight.shadow then
		flight.shadow:Destroy()
	end
	flight.onLand()
end

local function stepFlight(flight: Flight, now: number): boolean
	local age = now - flight.t0
	if age >= flight.lands then
		land(flight)
		return false
	end
	local shadow = flight.shadow
	if shadow then
		-- the tell: a dark disc that closes on the landing point as the meteor comes down
		local t = math.clamp(age / flight.lands, 0, 1)
		local radius = flight.shadowFrom + (flight.shadowTo - flight.shadowFrom) * t
		shadow.Size = Vector3.new(0.1, radius * 2, radius * 2)
		shadow.Transparency = 0.75 - 0.5 * t
	end
	if age >= flight.leaves then
		if not flight.flying and flight.body then
			flight.body = false -- once
			launch(flight, age)
		end
		if flight.flying then
			local t = (age - flight.leaves) / (flight.lands - flight.leaves)
			local at = flight.from:Lerp(flight.to, t)
			if flight.flame then
				flight.flame.attachment.WorldPosition = at
			end
			if flight.soot then
				flight.soot.attachment.WorldPosition = at
			end
			if flight.glare then
				flight.glare.attachment.WorldPosition = at
			end
			if flight.trail then
				flight.trail.part.Position = at
			end
		end
	end
	return true
end

local function endStorm(storm: Storm)
	if storms[storm.caster] == storm then
		storms[storm.caster] = nil
	end
	for _, ring in { storm.core, storm.body, storm.black, storm.brand } do
		ring.part:Destroy()
	end
	for _, entry in storm.units do
		Pool.finish(entry.unit)
	end
	if storm.dome and not storm.finale then
		storm.dome.Parent = nil -- no finale: the sky goes back at once (Shapes drops a shape without a parent)
	end
	if storm.glow then
		Pool.finish(storm.glow)
	end
	storm.loop:stop(0.3)
end

local function pop(t: number): number -- 0 -> 1 with an overshoot (the ring snaps open past its size)
	local s = 1.9
	local u = t - 1
	return 1 + (s + 1) * u ^ 3 + s * u ^ 2
end

local function stepStorm(storm: Storm, dt: number)
	local now = os.clock()
	local closing = storm.closing
	if now > storm.deadline or (closing and now - closing >= COLLAPSE) then
		if closing == nil and storm.near then
			skyTo(NEUTRAL, 0.6) -- its ending never arrived: the sky must not stay warm
		end
		endStorm(storm)
		return
	end
	-- follow the server's circle
	local gap = storm.target - storm.shown
	local reach = FOLLOW * dt
	storm.shown = if gap.Magnitude <= reach then storm.target else storm.shown + gap.Unit * reach
	local center = storm.shown + UP * storm.height
	table.insert(storm.trace, 1, center)
	storm.trace[LATE + 2] = nil
	-- its size: pops open, breathes, then falls in on itself
	local age = now - storm.opened
	local scale = if age < OPEN_TIME then pop(age / OPEN_TIME) else 1 + 0.025 * math.sin(age * 7)
	local heat = 0 -- 0..1 as it collapses: thicker, brighter
	if closing then
		heat = math.clamp((now - closing) / COLLAPSE, 0, 1)
		scale *= 1 - heat ^ 2
	end
	local radius = RING * scale
	shapeCircle(storm.core, center, radius, 1.6 + 3 * heat, 0)
	shapeCircle(storm.body, center, radius, 7 + 4 * heat, 0.1)
	shapeCircle(storm.black, storm.trace[#storm.trace], radius * 1.1, 10, 0.25)
	-- the brand on the ground: where the storm is now (everyone reads it)
	local pulse = 0.35 + 0.15 * math.sin(age * 9)
	shapeCircle(storm.brand, Space.ground(storm.shown) + UP * 0.15, storm.radius * math.min(scale, 1), 0.5, pulse)
	-- tongues of fire, soot and embers ride the ring, which turns slowly
	for _, entry in storm.units do
		local unit = entry.unit
		local angle = entry.angle + age * 0.5
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local at = center + out * radius
		if unit.spec == SKY_EMBER then
			unit.attachment.WorldCFrame = Space.facing(center + out * radius * 0.6, -UP) -- they rain out of it
		elseif unit.spec == SKY_SOOT then
			unit.attachment.WorldCFrame = Space.facing(at + UP * 3, out + UP)
		else
			-- tongues lick outward and up, off the ring
			unit.attachment.WorldCFrame = Space.facing(at, out * 0.7 + UP)
		end
	end
	if storm.glow then
		storm.glow.attachment.WorldCFrame = CFrame.new(center)
	end
	-- a halo sheds off the ring now and then
	if closing == nil and now >= storm.pulseAt and Quality.extras() then
		storm.pulseAt = now + 0.9
		Shapes.play("halo", {
			cframe = CFrame.new(center),
			from = Vector3.new(radius * 2, 0.6, radius * 2),
			to = Vector3.new(radius * 3.1, 0.2, radius * 3.1),
			color = YELLOW,
			life = 0.5,
			alpha = { 0.3, 1 },
		})
	end
end

local function step(dt: number)
	local now = workspace:GetServerTimeNow()
	for index = #flights, 1, -1 do
		if not stepFlight(flights[index], now) then
			table.remove(flights, index)
		end
	end
	for _, storm in storms do
		stepStorm(storm, dt)
	end
	if #flights == 0 and next(storms) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function run()
	if stepping == nil then
		stepping = RunService.RenderStepped:Connect(step)
	end
end

local function fly(flight: Flight)
	flight.body = flight.body and bodies < Quality.count(MAX_BODIES)
	table.insert(flights, flight)
	run()
end

-- The dark disc under a falling meteor.
local function shadowAt(spot: Vector3, radius: number): Part
	local shadow = Pool.part("SkybrandShadow")
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Color = Color3.new(0, 0, 0)
	shadow.Transparency = 0.75
	shadow.Size = Vector3.new(0.1, radius * 2, radius * 2)
	shadow.CFrame = CFrame.new(Space.ground(spot) + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
	return shadow
end

-- A storm meteor lands: a white ring snaps out, the fire burst, sparks, smoke, scorch and flung rocks.
local function burst(spot: Vector3, radius: number, glow: boolean)
	local at = Space.ground(spot)
	Sfx.play("fire_explosion_small", at, { volume = 0.8, pitch = 0.9 + math.random() * 0.25 })
	Pool.burst(BURST, CFrame.new(at + UP * 1.2), ORANGE, radius / 2.2, 1)
	Pool.burst(STAR, CFrame.new(at + UP), YELLOW, radius / 2.4, 1)
	Pool.burst(SHOCK, CFrame.new(at), YELLOW, radius * 1.6, 1)
	Pool.burst(SPARKS, CFrame.new(at), YELLOW, 1, Quality.count(10))
	Pool.burst(SMOKE, CFrame.new(at + UP), SOOT, radius / 3, Quality.count(4))
	twinned("ring", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.5, radius * 0.6, radius * 0.5),
		to = Vector3.new(radius * 2.3, 0.2, radius * 2.3),
		color = WHITE_HOT,
		life = 0.22,
		alpha = { 0, 1 },
	})
	Pool.flash(at + UP * 2, ORANGE, 16)
	local floor = Space.floor(spot)
	if floor then
		if glow then
			Debris.mark(floor, T.crack, radius * 1.8, 5, ORANGE, 0.05) -- a crater that keeps glowing
		else
			Debris.mark(floor, T.scorch, radius * 2, 5, nil, 0.15)
		end
		if Quality.extras() then
			Debris.fling(floor, 3, 30, 0.3)
		end
	end
	rumble(at, 0.3, 30)
end

-- Ash drifts down over the crater for ASH_TIME, a few flakes still glowing, and low flames burn in it.
local function ashFall(spot: Vector3, radius: number)
	local cloud = Pool.part("SkybrandAsh")
	cloud.Size = Vector3.new(radius * 5, 1, radius * 5)
	cloud.CFrame = CFrame.new(spot + UP * 15)
	for look, rate in { [ASH] = 70, [ASH_EMBER] = 12 } do
		local emitter = Pool.make(look, ASH_GREY, 1)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Rate = Quality.count(rate)
		emitter.Enabled = true
		emitter.Parent = cloud
		task.delay(ASH_TIME, function()
			emitter.Enabled = false
		end)
	end
	task.delay(ASH_TIME + 4.2, cloud.Destroy, cloud)
	for index = 1, Quality.count(4) do
		local angle = index * 2.4
		local at = Space.ground(spot + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.45)
		local flame = Pool.stream(CRATER_FLAME, CFrame.new(at), ORANGE, 1.3, 14)
		if flame then
			task.delay(ASH_TIME, Pool.finish, flame)
		end
	end
	Sfx.play("crackle_loop", spot, { volume = 0.7, duration = ASH_TIME })
end

-- The last meteor lands: the blast.
local function blast(spot: Vector3, radius: number, mine: boolean)
	local at = Space.ground(spot)
	Sfx.play("fire_explosion_big", at)
	Sfx.play("bass_boom", at)
	Sfx.play("shockwave", at)
	task.delay(0.3, Sfx.play, "rock_debris", at)
	-- white-hot heart, fire dome and its black twin, a column of light, shock rings along the ground and in the air
	Shapes.play("ball", {
		cframe = CFrame.new(at + UP * 2),
		from = Vector3.one * radius * 0.8,
		to = Vector3.one * radius * 2.6,
		color = WHITE_HOT,
		life = 0.14,
		alpha = { 0, 1 },
	})
	twinned("dome", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.8, radius * 0.5, radius * 0.8),
		to = Vector3.new(radius * 2.8, radius * 1.6, radius * 2.8),
		color = ORANGE,
		life = 0.45,
		alpha = { 0.05, 0.3, 1 },
	})
	Shapes.play("column", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.9, 50, radius * 0.9),
		to = Vector3.new(0.4, 70, 0.4),
		color = WHITE_HOT,
		life = 0.3,
		alpha = { 0, 0.4, 1 },
	})
	twinned("twister", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.8, radius * 1.5, radius * 0.8),
		to = Vector3.new(radius * 1.6, radius * 4.5, radius * 1.6),
		color = ORANGE,
		life = 0.55,
		spin = 700,
		alpha = { 0.1, 0.4, 1 },
	})
	for index, delay in { 0, 0.07, 0.16 } do
		task.delay(delay, function()
			twinned("ring", {
				cframe = CFrame.new(at),
				base = true,
				from = Vector3.new(radius, radius * 0.8, radius),
				to = Vector3.new(radius * (3 + index * 1.4), 0.3, radius * (3 + index * 1.4)),
				color = if index == 1 then WHITE_HOT else YELLOW,
				life = 0.35 + index * 0.08,
				alpha = { 0, 1 },
			})
		end)
	end
	Shapes.play("halo", {
		cframe = CFrame.new(at + UP * radius * 1.4),
		from = Vector3.new(radius, 0.5, radius),
		to = Vector3.new(radius * 5, 0.15, radius * 5),
		color = WHITE_HOT,
		life = 0.4,
		alpha = { 0, 1 },
	})
	Pool.burst(STAR, CFrame.new(at + UP * 2), WHITE_HOT, radius * 0.9, 2)
	Pool.burst(SHOCK, CFrame.new(at), YELLOW, radius * 3.2, 2)
	for _, height in { 0.3, 1, 1.9 } do
		Pool.burst(BURST, CFrame.new(at + UP * radius * height), ORANGE, radius * (0.75 - height * 0.15), 2)
	end
	Pool.burst(SPARKS, CFrame.new(at + UP), YELLOW, 1.6, Quality.count(36))
	-- the black: a smoke stalk climbing out of the fire
	for index = 0, 3 do
		task.delay(0.08 + index * 0.07, function()
			Pool.burst(SMOKE, CFrame.new(at + UP * radius * (0.4 + index * 0.6)), SOOT, radius * 0.5, Quality.count(5))
		end)
	end
	Pool.flash(at + UP * 4, ORANGE, 24)
	local floor = Space.floor(spot)
	if floor then
		Debris.crater(floor, radius * 0.6, 14, 6)
		Debris.slabs(floor, radius * 0.95, 8, 6)
		Debris.fling(floor, 12, 48, 0.6)
		Debris.mark(floor, T.scorch, radius * 2.6, 8, nil, 0.1)
		Debris.mark(floor, T.crack, radius * 2.2, 7, ORANGE, 0.02)
	end
	-- the screen: the hard anime cut for those in it, a kick for those near, and always a kick for the caster
	if Space.nearMe(at, 40) then
		if Quality.extras() then
			Feel.impactFrame(true, Space.bodiesNear(at, radius * 1.6))
			Feel.blur(14, 0.4)
		else
			Feel.impactFrame()
		end
		Feel.shake(1.4)
		Feel.shakeAlong(-UP, 1)
		Feel.zoomKick(10, 0.5)
		Feel.tilt(if math.random() < 0.5 then -7 else 7, 0.5)
		Feel.vignette(ORANGE, 0.7, 0.5)
	elseif Space.nearMe(at, 100) or mine then
		Feel.impactFrame()
		Feel.shake(0.7)
		Feel.zoomKick(7, 0.45)
	end
	if Space.nearMe(at, SKY_RANGE) then
		skyTo(BLAST, 0)
		skyTo(ASHEN, 0.45, 0.06)
		skyDome(spot, Color3.fromRGB(70, 56, 52), ASH_TIME + 0.6, { 0.42, 0.5, 0.65, 1 }) -- the ash sky
		task.delay(ASH_TIME * 0.6, skyTo, NEUTRAL, ASH_TIME * 0.6)
	end
	task.delay(0.25, ashFall, spot, radius)
end

-- Events ----------------------------------------------------------------------------------------------------------

local function vector(value: any): Vector3?
	return if typeof(value) == "Vector3" and value == value then value else nil
end

local function number(value: any, low: number, high: number, default: number): number
	return if type(value) == "number" and value == value then math.clamp(value, low, high) else default
end

-- The burning ring opens over the circle (the flare just got there).
local function openRing(caster: Model, center: Vector3, height: number, radius: number, left: number)
	local old = storms[caster]
	if old then
		endStorm(old)
	end
	local at = center + UP * height
	local near = Space.nearMe(center, SKY_RANGE)
	local storm: Storm = {
		caster = caster,
		target = center,
		shown = center,
		height = height,
		radius = radius,
		opened = os.clock(),
		closing = nil,
		finale = false,
		deadline = os.clock() + left + 2,
		near = near,
		core = circle(Kits.RAY, WHITE_HOT, 1, 6, 0),
		body = circle(T.flameStrip, ORANGE, 0.75, 3, 1.6),
		black = circle(T.flameStrip, SOOT, 0, 1, 1.1),
		brand = circle(Kits.RAY, ORANGE, 1, 4, 0),
		trace = {},
		units = {},
		glow = Pool.stream(SKY_GLOW, CFrame.new(at), ORANGE, RING * 1.25, 6),
		loop = Sfx.loop("flame_loop", Space.ground(center), { volume = 1.2 }),
		pulseAt = os.clock() + 0.6,
	}
	for _, beam in storm.black.beams do
		beam.ZOffset = -2 -- behind its bright layers
	end
	local function ride(look: Kits.Spec, amount: number, scale: number)
		local count = Quality.count(amount)
		for index = 1, count do
			local unit = Pool.stream(look, CFrame.new(at), ORANGE, scale, look.rate)
			if unit then
				table.insert(storm.units, { unit = unit, angle = (index + math.random() * 0.4) / count * math.pi * 2 })
			end
		end
	end
	ride(SKY_FLAME, 9, 1)
	ride(SKY_SOOT, 5, 1)
	ride(SKY_EMBER, 4, 1)
	storms[caster] = storm
	run()
	-- the bloom: a white flash where the flare burst, halos racing out, a deep boom
	Sfx.play("bass_boom", Space.ground(center), { pitch = 0.7 })
	Sfx.play("fire_ignite", Space.ground(center), { volume = 1.2, pitch = 0.8 })
	Shapes.play("ball", {
		cframe = CFrame.new(at),
		from = Vector3.one * 3,
		to = Vector3.one * 16,
		color = WHITE_HOT,
		life = 0.16,
		alpha = { 0, 1 },
	})
	for index, color in { WHITE_HOT, YELLOW } do
		Shapes.play("halo", {
			cframe = CFrame.new(at),
			from = Vector3.new(4, 0.8, 4),
			to = Vector3.new(RING * (2 + index), 0.2, RING * (2 + index)),
			color = color,
			life = 0.3 + index * 0.1,
			alpha = { 0.3, 1 },
		})
	end
	Pool.burst(BURST, CFrame.new(at), ORANGE, 6, 3)
	Pool.burst(SKY_SOOT, CFrame.new(at), SOOT, 1.2, Quality.count(6))
	if near then
		-- false day: the sky turns to fire until the last meteor lands (left + its fall), the world warms
		local life = left + 0.8
		storm.dome = skyDome(center, SKY_FIRE, life, { 1, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.4, 0.35 })
		skyTo(WARM, 0.35)
		Feel.shake(0.35)
	end
end

-- Skybrand: the punch, the flare, the caster's glance up, then the ring.
Choreo.register("Skybrand", function(context)
	local fx = context.fx
	local caster: Model = fx.caster
	local center = vector(fx.center)
	local root = caster:FindFirstChild("HumanoidRootPart")
	if center == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	local height = number(fx.height, 20, 150, 80)
	local radius = number(fx.radius, 1, 20, 6)
	local seconds = number(fx.seconds, 1, 10, 5)
	local opensAt = math.min(OPEN_AT, number(fx.opens, 0.1, 2, 0.8))
	local skyPoint = center + UP * height
	if context.age() < opensAt then
		-- 0.0: the punch, and the flare leaves the fist
		Moves.play(caster, PUNCH_UP, 0)
		local hand = (Space.hand(caster, false) or root.Position) + UP * 2.5
		Sfx.play("fireball_launch", hand, { pitch = 1.5 })
		Sfx.play("fire_whoosh", hand, { pitch = 1.3 })
		Pool.burst(STAR, CFrame.new(hand), YELLOW, 1.2, 1)
		Pool.burst(BURST, CFrame.new(hand), ORANGE, 0.9, 1)
		Shapes.play("halo", {
			cframe = CFrame.new(hand),
			from = Vector3.new(1, 0.4, 1),
			to = Vector3.new(9, 0.1, 9),
			color = WHITE_HOT,
			life = 0.22,
			alpha = { 0, 1 },
		})
		Pool.flash(hand, ORANGE, 14)
		fly({
			t0 = context.t0,
			leaves = 0.05,
			lands = opensAt,
			from = hand,
			to = skyPoint,
			size = 0.6,
			body = true,
			flying = false,
			shadowFrom = 0,
			shadowTo = 0,
			onLand = function() end,
		})
		-- the caster's own view tilts up after the flare and comes back (part of the move, under 0.5 s)
		local camera = workspace.CurrentCamera
		if camera and context.mine(caster) and not GuiService.ReducedMotionEnabled then
			local eye, look = camera.CFrame.Position, camera.CFrame.LookVector
			local low = eye - look * 2.5 - UP * 1.5
			context.shot({
				{ t = 0, eye = eye, focus = eye + look * 30, fov = 70 },
				{ t = 0.16, eye = low, focus = root.Position:Lerp(skyPoint, 0.5), fov = 82 },
				{ t = 0.45, eye = low, focus = root.Position:Lerp(skyPoint, 0.8), fov = 80 },
			}, 0.48)
		end
	end
	-- 0.5: the ring opens
	context.at(opensAt, function()
		if caster.Parent and context.age() < seconds then
			openRing(caster, center, height, radius, seconds - context.age())
		end
	end)
end)

-- SkybrandDrop: the circle moved; maybe a meteor left the ring.
Choreo.register("SkybrandDrop", function(context)
	local fx = context.fx
	local storm = storms[fx.caster]
	local center = vector(fx.center)
	if storm and center then
		storm.target = center
	end
	local spot, from = vector(fx.spot), vector(fx.from)
	if spot == nil or from == nil then
		return
	end
	local fall = number(fx.fall, 0.1, 3, 0.6)
	local radius = number(fx.radius, 0.5, 12, 3.2)
	if context.age() >= fall then
		return -- it has landed already (a long stall)
	end
	-- it leaves from where the ring is drawn on this screen
	if storm then
		from = Vector3.new(from.X, storm.shown.Y + storm.height, from.Z)
	end
	Sfx.play("fireball_launch", spot, { pitch = 0.7, volume = 0.4 }) -- the falling whine
	local glow = math.random() < 0.34
	fly({
		t0 = context.t0,
		leaves = 0,
		lands = fall,
		from = from,
		to = Space.ground(spot) + UP * 1.2,
		size = 1,
		body = true,
		flying = false,
		shadow = shadowAt(spot, radius * 1.5),
		shadowFrom = radius * 1.5,
		shadowTo = radius * 0.25,
		onLand = function()
			burst(spot, radius, glow)
		end,
	})
end)

-- SkybrandFinale: the fist closes, the ring falls in and comes down as one.
Choreo.register("SkybrandFinale", function(context)
	local fx = context.fx
	local caster: Model = fx.caster
	local spot = vector(fx.spot)
	if spot == nil then
		return
	end
	local fall = number(fx.fall, 0.3, 3, 0.8)
	local radius = number(fx.radius, 1, 20, 7)
	if context.age() >= fall then
		return
	end
	local storm = storms[caster]
	local height = if storm then storm.height else 80
	local skyPoint = (if storm then storm.shown else spot) + UP * height
	if storm then
		storm.closing = os.clock()
		storm.finale = true
		storm.loop:stop(0.15) -- the roar cuts out: the fall is quiet
	end
	if not Moves.isPlaying(caster) then
		Moves.play(caster, FIST_CLOSE, 0) -- not over an attack of theirs that is playing
	end
	-- the ring's light is sucked to the middle
	Shapes.play("halo", {
		cframe = CFrame.new(skyPoint),
		from = Vector3.new(RING * 2.4, 0.5, RING * 2.4),
		to = Vector3.new(3, 0.5, 3),
		color = WHITE_HOT,
		life = COLLAPSE,
		alpha = { 0.6, 0 },
		ease = 1,
	})
	Sfx.play("whoosh_heavy", Space.ground(spot), { pitch = 0.55, volume = 0.8 })
	context.at(COLLAPSE, function()
		Shapes.play("ball", {
			cframe = CFrame.new(skyPoint),
			from = Vector3.one * 16,
			to = Vector3.one * 5,
			color = WHITE_HOT,
			life = 0.12,
			alpha = { 0, 0.6 },
		})
	end)
	local mine = context.mine(caster)
	fly({
		t0 = context.t0,
		leaves = math.min(COLLAPSE, fall * 0.5),
		lands = fall,
		from = skyPoint,
		to = Space.ground(spot) + UP * 3,
		size = 2.8,
		body = true,
		flying = false,
		shadow = shadowAt(spot, radius * 1.6),
		shadowFrom = radius * 1.6,
		shadowTo = radius * 0.5,
		onLand = function()
			blast(spot, radius, mine)
		end,
	})
end)

-- SkybrandEnd: the caster died mid-storm: the ring goes out and the sky cools.
Choreo.register("SkybrandEnd", function(context)
	local storm = storms[context.fx.caster]
	if storm then
		storm.closing = os.clock()
		if storm.near then
			skyTo(NEUTRAL, 0.6)
		end
	end
end)

return {}
