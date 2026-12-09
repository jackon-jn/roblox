--!strict
-- Mechanic handlers (Ranged). Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled.
-- Return false to fall back to the frame's baseline behaviour in FrameRunner. See FrameRunner.Context.
-- Behaviour per technique follows docs/ABILITY-REDESIGN.md section 5; the numbers live in PARAMS below.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Parent.Core)
local Entities = require(script.Parent.Parent.Entities)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Parent.Hit)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Movement = require(script.Parent.Movement) :: any
local Projectiles = require(script.Parent.Parent.Projectiles)
local ReactionEngine = require(script.Parent.Parent.ReactionEngine)
local Status = require(script.Parent.Parent.Status)

type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

type Params = {
	speed: number?, -- studs per second (default Frames.BOLT_SPEED)
	radius: number?, -- bolt radius (default the Bolt frame's)
	range: number?,
	coef: number?, -- damage scale on the Bolt coefficient (clamp: at most 1.35 in total per cast)
	options: { [string]: any }?, -- Hit options added for this technique (push, stagger...)
	stacks: number?, -- the technique's own status stacks up to this many
	statusFor: number?, -- the applied status lasts at most this long
	split: number?, -- shards that fly on behind the first target
	reveal: number?, -- seconds the target stays revealed
	interrupt: boolean?, -- cancels the target's windup
	castTax: number?, -- seconds added to the target's next windup
}

local BOLT = Frames.byId.Bolt

local PARAMS: { [string]: Params } = {
	-- Bolt
	["Water.TidalShot"] = { speed = 60, radius = 2.5, options = { push = 3 } },
	["Earth.StoneDart"] = { speed = 70, radius = 1.3, coef = 1.15, options = { stagger = 25 } },
	["Lightning.SparkLance"] = { speed = 220, coef = 0.8 },
	["Nature.ThornSeed"] = {}, -- Entangled roots on its own (0.6 s, 0.3 s on players)
	["Blood.CrimsonDart"] = { coef = 1.25 }, -- its health cost is the technique's hpCost option
	["Poison.VenomNeedle"] = { stacks = 3 },
	["Undead.BoneDart"] = { split = 3 },
	["Beast.ScentDart"] = { reveal = 4 },
	["Mind.ThoughtSpike"] = { interrupt = true },
	["Force.KineticShot"] = { options = { push = 6 } },
	["Gravity.MassBolt"] = { statusFor = 2 },
	["Time.DelayDart"] = { castTax = 0.3 },
	["Rune.GlyphBolt"] = {},
	-- other mechanics
	["Fire.EmberBolt"] = { range = 75, speed = 95 }, -- ChargeBolt: size and damage come from the charge
	["Construct.ArcaneRivet"] = { coef = 0.4, speed = 130 }, -- x3
	["Poison.AlchemistFlask"] = { range = 30, radius = 6, coef = 0.8 },
	["Frost.IceNeedle"] = {},
	["Wind.GaleDart"] = { range = 28, speed = 70, radius = 1.4, coef = 0.6 }, -- per pass
	["Metal.IronShard"] = { coef = 0.6 }, -- per enemy, 3 enemies
	["Lightning.ChainTempest"] = { coef = 0.6 }, -- per enemy, 3 enemies
	["Sound.EchoBolt"] = { range = 60 },
	["Shadow.ShadeBolt"] = { speed = 25, radius = 1.5, range = 75 }, -- 3 s of life
	["Spirit.SoulDart"] = { speed = 80 },
	["Illusion.MirageDart"] = {},
	["Light.Sunray"] = { range = 35, coef = 1.2 }, -- over the whole channel
	["Space.RiftDart"] = { range = 60 }, -- furthest swap
}

local SPLIT_COEF = 0.35
local SPLIT_RANGE = 14
local CHAIN_RANGE = 14
local CHAIN_DELAY = 0.12
local LOB_FLIGHT = 0.7
local PUDDLE_LIFE = 4
local CHANNEL_TIME = 1.2
local CHANNEL_TICKS = 6
local CHANNEL_SLOW = 0.6
local CHANNEL_WIDTH = 3
local STACK_MEMORY = 8 -- seconds between hits before a stack count starts over (longer than the cooldown)

-- our own count of stacking statuses (Status caps most at 2): target -> status id -> { count, expiry }
local stacked: { [Model]: { [string]: { count: number, expiry: number } } } = setmetatable({}, { __mode = "k" }) :: any

local worldParams = RaycastParams.new()
worldParams.FilterType = Enum.RaycastFilterType.Exclude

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

local function rotateY(direction: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(direction)
end

local function muzzle(root: BasePart): Vector3
	return root.Position + Vector3.new(0, 1, 0)
end

local function worldFilter(character: Model)
	local ignore: { Instance } = { character, Core.entityFolder, Core.enemyFolder }
	worldParams.FilterDescendantsInstances = ignore
end

-- Everything a technique's bolt does to the enemy it hits, besides the normal hit.
local function onBoltHit(cast: Hit.Cast, target: Model, scale: number, bonus: number?)
	local params = paramsOf(cast)
	Hit.apply(cast, target, scale, bonus)
	local state = Core.state(target)
	local now = os.clock()
	local record = if cast.status then state.statuses[cast.status] else nil
	if params.stacks and cast.status and record then
		local mine = stacked[target] or {}
		stacked[target] = mine
		local entry = mine[cast.status]
		if entry == nil or entry.expiry < now then
			entry = { count = 0, expiry = 0 }
			mine[cast.status] = entry
		end
		entry.count = math.min(params.stacks, entry.count + 1)
		entry.expiry = now + STACK_MEMORY
		record.stacks = math.max(record.stacks, entry.count)
	end
	if params.statusFor and record then
		record.expiry = math.min(record.expiry, now + params.statusFor)
	end
	if params.reveal then
		Core.reveal(target, cast.player, params.reveal)
	end
	if params.interrupt then
		Core.interrupt(target)
	end
	if params.castTax then
		state.castTax = params.castTax
		state.castTaxUntil = now + 4
	end
end

type Shot = {
	direction: Vector3?,
	radius: number?,
	onEnd: ((position: Vector3) -> ())?,
	origin: Vector3?,
	scale: number?,
	speed: number?,
	range: number?,
	pierce: number?,
	phase: boolean?,
	wallBounces: number?,
	enemyBounces: number?,
	homing: number?,
	returnTo: BasePart?,
	fake: boolean?,
	ignore: { [Model]: boolean }?,
	onHit: ((target: Model, position: Vector3, index: number) -> ())?,
}

-- Fires one bolt of the cast's technique with its PARAMS; `shot` overrides the flight.
local function shoot(cast: Hit.Cast, root: BasePart, aim: Vector3, context: any, shot: Shot?)
	local params = paramsOf(cast)
	local with: Shot = shot or {}
	local origin = with.origin or muzzle(root)
	local scale = with.scale or params.coef or 1
	-- the pointer usually rests on the ground: a straight bolt aimed at that point would dive into the ground on
	-- the way, so it flies at chest height over it (at most 1.5 studs below the muzzle) and keeps going
	local target = Vector3.new(aim.X, math.max(aim.Y, origin.Y - 1.5), aim.Z)
	local direction = with.direction or (target - origin)
	Projectiles.launch({
		owner = cast.player,
		origin = origin,
		direction = direction,
		speed = with.speed or params.speed or Frames.BOLT_SPEED,
		range = with.range or params.range or BOLT.range,
		radius = with.radius or params.radius or BOLT.radius,
		pierce = with.pierce,
		color = context.kit.colorOf(cast),
		style = { domain = cast.domain, technique = cast.technique.id },
		phase = with.phase,
		wallBounces = with.wallBounces,
		enemyBounces = with.enemyBounces,
		homing = with.homing,
		returnTo = with.returnTo,
		fake = with.fake,
		ignore = with.ignore,
		onHit = with.onHit or function(target)
			onBoltHit(cast, target, scale)
		end,
		onEnd = with.onEnd,
	})
end

local handlers: { [string]: Handler } = {}

function handlers.Bolt(cast, character, root, aim, context)
	local params = paramsOf(cast)
	cast = withOptions(cast, params.options)
	local hpCost = cast.options.hpCost -- paid instead of energy (Combat charges no energy for it); never lethal
	if hpCost then
		local humanoid = Core.humanoid(character)
		if humanoid then
			local cost = hpCost * (1 - Core.mod(cast.player, "hpCost")) -- Blood Devoted pays less
			humanoid.Health = math.max(1, humanoid.Health - humanoid.MaxHealth * cost)
		end
	end
	local split = params.split
	if split == nil then
		shoot(cast, root, aim, context)
		return true
	end
	-- Bone Dart: the first hit sends shards on behind the target
	local forward = (aim - muzzle(root)).Unit
	shoot(cast, root, aim, context, {
		onHit = function(target, position)
			onBoltHit(cast, target, 1)
			for index = 1, split do
				shoot(cast, root, aim, context, {
					origin = position + forward * 2,
					direction = rotateY(forward, (index - (split + 1) / 2) * 25),
					range = SPLIT_RANGE,
					scale = SPLIT_COEF,
					ignore = { [target] = true },
				})
			end
		end,
	})
	return true
end

local GROW_TIME = 1.2 -- Ember Bolt: seconds of holding to reach full size (the client grows the ball in step)
local SMALL_RADIUS, FULL_RADIUS = 0.9, 3.2
local FULL_BLAST = 9 -- studs: a full-size fireball explodes where it ends

local LOB_RANGE = 30 -- Ember Bolt lobbed: lands at most this far (flat)
-- Leashed Sun's release beats (the client plays them from the Choreo message: Fx/Showpieces/LeashedSun)
local SPIN_TIME = 0.3 -- throw: one full hammer spin on the leash, then the ball leaves
local HOP_TIME = 0.45 -- lob: a hop with the ball overhead, then the spike
local SPIKE_FLIGHT = 0.25 -- lob: the spiked ball's flight to the ground

-- Runs `release` after the release beat, unless the caster left, died or was stopped (stunned, held) meanwhile:
-- then the ball fizzles in the hand.
local function afterBeat(cast: Hit.Cast, character: Model, seconds: number, release: (root: BasePart) -> ())
	task.delay(seconds, function()
		local root = Core.root(character)
		local player = cast.player
		if
			root
			and player.Parent
			and player.Character == character
			and Core.alive(character)
			and Core.canAct(character)
		then
			release(root)
		end
	end)
end

-- Ember Bolt lobbed (right click): the caster hops with the ball overhead (HOP_TIME, the landing circle shows
-- from the start), then spikes it down to the aim, where it bursts into a burning crater, wider the bigger it grew.
local function lobFireball(cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any, grown: number)
	local kit = context.kit
	local flat = (aim - root.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > LOB_RANGE then
		flat = flat.Unit * LOB_RANGE
	end
	worldFilter(character)
	local above = root.Position + flat + Vector3.new(0, 8, 0)
	local ground = workspace:Raycast(above, Vector3.new(0, -40, 0), worldParams)
	local landing = if ground then ground.Position else above - Vector3.new(0, 11, 0)
	local radius = 4 + 5 * grown
	local color = kit.colorOf(cast)
	local size = SMALL_RADIUS * 1.6 + 3.5 * grown
	local style = { domain = cast.domain, technique = cast.technique.id, size = size }
	Core.fx({
		kind = "Telegraph",
		position = landing,
		radius = radius,
		duration = HOP_TIME + SPIKE_FLIGHT,
		color = color,
		domain = cast.domain,
		technique = cast.technique.id,
	})
	afterBeat(cast, character, HOP_TIME, function(now)
		-- from above the head, where the hop holds the ball
		local origin = now.Position + Vector3.new(0, 4.5 + size / 2, 0)
		Projectiles.lob(origin, landing, SPIKE_FLIGHT, color, style, function(position)
			if cast.player.Parent == nil then
				return
			end
			Core.fx({
				kind = "Blast",
				position = position,
				radius = radius,
				lob = true, -- the crater, not the full-shot explosion
				color = color,
				domain = cast.domain,
				technique = cast.technique.id,
			})
			for _, enemy in ReactionEngine.enemiesNear(position, radius, nil, cast.player) do
				Hit.apply(cast, enemy, 0.5 + 0.6 * grown)
			end
			local burning = table.clone(cast)
			burning.coef = cast.coef * 0.4
			Entities.field(burning, position, radius, 3 + 2 * grown)
		end)
	end)
end

--[[
	Ember Bolt ("Leashed Sun"): a fireball grows on a flame leash round the open hand while charging (full at
	GROW_TIME, kept up to 2 s more). A click (or letting go of the key) slings it: one full spin (SPIN_TIME, the
	tell), then it flies straight and far: size, speed and damage follow the charge, and a full one explodes
	where it ends. A right click lobs it close instead: a hop, then a spike into a burning crater (lobFireball).
	The release beats are sent once (fx "Choreo"); the projectile itself leaves here, after the beat.
]]
function handlers.ChargeBolt(cast, character, root, aim, context)
	if context.phase ~= "Release" then
		return true -- growing: the client draws the ball on its leash from the Cast tell
	end
	local maxHold = Mechanics.byId.ChargeBolt.maxHold or GROW_TIME
	local grown = math.clamp(context.hold * maxHold / GROW_TIME, 0, 1)
	Core.fx({
		kind = "Choreo",
		move = "LeashedSun",
		caster = character,
		t0 = workspace:GetServerTimeNow(),
		lob = context.lob == true,
		grown = grown,
		aim = aim,
		color = context.kit.colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	if context.lob then
		lobFireball(cast, character, root, aim, context, grown)
		return true
	end
	local full = grown >= 0.98
	local radius = SMALL_RADIUS + (FULL_RADIUS - SMALL_RADIUS) * grown
	local params = paramsOf(cast)
	local direct = 0.6 + 0.75 * grown -- at most 1.35, the per-cast clamp
	local exploded: { [Model]: boolean } = {}
	afterBeat(cast, character, SPIN_TIME, function(now)
		shoot(cast, now, aim, context, {
			radius = radius,
			scale = direct,
			speed = (params.speed or Frames.BOLT_SPEED) * (1.15 - 0.3 * grown), -- a big one is heavier
			pierce = if full then 2 else 0,
			onHit = function(target)
				exploded[target] = true
				onBoltHit(withOptions(cast, { push = 4 + 8 * grown }), target, direct)
			end,
			onEnd = if full
				then function(position)
					if cast.player.Parent == nil then
						return
					end
					Core.fx({
						kind = "Blast",
						position = position,
						radius = FULL_BLAST,
						color = context.kit.colorOf(cast),
						domain = cast.domain,
						technique = cast.technique.id,
					})
					local blastCast = withOptions(cast, { push = 10 })
					for _, enemy in ReactionEngine.enemiesNear(position, FULL_BLAST, nil, cast.player) do
						if not exploded[enemy] then
							Hit.apply(blastCast, enemy, 0.7)
						end
					end
				end
				else nil,
		})
	end)
	return true
end

-- Arcane Rivet: 3 quick rivets down one line.
function handlers.BurstFire(cast, character, root, aim, context)
	local forward = aim - muzzle(root)
	for index = 0, 2 do
		task.delay(index * 0.1, function()
			if Core.alive(character) then
				shoot(cast, root, aim, context, { direction = forward })
			end
		end)
	end
	return true
end

-- Alchemist Flask: a circle shows where it lands; the splash coats enemies and leaves a puddle.
function handlers.Lob(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	local radius = params.radius or 6
	local flat = (aim - root.Position) * Vector3.new(1, 0, 1)
	local range = params.range or 30
	if flat.Magnitude > range then
		flat = flat.Unit * range
	end
	worldFilter(character)
	local above = Vector3.new(root.Position.X + flat.X, math.max(aim.Y, root.Position.Y) + 6, root.Position.Z + flat.Z)
	local ground = workspace:Raycast(above, Vector3.new(0, -60, 0), worldParams)
	local landing = if ground then ground.Position else above - Vector3.new(0, 6, 0)
	local color = kit.colorOf(cast)
	local style = { domain = cast.domain, technique = cast.technique.id }
	Core.fx({
		kind = "Telegraph",
		position = landing,
		radius = radius,
		duration = LOB_FLIGHT,
		color = color,
		domain = cast.domain,
		technique = cast.technique.id,
	})
	Projectiles.lob(muzzle(root), landing, LOB_FLIGHT, color, style, function(position)
		if cast.player.Parent == nil then
			return
		end
		Core.fx({
			kind = "Blast",
			position = position,
			radius = radius,
			color = color,
			domain = cast.domain,
			technique = cast.technique.id,
		})
		for _, enemy in ReactionEngine.enemiesNear(position, radius, nil, cast.player) do
			Hit.apply(cast, enemy, params.coef or 1)
		end
		local puddle = table.clone(cast)
		puddle.coef = cast.coef * 0.3
		Entities.field(puddle, position, radius - 1, PUDDLE_LIFE)
	end)
	return true
end

-- Ice Needle: hold to charge; a longer hold flies faster and hits harder, a full charge pierces.
function handlers.Lance(cast, _character, root, aim, context)
	if context.phase ~= "Release" then
		return true -- charging: the windup tell is the only effect
	end
	local hold = math.clamp(context.hold, 0, 1)
	shoot(cast, root, aim, context, {
		speed = Frames.BOLT_SPEED * (1 + 0.8 * hold),
		scale = 0.7 + 0.6 * hold,
		pierce = if hold >= 0.95 then 3 else 0,
		range = BOLT.range + 15 * hold,
	})
	return true
end

-- Gale Dart: flies out through enemies and comes back; both passes can hit.
function handlers.Boomerang(cast, _character, root, aim, context)
	shoot(cast, root, aim, context, { returnTo = root, pierce = 8 })
	return true
end

local function chainOn(cast: Hit.Cast, from: Model, scale: number, jumps: number, hit: { [Model]: boolean }, kit: any)
	local fromRoot = Core.root(from)
	if jumps <= 0 or fromRoot == nil then
		return
	end
	for _, other in ReactionEngine.enemiesNear(fromRoot.Position, CHAIN_RANGE, from, cast.player) do
		local otherRoot = Core.root(other)
		if otherRoot and not hit[other] then
			hit[other] = true
			Core.fx({
				kind = "Beam",
				from = fromRoot.Position,
				to = otherRoot.Position,
				color = kit.colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
			})
			onBoltHit(cast, other, scale, Hit.chainBonus(cast, other))
			task.delay(CHAIN_DELAY, chainOn, cast, other, scale, jumps - 1, hit, kit)
			return
		end
	end
end

function handlers.Ricochet(cast, _character, root, aim, context)
	local id = cast.technique.id
	local scale = paramsOf(cast).coef or 1
	if id == "Sound.EchoBolt" then
		shoot(cast, root, aim, context, { wallBounces = 2 })
	elseif id == "Lightning.ChainTempest" then
		-- the bolt lands, then lightning jumps on through 2 more enemies
		shoot(cast, root, aim, context, {
			onHit = function(target)
				onBoltHit(cast, target, scale)
				task.delay(CHAIN_DELAY, chainOn, cast, target, scale, 2, { [target] = true }, context.kit)
			end,
		})
	else
		shoot(cast, root, aim, context, { enemyBounces = 2 }) -- Iron Shard: 3 enemies
	end
	return true
end

-- Shade Bolt: a slow orb that turns toward the nearest enemy for 3 s.
function handlers.Orb(cast, _character, root, aim, context)
	shoot(cast, root, aim, context, { homing = 4 })
	return true
end

-- Soul Dart: slower, but walls do not stop it.
function handlers.Phase(cast, _character, root, aim, context)
	shoot(cast, root, aim, context, { phase = true })
	return true
end

-- Mirage Dart: two bolts leave side by side and close on the aim point; they look the same, only one is real.
function handlers.Feint(cast, _character, root, aim, context)
	local side = root.CFrame.RightVector * (if math.random() < 0.5 then 2 else -2)
	shoot(cast, root, aim, context, { origin = muzzle(root) + side })
	shoot(cast, root, aim, context, { origin = muzzle(root) - side, fake = true })
	return true
end

-- Sunray: a beam along the aim line for 1.2 s. It stops at walls, and ends early if the caster is interrupted,
-- staggered, or has a wall right in front.
function handlers.Channel(cast, character, root, aim, context)
	local params = paramsOf(cast)
	local kit = context.kit
	local range = params.range or BOLT.range
	local direction = kit.flatLook(root, aim)
	local scale = (params.coef or 1) / CHANNEL_TICKS
	local pending = { cancelled = false, technique = cast.technique.id }
	Core.pendingCasts[character] = pending -- so Core.interrupt can break the channel
	-- ponytail: Status caps a player's slow at 20%, so the doc's 40% walk needs a Status change (see report)
	Status.selfSlow(character, CHANNEL_SLOW, CHANNEL_TIME, "Channel")
	task.spawn(function()
		for _ = 1, CHANNEL_TICKS do
			if pending.cancelled or cast.player.Character ~= character or not Core.alive(character) then
				break
			end
			if not Core.canAct(character) then
				break
			end
			local origin = muzzle(root)
			worldFilter(character)
			local wall = workspace:Raycast(origin, direction * range, worldParams)
			local length = if wall then (wall.Position - origin).Magnitude else range
			if length < 3 then
				break -- line of sight is gone
			end
			Core.fx({
				kind = "Beam",
				from = origin,
				to = origin + direction * length,
				color = kit.colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
				channel = true,
			})
			local box = CFrame.lookAt(origin, origin + direction) * CFrame.new(0, 0, -length / 2)
			local parts = workspace:GetPartBoundsInBox(box, Vector3.new(CHANNEL_WIDTH, 8, length), kit.overlap)
			for _, enemy in kit.enemiesInParts(parts, cast.player) do
				Hit.apply(cast, enemy, scale)
			end
			task.wait(CHANNEL_TIME / CHANNEL_TICKS)
		end
		if Core.pendingCasts[character] == pending then
			Core.pendingCasts[character] = nil
		end
		Status.selfSlow(character, 0, 0, "Channel") -- the channel's own slow only: enemy slows stay
	end)
	return true
end

-- Rift Dart: the dart marks its target; a second press within 3 s swaps places with it.
function handlers.Swap(cast, character, root, aim, context)
	if context.phase == "Recast" then
		local target: Model? = context.recast.data.target
		context.closeRecast()
		local targetRoot = Core.root(target)
		if target == nil or targetRoot == nil or not Core.alive(target) or not Status.has(target, "Riftmarked") then
			Core.notice(cast.player, "The rift mark is gone")
			return true
		end
		local range = (paramsOf(cast).range or 60) * (1 + Core.mod(cast.player, "moveRange")) -- Space Attuned
		if Core.isBoss(target) or (targetRoot.Position - root.Position).Magnitude > range then
			Core.notice(cast.player, "Cannot swap with that target")
			return true
		end
		-- Both end points must be clear ground with no wall between them, and the caster must be standing:
		-- otherwise a swap from mid-air or over a drop would put the enemy there, or the caster behind a wall.
		if Core.airborne(character) then
			Core.notice(cast.player, "Stand on the ground to swap")
			return true
		end
		local mine, theirs = root.CFrame, targetRoot.CFrame
		local myGround = Movement.teleportPoint(character, theirs.Position, mine.Position, true)
		local theirGround = Movement.teleportPoint(character, mine.Position, theirs.Position, true)
		if myGround == nil or theirGround == nil then
			Core.notice(cast.player, "No clear ground to swap to")
			return true
		end
		for _, position in { mine.Position, theirs.Position } do
			Core.fx({
				kind = "Ring",
				position = position,
				radius = 3,
				color = context.kit.colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
			})
		end
		-- both are moved on the server (enemies are server-owned); each keeps its own facing and its own
		-- height above the ground
		local delta = theirGround - myGround
		character:PivotTo(character:GetPivot() + delta)
		target:PivotTo(target:GetPivot() - delta)
		return true
	end
	shoot(cast, root, aim, context, {
		onHit = function(target)
			onBoltHit(cast, target, 1)
			if Core.alive(target) then
				context.openRecast({ target = target })
			end
		end,
	})
	return true
end

return handlers
