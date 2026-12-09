--!strict
--[[
	Leashed Sun: Ember Bolt (Fire) on screen. The server half is Ranged.ChargeBolt; its beats are SPIN / HOP below.

	- Charging (fx Cast): a small sun grows on a braided flame leash, circling above the open right hand. Embers and
	  dust are drawn in to it. Three steps with a pop each; at full size a white ring and a punch-in on the caster.
	- Throw (fx Choreo, lob = false): one full spin with the leash stretched, the ball drawing a ring of fire round
	  the caster (SPIN seconds), then the server's bolt leaves as a comet: white core, shed flame cones, each with a
	  late black twin, and a black smoke tail. The arm is held out. A full charge takes the caster's camera for 0.6 s
	  (a slight orbit, then a kick back).
	- Lob (lob = true): a hop with both hands overhead and the ball swelling above the head (HOP seconds), then the
	  server's lob is drawn as a spike on a short arc (the crater is the signature's Blast in Signatures/Fire).

	The poses are local to this file. Everything here is local and cosmetic; only this player's own body is held
	in place for the beat (Choreo's own-body drive).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Choreo = require(script.Parent.Parent.Choreo)
local Feel = require(script.Parent.Parent.Feel)
local Kits = require(script.Parent.Parent.Kits)
local Moves = require(script.Parent.Parent.Moves)
local Pool = require(script.Parent.Parent.Pool)
local Quality = require(script.Parent.Parent.Quality)
local Sfx = require(script.Parent.Parent.Sfx)
local Shapes = require(script.Parent.Parent.Shapes)
local Space = require(script.Parent.Parent.Space)
local T = require(script.Parent.Parent.Textures)

local LeashedSun = {}

-- What Signatures/Fire lends: its shared fire looks and its fireball burst.
export type Tools = {
	hot: Kits.Spec, -- white-hot dot (additive: the ball's heart)
	smoke: Kits.Spec, -- black smoke tail
	star: Kits.Spec, -- impact star
	sparks: Kits.Spec,
	explode: (at: Vector3, scale: number, direction: Vector3?) -> (),
}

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

-- the server's numbers (Ranged.ChargeBolt / lobFireball)
local GROW = 1.2 -- seconds of holding to full size
local SMALL_BALL, FULL_BALL = 0.9 * 1.6, 3.2 * 1.6 -- the bolt's radius x 1.6 (Projectiles' fx size)
local LOB_RANGE = 30
local SPIN = 0.3 -- the throw's spin before the bolt leaves
local HOP = 0.45 -- the lob's hop before the spike
local HELD = 0.62 -- the ball on the leash is drawn this share of its thrown size (it swells as it is slung)
local TWIN_LATE = 2 / 60 -- the black twin of a shape comes two frames after it
local LEASH_REACH = 6.5 -- studs the leash stretches to in the spin

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "LeashedSun." .. key
	return props :: any
end

-- the sun's corona: flame tongues that lick straight out of the ball, orange to deep red
local CORONA = spec("corona", {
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
})
-- an ember streak that flies in to the ball (shot from a shell round it)
local DRAWN_EMBER = spec("drawnEmber", {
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
})
-- dust lifted off the ground toward the ball
local DRAWN_DUST = spec("drawnDust", {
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
})

-- Poses (Moves: hands from the shoulder in the chest's frame {right, up, back}; forward is -back) ------------------

type Pose = Moves.Pose
local function move(keys: { any }, legs: number?): Moves.Move
	return { keys = keys :: { Moves.Key }, legs = legs }
end

local READY: Pose = {
	drop = 0.35,
	root = { 0, -20, 0 },
	waist = { -8, 12, 0 },
	rHand = { 0.2, -0.8, -1.2 },
	lHand = { -0.1, -0.4, -1.5 },
	lFoot = { -0.1, 0, -0.9 },
	rFoot = { 0.2, 0, 0.8 },
}
-- charging: the right palm open, out and up; the left arm guards. The legs keep walking (legs = 0).
local PALM: Pose = {
	waist = { -4, -14, 0 },
	neck = { -6, -22, 0 },
	rHand = { 1.35, 0.75, -0.55 },
	rElbow = { 0.6, -1, 0.2 },
	rWrist = { -70, 0, 0 },
	lHand = { -0.55, -0.55, -1.0 },
}
local CHARGE = move({
	{ w = 0, pose = READY },
	{ w = 0.04, pose = PALM, ease = "pop" },
	{ w = 1, pose = PALM, ease = "linear" },
}, 0)

-- the sling: a pirouette on the left foot with the leash arm flung wide, the body turned `yaw` degrees
local function sling(yaw: number, reach: number): Pose
	return {
		drop = 0.5,
		root = { 6, yaw, -8 },
		waist = { -6, 18, 0 },
		neck = { 0, 30, 0 },
		rHand = { reach, 0.25, -0.15 },
		rElbow = { 0, -0.3, 1 },
		lHand = { -1.5, 0.3, 0.5 },
		lFoot = { 0.35, 0, 0 },
		rFoot = { -0.2, 0.45, 0.25 },
		rToe = -25,
	}
end
-- the release: a long lunge, the throwing arm straight out along the aim and held there
local SLING_OUT: Pose = {
	drop = 0.75,
	root = { -10, 38, 0 },
	shift = { 0, 0, -0.6 },
	waist = { -16, 30, 0 },
	neck = { 8, -55, 0 },
	rHand = { -0.75, 0.25, -2.4 },
	rWrist = { -30, 0, 0 },
	lHand = { -0.9, -0.5, 1.7 },
	lFoot = { -0.25, 0, -1.9 },
	rFoot = { 0.35, 0.2, 1.6 },
	rToe = -35,
}
-- the turn speeds up: 1.25 turns in SPIN seconds, ending side-on with the arm along the aim
local THROW = move({
	{ w = 0, pose = PALM },
	{ s = 0.075, pose = sling(56, 1.6), ease = "pop" },
	{ s = 0.15, pose = sling(159, 2.1), ease = "linear" },
	{ s = 0.225, pose = sling(292, 2.3), ease = "linear" },
	{ s = SPIN, pose = sling(450, 2.3), ease = "linear" },
	{ s = SPIN + 0.07, pose = SLING_OUT, ease = "whip" },
	{ s = SPIN + 0.42, pose = SLING_OUT, ease = "linear" }, -- the arm is held out
	{ s = SPIN + 0.75, pose = READY, ease = "inOut" },
})

-- the lob: a deep dip, the hop with both hands and the ball overhead, the spike
local DIP: Pose = {
	drop = 1.0,
	root = { -14, 0, 0 },
	waist = { -12, 0, 0 },
	neck = { 12, 0, 0 },
	rHand = { 0.5, 0.2, -1.1 },
	lHand = { -0.5, 0.2, -1.1 },
	lFoot = { -0.3, 0, 0 },
	rFoot = { 0.3, 0, 0 },
}
local OVERHEAD: Pose = {
	drop = -0.2,
	root = { 16, 0, 0 },
	waist = { 18, 0, 0 },
	neck = { 28, 0, 0 },
	rHand = { 0.35, 2.3, 0.35 },
	lHand = { -0.35, 2.3, 0.35 },
	rFoot = { 0.15, 0.9, 0.7 }, -- knees tucked under the hop
	lFoot = { -0.15, 0.55, 0.3 },
	rToe = -40,
	lToe = -40,
}
local SPIKE: Pose = {
	drop = 0.5,
	root = { -38, 0, 0 },
	shift = { 0, 0, -0.3 },
	waist = { -40, 0, 0 },
	neck = { 30, 0, 0 },
	rHand = { 0.3, -1.3, -1.5 },
	lHand = { -0.3, -1.3, -1.5 },
	rWrist = { -60, 0, 0 },
	lWrist = { -60, 0, 0 },
	rFoot = { 0.3, 0.5, 1.2 },
	lFoot = { -0.3, 0.2, 0.6 },
}
local LOB = move({
	{ w = 0, pose = PALM },
	{ s = 0.09, pose = DIP, ease = "out" },
	{ s = 0.24, pose = OVERHEAD, ease = "pop" },
	{ s = HOP - 0.02, pose = OVERHEAD, ease = "linear" },
	{ s = HOP + 0.06, pose = SPIKE, ease = "whip" },
	{ s = HOP + 0.32, pose = SPIKE, ease = "linear" },
	{ s = HOP + 0.62, pose = READY, ease = "inOut" },
})

-- The ball ---------------------------------------------------------------------------------------------------------

type Ball = {
	core: Part, -- yellow heart (a white-hot dot burns over it)
	body: Part, -- orange sun
	rim: Part, -- deep red edge
	embers: { Part },
	flames: Pool.Unit?,
	flameScale: number,
	hot: Pool.Unit?,
	hotScale: number,
	smoke: Pool.Unit?, -- the black accent: soot shed where the ball was two frames ago
	trail: { Vector3 }, -- where it was over the last frames
	tools: Tools,
}

local function orb(name: string, color: Color3, material: Enum.Material, alpha: number): Part
	local part = Pool.part(name)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Color = color
	part.Material = material
	part.Transparency = alpha
	return part
end

local function newBall(tools: Tools, at: Vector3): Ball
	local embers = {}
	for index = 1, 6 do
		local ember = orb("SunEmber", if index % 2 == 0 then YELLOW else WHITE_HOT, Enum.Material.Neon, 0)
		table.insert(embers, ember)
	end
	local ball: Ball = {
		core = orb("SunCore", YELLOW, Enum.Material.Neon, 0),
		body = orb("SunBody", ORANGE, Enum.Material.Neon, 0.3),
		rim = orb("SunRim", RED, Enum.Material.Neon, 0.6),
		embers = embers,
		flames = nil,
		flameScale = 0,
		hot = nil,
		hotScale = 0,
		smoke = Pool.stream(tools.smoke, CFrame.new(at), SOOT, 0.7, 10),
		trail = {},
		tools = tools,
	}
	if Quality.extras() then
		local light = Instance.new("PointLight")
		light.Color = ORANGE
		light.Brightness = 2
		light.Range = 14
		light.Shadows = false
		light.Parent = ball.body
	end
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
			Pool.finish(ball.flames)
		end
		if ball.hot then
			Pool.finish(ball.hot)
		end
		ball.flameScale = wanted
		ball.flames = Pool.stream(CORONA, CFrame.new(at), ORANGE, wanted, 40)
		ball.hot = Pool.stream(ball.tools.hot, CFrame.new(at), WHITE_HOT, wanted * 0.6, 40)
	end
	if ball.flames then
		ball.flames.attachment.WorldPosition = at
	end
	if ball.hot then
		ball.hot.attachment.WorldPosition = at
	end
	if ball.smoke then
		ball.smoke.attachment.WorldPosition = ball.trail[1]
	end
end

local function freeBall(ball: Ball)
	if ball.flames then
		Pool.finish(ball.flames)
	end
	if ball.hot then
		Pool.finish(ball.hot)
	end
	if ball.smoke then
		Pool.finish(ball.smoke)
	end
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
	local host = Pool.part("SunLeash")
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

local function freeLeash(leash: Leash)
	leash.host:Destroy()
end

-- Charging ---------------------------------------------------------------------------------------------------------

type Charge = {
	ball: Ball,
	leash: Leash,
	at: Vector3, -- where the ball is
	diameter: number,
	grown: number,
	circle: Part?,
	roar: Sfx.Handle,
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
	freeLeash(charge.leash)
end

-- The charge was stopped (interrupted, or it ran out): the ball goes out in a puff of black smoke.
local function fizzle(caster: Model)
	local charge = takeCharge(caster)
	if charge then
		Pool.burst(charge.ball.tools.smoke, CFrame.new(charge.at), SOOT, charge.diameter * 0.5, 4)
		drop(charge)
	end
end

-- One ember and (near the ground) one wisp of dust fly in to the ball from a shell round it.
local function drawIn(at: Vector3, diameter: number)
	if Pool.spare() < 14 then
		return
	end
	local reach = diameter * 0.5 + 3.5
	local from = at + Random.new():NextUnitVector() * reach
	Pool.shoot(DRAWN_EMBER, Space.facing(from, at - from), YELLOW, 1, 1, reach / 0.24, reach / 0.24)
	local floor = Space.ground(at)
	if Quality.extras() and at.Y - floor.Y < 9 then
		local angle = math.random() * math.pi * 2
		local foot = floor + Vector3.new(math.cos(angle), 0, math.sin(angle)) * (2.5 + math.random() * 2.5)
		local rise = at - foot
		Pool.shoot(DRAWN_DUST, Space.facing(foot, rise), DUST, 1, 1, rise.Magnitude / 0.34, rise.Magnitude / 0.34)
	end
end

--[[
	fx Cast: the ball grows on its leash above the open hand. Three steps (0.4, 0.8, 1.2 s), each with a pop; full
	at GROW, then it throbs until it is thrown. The caster's own client also shows where a lob would land.
]]
local function startCharge(tools: Tools, fx: any)
	local caster: Model = fx.caster
	fizzle(caster)
	local root = caster.PrimaryPart
	if root == nil then
		return
	end
	local mine = caster == Players.LocalPlayer.Character
	local startAt = os.clock() + 0.1 -- the mechanic's windup
	local giveUp = os.clock() + math.clamp(fx.windup, 0.2, 6) + 0.5
	Moves.play(caster, CHARGE, math.clamp(fx.windup, 0.2, 6))
	local hand0 = Space.hand(caster, false) or root.Position
	local circle: Part? = nil
	if mine then
		local made = Pool.part("LandingCircle")
		made.Shape = Enum.PartType.Cylinder
		made.Material = Enum.Material.Neon
		made.Color = ORANGE
		made.Transparency = 0.85
		circle = made
	end
	local ball = newBall(tools, hand0)
	local charge: Charge = {
		ball = ball,
		leash = newLeash(),
		at = hand0,
		diameter = SMALL_BALL,
		grown = 0,
		circle = circle,
		roar = Sfx.loop("flame_loop", ball.body, { volume = 0.8 }),
		connection = nil :: any,
	}
	charging[caster] = charge
	Sfx.play("charge_up", root, { volume = 0.8 })
	local stage = 0
	local angle = 0
	local nextDraw, nextShake = 0, 0
	local last = os.clock()
	charge.connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt = now - last
		last = now
		local body = caster.PrimaryPart
		local hand = Space.hand(caster, false)
		if now > giveUp or caster.Parent == nil or body == nil or hand == nil then
			fizzle(caster)
			return
		end
		local grown = math.clamp((now - startAt) / GROW, 0, 1)
		charge.grown = grown
		-- three visible steps, eased between
		local step = math.min(math.floor(grown * 3 + 0.001), 3)
		if step > stage then
			stage = step
			local here = charge.at
			Sfx.play("fire_ignite", here, { pitch = 0.9 + 0.15 * step })
			Pool.burst(tools.star, CFrame.new(here), YELLOW, 0.5 + 0.35 * step, 1)
			if Quality.extras() then
				Pool.burst(tools.sparks, CFrame.new(here), YELLOW, 0.6, 6 + 4 * step)
			end
			if step == 3 then
				-- full: a white ring off the ball (its black twin two frames late) and a punch-in on the caster
				if mine then
					Feel.zoomKick(4, 0.3)
					Feel.speedLines(0.3, 0.5, YELLOW)
				end
				Sfx.play("fire_whoosh", here)
				Pool.flash(here, ORANGE, 18)
				local flat = CFrame.new(here) * CFrame.Angles(math.pi / 2, 0, 0)
				for layer, color in { WHITE_HOT, SOOT } do
					task.delay((layer - 1) * TWIN_LATE, function()
						Shapes.play("ring", {
							cframe = flat,
							from = Vector3.new(FULL_BALL, 0.3, FULL_BALL) * HELD * (if layer == 2 then 1.1 else 1),
							to = Vector3.new(FULL_BALL * 3.2, 0.1, FULL_BALL * 3.2) * HELD * (if layer == 2
								then 1.1
								else 1),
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
			+ Vector3.new(math.cos(angle) * wide, math.sin(angle * 1.0 + 1) * 0.3 * wide, math.sin(angle) * wide)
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
			if offset.Magnitude > LOB_RANGE then
				pointer = body.Position + offset.Unit * LOB_RANGE
			end
			local radius = 4 + 5 * grown -- the lob's crater (Ranged.lobFireball)
			charge.circle.Size = Vector3.new(0.15, radius * 2, radius * 2)
			charge.circle.CFrame = CFrame.new(Space.ground(pointer) + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
		end
	end)
end

-- The comet (the thrown ball in flight) ------------------------------------------------------------------------------

type Comet = {
	ball: Ball,
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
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
			Shapes.play("cone", {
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
		local flight = comet.range / comet.speed
		if age >= flight then
			endComet(index) -- a straight one that ran out (a hit ends it sooner: `landed`); a lob at its crater
			continue
		end
		local position, heading
		local to = comet.to
		if to then
			-- the spike: a short flat arc that dives harder and harder
			local u = age / flight
			local dive = u ^ 1.5
			position = comet.origin:Lerp(to, dive) + UP * (1.6 * 4 * u * (1 - u) * (1 - u))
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
RunService.RenderStepped:Connect(stepComets)

local function launchComet(tools: Tools, fx: any, size: number)
	local direction: Vector3 = fx.direction.Unit
	local comet: Comet = {
		ball = newBall(tools, fx.origin),
		origin = fx.origin,
		direction = direction,
		speed = fx.speed,
		range = fx.range,
		size = size,
		born = os.clock(),
		to = if type(fx.arc) == "number" and typeof(fx.to) == "Vector3" then fx.to else nil,
		nextCone = 0,
		position = fx.origin,
	}
	table.insert(comets, comet)
end

-- The generic bolt ended at `at` (a hit or a wall): the comet flying there goes; returns its size.
local function landed(at: Vector3): number?
	local best, bestGap = nil, 12
	for index, comet in comets do
		local gap = (comet.position - at).Magnitude
		if comet.to == nil and gap < bestGap then
			best, bestGap = index, gap
		end
	end
	if best == nil then
		return nil
	end
	local size = comets[best].size
	endComet(best)
	return size
end

-- The release (fx Choreo) ----------------------------------------------------------------------------------------------

-- Runs `each(age)` every frame until it returns false or `seconds` have passed since t0, then `done`.
local function during(context: Choreo.Context, seconds: number, each: (age: number) -> boolean, done: () -> ())
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local age = context.age()
		if age >= seconds or not each(math.max(age, 0)) then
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
	The throw. 0-SPIN: one accelerating spin (1.25 turns, a pirouette on the left foot); the leash stretches to
	LEASH_REACH and the ball, following the hand, draws a tilted ring of fire round the caster. SPIN: the leash
	snaps, the server's bolt leaves (drawn as the comet by `Bolt` below) and the arm is held out along the aim.
]]
local function throw(context: Choreo.Context, charge: Charge, caster: Model, root: BasePart, aim: Vector3)
	local fx = context.fx
	local full = fx.grown >= 0.98
	local mine = context.mine(caster)
	local centre = root.Position
	local flat = (aim - centre) * FLAT
	local forward = if flat.Magnitude > 0.5 then flat.Unit else (root.CFrame.LookVector * FLAT).Unit
	local ball, leash = charge.ball, charge.leash
	local diameter = charge.diameter
	-- this player's own body stands planted for the spin, turned to the aim (the pirouette is the pose's)
	context.drive(caster, { { t = 0, p = centre, look = forward }, { t = SPIN, p = centre, look = forward } }, SPIN)
	Moves.play(caster, THROW, 0)
	Sfx.play("whoosh_heavy", root, { pitch = 1.35 })
	Sfx.play("fire_whoosh", root, { pitch = 1.2, volume = 0.8 })
	-- the spin's wind lifts a ring of dust off the ground
	local ground = Space.ground(centre)
	Shapes.play("ring", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(3, 0.5, 3),
		to = Vector3.new(LEASH_REACH * 2.6, 0.15, LEASH_REACH * 2.6),
		color = WHITE_HOT,
		life = SPIN + 0.05,
		alpha = { 0.55, 1 },
		spin = 500,
	})
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(ground), DUST, 1.4, 8)
	-- the ring of fire the ball draws: a wide flame ribbon and a white-hot thread in it
	local ribbon = Pool.trail(charge.at, ORANGE, diameter * 1.3, 0.4)
	local thread = Pool.trail(charge.at, WHITE_HOT, diameter * 0.6, 0.3)
	if mine and full then
		-- the caster's camera: a slight orbit round the spin, then a kick back as the ball leaves
		local camera = workspace.CurrentCamera
		local home = camera.CFrame.Position
		local offset = home - centre
		local function orbit(degrees: number, pull: number): Vector3
			return centre + CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(offset) * pull
		end
		local chest = centre + UP
		local fov = camera.FieldOfView
		context.shot({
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
	during(context, SPIN, function(age)
		local hand = Space.hand(caster, false)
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
		if ribbon then
			ribbon.part.Position = at
		end
		if thread then
			thread.part.Position = at
		end
		return true
	end, function()
		-- the leash snaps: sparks along it, and the ball is the server's comet from here
		local hand = Space.hand(caster, false)
		if hand and Quality.extras() then
			Pool.burst(charge.ball.tools.sparks, CFrame.new(hand:Lerp(charge.at, 0.5)), YELLOW, 0.8, 10)
		end
		drop(charge)
		if ribbon then
			Pool.dropTrail(ribbon)
		end
		if thread then
			Pool.dropTrail(thread)
		end
	end)
end

--[[
	The lob. 0-0.09 a deep dip; 0.09-0.24 the hop, both hands and the ball overhead, the ball swelling; hang; HOP:
	the spike (the server's lob leaves, drawn by `Bolt` below), landing in the dip of the spike pose.
]]
local function lob(context: Choreo.Context, charge: Charge, caster: Model, root: BasePart, aim: Vector3)
	local mine = context.mine(caster)
	local centre = root.Position
	local flat = (aim - centre) * FLAT
	local forward = if flat.Magnitude > 0.5 then flat.Unit else (root.CFrame.LookVector * FLAT).Unit
	local ball, leash = charge.ball, charge.leash
	local diameter = charge.diameter
	-- this player's own body really hops (the others see it replicated)
	local land = HOP + 0.2
	context.drive(caster, {
		{ t = 0, p = centre, look = forward },
		{ t = 0.09, p = centre, look = forward },
		{ t = 0.27, p = centre + UP * 3.2, look = forward },
		{ t = HOP, p = centre + UP * 3.6, look = forward },
		{ t = land, p = centre, look = forward },
	}, land)
	Moves.play(caster, LOB, 0)
	Sfx.play("charge_up", root, { pitch = 1.5, volume = 0.7 })
	Sfx.play("whoosh_light", root, { pitch = 0.8 })
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(Space.ground(centre)), DUST, 1.2, 8)
	if mine then
		Feel.zoomKick(-3, HOP) -- the view opens as the ball goes up
	end
	local from = charge.at
	during(context, HOP, function(age)
		local hands = Space.hand(caster, true)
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
		Sfx.play("whoosh_heavy", root, { pitch = 1.1 })
		if mine then
			Feel.shakeAlong(-UP, 0.5)
		end
		drop(charge)
	end)
end

Choreo.register("LeashedSun", function(context)
	local fx = context.fx
	local caster: any = fx.caster
	if typeof(caster) ~= "Instance" or not caster:IsA("Model") or typeof(fx.aim) ~= "Vector3" then
		return
	end
	if type(fx.grown) ~= "number" then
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
		lob(context, charge, caster, root, fx.aim)
	else
		throw(context, charge, caster, root, fx.aim)
	end
end)

-- The signature's handlers (Signatures/Fire wires them in) -------------------------------------------------------

function LeashedSun.build(tools: Tools): Kits.Signature
	return {
		Cast = function(fx)
			if fx.recast ~= true then
				startCharge(tools, fx)
			end
			return true -- the pose and the hand's look are ours
		end,
		-- the charge is over: a release took the ball already (its Choreo message comes first); else it fizzles
		CastEnd = function(fx)
			fizzle(fx.caster)
			return nil
		end,
		Bolt = function(fx, _color, _kit, big)
			if fx.direction.Magnitude == 0 then
				return nil
			end
			local size = if type(fx.size) == "number" then fx.size else SMALL_BALL
			local power = math.clamp(size / FULL_BALL, 0.3, 1)
			local direction: Vector3 = fx.direction.Unit
			local lobbed = type(fx.arc) == "number" and typeof(fx.to) == "Vector3"
			launchComet(tools, fx, size)
			if lobbed then
				-- the spike: a white-hot pop overhead; the comet is drawn here on its own short arc
				Sfx.play("fireball_launch", fx.origin, { pitch = 0.9 })
				Pool.burst(tools.star, CFrame.new(fx.origin), YELLOW, 0.8 + power, 1)
				return true
			end
			-- the crack of the release: a star, and a blast cone with its black twin
			Sfx.play("fireball_launch", fx.origin, { pitch = 1.15 - 0.35 * power })
			Sfx.play("hit_heavy", fx.origin, { pitch = 1.5, volume = 0.6 })
			Pool.burst(tools.star, CFrame.new(fx.origin + direction * 2), YELLOW, (0.6 + power) * big, 1)
			for layer, color in { WHITE_HOT, ORANGE, SOOT } do
				task.delay((layer - 1) * TWIN_LATE * 0.5, function()
					local grow = 0.7 + 0.2 * layer
					Shapes.play("cone", {
						cframe = CFrame.lookAlong(fx.origin + direction * 1.2, -direction),
						from = Vector3.new(0.8, 0.8, 1) * (0.6 + power) * grow,
						to = Vector3.new(2.8, 2.8, 3.6) * (0.6 + power) * grow,
						color = color,
						material = if layer == 3 then Enum.Material.SmoothPlastic else nil,
						life = 0.16,
						alpha = { if layer == 3 then 0.25 else 0.1, 1 },
					})
				end)
			end
			if power > 0.9 and Space.nearMe(fx.origin, 20) then
				Feel.shake(0.4) -- the throw of a full one kicks back
				if Space.nearMe(fx.origin, 6) then
					Feel.shakeAlong(-direction, 0.6)
				end
			end
			return nil -- the generic bolt flies under the comet (trail, flames, smoke: `bolt` below)
		end,
		bolt = {
			trailWidth = 0.35, -- a thin heat streak: the comet carries the look
			orb = tools.smoke,
			impact = function(at, direction, _color, scale)
				local size = landed(at)
				local burst = if size then math.clamp(size / 2, 0.5, 3) else scale
				Sfx.play("fire_explosion_small", at)
				tools.explode(at, burst, direction)
				if Space.nearMe(at, 25) then
					Feel.shake(0.25)
				end
			end,
		},
	}
end

return LeashedSun
