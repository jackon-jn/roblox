--!strict
-- The interactive layer of combat on screen: the chase after a launch (fly up, grab, hoist, throw down), the
-- perfect-press cue and its flash, the dodge that cancels a cast, the basic string's wall slam, Sky Strike's launch
-- and aim from the sky, summons acting, and the chase prompt over a launched enemy. Fx kinds Chase, Throw, Slam,
-- Perfect, Cancel, WallSlam, SkyAim, SummonStrike, SummonCommand (from Combat.Fx) and the Combat.Chase cue.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Choreo = require(script.Parent.Choreo)
local Debris = require(script.Parent.Debris)
local EntityFx = require(script.Parent.EntityFx)
local Feel = require(script.Parent.Feel)
local Kits = require(script.Parent.Kits)
local MoveBook = require(script.Parent.MoveBook)
local Moves = require(script.Parent.Moves)
local Net = require(ReplicatedStorage.Shared.Net)
local Pool = require(script.Parent.Pool)
local Quality = require(script.Parent.Quality)
local Sfx = require(script.Parent.Sfx)
local Shapes = require(script.Parent.Shapes)
local Sky = require(script.Parent.Sky)
local SkyAim = require(script.Parent.SkyAim)
local Space = require(script.Parent.Space)
local T = require(script.Parent.Textures)

local Interact = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local UP = Vector3.yAxis
local SLAM_RADIUS = 9

local function mine(model: any): boolean
	return model ~= nil and model == Players.LocalPlayer.Character
end

local function rootOf(model: any): BasePart?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local handlers: { [string]: (fx: any, color: Color3) -> () } = {}
local hidePrompt: () -> () = function() end
local silhouette: (models: { any }, seconds: number) -> ()
local chaseCue: { target: Model, expires: number }? = nil -- the launched body this player may chase now

-- The chase: the chaser streaks up at the launched target (for `flight` seconds), grabs it with a flash and a
-- freeze of both bodies, and hoists it over their head; the Throw follows.
function handlers.Chase(fx, color)
	local caster, target = fx.caster, fx.target
	local root, targetRoot = rootOf(caster), rootOf(target)
	if root == nil then
		return
	end
	local flight = if type(fx.flight) == "number" then math.clamp(fx.flight, 0.1, 0.6) else 0.18
	Moves.play(caster, MoveBook.chase, flight)
	Sfx.play("whoosh_heavy", root.Position)
	local toward = if targetRoot then (targetRoot.Position - root.Position) else UP
	local unit = if toward.Magnitude > 0.1 then toward.Unit else UP
	Pool.burst(Kits.shared.lines, Space.facing(root.Position + unit * 2, -unit), color, 1.3, 9)
	Pool.burst(Kits.shared.ring, CFrame.new(Space.ground(root.Position)), color, 4, 1)
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(Space.ground(root.Position)), WHITE, 1, 5)
	Shapes.play("ring", {
		cframe = CFrame.lookAlong(root.Position, unit) * CFrame.Angles(math.pi / 2, 0, 0),
		from = Vector3.new(3, 0.6, 3),
		to = Vector3.new(9, 0.1, 9),
		color = color,
		life = 0.25,
		alpha = { 0, 1 },
	})
	local streak = Pool.stream(Kits.shared.ghost, CFrame.new(root.Position), WHITE, 1, 30)
	task.delay(flight, function()
		if streak then
			Pool.finish(streak)
		end
		if targetRoot then
			-- the grab at the top: a flash on the victim and a short freeze of both bodies
			Pool.burst(Kits.shared.impact, CFrame.new(targetRoot.Position), WHITE, 2.2, 2)
			Pool.burst(Kits.shared.ring, CFrame.new(targetRoot.Position), color, 5, 1)
			Feel.hitstop({ caster, target }, 0.1)
			Sfx.play("hit_heavy", targetRoot.Position)
			Moves.play(target, MoveBook.reactions.launch, 0)
		end
	end)
	if streak then
		task.spawn(function()
			local ends = os.clock() + flight
			while os.clock() < ends and root.Parent do
				streak.attachment.WorldPosition = root.Position
				task.wait()
			end
		end)
	end
	if mine(caster) then
		hidePrompt()
		chaseCue = nil
		Feel.speedLines(flight + 0.25, 0.9, color)
		task.delay(flight, Feel.zoomKick, 8, 0.35) -- the grab punches in
	end
	-- a second sun hangs where the body was launched: the fight up there plays in silhouette against it, and the
	-- caster's camera looks up at the two black bodies on the white disc (part of the move)
	local sun = if targetRoot then Sky.sunNear(targetRoot.Position, 40) else nil
	if sun and targetRoot then
		sun.used = true
		task.delay(flight * 0.6, silhouette, { caster, target }, flight * 0.4 + 0.6)
		if mine(caster) then
			local fromSun = (sun.at - targetRoot.Position) * Vector3.new(1, 0, 1)
			local away = if fromSun.Magnitude > 0.5 then -fromSun.Unit else Vector3.xAxis
			local low = targetRoot.Position - UP * 22 + away * 16
			local t0 = workspace:GetServerTimeNow()
			-- from far below and off to the side: both bodies small and black on the disc, never filling the screen
			local side = away:Cross(UP)
			Choreo.shot({
				{ t = 0, eye = root.Position + side * 14 + away * 6 + UP * 1, focus = targetRoot.Position, fov = 72 },
				{ t = flight, eye = low + side * 6, focus = sun.at:Lerp(targetRoot.Position, 0.5), fov = 64 },
				{ t = flight + 0.6, eye = low + UP * 2, focus = sun.at:Lerp(targetRoot.Position, 0.4), fov = 60 },
			}, t0, flight + 0.7)
		end
	end
end

-- Bodies drawn as black silhouettes with a hot rim (fighting against a second sun), for `seconds`.
function silhouette(models: { any }, seconds: number)
	for _, model in models do
		if typeof(model) == "Instance" and model:IsA("Model") then
			local shade = Instance.new("Highlight")
			shade.FillColor = Color3.new(0, 0, 0)
			shade.FillTransparency = 0
			shade.OutlineColor = Color3.fromRGB(255, 200, 120)
			shade.OutlineTransparency = 0.2
			shade.DepthMode = Enum.HighlightDepthMode.Occluded
			shade.Adornee = model
			shade.Parent = Pool.folder()
			task.delay(seconds, shade.Destroy, shade)
		end
	end
end

-- The throw: the body is hurled down out of the chaser's hands, trailing speed lines, spinning.
function handlers.Throw(fx, color)
	local targetRoot = rootOf(fx.target)
	if targetRoot == nil then
		return
	end
	Sfx.play("whoosh_heavy", targetRoot.Position, { pitch = 0.8 })
	Pool.burst(Kits.shared.impact, CFrame.new(targetRoot.Position), color, 1.6, 1)
	if mine(fx.caster) or mine(fx.target) or Space.nearMe(targetRoot.Position, 30) then
		Feel.shakeAlong(Vector3.new(0, -1, 0), 1.2) -- the throw slams the view down with it
		Feel.tilt(if math.random() < 0.5 then -6 else 6, 0.45)
	end
	Moves.play(fx.target, MoveBook.reactions.launch, 0)
	-- after a second sun: the sun collapses into the thrower's fist and the body falls as a comet
	local sun = Sky.sunNear(targetRoot.Position, 45)
	local casterRoot = rootOf(fx.caster)
	if sun and sun.used and casterRoot then
		sun.ends = os.clock() + 0.2
		for _, part in sun.parts do
			part.Transparency = 1
		end
		Shapes.play("ball", {
			cframe = CFrame.new(sun.at:Lerp(casterRoot.Position, 0.7)),
			from = Vector3.one * 9,
			to = Vector3.one * 1,
			color = Color3.fromRGB(255, 248, 215),
			life = 0.18,
			alpha = { 0, 1 },
		})
		Pool.flash(casterRoot.Position, Color3.fromRGB(255, 200, 120), 30)
		local flames = Pool.stream(Kits.byDomain.Fire.core, CFrame.new(targetRoot.Position), color, 2.2, 60)
		local soot =
			Pool.stream(Kits.byDomain.Basic.haze, CFrame.new(targetRoot.Position), Color3.new(0.1, 0.08, 0.07), 1.6, 25)
		local cometEnds = os.clock() + 0.9
		local comet: RBXScriptConnection
		comet = RunService.Heartbeat:Connect(function()
			local done = os.clock() > cometEnds or targetRoot.Parent == nil
			for _, unit in { flames, soot } do
				if unit then
					if done then
						Pool.finish(unit)
					else
						unit.attachment.WorldPosition = targetRoot.Position
					end
				end
			end
			if done then
				comet:Disconnect()
			end
		end)
	end
	local lines = Pool.stream(Kits.shared.lines, Space.facing(targetRoot.Position, UP), color, 1.4, 40)
	local ghost = Pool.stream(Kits.shared.ghost, CFrame.new(targetRoot.Position), WHITE, 1.2, 30)
	local ends = os.clock() + 0.8
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local done = os.clock() > ends or targetRoot.Parent == nil or targetRoot.AssemblyLinearVelocity.Y > -5
		for _, unit in { lines, ghost } do
			if unit then
				if done then
					Pool.finish(unit)
				else
					unit.attachment.WorldPosition = targetRoot.Position
				end
			end
		end
		if done then
			connection:Disconnect()
		end
	end)
end

-- Where the local player's pointer meets the ground (mouse, or the screen centre on touch).
local pointerParams = RaycastParams.new()
pointerParams.FilterType = Enum.RaycastFilterType.Exclude
local function pointerGround(): Vector3?
	local camera = workspace.CurrentCamera
	local screen = if UserInputService.MouseEnabled
		then UserInputService:GetMouseLocation()
		else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	pointerParams.FilterDescendantsInstances = { Players.LocalPlayer.Character :: Instance, camera, Pool.folder() }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, pointerParams)
	return if hit then hit.Position else nil
end

-- Cinder Rain on the caster's own screen: a ring under the pointer shows where they are steering the storm, and
-- the pointer is streamed to the server (Combat.Aim) for as long as it rains.
function handlers.Rain(fx, color)
	local caster = fx.caster
	local root = rootOf(caster)
	if root == nil or not mine(caster) then
		return
	end
	local seconds = if type(fx.seconds) == "number" then math.clamp(fx.seconds, 0.5, 8) else 5
	local radius = if type(fx.radius) == "number" then fx.radius else 6
	local reach = if type(fx.reach) == "number" then fx.reach else 35
	-- a thin reticle where the pointer is; the storm's own brand on the ground (Showpieces/Skybrand) chases it
	local ring = Pool.part("RainRing")
	ring.Size = Vector3.new(radius * 2, 0.05, radius * 2)
	local reticle = Instance.new("Decal")
	reticle.Face = Enum.NormalId.Top
	reticle.Texture = T.reticle
	reticle.Color3 = color:Lerp(WHITE, 0.5)
	reticle.Transparency = 0.35
	reticle.Parent = ring
	local ends = os.clock() + seconds
	local nextSend = 0
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now > ends or root.Parent == nil then
			connection:Disconnect()
			ring:Destroy()
			return
		end
		local at = pointerGround()
		if at == nil then
			return
		end
		local away = (at - root.Position) * Vector3.new(1, 0, 1)
		if away.Magnitude > reach then
			at = Space.ground(Vector3.new(root.Position.X, at.Y, root.Position.Z) + away.Unit * reach)
		end
		ring.CFrame = CFrame.new(at + UP * 0.2) * CFrame.Angles(0, now * 1.5, 0)
		if now >= nextSend then
			nextSend = now + 0.1
			Net.fireServer("Combat.Aim", at)
		end
	end)
end

-- Sky Strike: a cyclone kicks the caster straight up, wind streams off the body while they hang in the sky, and
-- on the caster's own screen the bird's-eye aim starts (SkyAim).
function handlers.SkyAim(fx, color)
	local caster = fx.caster
	local root = rootOf(caster)
	local rise = if type(fx.rise) == "number" then math.clamp(fx.rise, 0.1, 1) else 0.4
	local seconds = if type(fx.seconds) == "number" then math.clamp(fx.seconds, 0.2, 5) else 3
	if root == nil then
		return
	end
	Moves.play(caster, MoveBook.skyLaunch, rise)
	local at = Space.ground(root.Position)
	Sfx.play("whoosh_heavy", at)
	Sfx.play("dash_whoosh", root)
	Shapes.play("twister", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(3, 4, 3),
		to = Vector3.new(6, 40, 6),
		color = color,
		life = 0.5,
		spin = 1100,
		alpha = { 0.1, 0.3, 1 },
	})
	Shapes.play("ring", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(3, 0.8, 3),
		to = Vector3.new(20, 0.1, 20),
		color = WHITE,
		life = 0.4,
		alpha = { 0, 1 },
	})
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), WHITE, 1.4, 8)
	local floor = Space.floor(root.Position)
	if floor then
		Debris.mark(floor, T.crack, 6, 2, color, 0.2)
	end
	local streams = {
		Pool.stream(Kits.shared.lines, CFrame.new(root.Position), color, 1.2, 26),
		Pool.stream(Kits.shared.ghost, CFrame.new(root.Position), WHITE, 1.1, 22),
	}
	local ends = os.clock() + rise + seconds
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		local done = os.clock() > ends or root.Parent == nil
		for _, unit in streams do
			if unit then
				if done then
					Pool.finish(unit)
				else
					unit.attachment.WorldPosition = root.Position
				end
			end
		end
		if done then
			connection:Disconnect()
		end
	end)
	if mine(caster) and type(fx.technique) == "string" then
		local reach = if type(fx.reach) == "number" then fx.reach else 55
		local radius = if type(fx.radius) == "number" then fx.radius else 9
		SkyAim.aim(fx.technique, root, rise, seconds, reach, radius)
	end
end

-- A summon strikes: its body rakes (or grabs, after a command) and the hit flares on the target.
function handlers.SummonStrike(fx, color)
	local rig = if typeof(fx.summon) == "Instance" then EntityFx.rigOf(fx.summon) else nil
	local targetRoot = rootOf(fx.target)
	if rig then
		Moves.play(rig, if fx.grab == true then MoveBook.summonGrab else MoveBook.summonStrike, 0)
	end
	if targetRoot then
		Sfx.play(if fx.grab == true then "hit_heavy" else "whoosh_light", targetRoot.Position)
		Pool.burst(Kits.shared.impact, CFrame.new(targetRoot.Position), color, if fx.grab == true then 2 else 1.2, 1)
		local kit = Kits.byDomain[fx.domain] or Kits.byDomain.Basic
		Pool.burst(kit.bits, CFrame.new(targetRoot.Position), color, 0.8, 6)
	end
end

-- The owner sent a summon: a mark on what it was sent at, and the summon lunges off.
function handlers.SummonCommand(fx, color)
	local rig = if typeof(fx.summon) == "Instance" then EntityFx.rigOf(fx.summon) else nil
	if rig then
		Moves.play(rig, MoveBook.summonCommand, 0)
	end
	local targetRoot = rootOf(fx.target)
	local at = if targetRoot then targetRoot.Position elseif typeof(fx.point) == "Vector3" then fx.point else nil
	if at then
		Pool.burst(Kits.shared.ring, CFrame.new(Space.ground(at)), color, 3.5, 1)
		Pool.burst(Kits.shared.impact, CFrame.new(at), color, 1.3, 1)
	end
	if typeof(fx.summon) == "Instance" and fx.summon:IsA("BasePart") then
		Sfx.play("whoosh_heavy", fx.summon.Position)
	end
end

-- The landing of the chase: the victim is driven into the ground. Crater, torn-up slabs, thrown rock, a quake.
function handlers.Slam(fx, color)
	local at = Space.ground(fx.position)
	local near = Space.nearMe(at, 30)
	if near and Quality.extras() then
		Feel.impactFrame(true, Space.bodiesNear(at, SLAM_RADIUS * 1.5))
		Feel.blur(10, 0.3)
	elseif Space.nearMe(at, 70) then
		Feel.impactFrame()
	end
	if Space.nearMe(at, 45) then
		Feel.shake(if near then 1.5 else 0.7)
		Feel.tint(color, 0.9)
		Feel.zoomKick(if near then 10 else 5, 0.45)
		Feel.vignette(Color3.new(0, 0, 0), 0.6, if near then 0.6 else 0.35)
	end
	if near then
		Feel.tilt(if math.random() < 0.5 then -7 else 7, 0.5)
	end
	Sfx.play("bass_boom", at)
	Sfx.play("shockwave", at)
	Sfx.play("ground_crack", at)
	task.delay(0.3, Sfx.play, "rock_debris", at)
	Pool.flash(at + UP * 3, color, 20)
	Shapes.play("ball", {
		cframe = CFrame.new(at),
		from = Vector3.one * 2,
		to = Vector3.one * 9,
		color = WHITE,
		life = 0.12,
		alpha = { 0.1, 1 },
	})
	Shapes.play("ring", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(4, 1.2, 4),
		to = Vector3.new(SLAM_RADIUS * 4.5, 0.15, SLAM_RADIUS * 4.5),
		color = color,
		life = 0.45,
		alpha = { 0, 1 },
	})
	Shapes.play("ring", {
		cframe = CFrame.new(at + UP * 0.5),
		base = true,
		from = Vector3.new(3, 2, 3),
		to = Vector3.new(SLAM_RADIUS * 2.5, 0.2, SLAM_RADIUS * 2.5),
		color = BLACK,
		life = 0.35,
		alpha = { 0.3, 1 },
	})
	-- needle spikes stabbing up around the crater, white over a dark twin
	for index = 1, Quality.count(10) do
		local angle = index / 10 * math.pi * 2 + math.random() * 0.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = at + out * SLAM_RADIUS * (0.4 + math.random() * 0.5)
		local tall = 5 + math.random() * 7
		local tilt = CFrame.lookAlong(base, UP + out * 0.5)
		Shapes.play("spike", {
			cframe = tilt * CFrame.Angles(-math.pi / 2, 0, 0),
			base = true,
			from = Vector3.new(0.6, 0.5, 0.6),
			to = Vector3.new(0.35, tall, 0.35),
			color = if index % 2 == 0 then color else WHITE,
			life = 0.4,
			alpha = { 0, 0.2, 1 },
			ease = 6,
		})
	end
	local kit = Kits.byDomain[fx.domain] or Kits.byDomain.Basic
	Pool.burst(kit.core, CFrame.new(at), color, 2.2, 8)
	Pool.burst(Kits.shared.column, CFrame.new(at), Color3.fromRGB(175, 160, 135), 2.2, Quality.count(8))
	local floor = Space.floor(fx.position)
	if floor then
		Debris.crater(floor, SLAM_RADIUS * 0.6, 12, 3.5)
		Debris.slabs(floor, SLAM_RADIUS * 1.4, 9, 4)
		Debris.fling(floor, 14, 55, 1.1)
		Debris.mark(floor, T.crack, SLAM_RADIUS * 3.2, 5, nil, 0.05)
	end
	if rootOf(fx.caster) then
		Moves.play(fx.caster, MoveBook.chase, 0) -- keeps the landing crouch in step if the chase pose ended early
	end
	if typeof(fx.target) == "Instance" and fx.target:IsA("Model") then
		Moves.play(fx.target, MoveBook.reactions.heavy, 0)
	end
end

-- The perfect press landed: a black-and-white star bursts on the caster and the hands flare.
function handlers.Perfect(fx, color)
	local root = rootOf(fx.caster)
	if root == nil then
		return
	end
	local at = Space.hand(fx.caster, false) or root.Position
	Sfx.play("hit_crit_sting", at)
	Shapes.play("halo", {
		cframe = Space.facing(at, workspace.CurrentCamera.CFrame.LookVector),
		from = Vector3.new(1, 0.2, 1),
		to = Vector3.new(9, 0.05, 9),
		color = BLACK,
		life = 0.22,
		alpha = { 0, 1 },
	})
	Pool.burst(Kits.shared.impact, CFrame.new(at), WHITE, 2.4, 2)
	Pool.burst(Kits.shared.impact, CFrame.new(at), color, 1.6, 1)
	if mine(fx.caster) then
		Feel.impactFrame()
		Feel.shake(0.4)
	end
end

-- A dodge that cancels a cast: the pose breaks into a duck, and the charge on the hands blows away.
function handlers.Cancel(fx, _color)
	local root = rootOf(fx.caster)
	if root == nil then
		return
	end
	Moves.play(fx.caster, MoveBook.cancel, 0)
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(Space.ground(root.Position)), WHITE, 0.8, 4)
end

-- The basic string's last hit drove someone into a wall: cracks spread on the wall and chips fly off it.
function handlers.WallSlam(fx, color)
	if typeof(fx.position) ~= "Vector3" or typeof(fx.normal) ~= "Vector3" then
		return
	end
	local delay = if type(fx.delay) == "number" then math.clamp(fx.delay, 0, 0.5) else 0
	task.delay(delay, function()
		local wall: Space.Floor =
			{ position = fx.position, normal = fx.normal, color = color, material = Enum.Material.Slate }
		local hit = workspace:Raycast(fx.position + fx.normal, -fx.normal * 3)
		if hit and hit.Instance:IsA("BasePart") then
			wall.color, wall.material = hit.Instance.Color, hit.Material
		end
		Debris.mark(wall, T.crack, 7, 4, nil, 0.05)
		Debris.fling(wall, 6, 25, 0.6)
		Pool.burst(Kits.shared.impact, CFrame.new(fx.position), WHITE, 2, 2)
		Sfx.play("hit_heavy", fx.position)
		Sfx.play("rock_debris", fx.position)
		if Space.nearMe(fx.position, 30) then
			Feel.shake(0.8)
		end
	end)
end

-- Showpieces (docs/SHOWPIECES.md) -----------------------------------------------------------------------------------

local VOID = Color3.fromRGB(150, 70, 255)
type Orb = { parts: { Part }, stream: Pool.Unit?, roar: Sfx.Handle, at: Vector3, ends: number }
local orbs: { Orb } = {}

local function closeOrb(at: Vector3)
	for index = #orbs, 1, -1 do
		local orb = orbs[index]
		if (orb.at - at).Magnitude < 4 or os.clock() > orb.ends then
			table.remove(orbs, index)
			for _, part in orb.parts do
				part:Destroy()
			end
			if orb.stream then
				Pool.finish(orb.stream)
			end
			orb.roar:stop(0.3)
			Shapes.play("ball", {
				cframe = CFrame.new(orb.at),
				from = Vector3.one * 7,
				to = Vector3.one * 0.5,
				color = VOID,
				life = 0.25,
				alpha = { 0, 1 },
			})
		end
	end
end

-- Event Horizon opens: a black sphere ringed by a spinning purple disc tears the ground; everything near is
-- dragged toward it (speed lines, a purple vignette and a rumble on nearby screens).
function handlers.HorizonOpen(fx, _color)
	if typeof(fx.position) ~= "Vector3" then
		return
	end
	local at: Vector3 = fx.position
	local radius = if type(fx.radius) == "number" then fx.radius else 15
	local seconds = if type(fx.seconds) == "number" then fx.seconds else 1.2
	local core = Pool.part("HorizonCore")
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	core.Color = BLACK
	core.Transparency = 0
	local disc = Pool.part("HorizonDisc")
	disc.Shape = Enum.PartType.Cylinder
	disc.Material = Enum.Material.Neon
	disc.Color = VOID
	disc.Transparency = 0.25
	local orb: Orb = {
		parts = { core, disc },
		stream = Pool.stream(Kits.shared.inward, CFrame.new(at), VOID, radius * 0.5, 40),
		roar = Sfx.loop("rumble", at, { volume = 1.2 }),
		at = at,
		ends = os.clock() + seconds + 4,
	}
	table.insert(orbs, orb)
	Sfx.play("bass_boom", at)
	Sfx.play("whoosh_heavy", at, { pitch = 0.5 })
	local started = os.clock()
	task.spawn(function()
		while core.Parent do
			local age = os.clock() - started
			local grow = math.min(age / 0.4, 1)
			local size = 6.5 * grow * (1 + 0.05 * math.sin(age * 9))
			core.Size = Vector3.one * size
			core.CFrame = CFrame.new(at)
			disc.Size = Vector3.new(0.2, size * 2.6, size * 2.6)
			disc.CFrame = CFrame.new(at) * CFrame.Angles(0.35, age * 4, math.pi / 2 + 0.2)
			if os.clock() > orb.ends then
				closeOrb(at)
				break
			end
			task.wait()
		end
	end)
	local floor = Space.floor(at - Vector3.new(0, 3, 0))
	if floor then
		Debris.crater(floor, 4, 12, seconds + 4)
		Debris.slabs(floor, radius * 0.6, 8, seconds + 4)
		Debris.mark(floor, T.crack, radius * 1.6, seconds + 4, VOID, 0.1)
	end
	if Space.nearMe(at, radius + 12) then
		Feel.speedLines(seconds, 0.7, VOID)
		Feel.vignette(VOID, seconds + 0.5, 0.55)
		Feel.shake(0.6)
	end
end

function handlers.HorizonClose(fx, _color)
	if typeof(fx.position) == "Vector3" then
		closeOrb(fx.position)
	end
end

-- A body is swallowed: it streaks into the hole with a purple flash.
function handlers.HorizonSwallow(fx, _color)
	local targetRoot = rootOf(fx.target)
	if targetRoot == nil or typeof(fx.position) ~= "Vector3" then
		return
	end
	local from, to = targetRoot.Position, fx.position
	local along = to - from
	if along.Magnitude > 0.5 then
		Shapes.play("spike", {
			cframe = CFrame.lookAlong(from:Lerp(to, 0.5), along.Unit) * CFrame.Angles(-math.pi / 2, 0, 0),
			from = Vector3.new(2.5, along.Magnitude, 2.5),
			to = Vector3.new(0.2, along.Magnitude * 0.3, 0.2),
			color = VOID,
			life = 0.25,
			alpha = { 0, 1 },
		})
	end
	Pool.burst(Kits.shared.impact, CFrame.new(to), VOID, 2.2, 2)
	Pool.flash(to, VOID, 18)
	Sfx.play("hit_heavy", to, { pitch = 0.6 })
	if Space.nearMe(to, 40) then
		Feel.zoomKick(6, 0.3)
	end
end

-- The rift tears open where the caster pointed and spits them out.
function handlers.HorizonExit(fx, _color)
	if typeof(fx.position) ~= "Vector3" then
		return
	end
	if typeof(fx.from) == "Vector3" then
		closeOrb(fx.from)
	end
	local at: Vector3 = fx.position
	Shapes.play("ring", {
		cframe = CFrame.new(at) * CFrame.Angles(math.pi / 2, 0, 0),
		from = Vector3.new(1, 0.4, 8),
		to = Vector3.new(10, 0.1, 14),
		color = VOID,
		life = 0.45,
		alpha = { 0, 1 },
	})
	Pool.burst(Kits.shared.impact, CFrame.new(at), VOID, 3, 2)
	Pool.burst(Kits.shared.ring, CFrame.new(Space.ground(at)), VOID, 8, 1)
	Pool.flash(at, VOID, 24)
	Sfx.play("shockwave", at)
	Sfx.play("bass_boom", at)
	if Space.nearMe(at, 35) then
		Feel.impactFrame(true, Space.bodiesNear(at, 8))
		Feel.tilt(if math.random() < 0.5 then -8 else 8, 0.5)
	end
end

-- A choreographed move (Fx/Choreo plays it; Fx/Showpieces/<Move> is its script).
function handlers.Choreo(fx, _color)
	Choreo.play(fx)
end

-- Zero Hour: a pale dome; inside, the world loses its colour and frozen bodies turn to grey statues.
local frozenLooks: { [Model]: Highlight } = {}
local function freezeLook(model: Model, seconds: number)
	if frozenLooks[model] then
		return
	end
	local look = Instance.new("Highlight")
	look.FillColor = Color3.fromRGB(190, 190, 200)
	look.OutlineColor = WHITE
	look.FillTransparency = 0.35
	look.Adornee = model
	look.Parent = Pool.folder()
	frozenLooks[model] = look
	Moves.freeze(model, seconds)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	local held: { AnimationTrack } = {}
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:AdjustSpeed(0)
			table.insert(held, track)
		end
	end
	task.delay(seconds, function()
		look:Destroy()
		frozenLooks[model] = nil
		for _, track in held do
			track:AdjustSpeed(1)
		end
	end)
end

local grey: ColorCorrectionEffect? = nil
local function greyScreen(seconds: number)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local effect = if grey and grey.Parent == camera then grey else Instance.new("ColorCorrectionEffect")
	effect.Name = "TimeStopped"
	effect.Parent = camera
	grey = effect
	effect.Saturation, effect.Contrast, effect.TintColor = -1, 0.2, Color3.fromRGB(225, 230, 255)
	task.delay(seconds, function()
		effect.Saturation, effect.Contrast, effect.TintColor = 0, 0, WHITE
	end)
end

function handlers.TimeStop(fx, _color)
	if typeof(fx.position) ~= "Vector3" then
		return
	end
	local at: Vector3 = fx.position
	local radius = if type(fx.radius) == "number" then fx.radius else 18
	local seconds = if type(fx.seconds) == "number" then math.clamp(fx.seconds, 0.5, 4) else 2.5
	Sfx.play("bass_boom", at, { pitch = 0.6 })
	Sfx.play("shockwave", at, { pitch = 0.5 })
	Shapes.play("dome", {
		cframe = CFrame.new(Space.ground(at)),
		base = true,
		from = Vector3.new(radius * 2, radius, radius * 2),
		to = Vector3.new(radius * 2, radius, radius * 2),
		color = Color3.fromRGB(220, 225, 255),
		life = seconds,
		alpha = { 0.85, 0.85, 1 },
		material = Enum.Material.ForceField,
	})
	Shapes.play("ring", {
		cframe = CFrame.new(Space.ground(at)),
		base = true,
		from = Vector3.new(2, 0.3, 2),
		to = Vector3.new(radius * 2, 0.1, radius * 2),
		color = WHITE,
		life = 0.35,
		alpha = { 0, 1 },
	})
	for _, body in Space.bodiesNear(at, radius + 2) do
		if body:GetAttribute("TimeFrozen") ~= nil then
			freezeLook(body, seconds)
		end
	end
	local me = Players.LocalPlayer.Character
	local root = if me then me.PrimaryPart else nil
	if root and (root.Position - at).Magnitude <= radius then
		greyScreen(seconds) -- inside the dome the world loses its colour (the caster too)
		Feel.zoomKick(6, 0.4)
	end
end

function handlers.TimeMark(fx, _color)
	if typeof(fx.position) ~= "Vector3" then
		return
	end
	Shapes.play("ring", {
		cframe = CFrame.new(fx.position) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
		from = Vector3.new(1, 0.1, 1),
		to = Vector3.new(3.2, 0.1, 3.2),
		color = WHITE,
		life = 0.3,
		alpha = { 0, 1 },
	})
	Sfx.play("hit_light", fx.position, { pitch = 1.6, volume = 0.5 })
end

function handlers.TimeResume(fx, _color)
	if typeof(fx.position) ~= "Vector3" then
		return
	end
	local at: Vector3 = fx.position
	Sfx.play("shockwave", at)
	if Space.nearMe(at, 40) then
		Feel.impactFrame(true, Space.bodiesNear(at, if type(fx.radius) == "number" then fx.radius else 18))
		Feel.shake(1)
	end
end

-- The victim's own screen in Event Horizon's pocket: dark violet void, drifting stars, a pulsing rift ahead.
local pocketGui: ScreenGui? = nil
function Interact.pocket(seconds: number)
	Interact.pocketEnd()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FxPocket"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 45
	local void = Instance.new("Frame")
	void.Size = UDim2.fromScale(1, 1)
	void.BackgroundColor3 = Color3.fromRGB(14, 4, 28)
	void.BackgroundTransparency = 0.08
	void.BorderSizePixel = 0
	void.Parent = gui
	local stars: { Frame } = {}
	for _ = 1, 70 do
		local star = Instance.new("Frame")
		star.Size = UDim2.fromOffset(2, 2)
		star.BackgroundColor3 = if math.random() < 0.3 then VOID else WHITE
		star.BorderSizePixel = 0
		star.Position = UDim2.fromScale(math.random(), math.random())
		star.Parent = void
		table.insert(stars, star)
	end
	local rift = Instance.new("Frame")
	rift.AnchorPoint = Vector2.new(0.5, 0.5)
	rift.Position = UDim2.fromScale(0.5, 0.5)
	rift.BackgroundColor3 = VOID
	rift.BorderSizePixel = 0
	Instance.new("UICorner", rift).CornerRadius = UDim.new(1, 0)
	rift.Parent = void
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.88)
	label.Size = UDim2.fromOffset(400, 40)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.TextStrokeTransparency = 0.4
	label.Text = "SWALLOWED BY THE VOID"
	label.Parent = void
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	pocketGui = gui
	Feel.blur(8, seconds)
	local started = os.clock()
	task.spawn(function()
		while gui.Parent and os.clock() - started < seconds + 0.5 do
			local age = os.clock() - started
			local pulse = 0.18 + 0.03 * math.sin(age * 6)
			rift.Size = UDim2.fromScale(pulse, pulse * 1.6)
			rift.BackgroundTransparency = 0.3 + 0.2 * math.sin(age * 4)
			for index, star in stars do
				local p = star.Position
				local drift = 0.04 * (1 + index % 3) * 0.016
				star.Position = UDim2.fromScale((p.X.Scale + drift) % 1, p.Y.Scale)
			end
			task.wait()
		end
		Interact.pocketEnd()
	end)
end

function Interact.pocketEnd()
	local gui = pocketGui
	pocketGui = nil
	if gui then
		gui:Destroy()
	end
end

-- The victim's screen while Zero Hour holds them: grey, still.
function Interact.frozen(seconds: number)
	greyScreen(seconds)
	Feel.vignette(Color3.fromRGB(200, 205, 230), seconds, 0.5)
end

-- Swallowed bodies vanish from every screen until they are spat out.
local function hideSwallowed(model: Instance, hidden: boolean)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		elseif part:IsA("Decal") then
			part.Transparency = if hidden then 1 else 0
		end
	end
end

--[[
	Runs a Combat.Fx payload of one of this module's kinds. Returns false for other kinds.
]]
function Interact.handle(fx: any): boolean
	local handler = handlers[fx.kind]
	if handler == nil then
		return false
	end
	local needsCaster = fx.kind ~= "WallSlam"
		and fx.kind ~= "Throw"
		and not string.match(fx.kind, "^Horizon[SEC]")
		and fx.kind ~= "TimeMark"
		and fx.kind ~= "TimeResume"
		and fx.kind ~= "Slam"
		and fx.kind ~= "SummonStrike"
		and fx.kind ~= "SummonCommand"
	if needsCaster and typeof(fx.caster) ~= "Instance" then
		return true
	end
	if fx.kind == "Slam" and typeof(fx.position) ~= "Vector3" then
		return true
	end
	handler(fx, if typeof(fx.color) == "Color3" then fx.color else WHITE)
	return true
end

--[[
	The perfect-press cue on the local caster's hands at `seconds` into the windup: a white glint and a tick.
]]
function Interact.cue(caster: Model, seconds: number)
	task.delay(seconds, function()
		local at = Space.hand(caster, false)
		if at == nil then
			return
		end
		Pool.burst(Kits.shared.impact, CFrame.new(at), WHITE, 1.4, 1, 0.12)
		Shapes.play("halo", {
			cframe = Space.facing(at, workspace.CurrentCamera.CFrame.LookVector),
			from = Vector3.new(5, 0.1, 5),
			to = Vector3.new(0.5, 0.1, 0.5),
			color = WHITE,
			life = 0.12,
			alpha = { 0.2, 0 },
		})
		Sfx.ui("charge_up", { volume = 0.5, pitch = 2 })
	end)
end

-- The chase prompt: a launched enemy of mine glows for the length of the window, with "Click" over it.
local prompt: BillboardGui? = nil
local promptToken = 0
local outline: Highlight? = nil
hidePrompt = function()
	if prompt then
		prompt.Enabled = false
	end
	if outline then
		outline.Enabled = false
	end
end

-- The chase this player can start now (Combat.Chase), for Hud to fly it at once on the click.
function Interact.chaseCue(): Model?
	local cue = chaseCue
	return if cue and os.clock() < cue.expires and cue.target.Parent then cue.target else nil
end

local function onChase(target: any, seconds: any)
	if typeof(target) ~= "Instance" or not target:IsA("Model") or type(seconds) ~= "number" then
		return
	end
	chaseCue = { target = target, expires = os.clock() + seconds - 0.05 }
	local root = rootOf(target)
	if root == nil then
		return
	end
	if prompt and prompt.Parent == nil then
		prompt = nil -- destroyed with an old PlayerGui
	end
	local gui = prompt or Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 36)
	gui.StudsOffset = Vector3.new(0, 3.5, 0)
	gui.AlwaysOnTop = true
	gui.ResetOnSpawn = false
	gui.Adornee = root
	gui.Enabled = true
	if prompt == nil then
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "CLICK  ▲"
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = WHITE
		label.TextStrokeTransparency = 0.2
		label.Parent = gui
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		prompt = gui
	end
	local glow = outline or Instance.new("Highlight")
	glow.FillTransparency, glow.OutlineTransparency = 0.7, 0
	glow.FillColor, glow.OutlineColor = WHITE, WHITE
	glow.Adornee = target
	glow.Enabled = true
	glow.Parent = Pool.folder()
	outline = glow
	promptToken += 1
	local token = promptToken
	task.delay(math.clamp(seconds, 0.1, 2), function()
		if token == promptToken then -- a later launch keeps its own prompt up
			gui.Enabled = false
			glow.Enabled = false
		end
	end)
end

function Interact.start()
	Net.onClient("Combat.Chase", onChase)
	-- every choreographed move registers its script with Choreo
	local showpieces = script.Parent:FindFirstChild("Showpieces")
	if showpieces then
		for _, module in showpieces:GetChildren() do
			if module:IsA("ModuleScript") then
				(require :: any)(module)
			end
		end
	end
	CollectionService:GetInstanceAddedSignal("Swallowed"):Connect(function(model)
		hideSwallowed(model, true)
	end)
	CollectionService:GetInstanceRemovedSignal("Swallowed"):Connect(function(model)
		hideSwallowed(model, false)
	end)
end

return Interact
