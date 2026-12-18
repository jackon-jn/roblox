--!strict
--[[
	Leashed Sun: Ember Bolt (Fire) on screen, ported from the old game's Showpieces/LeashedSun and Signatures/Fire.
	The server half is Fireball.server; its messages arrive in `LeashedSun.handle(kind, payload)`.

	- Charge: a small sun grows on a braided flame leash, circling above the open right hand. Embers and dust are
	  drawn in to it. Three steps with a pop each; at full size a white ring and a punch-in on the caster.
	- Throw (lob = false): one full spin with the leash stretched, the ball drawing a ring of fire round the caster
	  (SPIN_TIME seconds), then the server's bolt leaves as a comet: white core, shed flame cones, each with a late
	  black twin, and a black smoke tail. A full charge takes the caster's camera for 0.6 s.
	- Lob (lob = true): a hop with the ball swelling overhead (HOP_TIME seconds), then the server's lob is drawn as a
	  spike on a short arc, and lands as a crater.

	Dropped from the old version: the full-body IK poses (Moves), so the arms do not pose; the caster's body is planted
	and turned to the aim instead. Everything here is local and cosmetic.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Fireball.Config)
local Feel = require(script.Parent.Feel)
local Kit = require(script.Parent.Kit)

local T = Kit.T
type Spec = Kit.Spec

local LeashedSun = {}

local WHITE_HOT = Color3.fromRGB(255, 248, 215)
local YELLOW = Color3.fromRGB(255, 205, 70)
local ORANGE = Color3.fromRGB(255, 110, 30)
local RED = Color3.fromRGB(200, 40, 15)
local FLAME = Color3.fromRGB(255, 150, 45) -- a flame mesh in flight (plain orange reads dark red against the sky)
local SOOT = Color3.fromRGB(24, 16, 14)
local DUST = Color3.fromRGB(150, 135, 115)
local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)
local PARALLEL = Enum.ParticleOrientation.VelocityParallel
local PERPENDICULAR = Enum.ParticleOrientation.VelocityPerpendicular

local GROW = Config.GROW_TIME
local SMALL_BALL, FULL_BALL = Config.SMALL_BALL, Config.FULL_BALL
local SPIN, HOP = Config.SPIN_TIME, Config.HOP_TIME
local HELD = 0.62 -- the ball on the leash is drawn this share of its thrown size (it swells as it is slung)
local TWIN_LATE = 2 / 60 -- the black twin of a shape comes two frames after it
local LEASH_REACH = 6.5 -- studs the leash stretches to in the spin

-- Emitter looks (sizes in studs at scale 1) ------------------------------------------------------------------------------

-- the white-hot dot at the heart of the ball
local HOT: Spec = {
	texture = T.dot,
	size = { 1, 0.7 },
	life = { 0.05, 0.07 },
	speed = { 0, 0 },
	emission = 1,
	brightness = 8,
	tint = WHITE_HOT,
	shades = { 0 },
	alpha = { 0, 0.5 },
}
local SMOKE_TRAIL: Spec = {
	texture = T.smokeToon,
	size = { 0.5, 1.3, 1.8 },
	life = { 0.35, 0.55 },
	speed = { 0, 1 },
	rot = { 0, 360 },
	rotSpeed = { -60, 60 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.15, 0, -0.2 },
	alpha = { 0.35, 0.5, 1 },
	zOffset = -0.5,
}
-- the explosion: one flipbook particle that plays once
local BURST: Spec = {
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
}
local STAR: Spec = {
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
}
local SPARKS: Spec = {
	texture = T.emberStreak,
	size = { 0.45, 0.35, 0 },
	life = { 0.3, 0.55 },
	speed = { 25, 45 },
	spread = 70,
	drag = 4,
	accel = Vector3.new(0, -25, 0),
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0, -0.3 },
	orient = PARALLEL,
}
local SMOKE: Spec = {
	texture = T.smokeToon,
	size = { 1.5, 3.2, 4.2 },
	life = { 0.7, 1.1 },
	speed = { 2, 6 },
	drag = 1.5,
	accel = Vector3.new(0, 5, 0),
	rot = { 0, 360 },
	rotSpeed = { -40, 40 },
	emission = 0,
	tint = SOOT,
	shades = { 0.2, 0, -0.2 },
	alpha = { 0.25, 0.4, 1 },
	zOffset = -1,
}
local PILLAR_FLAME: Spec = {
	texture = T.flameLoop,
	size = { 3, 4.6, 2 },
	life = { 0.35, 0.6 },
	speed = { 35, 60 },
	spread = 8,
	drag = 2,
	rot = { -10, 10 },
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
}
-- a crisp ring that races out flat along the ground
local SHOCK: Spec = {
	texture = T.shockRing,
	size = { 0.3, 1.8, 2 },
	life = { 0.3, 0.3 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = PERPENDICULAR,
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0.1 },
	alpha = { 0, 0.2, 1 },
}
local GROUND_FLAME: Spec = {
	texture = T.flameLoop,
	size = { 0.9, 1.4, 0.3 },
	life = { 0.3, 0.5 },
	speed = { 1, 3 },
	spread = 15,
	accel = Vector3.new(0, 6, 0),
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
}
local PUFF: Spec = {
	texture = T.smoke,
	size = { 1.2, 2.4, 3 },
	life = { 0.5, 0.9 },
	speed = { 3, 7 },
	spread = 80,
	drag = 1.5,
	rot = { 0, 360 },
	emission = 0,
	tint = DUST,
	shades = { 0.1, 0, -0.1 },
	alpha = { 0.4, 0.6, 1 },
}
-- the sun's corona: flame tongues that lick straight out of the ball, orange to deep red
local CORONA: Spec = {
	texture = T.flameLoop,
	size = { 0.5, 0.65, 0.3 },
	life = { 0.16, 0.26 },
	speed = { 2.2, 3.6 },
	rot = { -15, 15 },
	emission = 0.35,
	brightness = 2.2,
	tint = ORANGE,
	shades = { 0.45, 0, -0.55 },
	alpha = { 0.1, 0.15, 1 },
	orient = PARALLEL,
	flipbook = false,
}
-- an ember streak that flies in to the ball (shot from a shell round it)
local DRAWN_EMBER: Spec = {
	texture = T.emberStreak,
	size = { 0.55, 0.4, 0 },
	life = { 0.24, 0.24 },
	speed = { 10, 10 },
	spread = 0,
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.6, 0, -0.3 },
	alpha = { 1, 0, 0 },
	orient = PARALLEL,
}
-- dust lifted off the ground toward the ball
local DRAWN_DUST: Spec = {
	texture = T.smoke,
	size = { 0.9, 0.6, 0.1 },
	life = { 0.34, 0.34 },
	speed = { 8, 8 },
	spread = 0,
	rot = { 0, 360 },
	emission = 0,
	brightness = 1,
	tint = DUST,
	shades = { 0.1, 0, -0.1 },
	alpha = { 1, 0.45, 0.8 },
}

-- Explosions -----------------------------------------------------------------------------------------------------------

local function rumble(at: Vector3, amount: number, range: number)
	if Kit.nearMe(at, range) then
		Feel.shake(amount)
	end
end

-- A fireball bursting: white-hot pop, explosion, impact star, sparks thrown back, smoke, and a scorch if it is close
-- enough to the floor.
local function explode(at: Vector3, scale: number, direction: Vector3?)
	local back = Kit.facing(at, if direction and direction.Magnitude > 0 then -direction.Unit else UP)
	Kit.shape("ball", {
		cframe = CFrame.new(at),
		from = Vector3.one * 0.6 * scale,
		to = Vector3.one * 2.2 * scale,
		color = WHITE_HOT,
		life = 0.1,
		alpha = { 0.2, 1 },
	})
	Kit.burst(BURST, CFrame.new(at), ORANGE, scale, 1)
	Kit.burst(STAR, CFrame.new(at), YELLOW, scale, 1)
	Kit.burst(SPARKS, back, YELLOW, 1, 10)
	Kit.burst(SMOKE, CFrame.new(at), SOOT, scale * 0.6, 2)
	Kit.flash(at, ORANGE, 12 * scale)
	local floor = Kit.floor(at)
	if floor and (floor.position - at).Magnitude < 3 then
		Kit.mark(floor, T.scorch, 3.5 * scale, 4, nil, 0.15)
	end
end

-- Low flames over a crater while it burns.
local function burnField(at: Vector3, radius: number, life: number)
	local units: { Kit.Unit } = {}
	for _ = 1, math.clamp(math.floor(radius * 1.5), 6, 16) do
		local angle = math.random() * math.pi * 2
		local spot = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * math.sqrt(math.random()) * 0.9
		table.insert(units, Kit.stream(GROUND_FLAME, CFrame.new(Kit.ground(spot)), ORANGE, 0.9, 9))
	end
	task.delay(life, function()
		for _, unit in units do
			Kit.finish(unit)
		end
	end)
end

-- The lobbed fireball's landing: an explosion, a dome of fire, a torn-up crater and a burning field.
local function craterBlast(position: Vector3, radius: number, life: number)
	local at = Kit.ground(position)
	Kit.play("fire_explosion_big", at)
	Kit.play("bass_boom", at)
	Kit.play("ground_crack", at)
	task.delay(0.3, Kit.play, "rock_debris", at)
	explode(at + UP, radius / 3, nil)
	Kit.shape("dome", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.6, radius * 0.5, radius * 0.6),
		to = Vector3.new(radius * 2.4, radius * 1.2, radius * 2.4),
		color = ORANGE,
		life = 0.4,
		alpha = { 0.1, 1 },
	})
	Kit.shape("ring", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius, radius * 0.5, radius),
		to = Vector3.new(radius * 3.2, 0.1, radius * 3.2),
		color = YELLOW,
		life = 0.35,
		alpha = { 0, 1 },
	})
	Kit.burst(SHOCK, CFrame.new(at), YELLOW, radius * 2, 1)
	Kit.burst(PILLAR_FLAME, CFrame.new(at), ORANGE, radius / 4, 14)
	local floor = Kit.floor(position)
	if floor then
		Kit.crater(floor, radius * 0.8, 12, life, false)
		Kit.crater(floor, radius * 0.9, 6, life, true)
		Kit.fling(floor, 10, 40, radius * 0.12)
		Kit.mark(floor, T.crack, radius * 2.2, life + 0.5, ORANGE, 0.1)
	end
	burnField(at, radius, life)
	if Kit.nearMe(at, 30) then
		Feel.impactFrame()
	end
	rumble(at, 1, 45)
end

-- A full ball's explosion where it ended: a dome of fire, a shockwave and a scorched crater.
local function bigBlast(at: Vector3, radius: number)
	Kit.play("fire_explosion_big", at)
	Kit.play("bass_boom", at)
	explode(at, 2.5, nil)
	local ground = Kit.ground(at)
	Kit.shape("dome", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(radius * 0.5, radius * 0.4, radius * 0.5),
		to = Vector3.new(radius * 2.2, radius * 1.4, radius * 2.2),
		color = ORANGE,
		life = 0.4,
		alpha = { 0.1, 1 },
	})
	Kit.shape("ring", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(radius, radius * 0.4, radius),
		to = Vector3.new(radius * 3.5, 0.1, radius * 3.5),
		color = YELLOW,
		life = 0.35,
		alpha = { 0, 1 },
	})
	Kit.burst(SHOCK, CFrame.new(ground), YELLOW, radius * 2, 1)
	local floor = Kit.floor(at)
	if floor and (floor.position - at).Magnitude < 6 then
		Kit.crater(floor, radius * 0.5, 10, 3, false)
		Kit.fling(floor, 8, 35, 0.4)
		Kit.mark(floor, T.scorch, radius * 2.4, 6, nil, 0.1)
	end
	if Kit.nearMe(at, 30) then
		Feel.impactFrame()
		Feel.tilt(5, 0.4)
		Feel.vignette(ORANGE, 0.5, 0.4)
	end
	rumble(at, 0.9, 40)
end

-- The ball ---------------------------------------------------------------------------------------------------------------

type Ball = {
	core: Part, -- yellow heart (a white-hot dot burns over it)
	body: Part, -- orange sun
	rim: Part, -- deep red edge
	embers: { Part },
	flames: Kit.Unit?,
	flameScale: number,
	hot: Kit.Unit?,
	smoke: Kit.Unit, -- the black accent: soot shed where the ball was a few frames ago
	trail: { Vector3 }, -- where it was over the last frames
}

local function orb(name: string, color: Color3, material: Enum.Material, alpha: number): Part
	local part = Kit.part(name)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Color = color
	part.Material = material
	part.Transparency = alpha
	return part
end

local function newBall(at: Vector3): Ball
	local embers = {}
	for index = 1, 6 do
		table.insert(embers, orb("SunEmber", if index % 2 == 0 then YELLOW else WHITE_HOT, Enum.Material.Neon, 0))
	end
	local ball: Ball = {
		core = orb("SunCore", YELLOW, Enum.Material.Neon, 0),
		body = orb("SunBody", ORANGE, Enum.Material.Neon, 0.3),
		rim = orb("SunRim", RED, Enum.Material.Neon, 0.6),
		embers = embers,
		flames = nil,
		flameScale = 0,
		hot = nil,
		smoke = Kit.stream(SMOKE_TRAIL, CFrame.new(at), SOOT, 0.7, 10),
		trail = {},
	}
	local light = Instance.new("PointLight")
	light.Color = ORANGE
	light.Brightness = 2
	light.Range = 14
	light.Shadows = false
	light.Parent = ball.body
	return ball
end

-- Puts the ball at `at`, `diameter` studs across, stretched along `stretch` (unit, or nil for round).
local function placeBall(ball: Ball, at: Vector3, diameter: number, stretch: Vector3?)
	local now = os.clock()
	local frame = if stretch then CFrame.lookAlong(at, stretch) else CFrame.new(at) * CFrame.Angles(now * 3, now * 5, 0)
	local long = if stretch then 1.5 else 1
	local function size(share: number): Vector3
		return Vector3.new(diameter * share, diameter * share, diameter * share * long)
	end
	ball.core.Size, ball.core.CFrame = size(0.5), frame
	ball.body.Size, ball.body.CFrame = size(0.86), frame
	ball.rim.Size, ball.rim.CFrame = size(1.06), frame
	-- a ball swung past the camera (the spin's leash) would fill the screen: fade it out when the eye is inside it
	local camera = workspace.CurrentCamera
	local gap = if camera then (camera.CFrame.Position - at).Magnitude - diameter * 0.55 else math.huge
	local fade = 1 - math.clamp(gap / math.max(diameter, 2), 0, 1)
	ball.core.LocalTransparencyModifier = fade
	ball.body.LocalTransparencyModifier = fade
	ball.rim.LocalTransparencyModifier = fade
	table.insert(ball.trail, at)
	if #ball.trail > 3 then
		table.remove(ball.trail, 1)
	end
	-- six embers circle it on three tilted rings
	for index, ember in ball.embers do
		local ring = CFrame.Angles(0, 0, math.rad(60 * (index % 3)))
			* CFrame.Angles(0, now * (7 + index) + index * 2.1, 0)
		ember.Size = Vector3.one * math.max(diameter * 0.07, 0.14)
		ember.CFrame = CFrame.new(at) * ring * CFrame.new(diameter * 0.72, 0, 0)
	end
	-- the flames keep the ball's size: a new stream each time it has grown a step
	local wanted = math.max(math.floor(diameter * 2 + 0.5) / 2, 0.5)
	if wanted ~= ball.flameScale then
		if ball.flames then
			Kit.finish(ball.flames)
		end
		if ball.hot then
			Kit.finish(ball.hot)
		end
		ball.flameScale = wanted
		ball.flames = Kit.stream(CORONA, CFrame.new(at), ORANGE, wanted, 40)
		ball.hot = Kit.stream(HOT, CFrame.new(at), WHITE_HOT, wanted * 0.6, 40)
	end
	if ball.flames then
		ball.flames.attachment.WorldPosition = at
	end
	if ball.hot then
		ball.hot.attachment.WorldPosition = at
	end
	ball.smoke.attachment.WorldPosition = ball.trail[1]
end

local function freeBall(ball: Ball)
	if ball.flames then
		Kit.finish(ball.flames)
	end
	if ball.hot then
		Kit.finish(ball.hot)
	end
	Kit.finish(ball.smoke)
	for _, part in { ball.core, ball.body, ball.rim } do
		part:Destroy()
	end
	for _, ember in ball.embers do
		ember:Destroy()
	end
end

-- The leash: two flame strands that cross (a braid, twisting), a white-hot thread, and a black strand behind them.

type Leash = { host: Part, a0: Attachment, a1: Attachment, strands: { Beam }, widths: { number } }

local function newLeash(): Leash
	local host = Kit.part("SunLeash")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = host, host
	local leash: Leash = { host = host, a0 = a0, a1 = a1, strands = {}, widths = {} }
	local function strand(color: ColorSequence, width: number, emission: number, alpha: number, z: number)
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = T.ray
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 2.5
		beam.TextureSpeed = 3
		beam.Color = color
		beam.LightEmission = emission
		beam.LightInfluence = 0
		beam.Brightness = if emission > 0 then 3 else 1
		beam.Transparency = NumberSequence.new(alpha)
		beam.FaceCamera = true
		beam.Segments = 14
		beam.ZOffset = z
		beam.Parent = host
		table.insert(leash.strands, beam)
		table.insert(leash.widths, width)
	end
	strand(ColorSequence.new(SOOT), 1.1, 0, 0.3, -0.3)
	strand(ColorSequence.new(YELLOW, ORANGE), 0.8, 0.8, 0, 0)
	strand(ColorSequence.new(ORANGE, RED), 0.8, 0.8, 0, 0)
	strand(ColorSequence.new(WHITE_HOT), 0.28, 1, 0, 0.1)
	return leash
end

-- Runs the leash from `from` (the hand) to `to` (the ball); `width` scales its strands.
local function placeLeash(leash: Leash, from: Vector3, to: Vector3, width: number)
	local along = to - from
	if along.Magnitude < 0.05 then
		return
	end
	-- a Beam's curve handles lie along its attachments' X axes: turn them round the leash so the braid twists
	local frame = CFrame.lookAlong(from, along.Unit) * CFrame.Angles(0, 0, os.clock() * 14)
	leash.a0.WorldCFrame = frame * CFrame.Angles(0, math.pi / 2, 0)
	leash.a1.WorldCFrame = (frame.Rotation + to) * CFrame.Angles(0, math.pi / 2, 0)
	local bow = math.min(along.Magnitude * 0.3, 1.6)
	for index, beam in leash.strands do
		local scale = leash.widths[index] * width
		beam.Width0, beam.Width1 = scale * 0.7, scale * 1.3
		-- strands 2 and 3 bow to opposite sides and cross in the middle; the black one follows strand 2, wider
		local side = if index == 3 then -1 elseif index == 4 then 0 else 1
		beam.CurveSize0, beam.CurveSize1 = bow * side, bow * side
	end
end

-- Charging ---------------------------------------------------------------------------------------------------------------

type Charge = {
	ball: Ball,
	leash: Leash,
	at: Vector3, -- where the ball is
	diameter: number,
	circle: Part?, -- where a lob would land (this player's own charge only)
	roar: Kit.Handle,
	connection: RBXScriptConnection,
}
local charging: { [Model]: Charge } = {}

-- Where the local player's mouse (or screen centre on touch) meets the ground.
local function pointerGround(): Vector3?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local at = if UserInputService.MouseEnabled then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(at.X, at.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Players.LocalPlayer.Character :: any, camera }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return if hit then hit.Position else nil
end

-- Ends the charge loop and hands its ball and leash on (to the release, or to `fizzle`).
local function takeCharge(caster: Model): Charge?
	local charge = charging[caster]
	if charge == nil then
		return nil
	end
	charging[caster] = nil
	charge.connection:Disconnect()
	charge.roar:stop(0.15)
	if charge.circle then
		charge.circle:Destroy()
		charge.circle = nil
	end
	return charge
end

local function drop(charge: Charge)
	freeBall(charge.ball)
	charge.leash.host:Destroy()
end

-- The charge was stopped (interrupted, or it ran out): the ball goes out in a puff of black smoke.
local function fizzle(caster: Model)
	local charge = takeCharge(caster)
	if charge then
		Kit.burst(SMOKE_TRAIL, CFrame.new(charge.at), SOOT, charge.diameter * 0.5, 4)
		drop(charge)
	end
end

-- One ember and (near the ground) one wisp of dust fly in to the ball from a shell round it.
local function drawIn(at: Vector3, diameter: number)
	local reach = diameter * 0.5 + 3.5
	local from = at + Random.new():NextUnitVector() * reach
	Kit.shoot(DRAWN_EMBER, Kit.facing(from, at - from), YELLOW, 1, reach / 0.24, reach / 0.24)
	local floor = Kit.ground(at)
	if at.Y - floor.Y < 9 then
		local angle = math.random() * math.pi * 2
		local foot = floor + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (2.5 + math.random() * 2.5)
		local rise = at - foot
		Kit.shoot(DRAWN_DUST, Kit.facing(foot, rise), DUST, 1, rise.Magnitude / 0.34, rise.Magnitude / 0.34)
	end
end

-- The caster's own body stands still (and faces `facing`) for `seconds`, then gets its walk speed back exactly.
local planted = false
local function plant(caster: Model, seconds: number, facing: Vector3)
	local humanoid = caster:FindFirstChildOfClass("Humanoid")
	local root = caster.PrimaryPart
	if humanoid == nil or root == nil or planted then
		return
	end
	planted = true
	local speed, autoRotate = humanoid.WalkSpeed, humanoid.AutoRotate
	humanoid.WalkSpeed = 0
	humanoid.AutoRotate = false
	root.CFrame = CFrame.lookAlong(root.Position, facing)
	task.delay(seconds, function()
		planted = false
		if humanoid.Parent then
			humanoid.WalkSpeed = speed
			humanoid.AutoRotate = autoRotate
		end
	end)
end

--[[
	Charge: the ball grows on its leash above the open hand. Three steps (0.4, 0.8, 1.2 s), each with a pop; full at
	GROW, then it throbs until it is thrown. The caster's own client also shows where a lob would land.
]]
local function startCharge(caster: Model, windup: number)
	fizzle(caster)
	local root = caster.PrimaryPart
	local humanoid = caster:FindFirstChildOfClass("Humanoid")
	if root == nil or humanoid == nil then
		return
	end
	local mine = caster == Players.LocalPlayer.Character
	local startAt = os.clock() + Config.WINDUP
	local giveUp = os.clock() + math.clamp(windup, 0.2, 6) + 0.5
	local hand0 = Kit.hand(caster, false) or root.Position
	local circle: Part? = nil
	if mine then
		local made = Kit.part("LandingCircle")
		made.Shape = Enum.PartType.Cylinder
		made.Material = Enum.Material.Neon
		made.Color = ORANGE
		made.Transparency = 0.85
		circle = made
	end
	local ball = newBall(hand0)
	local charge: Charge = {
		ball = ball,
		leash = newLeash(),
		at = hand0,
		diameter = SMALL_BALL,
		circle = circle,
		roar = Kit.loop("flame_loop", ball.body, { volume = 0.8 }),
		connection = nil :: any,
	}
	charging[caster] = charge
	Kit.play("charge_up", root, { volume = 0.8 })
	local stage = 0
	local angle = 0
	local nextDraw, nextShake = 0, 0
	local last = os.clock()
	charge.connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt = now - last
		last = now
		local body = caster.PrimaryPart
		local hand = Kit.hand(caster, false)
		if now > giveUp or caster.Parent == nil or body == nil or hand == nil or humanoid.Health <= 0 then
			fizzle(caster)
			return
		end
		local grown = math.clamp((now - startAt) / GROW, 0, 1)
		-- three visible steps, eased between
		local step = math.min(math.floor(grown * 3 + 0.001), 3)
		if step > stage then
			stage = step
			local here = charge.at
			Kit.play("fire_ignite", here, { pitch = 0.9 + 0.15 * step })
			Kit.burst(STAR, CFrame.new(here), YELLOW, 0.5 + 0.35 * step, 1)
			Kit.burst(SPARKS, CFrame.new(here), YELLOW, 0.6, 6 + 4 * step)
			if step == 3 then
				-- full: a white ring off the ball (its black twin two frames late) and a punch-in on the caster
				if mine then
					Feel.zoomKick(4, 0.3)
					Feel.speedLines(0.3, 0.5, YELLOW)
				end
				Kit.play("fire_whoosh", here)
				Kit.flash(here, ORANGE, 18)
				local flat = CFrame.new(here) * CFrame.Angles(math.pi / 2, 0, 0)
				for layer, color in { WHITE_HOT, SOOT } do
					task.delay((layer - 1) * TWIN_LATE, function()
						local twin = if layer == 2 then 1.1 else 1
						Kit.shape("ring", {
							cframe = flat,
							from = Vector3.new(FULL_BALL, 0.3, FULL_BALL) * HELD * twin,
							to = Vector3.new(FULL_BALL * 3.2, 0.1, FULL_BALL * 3.2) * HELD * twin,
							color = color,
							material = if layer == 2 then Enum.Material.SmoothPlastic else nil,
							life = 0.25,
							alpha = { if layer == 2 then 0.3 else 0, 1 },
						})
					end)
				end
			end
		end
		local throb = if stage >= 3 then 1 + 0.07 * math.sin(now * 22) else 1
		local diameter = (SMALL_BALL + (FULL_BALL - SMALL_BALL) * (stage / 3 + (grown * 3 - stage) / 3 * 0.35))
			* throb
			* HELD
		charge.diameter = diameter
		-- it circles above the palm, faster and wider as it grows, on a tilted ring
		angle += dt * (7 + 8 * grown)
		local wide = 0.7 + 0.9 * grown
		local centre = hand + UP * (diameter * 0.5 + 1.5)
		local at = centre
			+ Vector3.new(math.cos(angle) * wide, math.sin(angle + 1) * 0.3 * wide, math.sin(angle) * wide)
		charge.at = at
		placeBall(ball, at, diameter, nil)
		placeLeash(charge.leash, hand, at, 0.6 + 0.6 * grown)
		if now >= nextDraw then
			nextDraw = now + 0.07 - 0.03 * grown
			drawIn(at, diameter)
		end
		if mine and stage >= 3 and now >= nextShake then
			nextShake = now + 0.25
			Feel.shake(0.12)
		end
		if charge.circle then
			local pointer = pointerGround() or body.Position
			local offset = (pointer - body.Position) * FLAT
			if offset.Magnitude > Config.LOB_RANGE then
				pointer = body.Position + offset.Unit * Config.LOB_RANGE
			end
			local radius = Config.LOB_RADIUS_BASE + Config.LOB_RADIUS_GROWN * grown
			charge.circle.Size = Vector3.new(0.15, radius * 2, radius * 2)
			charge.circle.CFrame = CFrame.new(Kit.ground(pointer) + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
		end
	end)
end

-- The comet (the thrown ball in flight) ----------------------------------------------------------------------------------------

type Comet = {
	ball: Ball,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	flight: number, -- seconds until it is gone
	size: number,
	born: number,
	to: Vector3?, -- a lob: where it lands (it is then drawn on a short spike arc)
	nextCone: number,
	position: Vector3,
}
local comets: { Comet } = {}

-- One shed flame cone (wide end leading) in three layers: a yellow-hot inner cone, the orange flame, and its black
-- twin: two frames late, a tenth longer, and set back so it shows as a dark tail and never covers the flame.
local CONE_LAYERS = {
	{ color = YELLOW, wide = 0.62, long = 0.8, back = -0.15, alpha = 0, drift = 0.8, late = 0 },
	{ color = FLAME, wide = 1, long = 1, back = 0, alpha = 0.05, drift = 0.72, late = 0 },
	{ color = SOOT, wide = 0.85, long = 1.1, back = 0.7, alpha = 0.15, drift = 0.6, late = TWIN_LATE },
}
local function shedCone(at: Vector3, direction: Vector3, size: number, speed: number)
	for index, layer in CONE_LAYERS do
		local frame = CFrame.lookAlong(at - direction * size * layer.back, -direction)
		local function play()
			Kit.shape("cone", {
				cframe = frame,
				from = Vector3.new(size * layer.wide, size * layer.wide, size * 1.3 * layer.long),
				to = Vector3.new(size * 1.5 * layer.wide, size * 1.5 * layer.wide, size * 3.6 * layer.long),
				color = layer.color,
				material = if index == 3 then Enum.Material.SmoothPlastic else nil,
				life = 0.2,
				alpha = { layer.alpha, 1 },
				drift = direction * speed * layer.drift,
			})
		end
		if layer.late > 0 then
			task.delay(layer.late, play)
		else
			play()
		end
	end
end

local function endComet(index: number)
	local comet = table.remove(comets, index)
	if comet then
		freeBall(comet.ball)
	end
end

local function stepComets()
	local now = os.clock()
	for index = #comets, 1, -1 do
		local comet = comets[index]
		local age = now - comet.born
		if age >= comet.flight then
			endComet(index) -- a straight one that ran out (a hit ends it sooner: `boltEnd`); a lob at its crater
			continue
		end
		local position, heading
		local to = comet.to
		if to then
			-- the spike: a short flat arc that dives harder and harder
			local u = age / comet.flight
			position = comet.origin:Lerp(to, u ^ 1.5) + UP * (1.6 * 4 * u * (1 - u) * (1 - u))
			heading = position - comet.position
			heading = if heading.Magnitude > 0.01 then heading.Unit else comet.direction
		else
			position = comet.origin + comet.direction * comet.speed * age
			heading = comet.direction
		end
		comet.position = position
		placeBall(comet.ball, position, comet.size, heading)
		if now >= comet.nextCone then
			comet.nextCone = now + 0.06
			shedCone(position, heading, comet.size, comet.speed)
		end
	end
end

-- The release ------------------------------------------------------------------------------------------------------------------

-- Runs `each(age)` every frame until it returns false or `seconds` have passed, then `done`.
local function during(seconds: number, each: (age: number) -> boolean, done: () -> ())
	local startedAt = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local age = os.clock() - startedAt
		if age >= seconds or not each(age) then
			connection:Disconnect()
			done()
		end
	end)
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

--[[
	The throw. 0-SPIN: one accelerating spin; the leash stretches to LEASH_REACH and the ball, following the hand,
	draws a tilted ring of fire round the caster. SPIN: the leash snaps and the server's bolt leaves (drawn as the comet
	by `bolt`).
]]
local function throw(charge: Charge, caster: Model, root: BasePart, aim: Vector3, grown: number)
	local full = grown >= Config.FULL_GROWN
	local mine = caster == Players.LocalPlayer.Character
	local centre = root.Position
	local flat = (aim - centre) * FLAT
	local forward = if flat.Magnitude > 0.5 then flat.Unit else (root.CFrame.LookVector * FLAT).Unit
	local ball, leash = charge.ball, charge.leash
	local diameter = charge.diameter
	if mine then
		plant(caster, SPIN + 0.1, forward)
	end
	Kit.play("whoosh_heavy", root, { pitch = 1.35 })
	Kit.play("fire_whoosh", root, { pitch = 1.2, volume = 0.8 })
	-- the spin's wind lifts a ring of dust off the ground
	local ground = Kit.ground(centre)
	Kit.shape("ring", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(3, 0.5, 3),
		to = Vector3.new(LEASH_REACH * 2.6, 0.15, LEASH_REACH * 2.6),
		color = WHITE_HOT,
		life = SPIN + 0.05,
		alpha = { 0.55, 1 },
		spin = 500,
	})
	Kit.burst(PUFF, CFrame.new(ground), DUST, 1.4, 8)
	-- the ring of fire the ball draws: a wide flame ribbon and a white-hot thread in it
	local ribbon = Kit.trail(charge.at, ORANGE, diameter * 1.3, 0.4)
	local thread = Kit.trail(charge.at, WHITE_HOT, diameter * 0.6, 0.3)
	local camera = workspace.CurrentCamera
	if mine and full and camera then
		-- the caster's camera: a slight orbit round the spin, then a kick back as the ball leaves
		local home = camera.CFrame.Position
		local offset = home - centre
		local function orbit(degrees: number, pull: number): Vector3
			return centre + CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(offset) * pull
		end
		local chest = centre + UP
		local fov = camera.FieldOfView
		Feel.shot(caster, {
			{ t = 0, eye = home, focus = chest, fov = fov },
			{ t = 0.15, eye = orbit(16, 0.88), focus = chest, fov = fov - 5 },
			{ t = SPIN, eye = orbit(30, 0.8), focus = chest + forward * 2, fov = fov - 7 },
			{
				t = SPIN + 0.07,
				eye = orbit(30, 0.8) - forward * 5 + UP * 0.8,
				focus = chest + forward * 12,
				fov = fov + 12,
			},
			{ t = 0.6, eye = home, focus = chest + forward * 8, fov = fov },
		}, 0.6)
		Feel.speedLines(SPIN, 0.5, YELLOW)
	end
	local from = charge.at
	during(SPIN, function(age)
		local hand = Kit.hand(caster, false)
		local body = rootOf(caster)
		if hand == nil or body == nil then
			return false
		end
		local u = age / SPIN
		-- the ball flies on the end of the arm's line, further out as the leash stretches
		local arm = (hand - body.Position) * FLAT
		local out = if arm.Magnitude > 0.3 then arm.Unit else forward
		local reach = 1.6 + (LEASH_REACH - 1.6) * math.sin(math.min(u * 1.5, 1) * math.pi / 2) + diameter * 0.5
		-- a tilted ring: high behind the caster, low in front
		local at = body.Position + out * reach + UP * (1.3 - 1.1 * out:Dot(forward))
		at = from:Lerp(at, math.min(age / 0.07, 1)) -- off the palm and out
		charge.at = at
		placeBall(ball, at, diameter * (1 + (1 / HELD - 1) * u), nil) -- it swells to its thrown size
		placeLeash(leash, hand, at, 1.1 + 0.5 * u)
		ribbon.Position = at
		thread.Position = at
		return true
	end, function()
		-- the leash snaps: sparks along it, and the ball is the server's comet from here
		local hand = Kit.hand(caster, false)
		if hand then
			Kit.burst(SPARKS, CFrame.new(hand:Lerp(charge.at, 0.5)), YELLOW, 0.8, 10)
		end
		drop(charge)
		Kit.dropTrail(ribbon)
		Kit.dropTrail(thread)
	end)
end

--[[
	The lob. The caster hops and the ball swells overhead (HOP seconds); then the server's lob leaves as a spike
	(drawn by `bolt`) and lands as a crater (`blast`).
]]
local function lob(charge: Charge, caster: Model, root: BasePart, aim: Vector3)
	local mine = caster == Players.LocalPlayer.Character
	local flat = (aim - root.Position) * FLAT
	local forward = if flat.Magnitude > 0.5 then flat.Unit else (root.CFrame.LookVector * FLAT).Unit
	local ball, leash = charge.ball, charge.leash
	local diameter = charge.diameter
	if mine then
		plant(caster, HOP + 0.2, forward)
		root.AssemblyLinearVelocity = Vector3.new(0, 34, 0) -- the hop (about 3 studs up)
	end
	Kit.play("charge_up", root, { pitch = 1.5, volume = 0.7 })
	Kit.play("whoosh_light", root, { pitch = 0.8 })
	Kit.burst(PUFF, CFrame.new(Kit.ground(root.Position)), DUST, 1.2, 8)
	local from = charge.at
	during(HOP, function(age)
		local hands = Kit.hand(caster, true)
		local head = caster:FindFirstChild("Head")
		if hands == nil or head == nil or not head:IsA("BasePart") then
			return false
		end
		local u = math.clamp((age - 0.09) / 0.2, 0, 1)
		local rise = 1 - (1 - u) ^ 3
		local swell = diameter * (1 + (1 / HELD - 1) * rise) * (1 + 0.05 * math.sin(age * 60))
		local at = from:Lerp(head.Position + UP * (1.6 + swell * 0.5), rise)
		charge.at = at
		placeBall(ball, at, swell, nil)
		placeLeash(leash, hands, at, 1.2)
		drawIn(at, swell)
		return true
	end, function()
		Kit.play("whoosh_heavy", root, { pitch = 1.1 })
		if mine then
			Feel.shakeAlong(-UP, 0.5)
		end
		drop(charge)
	end)
end

-- Messages from the server -----------------------------------------------------------------------------------------------------

local function asModel(value: unknown): Model?
	return if typeof(value) == "Instance" and (value :: Instance):IsA("Model") then value :: Model else nil
end

local function asVector(value: unknown): Vector3?
	return if typeof(value) == "Vector3" then value :: Vector3 else nil
end

local function onThrow(fx: any)
	local caster = asModel(fx.caster)
	local aim = asVector(fx.aim)
	if caster == nil or aim == nil or type(fx.grown) ~= "number" then
		return
	end
	local charge = takeCharge(caster)
	local root = rootOf(caster)
	if charge == nil or root == nil then
		if charge then
			drop(charge) -- no body to play it on
		end
		return
	end
	if fx.lob == true then
		lob(charge, caster, root, aim)
	else
		throw(charge, caster, root, aim, fx.grown)
	end
end

-- The server's ball leaves: a comet (far throw) or a spike (lob).
local function onBolt(fx: any)
	local origin, direction = asVector(fx.origin), asVector(fx.direction)
	if origin == nil or direction == nil or direction.Magnitude == 0 then
		return
	end
	if type(fx.speed) ~= "number" or type(fx.flight) ~= "number" or type(fx.size) ~= "number" then
		return
	end
	local size: number = fx.size
	local power = math.clamp(size / FULL_BALL, 0.3, 1)
	local unit = direction.Unit
	local to = asVector(fx.to)
	table.insert(comets, {
		ball = newBall(origin),
		origin = origin,
		direction = unit,
		speed = fx.speed,
		flight = math.max(fx.flight, 0.05),
		size = size,
		born = os.clock(),
		to = to,
		nextCone = 0,
		position = origin,
	})
	if to then
		-- the spike: a white-hot pop overhead
		Kit.play("fireball_launch", origin, { pitch = 0.9 })
		Kit.burst(STAR, CFrame.new(origin), YELLOW, 0.8 + power, 1)
		return
	end
	-- the crack of the release: a star, and a blast cone with its black twin
	Kit.play("fireball_launch", origin, { pitch = 1.15 - 0.35 * power })
	Kit.play("hit_heavy", origin, { pitch = 1.5, volume = 0.6 })
	Kit.burst(STAR, CFrame.new(origin + unit * 2), YELLOW, 0.6 + power, 1)
	for layer, color in { WHITE_HOT, ORANGE, SOOT } do
		task.delay((layer - 1) * TWIN_LATE * 0.5, function()
			local grow = 0.7 + 0.2 * layer
			Kit.shape("cone", {
				cframe = CFrame.lookAlong(origin + unit * 1.2, -unit),
				from = Vector3.new(0.8, 0.8, 1) * (0.6 + power) * grow,
				to = Vector3.new(2.8, 2.8, 3.6) * (0.6 + power) * grow,
				color = color,
				material = if layer == 3 then Enum.Material.SmoothPlastic else nil,
				life = 0.16,
				alpha = { if layer == 3 then 0.25 else 0.1, 1 },
			})
		end)
	end
	if power > 0.9 and Kit.nearMe(origin, 20) then
		Feel.shake(0.4) -- the throw of a full one kicks back
		if Kit.nearMe(origin, 6) then
			Feel.shakeAlong(-unit, 0.6)
		end
	end
end

-- The straight bolt ended at `at` (a hit, a wall, or a full ball's last stretch): the comet there goes, and it bursts.
local function onBoltEnd(fx: any)
	local at, direction = asVector(fx.position), asVector(fx.direction)
	if at == nil then
		return
	end
	local best, bestGap = nil, 12
	for index, comet in comets do
		local gap = (comet.position - at).Magnitude
		if comet.to == nil and gap < bestGap then
			best, bestGap = index, gap
		end
	end
	local size = if best then comets[best].size else nil
	if best then
		endComet(best)
	end
	Kit.play("fire_explosion_small", at)
	explode(at, if size then math.clamp(size / 2, 0.5, 3) else 1, direction)
	if Kit.nearMe(at, 25) then
		Feel.shake(0.25)
	end
end

local function onBlast(fx: any)
	local at = asVector(fx.position)
	if at == nil or type(fx.radius) ~= "number" or type(fx.life) ~= "number" then
		return
	end
	if fx.lob == true then
		craterBlast(at, fx.radius, fx.life)
	else
		bigBlast(at, fx.radius)
	end
end

function LeashedSun.isCharging(caster: Model): boolean
	return charging[caster] ~= nil
end

function LeashedSun.handle(kind: string, fx: any)
	if type(fx) ~= "table" then
		return
	end
	if kind == "Charge" then
		local caster = asModel(fx.caster)
		if caster and type(fx.windup) == "number" then
			startCharge(caster, fx.windup)
		end
	elseif kind == "End" then
		local caster = asModel(fx.caster)
		if caster then
			fizzle(caster)
		end
	elseif kind == "Throw" then
		onThrow(fx)
	elseif kind == "Bolt" then
		onBolt(fx)
	elseif kind == "BoltEnd" then
		onBoltEnd(fx)
	elseif kind == "Blast" then
		onBlast(fx)
	end
end

function LeashedSun.start()
	RunService.RenderStepped:Connect(stepComets)
end

return LeashedSun
