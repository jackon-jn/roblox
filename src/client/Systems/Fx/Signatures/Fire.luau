--!strict
--[[
	Fire's six techniques, each drawn as what it does (see Signatures/init for the contract). Built on the anime
	move anatomy: a tell, a white-hot flash at the release, one bold signature shape, ground damage, then sparks,
	dark smoke and embers that linger. Fixed fire colours (white-hot, yellow, orange, soot) instead of the domain's
	single colour, so the core reads hotter than the rim. Extra layers scale with device Quality.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Choreo = require(script.Parent.Parent.Choreo)
local Sky = require(script.Parent.Parent.Sky)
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

type Signature = Kits.Signature

local WHITE_HOT = Color3.fromRGB(255, 248, 215)
local YELLOW = Color3.fromRGB(255, 205, 70)
local ORANGE = Color3.fromRGB(255, 110, 30)
local SOOT = Color3.fromRGB(40, 26, 22)
local UP = Vector3.yAxis
local FLAT = Enum.ParticleOrientation.VelocityPerpendicular
local PARALLEL = Enum.ParticleOrientation.VelocityParallel
local FIELD_LIFE = Frames.byId.Field.life
local PILLAR_RADIUS = Frames.byId.Burst.radius
local RUN = 4.5 -- Blazing Step's sprint (the server's Movement PARAMS run); the Cast tell does not carry it
local GROW = 1.2 -- seconds of holding to full size (the server's GROW_TIME in Ranged.ChargeBolt, Area.ChargeLob)
local LOB_RANGE = 30 -- Ember Bolt lobbed lands at most this far (the server's LOB_RANGE in Ranged)

local function spec(key: string, props: { [string]: any }): Kits.Spec
	props.key = "Fire." .. key
	return props :: any
end

-- Emitter looks (sizes in studs at scale 1) ----------------------------------------------------------------------

local FLAME_BALL = spec("ball", {
	texture = T.flameLoop,
	size = { 2, 1.4, 0.4 },
	life = { 0.06, 0.1 },
	speed = { 0, 1 },
	rot = { 0, 360 },
	rotSpeed = { -300, 300 },
	emission = 0.7,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.35, 0, -0.45 },
	alpha = { 0, 0.1, 1 },
	flipbook = false,
})
local HOT = spec("hot", {
	texture = T.dot,
	size = { 1, 0.7 },
	life = { 0.05, 0.07 },
	speed = { 0, 0 },
	rate = 40,
	emission = 1,
	brightness = 8,
	tint = WHITE_HOT,
	shades = { 0 },
	alpha = { 0, 0.5 },
})
local SMOKE_TRAIL = spec("smokeTrail", {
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
	rate = 18,
})
-- the explosion: one flipbook particle that plays once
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
local SPARKS = spec("sparks", {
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
})
local SMOKE = spec("smoke", {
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
})
-- a flame tongue licking upward
local LICK = spec("lick", {
	texture = T.flameLoop,
	size = { 1.6, 2.4, 0.6 },
	life = { 0.35, 0.55 },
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
local EMBER = spec("ember", {
	texture = T.dot,
	size = { 0.3, 0.22, 0 },
	life = { 0.7, 1.2 },
	speed = { 3, 9 },
	drag = 1.5,
	accel = Vector3.new(0, 6, 0),
	rotSpeed = { -90, 90 },
	emission = 1,
	brightness = 6,
	tint = YELLOW,
	shades = { 0.5, 0, -0.3 },
})
local PILLAR_FLAME = spec("pillarFlame", {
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
})
-- a crisp ring that races out flat along the ground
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
-- the fire sigil that spins under a telegraph or an aura (life set per use)
local SEAL = spec("seal", {
	texture = T.fireSeal,
	size = { 1.6, 2, 2.1 },
	life = { 1, 1 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = FLAT,
	rotSpeed = { 70, 70 },
	emission = 1,
	brightness = 4,
	tint = ORANGE,
	shades = { 0.4, 0.2 },
	alpha = { 0.6, 0.1, 0 },
})
local SEAL_HELD = spec("sealHeld", {
	texture = T.fireSeal,
	size = { 2.1, 2.1 },
	life = { 1.6, 1.6 },
	speed = { 0.01, 0.01 },
	spread = 0,
	orient = FLAT,
	rotSpeed = { 40, 40 },
	rate = 1.25,
	locked = true,
	emission = 1,
	brightness = 3,
	tint = ORANGE,
	shades = { 0.4, 0.2 },
	alpha = { 1, 0.3, 0.3, 1 },
})
-- the wall of Cinder Field: tall flames rising out of the crack
local WALL_FLAME = spec("wallFlame", {
	texture = T.flameLoop,
	size = { 2.2, 3.4, 1 },
	life = { 0.5, 0.8 },
	speed = { 3, 6 },
	spread = 8,
	accel = Vector3.new(0, 10, 0),
	rot = { -10, 10 },
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
})
local GROUND_FLAME = spec("groundFlame", {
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
})
local SMOKE_RISE = spec("smokeRise", {
	texture = T.smokeToon,
	size = { 1.2, 2.6, 3.6 },
	life = { 1, 1.4 },
	speed = { 5, 8 },
	spread = 10,
	drag = 1,
	rot = { 0, 360 },
	rotSpeed = { -30, 30 },
	emission = 0,
	tint = SOOT,
	shades = { 0.2, 0, -0.2 },
	alpha = { 0.4, 0.55, 1 },
	zOffset = -1,
})
-- Ember Mantle: flames standing round the rim, taller than a wall flame
local MANTLE_FLAME = spec("mantleFlame", {
	texture = T.flameLoop,
	size = { 1.4, 2.8, 0.8 },
	life = { 0.35, 0.55 },
	speed = { 4, 8 },
	spread = 10,
	accel = Vector3.new(0, 12, 0),
	rot = { -10, 10 },
	emission = 0.55,
	brightness = 2.5,
	tint = ORANGE,
	shades = { 0.45, 0, -0.5 },
	flipbook = false,
})

-- Shared moments ------------------------------------------------------------------------------------------------

local HEADROOM = 14 -- pooled emitters that must stay free before an extra layer draws
local HIT_GAP = 0.3 -- seconds between two fire bursts on one target (field ticks hit every 0.5 s per target)
local lastHit: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- A secondary layer (sparks, smoke, extra licks): only on devices that afford extras and while the shared
-- emitter pool has room, so another player's essential look is never skipped for it.
local function extra(look: Kits.Spec, cframe: CFrame, color: Color3, scale: number, amount: number)
	if Quality.extras() and Pool.spare() > HEADROOM then
		Pool.burst(look, cframe, color, scale, Quality.count(amount))
	end
end

local function rumble(at: Vector3, amount: number, range: number)
	if Space.nearMe(at, range) then
		Feel.shake(amount)
	end
end

-- A fireball bursting: white-hot pop, explosion, impact star, sparks thrown back, smoke, and a scorch if it is
-- close enough to the floor.
local function explode(at: Vector3, scale: number, direction: Vector3?)
	local back = Space.facing(at, if direction and direction.Magnitude > 0 then -direction.Unit else UP)
	Shapes.play("ball", {
		cframe = CFrame.new(at),
		from = Vector3.one * 0.6 * scale,
		to = Vector3.one * 2.2 * scale,
		color = WHITE_HOT,
		life = 0.1,
		alpha = { 0.2, 1 },
	})
	Pool.burst(BURST, CFrame.new(at), ORANGE, scale, 1)
	Pool.burst(STAR, CFrame.new(at), YELLOW, scale, 1)
	extra(SPARKS, back, YELLOW, 1, 10)
	extra(SMOKE, CFrame.new(at), SOOT, scale * 0.6, 2)
	Pool.flash(at, ORANGE, 12 * scale)
	local floor = Space.floor(at)
	if floor and (floor.position - at).Magnitude < 3 then
		Debris.mark(floor, T.scorch, 3.5 * scale, 4, nil, 0.15)
	end
end

-- Any Fire hit: flames burst on the body and embers fly off it.
local function fireHit(fx: any, _color: Color3, _kit: Kits.Kit, big: number, _technique: any): boolean?
	local now = os.clock()
	if Space.nearMe(fx.position, 90) and now - (lastHit[fx.target] or 0) >= HIT_GAP then
		lastHit[fx.target] = now
		Pool.burst(BURST, CFrame.new(fx.position), ORANGE, 0.9 * big, 1)
		extra(EMBER, CFrame.new(fx.position), YELLOW, 1, 8)
	end
	return nil -- the generic flash, shake and hitstop still play
end

-- Burning ground left behind (Flame Sweep's embers): low flames, embers and a scorch.
local function burningGround(
	_twin: Part,
	part: BasePart,
	_color: Color3,
	_kind: string,
	fresh: boolean
): { Kits.Layer }?
	local floor = if fresh then Space.floor(part.Position) else nil
	if floor then
		Debris.mark(floor, T.scorch, math.max(part.Size.Y, part.Size.Z) * 1.2, 3, nil, 0.2)
	end
	return {
		{ spec = GROUND_FLAME, rate = 9, scale = 0.9 },
		{ spec = EMBER, rate = 5, scale = 1 },
	}
end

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

-- Charging a ball of fire ---------------------------------------------------------------------------------------

type Charge = {
	parts: { Part },
	circle: Part?,
	flames: Pool.Unit?,
	embers: Pool.Unit?,
	roar: Sfx.Handle,
	connection: RBXScriptConnection,
}
local charging: { [Model]: Charge } = {}

local function stopCharge(caster: Model)
	local charge = charging[caster]
	if charge == nil then
		return
	end
	charging[caster] = nil
	charge.connection:Disconnect()
	charge.roar:stop(0.15)
	if charge.flames then
		Pool.finish(charge.flames)
	end
	if charge.embers then
		Pool.finish(charge.embers)
	end
	for _, part in charge.parts do
		part:Destroy()
	end
	if charge.circle then
		charge.circle:Destroy()
	end
end

--[[
	A ball of fire grows at `where(diameter)` while the key is held: three steps, each with a pop and a deeper roar,
	full at GROW (a white flash, then it throbs and shakes the caster's view until it is thrown). `small` / `full`:
	its diameter at the start and at full size (the server's bolt or meteor size). `circle`: the caster's own client
	shows where it would land, `circle(grown)` = the radius there.
]]
local function growBall(
	fx: any,
	where: (diameter: number) -> Vector3?,
	small: number,
	full: number,
	circle: ((grown: number) -> number)?
)
	local caster: Model = fx.caster
	stopCharge(caster)
	local mechanic = Mechanics.byId[fx.mechanic]
	local startAt = os.clock() + (if mechanic then mechanic.windup else 0.1)
	local giveUp = os.clock() + math.clamp(fx.windup, 0.2, 6) + 0.5
	local shell, core = Pool.part("ChargeShell"), Pool.part("ChargeCore")
	for _, part in { shell, core } do
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.Neon
	end
	shell.Color, core.Color = ORANGE, WHITE_HOT
	shell.Transparency, core.Transparency = 0.2, 0
	local mine = caster == Players.LocalPlayer.Character
	local ring: Part? = nil
	if circle and mine then
		local made = Pool.part("LandingCircle")
		made.Shape = Enum.PartType.Cylinder
		made.Material = Enum.Material.Neon
		made.Color = ORANGE
		made.Transparency = 0.65
		ring = made
	end
	local at0 = where(small) or Vector3.zero
	local charge: Charge = {
		parts = { shell, core },
		circle = ring,
		flames = Pool.stream(LICK, CFrame.new(at0), ORANGE, 0.5, 30),
		embers = Pool.stream(EMBER, CFrame.new(at0), YELLOW, 0.8, 14),
		roar = Sfx.loop("flame_loop", shell, { volume = 0.8 }),
		connection = nil :: any,
	}
	charging[caster] = charge
	Sfx.play("charge_up", caster.PrimaryPart or at0, { volume = 0.8 })
	local stage = 0
	local nextShake = 0
	charge.connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now > giveUp or caster.Parent == nil then
			stopCharge(caster)
			return
		end
		local grown = math.clamp((now - startAt) / GROW, 0, 1)
		-- three visible steps (0.4, 0.8, 1.2 s), eased between
		local step = math.min(math.floor(grown * 3 + 0.001), 3)
		if step > stage then
			stage = step
			local here = shell.Position
			Sfx.play("fire_ignite", here, { pitch = 0.9 + 0.15 * step })
			Pool.burst(STAR, CFrame.new(here), YELLOW, 0.5 + 0.35 * step, 1)
			extra(SPARKS, CFrame.new(here), YELLOW, 0.6, 6 + 4 * step)
			if step == 3 then
				-- full: white flash, a shockwave off the ball and a heavier roar
				if mine then
					Feel.speedLines(0.35, 0.6, YELLOW)
					Feel.zoomKick(4, 0.3)
				end
				Sfx.play("fire_whoosh", here)
				Pool.flash(here, ORANGE, 18)
				Shapes.play("ring", {
					cframe = CFrame.new(here) * CFrame.Angles(math.pi / 2, 0, 0),
					from = Vector3.new(full, 0.3, full),
					to = Vector3.new(full * 3, 0.1, full * 3),
					color = WHITE_HOT,
					life = 0.25,
					alpha = { 0, 1 },
				})
			end
		end
		local throb = if stage >= 3 then 1 + 0.08 * math.sin(now * 22) else 1
		local diameter = (small + (full - small) * (stage / 3 + (grown * 3 - stage) / 3 * 0.35)) * throb
		local at = where(diameter)
		if at == nil then
			return
		end
		shell.Size = Vector3.one * diameter
		core.Size = Vector3.one * diameter * 0.55
		local spin = CFrame.Angles(now * 3, now * 5, 0)
		shell.CFrame = CFrame.new(at) * spin
		core.CFrame = CFrame.new(at) * spin
		if charge.flames then
			charge.flames.attachment.WorldPosition = at
		end
		if charge.embers then
			charge.embers.attachment.WorldPosition = at
		end
		if mine and stage >= 3 and now >= nextShake then
			nextShake = now + 0.25
			Feel.shake(0.12)
		end
		local root = caster.PrimaryPart
		if ring and circle and root then
			local pointer = pointerGround() or root.Position
			local offset = (pointer - root.Position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > LOB_RANGE then
				pointer = root.Position + offset.Unit * LOB_RANGE
			end
			local radius = circle(grown)
			local floor = Space.ground(pointer)
			ring.Size = Vector3.new(0.15, radius * 2, radius * 2)
			ring.CFrame = CFrame.new(floor + UP * 0.12) * CFrame.Angles(0, 0, math.pi / 2)
		end
	end)
end

-- Techniques -----------------------------------------------------------------------------------------------------

local signatures: { [string]: Signature } = {}

-- The lobbed fireball's landing: an explosion, a dome of fire and a torn-up crater.
local function craterBlast(fx: any): boolean?
	local radius = fx.radius
	local at = Space.ground(fx.position)
	Sfx.play("fire_explosion_big", at)
	Sfx.play("bass_boom", at)
	Sfx.play("ground_crack", at)
	task.delay(0.3, Sfx.play, "rock_debris", at)
	explode(at + UP, radius / 3, nil)
	Shapes.play("dome", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius * 0.6, radius * 0.5, radius * 0.6),
		to = Vector3.new(radius * 2.4, radius * 1.2, radius * 2.4),
		color = ORANGE,
		life = 0.4,
		alpha = { 0.1, 1 },
	})
	Shapes.play("ring", {
		cframe = CFrame.new(at),
		base = true,
		from = Vector3.new(radius, radius * 0.5, radius),
		to = Vector3.new(radius * 3.2, 0.1, radius * 3.2),
		color = YELLOW,
		life = 0.35,
		alpha = { 0, 1 },
	})
	Pool.burst(SHOCK, CFrame.new(at), YELLOW, radius * 2, 1)
	Pool.burst(PILLAR_FLAME, CFrame.new(at), ORANGE, radius / 4, Quality.count(14))
	local floor = Space.floor(fx.position)
	if floor then
		Debris.crater(floor, radius * 0.8, 12, FIELD_LIFE)
		Debris.slabs(floor, radius * 0.9, 6, FIELD_LIFE)
		Debris.fling(floor, 10, 40, radius * 0.12)
		Debris.mark(floor, T.crack, radius * 2.2, FIELD_LIFE + 0.5, ORANGE, 0.1)
	end
	if Space.nearMe(at, 30) then
		Feel.impactFrame()
	end
	rumble(at, 1, 45)
	return true
end

-- Ember Bolt: a fireball grows in the hand (three steps, full at 1.2 s, throbbing after) while a faint circle shows
-- where a lob would land. A click throws it straight and far as a solid ball of fire (a full one goes off in a big
-- explosion); a right click lobs it close, where it smashes a burning crater.
local SMALL_BALL, FULL_BALL = 0.9 * 1.6, 3.2 * 1.6 -- the server's bolt radius x 1.6 (Projectiles' fx size)

signatures["Fire.EmberBolt"] = {
	Cast = function(fx, _color, _kit, _big)
		local caster: Model = fx.caster
		if fx.recast == true then
			return nil
		end
		growBall(
			fx,
			function(diameter)
				local hand = Space.hand(caster, false)
				local root = caster.PrimaryPart
				if hand == nil or root == nil then
					return nil
				end
				return hand + root.CFrame.LookVector * (diameter / 2 + 0.3)
			end,
			SMALL_BALL,
			FULL_BALL,
			function(grown)
				return 4 + 5 * grown -- the lob's crater (Ranged.lobFireball)
			end
		)
		return nil -- the generic pose and hand glow still play
	end,
	CastEnd = function(fx)
		stopCharge(fx.caster)
		Moves.play(fx.caster, if fx.lob == true then MoveBook.release.hurl else MoveBook.release.throw, 0)
		return nil
	end,
	Bolt = function(fx, _color, _kit, big)
		if fx.direction.Magnitude == 0 then
			return nil
		end
		local size = if type(fx.size) == "number" then fx.size else SMALL_BALL
		local power = math.clamp(size / FULL_BALL, 0.3, 1)
		Sfx.play("fireball_launch", fx.origin, { pitch = 1.15 - 0.35 * power })
		Sfx.play("fire_ignite", fx.origin, { volume = 0.7 })
		local direction = fx.direction.Unit
		Pool.burst(LICK, Space.facing(fx.origin, direction), ORANGE, (0.6 + power) * big, 6)
		Pool.burst(STAR, CFrame.new(fx.origin), YELLOW, (0.4 + power) * big, 1)
		Shapes.play("cone", {
			cframe = CFrame.lookAlong(fx.origin + direction * 1.2, -direction),
			from = Vector3.new(0.8, 0.8, 1) * (0.6 + power),
			to = Vector3.new(2.6, 2.6, 3.2) * (0.6 + power),
			color = ORANGE,
			life = 0.16,
			alpha = { 0.1, 1 },
		})
		if power > 0.9 then
			rumble(fx.origin, 0.4, 20) -- the throw of a full one kicks back
			if Space.nearMe(fx.origin, 6) then
				Feel.zoomKick(6, 0.3)
				Feel.shakeAlong(-direction, 0.6)
			end
		end
		return nil -- the generic bolt flies, dressed by `bolt` below
	end,
	bolt = {
		trailWidth = 0.35, -- a thin heat streak: the flames and smoke carry the look
		core = FLAME_BALL,
		orb = SMOKE_TRAIL,
		head = HOT,
		ball = true,
		impact = function(at, direction, _color, scale)
			Sfx.play("fire_explosion_small", at)
			explode(at, scale, direction)
			rumble(at, 0.25, 25)
		end,
	},
	-- a full fireball's explosion: a dome of fire, a shockwave and a scorched crater (a lob: the crater)
	Blast = function(fx, _color, _kit, _big)
		if fx.lob == true then
			return craterBlast(fx)
		end
		local at = fx.position
		local radius = fx.radius
		Sfx.play("fire_explosion_big", at)
		Sfx.play("bass_boom", at)
		explode(at, 2.5, nil)
		Shapes.play("dome", {
			cframe = CFrame.new(Space.ground(at)),
			base = true,
			from = Vector3.new(radius * 0.5, radius * 0.4, radius * 0.5),
			to = Vector3.new(radius * 2.2, radius * 1.4, radius * 2.2),
			color = ORANGE,
			life = 0.4,
			alpha = { 0.1, 1 },
		})
		Shapes.play("ring", {
			cframe = CFrame.new(Space.ground(at)),
			base = true,
			from = Vector3.new(radius, radius * 0.4, radius),
			to = Vector3.new(radius * 3.5, 0.1, radius * 3.5),
			color = YELLOW,
			life = 0.35,
			alpha = { 0, 1 },
		})
		Pool.burst(SHOCK, CFrame.new(Space.ground(at)), YELLOW, radius * 2, 1)
		local floor = Space.floor(at)
		if floor and (floor.position - at).Magnitude < 6 then
			Debris.crater(floor, radius * 0.5, 10, 3)
			Debris.fling(floor, 8, 35, 0.4)
			Debris.mark(floor, T.scorch, radius * 2.4, 6, nil, 0.1)
		end
		if Space.nearMe(at, 30) then
			Feel.impactFrame()
			Feel.tilt(5, 0.4)
			Feel.vignette(ORANGE, 0.5, 0.4)
		end
		rumble(at, 0.9, 40)
		return true
	end,
	-- the crater burns for its whole life (also when it streams in again)
	entity = function(_twin, part, _color, kind, fresh)
		if kind ~= "Field" then
			return nil
		end
		local roar = Sfx.loop("flame_loop", part)
		task.delay(FIELD_LIFE, roar.stop, roar)
		local floor = if fresh then Space.floor(part.Position) else nil
		if floor then
			Debris.mark(floor, T.scorch, math.max(part.Size.Y, part.Size.Z) * 1.1, FIELD_LIFE + 1, nil, 0.2)
		end
		local layers: { Kits.Layer } = {
			{ spec = GROUND_FLAME, rate = 16, scale = 1.1, at = "rim" },
			{ spec = WALL_FLAME, rate = 6, scale = 0.6 },
			{ spec = EMBER, rate = 8, scale = 1 },
			{ spec = SMOKE_RISE, rate = 2, scale = 1.2 },
		}
		return layers
	end,
	Hit = fireHit,
}

-- Flame Sweep: a spinning kick; a ring of fire rolls out all the way round to its reach, flames burst up along
-- its edge and blades of flame whirl with the body.
signatures["Fire.FlameSweep"] = {
	Slash = function(fx, _color, _kit, big)
		if fx.spin ~= true then
			return nil
		end
		local range = fx.range * big
		local center = Space.ground(fx.origin)
		local caster = fx.caster
		if typeof(caster) == "Instance" and caster:IsA("Model") then
			Moves.play(caster, MoveBook.spinKick, 0)
		end
		Sfx.play("fire_whoosh", fx.origin)
		Sfx.play("whoosh_heavy", fx.origin, { volume = 0.9 })
		task.delay(0.08, Sfx.play, "whoosh_heavy", fx.origin, { pitch = 1.2, volume = 0.6 })
		-- the whirl: two flame crescents spinning round the body, a white-hot one inside
		for index, angle in { 0, 180 } do
			Shapes.play("crescent", {
				cframe = CFrame.new(fx.origin) * CFrame.Angles(0, math.rad(angle), 0),
				from = Vector3.new(range * 0.6, 1.2, range * 0.3),
				to = Vector3.new(range * 1.9, 2, range * 0.8),
				color = if index == 1 then ORANGE else YELLOW,
				life = 0.3,
				alpha = { 0, 0.2, 1 },
				spin = -1300,
				material = Enum.Material.ForceField,
			})
		end
		Shapes.play("crescent", {
			cframe = CFrame.new(fx.origin + UP * 0.3),
			from = Vector3.new(range * 0.5, 0.4, range * 0.2),
			to = Vector3.new(range * 1.4, 0.5, range * 0.45),
			color = WHITE_HOT,
			life = 0.18,
			alpha = { 0.1, 1 },
			spin = -1600,
		})
		-- the ring of fire rolls out to the reach
		Shapes.play("ring", {
			cframe = CFrame.new(center),
			base = true,
			from = Vector3.new(2, 2.5, 2),
			to = Vector3.new(range * 2.1, 0.6, range * 2.1),
			color = ORANGE,
			life = 0.32,
			alpha = { 0, 0.3, 1 },
			ease = 4,
		})
		Pool.burst(SHOCK, CFrame.new(center), YELLOW, range * 1.4, 1)
		-- flames burst up round the edge, chasing the spin
		local points = Quality.count(12)
		for index = 1, points do
			local angle = index / points * math.pi * 2
			local point = Space.ground(fx.origin + Vector3.new(math.cos(angle), 0, math.sin(angle)) * range * 0.85)
			task.delay(0.015 * index, function()
				Pool.burst(LICK, CFrame.new(point), ORANGE, 1.1 * big, 2)
				extra(BURST, CFrame.new(point + UP), ORANGE, 0.7 * big, 1)
			end)
		end
		extra(SPARKS, CFrame.new(fx.origin), YELLOW, 1.2, 16)
		if caster == Players.LocalPlayer.Character then
			Feel.tilt(8, 0.35) -- the spin rolls the view with it
			Feel.zoomKick(5, 0.25)
		end
		local floor = Space.floor(fx.origin)
		if floor then
			Debris.mark(floor, T.scorch, range * 1.6, 3, nil, 0.25)
		end
		rumble(fx.origin, 0.45, 30)
		return true
	end,
	entity = burningGround,
	Hit = fireHit,
}

-- Cinder Rain: the caster thrusts both hands at the sky; meteors whistle down one after another onto the circle
-- they steer (Interact Rain), each a solid ball of fire that bursts in a small blast and scorches the ground.
signatures["Fire.CinderRain"] = {
	Cast = function(fx, _color, _kit, _big)
		local caster: Model = fx.caster
		local head = caster:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local windup = math.clamp(fx.windup, 0.15, 1)
			task.delay(windup, function()
				Sfx.play("fire_whoosh", head.Position)
				Pool.burst(PILLAR_FLAME, CFrame.new(head.Position + UP * 2), ORANGE, 0.6, Quality.count(8))
				Pool.flash(head.Position + UP * 6, ORANGE, 20)
			end)
		end
		return nil
	end,
	Bolt = function(fx, _color, _kit, _big)
		Sfx.play("fireball_launch", fx.origin, { pitch = 0.7, volume = 0.45 })
		return nil
	end,
	bolt = {
		trailWidth = 0.6,
		core = FLAME_BALL,
		orb = SMOKE_TRAIL,
		head = HOT,
		ball = true,
		impact = function() end, -- the server's Blast draws the landing
	},
	Blast = function(fx, _color, _kit, _big)
		local at = Space.ground(fx.position)
		Sfx.play("fire_explosion_small", at, { volume = 0.8 })
		explode(at + UP * 0.5, fx.radius / 2.5, nil)
		Pool.burst(SHOCK, CFrame.new(at), YELLOW, fx.radius * 1.6, 1)
		local floor = Space.floor(fx.position)
		if floor then
			Debris.mark(floor, T.scorch, fx.radius * 2, 5, nil, 0.15)
			if Quality.extras() then
				Debris.fling(floor, 3, 30, 0.3)
			end
		end
		rumble(at, 0.3, 30)
		return true
	end,
	Hit = fireHit,
}

-- Blazing Step (Fuse Run): the caster bursts into flame and streaks away, laying a glowing fuse with a spark
-- running along it; the recast snaps the fingers and the fuse erupts blast after blast from start to end.
type Fuse = { from: Vector3, to: Vector3, ends: number }
local fuses: { Fuse } = {}

-- The fuse that a blast at `at` belongs to, if any (it is burning out now).
local function fuseAt(at: Vector3): Fuse?
	for _, fuse in fuses do
		local along = fuse.to - fuse.from
		local t = if along.Magnitude > 0 then math.clamp((at - fuse.from):Dot(along) / along.Magnitude ^ 2, 0, 1) else 0
		if (fuse.from:Lerp(fuse.to, t) - at).Magnitude < 3 then
			return fuse
		end
	end
	return nil
end

signatures["Fire.BlazingStep"] = {
	Cast = function(fx, _color, _kit, _big)
		local caster: Model = fx.caster
		local root = caster.PrimaryPart
		if root == nil then
			return nil
		end
		if fx.recast == true then
			-- the detonation: a snap of light at the hand
			local hand = Space.hand(caster, false)
			if hand then
				Pool.burst(STAR, CFrame.new(hand), YELLOW, 0.5, 1)
			end
			return nil
		end
		local feet = Space.ground(root.Position)
		Sfx.play("fire_ignite", root.Position)
		Sfx.play("dash_whoosh", root)
		Pool.burst(BURST, CFrame.new(root.Position), ORANGE, 1.2, 1)
		Pool.burst(SHOCK, CFrame.new(feet), YELLOW, 4, 1)
		Pool.burst(LICK, CFrame.new(feet), ORANGE, 1, Quality.count(8))
		local flames = Pool.stream(LICK, CFrame.new(root.Position), ORANGE, 0.9, 60)
		local smoke = if Quality.extras() then Pool.stream(SMOKE_TRAIL, CFrame.new(root.Position), SOOT, 2, 20) else nil
		local ends = os.clock() + math.clamp(fx.windup, 0, 1) + RUN
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function()
			if os.clock() > ends or root.Parent == nil then
				connection:Disconnect()
				if flames then
					Pool.finish(flames)
				end
				if smoke then
					Pool.finish(smoke)
				end
				return
			end
			if flames then
				flames.attachment.WorldPosition = root.Position
			end
			if smoke then
				smoke.attachment.WorldPosition = root.Position
			end
		end)
		return nil -- the generic pose and hand glow still play
	end,
	-- the fuse: a glowing strip on the ground with a spark racing along it, for the whole recast window
	Beam = function(fx, _color, _kit, _big)
		if fx.telegraph ~= true then
			return nil
		end
		local from = Space.ground(fx.from)
		local to = Space.ground(fx.to)
		local along = to - from
		if along.Magnitude < 0.5 then
			return true
		end
		local seconds = if type(fx.duration) == "number" then math.clamp(fx.duration, 0.2, 8) else 2
		local right = along.Unit:Cross(UP).Unit
		local fuse: Fuse = { from = from, to = to, ends = os.clock() + seconds }
		table.insert(fuses, fuse)
		Pool.beam(
			CFrame.fromMatrix(from, along.Unit, right),
			CFrame.fromMatrix(to, along.Unit, right),
			{ texture = T.heatTrail, width = 1.6, jitter = 0, core = 0.35 },
			ORANGE,
			seconds,
			true,
			nil,
			function(unit)
				if os.clock() >= fuse.ends then
					unit.age = unit.life -- blown (or burnt out): the strip goes with it
				else
					Pool.shapeBeam(unit, 0.1 + 0.25 * math.random())
				end
			end
		)
		-- a steered fuse comes in pieces (`segment`): one crack mark each, and one hiss for the whole fuse
		local marks = if type(fx.segment) == "number" then 1 else 3
		for index = 0, marks - 1 do
			local floor = Space.floor(from:Lerp(to, (index + 0.5) / marks))
			if floor then
				Debris.mark(floor, T.crack, 3.5, seconds + 0.4, ORANGE, 0.15)
			end
		end
		local hiss = if fx.segment == nil or fx.segment == 1 then Sfx.loop("fuse_hiss", from:Lerp(to, 0.5)) else nil
		local spark = Pool.stream(SPARKS, CFrame.new(from), YELLOW, 0.6, 30)
		local embers = Pool.stream(EMBER, CFrame.new(from), YELLOW, 0.8, 12)
		local started = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function()
			local now = os.clock()
			if now >= fuse.ends then
				connection:Disconnect()
				if hiss then
					hiss:stop()
				end
				local index = table.find(fuses, fuse)
				if index then
					table.remove(fuses, index)
				end
				if spark then
					Pool.finish(spark)
				end
				if embers then
					Pool.finish(embers)
				end
				return
			end
			-- the spark runs the length of the fuse twice a second, so the line reads as "about to go"
			local at = from:Lerp(to, ((now - started) * 2) % 1) + UP * 0.3
			if spark then
				spark.attachment.WorldPosition = at
			end
			if embers then
				embers.attachment.WorldPosition = at
			end
		end)
		return true
	end,
	-- one eruption of the chain: flames burst up out of the fuse, rocks pop and the ground scorches
	Blast = function(fx, _color, _kit, big)
		if fx.reaction then
			return nil
		end
		local radius = fx.radius * big
		local at = Space.ground(fx.position)
		local fuse = fuseAt(at)
		if fuse then
			fuse.ends = os.clock()
		end
		Sfx.play("fire_explosion_small", at)
		Pool.burst(BURST, CFrame.new(at + UP * radius * 0.5), ORANGE, radius * 0.7, 1)
		Pool.burst(LICK, CFrame.new(at), ORANGE, radius * 0.4, Quality.count(4))
		Pool.burst(SHOCK, CFrame.new(at), YELLOW, radius * 1.6, 1)
		extra(SPARKS, CFrame.new(at), YELLOW, 1, 8)
		Shapes.play("ring", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 0.8, radius * 0.5, radius * 0.8),
			to = Vector3.new(radius * 2.6, radius * 0.1, radius * 2.6),
			color = ORANGE,
			life = 0.3,
			alpha = { 0.1, 1 },
		})
		Pool.flash(at + UP * 2, ORANGE, radius * 4)
		local floor = Space.floor(fx.position)
		if floor then
			Debris.mark(floor, T.scorch, radius * 2, 4, nil, 0.15)
			if Quality.extras() then
				Debris.fling(floor, 3, 30, radius * 0.15)
			end
		end
		rumble(at, 0.35, 35)
		if Space.nearMe(at, 20) then
			Feel.shakeAlong(UP, 0.35)
		end
		return true
	end,
	Hit = fireHit,
}

-- Inferno Pillar, "Second Sun" (references/fire-research: Endeavor's Prominence Burn, Rengoku's Ninth Form):
-- the caster drives a fist into the ground and glowing fissures race from it to the aim point; a braided column of
-- three flame ropes round a white core tears up 57 studs, lifting slabs; its top blooms into a white second sun
-- that hangs there. The chase after the launch is fought in silhouette against the sun, and the throw pulls the
-- sun down into the fist (Interact reads it through Fx/Sky).
local pillarCasters: { { caster: Model, at: Vector3, time: number } } = {}
local SUN_HEIGHT = 58
local SUN_LIFE = 2.6

local function pillarCaster(at: Vector3): Model?
	local now = os.clock()
	for index = #pillarCasters, 1, -1 do
		local entry = pillarCasters[index]
		if now - entry.time > 3 then
			table.remove(pillarCasters, index)
		elseif (entry.at - at).Magnitude < 8 then
			return entry.caster
		end
	end
	return nil
end

-- The second sun: a white-hot disc with an orange corona and a black ring, facing everyone, slowly turning.
local function secondSun(at: Vector3)
	local core = Pool.part("SunCore")
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	core.Color = WHITE_HOT
	local corona = Pool.part("SunCorona")
	corona.Shape = Enum.PartType.Ball
	corona.Material = Enum.Material.Neon
	corona.Color = YELLOW
	corona.Material = Enum.Material.ForceField
	corona.Transparency = 0
	local halo = Pool.part("SunHalo")
	halo.Shape = Enum.PartType.Cylinder
	halo.Material = Enum.Material.ForceField
	halo.Color = ORANGE
	halo.Transparency = 0
	local parts: { BasePart } = { core, corona, halo }
	local light = Instance.new("PointLight")
	light.Color = YELLOW
	light.Range = 60
	light.Brightness = 6
	light.Parent = core
	Sky.addSun({ at = at, ends = os.clock() + SUN_LIFE, parts = parts, color = ORANGE, used = false })
	local born = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local age = os.clock() - born
		if age > SUN_LIFE or core.Parent == nil then
			connection:Disconnect()
			for _, part in parts do
				part:Destroy()
			end
			return
		end
		-- blooms in 0.25 s with an overshoot, throbs, then shrinks away over the last 0.4 s
		local bloom = math.clamp(age / 0.25, 0, 1)
		local pop = 1 + 2.7 * (bloom - 1) ^ 3 + 1.7 * (bloom - 1) ^ 2
		local fade = math.clamp((SUN_LIFE - age) / 0.4, 0, 1)
		local size = 13 * pop * fade * (1 + 0.04 * math.sin(age * 14))
		local camera = workspace.CurrentCamera
		local facing = if camera then CFrame.lookAt(at, camera.CFrame.Position) else CFrame.new(at)
		core.Size = Vector3.one * size * 0.7
		core.CFrame = CFrame.new(at)
		corona.Size = Vector3.one * size * 0.95
		corona.CFrame = CFrame.new(at)
		halo.Size = Vector3.new(0.2, size * 1.45, size * 1.45)
		halo.CFrame = facing * CFrame.Angles(0, math.pi / 2, age * 0.8)
	end)
end

signatures["Fire.InfernoPillar"] = {
	-- the windup is the real tell (the server's ground telegraph comes only 0.1 s before the eruption), so the
	-- danger circle, sigil, cracks and licking flames show at the aim point for the whole windup
	Cast = function(fx, color, _kit, _big)
		if typeof(fx.point) ~= "Vector3" then
			return nil
		end
		local at = Space.ground(fx.point)
		local radius = PILLAR_RADIUS
		local seconds = math.clamp(fx.windup, 0.15, 3)
		Sfx.play("rumble", at, { duration = seconds + 0.3 })
		Pool.burst(Kits.shared.rim, CFrame.new(at), color, radius, 1, seconds)
		Pool.burst(SEAL, CFrame.new(at + Vector3.new(0, 0.05, 0)), ORANGE, radius, 1, seconds)
		Pool.burst(Kits.shared.inward, CFrame.new(at), ORANGE, radius, 2, seconds)
		local floor = Space.floor(fx.point)
		if floor then
			Debris.mark(floor, T.crack, radius * 2.2, seconds + 0.8, ORANGE, 0.1)
		end
		-- the fist goes into the ground and glowing fissures race from the caster to the aim point
		local caster = fx.caster
		local casterRoot = if typeof(caster) == "Instance" then caster:FindFirstChild("HumanoidRootPart") else nil
		if casterRoot and casterRoot:IsA("BasePart") then
			table.insert(pillarCasters, { caster = caster, at = at, time = os.clock() })
			local from = Space.ground(casterRoot.Position)
			local run = (at - from) * Vector3.new(1, 0, 1)
			local marks = math.clamp(math.floor(run.Magnitude / 3), 2, 10)
			for index = 1, marks do
				task.delay(seconds * 0.55 * index / marks, function()
					local point = from:Lerp(at, index / marks)
					local crack = Space.floor(point)
					if crack then
						Debris.mark(crack, T.crack, 4.5, seconds + 1, ORANGE, 0.05)
					end
					extra(EMBER, CFrame.new(point), YELLOW, 1, 3)
					Pool.burst(LICK, CFrame.new(point), ORANGE, 0.5, 1)
				end)
			end
		end
		local steps = 4
		for index = 1, steps do
			task.delay(seconds * (index - 1) / steps, function()
				for _ = 1, 3 do
					local angle = math.random() * math.pi * 2
					local point = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius * 0.9
					extra(LICK, CFrame.new(point), ORANGE, 0.5 + 0.25 * index, 2)
				end
				rumble(at, 0.06 * index, 40)
			end)
		end
		return nil -- the generic pose and hand glow still play
	end,
	Blast = function(fx, _color, _kit, big)
		if fx.reaction then
			return nil -- a reaction's ring; its burst comes from Combat.Reaction
		end
		local radius = fx.radius * big
		local at = Space.ground(fx.position)
		-- the braid: three flame ropes twisting round the white core all the way up, and the second sun on top
		for index = 0, 2 do
			Shapes.play("twister", {
				cframe = CFrame.new(at) * CFrame.Angles(0, index * math.pi * 2 / 3, 0),
				base = true,
				from = Vector3.new(radius * 1.2, radius * 2, radius * 1.2),
				to = Vector3.new(radius * 1.6, SUN_HEIGHT, radius * 1.6),
				color = if index == 1 then YELLOW else ORANGE,
				life = 0.9,
				spin = if index == 1 then -520 else 520,
				alpha = { 0.05, 0.25, 1 },
			})
		end
		task.delay(0.12, secondSun, at + UP * SUN_HEIGHT)
		local floorAt = Space.floor(fx.position)
		if floorAt then
			Debris.slabs(floorAt, radius * 1.4, 10, 5)
		end
		local caster = pillarCaster(at)
		if caster and caster == Players.LocalPlayer.Character then
			-- the caster's camera pulls back and tilts up the column to the sun (part of the move)
			local root = caster:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local back = (root.Position - at) * Vector3.new(1, 0, 1)
				local away = if back.Magnitude > 0.5 then back.Unit else Vector3.zAxis
				local side = away:Cross(UP)
				local t0 = workspace:GetServerTimeNow()
				Choreo.shot({
					{ t = 0, eye = root.Position + away * 8 + UP * 3, focus = at + UP * 6, fov = 70 },
					{ t = 0.25, eye = root.Position + away * 14 + side * 6 + UP * 2, focus = at + UP * 26, fov = 82 },
					{ t = 0.6, eye = root.Position + away * 15 + side * 7 + UP * 3, focus = at + UP * 40, fov = 84 },
				}, t0, 0.75)
			end
		end
		-- the hard anime cut only for those in it (no strobe for every bystander), softer further out
		if Space.nearMe(at, 25) and Quality.extras() then
			Feel.impactFrame(true, Space.bodiesNear(at, radius * 1.6))
			Feel.blur(12, 0.35)
		elseif Space.nearMe(at, 60) then
			Feel.impactFrame()
		end
		rumble(at, 1.4, 45)
		if Space.nearMe(at, 45) then
			Feel.zoomKick(9, 0.5)
			Feel.tilt(-6, 0.5)
			Feel.vignette(ORANGE, 0.7, 0.5)
		end
		Sfx.play("fire_explosion_big", at)
		Sfx.play("bass_boom", at)
		Sfx.play("shockwave", at)
		task.delay(0.35, Sfx.play, "rock_debris", at)
		Pool.flash(at + UP * 4, ORANGE, 24)
		-- the column: a white-hot core in an orange shell, both shooting up from the ground, and a twister round them
		Shapes.play("column", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 1.8, 1, radius * 1.8),
			to = Vector3.new(radius * 1.1, radius * 7, radius * 1.1),
			color = ORANGE,
			life = 0.6,
			alpha = { 0.35, 0.55, 1 },
			ease = 5,
		})
		Shapes.play("column", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 0.9, 1, radius * 0.9),
			to = Vector3.new(radius * 0.3, radius * 7.5, radius * 0.3),
			color = WHITE_HOT,
			life = 0.4,
			alpha = { 0.2, 0.4, 1 },
			ease = 5,
		})
		Shapes.play("twister", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 1.5, radius * 2, radius * 1.5),
			to = Vector3.new(radius * 2.6, radius * 8, radius * 2.6),
			color = YELLOW,
			life = 0.7,
			spin = 600,
			alpha = { 0, 0.2, 1 },
		})
		Shapes.play("ring", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 1.2, radius * 0.6, radius * 1.2),
			to = Vector3.new(radius * 5, radius * 0.15, radius * 5),
			color = ORANGE,
			life = 0.4,
			alpha = { 0, 1 },
		})
		Shapes.play("halo", {
			cframe = CFrame.new(at + UP * radius * 2),
			from = Vector3.new(radius * 1.5, 0.3, radius * 1.5),
			to = Vector3.new(radius * 4.5, 0.1, radius * 4.5),
			color = YELLOW,
			life = 0.3,
			alpha = { 0, 1 },
		})
		Pool.burst(SHOCK, CFrame.new(at), YELLOW, radius * 3, 1)
		Pool.burst(PILLAR_FLAME, CFrame.new(at), ORANGE, radius / 3, Quality.count(26))
		for _, height in { 0.5, 2, 3.5 } do
			Pool.burst(BURST, CFrame.new(at + UP * radius * height), ORANGE, radius * 0.7, 1)
		end
		Pool.burst(STAR, CFrame.new(at + UP * radius), YELLOW, radius * 0.8, 1)
		extra(SPARKS, CFrame.new(at), YELLOW, 1.4, 30)
		local floor = Space.floor(fx.position)
		if floor then
			Debris.crater(floor, radius * 1.1, 14, 3)
			Debris.fling(floor, 10, 40, radius * 0.18)
			Debris.mark(floor, T.scorch, radius * 3, 7, nil, 0.1)
			Debris.mark(floor, T.crack, radius * 2.6, 3, ORANGE, 0)
		end
		if Quality.extras() then
			task.delay(0.25, function()
				Pool.burst(SMOKE, CFrame.new(at + UP * radius * 1.5), SOOT, radius * 0.45, Quality.count(6))
			end)
		end
		return true
	end,
	Hit = fireHit,
}

-- Ember Mantle: the caster ignites in a burst, then stands in a ring of tall flames on a spinning fire sigil.
signatures["Fire.EmberMantle"] = {
	-- the transformation: as the fire takes the caster, their world flashes amber
	Cast = function(fx, _color, _kit, _big)
		if fx.caster ~= Players.LocalPlayer.Character then
			return nil
		end
		local windup = math.clamp(fx.windup, 0.15, 2)
		task.delay(windup, function()
			Feel.tint(ORANGE, 1.4, 0.18)
			Feel.impactFrame()
		end)
		return nil
	end,
	entity = function(_twin, part, _color, kind, fresh)
		if kind ~= "Aura" then
			return nil
		end
		local radius = math.max(part.Size.Y, part.Size.Z) / 2
		local layers: { Kits.Layer } = {
			{ spec = MANTLE_FLAME, rate = 26, scale = 1.3, at = "rim" },
			{ spec = SEAL_HELD, rate = 1.25, scale = radius, at = "point" },
			{ spec = EMBER, rate = 8, scale = 1 },
			{ spec = SMOKE_RISE, rate = 1.5, scale = 1.2 },
		}
		local crackle = Sfx.loop("crackle_loop", part)
		task.delay(4, crackle.stop, crackle) -- the aura lasts 4 s (Area.luau)
		if not fresh then
			return layers
		end
		local at = part.Position
		Sfx.play("fire_ignite", at)
		Sfx.play("shockwave", at, { volume = 0.7 })
		Pool.burst(BURST, CFrame.new(at + UP * 2), ORANGE, 2.5, 1)
		Pool.burst(SHOCK, CFrame.new(Space.ground(at)), YELLOW, radius * 1.2, 1)
		Shapes.play("dome", {
			cframe = CFrame.new(at),
			base = true,
			from = Vector3.new(radius * 0.6, radius * 0.4, radius * 0.6),
			to = Vector3.new(radius * 2.2, radius * 1.3, radius * 2.2),
			color = ORANGE,
			life = 0.35,
			alpha = { 0.2, 1 },
		})
		rumble(at, 0.3, 30)
		return layers
	end,
	Hit = fireHit,
}

return signatures
