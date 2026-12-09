--!strict
-- Mechanic handlers (Melee). Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled.
-- Return false to fall back to the frame's baseline behaviour in FrameRunner. See FrameRunner.Context.
-- Behaviour per technique follows docs/ABILITY-REDESIGN.md section 5; the numbers live in PARAMS below.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Parent.Core)
local Entities = require(script.Parent.Parent.Entities)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Parent.Hit)
local Kagura = require(ReplicatedStorage.Shared.Abilities.Kagura)
local Net = require(ReplicatedStorage.Shared.Net)
local Projectiles = require(script.Parent.Parent.Projectiles)
local Status = require(script.Parent.Parent.Status)

type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

type Params = {
	reach: number?, -- studs in front (default the Strike frame's range)
	width: number?, -- studs across (default twice the Strike frame's radius)
	coef: number?, -- damage scale on the Strike coefficient (clamp: at most 1.35 in total per cast)
	options: { [string]: any }?, -- Hit options added for this technique
	embers: number?, -- seconds the burning patches left by the swing stay
	chain: number?, -- arcs on to this many more enemies
	status: string?, -- extra control status on every enemy hit
	energySteal: number?, -- energy taken from the first enemy hit
	wallSlam: number?, -- stagger added when the push would drive the target into a wall
	delay: number?, -- the real hit lands this long after the visible slash
	spike: boolean?, -- a Lifted enemy caught by the swing is kicked down into the ground
}

local STRIKE = Frames.byId.Strike

local PARAMS: { [string]: Params } = {
	-- Sweep
	["Water.Wavebreak"] = { width = 10 }, -- push 8 comes from its options
	["Lightning.ArcPalm"] = { chain = 1 },
	["Light.LuminousEdge"] = { status = "Blinded" }, -- reveal comes from its options
	["Spirit.SpiritTouch"] = { energySteal = 10 },
	["Force.HammerPalm"] = { wallSlam = 30 }, -- push 6 comes from its options
	["Space.SpatialCut"] = { reach = 12, width = 2.5 },
	["Illusion.FalseEdge"] = { delay = 0.25 },
	["Blood.SiphonStrike"] = {}, -- lifesteal option
	["Time.TickStrike"] = {}, -- followup option
	["Sound.BassStrike"] = { width = 8 }, -- stagger option
	["Construct.MechanicsHammer"] = {}, -- repair option
	-- other mechanics
	["Nature.VineLash"] = { reach = 16, options = { pull = false } }, -- the hook does its own pull
	["Beast.FangRush"] = {},
	["Shadow.NightCut"] = {}, -- rearBonus option
	["Wind.RisingGust"] = { width = 5 }, -- lift option
	["Metal.SteelRend"] = {},
	["Poison.ToxicCut"] = { reach = 7 },
	["Fire.FlameSweep"] = { reach = 10, embers = 2, spike = true, options = { push = 8 } }, -- Spin
	["Earth.TectonicFist"] = {},
	["Gravity.GravityPalm"] = { reach = 4, width = 4, options = { pull = false, stagger = 30 } },
	["Mind.FocusBreak"] = { status = "Silenced" },
	["Rune.SealStrike"] = { status = "Sealed" },
}

local LUNGE_DISTANCE = 8
local LUNGE_TIME = 0.2
local LUNGE_SETTLE = 0.5 -- longest wait for the step to show up on the server
local HOOK_SPEED = 90
local HOOK_STOP = 4 -- studs in front of the caster where a hooked enemy ends up
local COMBO_COEF = { 0.4, 0.4, 0.55 } -- 1.35 in total
local COMBO_WINDOW = 1.2
local CHARGE_MAX = 1.5

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
local enemyParams = RaycastParams.new()
enemyParams.FilterType = Enum.RaycastFilterType.Include
enemyParams.FilterDescendantsInstances = { Core.enemyFolder }
table.insert(Core.fightersChanged, function()
	enemyParams.FilterDescendantsInstances = Core.targetRoots()
end)

local function paramsOf(cast: Hit.Cast): Params
	return PARAMS[cast.technique.id] or {}
end

-- The same cast with extra Hit options for this technique (marks and reaction counts stay shared).
local function withOptions(cast: Hit.Cast, extra: { [string]: any }?): Hit.Cast
	if extra == nil then
		return cast
	end
	local copy = table.clone(cast)
	copy.options = table.clone(cast.options)
	for key, value in extra do
		copy.options[key] = value
	end
	return copy
end

local function slashFx(cast: Hit.Cast, kit: any, origin: Vector3, look: Vector3, reach: number, step: number?)
	Core.fx({
		kind = "Slash",
		origin = origin,
		direction = look,
		range = reach,
		step = step, -- Combo: which of the three hits this is (1, 2 or 3)
		color = kit.colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
end

local function addEnergy(model: Model, amount: number): number
	local current = model:GetAttribute("Energy")
	if type(current) ~= "number" then
		return 0
	end
	local changed = math.clamp(current + amount, 0, 100)
	model:SetAttribute("Energy", changed)
	return changed - current
end

-- The technique's per-target extras, after the normal hit.
local function onStruck(cast: Hit.Cast, character: Model, target: Model, first: boolean, kit: any)
	local params = paramsOf(cast)
	if params.status then
		Status.apply(target, params.status, cast.player, nil, true)
	end
	if first and params.chain then
		kit.chain(cast, target, params.chain)
	end
	if first and params.energySteal then
		-- an enemy without an energy pool (NPCs) still feeds the caster
		local hasPool = type(target:GetAttribute("Energy")) == "number"
		local taken = if hasPool then -addEnergy(target, -params.energySteal) else params.energySteal
		addEnergy(character, taken)
	end
	local targetRoot = Core.root(target)
	local push = cast.options.push
	if params.wallSlam and targetRoot and type(push) == "number" then
		local away = (targetRoot.Position - cast.origin) * Vector3.new(1, 0, 1)
		if away.Magnitude > 0.1 then
			wallParams.FilterDescendantsInstances = { character, Core.entityFolder, Core.enemyFolder }
			if workspace:Raycast(targetRoot.Position, away.Unit * (push + 2), wallParams) then
				Core.addStagger(target, params.wallSlam)
				Core.popup(targetRoot.Position + Vector3.new(0, 2, 0), "Wall slam", kit.colorOf(cast))
			end
		end
	end
end

type Swing = { reach: number?, width: number?, scale: number?, limit: number?, silent: boolean?, step: number? }

--[[
	A box hit in front of the caster, nearest enemy first. Returns the enemies hit.
]]
local function strike(
	cast: Hit.Cast,
	character: Model,
	root: BasePart,
	aim: Vector3,
	kit: any,
	swing: Swing?
): { Model }
	local params = paramsOf(cast)
	local with: Swing = swing or {}
	local reach = with.reach or params.reach or STRIKE.range
	local width = with.width or params.width or STRIKE.radius * 2
	local look = kit.flatLook(root, aim)
	local center = CFrame.lookAt(root.Position, root.Position + look) * CFrame.new(0, 0, -reach / 2 - 0.5)
	if not with.silent then
		slashFx(cast, kit, root.Position, look, reach, with.step)
	end
	local found = kit.enemiesInParts(
		workspace:GetPartBoundsInBox(center, Vector3.new(width, 7, reach + 1), kit.overlap),
		cast.player
	)
	local function distance(model: Model): number
		local modelRoot = Core.root(model)
		return if modelRoot then (modelRoot.Position - root.Position).Magnitude else math.huge
	end
	table.sort(found, function(a, b)
		return distance(a) < distance(b)
	end)
	local hit = {}
	for index, enemy in found do
		if with.limit and index > with.limit then
			break
		end
		Hit.apply(cast, enemy, with.scale or params.coef or 1)
		onStruck(cast, character, enemy, index == 1, kit)
		table.insert(hit, enemy)
	end
	Entities.constructReactions(cast.domain, center.Position, reach / 2, cast.player)
	return hit
end

-- A launched enemy caught by the swing is kicked straight down into the ground.
local function spikeDown(cast: Hit.Cast, character: Model, kit: any, swept: { Model })
	for _, enemy in swept do
		local enemyRoot = Core.root(enemy)
		if enemyRoot and not Core.isBoss(enemy) and Status.has(enemy, "Lifted") and Core.airborne(enemy) then
			enemyRoot.AssemblyLinearVelocity = Vector3.new(0, -90, 0)
			local ground = kit.groundBelow(enemyRoot.Position, character)
			task.delay(math.clamp((enemyRoot.Position.Y - ground.Y) / 90, 0.05, 0.6), function()
				Core.fx({
					kind = "Slam",
					caster = character,
					target = enemy,
					position = ground,
					color = kit.colorOf(cast),
					domain = cast.domain,
				})
				if Core.alive(enemy) then
					Hit.apply(cast, enemy, 0.6)
					Core.addStagger(enemy, 30)
				end
			end)
		end
	end
end

local handlers: { [string]: Handler } = {}

function handlers.Sweep(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	cast = withOptions(cast, params.options)
	local look = kit.flatLook(root, aim)
	if cast.options.repair and Entities.repair(cast.player, root.Position + look * 4, 6, 0.25) then
		-- Mechanic's Hammer mends the caster's construct instead of hitting
		Core.fx({
			kind = "Ring",
			position = root.Position + look * 4,
			radius = 3,
			color = kit.colorOf(cast),
			domain = cast.domain,
			technique = cast.technique.id,
		})
		return true
	end
	local delay = params.delay
	if delay then
		-- False Edge: the slash everyone sees is early; the hit lands after it
		slashFx(cast, kit, root.Position, look, params.reach or STRIKE.range)
		task.delay(delay, function()
			if Core.alive(character) and Core.canAct(character) then
				cast.origin = root.Position
				strike(cast, character, root, root.Position + look, kit, { silent = true })
			end
		end)
		return true
	end
	strike(cast, character, root, aim, kit)
	return true
end

-- Vine Lash: a vine flies out and drags the first enemy it touches back to the caster.
function handlers.Hook(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	cast = withOptions(cast, params.options)
	local look = kit.flatLook(root, aim)
	local origin = root.Position - Vector3.new(0, 1, 0) -- low enough to catch short enemies
	Projectiles.launch({
		owner = cast.player,
		origin = origin,
		direction = look,
		speed = HOOK_SPEED,
		range = params.reach or 16,
		radius = 1.5,
		color = kit.colorOf(cast),
		style = { domain = cast.domain, technique = cast.technique.id },
		onHit = function(target)
			local targetRoot = Core.root(target)
			if targetRoot == nil or not Core.alive(character) then
				return
			end
			Core.fx({
				kind = "Beam",
				from = root.Position,
				to = targetRoot.Position,
				color = kit.colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
			})
			Hit.apply(cast, target)
			local offset = (root.Position - targetRoot.Position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > HOOK_STOP then
				Status.shove(target, offset.Unit * (offset.Magnitude - HOOK_STOP))
			end
		end,
	})
	return true
end

-- Fang Rush / Night Cut: step 8 studs in (stopping short of the first enemy), then hit.
function handlers.Lunge(cast, character, root, aim, context)
	local kit = context.kit
	local look = kit.flatLook(root, aim)
	local low = root.Position - Vector3.new(0, 1.5, 0) -- enemies can be shorter than the caster
	local blocked = workspace:Spherecast(low, 2, look * (LUNGE_DISTANCE + 6), enemyParams)
	local distance = if blocked then math.clamp(blocked.Distance - 4, 0, LUNGE_DISTANCE) else LUNGE_DISTANCE
	if distance > 0.5 then
		Net.fire("Combat.Move", cast.player, look, distance, LUNGE_TIME)
	end
	-- The server sees the step late (the client moves itself), so the hit lands when an enemy comes into reach,
	-- or as a whiff once the step is surely over.
	task.spawn(function()
		local deadline = os.clock() + LUNGE_TIME + LUNGE_SETTLE
		local box = Vector3.new(STRIKE.radius * 2, 7, STRIKE.range + 1)
		repeat
			task.wait()
			local center = CFrame.lookAt(root.Position, root.Position + look)
				* CFrame.new(0, 0, -STRIKE.range / 2 - 0.5)
			local reached = #kit.enemiesInParts(workspace:GetPartBoundsInBox(center, box, kit.overlap), cast.player) > 0
		until reached or os.clock() > deadline
		if Core.alive(character) and Core.canAct(character) then
			cast.origin = root.Position -- rear bonus is judged from where the lunge ended
			strike(cast, character, root, root.Position + look, kit)
		end
	end)
	return true
end

-- Rising Gust: an uppercut; its lift option throws light targets into the air.
function handlers.Launcher(cast, character, root, aim, context)
	strike(cast, character, root, aim, context.kit)
	return true
end

-- Steel Rend: three presses. The third is heavy and breaks guard (Fractured).
function handlers.Combo(cast, character, root, aim, context)
	local kit = context.kit
	local step = if context.phase == "Recast" then context.recast.step else 1
	if step < 3 then
		strike(cast, character, root, aim, kit, { scale = COMBO_COEF[step], step = step })
		if step == 1 then
			context.openRecast()
		else
			context.recast.expires = os.clock() + COMBO_WINDOW
		end
		return true
	end
	context.closeRecast()
	cast = withOptions(cast, { stagger = 25 })
	local final = { scale = COMBO_COEF[3], reach = STRIKE.range + 1, step = 3 }
	for _, enemy in strike(cast, character, root, aim, kit, final) do
		Status.apply(enemy, "Fractured", cast.player, nil, true)
	end
	return true
end

--[[
	Kagura Wheel (Flame Sweep). The heel draws a ring round the caster, then the ring blooms petal by petal: twelve
	petals light one after another, clockwise from the way the caster faces. An enemy is hit when the petal on its
	side lights (not all at once), thrown outward, and a launched one is spiked down. The ring stays where it was
	drawn. The clock is Shared.Abilities.Kagura; the client draws it (Fx/Showpieces/KaguraWheel).
]]
local EMBER_EVERY = 3 -- every third petal leaves a burning patch (four in all)

local function kaguraWheel(cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, kit: any, params: Params)
	local reach = params.reach or 7
	local origin = root.Position
	local look = kit.flatLook(root, aim)
	Core.fx({
		kind = "Choreo",
		move = "KaguraWheel",
		caster = character,
		t0 = workspace:GetServerTimeNow(),
		origin = origin,
		forward = look,
		reach = reach,
		perfect = cast.perfect == true,
		color = kit.colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	local struck: { [Model]: boolean } = {}
	local first = true
	local embers = table.clone(cast)
	embers.coef = cast.coef * 0.4
	for petal = 1, Kagura.petals do
		task.delay(Kagura.lightsAt(petal), function()
			if not Core.alive(character) then
				return -- the dancer fell: the rest of the ring never lights
			end
			-- everything still inside the ring on this petal's side (or on a side already lit, if it walked there)
			local lit = {}
			local parts = workspace:GetPartBoundsInRadius(origin, reach, kit.overlap)
			for _, enemy in kit.enemiesInParts(parts, cast.player) do
				local enemyRoot = Core.root(enemy)
				if enemyRoot and not struck[enemy] and Kagura.petalOf(origin, look, enemyRoot.Position) <= petal then
					struck[enemy] = true
					Hit.apply(cast, enemy, params.coef or 1)
					onStruck(cast, character, enemy, first, kit)
					first = false
					table.insert(lit, enemy)
				end
			end
			if params.spike then
				spikeDown(cast, character, kit, lit)
			end
			if params.embers and petal % EMBER_EVERY == 2 then
				local at = origin + Kagura.direction(look, petal) * reach * 0.6
				Entities.field(embers, kit.groundBelow(at, character), 2.5, params.embers, "Trail")
			end
			if petal == Kagura.petals then
				Entities.constructReactions(cast.domain, origin, reach, cast.player)
			end
		end)
	end
end

-- Toxic Cut: slash all around. Flame Sweep: Kagura Wheel (above).
function handlers.Spin(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	cast = withOptions(cast, params.options)
	if params.embers then
		kaguraWheel(cast, character, root, aim, kit, params)
		return true
	end
	local reach = params.reach or 7
	for quarter = 0, 3 do
		local look = CFrame.Angles(0, quarter * math.pi / 2, 0):VectorToWorldSpace(root.CFrame.LookVector)
		slashFx(cast, kit, root.Position, look * Vector3.new(1, 0, 1), reach)
	end
	local parts = workspace:GetPartBoundsInRadius(root.Position, reach, kit.overlap)
	for index, enemy in kit.enemiesInParts(parts, cast.player) do
		Hit.apply(cast, enemy, params.coef or 1)
		onStruck(cast, character, enemy, index == 1, kit)
	end
	Entities.constructReactions(cast.domain, root.Position, reach, cast.player)
	return true
end

-- Tectonic Fist: super armor while the key is held; the longer the hold, the bigger the hit.
function handlers.Charge(cast, character, root, aim, context)
	if context.phase == "Start" then
		Core.setArmor(character, "Charge", os.clock() + CHARGE_MAX + 0.1)
		-- the hold's pending cast is gone once it is released or interrupted: the armor ends with it either way
		local pending = Core.pendingCasts[character]
		task.spawn(function()
			while pending and Core.pendingCasts[character] == pending do
				task.wait(0.1)
			end
			Core.setArmor(character, "Charge", 0)
		end)
		return true
	end
	if context.phase ~= "Release" then
		return true
	end
	Core.setArmor(character, "Charge", 0)
	local hold = math.clamp(context.hold, 0, 1)
	local base = cast.options.stagger or 20
	cast = withOptions(cast, { stagger = base * (1 + 1.5 * hold) })
	strike(cast, character, root, aim, context.kit, {
		scale = 0.7 + 0.65 * hold,
		reach = STRIKE.range + 2 * hold,
		width = STRIKE.radius * 2 + 2 * hold,
	})
	return true
end

-- Gravity Palm: very short reach; drags one target in and slams it down (Weighted + stagger).
function handlers.Grab(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	cast = withOptions(cast, params.options)
	local grabbed: Model? = strike(cast, character, root, aim, kit, { limit = 1 })[1]
	local targetRoot = Core.root(grabbed)
	if grabbed == nil or targetRoot == nil then
		return true
	end
	local look = kit.flatLook(root, aim)
	local offset = (root.Position + look * 2.5 - targetRoot.Position) * Vector3.new(1, 0, 1)
	Status.shove(grabbed, offset)
	Core.fx({
		kind = "Blast",
		position = root.Position + look * 2.5,
		radius = 3,
		color = kit.colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	return true
end

-- Focus Break: cancels the target's windup and silences it.
function handlers.Interrupt(cast, character, root, aim, context)
	for _, enemy in strike(cast, character, root, aim, context.kit) do
		Core.interrupt(enemy)
	end
	return true
end

-- Seal Strike: the target cannot use movement techniques (Sealed comes from PARAMS.status).
function handlers.Seal(cast, character, root, aim, context)
	strike(cast, character, root, aim, context.kit)
	return true
end

return handlers
