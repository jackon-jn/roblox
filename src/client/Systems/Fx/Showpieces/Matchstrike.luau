--!strict
--[[
	Blazing Step on screen: "Matchstrike" (server mechanic Fuse, timing in Shared.Abilities.Fuse).

	The start: a sprinter's crouch snaps into a low sprint, the ground blows out behind the feet, the caster's own
	view widens. The fuse: a drawn line laid behind the runner, a white-hot core in a ragged flame ribbon on a black
	soot edge, flickering on drawn frames (12 a second), with flame licks and soot wisps along it and a sparkler at
	its newest end. The recast, the match strike: the caster skids side-on to a stop (sparks, dust), snaps
	upright with their back to the line and stamps a heel; the match flares, a spark races the fuse and lights it
	white, and the blasts fall after it like dominoes toward the far end (flipbook burst with a black twin, three
	flame spikes, flung rocks, a light flash each); the caster walks away with the chain's light on their back.
	The caster's own camera swings low in front of them for 0.6 s, them a black silhouette against the chain, and
	hands the view back.

	The server sends the fuse piece by piece (fx "Beam", telegraph) and the blast plan once (fx "Choreo": points,
	nodes, times). Everything here is decoration; the caster's client moves its own body through the skid.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Fuse = require(ReplicatedStorage.Shared.Abilities.Fuse)
local Path = require(ReplicatedStorage.Shared.Abilities.Choreo)
local Predict = require(ReplicatedStorage.Shared.Abilities.Predict)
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
local HOT_ORANGE = Color3.fromRGB(255, 160, 50) -- between the yellow and the orange: the middle of a flame
local RED = Color3.fromRGB(190, 40, 14)
local SOOT = Color3.fromRGB(22, 15, 13)
local RIM = Color3.fromRGB(255, 196, 110)
local DUST = Color3.fromRGB(140, 125, 105)
local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local RUN = Predict.Fuse.run

local TELL = Fuse.STRIKE - 0.06 -- the knee comes up: the tell, 4 frames before the heel lands
local WALK_FROM = Fuse.STRIKE + Fuse.HOLD
local ENDS = 1.3 -- the caster has their body back
local SHOT_FROM, SHOT_TO = 0.24, 0.84 -- the caster's camera shot: 0.6 s, from the tell into the chain
local SKID = 5.5 -- studs the skid slides
local WALK = 2.6 -- studs walked away
local DRAWN_FRAME = 1 / 12 -- the fuse flickers on drawn frames, not every rendered one

-- Emitter looks ------------------------------------------------------------------------------------------------------

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "Match." .. key
	return props :: any
end

-- the explosion: one flipbook particle that plays once
local BURST = spec("burst", {
	texture = T.fireBurst,
	size = { 1.5, 2.6, 3 },
	life = { 0.36, 0.42 },
	speed = { 0, 0.5 },
	rot = { 0, 360 },
	emission = 0.85,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.7, 0.1, -0.55 },
	alpha = { 0, 0, 1 },
})
-- its black twin: the same burst a size up, drawn behind and two frames late (normal blending: black shows)
local BURST_SOOT = spec("burstSoot", {
	texture = T.fireBurst,
	size = { 1.7, 2.9, 3.3 },
	life = { 0.4, 0.46 },
	speed = { 0, 0.5 },
	rot = { 0, 360 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0 },
	alpha = { 0.1, 0.1, 1 },
	zOffset = -1.2,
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
local SPARKS = spec("sparks", {
	texture = T.emberStreak,
	size = { 0.45, 0.35, 0 },
	life = { 0.25, 0.5 },
	speed = { 25, 45 },
	spread = 55,
	drag = 4,
	accel = Vector3.new(0, -25, 0),
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0, -0.3 },
	orient = Enum.ParticleOrientation.VelocityParallel,
})
-- a flame tongue licking upward
local LICK = spec("lick", {
	texture = T.flameLoop,
	size = { 1.6, 2.4, 0.6 },
	life = { 0.3, 0.5 },
	speed = { 4, 9 },
	spread = 15,
	accel = Vector3.new(0, 10, 0),
	rot = { -15, 15 },
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
})
-- the flames off a sprinting body: short-lived, so the runner's own camera, right behind, never flies through them
local RUN_LICK = spec("runLick", {
	texture = T.flameLoop,
	size = { 1.3, 1.8, 0.3 },
	life = { 0.12, 0.2 },
	speed = { 2, 6 },
	spread = 25,
	accel = Vector3.new(0, 14, 0),
	rot = { -20, 20 },
	emission = 0.6,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.5, 0, -0.5 },
	flipbook = false,
})
-- black smoke: the accent (normal blending)
local SMOKE = spec("smoke", {
	texture = T.smokeToon,
	size = { 1.2, 2.6, 3.2 },
	life = { 0.45, 0.65 },
	speed = { 2, 6 },
	drag = 1.5,
	accel = Vector3.new(0, 6, 0),
	rot = { 0, 360 },
	rotSpeed = { -40, 40 },
	emission = 0,
	tint = SOOT,
	shades = { 0.15, 0, -0.1 },
	alpha = { 0.2, 0.35, 1 },
	zOffset = -1,
})
-- a crisp ring that races out flat along the ground
local SHOCK = spec("shock", {
	texture = T.shockRing,
	size = { 0.3, 1.8, 2 },
	life = { 0.28, 0.28 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = Enum.ParticleOrientation.VelocityPerpendicular,
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0.1 },
	alpha = { 0, 0.2, 1 },
})
-- the spark's head: a four-point glint
local GLINT = spec("glint", {
	texture = T.glint,
	size = { 2.2, 1.2 },
	life = { 0.05, 0.08 },
	speed = { 0, 0 },
	rot = { 0, 90 },
	emission = 1,
	brightness = 14,
	tint = WHITE_HOT,
	shades = { 0 },
	alpha = { 0, 0.3 },
})

-- Poses (Moves conventions: hands from the shoulders {right, up, back}, feet from where they stand) -------------------

type Pose = Moves.Pose

-- the start: a sprinter's crouch, then the low sprint with the arms swept back
local CROUCH: Pose = {
	drop = 1.1,
	root = { -52, 0, 0 },
	neck = { 38, 0, 0 },
	rHand = { 0.3, -1.3, -0.9 },
	lHand = { -0.3, -1.2, 0.5 },
	lFoot = { -0.2, 0, -0.9 },
	rFoot = { 0.25, 0.1, 1.5 },
	rToe = -35,
}
local SPRINT: Pose = {
	drop = 0.5,
	root = { -44, 0, 0 },
	waist = { -8, 0, 0 },
	neck = { 36, 0, 0 },
	rHand = { 0.7, 0.25, 2.0 },
	lHand = { -0.7, 0.25, 2.0 },
	rWrist = { 30, 0, 0 },
	lWrist = { 30, 0, 0 },
}
-- the skid: side-on and low, the leading leg stretched along the slide, a hand on the ground, eyes on the line
local SKID_POSE: Pose = {
	drop = 1.35,
	root = { 6, 0, -14 },
	waist = { -10, -15, 0 },
	neck = { 0, 45, 0 },
	rHand = { 1.5, 0.5, 0.3 },
	lHand = { -1.1, -1.5, 0.1 },
	rFoot = { 1.7, 0, -0.2 },
	rToe = 25,
	lFoot = { -0.5, 0, 0.3 },
}
-- the tell: upright, back to the line, the knee comes up
local KNEE: Pose = {
	drop = 0.05,
	root = { 3, 0, 0 },
	neck = { 10, 0, 0 },
	rHand = { 0.3, -1.0, 0.25 },
	lHand = { -0.3, -1.0, 0.15 },
	rFoot = { 0.1, 1.3, -0.5 },
	rToe = 35,
}
-- the strike: the heel stamped down behind, toe up, chin down
local HEEL: Pose = {
	drop = 0.25,
	root = { -5, 0, 0 },
	neck = { 14, 0, 0 },
	rHand = { 0.35, -1.0, 0.1 },
	lHand = { -0.35, -1.0, 0.1 },
	rFoot = { 0.15, 0, 1.0 },
	rToe = 42,
	lFoot = { -0.1, 0, -0.3 },
}
-- the walk away: slow strides, hands low, never looking back
local STEP_L: Pose = {
	drop = 0.1,
	root = { -3, 4, 0 },
	neck = { 8, 0, 0 },
	rHand = { 0.3, -1.0, -0.2 },
	lHand = { -0.3, -1.0, 0.3 },
	lFoot = { -0.05, 0.15, -0.8 },
	rFoot = { 0.05, 0, 0.6 },
	rToe = -20,
}
local STEP_R: Pose = {
	drop = 0.1,
	root = { -3, -4, 0 },
	neck = { 8, 0, 0 },
	rHand = { 0.3, -1.0, 0.3 },
	lHand = { -0.3, -1.0, -0.2 },
	rFoot = { 0.05, 0.15, -0.8 },
	lFoot = { -0.05, 0, 0.6 },
	lToe = -20,
}
local STAND: Pose = {
	rHand = { 0.3, -1.0, 0 },
	lHand = { -0.3, -1.0, 0 },
}

local START_MOVE: Moves.Move = {
	keys = {
		{ w = 0, pose = CROUCH },
		{ w = 1, pose = CROUCH, ease = "whip" },
		{ s = 0.12, pose = SPRINT, ease = "pop" },
		{ s = RUN - 0.15, pose = SPRINT, ease = "linear" },
		{ s = RUN + 0.15, pose = STAND, ease = "inOut" },
	},
	legs = 0.3, -- the legs keep running
}
local STRIKE_MOVE: Moves.Move = {
	keys = {
		{ s = 0, pose = SPRINT },
		{ s = 0.07, pose = SKID_POSE, ease = "whip" },
		{ s = TELL - 0.06, pose = SKID_POSE, ease = "linear" },
		{ s = TELL, pose = KNEE, ease = "whip" },
		{ s = Fuse.STRIKE - 0.02, pose = KNEE, ease = "linear" },
		{ s = Fuse.STRIKE + 0.02, pose = HEEL, ease = "snap" },
		{ s = WALK_FROM, pose = HEEL, ease = "linear" }, -- the held pose
		{ s = WALK_FROM + 0.3, pose = STEP_L, ease = "inOut" },
		{ s = WALK_FROM + 0.65, pose = STEP_R, ease = "inOut" },
		{ s = ENDS, pose = STAND, ease = "inOut" },
	},
}

-- Small helpers --------------------------------------------------------------------------------------------------------

local function rootOf(model: any): BasePart?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Ends streams (or borrowed emitters) that may not exist: over the emitter cap, or an extra on a low device.
local function finish(...: Pool.Unit?)
	for index = 1, select("#", ...) do
		local unit = select(index, ...)
		if unit then
			Pool.finish(unit)
		end
	end
end

local function emitAt(unit: Pool.Unit?, cframe: CFrame, amount: number)
	if unit then
		unit.attachment.WorldCFrame = cframe
		unit.emitter:Emit(amount)
	end
end

-- A flame spike in three layers standing on `base` (its up axis is the spike's): it flashes white-hot for three
-- frames, the orange body takes over, and a black twin a size up follows two frames late.
local function spike(base: CFrame, width: number, height: number, life: number, body: Color3)
	local function layer(color: Color3, scale: number, seconds: number, alpha: { number }, material: Enum.Material?)
		Shapes.play("spike", {
			cframe = base,
			base = true,
			from = Vector3.new(width * 1.5 * scale, height * 0.25, width * 1.5 * scale),
			to = Vector3.new(width * scale, height * (0.9 + scale * 0.1), width * scale),
			color = color,
			life = seconds,
			alpha = alpha,
			material = material,
			ease = 4,
		})
	end
	if not Quality.extras() then
		layer(body, 1, life, { 0, 0.1, 1 })
		return
	end
	layer(WHITE_HOT, 1, 3 / 60, { 0, 0 })
	task.delay(3 / 60, function()
		layer(body, 1, life, { 0, 0.1, 1 })
		task.delay(2 / 60, layer, SOOT, 1.12, life, { 0.1, 0.25, 1 }, Enum.Material.SmoothPlastic)
	end)
end

-- The fuse ---------------------------------------------------------------------------------------------------------

type Piece = {
	a0: Attachment,
	a1: Attachment,
	soot: Beam, -- the black edge; it stays behind as the scorch strip
	body: Beam, -- the flame ribbon lying on the ground
	flame: Beam, -- the same ribbon standing up, facing the camera: the licks along the line
	core: Beam, -- the white-hot line
	from: number, -- studs from the fuse's start to this piece's start
	length: number,
	lit: boolean,
	blown: boolean,
}
type Line = {
	host: Part,
	points: { Vector3 },
	pieces: { Piece },
	length: number,
	ends: number, -- os.clock when it burns out by itself
	blown: boolean,
	live: Piece?, -- the last stretch, from the newest point to the caster's heels: redrawn while it `follows`
	follows: boolean,
	licks: Pool.Unit?,
	wisps: Pool.Unit?,
	head: Pool.Unit?,
	hiss: Sfx.Handle?,
}

local lines: { [Model]: Line } = {}
local runs: { [Model]: () -> () } = {} -- stops a caster's sprint effects (the start, below)
local stepping: RBXScriptConnection? = nil
local drawnAt = 0

local function strip(host: Part, a0: Attachment, a1: Attachment, texture: string, color: ColorSequence): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Texture = texture
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.Color = color
	beam.LightInfluence = 0
	beam.Segments = 8
	beam.Parent = host
	return beam
end

-- Lays a piece's attachments along the curve through its joints (`tangent0`, `tangent1`: the fuse's direction there).
local function bend(piece: Piece, from: Vector3, to: Vector3, tangent0: Vector3, tangent1: Vector3)
	local curve = (to - from).Magnitude / 3
	local function frame(at: Vector3, tangent: Vector3): CFrame
		local right = tangent:Cross(UP)
		return CFrame.fromMatrix(at, tangent, if right.Magnitude > 1e-3 then right.Unit else Vector3.xAxis)
	end
	piece.a0.WorldCFrame = frame(from, tangent0)
	piece.a1.WorldCFrame = frame(to, tangent1)
	for _, beam in { piece.soot, piece.body, piece.flame, piece.core } do
		beam.CurveSize0, beam.CurveSize1 = curve, curve
	end
end

local function makePiece(host: Part, from: Vector3, to: Vector3): Piece
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = host, host
	local soot = strip(host, a0, a1, T.heatTrail, ColorSequence.new(SOOT))
	soot.LightEmission = 0
	soot.Width0, soot.Width1 = 2.7, 2.7
	soot.TextureLength, soot.TextureSpeed = 7, 0.15
	soot.Transparency = NumberSequence.new(0.08)
	soot.ZOffset = -0.3
	local body = strip(host, a0, a1, T.heatTrail, ColorSequence.new(ORANGE:Lerp(YELLOW, 0.35), ORANGE))
	body.LightEmission = 0.55
	body.Brightness = 1.7
	body.Width0, body.Width1 = 1.5, 1.5
	body.TextureLength, body.TextureSpeed = 5, 1.4
	body.Transparency = NumberSequence.new(0.05)
	local flame = strip(host, a0, a1, T.heatTrail, ColorSequence.new(YELLOW, ORANGE:Lerp(RED, 0.4)))
	flame.FaceCamera = true
	flame.LightEmission = 0.7
	flame.Brightness = 2.5
	flame.Width0, flame.Width1 = 1.7, 1.7
	flame.TextureLength, flame.TextureSpeed = 3.5, -2.2
	flame.Transparency = NumberSequence.new(0.2)
	flame.ZOffset = 0.1
	local core = Instance.new("Beam")
	core.Attachment0, core.Attachment1 = a0, a1
	core.Color = ColorSequence.new(WHITE_HOT)
	core.LightEmission = 1
	core.LightInfluence = 0
	core.Brightness = 6
	core.Width0, core.Width1 = 0.26, 0.26
	core.Segments = 8
	core.FaceCamera = true
	core.ZOffset = 0.3
	core.Parent = host
	local piece: Piece = {
		a0 = a0,
		a1 = a1,
		soot = soot,
		body = body,
		flame = flame,
		core = core,
		from = 0,
		length = (to - from).Magnitude,
		lit = false,
		blown = false,
	}
	local along = (to - from).Unit
	bend(piece, from, to, along, along)
	return piece
end

-- The spark has passed: the piece burns white and fat.
local function light(piece: Piece)
	if piece.lit or piece.blown then
		return
	end
	piece.lit = true
	piece.core.Width0, piece.core.Width1 = 0.75, 0.75
	piece.core.Brightness = 12
	piece.body.Color = ColorSequence.new(WHITE_HOT, YELLOW)
	piece.body.Brightness = 6
	piece.flame.Color = ColorSequence.new(WHITE_HOT, ORANGE)
	piece.flame.TextureSpeed = -5
end

-- Its blast went off: the fire goes, the soot stays as a scorch strip (`width` studs) and fades.
local function blowPiece(piece: Piece, width: number?)
	if piece.blown then
		return
	end
	piece.blown = true
	piece.body.Enabled, piece.flame.Enabled, piece.core.Enabled = false, false, false
	-- one scorch splat per piece
	piece.soot.Texture = T.scorch
	piece.soot.TextureMode = Enum.TextureMode.Stretch
	piece.soot.TextureLength, piece.soot.TextureSpeed = 1, 0
	piece.soot.Color = ColorSequence.new(Color3.new(1, 1, 1))
	piece.soot.Width0, piece.soot.Width1 = width or 6.5, width or 6.5
	local fade = Instance.new("NumberValue")
	fade.Value = 0.1
	fade.Changed:Connect(function(value)
		piece.soot.Transparency = NumberSequence.new(value)
	end)
	local tween = TweenService:Create(
		fade,
		TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.8),
		{ Value = 1 }
	)
	tween.Completed:Connect(function()
		fade:Destroy()
	end)
	tween:Play()
end

local function dropLine(caster: Model)
	local line = lines[caster]
	if line == nil then
		return
	end
	lines[caster] = nil
	finish(line.licks, line.wisps, line.head)
	if line.hiss then
		line.hiss:stop()
	end
	line.host:Destroy()
end

-- The fuse stops burning quietly (its streams and hiss end): the chain takes over.
local function quiet(line: Line)
	finish(line.licks, line.wisps, line.head)
	line.licks, line.wisps, line.head = nil, nil, nil
	if line.hiss then
		line.hiss:stop(0.1)
		line.hiss = nil
	end
end

-- The fuse's direction at joint `index` of `points`: along its neighbours, so the pieces join in one curve.
local function tangentAt(points: { Vector3 }, index: number): Vector3
	local before = points[math.max(index - 1, 1)]
	local after = points[math.min(index + 1, #points)]
	local along = after - before
	return if along.Magnitude > 1e-3 then along.Unit else Vector3.zAxis
end

-- Every fuse, every frame: licks and soot wisps pop up along it, the sparkler sits on its newest end, and on each
-- drawn frame (12 a second) the ribbon's width jumps a little, like redrawn flame.
local function stepLines()
	local now = os.clock()
	local redraw = now - drawnAt >= DRAWN_FRAME
	if redraw then
		drawnAt = now
	end
	for caster, line in lines do
		if now >= line.ends or line.host.Parent == nil then
			dropLine(caster)
			continue
		end
		if line.blown then
			continue
		end
		local count = #line.pieces
		if count == 0 then
			continue
		end
		local function anywhere(): Vector3
			local index = math.random(count)
			return line.points[index]:Lerp(line.points[index + 1], math.random())
		end
		if line.licks then
			line.licks.attachment.WorldPosition = anywhere()
		end
		if line.wisps then
			line.wisps.attachment.WorldPosition = anywhere() + UP * 0.4
		end
		-- the fuse comes out from under the runner's heels (the server's line ends where it last saw them)
		local last = line.points[count + 1]
		local root = caster:FindFirstChild("HumanoidRootPart")
		local tail = line.live
		if line.follows and runs[caster] == nil and tail then
			-- the sprint ran out: the fuse ends at its last point
			for _, instance: Instance in
				{ tail.soot, tail.body, tail.flame, tail.core, tail.a0, tail.a1 } :: { Instance }
			do
				instance:Destroy()
			end
			line.live = nil
		elseif line.follows and runs[caster] and root and root:IsA("BasePart") then
			local heels = Space.ground(root.Position)
			if (heels - last).Magnitude > 1 then
				local live = tail or makePiece(line.host, last, heels)
				line.live = live
				live.length = (heels - last).Magnitude
				bend(live, last, heels, tangentAt(line.points, count + 1), (heels - last).Unit)
				last = heels
			end
		end
		if line.head then
			line.head.attachment.WorldPosition = last + UP * 0.25
		end
		if redraw then
			-- the widths jump at the joints, so neighbouring pieces still meet; both ends of the line run to a
			-- point, like a brush stroke
			local function redrawn(piece: Piece, w0: number, w1: number)
				if not piece.blown then
					local wide = if piece.lit then 1.5 else 1
					piece.body.Width0, piece.body.Width1 = 1.5 * wide * w0, 1.5 * wide * w1
					piece.flame.Width0, piece.flame.Width1 = 1.7 * wide * w0, 1.7 * wide * w1
					piece.soot.Width0, piece.soot.Width1 = 2.7 * math.min(w0, 1), 2.7 * math.min(w1, 1)
				end
			end
			local width = 0.15
			for index, piece in line.pieces do
				local nextWidth = if index == count and line.live == nil then 0.3 else 0.8 + math.random() * 0.45
				redrawn(piece, width, nextWidth)
				width = nextWidth
			end
			if line.live then
				redrawn(line.live, width, 0.3)
			end
		end
	end
	if next(lines) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function newLine(caster: Model, start: Vector3, seconds: number): Line
	dropLine(caster)
	local host = Pool.part("MatchFuse")
	host.CFrame = CFrame.identity
	local line: Line = {
		host = host,
		points = { start },
		pieces = {},
		length = 0,
		ends = os.clock() + seconds,
		blown = false,
		live = nil,
		follows = true,
		licks = Pool.stream(LICK, CFrame.new(start), ORANGE, 0.5, 34),
		wisps = if Quality.extras() then Pool.stream(SMOKE, CFrame.new(start), SOOT, 0.32, 9) else nil,
		head = Pool.stream(SPARKS, CFrame.new(start), WHITE_HOT, 0.55, 26),
		hiss = Sfx.loop("fuse_hiss", start),
	}
	lines[caster] = line
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(stepLines)
	end
	return line
end

-- Adds a point to the fuse: a new piece, and the piece before it bends to meet it.
local function extend(line: Line, to: Vector3)
	local points = line.points
	local from = points[#points]
	if (to - from).Magnitude < 0.3 then
		return
	end
	table.insert(points, to)
	local piece = makePiece(line.host, from, to)
	piece.from = line.length
	line.length += piece.length
	table.insert(line.pieces, piece)
	local count = #points
	for index = math.max(count - 2, 1), count - 1 do
		bend(
			line.pieces[index],
			points[index],
			points[index + 1],
			tangentAt(points, index),
			tangentAt(points, index + 1)
		)
	end
end

-- The start -----------------------------------------------------------------------------------------------------------

local ownFov: number? = nil -- the local player's own field of view, while the sprint holds it wide

local function widen(camera: Camera, to: number, seconds: number, style: Enum.EasingStyle)
	TweenService:Create(camera, TweenInfo.new(seconds, style, Enum.EasingDirection.Out), { FieldOfView = to }):Play()
end

-- The sprint ends (it ran out, or the match is struck): the flames leave the body, the view comes back.
local function stopRun(caster: Model)
	local stop = runs[caster]
	if stop then
		runs[caster] = nil
		stop()
	end
end

local function start(fx: any, mine: boolean)
	local caster: Model = fx.caster
	local root = rootOf(caster)
	if root == nil then
		return
	end
	stopRun(caster)
	local flat = root.CFrame.LookVector * FLAT
	local look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local right = look:Cross(UP)
	local feet = Space.ground(root.Position)
	local behind = Space.ground(root.Position - look * 2.2)
	local windup = math.clamp(if type(fx.windup) == "number" then fx.windup else 0.1, 0, 1)
	-- the generic cast plays its own pose after this handler: ours goes on top of it
	task.defer(Moves.play, caster, START_MOVE, windup)

	-- the ground blows out behind the feet: a burst with its black twin, three spikes raked back, a ring thrown
	-- back along the run, rocks, cracks and scorch
	Sfx.play("fire_ignite", root.Position, { pitch = 1.15 })
	Sfx.play("dash_whoosh", root)
	Sfx.play("ground_crack", behind, { volume = 0.7 })
	Pool.burst(BURST, CFrame.new(behind + UP * 1.2), ORANGE, 1.5, 1)
	task.delay(2 / 60, Pool.burst, BURST_SOOT, CFrame.new(behind + UP * 1.2), SOOT, 1.5, 1)
	Pool.burst(STAR, CFrame.new(feet + UP), YELLOW, 1.1, 1)
	Pool.burst(SHOCK, CFrame.new(feet), YELLOW, 4.5, 1)
	Pool.burst(SPARKS, Space.facing(behind, UP * 0.7 - look), YELLOW, 1, Quality.count(16))
	Pool.burst(SMOKE, CFrame.new(behind + UP), SOOT, 0.9, 3)
	for index = -1, 1 do
		local lean = (UP * 0.75 - look + right * index * 0.55).Unit
		spike(
			Space.facing(behind + right * index * 0.9, lean),
			1.1,
			5.2 - math.abs(index) * 1.2,
			0.26,
			if index == 0 then HOT_ORANGE else ORANGE
		)
	end
	Shapes.play("ring", {
		cframe = Space.facing(root.Position - look * 1.5, -look),
		from = Vector3.new(2.5, 0.5, 2.5),
		to = Vector3.new(11, 0.1, 11),
		color = WHITE_HOT,
		life = 0.22,
		alpha = { 0.1, 1 },
		drift = -look * 14,
	})
	Pool.flash(behind + UP * 2, ORANGE, 20)
	local floor = Space.floor(behind)
	if floor then
		Debris.crater(floor, 2.2, 6, 2.5)
		Debris.fling(floor, 8, 38, 0.4)
		Debris.mark(floor, T.crack, 8, 5, ORANGE, 0.1)
		Debris.mark(floor, T.scorch, 6, 6, nil, 0.2)
	end
	local camera = workspace.CurrentCamera
	if mine and camera then
		-- the caster's own view: thrown back, then held wide for the sprint
		local base = ownFov or camera.FieldOfView
		ownFov = base
		widen(camera, base + 10, 0.18, Enum.EasingStyle.Back)
		Feel.shakeAlong(-look, 0.6)
		Feel.speedLines(0.7, 1, YELLOW)
	elseif Space.nearMe(root.Position, 25) then
		Feel.shake(0.35)
	end

	-- the sprint: flames stream off the shoulders, sparks off the heels, a jet roar
	local flames = Pool.stream(RUN_LICK, CFrame.new(root.Position), ORANGE, 0.7, 70)
	local heels = Pool.stream(SPARKS, CFrame.new(feet), YELLOW, 0.6, 30)
	local jet = Sfx.loop("flame_loop", root, { pitch = 1.5, volume = 1.2 })
	local ends = os.clock() + windup + RUN
	local connection: RBXScriptConnection
	local function stop()
		connection:Disconnect()
		finish(flames, heels)
		jet:stop(0.2)
		if mine and ownFov and workspace.CurrentCamera then
			-- back before the strike shot begins (it reads the field of view it must hand back)
			widen(workspace.CurrentCamera, ownFov, 0.18, Enum.EasingStyle.Quad)
			ownFov = nil
		end
	end
	connection = RunService.Heartbeat:Connect(function()
		if os.clock() > ends or root.Parent == nil then
			stopRun(caster)
			return
		end
		local at = root.Position
		if flames then
			flames.attachment.WorldPosition = at - root.CFrame.LookVector * 1.2
		end
		if heels then
			heels.attachment.WorldCFrame = Space.facing(at - UP * 2.6, UP * 0.5 - root.CFrame.LookVector)
		end
	end)
	runs[caster] = stop
end

-- The match strike -----------------------------------------------------------------------------------------------------

local blockParams = RaycastParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Exclude
blockParams.RespectCanCollide = true

--[[
	The caster's own camera follows `keys` from `from` to `to` seconds after t0 and hands the view back as it was.
	It swings out and back round `side` of the body (the shot is in front of it, the player's view behind it), never
	through it. (Fx/Choreo's shot always starts at t0; this one starts mid-move, so the 0.6 s sit on the strike and
	the chain.)
]]
local function ownShot(
	character: Model,
	root: BasePart,
	t0: number,
	keys: { Choreo.ShotKey },
	from: number,
	to: number,
	side: Vector3
)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eyes: Path.Path, focuses: Path.Path = {}, {}
	for _, key in keys do
		table.insert(eyes, { t = key.t, p = key.eye })
		table.insert(focuses, { t = key.t, p = key.focus })
	end
	local home: CFrame? = nil -- the player's own view, relative to their body, taken when the shot begins
	local fov = camera.FieldOfView
	local name = "FxMatchShot"
	pcall(RunService.UnbindFromRenderStep, RunService, name)
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local age = workspace:GetServerTimeNow() - t0
		if age < from then
			return
		end
		local body = root.Position
		if home == nil then
			home = camera.CFrame - body
			fov = camera.FieldOfView
			camera.CameraType = Enum.CameraType.Scriptable
		end
		local own = (home :: CFrame) + body
		if age >= to or root.Parent == nil then
			RunService:UnbindFromRenderStep(name)
			camera.CFrame = own
			camera.FieldOfView = fov
			camera.CameraType = Enum.CameraType.Custom
			return
		end
		local weight = math.min((age - from) / 0.08, 1, (to - age) / 0.12)
		weight = weight * weight * (3 - 2 * weight)
		local eye = Path.sample(eyes, age).Position
		local focus = Path.sample(focuses, age).Position
		-- never inside the world: a wall between the subject and the eye pulls the eye in front of it
		blockParams.FilterDescendantsInstances = { character :: Instance, camera }
		local blocked = workspace:Raycast(focus, eye - focus, blockParams)
		if blocked then
			eye = blocked.Position + blocked.Normal * 0.8
		end
		local before, after = keys[1], keys[#keys]
		local span = after.t - before.t
		local u = if span > 0 then math.clamp((age - before.t) / span, 0, 1) else 1
		local wide = (before.fov or fov) + ((after.fov or fov) - (before.fov or fov)) * u
		camera.CFrame = own:Lerp(CFrame.lookAt(eye, focus), weight) + side * math.sin(math.pi * weight) * 6
		camera.FieldOfView = fov + (wide - fov) * weight
	end)
end

-- The caster's body through the strike, built on their own client from where they are: the side-on skid, the snap
-- upright with their back to the line, the held strike, the slow walk away. Returns the path and where they stand.
local function strikePath(
	character: Model,
	root: BasePart,
	dir: Vector3,
	age: number,
	skid: number
): (Path.Path, Vector3)
	local right = dir:Cross(UP)
	local p0 = root.Position
	local height = p0.Y - Space.ground(p0).Y
	-- stop short of a wall
	blockParams.FilterDescendantsInstances = { character :: Instance }
	local wall = workspace:Raycast(p0, dir * (skid + WALK + 2), blockParams)
	local room = if wall then math.max(wall.Distance - 2, 0) else skid + WALK
	local slide = math.min(skid, room)
	local walk = math.clamp(room - slide, 0, WALK)
	local function at(along: number): Vector3
		local flat = p0 + dir * along
		return Vector3.new(flat.X, Space.ground(Vector3.new(flat.X, p0.Y, flat.Z)).Y + height, flat.Z)
	end
	local side = (dir * 0.2 - right).Unit -- side-on: the body's right leads the slide
	local stand = at(slide)
	local t = math.clamp(age, 0, 0.06) -- late news of the strike: the skid is shorter, the strike still on time
	local path: Path.Path = {
		{ t = t, p = p0, look = dir },
		{ t = t + 0.07, p = at(slide * 0.45), look = side },
		{ t = TELL - 0.07, p = at(slide * 0.93), look = side },
		{ t = TELL, p = stand, look = dir },
		{ t = WALK_FROM, p = stand, look = dir },
		{ t = ENDS, p = at(slide + walk), look = dir },
	}
	return path, stand
end

-- A dark body with a hot outline: the chain's light on the caster's back. On the caster's own screen it is a full
-- black silhouette while the camera shot lasts.
local function rimLight(caster: Model, mine: boolean)
	local highlight = Instance.new("Highlight")
	highlight.Name = "MatchRim"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillColor = Color3.new(0, 0, 0)
	highlight.OutlineColor = RIM
	highlight.FillTransparency = 1
	highlight.OutlineTransparency = 1
	highlight.Adornee = caster
	highlight.Parent = Pool.folder()
	local function to(seconds: number, fill: number, outline: number)
		TweenService:Create(highlight, TweenInfo.new(seconds), {
			FillTransparency = fill,
			OutlineTransparency = outline,
		}):Play()
	end
	to(0.1, if mine then 0.05 else 0.55, 0)
	if mine then
		task.delay(SHOT_TO - 0.12 - TELL, to, 0.15, 0.6, 0)
	end
	task.delay(ENDS - TELL, function()
		to(0.4, 1, 1)
		task.delay(0.45, highlight.Destroy, highlight)
	end)
end

-- One domino: the fire bursts up out of the fuse with its black twin, three flame spikes, rocks, a flash.
type Chain = { burst: Pool.Unit?, soot: Pool.Unit?, lick: Pool.Unit?, shock: Pool.Unit?, smoke: Pool.Unit? }
local function domino(chain: Chain, at: Vector3, radius: number, index: number, count: number, away: Vector3)
	local last = index == count
	local size = if last then 1.5 else 1
	local centre = CFrame.new(at + UP * radius * 0.5 * size)
	emitAt(chain.burst, centre, if last then 2 else 1)
	emitAt(chain.lick, CFrame.new(at), Quality.count(3))
	emitAt(chain.shock, CFrame.new(at), 1)
	task.delay(2 / 60, function()
		emitAt(chain.soot, centre, 1)
		emitAt(chain.smoke, centre + UP * radius * 0.5, if last then 3 else 1)
	end)
	-- three flame spikes, fanned across the fuse, the middle one tallest
	local across = away:Cross(UP)
	local lean = (index % 2) * 2 - 1
	for fan = -1, 1 do
		local axis = (UP + across * fan * 0.5 + away * 0.18 * lean).Unit
		local tall = radius * (if fan == 0 then 2.5 else 1.6) * size * (0.85 + math.random() * 0.3)
		spike(
			Space.facing(at + across * fan * radius * 0.3, axis),
			radius * 0.34 * size,
			tall,
			0.24,
			if fan == 0 then HOT_ORANGE else ORANGE:Lerp(RED, 0.35)
		)
	end
	if index % 2 == 1 or last then
		Pool.burst(SPARKS, CFrame.new(at), YELLOW, 1, Quality.count(8))
		Sfx.play("fire_explosion_small", at, { pitch = 0.9 + 0.35 * index / count })
	end
	Pool.flash(at + UP * 2, if index % 2 == 0 then ORANGE else YELLOW, radius * 5 * size)
	local floor = Space.floor(at + UP)
	if floor then
		Debris.fling(floor, if last then 8 else 3, 34, radius * 0.16 * size)
		if last then
			Debris.crater(floor, radius * 0.9, 9, 3)
			Debris.mark(floor, T.scorch, radius * 3.2, 6, nil, 0.1)
		end
	end
	if Space.nearMe(at, 28) then
		Feel.shakeAlong(UP, if last then 0.7 else 0.3)
	end
end

Choreo.register("Matchstrike", function(context)
	local fx = context.fx
	local caster: Model = fx.caster
	local root = rootOf(caster)
	local nodes, times, sent = fx.nodes, fx.times, fx.points
	if
		root == nil
		or type(nodes) ~= "table"
		or type(times) ~= "table"
		or type(sent) ~= "table"
		or #nodes < 2
		or #times ~= #nodes
		or #sent < 2
		or type(fx.radius) ~= "number"
	then
		return
	end
	for index = 1, #nodes do
		if typeof(nodes[index]) ~= "Vector3" or type(times[index]) ~= "number" then
			return
		end
	end
	for _, point in sent do
		if typeof(point) ~= "Vector3" then
			return
		end
	end
	local radius: number = fx.radius
	local struck = fx.struck == true
	local strike = if struck then Fuse.STRIKE else 0
	local mine = context.mine(caster)

	-- the fuse as this client drew it; one that it never saw (just streamed in) is drawn now from the plan
	local line = lines[caster]
	if line == nil or #line.pieces == 0 then
		line = newLine(caster, Space.ground(sent[1]), 10)
		for index = 2, #sent do
			extend(line, Space.ground(sent[index]))
		end
	end
	local fuse: Line = line
	-- struck out of the sprint, the caster skids; struck later, standing, they only turn
	local skid = if runs[caster] then SKID else 0.8
	stopRun(caster)
	if struck then
		runs[caster] = function() end -- the fuse keeps following the heels through the skid, until the strike
	end
	fuse.ends = os.clock() + times[#times] + 5
	local near = fuse.points[#fuse.points] -- the caster's end

	local dir = Vector3.zAxis
	if struck then
		-- beat 1 (0.0): the skid. Side-on and low, sparks and dust off the feet, the fuse still under the heels
		-- away from the line: from the fuse's end to the caster (their speed says little: the server has just
		-- braked them along their aim)
		local off = (root.Position - near) * FLAT
		local facing = root.CFrame.LookVector * FLAT
		dir = if off.Magnitude > 1.5 then off.Unit elseif facing.Magnitude > 0.1 then facing.Unit else Vector3.zAxis
		local stand = root.Position + dir * skid
		if mine then
			local path, stop = strikePath(caster, root, dir, context.age(), skid)
			stand = stop
			context.drive(caster, path, ENDS)
			local right = dir:Cross(UP)
			local ground = Space.ground(stand).Y
			local low = Vector3.new(0, ground + 1.3 - stand.Y, 0) -- the eye, just above the floor
			-- the shot: swings round low and far in front of the caster on a long lens, so the chain stacks up
			-- behind them: they stand on one third of the frame, a black shape, and the fuse runs away across
			-- the other two
			-- a wall in front (the sprint ended against it) leaves no room for the shot: keep the player's view
			blockParams.FilterDescendantsInstances = { caster :: Instance, workspace.CurrentCamera :: Instance }
			local roomy = workspace:Raycast(stand + UP, dir * 15 + right * 7.5, blockParams) == nil
			if roomy then
				ownShot(caster, root, context.t0, {
					{ t = SHOT_FROM, eye = stand + dir * 10 + right * 9 + low, focus = stand - dir * 6, fov = 48 },
					{
						t = Fuse.STRIKE + 0.02,
						eye = stand + dir * 14 + right * 7 + low,
						focus = stand - dir * 14 + right * 4 + UP * 1.5,
						fov = 42,
					},
					{
						t = SHOT_TO,
						eye = stand + dir * 15 + right * 7.5 + low,
						focus = stand - dir * 16 + right * 4 + UP * 3,
						fov = 45,
					},
				}, SHOT_FROM, SHOT_TO, right)
			end
			Feel.shakeAlong(dir, 0.5)
		end
		Moves.play(caster, STRIKE_MOVE, 0)
		Sfx.play("ground_crack", root, { pitch = 1.7, volume = 0.8 })
		Sfx.play("whoosh_light", root, { pitch = 0.8 })
		local sparks = Pool.stream(SPARKS, CFrame.new(root.Position), YELLOW, 0.8, 90)
		local dust = Pool.stream(Kits.byDomain.Basic.haze, CFrame.new(root.Position), DUST, 1, 30)
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function()
			if context.age() >= TELL or root.Parent == nil then
				connection:Disconnect()
				finish(sparks, dust)
				return
			end
			local feet = Space.ground(root.Position + dir * 1.4)
			if sparks then
				sparks.attachment.WorldCFrame = Space.facing(feet, dir + UP * 0.6)
			end
			if dust then
				dust.attachment.WorldPosition = feet
			end
		end)

		-- beat 2 (0.24): the tell. Upright, back to the line, the knee comes up; the light finds their back
		context.at(TELL, function()
			rimLight(caster, mine)
			Sfx.play("whoosh_light", root, { pitch = 1.5 })
		end)
	end

	-- beat 3 (0.3): the heel lands and the match flares; the spark leaves along the fuse, lighting it white
	local run: { Vector3 } = {} -- the spark's way: the heel, then the fuse from the caster's end to its start
	local reach: { number } = {} -- studs along it to each point
	context.at(strike, function()
		runs[caster] = nil
		quiet(fuse)
		local heel = near
		if struck then
			local foot = caster:FindFirstChild("RightFoot")
			heel = Space.ground(if foot and foot:IsA("BasePart") then foot.Position else root.Position - dir)
			Sfx.play("hit_light", heel, { pitch = 1.6 })
			Sfx.play("fire_ignite", heel, { pitch = 1.5 })
			Pool.burst(STAR, CFrame.new(heel + UP * 0.3), WHITE_HOT, 1.5, 1)
			Pool.burst(SPARKS, Space.facing(heel, UP - dir * 0.5), WHITE_HOT, 1, Quality.count(18))
			Pool.burst(LICK, CFrame.new(heel), ORANGE, 0.8, 3)
			Pool.burst(SMOKE, CFrame.new(heel + UP * 0.5), SOOT, 0.4, 2)
			Pool.flash(heel + UP, WHITE_HOT, 16)
			local floor = Space.floor(heel + UP)
			if floor then
				Debris.mark(floor, T.crack, 4, 3, YELLOW, 0.1)
			end
			if mine then
				Feel.tint(ORANGE, 0.75, 0.3) -- the world dims: the fuse is the brightest thing in the frame
				Feel.impactFrame(false)
			end
		end
		-- the last stretch stops following the heels: it burns with the rest
		fuse.follows = false
		local tail = fuse.live
		if tail then
			if struck and (heel - near).Magnitude > 0.5 then
				bend(tail, near, heel, tangentAt(fuse.points, #fuse.points), (heel - near).Unit)
			else
				heel = tail.a1.WorldPosition
			end
			light(tail)
			task.delay(times[1] - strike, blowPiece, tail)
		end
		Sfx.play("fire_whoosh", heel, { pitch = 1.4 })
		table.insert(run, heel)
		table.insert(reach, 0)
		for index = #fuse.points, 1, -1 do
			local point = fuse.points[index]
			table.insert(reach, reach[#reach] + (point - run[#run]).Magnitude)
			table.insert(run, point)
		end
		local total = reach[#reach]
		local glint = Pool.stream(GLINT, CFrame.new(heel), WHITE_HOT, 1, 60)
		local shower = Pool.stream(SPARKS, CFrame.new(heel), WHITE_HOT, 0.9, 140)
		local hiss = Sfx.loop("fuse_hiss", heel, { pitch = 1.6, volume = 1.4 })
		local leg = 1
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local gone = (context.age() - strike) * Fuse.SPARK_SPEED
			while leg < #run - 1 and gone > reach[leg + 1] do
				leg += 1
			end
			-- every piece the spark has entered burns white
			for _, piece in fuse.pieces do
				if not piece.lit and gone >= total - (piece.from + piece.length) then
					light(piece)
				end
			end
			if gone >= total or fuse.host.Parent == nil then
				connection:Disconnect()
				finish(glint, shower)
				hiss:stop(0.15)
				return
			end
			local span = reach[leg + 1] - reach[leg]
			local at = run[leg]:Lerp(run[leg + 1], if span > 0 then math.clamp((gone - reach[leg]) / span, 0, 1) else 1)
			local back = run[leg] - run[leg + 1]
			if glint then
				glint.attachment.WorldPosition = at + UP * 0.4
			end
			if shower and back.Magnitude > 1e-3 then
				shower.attachment.WorldCFrame = Space.facing(at + UP * 0.3, back.Unit + UP * 0.5)
			end
		end)
	end)

	-- beat 4 (0.5 on): the dominoes, from the caster's end to the far end, on the server's times
	local chain: Chain = {
		burst = Pool.acquire(BURST, ORANGE, radius * 0.72),
		soot = Pool.acquire(BURST_SOOT, SOOT, radius * 0.72),
		lick = Pool.acquire(LICK, ORANGE, radius * 0.42),
		shock = Pool.acquire(SHOCK, YELLOW, radius * 1.7),
		smoke = if Quality.extras() then Pool.acquire(SMOKE, SOOT, radius * 0.4) else nil,
	}
	local count = #nodes
	local half = (nodes[1] - nodes[2]).Magnitude / 2
	for index = 1, count do
		context.at(times[index], function()
			local at = Space.ground(nodes[index])
			local toward = nodes[math.min(index + 1, count)] - nodes[math.max(index - 1, 1)]
			local away = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zAxis
			domino(chain, at, radius, index, count, away)
			-- the fuse is gone up to here: its soot stays as the scorch strip
			local burnt = (index - 1) / (count - 1) * fuse.length + half
			for _, piece in fuse.pieces do
				if fuse.length - (piece.from + piece.length / 2) <= burnt then
					blowPiece(piece)
				end
			end
			if index == 1 then
				fuse.blown = true
				Sfx.play("bass_boom", at, { volume = 0.8 })
			elseif index == count then
				Sfx.play("fire_explosion_big", at)
				Sfx.play("shockwave", at)
				task.delay(0.2, Sfx.play, "rock_debris", at)
				-- the far end: the big frame, for the one who struck it and for anyone near it
				if (mine and struck) or Space.nearMe(at, 45) then
					Feel.impactFrame(true, if mine then { caster } else nil)
					Feel.shake(0.9)
					Feel.vignette(Color3.new(0, 0, 0), 0.6, 0.45)
				end
			end
		end)
	end
	context.at(times[count] + 0.1, function()
		finish(chain.burst, chain.soot, chain.lick, chain.shock, chain.smoke)
	end)
end)

-- The technique's signature (Signatures/Fire defers to it) -----------------------------------------------------------

local signature: Kits.Signature = {
	Cast = function(fx, _color, _kit, _big)
		if rootOf(fx.caster) == nil then
			return nil
		end
		if fx.recast == true then
			return true -- the match strike is the Choreo; no generic recast snap
		end
		start(fx, fx.caster == Players.LocalPlayer.Character)
		return nil -- the generic cast (hand glow, perfect-press cue) still runs
	end,
	-- a new piece of the fuse
	Beam = function(fx, _color, _kit, _big)
		if fx.telegraph ~= true then
			return nil
		end
		local caster = fx.caster
		if rootOf(caster) == nil or typeof(fx.from) ~= "Vector3" or typeof(fx.to) ~= "Vector3" then
			return true
		end
		local seconds = if type(fx.duration) == "number" then math.clamp(fx.duration, 0.2, 8) else 2
		local line = lines[caster]
		if line == nil or line.blown or fx.segment == 1 then
			line = newLine(caster, Space.ground(fx.from), seconds + 0.5)
		end
		extend(line, Space.ground(fx.to))
		return true
	end,
	-- the server's blasts are drawn by the chain, on the plan's times
	Blast = function(fx, _color, _kit, _big)
		if fx.reaction then
			return nil
		end
		return true
	end,
}

return { signature = signature }
