--!strict
--[[
	Char Mantle on screen (Fire.EmberMantle; server Area.Aura). The strongest fire shows no fire.
	- The windup is an implosion (CharMantle.cast, from the Cast tell): arms crossed, head down, every flame and
	  ember streams into the chest while the world dims and the caster's view pushes in; then the fire is gone,
	  the body is a black shape, and nothing sounds for a moment.
	- The release (fx "Choreo", move "CharMantle"): the arms whip open, a white-hot outline ignites round the
	  black body, the ground chars in a ring and steams. For `life` seconds the body smokes, its outline
	  flickers, its feet leave glowing prints and its basic string leaves black slashes with a glowing edge
	  (CharMantle.slash, from the generic Slash handler).
	- The end: the outline sheds as a small nova.
	The body's look is one Highlight (black fill, white outline) and two eye slits, all outside the character,
	so nothing on the avatar changes and it is itself again the moment they go (timer, death or respawn).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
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

local CharMantle = {}

local BLACK = Color3.new(0, 0, 0)
local SOOT = Color3.fromRGB(20, 15, 14)
local WHITE_HOT = Color3.fromRGB(255, 250, 235)
local YELLOW = Color3.fromRGB(255, 205, 70)
local ORANGE = Color3.fromRGB(255, 110, 30)
local DEEP_RED = Color3.fromRGB(150, 18, 8)
local STEAM_WHITE = Color3.fromRGB(235, 235, 240)
local DUSK = Color3.fromRGB(95, 95, 110) -- the dimmed world is multiplied by this
local UP = Vector3.yAxis
local FLAT = Enum.ParticleOrientation.VelocityPerpendicular
local PARALLEL = Enum.ParticleOrientation.VelocityParallel

local IMPLODE = 5 / 7 -- share of the windup the fire streams in; the rest is the silence before the snap
local REACH = 10 -- studs the implosion draws fire from
local RING = 5 -- radius of the charred ring (the server field's radius)
local PUSH_IN = 13 -- degrees the caster's view narrows over the windup
local STRIDE = 2.2 -- studs between two footprints
local SLASH_HANG = 0.4 -- seconds a black slash hangs in the air
local SLASH_TIP = math.rad(50)
local SLASH_RIM = 1.07 -- the glowing edge: how much larger the white-hot sheet is than the black
local LATE = 0.45 -- seconds after the windup without an ignition before the tell gives up (interrupted)

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "Char." .. key
	return props :: any
end

-- an ember streak pulled to the chest (speed set per shot from its distance)
local IN_EMBER = spec("inEmber", {
	texture = T.streak,
	size = { 1.7, 1.2, 0 },
	life = { 0.3, 0.3 },
	speed = { 25, 25 },
	spread = 3,
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.35, 0, -0.45 },
	alpha = { 0, 0, 0.4 },
	orient = PARALLEL,
})
-- a flame tongue torn off the ground and dragged in, thinning as it goes
local IN_FLAME = spec("inFlame", {
	texture = T.flameLoop,
	size = { 2.2, 1.3, 0 },
	life = { 0.3, 0.3 },
	speed = { 20, 20 },
	spread = 4,
	emission = 0.85,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.45 },
	alpha = { 0, 0.1, 0.6 },
	orient = PARALLEL,
	flipbook = false,
})
local STEAM = spec("steam", {
	texture = T.smokeToon,
	size = { 0.8, 2.2, 3 },
	life = { 0.8, 1.2 },
	speed = { 5, 9 },
	spread = 12,
	drag = 1.2,
	rot = { 0, 360 },
	rotSpeed = { -30, 30 },
	emission = 0.15,
	brightness = 2,
	tint = STEAM_WHITE,
	shades = { 0.1, 0, -0.1 },
	alpha = { 0.5, 0.7, 1 },
})
-- the thin black smoke off the body (emission 0: additive black would not show)
local BODY_SMOKE = spec("bodySmoke", {
	texture = T.smokeToon,
	size = { 0.5, 1.1, 1.7 },
	life = { 0.6, 0.9 },
	speed = { 3, 5 },
	spread = 14,
	rot = { 0, 360 },
	rotSpeed = { -50, 50 },
	emission = 0,
	brightness = 1,
	tint = SOOT,
	shades = { 0.1, 0, -0.1 },
	alpha = { 0.3, 0.5, 1 },
	zOffset = -0.5,
})
local CINDER = spec("cinder", {
	texture = T.dot,
	size = { 0.17, 0.12, 0 },
	life = { 0.6, 1 },
	speed = { 2, 5 },
	spread = 35,
	accel = Vector3.new(0, 4, 0),
	emission = 1,
	brightness = 8,
	tint = WHITE_HOT,
	shades = { 0, 0, -0.35 },
})
-- the corona: white-hot wisps that lick off the silhouette's edge (drawn only where they leave the black body)
local RIM = spec("rim", {
	texture = T.streak,
	size = { 0.75, 0.5, 0 },
	life = { 0.2, 0.34 },
	speed = { 4, 7 },
	spread = 10,
	orient = PARALLEL,
	emission = 1,
	brightness = 9,
	tint = WHITE_HOT,
	shades = { 0, 0, -0.2 },
	alpha = { 0, 0.2, 1 },
})
-- footprints: flat on the ground, a glow that cools over a charred print
local PRINT_GLOW = spec("printGlow", {
	texture = T.dot,
	size = { 1.5, 1.4, 1 },
	life = { 1.2, 1.2 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = FLAT,
	emission = 1,
	brightness = 5,
	tint = ORANGE,
	shades = { 0.85, 0, -0.5 },
	alpha = { 0, 0.3, 1 },
})
local PRINT_CHAR = spec("printChar", {
	texture = T.scorch,
	size = { 1.7, 1.7 },
	life = { 2.2, 2.2 },
	speed = { 0.01, 0.01 },
	spread = 0,
	rot = { 0, 360 },
	orient = FLAT,
	emission = 0,
	brightness = 1,
	tint = BLACK,
	shades = { 0 },
	alpha = { 0.2, 0.3, 1 },
	zOffset = -0.2,
})

-- Poses (Moves: hands from the shoulders {right, up, back}) ---------------------------------------------------------

local P_OPEN_LOW: Moves.Pose = {
	drop = 0.2,
	rHand = { 0.9, -1.4, -0.2 },
	lHand = { -0.9, -1.4, -0.2 },
}
-- arms crossed over the chest, head down, knees bent: holding the fire in
local P_CROSS: Moves.Pose = {
	drop = 0.45,
	root = { -4, 0, 0 },
	waist = { -14, 0, 0 },
	neck = { -28, 0, 0 },
	rHand = { -1.5, 0.05, -0.7 },
	lHand = { 1.5, -0.2, -0.85 },
	rElbow = { 0.5, -1, -0.3 },
	lElbow = { -0.5, -1, -0.3 },
	lFoot = { -0.25, 0, 0 },
	rFoot = { 0.25, 0, 0 },
}
local P_CROSS_DEEP: Moves.Pose = {
	drop = 0.7,
	root = { -8, 0, 0 },
	waist = { -22, 0, 0 },
	neck = { -38, 0, 0 },
	rHand = { -1.6, 0, -0.6 },
	lHand = { 1.6, -0.25, -0.75 },
	rElbow = { 0.5, -1, -0.3 },
	lElbow = { -0.5, -1, -0.3 },
	lFoot = { -0.3, 0, 0 },
	rFoot = { 0.3, 0, 0 },
}
-- the snap: arms thrown wide and back, chest out, head up
local P_OPEN: Moves.Pose = {
	drop = 0.12,
	root = { 6, 0, 0 },
	waist = { 20, 0, 0 },
	neck = { 14, 0, 0 },
	rHand = { 1.7, -0.9, 0.7 },
	lHand = { -1.7, -0.9, 0.7 },
	lFoot = { -0.3, 0, 0.15 },
	rFoot = { 0.3, 0, -0.15 },
}
-- lit: upright, hands loose and a little out, chin down
local P_MENACE: Moves.Pose = {
	drop = 0.1,
	waist = { 4, 0, 0 },
	neck = { -16, 0, 0 },
	rHand = { 0.8, -1.55, 0.1 },
	lHand = { -0.8, -1.55, 0.1 },
	lFoot = { -0.3, 0, 0 },
	rFoot = { 0.3, 0, 0 },
}
local P_EXHALE: Moves.Pose = {
	waist = { -10, 0, 0 },
	neck = { -20, 0, 0 },
	rHand = { 0.5, -1.7, -0.1 },
	lHand = { -0.5, -1.7, -0.1 },
}

-- the windup: cross and sink through the implosion, held until the ignition takes over (or the tell gives up)
local GATHER: Moves.Move = {
	keys = {
		{ w = 0, pose = P_OPEN_LOW },
		{ w = 0.22, pose = P_CROSS, ease = "whip" },
		{ w = 1, pose = P_CROSS_DEEP, ease = "linear" },
		{ s = LATE, pose = P_CROSS_DEEP, ease = "hold" },
	},
}
local IGNITE: Moves.Move = {
	keys = {
		{ s = 0, pose = P_CROSS_DEEP },
		{ s = 0.07, pose = P_OPEN, ease = "whip" },
		{ s = 0.3, pose = P_OPEN, ease = "linear" }, -- the held pose
		{ s = 0.6, pose = P_MENACE, ease = "inOut" },
	},
}
local EXHALE: Moves.Move = {
	keys = {
		{ s = 0, pose = P_MENACE },
		{ s = 0.12, pose = P_EXHALE, ease = "out" },
		{ s = 0.4, pose = P_EXHALE, ease = "linear" },
	},
	legs = 0,
}

-- State -------------------------------------------------------------------------------------------------------------

local lit: { [Model]: (nova: boolean) -> () } = {} -- bodies under the mantle on this client, with how to end it
local gathering: { [Model]: () -> () } = {} -- implosions waiting for their ignition, with how to clear them

local function partOf(model: Model, name: string): BasePart?
	local found = model:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function chestOf(caster: Model, root: BasePart): Vector3
	local torso = partOf(caster, "UpperTorso")
	return if torso then torso.Position else root.Position + UP * 0.6
end

-- The black body: one Highlight outside the character. `outline` 1 = no outline yet (the silent beat).
local function darken(caster: Model, outline: number): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "CharMantle"
	highlight.FillColor = BLACK
	highlight.FillTransparency = 0
	highlight.OutlineColor = WHITE_HOT
	highlight.OutlineTransparency = outline
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = caster
	highlight.Parent = Pool.folder()
	return highlight
end

-- Two white-hot eye slits in front of the face. They live outside the character (the Highlight would paint
-- them black) and ride the head on a weld.
local function eyesOn(caster: Model): { Part }
	local eyes: { Part } = {}
	local head = partOf(caster, "Head")
	if head == nil then
		return eyes
	end
	local size = head.Size
	for _, side in { -1, 1 } do
		local eye = Pool.part("CharEye")
		eye.Anchored = false
		eye.Massless = true
		eye.Transparency = 0
		eye.Material = Enum.Material.Neon
		eye.Color = WHITE_HOT
		eye.Size = Vector3.new(size.X * 0.24, size.Y * 0.075, 0.05)
		eye.CFrame = head.CFrame
			* CFrame.new(side * size.X * 0.2, size.Y * 0.06, -size.Z / 2 - 0.08)
			* CFrame.Angles(0, 0, side * math.rad(16)) -- slanted down to the nose
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = head, eye
		weld.Parent = eye
		table.insert(eyes, eye)
	end
	return eyes
end

-- The world dims for those near the caster while the fire is drawn in, and comes back at the snap.
local dim: ColorCorrectionEffect? = nil
local function dimWorld(to: number, seconds: number)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	local effect = if dim and dim.Parent == camera then dim else Instance.new("ColorCorrectionEffect")
	effect.Name = "CharDim"
	effect.Parent = camera
	dim = effect
	TweenService:Create(effect, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TintColor = Color3.new(1, 1, 1):Lerp(DUSK, to),
		Saturation = -0.35 * to,
	}):Play()
end

-- The implosion (the windup tell) ----------------------------------------------------------------------------------

-- One particle of `unit` born at `from`, flying to `to` in about 0.3 s.
local function draw(unit: Pool.Unit, from: Vector3, to: Vector3)
	local way = to - from
	unit.attachment.WorldCFrame = Space.facing(from, way.Unit)
	unit.emitter.Speed = NumberRange.new(way.Magnitude / 0.3, way.Magnitude / 0.26)
	unit.scale = -1 -- not the spec's speed any more: repaint at the next use (as Pool.shoot does)
	unit.emitter:Emit(1)
end

-- One pull of fire into the chest: an ember streak per emitter from all round, a flame tongue per emitter torn
-- off the ground (an emitter moved twice in one frame still emits from one place, so each sends one a frame).
local function pull(embers: { Pool.Unit }, flames: { Pool.Unit }, chest: Vector3, ground: Vector3)
	for _, unit in embers do
		local turn = math.random() * math.pi * 2
		local rise = math.random() * 0.9 - 0.15
		local reach = REACH * (0.7 + math.random() * 0.5)
		draw(unit, chest + Vector3.new(math.cos(turn), rise, math.sin(turn)).Unit * reach, chest)
	end
	for _, unit in flames do
		local turn = math.random() * math.pi * 2
		local reach = REACH * (0.35 + math.random() * 0.4)
		draw(unit, ground + Vector3.new(math.cos(turn), 0, math.sin(turn)) * reach, chest)
	end
end

--[[
	The Cast tell: the implosion, the silence and the black body. It draws the whole windup itself (pose, view,
	perfect-press cue); the ignition comes with the server's release. Without one (interrupted) it clears.
]]
function CharMantle.cast(fx: any)
	local caster = fx.caster
	if typeof(caster) ~= "Instance" or not caster:IsA("Model") then
		return
	end
	local root = partOf(caster, "HumanoidRootPart")
	if root == nil then
		return
	end
	local body: BasePart = root
	local windup = math.clamp(fx.windup, 0.15, 2)
	local implode = windup * IMPLODE
	local mine = caster == Players.LocalPlayer.Character
	local near = Space.nearMe(body.Position, 40)
	local earlier = gathering[caster]
	if earlier then
		earlier()
	end

	-- beat 1 (0 s): arms cross, head drops; the fire starts to stream in; the view pushes in; the world dims
	Moves.play(caster, GATHER, windup)
	local roar = Sfx.loop("flame_loop", body, { volume = 1.3, pitch = 1.4 })
	Sfx.play("fire_whoosh", body.Position, { pitch = 0.6, volume = 0.8 })
	if mine then
		Feel.charge(-PUSH_IN, windup) -- a slow push in, snapped back at the release
		if type(fx.perfectAt) == "number" then
			-- the perfect-press cue (the generic Cast handler is skipped): a glint closing on the chest
			task.delay(math.clamp(fx.perfectAt, 0, windup), function()
				local camera = workspace.CurrentCamera
				if camera and body.Parent then
					Shapes.play("halo", {
						cframe = Space.facing(chestOf(caster, body), camera.CFrame.LookVector),
						from = Vector3.new(5, 0.1, 5),
						to = Vector3.new(0.5, 0.1, 0.5),
						color = WHITE_HOT,
						life = 0.12,
						alpha = { 0.2, 0 },
					})
					Sfx.ui("charge_up", { volume = 0.5, pitch = 2 })
				end
			end)
		end
	end
	if near then
		dimWorld(1, implode)
	end
	-- rings of heat close on the feet, hotter each time
	local ground = Space.ground(body.Position)
	for index, color in { ORANGE, YELLOW, WHITE_HOT } do
		task.delay((index - 1) * implode * 0.3, function()
			Shapes.play("ring", {
				cframe = CFrame.new(Space.ground(body.Position)),
				base = true,
				from = Vector3.new(REACH * 2, 0.35, REACH * 2),
				to = Vector3.new(1, 0.1, 1),
				color = color,
				life = implode * 0.4,
				alpha = { 0.55, 0.15, 0 },
				ease = 1.2,
			})
		end)
	end
	-- the heat gathers to a white point in the chest
	Shapes.play("ball", {
		cframe = CFrame.new(chestOf(caster, body)),
		from = Vector3.one * 0.2,
		to = Vector3.one * 1.5,
		color = WHITE_HOT,
		life = implode,
		alpha = { 0.4, 0, 0 },
		ease = 1,
	})
	local started = os.clock()
	local embers: { Pool.Unit }, flames: { Pool.Unit } = {}, {}
	for index = 1, Quality.count(6) + Quality.count(3) do
		local ember = index <= Quality.count(6)
		local unit = Pool.acquire(if ember then IN_EMBER else IN_FLAME, if ember then YELLOW else ORANGE, 1.1)
		if unit then
			table.insert(if ember then embers else flames, unit)
		end
	end
	local function drained()
		for _, list in { embers, flames } do
			for _, unit in list do
				Pool.finish(unit)
			end
			table.clear(list)
		end
	end
	local stream: RBXScriptConnection
	stream = RunService.Heartbeat:Connect(function()
		local age = os.clock() - started
		if age >= implode * 0.85 or body.Parent == nil then
			stream:Disconnect()
			drained()
			return
		end
		pull(embers, flames, chestOf(caster, body), ground)
	end)

	local highlight: Highlight? = nil
	local cleared = false
	local function clear()
		if cleared then
			return
		end
		cleared = true
		stream:Disconnect()
		drained()
		roar:stop(0.05)
		if highlight then
			highlight:Destroy()
		end
		if near then
			dimWorld(0, 0.15)
		end
		if gathering[caster] == clear then
			gathering[caster] = nil
		end
	end
	gathering[caster] = clear
	-- beat 2 (0.5 s): the fire is gone. The point winks out, the body is a black shape, and nothing sounds
	task.delay(implode, function()
		if cleared or body.Parent == nil then
			return
		end
		roar:stop(0.03)
		highlight = darken(caster, 1)
		Shapes.play("ball", {
			cframe = CFrame.new(chestOf(caster, body)),
			from = Vector3.one * 1.5,
			to = Vector3.one * 0.05,
			color = WHITE_HOT,
			life = 0.07,
			alpha = { 0, 0 },
			ease = 1,
		})
	end)
	-- no ignition came (interrupted, or cancelled by a dodge): let go of the pose and the dark
	task.delay(windup + LATE, function()
		if not cleared then
			Moves.stop(caster)
			clear()
		end
	end)
end

-- The ignition, the mantle and its end (fx "Choreo") ---------------------------------------------------------------

-- The outline leaves the body as a small nova: a white shell and ring, black smoke, a breath and a pop.
local function shed(caster: Model, root: BasePart, highlight: Highlight)
	local at = root.Position
	TweenService:Create(highlight, TweenInfo.new(0.16), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	task.delay(0.2, highlight.Destroy, highlight)
	Moves.play(caster, EXHALE, 0)
	Sfx.play("fire_whoosh", at, { pitch = 0.7, volume = 0.5 })
	task.delay(0.05, Sfx.play, "hit_light", at, { pitch = 0.6 })
	-- the outline, shed: a thin white shell blown off the body, its ring along the ground, a black twin late
	Shapes.play("ball", {
		cframe = CFrame.new(at),
		from = Vector3.new(4, 6, 4),
		to = Vector3.new(11, 10, 11),
		color = WHITE_HOT,
		life = 0.22,
		alpha = { 0.35, 1 },
		material = Enum.Material.ForceField,
	})
	local ground = CFrame.new(Space.ground(at))
	Shapes.play("ring", {
		cframe = ground,
		base = true,
		from = Vector3.new(2, 0.5, 2),
		to = Vector3.new(11, 0.15, 11),
		color = WHITE_HOT,
		life = 0.25,
		alpha = { 0, 1 },
	})
	task.delay(2 / 30, function()
		Shapes.play("ring", {
			cframe = ground,
			base = true,
			from = Vector3.new(2.2, 0.6, 2.2),
			to = Vector3.new(12, 0.2, 12),
			color = BLACK,
			life = 0.3,
			alpha = { 0.1, 1 },
			material = Enum.Material.Neon,
		})
	end)
	Pool.burst(BODY_SMOKE, CFrame.new(at), SOOT, 2.4, Quality.count(8))
	Pool.burst(CINDER, CFrame.new(at), WHITE_HOT, 1.4, Quality.count(14))
	if Space.nearMe(at, 14) then
		Feel.shake(0.3)
	end
end

Choreo.register("CharMantle", function(context)
	local fx = context.fx
	local caster = fx.caster
	if typeof(caster) ~= "Instance" or not caster:IsA("Model") then
		return
	end
	local root = partOf(caster, "HumanoidRootPart")
	local humanoid = caster:FindFirstChildOfClass("Humanoid")
	local life = if type(fx.life) == "number" then math.clamp(fx.life, 0.5, 10) else 4
	if root == nil or humanoid == nil or humanoid.Health <= 0 or context.age() >= life then
		return
	end
	local body: BasePart, person: Humanoid = root, humanoid
	local relit = lit[caster]
	if relit then
		relit(false) -- cast again while lit: the old mantle goes without its nova
	end
	local tell = gathering[caster]
	if tell then
		tell()
	end
	local mine = context.mine(caster)
	local at = body.Position
	local ground = Space.ground(at)

	-- beat 3 (0.7 s): the arms whip open and the white-hot outline ignites round the black body
	Moves.play(caster, IGNITE, 0)
	local highlight = darken(caster, 0)
	local eyes = eyesOn(caster)
	if mine then
		dimWorld(0.25, 0.3) -- the fire eats the light: the caster's own world stays a little dark
	end
	Sfx.play("hit_crit_sting", at, { pitch = 1.2 }) -- one sharp crack out of the silence
	Sfx.play("ground_crack", at, { pitch = 1.5 })
	Sfx.play("bass_boom", at, { volume = 0.6 })
	if Space.nearMe(at, 25) then
		Feel.impactFrame(true, { caster })
	end
	if mine then
		Feel.zoomKick(9, 0.45) -- the kick; the view comes back by itself
		Feel.shakeAlong(UP, 0.6)
		Feel.vignette(BLACK, 1, 0.7)
	elseif Space.nearMe(at, 10) then
		Feel.vignette(ORANGE, 0.8, 0.5) -- the heat reaches anyone this close
		Feel.shake(0.5)
	end
	Pool.flash(at, WHITE_HOT, 24)
	-- a white line through the body, top to bottom, for two frames
	Shapes.play("column", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(0.5, 60, 0.5),
		to = Vector3.new(0.05, 60, 0.05),
		color = WHITE_HOT,
		life = 0.14,
		alpha = { 0, 0.3, 1 },
	})
	-- the ground ring chars: a white-hot ring races out, its black twin two frames late; cracks glow and cool
	Shapes.play("ring", {
		cframe = CFrame.new(ground),
		base = true,
		from = Vector3.new(1.5, 0.6, 1.5),
		to = Vector3.new(RING * 2.5, 0.12, RING * 2.5),
		color = WHITE_HOT,
		life = 0.25,
		alpha = { 0, 0.1, 1 },
	})
	task.delay(2 / 30, function()
		Shapes.play("ring", {
			cframe = CFrame.new(ground),
			base = true,
			from = Vector3.new(1.7, 0.7, 1.7),
			to = Vector3.new(RING * 2.75, 0.18, RING * 2.75),
			color = BLACK,
			life = 0.4,
			alpha = { 0, 0.2, 1 },
			material = Enum.Material.Neon,
		})
	end)
	local floor = Space.floor(at)
	if floor then
		Debris.mark(floor, T.scorch, RING * 2.6, life + 2, nil, 0.3)
		Debris.mark(floor, T.crack, RING * 2.2, 1.4, WHITE_HOT, 0)
	end
	-- steam off the charred ring
	for index = 1, Quality.count(10) do
		local turn = index / Quality.count(10) * math.pi * 2
		local spot = ground + Vector3.new(math.cos(turn), 0, math.sin(turn)) * RING * 0.85
		task.delay(0.05 + math.random() * 0.15, Pool.burst, STEAM, CFrame.new(spot), STEAM_WHITE, 1, 2)
	end
	Pool.burst(CINDER, CFrame.new(at), WHITE_HOT, 1.6, Quality.count(16))

	-- the mantle: thin smoke and cinders off the body, a flickering outline, glowing footprints, a low hiss
	local smoke = Pool.stream(BODY_SMOKE, CFrame.new(at), SOOT, 1, 10)
	local cinders = Pool.stream(CINDER, CFrame.new(at), WHITE_HOT, 1, 5)
	local rim = Pool.acquire(RIM, WHITE_HOT, 1)
	local limbs: { BasePart } = {}
	for _, child in caster:GetChildren() do
		if child:IsA("BasePart") and child ~= body then
			table.insert(limbs, child)
		end
	end
	local glow = Pool.acquire(PRINT_GLOW, ORANGE, 1)
	local char = Pool.acquire(PRINT_CHAR, BLACK, 1)
	local hiss = Sfx.loop("fuse_hiss", body, { volume = 0.3, pitch = 0.5 })
	local lastPrint = at
	local foot = 1
	local connections: { RBXScriptConnection } = {}
	local ended = false
	local function stop(nova: boolean)
		if ended then
			return
		end
		ended = true
		if lit[caster] then
			lit[caster] = nil
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		hiss:stop(0.15)
		if mine then
			dimWorld(0, 0.3)
		end
		if smoke then
			Pool.finish(smoke)
		end
		if cinders then
			Pool.finish(cinders)
		end
		if glow then
			Pool.finish(glow)
		end
		if rim then
			Pool.finish(rim)
		end
		if char then
			Pool.finish(char)
		end
		for _, eye in eyes do
			eye:Destroy()
		end
		-- the end: the outline sheds as a small nova (not for a body that died or left)
		if nova and body.Parent and highlight.Parent then
			shed(caster, body, highlight)
		else
			highlight:Destroy()
		end
	end
	lit[caster] = stop
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function()
			local chest = CFrame.new(chestOf(caster, body))
			if smoke then
				smoke.attachment.WorldCFrame = chest
			end
			if cinders then
				cinders.attachment.WorldCFrame = chest
			end
			if rim and #limbs > 0 then
				-- one wisp a frame from a random spot on a random limb's surface
				local limb = limbs[math.random(#limbs)]
				local half = limb.Size / 2
				local spot = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1)
				local side = if math.random() < 0.5 then -1 else 1
				spot = if math.random() < 0.5
					then Vector3.new(side, spot.Y, spot.Z)
					else Vector3.new(spot.X, spot.Y, side)
				rim.attachment.WorldCFrame = CFrame.new(limb.CFrame * (spot * half))
				rim.emitter:Emit(Quality.count(2))
			end
			-- white-hot is never steady: the outline flickers
			highlight.OutlineTransparency = 0.14 + 0.14 * math.noise(os.clock() * 11, 0.5)
			local here = body.Position
			if person.FloorMaterial ~= Enum.Material.Air and (here - lastPrint).Magnitude >= STRIDE then
				lastPrint = here
				foot = -foot
				local print = CFrame.new(Space.ground(here + body.CFrame.RightVector * 0.55 * foot))
				if char then
					char.attachment.WorldCFrame = print
					char.emitter:Emit(1)
				end
				if glow then
					glow.attachment.WorldCFrame = print + UP * 0.03
					glow.emitter:Emit(1)
				end
			end
		end)
	)
	-- the body is itself again at once if it dies or leaves (a respawn is a new model, never touched)
	table.insert(
		connections,
		person.Died:Connect(function()
			stop(false)
		end)
	)
	table.insert(
		connections,
		caster.AncestryChanged:Connect(function()
			if not caster:IsDescendantOf(workspace) then
				stop(false)
			end
		end)
	)
	context.at(life, function()
		stop(person.Health > 0)
	end)
end)

-- The lit string --------------------------------------------------------------------------------------------------

local ROLLS = { -42, 42, -14 } -- degrees each hit of the string is rolled off level; the finisher comes down

--[[
	A basic-attack slash by a caster under the mantle: a black crescent with a white-hot edge that hangs in the
	air, a deep red twin two frames late, cinders and a hiss. True if it drew the slash (the caster is lit here).
]]
function CharMantle.slash(fx: any, direction: Vector3, range: number, finisher: boolean): boolean
	local caster = fx.caster
	if typeof(caster) ~= "Instance" or not caster:IsA("Model") or lit[caster] == nil then
		return false
	end
	local step = if type(fx.step) == "number" then fx.step else 1
	local roll = math.rad(if finisher then 80 else ROLLS[step] or 0)
	local wide = range * (if finisher then 2.5 else 1.8)
	local origin: Vector3 = fx.origin
	local at = origin + direction * range * 0.5 + UP * 0.5
	-- rolled per hit, then tipped up: a swing plane through the aim would be edge-on to the camera behind
	local blade = CFrame.lookAlong(at, direction) * CFrame.Angles(0, 0, roll) * CFrame.Angles(SLASH_TIP, 0, 0)
	Sfx.play("fuse_hiss", at, { volume = 0.6, pitch = 1.6, duration = 0.3 })
	-- the crescent is a thin sheet: two black sheets sandwich a slightly larger white-hot one, so from either
	-- side the blade is black and only the white's rim shows; the rim cools to deep red while the black hangs
	local small, full = Vector3.new(wide * 0.5, 0.1, wide * 0.2), Vector3.new(wide, 0.1, wide * 0.37)
	Shapes.play("crescent", {
		cframe = blade,
		from = small * SLASH_RIM,
		to = full * SLASH_RIM,
		color = WHITE_HOT,
		life = SLASH_HANG,
		alpha = { 0, 0, 0.3, 1 },
		ease = 9,
	})
	for _, side in { -0.07, 0.07 } do
		Shapes.play("crescent", {
			cframe = blade * CFrame.new(0, side, 0),
			from = small,
			to = full,
			color = BLACK,
			life = SLASH_HANG,
			alpha = { 0, 0, 0, 1 },
			ease = 9,
			material = Enum.Material.Neon, -- unlit: plastic would pick up the sky as a grey sheen
		})
	end
	task.delay(SLASH_HANG * 0.5, function()
		Shapes.play("crescent", {
			cframe = blade,
			from = full * SLASH_RIM,
			to = full * SLASH_RIM,
			color = DEEP_RED,
			life = SLASH_HANG * 0.5,
			alpha = { 0.3, 0, 1 },
		})
	end)
	Pool.burst(CINDER, CFrame.new(at), WHITE_HOT, 1.2, Quality.count(if finisher then 12 else 6))
	Pool.burst(BODY_SMOKE, CFrame.new(at), SOOT, 1.3, 2)
	if finisher then
		Pool.flash(at, WHITE_HOT, 14)
		if caster == Players.LocalPlayer.Character then
			Feel.shake(0.35)
		end
	end
	return true
end

-- The field under the caster: no flames, only cinders and thin smoke off the charred ring.
function CharMantle.layers(): { Kits.Layer }
	return {
		{ spec = CINDER, rate = 7, scale = 1.1, at = "rim" },
		{ spec = BODY_SMOKE, rate = 4, scale = 1.2, at = "rim" },
	}
end

return CharMantle
