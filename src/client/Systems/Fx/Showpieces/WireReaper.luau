--!strict
--[[
	Wire Reaper on screen (Shared.Abilities.Choreo.REAPER beats). An iron wall tears up out of the ground behind
	the caster; they plant their feet on it (it dents, sparks) and kick off into the target; a spinning slash pass
	of three steel crescents; a hand on the collar yanks the target onto its back; the drag carves a trench of
	sparks and torn slabs; a hammer swing hurls the body into a second wall, where it is buried (an impact frame)
	until the wall shatters. The caster's camera follows the move (part of it, not a cutscene).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Path = require(ReplicatedStorage.Shared.Abilities.Choreo)
local Choreo = require(script.Parent.Parent.Choreo)
local Debris = require(script.Parent.Parent.Debris)
local Feel = require(script.Parent.Parent.Feel)
local Kits = require(script.Parent.Parent.Kits)
local MoveBook = require(script.Parent.Parent.MoveBook)
local Moves = require(script.Parent.Parent.Moves)
local Pool = require(script.Parent.Parent.Pool)
local Sfx = require(script.Parent.Parent.Sfx)
local Shapes = require(script.Parent.Parent.Shapes)
local Space = require(script.Parent.Parent.Space)
local T = require(script.Parent.Parent.Textures)

local R = Path.REAPER
local UP = Vector3.yAxis
local STEEL = Color3.fromRGB(150, 160, 175)
local DARK_STEEL = Color3.fromRGB(58, 62, 70)
local HOT = Color3.fromRGB(255, 236, 190)
local SPARK = Color3.fromRGB(255, 200, 120)
local WALL_SIZE = Vector3.new(9, 10, 1.4)

-- An iron wall: a dark plate with two diamond-plate ribs, a riveted top band and a glowing seam. Built local
-- (decoration, every client its own), standing on `base` (ground point, facing = the wall's front).
local function ironWall(base: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "IronWall"
	local function piece(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local part = Pool.part("WallPiece")
		part.Size = size
		part.Color = color
		part.Material = material
		part.Transparency = 0
		part.CastShadow = true
		part:SetAttribute("Offset", offset)
		part.Parent = model
		return part
	end
	local h = WALL_SIZE.Y
	piece(WALL_SIZE, CFrame.new(0, h / 2, 0), DARK_STEEL, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		piece(Vector3.new(1.4, h + 0.4, 1.8), CFrame.new(side * 2.6, h / 2, 0), STEEL, Enum.Material.DiamondPlate)
	end
	piece(Vector3.new(WALL_SIZE.X + 0.6, 0.9, 1.9), CFrame.new(0, h, 0), STEEL, Enum.Material.Metal)
	local seam = piece(Vector3.new(0.18, h * 0.8, 1.5), CFrame.new(0, h * 0.45, 0), SPARK, Enum.Material.Neon)
	seam.Transparency = 0.2
	for _, x in { -3.8, -1.3, 1.3, 3.8 } do
		piece(Vector3.new(0.35, 0.35, 2.0), CFrame.new(x, h - 0.05, 0), HOT, Enum.Material.Metal)
	end
	model.Parent = Pool.folder()
	model:SetAttribute("Base", base)
	return model
end

-- Places the wall's pieces `rise` (0 = sunk, 1 = up) out of the ground.
local function placeWall(model: Model, rise: number)
	local base = model:GetAttribute("Base") :: CFrame
	local sink = (1 - rise) * (WALL_SIZE.Y + 1.2)
	for _, part in model:GetChildren() do
		local offset = part:GetAttribute("Offset")
		if part:IsA("BasePart") and typeof(offset) == "CFrame" then
			part.CFrame = base * CFrame.new(0, -sink, 0) * offset
		end
	end
end

-- The wall tears up out of the ground with an overshoot: cracks, a ring of torn slabs, sparks, a thump.
local function erupt(model: Model, seconds: number)
	local base = model:GetAttribute("Base") :: CFrame
	local at = base.Position
	Sfx.play("ground_crack", at)
	Sfx.play("bass_boom", at, { volume = 0.8, pitch = 1.2 })
	task.delay(0.08, Sfx.play, "hit_heavy", at, { pitch = 0.7 })
	local floor = Space.floor(at + UP)
	if floor then
		Debris.slabs(floor, 5.5, 8, 4)
		Debris.fling(floor, 10, 35, 0.5)
		Debris.mark(floor, T.crack, 13, 5, SPARK, 0.1)
	end
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), Color3.fromRGB(130, 125, 120), 2.2, 10)
	Pool.burst(Kits.shared.lines, CFrame.new(at + UP * 2), SPARK, 1.4, 14)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / seconds, 0, 1)
		-- overshoot: up past the top, then back down onto it
		local c1, c3 = 1.7, 2.7
		local rise = 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
		placeWall(model, rise)
		if t >= 1 or model.Parent == nil then
			connection:Disconnect()
		end
	end)
	placeWall(model, 0)
end

-- The wall breaks: its pieces fly off spinning along `push`, dust and sparks, then they fade.
local function shatter(model: Model, push: Vector3)
	local base = model:GetAttribute("Base") :: CFrame
	local at = base.Position + UP * 4
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			-- split each piece into a few chunks
			for _ = 1, 3 do
				local chunk = part:Clone()
				chunk.Size = part.Size * Vector3.new(0.45 + math.random() * 0.2, 0.3 + math.random() * 0.2, 1)
				chunk.CFrame = part.CFrame
					* CFrame.new(
						(math.random() - 0.5) * part.Size.X * 0.6,
						(math.random() - 0.5) * part.Size.Y * 0.6,
						0
					)
				chunk.Anchored = false
				chunk.CanCollide = true
				chunk.Parent = Pool.folder()
				chunk.AssemblyLinearVelocity = push * (40 + math.random() * 35)
					+ UP * (15 + math.random() * 25)
					+ Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 30
				chunk.AssemblyAngularVelocity = Vector3.new(
					math.random() - 0.5,
					math.random() - 0.5,
					math.random() - 0.5
				) * 25
				task.delay(1.6, function()
					for step = 1, 10 do
						chunk.Transparency = step / 10
						task.wait(0.04)
					end
					chunk:Destroy()
				end)
			end
		end
	end
	model:Destroy()
	Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), Color3.fromRGB(140, 130, 120), 3, 14)
	Pool.burst(Kits.shared.impact, CFrame.new(at), HOT, 4, 3)
	Pool.burst(Kits.shared.lines, CFrame.new(at), SPARK, 2, 24)
	Pool.flash(at, SPARK, 30)
end

local function sinkLater(model: Model, after: number)
	task.delay(after, function()
		if model.Parent == nil then
			return
		end
		local started = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - started) / 0.5, 0, 1)
			placeWall(model, 1 - t * t)
			if t >= 1 then
				connection:Disconnect()
				model:Destroy()
			end
		end)
	end)
end

local function rootOf(model: any): BasePart?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

Choreo.register("WireReaper", function(context)
	local fx = context.fx
	local caster: Model = fx.caster
	local target: Model = fx.target
	if typeof(fx.caster0) ~= "Vector3" or typeof(fx.target0) ~= "Vector3" or typeof(fx.forward) ~= "Vector3" then
		return
	end
	local geo: Path.Geometry = {
		caster = fx.caster0,
		target = fx.target0,
		forward = fx.forward,
		ground = if type(fx.ground) == "number" then fx.ground else fx.caster0.Y - 3,
		wallFar = if typeof(fx.wallFar) == "Vector3" then fx.wallFar else fx.target0 + fx.forward * 16,
	}
	local f = geo.forward
	local right = f:Cross(UP)
	local near, far = Path.reaperWalls(geo)
	local casterPath = Path.reaperCaster(geo)
	context.drive(caster, casterPath, R.ends)
	if typeof(target) == "Instance" and target:IsA("Model") then
		context.drive(target, Path.reaperVictim(geo), R.ends)
	end
	Moves.play(caster, MoveBook.wireReaper, 0)
	if typeof(target) == "Instance" and target:IsA("Model") then
		Moves.play(target, MoveBook.reaperVictim, 0)
	end
	local mineCaster = context.mine(caster)
	local involved = mineCaster or context.mine(target)

	-- the caster's camera: low front three-quarter on the wall, over the shoulder at the target, a side
	-- follow into the spin, a ground-level tracking shot alongside the drag, a punch-in on the smash
	local stand = UP * R.standY
	local C = Vector3.new(geo.caster.X, geo.ground, geo.caster.Z) + stand
	local Tg = Vector3.new(geo.target.X, geo.ground, geo.target.Z) + stand
	local W1 = near.Position + stand
	local W2 = far.Position + stand
	local victimPath = Path.reaperVictim(geo)
	local function V(t: number): Vector3
		return Path.sample(victimPath, t).Position
	end
	local function Cc(t: number): Vector3
		return Path.sample(casterPath, t).Position
	end
	local function Mid(t: number): Vector3
		return (V(t) + Cc(t)) / 2
	end
	context.shot({
		{ t = 0, eye = C - f * 9 + right * 3 + UP * 3, focus = C + UP, fov = 70 },
		{ t = 0.22 * R.pace, eye = C + f * 8 + right * 7 + UP * 2, focus = C - f * 1.5 + UP * 3, fov = 66 },
		-- the load: a tight close-up of the legs coiling against the wall, slowly pushing in...
		-- (a long lens from 6 studs: closer, Roblox fades the player's own body out)
		{ t = R.plant + 0.08, eye = W1 + f * 2.4 + right * 5.4 + UP * 2.4, focus = W1 + f * 2.0 + UP * 3.2, fov = 32 },
		{ t = R.kick - 0.04, eye = W1 + f * 2.2 + right * 5.0 + UP * 2.6, focus = W1 + f * 1.8 + UP * 3.2, fov = 25 },
		-- ...then the release: whipped out to the side (never in the flight line) as it fires at the target
		{ t = R.kick + 0.1, eye = W1 + f * 2 + right * 6.5 + UP * 3.5, focus = Tg + UP, fov = 88 },
		{ t = R.spinFrom, eye = Tg - f * 7 + right * 6 + UP * 3, focus = Tg, fov = 66 },
		{ t = R.spinTo, eye = Tg + f * 2 + right * 7.5 + UP * 2.5, focus = Tg, fov = 68 },
		{ t = R.dragFrom, eye = Tg + f * 6 + right * 6.5 + UP * 1, focus = Tg + f * 2, fov = 80 },
		-- a low tracking shot alongside the drag, both bodies in frame
		{
			t = Path.reaperTime(1.46),
			eye = V(Path.reaperTime(1.46)) + right * 8 + f * 2 + UP * 1.2,
			focus = Mid(Path.reaperTime(1.46)),
			fov = 80,
		},
		-- the brake and the swing: pulled back and up to see the whole arc
		{ t = R.brake, eye = Cc(R.brake) + right * 11 - f * 5 + UP * 4, focus = Cc(R.brake), fov = 72 },
		{ t = R.release, eye = Cc(R.release) + right * 9 - f * 2 + UP * 3.5, focus = Cc(R.release) + f * 4, fov = 70 },
		-- the body buried in the wall, then it gives
		-- from beside and behind the caster's follow-through, never in front of the caster's face
		{ t = R.slam, eye = Cc(R.slam) + right * 11 - f * 5 + UP * 3, focus = W2 - f + UP * 1.2, fov = 56 },
		{ t = R.shatter, eye = Cc(R.slam) + right * 11.5 - f * 6 + UP * 3.5, focus = W2 - f + UP, fov = 58 },
		{ t = R.ends, eye = Cc(R.slam) + right * 11 - f * 7 + UP * 4, focus = W2 - f * 2 + UP, fov = 62 },
	}, R.ends + 0.25)

	-- beat 1: the first wall tears out of the ground behind the caster
	local wallNear = ironWall(near)
	erupt(wallNear, 0.24)
	sinkLater(wallNear, R.ends + 0.6)
	if involved then
		Feel.shakeAlong(UP, 0.5)
	end
	-- beat 2: feet planted on the wall (it dents with sparks), then the load: the legs coil like a rubber band while
	-- cracks spread out from under the feet and the wall groans; then the kick-off fires the caster at the target
	local feet = near.Position + f * 0.72 + UP * (R.standY + 3.2) -- where the soles meet the wall
	local kickFace: Space.Floor = { position = feet, normal = f, color = STEEL, material = Enum.Material.Metal }
	context.at(R.plant, function()
		Sfx.play("hit_heavy", feet, { pitch = 0.8 })
		Sfx.play("rumble", feet, { duration = R.load + 0.15 })
		Pool.burst(Kits.shared.impact, CFrame.new(feet), SPARK, 2, 2)
		Pool.burst(Kits.shared.lines, CFrame.new(feet), SPARK, 1.2, 12)
		Debris.mark(kickFace, T.crack, 1.2, 3, SPARK, 0.35)
		if mineCaster then
			Feel.zoomKick(5, 0.25)
		end
	end)
	for step = 1, 3 do -- the cracks spread and the wall creaks as the load builds
		context.at(R.plant + R.load * step / 4, function()
			Sfx.play("ground_crack", feet, { pitch = 1.4 - step * 0.15, volume = 0.5 + step * 0.15 })
			Debris.mark(kickFace, T.crack, 1.2 + step * 0.45, 3, SPARK, 0.4)
			Pool.burst(Kits.shared.lines, CFrame.new(feet), SPARK, 0.6 + step * 0.2, 4 + step * 2)
			if mineCaster then
				Feel.shake(0.08 + step * 0.05)
			end
		end)
	end
	context.at(R.kick, function()
		Sfx.play("dash_whoosh", feet)
		Sfx.play("whoosh_heavy", feet, { pitch = 0.8 })
		Sfx.play("bass_boom", feet, { volume = 0.6 })
		Pool.burst(Kits.shared.ring, CFrame.new(feet) * CFrame.Angles(math.pi / 2, 0, 0), STEEL, 7, 2)
		Pool.burst(Kits.shared.impact, CFrame.new(feet), HOT, 2.6, 2)
		Pool.flash(feet, SPARK, 20)
		Debris.mark(kickFace, T.scorch, 3, 3, nil, 0.35)
		if mineCaster then
			Feel.speedLines(0.5, 1.2)
			Feel.zoomKick(12, 0.3)
			Feel.shakeAlong(f, 0.6)
		end
	end)
	-- beat 4: three steel crescents round the target, a freeze on each
	for index = 1, 3 do
		context.at(R.spinFrom + 0.06 * index, function()
			local at = Tg
			Sfx.play("whoosh_heavy", at, { pitch = 1 + index * 0.12 })
			Sfx.play("hit_light", at, { pitch = 1.2 })
			Shapes.play("crescent", {
				cframe = CFrame.new(at) * CFrame.Angles(0, math.rad(index * 120), math.rad(-12 + index * 12)),
				from = Vector3.new(7, 0.6, 3),
				to = Vector3.new(11, 0.8, 4.5),
				color = STEEL,
				life = 0.18,
				alpha = { 0, 0.15, 1 },
				spin = -900,
				material = Enum.Material.ForceField,
			})
			-- the black twin: a soot crescent a beat behind and a little larger, so the cut has a dark edge
			task.delay(1 / 30, function()
				Shapes.play("crescent", {
					cframe = CFrame.new(at) * CFrame.Angles(0, math.rad(index * 120 - 14), math.rad(-12 + index * 12)),
					from = Vector3.new(7.6, 0.5, 3.2),
					to = Vector3.new(12, 0.6, 4.6),
					color = Color3.fromRGB(18, 16, 20),
					life = 0.16,
					alpha = { 0.1, 0.3, 1 },
					spin = -900,
					material = Enum.Material.SmoothPlastic,
				})
			end)
			Shapes.play("crescent", {
				cframe = CFrame.new(at) * CFrame.Angles(0, math.rad(index * 120), math.rad(-12 + index * 12)),
				from = Vector3.new(5.5, 0.25, 1.4),
				to = Vector3.new(9.5, 0.3, 2.2),
				color = HOT,
				life = 0.12,
				alpha = { 0, 1 },
				spin = -900,
			})
			Pool.burst(Kits.shared.lines, CFrame.new(at), SPARK, 1, 10)
			if typeof(target) == "Instance" and target:IsA("Model") then
				Feel.flash(target)
				Feel.hitstop({ caster, target }, 0.05)
			end
		end)
	end
	-- beat 5: the hook
	context.at(R.hook, function()
		Sfx.play("hit_heavy", Tg)
		Pool.burst(Kits.shared.impact, CFrame.new(Tg), HOT, 2.6, 2)
		local bodies = {}
		for _, model in { caster, target } do
			if typeof(model) == "Instance" and model:IsA("Model") then
				table.insert(bodies, model)
			end
		end
		Feel.hitstop(bodies, 0.1) -- the grab lands: both freeze for 6 frames
		if involved then
			Feel.zoomKick(9, 0.35)
			Feel.tilt(-7, 0.4)
			Feel.shakeAlong(f, 0.4)
		end
	end)
	-- the yank: jerked off its feet onto its back
	context.at(R.dragFrom + 0.08 * R.pace, function()
		local body = rootOf(target)
		if body then
			local at = Space.ground(body.Position)
			Sfx.play("ground_crack", at, { pitch = 1.3, volume = 0.7 })
			Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), Color3.fromRGB(150, 135, 115), 2.2, 6)
			Pool.burst(Kits.shared.lines, CFrame.lookAlong(at + UP * 0.4, f), SPARK, 1.4, 10)
		end
	end)
	-- beat 6: the drag carves a trench: sparks off the body, torn slabs, cracks, a grinding roar
	local grind = nil :: Sfx.Handle?
	context.at(R.dragFrom, function()
		local body = rootOf(target)
		if body then
			grind = Sfx.loop("fuse_hiss", body, { volume = 1.2, pitch = 0.7 })
		end
		if involved then
			Feel.speedLines(R.brake - R.dragFrom, 0.9, SPARK)
		end
		local trail = 0
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function(dt)
			local age = context.age()
			if age >= R.brake or body == nil or body.Parent == nil then
				connection:Disconnect()
				return
			end
			trail += dt
			local at = Space.ground(body.Position)
			Pool.burst(Kits.shared.lines, CFrame.lookAlong(at + UP * 0.4, -f), SPARK, 0.9, 3)
			if trail >= 0.09 then
				trail = 0
				local floor = Space.floor(body.Position)
				if floor then
					Debris.mark(floor, T.crack, 4.5, 5, SPARK, 0.15)
					Debris.mark(floor, T.scorch, 3.2, 6, nil, 0.35)
					Debris.fling(floor, 2, 22, 0.35)
				end
				Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), Color3.fromRGB(140, 125, 105), 1, 2)
				if involved then
					Feel.shake(0.18)
				end
			end
		end)
	end)
	-- beat 7: the second wall erupts ahead (or the real wall takes the hit)
	local wallFar: Model? = nil
	if fx.realWall ~= true then
		context.at(R.farWall, function()
			local made = ironWall(far)
			wallFar = made
			erupt(made, 0.2)
		end)
	end
	-- beat 8: the brake and the hammer swing: a heel skid, a ring of sparks under the arc, a swirl round the body
	context.at(R.brake, function()
		if grind then
			grind:stop(0.15)
		end
		local hub = rootOf(caster)
		if hub then
			local at = Space.ground(hub.Position)
			Sfx.play("whoosh_heavy", at, { pitch = 0.7 })
			Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(at), Color3.fromRGB(150, 135, 115), 2, 5)
			Pool.burst(Kits.shared.lines, CFrame.lookAlong(at + UP * 0.3, -f), SPARK, 1.2, 14)
			Shapes.play("ring", {
				cframe = CFrame.new(at + UP * 0.15),
				base = true,
				from = Vector3.new(6, 0.3, 6),
				to = Vector3.new(17, 0.15, 17),
				color = SPARK,
				life = R.release - R.brake,
				alpha = { 0.2, 0.5, 1 },
				spin = 700,
			})
		end
		if involved then
			Feel.tilt(8, R.release - R.brake + 0.1)
		end
	end)
	-- the release: the hand lets go, the body leaves flat toward the wall
	context.at(R.release, function()
		local body = rootOf(target)
		if body then
			Sfx.play("whoosh_heavy", body.Position, { pitch = 1.2 })
			Sfx.play("dash_whoosh", body.Position)
		end
		if involved then
			Feel.zoomKick(8, 0.2)
			Feel.speedLines(R.slam - R.release + 0.1, 1, STEEL)
		end
	end)
	-- beat 9: buried in the wall: an impact frame, a crater and cracks in the wall face, a long freeze
	context.at(R.slam, function()
		local at = W2 - f * 0.8 + UP * 1.2
		Sfx.play("bass_boom", at)
		Sfx.play("hit_crit_sting", at)
		Sfx.play("ground_crack", at, { pitch = 0.8 })
		local face: Space.Floor =
			{ position = W2 - f * 0.75, normal = -f, color = STEEL, material = Enum.Material.Metal }
		face.position = Vector3.new(face.position.X, geo.ground + R.standY + 1.2, face.position.Z)
		Debris.mark(face, T.crack, 7, 4, SPARK, 0.1)
		Debris.mark(face, T.scorch, 4.5, 4, nil, 0.25)
		Pool.burst(Kits.shared.impact, CFrame.new(at), HOT, 4, 3)
		Pool.burst(Kits.shared.lines, CFrame.lookAlong(at, -f), SPARK, 2, 20)
		Pool.flash(at, SPARK, 30)
		local bodies = {}
		for _, model in { caster, target } do
			if typeof(model) == "Instance" and model:IsA("Model") then
				table.insert(bodies, model)
			end
		end
		Feel.hitstop(bodies, 0.17) -- 10 frames
		if Space.nearMe(at, 50) then
			Feel.impactFrame(true, bodies)
			Feel.shakeAlong(f, 1.2)
			Feel.vignette(Color3.new(0, 0, 0), 0.6, 0.5)
		end
		if involved then
			Feel.zoomKick(10, 0.4)
		end
	end)
	-- beat 10: the wall gives way under it
	context.at(R.shatter, function()
		local at = W2
		Sfx.play("shockwave", at)
		task.delay(0.1, Sfx.play, "rock_debris", at)
		if wallFar then
			shatter(wallFar, f)
		else
			Pool.burst(Kits.shared.impact, CFrame.new(at), HOT, 3, 2)
		end
		local floor = Space.floor(at)
		if floor then
			Debris.crater(floor, 3, 10, 6)
		end
		if Space.nearMe(at, 50) then
			Feel.shake(0.8)
		end
	end)
end)

return {}
