--!strict
-- The interactive layer of combat on screen: the chase after a launch (fly up, grab, hoist, throw down), the
-- perfect-press cue and its flash, the dodge that cancels a cast, the basic string's wall slam, Sky Strike's launch
-- and aim from the sky, summons acting, and the chase prompt over a launched enemy. Fx kinds Chase, Throw, Slam,
-- Perfect, Cancel, WallSlam, SkyAim, SummonStrike, SummonCommand (from Combat.Fx) and the Combat.Chase cue.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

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
	local ring = Pool.part("RainRing")
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.7
	ring.Size = Vector3.new(0.12, radius * 2, radius * 2)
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
		ring.CFrame = CFrame.new(at + UP * 0.15) * CFrame.Angles(0, 0, math.pi / 2)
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
end

return Interact
