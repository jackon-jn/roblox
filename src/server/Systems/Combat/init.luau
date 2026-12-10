--!strict
-- Combat system: loadouts, cast / basic attack / dodge remotes, energy and stamina, and the public API other
-- systems use (damage, statuses, stats, enemy hits). Every number is decided here on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Core)
local Entities = require(script.Entities)
local FrameRunner = require(script.FrameRunner)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Hit)
local Hold = require(script.Hold)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Resonance = require(ReplicatedStorage.Shared.Abilities.Resonance)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)
local Projectiles = require(script.Projectiles)
local Status = require(script.Status)
local Predict = require(ReplicatedStorage.Shared.Abilities.Predict)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)

type Recast = { expires: number, step: number, data: { [string]: any } }

type Holding = { slot: number, released: boolean, aim: Vector3, lob: boolean } -- lob: let go with a right click

type Runtime = {
	loadout: { string },
	cooldowns: { [string]: number },
	castLock: number,
	basicReady: number,
	dodgeReady: number,
	recasts: { [string]: Recast }, -- open recast windows by technique id
	holding: Holding?, -- a Hold technique being charged
	perfect: { technique: string, at: number, cast: Hit.Cast }?, -- the timed second press of the current windup
	basicStep: number, -- position in the 4-hit basic string
	basicAt: number,
	lastDomain: string, -- domain of the latest technique cast (colours the chase)
	chasingUntil: number, -- a chase is running: no second chase, no dodge
}

local Combat = {}

Combat.Core = Core
Combat.Status = Status
Combat.Entities = Entities
Combat.FrameRunner = FrameRunner

local SLOTS = Frames.SLOTS
local MAX_ID_LENGTH = 64
local IDLE_REGEN = 0.03 -- share of MaxHealth per second restored while not in combat (Core.COMBAT_TIMEOUT)
local ENERGY_MAX = 100
local STAMINA_MAX = 100
local DODGE_COST = 20
local DODGE_LOCKOUT = 0.6
local DODGE_IFRAMES = 0.35
local COOLDOWN_FLOOR = 0.65
local HASTE = 0.2
local MAX_COORD = 1e5
local RESOURCE_TICK = 0.25
local SPREAD_RADIUS = 12 -- Fire / Poison Devoted: how far a takedown spreads the status
local SPREAD_PERKS: { [string]: string } = { ScorchSpread = "Scorch", ToxinSpread = "Toxin" }
local PERK_RANGE = 30 -- Water Devoted (Wet allies), Beast Devoted (Hunted enemy)
local PATCH_RADIUS = 4 -- Nature Devoted regrowth patch
local PATCH_LIFE = 4
local PATCH_HEAL = 0.01 -- of max health per second
local PATCH_COOLDOWN = 3

local RECAST_WINDUP = 0.12 -- the tell before a recast's second half
local PERFECT_AT = 0.7 -- the perfect-press cue shows at this fraction of the windup
local PERFECT_WINDOW = 0.1 -- seconds either side of the cue (plus half the player's ping)
local PERFECT_MIN_WINDUP = 0.25
local PERFECT_LAG = 0.25 -- most latency the perfect window allows for
local PERFECT_BONUS = 0.25
local CANCEL_COST = 15 -- extra stamina for a dodge that cancels a cast's windup or recovery
local STRING_RESET = 1.0 -- seconds without a basic attack before the string starts over
local STRING_RECOVERY = { 0.3, 0.3, 0.35, 0.75 }
local CHASE_RANGE = 75 -- Inferno Pillar throws enemies about 57 studs up
local CHASE_REACH = 9 -- at the grab, the chaser (as the server sees them) must be this close to the target
local CHASE_LAG = 0.4 -- how long the server waits for the chaser's flight to reach it
local PREDICT = Predict.Chase -- the client flies the same chase itself when it predicts
local CHASE_SPEED = PREDICT.speed -- studs/s flying up to the target (0.18-0.4 s)
local CHASE_HANG = 0.3 -- the grab at the top: the chaser hoists the body over their head (MoveBook.chase)
local THROW_SPEED = 160 -- studs/s the body is thrown down at
local DROP_AFTER = 0.15 -- the chaser follows the throw down this long after it
local SLAM_TIME = 0.35 -- the chaser's own drop to the ground
local CONSTRUCT_FRAMES = { Field = true, Wall = true, Trap = true, Summon = true } -- Arcane Pure cooldown bonus

local runtimes: { [Player]: Runtime } = {}
local castCounter = 0

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function isFiniteVector(value: any): boolean
	if typeof(value) ~= "Vector3" then
		return false
	end
	for _, component in { value.X, value.Y, value.Z } do
		if component ~= component or math.abs(component) > MAX_COORD then
			return false
		end
	end
	return true
end

local function isSlot(value: any): boolean
	return type(value) == "number" and value == math.floor(value) and value >= 1 and value <= SLOTS
end

local function runtime(player: Player): Runtime
	local existing = runtimes[player]
	if existing then
		return existing
	end
	local created: Runtime = {
		loadout = table.create(SLOTS, ""),
		cooldowns = {},
		castLock = 0,
		basicReady = 0,
		dodgeReady = 0,
		recasts = {},
		basicStep = 0,
		basicAt = 0,
		lastDomain = "Basic",
		chasingUntil = 0,
	}
	runtimes[player] = created
	return created
end

local function publishLoadout(player: Player)
	local loadout = runtime(player).loadout
	player:SetAttribute("Loadout", table.concat(loadout, "|"))
	-- class bonuses: the engine reads the modifiers, the HUD shows the names ("Fire Attuned|Elemental Pure")
	local active = Resonance.active(loadout)
	Core.resonances[player] = active.modifiers
	local names = {}
	for _, entry in active.bonuses do
		table.insert(names, `{entry.source} {entry.bonus.name}`)
	end
	player:SetAttribute("Resonance", table.concat(names, "|"))
end

local function liveCharacter(player: Player): (Model?, BasePart?)
	local character = player.Character
	if character == nil or not Core.alive(character) then
		return nil, nil
	end
	return character, Core.root(character)
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

--[[
	Clamps an aim point to a range and to line of sight from the caster, then drops it onto the ground.
]]
local function resolveAim(character: Model, root: BasePart, aim: Vector3, range: number): Vector3
	local offset = aim - root.Position
	if offset.Magnitude > range then
		aim = root.Position + offset.Unit * range
	end
	losParams.FilterDescendantsInstances = { character, Core.entityFolder, Core.enemyFolder }
	local blocked = workspace:Raycast(root.Position, aim - root.Position, losParams)
	if blocked and (blocked.Position - aim).Magnitude > 2 then
		aim = blocked.Position - (aim - root.Position).Unit
	end
	local ground = workspace:Raycast(aim + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), losParams)
	if ground then
		return ground.Position
	end
	-- no ground under the aim (aimed at the sky or over a drop): place it on the ground under the caster
	local below = workspace:Raycast(root.Position, Vector3.new(0, -30, 0), losParams)
	return if below then below.Position else root.Position
end

local function resolveStatus(technique: Techniques.Technique): string?
	local override = technique.options.status
	if override == false then
		return nil
	end
	if type(override) == "string" then
		return override
	end
	return Domains.byId[technique.domain].status
end

-- Builds the cast record FrameRunner works on.
local function newCast(player: Player, technique: Techniques.Technique, origin: Vector3): Hit.Cast
	castCounter += 1
	return {
		id = castCounter,
		player = player,
		technique = technique,
		domain = technique.domain,
		status = resolveStatus(technique),
		coef = Frames.byId[technique.frame].magnitude,
		options = technique.options,
		origin = origin,
		reactions = 0,
		reacted = {},
		marked = {},
		kind = "Direct" :: "Direct",
	}
end

-- Tells the caster's HUD that a press-again window opened (seconds > 0) or closed (0) on that technique's slot.
local function announceRecast(player: Player, techniqueId: string, seconds: number)
	local slot = table.find(runtime(player).loadout, techniqueId)
	if slot then
		Net.fire("Combat.Recast", player, slot, seconds)
	end
end

-- What a mechanic handler gets besides the cast: hold fraction, recast state and a way to open a recast window.
local function newContext(player: Player, technique: Techniques.Technique): FrameRunner.Context
	local state = runtime(player)
	local mechanic = Mechanics.byId[technique.mechanic]
	local context: FrameRunner.Context = { phase = "Fire", hold = 0, recast = nil } :: any
	function context.openRecast(data: { [string]: any }?)
		state.recasts[technique.id] = {
			expires = os.clock() + (mechanic.recastWindow or 0) + (if technique.mechanic == "Swap"
				then Core.mod(player, "recastSeconds")
				else 0), -- Space Devoted
			step = 1,
			data = data or {},
		}
		announceRecast(player, technique.id, state.recasts[technique.id].expires - os.clock())
	end
	function context.closeRecast()
		state.recasts[technique.id] = nil
		announceRecast(player, technique.id, 0)
	end
	return context
end

local function canFire(player: Player, character: Model): boolean
	return player.Character == character and Core.alive(character) and Core.canAct(character)
end

local function onCast(player: Player, slot: number, aim: Vector3, predicted: boolean?)
	local character, root = liveCharacter(player)
	if character == nil or root == nil or not Core.canAct(character) then
		return
	end
	local state = runtime(player)
	local technique = Techniques.byId[state.loadout[slot]]
	if technique == nil then
		Core.notice(player, "This slot is empty. Open the Test panel (T) to pick a technique.")
		return
	end
	if Status.has(character, "Silenced") then
		Core.notice(player, "Silenced")
		return
	end
	if technique.move and Status.has(character, "Sealed") then
		Core.notice(player, "Sealed: no movement techniques")
		return
	end
	local now = os.clock()
	local perfect = state.perfect
	if perfect and perfect.technique == technique.id and state.castLock > now then
		-- the second press during this technique's own windup: on the cue it empowers the cast, once
		state.perfect = nil
		-- an honest press on the cue arrives late by the round trip, never early: the window reaches later only,
		-- and by at most PERFECT_LAG however laggy the client claims to be
		local late = math.min(player:GetNetworkPing() * 2, PERFECT_LAG)
		local offset = now - perfect.at
		if offset >= -PERFECT_WINDOW and offset <= PERFECT_WINDOW + late then
			perfect.cast.bonus = (perfect.cast.bonus or 0) + PERFECT_BONUS
			perfect.cast.perfect = true
			Core.fx({ kind = "Perfect", caster = character, color = Domains.byId[technique.domain].color })
		end
		return
	end
	local mechanic = Mechanics.byId[technique.mechanic]
	local frame = Frames.byId[technique.frame]
	local range = if technique.frame == "Bolt" then 300 else math.max(mechanic.range or frame.range, 1)
	if technique.options.teleport then
		range *= 1 + Core.mod(player, "moveRange") -- Space Attuned: teleports reach further
	end

	-- The second half of a Recast technique: free, no windup tell beyond its own effect.
	local recast = state.recasts[technique.id]
	if recast and recast.expires > now and state.castLock > now then
		return -- pressed too early: keep the window open for the next press
	end
	if recast and recast.expires > now then
		-- the second half of a Recast technique: free, but it still shows a short tell and has its recovery
		recast.step += 1
		local context = newContext(player, technique)
		context.phase = "Recast"
		context.predicted = predicted
		context.recast = recast
		local point = if technique.frame == "Bolt" then aim else resolveAim(character, root, aim, range)
		state.castLock = now + RECAST_WINDUP + mechanic.recovery
		Core.fx({
			kind = "Cast",
			caster = character,
			frame = technique.frame,
			mechanic = technique.mechanic,
			windup = RECAST_WINDUP,
			point = point,
			recast = true, -- the second half: the client draws its own tell, not the first half's
			color = Domains.byId[technique.domain].color,
			domain = technique.domain,
			technique = technique.id,
		})
		task.delay(RECAST_WINDUP, function()
			if canFire(player, character) then
				FrameRunner.run(
					newCast(player, technique, (Core.root(character) or root).Position),
					character,
					point,
					context
				)
			end
		end)
		return
	end
	state.recasts[technique.id] = nil

	if (state.cooldowns[technique.id] or 0) > now or state.castLock > now then
		return
	end
	local castCheck = Core.castChecks[technique.mechanic]
	local refused = if castCheck then castCheck(player, root, aim) else nil
	if refused then
		Core.notice(player, refused)
		return -- nothing spent: the player can press again at once
	end
	local stats = Core.statsOf(player)
	local cost = if technique.options.hpCost then 0 else frame.energy -- paid in health by its handler instead
	local energy = numberAttribute(character, "Energy")
	if energy < cost then
		Core.notice(player, "Not enough energy")
		return
	end
	character:SetAttribute("Energy", energy - cost)

	local refund = math.clamp(Core.provider.onCast(player, technique.id), 0, 0.5)
	local classBonus = (if technique.move then Core.mod(player, "moveCooldown") else 0)
		+ (if CONSTRUCT_FRAMES[technique.frame] then Core.mod(player, "constructCooldown") else 0)
	local reduction = math.min(stats.cooldown + refund + classBonus, 1 - COOLDOWN_FLOOR)
	local cooldown = math.max(frame.cooldown * (1 - reduction), 1)
	state.cooldowns[technique.id] = now + cooldown
	Net.fire("Combat.Cooldown", player, slot, cooldown)

	local haste = numberAttribute(character, "HasteUntil") > workspace:GetServerTimeNow()
	local windup = mechanic.windup * (if haste then 1 - HASTE else 1)
	local modelState = Core.state(character)
	if modelState.castTaxUntil > now then
		windup += modelState.castTax -- Stasis: one slower cast
		modelState.castTaxUntil = 0
	end
	local isHold = mechanic.input == "Hold"
	local maxHold = mechanic.maxHold or 0
	state.castLock = now + windup + (if isHold then maxHold else 0) + (mechanic.channel or 0) + mechanic.recovery
	local point = if technique.frame == "Bolt" then aim else resolveAim(character, root, aim, range)
	local cast = newCast(player, technique, root.Position)
	state.lastDomain = technique.domain
	local canPerfect = not isHold and windup >= PERFECT_MIN_WINDUP
	state.perfect = if canPerfect
		then { technique = technique.id, at = now + windup * PERFECT_AT, cast = cast }
		else nil

	-- the windup tell: every client poses the caster and charges the hands while the technique winds up
	Core.fx({
		kind = "Cast",
		caster = character,
		frame = technique.frame,
		mechanic = technique.mechanic,
		windup = windup + (if isHold then maxHold else 0),
		point = point,
		color = Domains.byId[technique.domain].color,
		domain = technique.domain,
		technique = technique.id,
		perfectAt = if canPerfect then windup * PERFECT_AT else nil, -- the caster's client flashes the cue here
	})

	local pending = { cancelled = false, technique = technique.id, dodged = false }
	Core.pendingCasts[character] = pending
	-- a Hold records its key-up from the start, so a tap released during the windup is not lost
	local hold: Holding? = if isHold then { slot = slot, released = false, aim = point, lob = false } else nil
	state.holding = hold
	local function interrupted(): boolean
		local stopped = pending.cancelled or not canFire(player, character)
		if not stopped then
			return false
		end
		if Core.pendingCasts[character] == pending then
			Core.pendingCasts[character] = nil
		end
		if hold and state.holding == hold then
			state.holding = nil
		end
		-- a dodge-cancel already freed the caster (and a later cast may own castLock now): leave it alone
		if not pending.dodged then
			state.castLock = math.min(state.castLock, os.clock() + mechanic.recovery)
		end
		if isHold then
			Core.fx({ kind = "CastEnd", caster = character, technique = technique.id })
		end
		if pending.cancelled then
			return true
		end
		if player.Character == character and Core.alive(character) then
			character:SetAttribute("Energy", math.min(ENERGY_MAX, numberAttribute(character, "Energy") + cost * 0.5))
			Core.notice(player, "Interrupted")
		end
		return true
	end

	task.delay(windup, function()
		if interrupted() then
			return
		end
		cast.origin = (Core.root(character) or root).Position
		if not isHold then
			if Core.pendingCasts[character] == pending then
				Core.pendingCasts[character] = nil
			end
			local context = newContext(player, technique)
			context.predicted = predicted
			FrameRunner.run(cast, character, point, context)
			return
		end
		-- Hold: Start now, Release when the key comes up (Combat.Release) or at maxHold.
		local holding = hold :: Holding
		local started = os.clock()
		local startContext = newContext(player, technique)
		startContext.phase = "Start"
		FrameRunner.run(cast, character, point, startContext)
		while
			not holding.released
			and os.clock() - started < maxHold
			and not pending.cancelled
			and canFire(player, character)
		do
			task.wait()
		end
		if interrupted() then
			return
		end
		if state.holding == holding then
			state.holding = nil
		end
		if Core.pendingCasts[character] == pending then
			Core.pendingCasts[character] = nil
		end
		local held = math.clamp((os.clock() - started) / maxHold, 0, 1)
		state.castLock = os.clock() + mechanic.recovery
		local releaseContext = newContext(player, technique)
		releaseContext.phase = "Release"
		releaseContext.hold = held
		releaseContext.lob = holding.lob
		local releasePoint = if technique.frame == "Bolt"
			then holding.aim
			else resolveAim(character, Core.root(character) or root, holding.aim, range)
		FrameRunner.run(cast, character, releasePoint, releaseContext)
		-- tells every client this caster's charge is over (two players may hold the same technique)
		Core.fx({ kind = "CastEnd", caster = character, technique = technique.id, lob = holding.lob })
	end)
end

local function onRelease(player: Player, slot: number, aim: Vector3, lob: boolean?)
	local hold = runtime(player).holding
	if hold and hold.slot == slot then
		hold.released = true
		hold.aim = aim
		hold.lob = lob == true
	end
end

-- The launched enemy this player can chase now: launched by them, recently, in range, still alive.
local function chaseTarget(player: Player, root: BasePart): Model?
	local best, bestDistance = nil, CHASE_RANGE
	local now = os.clock()
	-- every enemy in the folder, by real distance: a launched body is high above the ground (enemiesIn only sees
	-- bodies standing on it)
	for _, enemy in Core.combatants() do
		local state = if Core.alive(enemy) and Core.hostileTo(player, enemy) then Core.states[enemy] else nil
		local enemyRoot = Core.root(enemy)
		if state and enemyRoot and state.liftedBy == player and now <= state.chaseUntil then
			local distance = (enemyRoot.Position - root.Position).Magnitude
			if distance < bestDistance and not Hold.isHeld(enemy) then
				best, bestDistance = enemy, distance
			end
		end
	end
	return best
end

local slamParams = RaycastParams.new()
slamParams.FilterType = Enum.RaycastFilterType.Exclude

--[[
	The chase: fly up to a launched enemy, grab it, hoist it over the head and throw it down into the ground, then
	drop after it. The client plays the same timeline (MoveBook.chase, Interact Chase) from `flight`.
]]
local function chase(player: Player, character: Model, root: BasePart, target: Model, predicted: boolean?)
	local state = runtime(player)
	local targetRoot = Core.root(target) :: BasePart
	local offset = targetRoot.Position + Vector3.new(0, PREDICT.lift, 0) - root.Position
	local flight = math.clamp(offset.Magnitude / CHASE_SPEED, PREDICT.minFlight, PREDICT.maxFlight)
	state.castLock = os.clock() + flight + CHASE_HANG + DROP_AFTER + SLAM_TIME + 0.35
	state.basicReady = state.castLock
	state.chasingUntil = state.castLock
	state.basicStep = 0
	local color = if Domains.byId[state.lastDomain] then Domains.byId[state.lastDomain].color else Color3.new(1, 1, 1)
	Core.state(target).liftedBy = nil -- one chase per launch
	Core.state(character).dodgeUntil = os.clock() + flight -- untouchable while flying in
	-- the launched body hangs where it is while the chaser flies up (the anime freeze), so the grab meets it
	targetRoot.AssemblyLinearVelocity = Vector3.zero
	targetRoot.AssemblyAngularVelocity = Vector3.zero
	targetRoot.Anchored = true
	local function unfreeze()
		if targetRoot.Parent and targetRoot.Anchored then
			targetRoot.Anchored = false
		end
	end
	task.delay(flight + CHASE_LAG + 0.1, unfreeze) -- never left hanging, whatever happens below
	if not predicted then -- a predicting client is already flying
		Net.fire("Combat.Move", player, offset.Unit, math.max(offset.Magnitude - PREDICT.short, 0), flight, false, true)
	end
	Core.fx({
		kind = "Chase",
		caster = character,
		target = target,
		flight = flight,
		hang = CHASE_HANG,
		color = color,
		domain = state.lastDomain,
	})
	local function stillThere(): boolean
		return player.Character == character and Core.alive(character)
	end
	task.delay(flight, function()
		-- hang in the air while grabbing and hoisting (sent now: the chaser's client ends its flight about now)
		Net.fire("Combat.Move", player, Vector3.yAxis, 0.01, CHASE_HANG + DROP_AFTER + 0.1, false)
		-- the server sees the chaser's own flight late: wait (briefly) until it is in reach of the target. A
		-- chaser that never gets there (blocked, or the client did not move) gets no grab and no throw.
		local deadline = os.clock() + CHASE_LAG
		local function gap(): number
			local start, there = Core.root(character), Core.root(target)
			return if start and there then (start.Position - there.Position).Magnitude else math.huge
		end
		while gap() > CHASE_REACH and os.clock() < deadline and stillThere() and Core.alive(target) do
			task.wait()
		end
		unfreeze()
		if not (stillThere() and Core.alive(target)) or gap() > CHASE_REACH then
			state.chasingUntil = 0
			return
		end
		local handle = Hold.grab(character, target, CHASE_HANG + 0.2, Vector3.new(0, -1.5, -2.5))
		Core.damage(target, { source = player, kind = "Basic", coef = Frames.BASIC_ATTACK })
		task.delay(CHASE_HANG * 0.35, function()
			if handle and not handle.ended then
				handle.grip.Position = Vector3.new(0, 4.5, 0.5) -- overhead, both arms up
			end
		end)
		task.wait(CHASE_HANG)
		local here = Core.root(character)
		local body = Core.root(target)
		if here == nil or body == nil or not stillThere() then
			if handle then
				Hold.release(handle, nil)
			end
			return
		end
		slamParams.FilterDescendantsInstances = { character, target, Core.entityFolder, Core.enemyFolder }
		local look = here.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
		local ground = workspace:Raycast(body.Position + look * 4, Vector3.new(0, -120, 0), slamParams)
		local landing = if ground then ground.Position else body.Position - Vector3.new(0, 10, 0)
		local fall = math.max(body.Position.Y - landing.Y, 0)
		local throwTime = math.clamp(fall / THROW_SPEED, 0.05, 0.75)
		if handle then
			-- thrown down and a little forward, so the body lands in front of where the chaser comes down
			Hold.release(handle, look * (4 / throwTime) + Vector3.new(0, -THROW_SPEED, 0))
		end
		Core.fx({ kind = "Throw", caster = character, target = target, color = color, domain = state.lastDomain })
		task.delay(DROP_AFTER, function()
			local now = Core.root(character)
			if now and stillThere() then
				local below = workspace:Raycast(now.Position, Vector3.new(0, -120, 0), slamParams)
				local floor = if below then below.Position.Y else now.Position.Y - 10
				Net.fire(
					"Combat.Move",
					player,
					Vector3.new(0, -1, 0),
					math.max(now.Position.Y - floor - 3, 0),
					SLAM_TIME
				)
			end
		end)
		task.wait(throwTime)
		if not stillThere() then
			return
		end
		Core.fx({
			kind = "Slam",
			caster = character,
			target = target,
			position = landing,
			color = color,
			domain = state.lastDomain,
		})
		if Core.alive(target) then
			Core.damage(target, { source = player, kind = "Basic", coef = Frames.BASIC_ATTACK * 2 })
			Core.addStagger(target, 40)
		end
		for _, enemy in Entities.enemiesIn(landing, 8, player) do
			if enemy ~= target then
				Core.damage(enemy, { source = player, kind = "Basic", coef = Frames.BASIC_ATTACK })
			end
		end
	end)
end

local function onBasic(player: Player, aim: Vector3, predicted: boolean?)
	local character, root = liveCharacter(player)
	local state = runtime(player)
	local now = os.clock()
	if character == nil or root == nil or not Core.canAct(character) then
		return
	end
	-- the chase cancels the launcher's own recovery: that is the follow-up's whole point
	if state.chasingUntil > now then
		return
	end
	local target = chaseTarget(player, root)
	local free = Core.pendingCasts[character] == nil and state.holding == nil
	if target and free and not Status.has(character, "Sealed") then
		chase(player, character, root, target, predicted)
		return
	end
	if state.basicReady > now or state.castLock > now then
		return
	end
	state.basicStep = if now - state.basicAt > STRING_RESET then 1 else state.basicStep % #STRING_RECOVERY + 1
	state.basicAt = now
	state.basicReady = now + STRING_RECOVERY[state.basicStep]
	FrameRunner.basic(player, root, aim, state.basicStep, #STRING_RECOVERY)
end

local function onDodge(player: Player, _direction: Vector3)
	local character, root = liveCharacter(player)
	local state = runtime(player)
	local now = os.clock()
	if character and Hold.breakFree(character) then
		return -- a held player dodged right after the grab: that breaks the hold (the dodge itself is not paid)
	end
	-- the client already started the dodge on key press (prediction); a refusal stops it there
	if
		character == nil
		or root == nil
		or state.dodgeReady > now
		or state.chasingUntil > now
		or not Core.canAct(character)
	then
		Net.fire("Combat.Halt", player)
		return
	end
	local cancels = state.castLock > now -- dodging out of a windup or recovery costs more
	local cost = DODGE_COST + (if cancels then CANCEL_COST else 0)
	local stamina = numberAttribute(character, "Stamina")
	if stamina < cost then
		Net.fire("Combat.Halt", player)
		Core.notice(player, "Not enough stamina")
		return
	end
	character:SetAttribute("Stamina", stamina - cost)
	state.dodgeReady = now + DODGE_LOCKOUT
	Core.state(character).dodgeUntil = now + DODGE_IFRAMES
	if cancels then
		local pending = Core.pendingCasts[character]
		if pending then
			pending.cancelled = true -- the cast never fires; its cooldown stays
			pending.dodged = true
			Core.pendingCasts[character] = nil
		end
		state.castLock = now
		state.perfect = nil
		Core.fx({ kind = "Cancel", caster = character })
	end
	Core.provider.onDodge(player)
end

local function onSetSlot(player: Player, slot: number, techniqueId: string)
	local state = runtime(player)
	-- Loadouts are set between fights: swapping mid-fight would skip cooldowns and the movement limit.
	local current = state.loadout[slot]
	local openRecast = current ~= "" and state.recasts[current] ~= nil and state.recasts[current].expires > os.clock()
	if Core.inCombat(player) or state.castLock > os.clock() or state.holding ~= nil or openRecast then
		Core.notice(player, "Change abilities out of combat")
		return
	end
	local moves = 0
	for other, id in state.loadout do
		if other ~= slot and id == techniqueId and id ~= "" then
			Core.notice(player, "That technique is already in another slot")
			return
		end
		local equipped = Techniques.byId[id]
		if other ~= slot and equipped and equipped.move then
			moves += 1
		end
	end
	local incoming = Techniques.byId[techniqueId]
	if incoming and incoming.move and moves >= Mechanics.MAX_MOVE then
		Core.notice(player, `At most {Mechanics.MAX_MOVE} movement techniques in a loadout`)
		return
	end
	state.loadout[slot] = techniqueId
	local remaining = (state.cooldowns[techniqueId] or 0) - os.clock()
	if remaining > 0 then
		Net.fire("Combat.Cooldown", player, slot, remaining)
	end
	local data = PlayerData.get(player)
	if data then
		data.Abilities.Loadout[slot] = techniqueId
	end
	publishLoadout(player)
end

--[[
	Applies affinity stats to a player and their current character, keeping the same health fraction.
]]
function Combat.applyStats(player: Player, stats: Core.Stats)
	Core.stats[player] = stats
	local character = player.Character
	local humanoid = Core.humanoid(character)
	if humanoid then
		local fraction = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
		humanoid.MaxHealth = Core.PLAYER_HEALTH * (1 + stats.maxHealth)
		humanoid.Health = humanoid.MaxHealth * fraction
	end
end

function Combat.setProvider(provider: Core.Provider)
	Core.provider = provider
end

--[[
	An enemy's melee hit on a player or summon. Runs guard reactions, then the normal damage path.
]]
-- Returns the damage dealt and, when the target negated the hit, how: "Parry" or "Dodge" (else nil).
function Combat.enemyHit(enemy: Model, target: Model, amount: number): (number, string?)
	if Players:GetPlayerFromCharacter(target) then
		FrameRunner.onGuardedHit(target, enemy)
	end
	local hit: Core.Hit = { sourceModel = enemy, kind = "Enemy", flat = amount }
	local dealt = Core.damage(target, hit)
	return dealt, hit.avoided
end

-- Leaves an enemy Exposed for `seconds` (reset, never extended past it): it cannot act and takes 2x damage.
function Combat.expose(enemy: Model, seconds: number)
	Core.state(enemy).exposedUntil = os.clock() + seconds
	enemy:SetAttribute("Exposed", workspace:GetServerTimeNow() + seconds)
	local root = Core.root(enemy)
	if root then
		Core.popup(root.Position + Vector3.new(0, 3, 0), "Exposed", Color3.fromRGB(255, 200, 80))
	end
end

--[[
	True if enemies cannot see this model right now (concealed or inside a steam or smoke cloud).
]]
function Combat.isHidden(model: Model): boolean
	if model:GetAttribute("Concealed") == true then
		return true
	end
	local root = Core.root(model)
	return root ~= nil and Entities.inCloud(root.Position)
end

function Combat.isDisrupted(model: Model): boolean
	local state = Core.states[model]
	return state ~= nil and os.clock() < state.disruptUntil
end

Combat.decoyNear = Entities.decoyNear
Combat.canAct = Core.canAct
Combat.inCombat = Core.inCombat

local function setupCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid == nil or not humanoid:IsA("Humanoid") then
		return
	end
	local stats = Core.statsOf(player)
	humanoid.MaxHealth = Core.PLAYER_HEALTH * (1 + stats.maxHealth)
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = Core.BASE_SPEED
	character:SetAttribute("Energy", ENERGY_MAX)
	character:SetAttribute("Stamina", STAMINA_MAX)
	character:SetAttribute("Shield", 0)
	character:SetAttribute("Stagger", 0)
	character:SetAttribute("Statuses", "")
	Core.state(character)
	local defaultRegen = character:FindFirstChild("Health")
	if defaultRegen and defaultRegen:IsA("Script") then
		defaultRegen:Destroy()
	end
	local playerState = runtime(player)
	playerState.castLock = 0
	playerState.recasts = {}
	playerState.holding = nil
	local function cleanUp()
		Entities.clearOwner(player)
		FrameRunner.clear(character)
	end
	humanoid.Died:Once(cleanUp)
	player.CharacterRemoving:Once(cleanUp) -- a body change replaces the character without a death
end

local function onPlayerAdded(player: Player)
	local state = runtime(player)
	player.CharacterAdded:Connect(function(character)
		setupCharacter(player, character)
	end)
	if player.Character then
		task.spawn(setupCharacter, player, player.Character)
	end
	publishLoadout(player)
	local data = PlayerData.whenLoaded(player)
	if data == nil then
		return
	end
	local moves = 0
	for slot = 1, SLOTS do
		local id = data.Abilities.Loadout[slot]
		local technique = if type(id) == "string" then Techniques.byId[id] else nil
		if technique and technique.move then
			moves += 1
			if moves > Mechanics.MAX_MOVE then
				technique = nil -- saved before the movement limit existed
			end
		end
		state.loadout[slot] = if technique then technique.id else ""
	end
	publishLoadout(player)
end

-- Class-bonus perks that fire on a takedown: Fire / Poison Devoted spread the victim's status, Shadow hides.
local function onTakedown(player: Player, target: Model)
	local state = Core.states[target]
	local root = Core.root(target)
	for perk, status in SPREAD_PERKS do
		local record = if state then state.statuses[status] else nil
		if root and record and record.owner == player and Core.perk(player, perk) then
			for index, other in Entities.enemiesIn(root.Position, SPREAD_RADIUS, player) do
				if index > 2 then
					break
				end
				Status.apply(other, status, player, nil, true)
			end
		end
	end
	local character = player.Character
	if character and Core.alive(character) and Core.perk(player, "TakedownStealth") then
		FrameRunner.kit.conceal(character, 0.5)
	end
end

local lastPatch: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Class-bonus perks that fire on the player's heals: Light Devoted adds a shield, Nature Devoted a regrowth patch.
local function onHeal(target: Model, gained: number, source: Player)
	if Core.perk(source, "HealShield") and gained * 0.2 >= 1 then
		Core.addShield(target, gained * 0.2, 4)
	end
	local root = Core.root(target)
	local now = os.clock()
	if root and Core.perk(source, "Regrowth") and now - (lastPatch[source] or 0) >= PATCH_COOLDOWN then
		lastPatch[source] = now
		local at = FrameRunner.kit.groundBelow(root.Position - Vector3.new(0, 2, 0), target)
		local part = Entities.disc(at + Vector3.new(0, 0.2, 0), PATCH_RADIUS, Domains.byId.Nature.color, 0.6)
		local patch = Entities.spawn("Image", source, part, PATCH_LIFE, "Nature", PATCH_RADIUS)
		part:SetAttribute("EntityKind", "Regrowth")
		local nextAt = now + 1
		patch.act = function(_, time)
			if time < nextAt then
				return
			end
			nextAt = time + 1
			for _, ally in FrameRunner.kit.allies(at, PATCH_RADIUS + 3) do
				local humanoid = Core.humanoid(ally)
				if humanoid then
					Core.heal(ally, humanoid.MaxHealth * PATCH_HEAL, nil) -- no source: a patch never plants a patch
				end
			end
		end
	end
end

-- Water Devoted: Wet allies near the player regenerate. Beast Devoted: faster while closing on a Hunted enemy.
local function tickPerks(player: Player, character: Model, dt: number)
	local root = Core.root(character)
	if root == nil then
		return
	end
	if Core.perk(player, "WetRegen") then
		for _, ally in FrameRunner.kit.allies(root.Position, PERK_RANGE) do
			local humanoid = Core.humanoid(ally)
			local allyState = Core.state(ally)
			local cut = os.clock() < allyState.healCutUntil -- heal-cut reactions block regen too
			if humanoid and not cut and Status.has(ally, "Wet") and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.01 * dt)
			end
		end
	end
	local state = Core.state(character)
	local velocity = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	-- never cut a longer speed boost short: only refresh when none (or this one) is about to run out
	if Core.perk(player, "HuntSpeed") and velocity.Magnitude > 2 and os.clock() + 0.5 >= state.speedBoostUntil then
		for _, enemy in Entities.enemiesIn(root.Position, PERK_RANGE, player) do
			local offset = ((Core.root(enemy) :: BasePart).Position - root.Position) * Vector3.new(1, 0, 1)
			if Status.has(enemy, "Hunted") and offset.Magnitude > 0.1 and offset.Unit:Dot(velocity.Unit) > 0.5 then
				Status.boostFor(character, 0.1, 0.5)
				break
			end
		end
	end
end

local function tickResources(dt: number)
	for player in runtimes do
		local character = player.Character
		if character == nil or not Core.alive(character) then
			continue
		end
		if Core.resonance(player).perks then
			tickPerks(player, character, dt)
		end
		local stats = Core.statsOf(player)
		local fighting = Core.inCombat(player)
		if player:GetAttribute("InCombat") ~= fighting then
			player:SetAttribute("InCombat", fighting)
		end
		local energy = numberAttribute(character, "Energy")
		local energyRate = (if fighting then 4 else 7) * (1 + stats.energyRegen)
		if energy < ENERGY_MAX then
			character:SetAttribute("Energy", math.min(ENERGY_MAX, energy + energyRate * dt))
		end
		local stamina = numberAttribute(character, "Stamina")
		if stamina < STAMINA_MAX then
			character:SetAttribute("Stamina", math.min(STAMINA_MAX, stamina + 10 * (1 + stats.stamina) * dt))
		end
		local rate = stats.regen + (if fighting then 0 else IDLE_REGEN)
		if rate > 0 then
			local humanoid = Core.humanoid(character)
			if humanoid and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * rate * dt)
			end
		end
	end
end

function Combat.start()
	for _, name in
		{
			"Combat.Cooldown",
			"Combat.Move",
			"Combat.Fx",
			"Combat.Popup",
			"Combat.Notice",
			"Combat.Reaction",
			"Combat.Recast",
			"Combat.Halt",
			"Combat.Chase",
			"Combat.Displace",
		}
	do
		Net.declare(name)
	end
	-- PvP fighters: a toggle, a duel (Duel system) or a respawn changes who target queries look at
	local function watchPlayer(player: Player)
		player:GetAttributeChangedSignal("PvP"):Connect(Core.refreshFighters)
		player.CharacterAdded:Connect(function()
			task.defer(Core.refreshFighters)
		end)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function()
		task.defer(Core.refreshFighters)
	end)
	Status.start()
	Projectiles.start()
	Entities.start()
	table.insert(Core.takedownHooks, onTakedown)
	table.insert(Core.healHooks, onHeal)

	-- a predicted cast or chase: the client already started the move; if the server refuses, it stops it
	Net.on("Combat.Cast", {
		check = function(_player, slot, aim, predicted)
			return isSlot(slot) and isFiniteVector(aim) and (predicted == nil or type(predicted) == "boolean")
		end,
		perSecond = 15,
	}, function(player: Player, slot: number, aim: Vector3, predicted: boolean?)
		local before = runtime(player).castLock
		onCast(player, slot, aim, predicted)
		if predicted and runtime(player).castLock == before then
			Net.fire("Combat.Halt", player)
		end
	end)
	-- the pointer a steered technique follows (Cinder Rain); only stored while one runs (Core.state.aim set)
	Net.on("Combat.Aim", {
		check = function(_player, aim)
			return isFiniteVector(aim)
		end,
		perSecond = 15,
	}, function(player: Player, aim: Vector3)
		local character = player.Character
		local state = if character then Core.states[character] else nil
		if state and state.aim then
			state.aim = aim
		end
	end)
	Net.on("Combat.Release", {
		check = function(_player, slot, aim, lob)
			return isSlot(slot) and isFiniteVector(aim) and (lob == nil or type(lob) == "boolean")
		end,
		perSecond = 15,
	}, onRelease)
	Net.on("Combat.Basic", {
		check = function(_player, aim, predicted)
			return isFiniteVector(aim) and (predicted == nil or type(predicted) == "boolean")
		end,
		perSecond = 5,
	}, function(player: Player, aim: Vector3, predicted: boolean?)
		local before = runtime(player).chasingUntil
		onBasic(player, aim, predicted)
		if predicted and runtime(player).chasingUntil == before then
			Net.fire("Combat.Halt", player) -- the predicted chase flight was refused
		end
	end)
	Net.on("Combat.Dodge", {
		check = function(_player, direction)
			return isFiniteVector(direction)
		end,
		perSecond = 3,
	}, onDodge)
	Net.on("Combat.SetSlot", {
		check = function(_player, slot, techniqueId)
			return isSlot(slot)
				and type(techniqueId) == "string"
				and #techniqueId <= MAX_ID_LENGTH
				and (techniqueId == "" or Techniques.byId[techniqueId] ~= nil)
		end,
		perSecond = 10,
	}, onSetSlot)

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		runtimes[player] = nil
		Core.resonances[player] = nil
		Core.stats[player] = nil
		Core.debuffBonus[player] = nil
	end)

	task.spawn(function()
		while true do
			tickResources(task.wait(RESOURCE_TICK))
		end
	end)
end

return Combat
