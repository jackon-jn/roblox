--!strict
-- Mechanic handlers (Area): bursts (Pillar, Implode, Wave, Line, Mark, Nova, Silence, ChargeBurst, Leap), fields
-- (Zone, Barrage, Storm, Aura, Cloud, Cage) and constructs (Wall, Minion, Turret, Healer, Decoy, Clone, Mine,
-- TetherTrap, Node). Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled.
-- Return false to fall back to the frame's baseline behaviour in FrameRunner (Gates has no handler: baseline).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Core = require(script.Parent.Parent.Core)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Entities = require(script.Parent.Parent.Entities)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Parent.Hit)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Net = require(ReplicatedStorage.Shared.Net)
local Projectiles = require(script.Parent.Parent.Projectiles)
local ReactionEngine = require(script.Parent.Parent.ReactionEngine)
local Status = require(script.Parent.Parent.Status)

type Cast = Hit.Cast
type Handler = (cast: Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

local BURST = Frames.byId.Burst
local FIELD = Frames.byId.Field
local WALL = Frames.byId.Wall
local SUMMON = Frames.byId.Summon
local TRAP = Frames.byId.Trap

-- Per-technique numbers (studs, seconds, coefficients of Power). A missing key uses the mechanic's default.
local PARAMS: { [string]: { [string]: any } } = {
	-- Pillar: `delay` after the 0.8 s windup (0.9 s tell in total)
	["Fire.InfernoPillar"] = { lift = true, launch = 150 }, -- launch: studs/s up (about 57 studs high)
	["Light.Dawnfall"] = { reveal = true },
	-- Implode: pull for `delay`, then pop
	["Poison.PlagueBloom"] = { pull = 3, spreadFrom = "Toxin" },
	-- Line
	["Earth.FaultLine"] = { length = 18, width = 5, travel = 0.5 },
	["Metal.RailBurst"] = { length = 40, width = 3, delay = 0.6 },
	["Wind.PressureBreak"] = { length = 20, width = 7, disperse = true },
	-- Mark
	["Shadow.MidnightEcho"] = { target = true },
	-- Nova
	["Mind.PsycheBreak"] = { staggerVs = "Disoriented", stagger = 40 },
	["Beast.TerritorialHowl"] = { flee = 2 },
	-- Zone
	["Water.RainCircle"] = { regen = 0.03 },
	["Blood.PulsePool"] = { drain = 0.03 },
	["Undead.GraveRing"] = { empower = 0.25 },
	["Rune.GrandInscription"] = { detonate = 0.6 },
	-- Cloud
	["Poison.Miasma"] = { from = 3, to = 7, over = 4 },
	-- Wall
	["Earth.Rampart"] = { rise = true },
	["Undead.BoneBarricade"] = { spikes = 0.2 },
	["Force.VectorWall"] = { reflect = true },
	-- Summons
	["Beast.PackCall"] = { prefer = "Hunted" },
	["Nature.BloomingMend"] = { summon = "Heal", life = 6, heal = 0.8 / 6 },
	-- Mine
	["Rune.TriggerSigil"] = { hidden = true },
	["Construct.Tripwire"] = { line = 10, root = 1 },
}

local PILLAR_DELAY = 0.1
local LEAP_TIME = 0.6
local IMPLODE_DELAY = 0.4
local WAVE_REACH = 20
local WAVE_TIME = 1
local WAVE_BAND = 3
local WAVE_STEP = 1 / 15 -- seconds between ring checks: the ring moves 1.3 studs per check, inside the band
local NOVA_RADIUS = 9
local CHARGE_RADIUS = { 5, 10 } -- no hold .. full hold
local CHARGE_COEF = { 0.6, 1.3 }
local CAGE_RADIUS = 7
local CAGE_SEGMENTS = 10
local CAGE_TIME = 1.5
local STORM_SPEED = 16 -- walking pace
local TETHER_RANGE = 10
local TETHER_TIME = 2
local CLONE_PERIOD = 1.5
local CLONE_COEF = 0.3
local PLAYER_ROOT = 0.3

local function params(cast: Cast): { [string]: any }
	return PARAMS[cast.technique.id] or {}
end

local function fx(cast: Cast, kind: string, fields: { [string]: any })
	fields.kind = kind
	fields.color = Domains.byId[cast.domain].color
	fields.domain = cast.domain
	fields.technique = cast.technique.id
	Core.fx(fields)
end

local enemies = Entities.enemiesIn -- enemies standing in a circle on the ground, nearest first

--[[
	The same cast (same id, same reaction budget) with another coefficient, origin or options (false removes one).
]]
local function variant(cast: Cast, coef: number?, origin: Vector3?, optionChanges: { [string]: any }?): Cast
	local copy = table.clone(cast)
	copy.coef = coef or cast.coef
	copy.origin = origin or cast.origin
	if optionChanges then
		local options = table.clone(cast.options)
		for key, value in optionChanges do
			options[key] = if value == false then nil else value
		end
		copy.options = options
	end
	return copy
end

-- Runs later only if the caster is still there and alive (a dead caster's delayed hits never land).
local function after(delay: number, cast: Cast, character: Model, callback: () -> ())
	task.delay(delay, function()
		if cast.player.Parent and Core.alive(character) then
			callback()
		end
	end)
end

-- An entity `act` that runs `callback` every `period` seconds (first run now, or after one period).
local function every(period: number, immediate: boolean, callback: (entity: Entities.Entity, now: number) -> ())
	local nextAt = if immediate then 0 else os.clock() + period
	return function(entity: Entities.Entity, now: number)
		if now >= nextAt then
			nextAt = now + period
			callback(entity, now)
		end
	end
end

local function flat(vector: Vector3): Vector3
	return vector * Vector3.new(1, 0, 1)
end

-- Moves a hostile model a short way: NPCs are shoved, players get a Combat.Move, bosses do not move.
local function displace(target: Model, displacement: Vector3)
	if displacement.Magnitude < 0.1 then
		return
	end
	local player = Players:GetPlayerFromCharacter(target)
	if player then
		if not Core.armored(target) then
			Net.fire("Combat.Move", player, displacement.Unit, displacement.Magnitude, 0.2)
		end
	else
		Status.shove(target, displacement)
	end
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

--[[
	True if a model stands on the ground. A jumping target is not grounded, so a Wave misses it.
]]
local function grounded(model: Model): boolean
	local humanoid = Core.humanoid(model)
	local root = Core.root(model)
	if humanoid == nil or root == nil or humanoid.FloorMaterial ~= Enum.Material.Air then
		return true
	end
	-- anchored models (training dummies) always report Air: look for ground right under the feet instead
	groundParams.FilterDescendantsInstances = { model, Core.entityFolder }
	local reach = root.Size.Y / 2 + humanoid.HipHeight + 1.5
	return workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), groundParams) ~= nil
end

local handlers: { [string]: Handler } = {}

-- Bursts ------------------------------------------------------------------------------------------------------

handlers.Pillar = function(cast, character, _root, aim, context)
	local p = params(cast)
	local radius = p.radius or BURST.radius
	fx(cast, "Telegraph", { position = aim, radius = radius, duration = PILLAR_DELAY })
	after(PILLAR_DELAY, cast, character, function()
		local inside = enemies(aim, radius, cast.player)
		context.kit.burst(cast, aim, radius)
		for _, enemy in inside do
			if p.lift then
				Status.apply(enemy, "Lifted", cast.player, nil, true)
			end
			if p.launch then
				Status.launch(enemy, cast.player, p.launch)
			end
			if p.reveal then
				Core.reveal(enemy, cast.player)
			end
		end
	end)
	return true
end

handlers.Implode = function(cast, character, _root, aim, context)
	local p = params(cast)
	local radius = BURST.radius
	local pull = (cast.options.pull or p.pull or 4) * (1 + Core.mod(cast.player, "displacement"))
	fx(cast, "Telegraph", { position = aim, radius = radius, duration = IMPLODE_DELAY, pull = true })
	for _, enemy in enemies(aim, radius + 4, cast.player) do
		local enemyRoot = Core.root(enemy)
		if enemyRoot then
			local offset = flat(aim - enemyRoot.Position)
			if Core.isBoss(enemy) then
				Status.slowFor(enemy, 0.2, 1)
			elseif offset.Magnitude > 0.1 then
				displace(enemy, offset.Unit * math.min(pull, offset.Magnitude))
			end
		end
	end
	after(IMPLODE_DELAY, cast, character, function()
		local carriers = {}
		if p.spreadFrom then
			for _, enemy in enemies(aim, radius, cast.player) do
				if Status.has(enemy, p.spreadFrom) then
					table.insert(carriers, enemy)
				end
			end
		end
		context.kit.burst(variant(cast, nil, aim, { pull = false, spread = false }), aim, radius)
		for _, carrier in carriers do
			local carrierRoot = Core.root(carrier)
			if carrierRoot and cast.status then
				for index, other in ReactionEngine.enemiesNear(carrierRoot.Position, 10, carrier, cast.player) do
					if index > (cast.options.spread or 2) then
						break
					end
					Status.apply(other, cast.status, cast.player, nil, true)
				end
			end
		end
	end)
	return true
end

handlers.Wave = function(cast, character, root, _aim, context)
	local center = context.kit.groundBelow(root.Position, character)
	local wave = variant(cast, nil, center)
	fx(cast, "Ring", { position = center, radius = WAVE_REACH, duration = WAVE_TIME, grow = true })
	local passed: { [Model]: boolean } = {}
	local started = os.clock()
	task.spawn(function()
		repeat
			local progress = math.min((os.clock() - started) / WAVE_TIME, 1)
			local reach = WAVE_REACH * progress
			for _, enemy in enemies(center, reach, cast.player) do
				if not passed[enemy] then
					passed[enemy] = true
					local enemyRoot = Core.root(enemy) :: BasePart
					-- only the ring's front hits, and only targets standing on the ground when it passes
					if flat(enemyRoot.Position - center).Magnitude >= reach - WAVE_BAND and grounded(enemy) then
						Hit.apply(wave, enemy)
					end
				end
			end
			task.wait(WAVE_STEP)
		until progress >= 1 or not Core.alive(character)
	end)
	Entities.constructReactions(cast.domain, center, WAVE_REACH, cast.player)
	return true
end

handlers.Line = function(cast, character, root, aim, context)
	local p = params(cast)
	local kit = context.kit
	local length, width = p.length or 18, p.width or 5
	local look: Vector3 = kit.flatLook(root, aim)
	local start = root.Position
	local finish = start + look * length
	local steps = if p.travel then math.ceil(length / 3) else 1
	local segment = length / steps
	local struck: { [Model]: boolean } = {}

	local function fire()
		if not p.travel then
			fx(cast, "Beam", { from = start, to = finish, width = width })
		end
		for step = 1, steps do
			local center = CFrame.lookAt(start, finish) * CFrame.new(0, 0, -segment * (step - 0.5))
			local parts = workspace:GetPartBoundsInBox(center, Vector3.new(width, 8, segment), kit.overlap)
			for _, enemy in kit.enemiesInParts(parts, cast.player) do
				if not struck[enemy] then
					struck[enemy] = true
					Hit.apply(cast, enemy)
				end
			end
			if p.disperse then
				Entities.disperse(center.Position, width / 2)
			end
			Entities.constructReactions(cast.domain, center.Position, segment / 2, cast.player)
			if p.travel then
				local ground = kit.groundBelow(center.Position, character)
				fx(cast, "Blast", { position = ground, radius = width / 2 })
				task.wait(p.travel / steps)
			end
		end
	end

	if p.delay then
		-- the aim line: direction is locked now, the rail fires after the delay
		fx(cast, "Beam", { from = start, to = finish, width = 0.3, duration = p.delay, telegraph = true })
		after(p.delay, cast, character, fire)
	else
		task.spawn(fire)
	end
	return true
end

handlers.Mark = function(cast, character, _root, aim, context)
	local p = params(cast)
	local delay = cast.options.delayed or 0.8
	if not p.target then
		fx(cast, "Telegraph", { position = aim, radius = BURST.radius, duration = delay })
		after(delay, cast, character, function()
			context.kit.burst(Hit.delayed(variant(cast, nil, aim)), aim, BURST.radius)
		end)
		return true
	end
	local target: Model? = enemies(aim, 8, cast.player)[1]
	local targetRoot = Core.root(target)
	if target == nil or targetRoot == nil then
		fx(cast, "Ring", { position = aim, radius = 2 }) -- whiff: nothing to mark
		return true
	end
	if cast.status then
		cast.marked[target] = true
		Status.apply(target, cast.status, cast.player, Core.debuffBonus[cast.player], false)
	end
	fx(cast, "Telegraph", { position = targetRoot.Position, radius = 3, duration = delay, target = target })
	after(delay, cast, character, function()
		local victimRoot = Core.root(target)
		if victimRoot == nil or not Core.alive(target) then
			return
		end
		local facing = victimRoot.CFrame.LookVector
		local behind = victimRoot.Position - facing * 3
		fx(cast, "Slash", { origin = behind, direction = facing, range = 4 })
		Hit.apply(Hit.delayed(variant(cast, nil, behind)), target)
	end)
	return true
end

handlers.Nova = function(cast, character, root, _aim, context)
	local p = params(cast)
	local kit = context.kit
	local center = kit.groundBelow(root.Position, character)
	local radius = p.radius or NOVA_RADIUS
	local inside = enemies(center, radius, cast.player)
	local bonusStagger = {}
	for _, enemy in inside do
		if p.staggerVs and Status.has(enemy, p.staggerVs) then
			table.insert(bonusStagger, enemy)
		end
	end
	kit.burst(cast, center, radius)
	for _, enemy in bonusStagger do
		Core.addStagger(enemy, p.stagger)
	end
	if p.flee then
		for _, enemy in inside do
			if Players:GetPlayerFromCharacter(enemy) then
				Status.slowFor(enemy, 0.2, p.flee)
			else
				Core.state(enemy).disruptUntil = os.clock() + p.flee -- NPCs lose their target
			end
		end
	end
	local stamina = cast.options.allyStamina
	if stamina then
		for _, ally in kit.allies(center, radius) do
			local current = ally:GetAttribute("Stamina")
			if type(current) == "number" then
				ally:SetAttribute("Stamina", math.min(100, current + stamina))
			end
		end
	end
	return true
end

handlers.Silence = function(cast, character, _root, aim, context)
	local radius = BURST.radius
	fx(cast, "Telegraph", { position = aim, radius = radius, duration = PILLAR_DELAY })
	after(PILLAR_DELAY, cast, character, function()
		local inside = enemies(aim, radius, cast.player)
		context.kit.burst(variant(cast, nil, aim), aim, radius)
		for _, enemy in inside do
			Core.interrupt(enemy)
			Status.apply(enemy, "Silenced", cast.player, nil, true)
		end
	end)
	return true
end

handlers.ChargeBurst = function(cast, character, root, _aim, context)
	local kit = context.kit
	if context.phase == "Start" then
		fx(cast, "Telegraph", {
			position = kit.groundBelow(root.Position, character),
			radius = CHARGE_RADIUS[2],
			duration = 1.5,
			caster = character,
			grow = true,
		})
	elseif context.phase == "Release" then
		local hold = context.hold
		local radius = CHARGE_RADIUS[1] + (CHARGE_RADIUS[2] - CHARGE_RADIUS[1]) * hold
		local scale = CHARGE_COEF[1] + (CHARGE_COEF[2] - CHARGE_COEF[1]) * hold
		local center = kit.groundBelow(root.Position, character)
		-- a full charge is 1.3x the base: the part above 1 goes through the clamped hit bonus
		kit.burst(Hit.scaled(variant(cast, nil, center), scale), center, radius)
	end
	return true
end

handlers.Leap = function(cast, character, root, aim, context)
	local kit = context.kit
	local radius = BURST.radius - 1
	local offset = flat(aim - root.Position)
	fx(cast, "Telegraph", { position = aim, radius = radius, duration = LEAP_TIME })
	if offset.Magnitude > 1 then
		Net.fire("Combat.Move", cast.player, offset.Unit, offset.Magnitude, LEAP_TIME)
	end
	-- The burst lands on the telegraphed point, not where the server sees the caster: the caster's client does
	-- the leap; the burst lands at the aim point.
	after(LEAP_TIME + 0.1, cast, character, function() -- at the aim, just after the caster lands on screen
		kit.burst(variant(cast, nil, aim), aim, radius)
	end)
	return true
end

-- Fields ------------------------------------------------------------------------------------------------------

handlers.Zone = function(cast, character, _root, aim, _context)
	local p = params(cast)
	local options = cast.options
	local radius, life = FIELD.radius, FIELD.life
	local power = Core.power(cast.player)
	-- origin = the centre, so a pull option pulls toward the middle of the zone on every tick
	local zone = variant(cast, nil, aim, { decoy = false, slowProjectiles = p.slowProjectiles or false })
	local field = Entities.field(zone, aim, radius, life)
	field.empower = p.empower
	if options.decoy then
		Entities.decoy(cast.player, aim + Vector3.new(2, 2.5, 0), life)
		Entities.decoy(cast.player, aim + Vector3.new(-2, 2.5, 0), life)
	end
	if p.regen then
		field.act = every(1, true, function(entity)
			local at = entity.part.Position
			Entities.douse(at, radius)
			for _, enemy in enemies(at, radius, cast.player) do
				Status.consume(enemy, "Scorch")
			end
			for _, player in Players:GetPlayers() do
				local ally = player.Character
				local allyRoot = Core.root(ally)
				if ally and allyRoot and (allyRoot.Position - at).Magnitude <= radius then
					Status.consume(ally, "Scorch")
					Core.heal(ally, p.regen * power, cast.player)
				end
			end
		end)
	elseif p.drain then
		field.act = every(1, true, function(entity)
			local count = math.min(#enemies(entity.part.Position, radius, cast.player), 3)
			if count > 0 and Core.alive(character) then
				Core.heal(character, p.drain * power * count, cast.player)
			end
		end)
	end
	if p.detonate then
		field.onExpire = function(entity)
			for _, enemy in enemies(entity.part.Position, radius, cast.player) do
				local enemyRoot = Core.root(enemy)
				if enemyRoot and Status.consume(enemy, "Inscribed") then
					fx(cast, "Blast", { position = enemyRoot.Position, radius = 3 })
					-- a Reaction hit, so it counts against the reaction damage cap per target
					Core.damage(
						enemy,
						{ source = cast.player, kind = "Reaction", coef = p.detonate, domain = cast.domain }
					)
				end
			end
		end
	end
	return true
end

local HORDE_SLOTS = 0.375 -- 5 x 0.375 = 1.875 summon slots (exact in binary, so the cap of 2 keeps all five)
local RAIN_TIME = 5 -- the storm; then the ring collapses into the finale
local RAIN_EVERY = 0.2 -- seconds between two steps of the circle (and two meteors)
local RAIN_OPEN = 0.8 -- the flare climbs and the ring opens before the first meteor leaves it
local RAIN_RADIUS = 6 -- meteors land at random inside this circle
local RAIN_SPEED = 22 -- studs/s the circle moves toward the caster's pointer
local RAIN_REACH = 35 -- the circle stays this close to the caster
local RAIN_FALL = 0.6 -- seconds a meteor falls (its shadow shrinks on the ground for this long: the tell)
local RAIN_HEIGHT = 80 -- the burning ring hangs this high over the circle
local METEOR = 3.2 -- a meteor's blast radius
local FINALE_FALL = 0.8 -- the last large meteor's fall
local FINALE_RADIUS = 7 -- and its blast radius
local FINALE_SHARE = 0.25 -- of the cast's whole damage (coef x 1.6, as before the finale existed)
local RAIN_STEPS = math.floor(RAIN_TIME / RAIN_EVERY + 0.5)
-- A step drops a meteor if it is after the opening and the meteor still lands before the finale starts.
local function rainDrops(step: number): boolean
	local age = step * RAIN_EVERY
	return age > RAIN_OPEN - 1e-3 and age < RAIN_TIME - RAIN_FALL + 1e-3
end
local RAIN_METEORS = 0
for step = 1, RAIN_STEPS do
	RAIN_METEORS += if rainDrops(step) then 1 else 0
end
local rainParams = RaycastParams.new()
rainParams.FilterType = Enum.RaycastFilterType.Exclude

--[[
	Cinder Rain, "Skybrand": a flare climbs and brands a burning ring into the sky (RAIN_OPEN); meteors then fall
	from it onto a circle until RAIN_TIME; then the ring collapses into one large last meteor on the circle's last
	spot. The circle chases the pointer the caster's client streams (Combat.Aim, stored in
	Core.state(character).aim), at most RAIN_SPEED and never further than RAIN_REACH from them, so the caster steers
	the storm onto enemies while they keep fighting.

	The clients draw it from "Choreo" events (Fx/Showpieces/Skybrand): Skybrand (the opening), SkybrandDrop (every
	step: where the circle is now and, if a meteor left, where and when it lands), SkybrandFinale, SkybrandEnd (the
	caster died: no finale). Every landing is timed here; the events carry the server time and the fall.
]]
handlers.Barrage = function(cast, character, _root, aim, _context)
	local state = Core.state(character)
	state.aim = aim
	local center = aim
	local color = Domains.byId[cast.domain].color
	local function show(move: string, fields: { [string]: any })
		fields.move = move
		fields.caster = character
		fields.t0 = workspace:GetServerTimeNow()
		fx(cast, "Choreo", fields)
	end
	-- the caster's own pointer ring and aim stream (Interact Rain)
	Core.fx({
		kind = "Rain",
		caster = character,
		seconds = RAIN_TIME,
		radius = RAIN_RADIUS,
		reach = RAIN_REACH,
		color = color,
		domain = cast.domain,
		technique = cast.technique.id,
	})
	show("Skybrand", {
		center = center,
		radius = RAIN_RADIUS,
		height = RAIN_HEIGHT,
		opens = RAIN_OPEN,
		seconds = RAIN_TIME,
	})
	local total = cast.coef * 1.6
	local meteor = Entities.tickCast(cast, total * (1 - FINALE_SHARE) / RAIN_METEORS, "Direct")
	local finale = Entities.tickCast(cast, total * FINALE_SHARE, "Direct")
	local function groundUnder(position: Vector3, feet: number): Vector3?
		rainParams.FilterDescendantsInstances = { character, Core.entityFolder, Core.enemyFolder }
		local over = Vector3.new(position.X, feet + 30, position.Z)
		local hit = workspace:Raycast(over, Vector3.new(0, -90, 0), rainParams)
		return if hit then hit.Position else nil
	end
	task.spawn(function()
		local started = os.clock()
		local feet = center.Y -- the caster's height when last seen: the ground search starts from it
		for step = 1, RAIN_STEPS do
			task.wait(started + step * RAIN_EVERY - os.clock()) -- on the clock, so the steps do not drift
			local here = Core.root(character)
			if here == nil or not Core.alive(character) or cast.player.Parent == nil then
				state.aim = nil
				show("SkybrandEnd", {})
				return
			end
			feet = here.Position.Y
			local move = flat((state.aim or center) - center)
			if move.Magnitude > RAIN_SPEED * RAIN_EVERY then
				move = move.Unit * RAIN_SPEED * RAIN_EVERY
			end
			center += move
			local away = flat(center - here.Position)
			if away.Magnitude > RAIN_REACH then
				center = here.Position + away.Unit * RAIN_REACH
			end
			center = groundUnder(center, feet) or center
			local angle, distance = math.random() * 2 * math.pi, math.sqrt(math.random()) * RAIN_RADIUS
			local spot = if rainDrops(step)
				then groundUnder(center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance), feet)
				else nil
			if spot == nil then
				show("SkybrandDrop", { center = center })
				continue
			end
			-- it leaves the ring a little off the vertical, so the streaks are not all parallel
			local from = center + Vector3.new(math.random(-13, 13), RAIN_HEIGHT, math.random(-13, 13))
			show("SkybrandDrop", { center = center, spot = spot, from = from, fall = RAIN_FALL, radius = METEOR })
			task.delay(RAIN_FALL, function()
				for _, enemy in enemies(spot, METEOR, cast.player) do
					Hit.apply(meteor, enemy)
				end
			end)
		end
		state.aim = nil
		-- the finale: the ring falls in on itself and comes down as one large meteor where the circle ended
		local spot = groundUnder(center, feet) or center
		show("SkybrandFinale", { center = center, spot = spot, fall = FINALE_FALL, radius = FINALE_RADIUS })
		task.delay(FINALE_FALL, function()
			for _, enemy in enemies(spot, FINALE_RADIUS, cast.player) do
				Hit.apply(finale, enemy)
			end
		end)
	end)
	return true
end

handlers.Storm = function(cast, character, root, aim, context)
	local kit = context.kit
	local radius = FIELD.radius - 1
	local start = kit.groundBelow(root.Position + kit.flatLook(root, aim) * 4, character)
	local storm = Entities.field(variant(cast, nil, start, { push = false }), start, radius, FIELD.life)
	local tickCoef = cast.coef / FIELD.life * 0.5
	storm.part:SetAttribute("EntityKind", "Storm")
	storm.cast = nil -- it moves: it ticks itself twice a second so a target in its path is always hit
	local last = os.clock()
	local strength = 2 * (1 + Core.mod(cast.player, "displacement"))
	local pull = every(0.5, true, function(entity)
		local at = entity.part.Position
		local tick = Entities.tickCast(variant(cast, nil, at, { push = false }), tickCoef, "Direct")
		for _, enemy in enemies(at, radius + 3, cast.player) do
			local enemyRoot = Core.root(enemy)
			if enemyRoot == nil then
				continue
			end
			local offset = flat(at - enemyRoot.Position)
			if offset.Magnitude <= radius then
				Hit.apply(tick, enemy)
			end
			if not Core.isBoss(enemy) then -- only light enemies are pulled
				if offset.Magnitude > 0.1 then
					displace(enemy, offset.Unit * math.min(strength, offset.Magnitude))
				end
			end
		end
	end)
	storm.act = function(entity, now)
		local offset = flat(aim - entity.part.Position)
		local travel = math.min(STORM_SPEED * (now - last), offset.Magnitude)
		last = now
		if travel > 0.01 then
			entity.part.CFrame += offset.Unit * travel
		end
		pull(entity, now)
	end
	return true
end

--[[
	Aura (Ember Mantle, shown as Char Mantle): for MANTLE_LIFE seconds a field that follows the caster burns
	enemies near them, and their basic string carries the domain (FrameRunner.basic reads the Mantle attribute).
	When it ends, the outline sheds as a small nova that pushes close enemies away.
]]
local MANTLE_LIFE = 4
local MANTLE_NOVA = { radius = 7, push = 4 } -- studs
handlers.Aura = function(cast, character, root, _aim, context)
	local kit = context.kit
	local start = kit.groundBelow(root.Position, character)
	local aura = Entities.field(variant(cast, nil, nil, { reflect = false }), start, FIELD.radius, MANTLE_LIFE)
	aura.part:SetAttribute("EntityKind", "Aura")
	-- while it burns, the caster's basic string carries the domain (FrameRunner.basic)
	local mark = os.clock()
	character:SetAttribute("Mantle", cast.domain)
	character:SetAttribute("MantleAt", mark)
	-- every client plays the ignition, the mantle and its end on this clock (Fx/Showpieces/CharMantle)
	Core.fx({
		kind = "Choreo",
		move = "CharMantle",
		t0 = workspace:GetServerTimeNow(),
		caster = character,
		life = MANTLE_LIFE,
	})
	task.delay(MANTLE_LIFE, function()
		if character:GetAttribute("MantleAt") ~= mark then
			return -- cast again meanwhile: that mantle ends itself
		end
		character:SetAttribute("Mantle", nil)
		local current = Core.root(character)
		if current == nil or cast.player.Parent == nil or not Core.alive(character) then
			return
		end
		-- the nova: enemies of the caster (PvP opponents included) are pushed straight away from them
		for _, enemy in enemies(current.Position, MANTLE_NOVA.radius, cast.player) do
			local enemyRoot = Core.root(enemy)
			local away = if enemyRoot then flat(enemyRoot.Position - current.Position) else Vector3.zero
			if away.Magnitude > 0.05 then
				Status.shove(enemy, away.Unit * MANTLE_NOVA.push)
			end
		end
	end)
	aura.act = function(entity)
		local current = Core.root(character)
		if current then
			entity.part.CFrame = entity.part.CFrame.Rotation + kit.groundBelow(current.Position, character)
		end
	end
	return true
end

handlers.Cloud = function(cast, _character, _root, aim, _context)
	local p = params(cast)
	local cloud = Entities.field(cast, aim, p.from or FIELD.radius, FIELD.life)
	if p.from then
		cloud.act = function(entity, now)
			local grown = math.min((now - entity.created) / p.over, 1)
			local radius = p.from + (p.to - p.from) * grown
			entity.radius = radius
			entity.part.Size = Vector3.new(radius * 2, radius * 1.2, radius * 2)
		end
	end
	return true
end

handlers.Cage = function(cast, _character, _root, aim, _context)
	-- the floor chills (and freezes Wet enemies through the normal Frost hit); the ring keeps them in
	local floor = Entities.field(variant(cast, nil, aim), aim, CAGE_RADIUS - 0.5, CAGE_TIME)
	local color = Domains.byId[cast.domain].color
	local health = 0.3 * Core.power(cast.player)
	local width = 2 * CAGE_RADIUS * math.tan(math.pi / CAGE_SEGMENTS) + 0.4
	for index = 1, CAGE_SEGMENTS do
		local angle = index / CAGE_SEGMENTS * math.pi * 2
		local at = aim + Vector3.new(math.cos(angle) * CAGE_RADIUS, 3.5, math.sin(angle) * CAGE_RADIUS)
		local cframe = CFrame.lookAt(at, Vector3.new(aim.X, at.Y, aim.Z))
		local part = Entities.makePart(Enum.PartType.Block, Vector3.new(width, 7, 1), cframe, color, 0.3)
		part.Material = Enum.Material.Glass
		part.CanCollide = true
		Entities.spawn("Segment", cast.player, part, CAGE_TIME, cast.domain, 0, health)
	end
	floor.part:SetAttribute("EntityKind", "Cage")
	fx(cast, "Ring", { position = aim, radius = CAGE_RADIUS, duration = CAGE_TIME })
	return true
end

-- Constructs --------------------------------------------------------------------------------------------------

handlers.Wall = function(cast, character, root, aim, context)
	local p = params(cast)
	local kit = context.kit
	local look: Vector3 = kit.flatLook(root, aim)
	local tooClose = flat(aim - root.Position).Magnitude < 4
	local position = if cast.options.follow or tooClose
		then kit.groundBelow(root.Position + look * 6, character)
		else aim
	local wall =
		Entities.wall(cast, position, flat(root.Position - aim), WALL.magnitude * Core.power(cast.player), WALL.life)
	if p.rise then
		-- rises out of the ground and launches whoever stands there
		local final = wall.part.CFrame
		wall.part.CFrame = final - Vector3.new(0, wall.part.Size.Y, 0)
		TweenService:Create(wall.part, TweenInfo.new(0.25), { CFrame = final }):Play()
		for _, enemy in enemies(position, 5, cast.player) do
			Status.apply(enemy, "Lifted", cast.player, nil, true)
		end
		fx(cast, "Blast", { position = position, radius = 5 })
	end
	if p.spikes then
		wall.onTouch = function(_, enemy)
			Hit.apply(Entities.tickCast(cast, p.spikes, "Direct"), enemy)
		end
	end
	if p.reflect then
		wall.projectiles = "Reflect"
	end
	return true
end

local function summon(cast: Cast, _character: Model, _root: BasePart, aim: Vector3, context: any): boolean
	local p = params(cast)
	if context.phase == "Recast" then
		-- a press while the summon lives is a command: strike the enemy at the aim, or go there
		if not Entities.command(cast.player, aim, cast.technique.id) then
			context.closeRecast()
		end
		return true
	end
	local options = cast.options
	local kind = p.summon or options.summon or "Melee"
	local entity = Entities.summon(cast, aim, kind, options.slots or 1, p.life or SUMMON.life)
	entity.prefer = p.prefer
	entity.living = options.living == true
	if Mechanics.byId[cast.technique.mechanic].input == "Recast" then
		context.openRecast() -- the window lasts the summon's life: each press is a command
	end
	if p.heal then
		local power = Core.power(cast.player)
		entity.act = every(1, true, function(self)
			for _, ally in context.kit.allies(self.part.Position, 10) do
				Core.heal(ally, p.heal * power, cast.player)
			end
		end)
	end
	return true
end

handlers.Minion = summon

local HORDE = 5
local HORDE_STAGGER = 0.18 -- seconds between two skeletons climbing out

-- Raise Skeleton: a pack climbs out of the ground in an arc round the aim, one after another; a press while any
-- of them lives sends them all (Entities.command). Five small fighters share the summon slots one would use.
handlers.Horde = function(cast, character, root, aim, context)
	if context.phase == "Recast" then
		if not Entities.command(cast.player, aim, cast.technique.id) then
			context.closeRecast()
		end
		return true
	end
	local look = context.kit.flatLook(root, aim)
	for index = 1, HORDE do
		local angle = (index - (HORDE + 1) / 2) * 0.55
		local at = aim + CFrame.Angles(0, angle, 0):VectorToWorldSpace(-look) * 3.5
		local entity = Entities.summon(
			cast,
			context.kit.groundBelow(at + Vector3.new(0, 4, 0), character),
			"Melee",
			HORDE_SLOTS,
			SUMMON.life,
			(index - 1) * HORDE_STAGGER
		)
		entity.flank = index * (2 * math.pi / HORDE)
	end
	context.openRecast()
	return true
end
handlers.Turret = summon
handlers.Healer = summon
handlers.Decoy = summon

handlers.Clone = function(cast, character, root, aim, context)
	local kit = context.kit
	local color = Domains.byId[cast.domain].color
	if cast.domain == "Time" then
		-- Afterimage: an image stays where the caster stood and strikes the aim point 1 s later at half power
		-- ponytail: fixed half-power burst, not a copy of the next technique (needs a cast hook in Combat/init)
		local at = root.Position
		local part = Entities.makePart(Enum.PartType.Block, Vector3.new(2, 5, 1), root.CFrame, color, 0.5)
		part.Material = Enum.Material.ForceField
		Entities.spawn("Image", cast.player, part, 1.2, cast.domain, 0)
		fx(cast, "Telegraph", { position = aim, radius = BURST.radius, duration = 1 })
		after(1, cast, character, function()
			fx(cast, "Beam", { from = at, to = aim })
			kit.burst(Hit.delayed(variant(cast, BURST.magnitude * 0.5, at)), aim, BURST.radius)
		end)
		return true
	end
	-- False Horizon: a clone beside the caster that enemies target; it shoots the nearest enemy
	-- ponytail: fires its own 0.3 bolts instead of copying the owner's casts (needs a cast hook in Combat/init)
	local side = kit.groundBelow(root.Position + root.CFrame.RightVector * 4, character)
	local clone = Entities.decoy(cast.player, side + Vector3.new(0, 2.5, 0), 4)
	clone.act = every(CLONE_PERIOD, false, function(entity)
		local from = entity.part.Position
		local targetRoot = Core.root(enemies(from, 35, cast.player)[1])
		if targetRoot then
			Projectiles.fire(
				from,
				targetRoot.Position - from,
				Frames.BOLT_SPEED,
				35,
				1,
				0,
				color,
				{ domain = cast.domain, technique = cast.technique.id },
				function(target)
					Hit.apply(Entities.tickCast(cast, CLONE_COEF, "Summon"), target)
				end,
				nil,
				cast.player
			)
		end
	end)
	return true
end

handlers.Mine = function(cast, _character, root, aim, context)
	local p = params(cast)
	if not p.line then
		local mine = Entities.trap(cast, aim, TRAP.radius, TRAP.life)
		if p.hidden then
			-- small and dark: hard to spot from a distance (per-client hiding is a client job)
			mine.part.Size = Vector3.new(0.2, 2.4, 2.4)
			mine.part.Color = Color3.fromRGB(35, 40, 55)
			mine.part.Material = Enum.Material.SmoothPlastic
			mine.part.Transparency = 0.7
		end
		return true
	end
	-- Tripwire: a line across the aim direction; the first enemy to cross is hit and rooted
	local kit = context.kit
	local look: Vector3 = kit.flatLook(root, aim)
	local cframe = CFrame.lookAt(aim + Vector3.new(0, 0.4, 0), aim + Vector3.new(0, 0.4, 0) + look)
	local color = Domains.byId[cast.domain].color
	local part = Entities.makePart(Enum.PartType.Block, Vector3.new(p.line, 0.2, 0.3), cframe, color, 0.3)
	local wire = Entities.spawn("Trap", cast.player, part, TRAP.life, cast.domain, p.line / 2)
	part:SetAttribute("EntityKind", "Tripwire")
	wire.act = function(entity, now)
		local parts = workspace:GetPartBoundsInBox(cframe, Vector3.new(p.line, 6, 3), kit.overlap)
		local victim: Model? = kit.enemiesInParts(parts, cast.player)[1]
		if victim == nil then
			return
		end
		local victimRoot = Core.root(victim) :: BasePart
		fx(cast, "Blast", { position = victimRoot.Position, radius = 3 })
		Hit.apply(Entities.tickCast(cast, cast.coef, "Direct"), victim)
		if Core.isBoss(victim) then
			Core.addStagger(victim, 15)
		else
			local state = Core.state(victim)
			local rootTime = if Players:GetPlayerFromCharacter(victim) then PLAYER_ROOT else p.root
			state.rootUntil = math.max(state.rootUntil, now + rootTime)
		end
		Entities.remove(entity)
	end
	return true
end

handlers.TetherTrap = function(cast, _character, _root, aim, _context)
	local color = Domains.byId[cast.domain].color
	local part = Entities.disc(aim + Vector3.new(0, 0.2, 0), TRAP.radius, color, 0.3)
	local snare = Entities.spawn("Trap", cast.player, part, TRAP.life, cast.domain, TRAP.radius)
	part:SetAttribute("EntityKind", "Snare")
	local victim: Model? = nil
	local nextPull = 0
	snare.act = function(entity, now)
		local at = entity.part.Position
		if victim == nil then
			local caught = enemies(at, TRAP.radius, cast.player)[1]
			local caughtRoot = Core.root(caught)
			if caught and caughtRoot then
				victim = caught
				entity.expiry = now + TETHER_TIME
				fx(cast, "Beam", { from = at, to = caughtRoot.Position, duration = TETHER_TIME, target = caught })
				Hit.apply(Entities.tickCast(cast, cast.coef, "Direct"), caught)
			end
			return
		end
		local victimRoot = Core.root(victim)
		if victimRoot == nil or not Core.alive(victim) then
			Entities.remove(entity)
			return
		end
		local offset = flat(victimRoot.Position - at)
		if offset.Magnitude > TETHER_RANGE and now >= nextPull then
			nextPull = now + 0.25
			displace(victim, -offset.Unit * (offset.Magnitude - TETHER_RANGE + 1))
		end
	end
	return true
end

handlers.Node = function(cast, _character, _root, aim, context)
	local color = Domains.byId[cast.domain].color
	local at = aim + Vector3.new(0, 1.5, 0)
	local part = Entities.makePart(Enum.PartType.Ball, Vector3.new(2, 2, 2), CFrame.new(at), color, 0)
	local health = 0.5 * Core.power(cast.player)
	local node = Entities.spawn("Trap", cast.player, part, TRAP.life, cast.domain, TETHER_RANGE, health)
	part:SetAttribute("EntityKind", "Node")
	node.act = every(1, false, function()
		local target = enemies(at, TETHER_RANGE, cast.player)[1]
		local targetRoot = Core.root(target)
		if target and targetRoot then
			fx(cast, "Beam", { from = at, to = targetRoot.Position })
			local zap = Entities.tickCast(cast, 0.2, "Direct")
			Hit.apply(zap, target)
			context.kit.chain(zap, target, cast.options.chain or 0)
		end
	end)
	return true
end

return handlers
