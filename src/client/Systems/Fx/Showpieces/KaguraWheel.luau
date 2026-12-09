--!strict
--[[
	Kagura Wheel on screen (Fire.FlameSweep; the clock is Shared.Abilities.Kagura). One press, about 1.5 s:
	1. the windup (the Cast event): the caster drops into a one-legged crouch, a hand on the ground, and ember
	   streaks are pulled in to the heel;
	2. the release: a full low heel sweep; a white ink-brush ring is drawn on the ground in step with the heel
	   (thin where the brush lands, heavy in the middle, a dry tail where it closes);
	3. a second turn, rising: the ring blooms. Twelve flame petals erupt one after another, each as the heel
	   passes it, and the stroke under each catches fire. The server hits each enemy as its petal lights;
	4. the freeze: the leg held high, the heel smoking, a shock ring and a scorched ring on the ground; embers
	   hang in the air.
	The caster's own camera swings 60 degrees against the spin, low, and comes back (part of the move).
	Colour script: white core, yellow, orange, deep red, then black (soot outlines and smoke) as the accent.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kagura = require(ReplicatedStorage.Shared.Abilities.Kagura)
local Choreo = require(script.Parent.Parent.Choreo)
local Debris = require(script.Parent.Parent.Debris)
local Feel = require(script.Parent.Parent.Feel)
local Kits = require(script.Parent.Parent.Kits)
local MoveBook = require(script.Parent.Parent.MoveBook)
local Moves = require(script.Parent.Parent.Moves)
local Pool = require(script.Parent.Parent.Pool)
local Quality = require(script.Parent.Parent.Quality)
local Sfx = require(script.Parent.Parent.Sfx)
local Shapes = require(script.Parent.Parent.Shapes)
local Space = require(script.Parent.Parent.Space)
local T = require(script.Parent.Parent.Textures)

local WHITE_HOT = Color3.fromRGB(255, 250, 225)
local YELLOW = Color3.fromRGB(255, 210, 70)
local ORANGE = Color3.fromRGB(255, 112, 28)
local RED = Color3.fromRGB(205, 38, 18)
local SOOT = Color3.fromRGB(16, 11, 10)
local DUST = Color3.fromRGB(150, 135, 115)
local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local PARALLEL = Enum.ParticleOrientation.VelocityParallel

local PETALS = Kagura.petals
local BLOOM = Kagura.bloom
local BLOOM_END = Kagura.lightsAt(PETALS)
local RING = 0.9 -- the ring's radius as a share of the reach
local FOLLOW = 0.07 -- seconds of follow-through after the last petal, into the held pose
local HOLD = 0.5 -- seconds after the last petal the held pose ends

-- Emitter looks ----------------------------------------------------------------------------------------------------

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "Kagura." .. key
	return props :: any
end

-- flame tongues racing up a petal
local PETAL_FLAME = spec("petalFlame", {
	texture = T.flameLoop,
	size = { 2.2, 3.4, 1.2 },
	life = { 0.28, 0.42 },
	speed = { 16, 30 },
	spread = 6,
	drag = 3,
	rot = { -8, 8 },
	emission = 0.6,
	brightness = 3,
	tint = ORANGE,
	shades = { 0.55, 0, -0.5 },
	flipbook = false,
})
-- the toon explosion at a petal's root (plays once)
local BURST = spec("burst", {
	texture = T.fireBurst,
	size = { 1.4, 2.4, 2.8 },
	life = { 0.36, 0.42 },
	speed = { 0, 0.5 },
	rot = { 0, 360 },
	emission = 0.85,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.7, 0.1, -0.55 },
	alpha = { 0, 0, 1 },
})
local SPARKS = spec("sparks", {
	texture = T.emberStreak,
	size = { 0.5, 0.35, 0 },
	life = { 0.3, 0.5 },
	speed = { 28, 50 },
	spread = 22,
	drag = 3.5,
	accel = Vector3.new(0, -22, 0),
	emission = 1,
	brightness = 7,
	tint = YELLOW,
	shades = { 0.7, 0, -0.3 },
	orient = PARALLEL,
})
-- embers that hang over the ring after the bloom
local EMBER = spec("ember", {
	texture = T.dot,
	size = { 0.32, 0.24, 0 },
	life = { 1.1, 1.6 },
	speed = { 3, 10 },
	spread = 35,
	drag = 2,
	accel = Vector3.new(0, 3.5, 0),
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.5, 0, -0.35 },
})
-- black cel smoke: the accent (normal blending, or black would not show)
local SOOT_PUFF = spec("soot", {
	texture = T.smokeToon,
	size = { 1.1, 2.2, 2.6 },
	life = { 0.4, 0.55 },
	speed = { 3, 7 },
	spread = 20,
	drag = 2,
	accel = Vector3.new(0, 5, 0),
	rot = { 0, 360 },
	rotSpeed = { -50, 50 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.12, 0, 0 },
	alpha = { 0.2, 0.4, 1 },
	zOffset = -1,
})
-- the burning heel: puffs of flame left where it passes
local HEEL_FIRE = spec("heelFire", {
	texture = T.flameLoop,
	size = { 1.1, 0.8, 0 },
	life = { 0.12, 0.2 },
	speed = { 0, 1 },
	rot = { 0, 360 },
	emission = 0.9,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.8, 0, -0.4 },
	alpha = { 0, 0.1, 1 },
	flipbook = false,
})
-- the thin curl off the heel in the freeze
local HEEL_SMOKE = spec("heelSmoke", {
	texture = T.smokeToon,
	size = { 0.35, 0.9, 1.3 },
	life = { 0.5, 0.75 },
	speed = { 2.5, 4.5 },
	spread = 12,
	drag = 1,
	rot = { 0, 360 },
	rotSpeed = { 90, 160 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.15, 0, 0 },
	alpha = { 0.15, 0.3, 1 },
})

-- The body ----------------------------------------------------------------------------------------------------------
-- Poses are written facing forward, the kicking (right) leg out to the right; `spun` turns the whole pose.

type Pose = Moves.Pose

local HIP = 0.5 -- studs from the body's middle to a hip

-- The pose turned `yaw` degrees (+ = to its left) about the body's own upright: Moves keeps foot targets in the
-- root part's frame and leans in it too, so both are turned here.
local function spun(pose: Pose, yaw: number): Pose
	local copy: any = table.clone(pose)
	local turn = CFrame.Angles(0, math.rad(yaw), 0)
	local lean: { number } = pose.root or { 0, 0, 0 }
	local x, y, z = (turn * CFrame.Angles(math.rad(lean[1]), 0, math.rad(lean[3] or 0))):ToEulerAnglesXYZ()
	copy.root = { math.deg(x), math.deg(y), math.deg(z) }
	for key, side in { rFoot = HIP, lFoot = -HIP } :: { [string]: number } do
		local offset: { number } = (pose :: any)[key] or { 0, 0, 0 }
		local stand = Vector3.new(side, 0, 0)
		local moved = turn * (stand + Vector3.new(offset[1], 0, offset[3])) - stand
		copy[key] = { moved.X, offset[2], moved.Z }
	end
	return copy
end

-- the low sweep: sunk on the left leg, left hand on the ground, the right leg straight out, heel skimming
local LOW: Pose = {
	drop = 1.55,
	root = { -20, 0, 14 },
	waist = { -22, 0, 8 },
	neck = { 18, 0, -10 },
	lHand = { -0.5, -1.75, -0.7 },
	rHand = { 1.8, -0.3, 0.6 },
	rFoot = { 2.6, 0.2, 0.1 },
	lFoot = { 0.1, 0, 0.2 },
	rToe = 25,
}
-- the crouch before it: the same, the leg drawn back and the body wound the other way
local COIL: Pose = {
	drop = 1.65,
	root = { -26, 0, 8 },
	waist = { -26, -18, 4 },
	neck = { 22, 30, 0 },
	lHand = { -0.4, -1.8, -0.8 },
	rHand = { 1.7, -0.7, 0.5 },
	rFoot = { 1.9, 0.1, 1.2 },
	lFoot = { 0.1, 0, 0.2 },
	rToe = 15,
}
-- rising through the second turn: the hand leaves the ground, the leg climbs
local function rising(drop: number, foot: number, lean: number): Pose
	return {
		drop = drop,
		root = { -8, 0, lean },
		waist = { -6, 0, lean * 0.5 },
		neck = { 4, 0, -lean * 0.6 },
		lHand = { -1.6, -0.2 + foot * 0.25, 0.1 },
		rHand = { 1.2, 0.2, 0.9 },
		rFoot = { 2.5 - foot * 0.2, foot, 0 },
		lFoot = { 0, 0, 0 },
		rToe = 20,
	}
end
-- the freeze: standing tall on the left leg, the right leg held high, heel first, arms open
local HIGH: Pose = {
	drop = 0.1,
	root = { 6, 0, 34 },
	waist = { 4, 0, 12 },
	neck = { 0, 0, -28 },
	lHand = { -1.7, 0.6, 0.3 },
	rHand = { 0.7, -0.5, -1.0 },
	rFoot = { 1.4, 4.0, -0.1 },
	lFoot = { 0, 0, 0 },
	rToe = 35,
	lToe = -8,
}

-- The heel points at the ring's first petal (straight ahead) when the body is turned 90 degrees left, and runs
-- clockwise from there: one turn low while the stroke is drawn, one turn rising while the petals light.
local START = 90
local function wheel(): Moves.Move
	local keys: { Moves.Key } = {
		{ w = 0, pose = MoveBook.poses.ready },
		{ w = 0.55, pose = spun(COIL, START + 25), ease = "pop" }, -- drops low: the tell
		{ w = 1, pose = spun(COIL, START + 25), ease = "linear" },
	}
	for quarter = 1, 4 do -- the low sweep, drawing the ring
		table.insert(keys, {
			s = BLOOM * quarter / 4,
			pose = spun(LOW, START - 90 * quarter),
			ease = if quarter == 1 then "whip" else "linear",
		})
	end
	local climb = { rising(1.1, 0.9, 16), rising(0.7, 1.6, 20), rising(0.4, 2.3, 24), rising(0.2, 2.9, 28) }
	for quarter = 1, 4 do -- the rising turn, lighting the petals
		table.insert(keys, {
			s = BLOOM + (BLOOM_END - BLOOM) * quarter / 4,
			pose = spun(climb[quarter], START - 360 - 90 * quarter),
			ease = "linear",
		})
	end
	-- the follow-through: a last quarter turn past the ring's close lands, with an overshoot, facing the way
	-- the caster faced, the leg high out to the side (side-on to their own camera behind them), and is held
	local held = spun(HIGH, 0)
	table.insert(keys, { s = BLOOM_END + FOLLOW, pose = held, ease = "pop" })
	table.insert(keys, { s = BLOOM_END + HOLD, pose = held, ease = "linear" })
	table.insert(keys, { s = BLOOM_END + HOLD + 0.3, pose = MoveBook.poses.ready, ease = "inOut" })
	return { keys = keys }
end
local WHEEL = wheel()

local function heelOf(caster: Model): Vector3?
	local foot = caster:FindFirstChild("RightFoot") or caster:FindFirstChild("Right Leg")
	if foot and foot:IsA("BasePart") then
		return foot.Position
	end
	local root = caster.PrimaryPart
	return if root then root.Position else nil
end

-- Shapes ------------------------------------------------------------------------------------------------------------

-- A mirrored size: the mesh turns inside out, so only its far inside wall draws. A bigger inside-out copy
-- round a shape shows as a flat rim all the way round it, from any side: the cel outline.
local function insideOut(size: Vector3): Vector3
	return size * Vector3.new(-1, 1, 1)
end

-- A flat shape's black twin: the same shape a little bigger and lower, `late` seconds behind it (a solid
-- outline cannot wrap a flat shape seen from above, so the soot trails it instead).
local function shadowed(kind: Shapes.Kind, options: Shapes.Options, grow: number, late: number)
	Shapes.play(kind, options)
	task.delay(late, function()
		local twin = table.clone(options)
		twin.cframe = options.cframe - UP * 0.25
		twin.from = options.from * grow
		twin.to = options.to * grow
		twin.color = SOOT
		twin.material = Enum.Material.SmoothPlastic
		twin.life = options.life - late
		Shapes.play(kind, twin)
	end)
end

-- The windup: streaks of ember pulled in to the heel from all round, then a white-hot glint on it.
local function gather(caster: Model, windup: number)
	local streaks = Quality.count(14)
	for index = 1, streaks do
		task.delay(windup * 0.75 * (index - 1) / streaks, function()
			local heel = heelOf(caster)
			if heel == nil then
				return
			end
			local angle = math.random() * math.pi * 2
			local from = heel + Vector3.new(math.cos(angle), 0.15 + math.random() * 0.5, math.sin(angle)) * 7.5
			local life = 0.16
			Shapes.play("spike", {
				cframe = Space.facing(from, heel - from),
				from = Vector3.new(0.34, 3.6, 0.34),
				to = Vector3.new(0.1, 0.9, 0.1),
				color = if index % 3 == 0 then WHITE_HOT else YELLOW,
				life = life,
				alpha = { 0.2, 0, 0 },
				drift = (heel - from) / life,
				ease = 1,
			})
		end)
	end
	task.delay(windup * 0.8, function()
		local heel = heelOf(caster)
		if heel then
			Shapes.play("ball", {
				cframe = CFrame.new(heel),
				from = Vector3.one * 0.3,
				to = Vector3.one * 1.5,
				color = WHITE_HOT,
				life = 0.12,
				alpha = { 0, 1 },
			})
			Pool.flash(heel, YELLOW, 10)
		end
	end)
end

--[[
	The brush stroke: one arc of ribbon per petal, lying on the ground, each of three layers (soot edge, orange
	body, white core). An arc shows when the heel reaches it, pressed down with an overshoot; when its petal lights
	it catches (the orange flares out from under the white) and burns away; the soot edge stays as the scorched ring.
]]
local DRAW = 0.07 -- seconds an arc takes to press down
local function brushWidth(node: number): number
	local along = node / PETALS
	-- thin where the brush lands, heavy in the middle, a dry tail; a wobble so no two arcs match
	return 0.3 + 1.35 * math.sin(math.pi * along) ^ 0.6 * (1 - 0.35 * along) + 0.14 * math.sin(node * 2.4)
end

type Arc = { soot: Beam, body: Beam, core: Beam, w0: number, w1: number, drawn: number, lit: number }

local function brushRing(center: Vector3, look: Vector3, radius: number, age: () -> number)
	local host = Pool.part("KaguraRing")
	host.CFrame = CFrame.new(center)
	local right = look:Cross(UP)
	local arcAngle = 2 * math.pi / PETALS
	local OVERLAP = math.rad(1.5) -- each arc runs a little under its neighbours, so no seam shows
	local function node(angle: number): Attachment
		local out = look * math.cos(angle) + right * math.sin(angle)
		local along = -look * math.sin(angle) + right * math.cos(angle) -- the way the brush travels
		local attachment = Instance.new("Attachment")
		attachment.CFrame = CFrame.fromMatrix(out * radius, along, UP)
		attachment.Parent = host
		return attachment
	end
	local starts: { Attachment }, ends: { Attachment } = {}, {}
	for index = 1, PETALS do
		starts[index] = node((index - 1) * arcAngle - OVERLAP)
		ends[index] = node(index * arcAngle + OVERLAP)
	end
	-- a cubic curve that follows a circle's arc: its handles are this long (4/3 tan(angle/4) r)
	local handle = 4 / 3 * math.tan((arcAngle + 2 * OVERLAP) / 4) * radius
	local function ribbon(index: number, color: Color3, emission: number, order: number): Beam
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = starts[index], ends[index]
		beam.CurveSize0, beam.CurveSize1 = handle, handle
		beam.Segments = 8
		beam.FaceCamera = false
		beam.Color = ColorSequence.new(color)
		beam.LightEmission = emission
		beam.LightInfluence = 0
		beam.Brightness = if emission > 0 then 3 else 1
		beam.ZOffset = order * 0.06
		beam.Transparency = NumberSequence.new(1)
		beam.Parent = host
		return beam
	end
	local arcs: { Arc } = {}
	for index = 1, PETALS do
		table.insert(arcs, {
			soot = ribbon(index, SOOT, 0, 0),
			body = ribbon(index, ORANGE, 0.7, 1),
			core = ribbon(index, WHITE_HOT, 1, 2),
			w0 = brushWidth(index - 1),
			w1 = brushWidth(index),
			drawn = BLOOM * 0.94 * (index - 1) / PETALS,
			lit = Kagura.lightsAt(index),
		})
	end
	local function show(beam: Beam, arc: Arc, width: number, alpha: number)
		beam.Width0, beam.Width1 = arc.w0 * width, arc.w1 * width
		beam.Transparency = NumberSequence.new(math.clamp(alpha, 0, 1))
	end
	local SOOT_FROM, SOOT_FADE = BLOOM_END + 1.6, 0.6 -- the scorched ring left on the ground
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local now = age()
		if now >= SOOT_FROM + SOOT_FADE or host.Parent == nil then
			connection:Disconnect()
			host:Destroy()
			return
		end
		for _, arc in arcs do
			local pressed = math.clamp((now - arc.drawn) / DRAW, 0, 1)
			if pressed <= 0 then
				continue
			end
			-- the brush lands heavy and lifts a little (overshoot)
			local press = 1 + 2.9 * (pressed - 1) ^ 3 + 1.9 * (pressed - 1) ^ 2
			local burn = now - arc.lit
			show(arc.soot, arc, 1.75 * press, 0.1 + math.max(now - SOOT_FROM, 0) / SOOT_FADE)
			if burn < 0 then
				show(arc.core, arc, press, 0)
				show(arc.body, arc, press, 1)
			else
				-- it catches: the white narrows and goes, the orange flares wide and burns down
				local gone = math.clamp(burn / 0.16, 0, 1)
				show(arc.core, arc, 1 - 0.7 * gone, gone)
				arc.core.Color = ColorSequence.new(WHITE_HOT:Lerp(YELLOW, gone))
				local burnt = math.clamp(burn / 0.55, 0, 1)
				show(arc.body, arc, 1.9 - 0.7 * burnt, burnt * burnt)
				arc.body.Color = ColorSequence.new(ORANGE:Lerp(RED, burnt))
			end
		end
	end)
end

--[[
	One petal, in three flat cel bands: a white-hot spike, inside an inside-out orange one (its far wall shows as
	an orange rim round the white), inside a bigger inside-out black one (the ink outline). It snaps up
	with an overshoot, then licks upward and thins away: nothing fades, like drawn flame. Flames race up it, a
	toon burst at its root, sparks, embers, and a small puff of soot off the tip.
]]
local POP, THIN = 0.1, 0.24
local function petal(at: Vector3, axis: Vector3, height: number, index: number)
	local cframe = Space.facing(at, axis)
	local function band(small: Vector3, full: Vector3, color: Color3, material: Enum.Material)
		Shapes.play("spike", {
			cframe = cframe,
			base = true,
			from = small,
			to = full,
			color = color,
			material = material,
			life = POP + 0.03,
			alpha = { 0 },
			ease = 5,
		})
		task.delay(POP, function()
			Shapes.play("spike", {
				cframe = cframe,
				base = true,
				from = full,
				to = full * Vector3.new(0.08, 1.25, 0.08),
				color = color,
				material = material,
				life = THIN,
				alpha = { 0 },
				ease = 1.4,
			})
		end)
	end
	local core = Vector3.new(1.9, height * 0.72, 1.7)
	local body = Vector3.new(3.3, height, 2.9)
	local ink = Vector3.new(3.85, height * 1.06, 3.4)
	local start = Vector3.new(0.7, 0.2, 0.7)
	band(core * start, core, WHITE_HOT, Enum.Material.Neon)
	band(insideOut(body * start), insideOut(body), ORANGE, Enum.Material.Neon)
	band(insideOut(ink * start), insideOut(ink), SOOT, Enum.Material.SmoothPlastic)
	Pool.burst(PETAL_FLAME, cframe, ORANGE, height / 9, 3)
	Pool.burst(BURST, CFrame.new(at + UP * 1.2), ORANGE, 0.85, 1)
	if Quality.extras() then
		Pool.burst(SPARKS, cframe, YELLOW, 1, 4)
		Pool.burst(EMBER, cframe * CFrame.new(0, height * 0.4, 0), YELLOW, 1, 3)
		if index % 2 == 0 then
			task.delay(POP + THIN * 0.6, Pool.burst, SOOT_PUFF, CFrame.new(at + axis * height * 0.8), SOOT, 0.45, 1)
		end
	end
	if index % 2 == 1 then
		Sfx.play("fire_ignite", at, { volume = 0.5, pitch = 0.85 + index * 0.05 })
		local floor = Space.floor(at + UP)
		if floor then
			Debris.mark(floor, T.scorch, 4.2, 3.5, nil, 0.2)
		end
	end
	if index % 3 == 1 then
		Pool.flash(at + UP * 2, ORANGE, 14)
	end
end

-- The windup (Cast) ------------------------------------------------------------------------------------------------

-- Fire's signature for the Cast event: the whole body move is started here (its release keys land on the
-- server's release), with the crouch's tell. Returns true: the generic hand charge is not drawn.
local function cast(fx: any): boolean?
	local caster: Model = fx.caster
	local root = caster.PrimaryPart
	if root == nil then
		return nil
	end
	local windup = math.clamp(fx.windup, 0.15, 1)
	Moves.play(caster, WHEEL, windup)
	Sfx.play("whoosh_light", root, { pitch = 1.5 }) -- cloth snap as the body drops
	task.delay(windup * 0.5, function()
		local ground = Space.ground(root.Position)
		Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(ground), DUST, 0.8, 4)
		Sfx.play("charge_up", root, { volume = 0.35, pitch = 1.6, duration = 0.3 })
	end)
	gather(caster, windup)
	-- the perfect-press cue, on the heel (the generic one sits on the hands)
	if type(fx.perfectAt) == "number" and caster == Players.LocalPlayer.Character then
		task.delay(math.clamp(fx.perfectAt, 0, windup), function()
			local heel = heelOf(caster)
			if heel then
				Pool.burst(Kits.shared.impact, CFrame.new(heel), Color3.new(1, 1, 1), 1.4, 1, 0.12)
				Shapes.play("halo", {
					cframe = Space.facing(heel, workspace.CurrentCamera.CFrame.LookVector),
					from = Vector3.new(5, 0.1, 5),
					to = Vector3.new(0.5, 0.1, 0.5),
					color = Color3.new(1, 1, 1),
					life = 0.12,
					alpha = { 0.2, 0 },
				})
				Sfx.ui("charge_up", { volume = 0.5, pitch = 2 })
			end
		end)
	end
	return true
end

-- The release (Choreo) ---------------------------------------------------------------------------------------------

Choreo.register("KaguraWheel", function(context)
	local fx = context.fx
	local caster: Model = fx.caster
	if typeof(fx.origin) ~= "Vector3" or typeof(fx.forward) ~= "Vector3" or type(fx.reach) ~= "number" then
		return
	end
	if typeof(caster) ~= "Instance" or not caster:IsA("Model") then
		return
	end
	local origin: Vector3 = fx.origin
	local look: Vector3 = fx.forward
	local reach: number = fx.reach
	local perfect = fx.perfect == true
	local radius = reach * RING
	local ground = Space.ground(origin)
	local mine = context.mine(caster)
	local near = Space.nearMe(origin, 60)
	local height = if perfect then 11.5 else 9.5

	-- the caster's camera: it drops low and swings 60 degrees against the spin while the ring is drawn, then
	-- pulls up and out for the bloom (the nearest petals must not fill the view) and is handed back
	local camera = workspace.CurrentCamera
	if mine and camera then
		local offset = (camera.CFrame.Position - origin) * FLAT
		local away = if offset.Magnitude > 1 then offset.Unit else -look
		local distance = math.clamp(offset.Magnitude, 15, 22)
		local function eye(degrees: number, lift: number, pull: number): Vector3
			return origin + CFrame.Angles(0, math.rad(degrees), 0) * away * distance * pull + UP * lift
		end
		context.shot({
			{ t = 0, eye = camera.CFrame.Position, focus = origin, fov = camera.FieldOfView },
			{ t = 0.1, eye = eye(22, 1.2, 1), focus = origin - UP * 1, fov = 74 },
			{ t = BLOOM, eye = eye(60, 0.6, 1.1), focus = origin - UP * 1.5, fov = 78 },
			{ t = BLOOM + 0.11, eye = eye(60, 6, 1.5), focus = origin, fov = 74 },
			{ t = 0.6, eye = eye(55, 9, 1.7), focus = origin + UP, fov = 70 },
		}, 0.6)
	end

	-- beat 2: the heel sweep draws the ring
	Sfx.play("whoosh_heavy", origin, { pitch = 0.9 })
	Sfx.play("fire_whoosh", origin, { pitch = 1.25, volume = 0.7 })
	brushRing(ground + UP * 0.05, look, radius, context.age)
	-- the heel burns through both turns: flame puffs left along its arc
	local heel = heelOf(caster)
	local fire = if heel then Pool.stream(HEEL_FIRE, CFrame.new(heel), YELLOW, 1, 110) else nil
	if fire then
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local at = heelOf(caster)
			if context.age() >= BLOOM_END + FOLLOW or at == nil then
				connection:Disconnect()
				Pool.finish(fire)
				return
			end
			fire.attachment.WorldPosition = at
		end)
	end
	-- the sweep's blade: a white crescent that turns with the leg out to the ring, inked
	shadowed("crescent", {
		cframe = CFrame.lookAlong(ground + UP * 0.6, look),
		from = Vector3.new(radius * 1.2, 0.3, radius * 0.4),
		to = Vector3.new(radius * 2, 0.4, radius * 0.75),
		color = WHITE_HOT,
		life = BLOOM,
		alpha = { 0, 0, 0.7 },
		spin = -360 / BLOOM,
		ease = 2,
	}, 1, 0.012)
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(ground), DUST, 1.2, 5)
	if mine then
		Feel.speedLines(BLOOM, 0.5)
	end

	-- beat 3: the bloom, petal by petal, clockwise from straight ahead
	context.at(BLOOM - 0.02, function()
		Sfx.play("whoosh_heavy", origin, { pitch = 1.3, volume = 0.8 })
		if mine then
			Feel.tilt(8, 0.5)
		end
	end)
	for index = 1, PETALS do
		context.at(Kagura.lightsAt(index), function()
			local out = Kagura.direction(look, index)
			local swirl = Kagura.direction(look, index + 3) -- the way the wheel turns here
			local at = Space.ground(origin + out * radius)
			petal(at, (UP + out * 0.3 + swirl * 0.16).Unit, height, index)
			if near then
				Feel.shake(0.12)
			end
		end)
	end

	-- beat 4: the ring closes. A shock ring rolls out, the ground keeps a scorched ring, the pose is held
	context.at(BLOOM_END + 0.03, function()
		Sfx.play("fire_explosion_small", origin, { volume = 0.9 })
		Sfx.play("bass_boom", origin, { volume = 0.6, pitch = 1.2 })
		shadowed("ring", {
			cframe = CFrame.new(ground + UP * 0.25),
			base = true,
			from = Vector3.new(radius * 1.9, 1.4, radius * 1.9),
			to = Vector3.new(radius * 3, 0.2, radius * 3),
			color = WHITE_HOT,
			life = 0.2,
			alpha = { 0, 0, 0.6 },
			ease = 3,
		}, 0.97, 0.033)
		if Quality.extras() then
			for index = 1, PETALS, 2 do
				local at = ground + Kagura.direction(look, index) * radius
				Pool.burst(EMBER, CFrame.new(at + UP), YELLOW, 1.2, 4)
			end
		end
		if near then
			Feel.shake(if perfect then 0.9 else 0.6)
			Feel.impactFrame(perfect, if perfect then Space.bodiesNear(origin, reach + 4) else nil)
		end
		if mine then
			Feel.zoomKick(if perfect then 8 else 5, 0.3)
		end
	end)
	-- the heel smokes while the pose is held
	context.at(BLOOM_END + 0.08, function()
		local held = heelOf(caster)
		if held then
			Sfx.play("fuse_hiss", held, { volume = 0.6, pitch = 1.3, duration = HOLD })
		end
		for puff = 0, 6 do
			task.delay(puff * 0.065, function()
				local at = heelOf(caster)
				if at then
					Pool.burst(HEEL_SMOKE, CFrame.new(at), SOOT, 1, 1)
				end
			end)
		end
	end)
end)

return { cast = cast }
