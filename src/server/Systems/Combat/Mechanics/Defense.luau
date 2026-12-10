--!strict
-- Mechanic handlers (Defence and Support): Parry, Block, Reflect, Absorb, Armor, Dome, Orbit, DeathDefy, and
-- Heal, Haste, Cleanse, Tether (Ward uses the Aid frame as it is: reinforce + shield).
-- Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled (see FrameRunner.Context).
-- The defences work through one hook in Core.incomingHooks, which never deals damage itself (task.defer).

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Parent.Core)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Parent.Hit)
local Mechanics = require(ReplicatedStorage.Shared.Abilities.Mechanics)
local Movement = require(script.Parent.Movement) :: any
local ReactionEngine = require(script.Parent.Parent.ReactionEngine)
local Status = require(script.Parent.Parent.Status)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)

type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean

-- Per-technique numbers (seconds, studs, fractions, coefficient scales).
local PARAMS: { [string]: { [string]: number } } = {
	["Mind.Premonition"] = { window = 0.35, riposte = 0.5, behind = 4 },
	["Metal.AlloyPlate"] = { reduce = 0.6, walk = 0.5 },
	["Frost.CrystalWard"] = { window = 0.5, thorn = 0.3 },
	["Lightning.StaticAegis"] = { store = 2, taken = 0.5, cap = 1, radius = 8 },
	["Blood.ScarletReversal"] = { store = 2, taken = 0.5, cap = 1, radius = 8 },
	["Space.PocketWard"] = { window = 3 },
	["Earth.StoneCarapace"] = { time = 3, reduce = 0.3, walk = 0.7 },
	["Light.PrismGuard"] = { time = 3, radius = 8, reduce = 0.5 },
	["Gravity.OrbitGuard"] = { time = 6, stones = 3, orbit = 3.5 },
	["Undead.LastStand"] = { time = 3 },
	["Water.RestoringSpring"] = {},
	["Poison.AntidoteWard"] = { resist = 4 },
	["Wind.Tailwind"] = { cone = 0.7, time = 4 },
	["Mind.MindLink"] = { pick = 8, time = 5 },
	["Blood.BloodThread"] = { pick = 6, range = 15, ticks = 6, period = 0.5, share = 6 },
}

local FLAT = Vector3.new(1, 0, 1)

type Timed = { cast: Hit.Cast, expires: number }
type Guard = Timed & { reduce: number }
type Store = Timed & { stored: number, taken: number }
type Pocket = { expires: number, swallow: (attacker: Model) -> () }
type Orbit = { stones: { BasePart }, expires: number }
type Dome = Guard & { position: Vector3, radius: number }

local function weak(): { [Model]: any }
	return setmetatable({}, { __mode = "k" }) :: any
end

local parries: { [Model]: Timed } = weak()
local blocks: { [Model]: Guard } = weak()
local reflects: { [Model]: Timed & { thorn: number } } = weak()
local absorbs: { [Model]: Store } = weak()
local pockets: { [Model]: Pocket } = weak()
local armors: { [Model]: Guard } = weak()
local orbits: { [Model]: Orbit } = weak()
local defies: { [Model]: number } = weak()
local toxinGuards: { [Model]: number } = weak()
-- Blood Thread: the live thread per pair (both directions), and the health threads have given each model so far
local threads: { [Model]: { [Model]: any } } = weak()
local threadGiven: { [Model]: number } = weak()
local domes: { Dome } = {}

local function fx(cast: Hit.Cast, kit: any, fields: { [string]: any })
	fields.color = kit.colorOf(cast)
	fields.domain = cast.domain
	fields.technique = cast.technique.id
	Core.fx(fields)
end

-- The ally nearest to a position (not `except`), or nil.
local function nearestAlly(kit: any, position: Vector3, radius: number, except: Model): Model?
	local best, bestDistance = nil, math.huge
	for _, ally in kit.allies(position, radius) do
		local distance = ((Core.root(ally) :: BasePart).Position - position).Magnitude
		if ally ~= except and distance < bestDistance then
			best, bestDistance = ally, distance
		end
	end
	return best
end

local function popup(model: Model, text: string)
	local root = Core.root(model)
	if root then
		Core.popup(root.Position + Vector3.new(0, 2, 0), text, Color3.fromRGB(150, 220, 255))
	end
end

-- Premonition landed: hit the attacker back (sets Disoriented) and appear behind them.
local function riposte(parry: Timed, character: Model, attacker: Model)
	local root, attackerRoot = Core.root(character), Core.root(attacker)
	if root == nil or attackerRoot == nil or not Core.alive(character) then
		return
	end
	local p = PARAMS["Mind.Premonition"]
	Hit.apply(parry.cast, attacker, p.riposte)
	local behind = attackerRoot.Position - attackerRoot.CFrame.LookVector * p.behind
	local point = Movement.teleportPoint(character, root.Position, behind, true)
	if point then
		local stand = point + Vector3.new(0, 3, 0)
		local face = Vector3.new(attackerRoot.Position.X, stand.Y, attackerRoot.Position.Z)
		Core.fx({ kind = "Ring", position = root.Position, radius = 3, color = Color3.new(1, 1, 1), domain = "Mind" })
		character:PivotTo(CFrame.lookAt(stand, face))
		Core.fx({ kind = "Ring", position = stand, radius = 3, color = Color3.new(1, 1, 1), domain = "Mind" })
	end
end

local function onIncoming(target: Model, hit: Core.Hit, amount: number, attacker: Model?, floor: number): number
	local now = os.clock()
	if hit.kind == "Dot" then
		if hit.domain == "Toxin" and (toxinGuards[target] or 0) > now then
			return 0 -- Antidote Ward
		end
	elseif attacker then
		local parry = parries[target]
		if parry and now < parry.expires then
			parries[target] = nil
			hit.avoided = "Parry"
			popup(target, "Parried")
			task.defer(riposte, parry, target, attacker)
			return 0
		end
		local pocket = pockets[target]
		if pocket and now < pocket.expires then
			pockets[target] = nil
			popup(target, "Swallowed")
			task.defer(pocket.swallow, attacker)
			return 0
		end
		local orbit = orbits[target]
		if orbit and now < orbit.expires and #orbit.stones > 0 then
			(table.remove(orbit.stones) :: BasePart):Destroy()
			target:SetAttribute("OrbitStones", #orbit.stones)
			popup(target, "Blocked")
			return 0
		end
		local reflect = reflects[target]
		if reflect and now < reflect.expires then
			if (hit :: any).projectile then -- no enemy projectiles exist yet: a projectile hit must set this flag
				task.defer(Hit.apply, reflect.cast, attacker)
				return 0
			end
			task.defer(Hit.apply, reflect.cast, attacker, reflect.thorn) -- melee: Chill and a small hit back
		end
	end

	-- Reductions (block, dome, armor, absorb) share Core's one mitigation budget with defense and affinity
	-- mitigation: `floor` is 40% of the hit before any of them, and the hit never goes below it.
	local targetRoot, attackerRoot = Core.root(target), Core.root(attacker)
	if hit.kind ~= "Dot" and targetRoot and attackerRoot then
		local toAttacker = (attackerRoot.Position - targetRoot.Position) * FLAT
		local block = blocks[target]
		local technique = if hit.techniqueId then Techniques.byId[hit.techniqueId] else nil
		if block and technique and technique.mechanic == "Grab" then
			blocks[target] = nil -- Grab beats block: the hit lands in full and the block ends
		elseif block and toAttacker.Magnitude > 0.1 and targetRoot.CFrame.LookVector:Dot(toAttacker.Unit) > 0 then
			amount *= 1 - block.reduce
		end
		if not Core.isEnemy(target) then
			for _, dome in domes do
				local inside = (targetRoot.Position - dome.position).Magnitude <= dome.radius
				if inside and (attackerRoot.Position - dome.position).Magnitude > dome.radius then
					amount *= 1 - dome.reduce
					if dome.cast.options.revealOnHit and attacker then
						Core.reveal(attacker, dome.cast.player)
					end
					break
				end
			end
		end
	end
	local armor = armors[target]
	if armor and now < armor.expires then
		amount *= 1 - armor.reduce
	end
	local absorb = absorbs[target]
	if absorb and now < absorb.expires then
		absorb.stored += math.max(amount, floor)
		amount *= absorb.taken
	end
	amount = math.max(amount, floor)
	if (defies[target] or 0) > now then
		local humanoid = Core.humanoid(target)
		if humanoid then
			amount = math.min(amount, math.max(humanoid.Health - 1, 0)) -- Last Stand: never below 1 HP
		end
	end
	return amount
end
table.insert(Core.incomingHooks, onIncoming)

local handlers: { [string]: Handler } = {}

-- Premonition: a short window; a hit inside it is negated and answered (riposte above).
function handlers.Parry(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	parries[character] = { cast = cast, expires = os.clock() + p.window + Core.mod(cast.player, "parryWindow") }
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 3 })
	return true
end

-- Alloy Plate: hold to block hits from the front and walk slowly. Ends on release, at the hold limit, on an
-- interrupt, or when the caster is Weighted or staggered.
function handlers.Block(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	if context.phase ~= "Start" then
		blocks[character] = nil -- Release: the loop below tidies up
		return true
	end
	local record = { cast = cast, expires = math.huge, reduce = p.reduce }
	blocks[character] = record
	character:SetAttribute("Blocking", true)
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 3 })
	task.spawn(function()
		local state = Core.state(character)
		while blocks[character] == record and Core.alive(character) do
			local pending = Core.pendingCasts[character] -- set for as long as the hold lasts
			if pending == nil or pending.technique ~= cast.technique.id then
				break
			end
			if Status.has(character, "Weighted") or os.clock() < state.staggerUntil then
				break
			end
			Status.selfSlow(character, 1 - p.walk, 0.3, "Block")
			task.wait(0.1)
		end
		if blocks[character] == record then
			blocks[character] = nil
		end
		Status.selfSlow(character, 0, 0, "Block")
		character:SetAttribute("Blocking", nil)
	end)
	return true
end

-- Crystal Ward: for a moment, melee attackers are chilled and hit back (projectiles would bounce back).
function handlers.Reflect(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	reflects[character] = { cast = cast, expires = os.clock() + p.window, thorn = p.thorn }
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 4 })
	return true
end

-- Pocket Ward: swallows the next hit; the recast (or, while Absorb has no recast window, the ward itself)
-- fires a bolt back.
local function pocketWard(cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: any): boolean
	local kit = context.kit
	if context.phase == "Recast" then
		context.closeRecast()
		kit.bolt(cast, root, root.Position + kit.flatLook(root, aim) * 30)
		return true
	end
	fx(cast, kit, { kind = "Ring", position = root.Position, radius = 3 })
	pockets[character] = {
		expires = os.clock() + PARAMS[cast.technique.id].window,
		swallow = function(attacker: Model)
			local own, attackerRoot = Core.root(character), Core.root(attacker)
			if Mechanics.byId.Absorb.recastWindow then
				context.openRecast()
			elseif own and attackerRoot and Core.alive(character) then
				kit.bolt(cast, own, attackerRoot.Position)
			end
		end,
	}
	return true
end

-- Static Aegis, Scarlet Reversal: take half of the damage for a while, then release what was stored as a burst.
function handlers.Absorb(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	if cast.technique.id == "Space.PocketWard" then
		return pocketWard(cast, character, root, aim, context)
	end
	local kit = context.kit
	local record = { cast = cast, expires = os.clock() + p.store, stored = 0, taken = p.taken }
	absorbs[character] = record
	fx(cast, kit, { kind = "Ring", position = root.Position, radius = 4 })
	task.delay(p.store, function()
		if absorbs[character] == record then
			absorbs[character] = nil
		end
		if record.stored <= 0 or not Core.alive(character) then
			return
		end
		local power = Core.power(cast.player)
		local scale = math.min(record.stored, p.cap * power) / (cast.coef * power)
		fx(cast, kit, { kind = "Blast", position = root.Position, radius = p.radius })
		for _, enemy in ReactionEngine.enemiesNear(root.Position, p.radius, nil, cast.player) do
			Hit.apply(cast, enemy, scale)
		end
	end)
	return true
end

-- Stone Carapace: super armor (no stagger or knockback), less damage, slower walk.
function handlers.Armor(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local expires = os.clock() + p.time
	Core.setArmor(character, "Armor", expires)
	armors[character] = { cast = cast, expires = expires, reduce = p.reduce }
	Status.selfSlow(character, 1 - p.walk, p.time, "Armor")
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 4 })
	return true
end

-- Prism Guard: a bubble where the caster stands; allies inside take less from attackers outside it.
function handlers.Dome(cast, _character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local part = Instance.new("Part")
	part.Name = "Dome"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * (p.radius * 2)
	part.Position = root.Position
	part.Color = context.kit.colorOf(cast)
	part.Material = Enum.Material.ForceField
	part.Transparency = 0.4
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part:SetAttribute("OwnerId", cast.player.UserId)
	part:SetAttribute("EntityKind", "Dome")
	part:SetAttribute("Domain", cast.domain)
	part.Parent = Core.entityFolder
	Debris:AddItem(part, p.time)
	local dome: Dome =
		{ cast = cast, expires = os.clock() + p.time, reduce = p.reduce, position = root.Position, radius = p.radius }
	table.insert(domes, dome)
	task.delay(p.time, function()
		table.remove(domes, table.find(domes, dome))
	end)
	return true
end

-- Orbit Guard: stones circle the caster; each one negates one incoming hit. The stones are welded to the caster's
-- root at fixed offsets, so the server writes no positions: the client Fx animates the orbit. Each stone carries
-- OrbitIndex / OrbitCount; the caster's OrbitStones attribute is how many are left.
function handlers.Orbit(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local old = orbits[character]
	if old then
		for _, stone in old.stones do
			stone:Destroy()
		end
		table.clear(old.stones) -- its loop ends on the next check
	end
	local stones: { BasePart } = {}
	for index = 1, p.stones do
		local angle = index * (2 * math.pi / p.stones)
		local stone = Instance.new("Part")
		stone.Name = "OrbitStone"
		stone.Shape = Enum.PartType.Ball
		stone.Size = Vector3.one * 1.2
		stone.Color = context.kit.colorOf(cast)
		stone.Material = Enum.Material.Slate
		stone.Anchored = false
		stone.Massless = true
		stone.CanCollide = false
		stone.CanQuery = false
		stone.CanTouch = false
		stone:SetAttribute("OwnerId", cast.player.UserId)
		stone:SetAttribute("EntityKind", "OrbitStone")
		stone:SetAttribute("Domain", cast.domain)
		stone:SetAttribute("OrbitIndex", index)
		stone:SetAttribute("OrbitCount", p.stones)
		stone.CFrame = root.CFrame * CFrame.new(math.cos(angle) * p.orbit, 0.5, math.sin(angle) * p.orbit)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = stone
		weld.Parent = stone
		stone.Parent = Core.entityFolder
		table.insert(stones, stone)
	end
	local record: Orbit = { stones = stones, expires = os.clock() + p.time }
	orbits[character] = record
	character:SetAttribute("OrbitStones", #stones)
	task.spawn(function()
		while os.clock() < record.expires and #stones > 0 and Core.alive(character) do
			task.wait(0.25)
		end
		for _, stone in stones do
			stone:Destroy()
		end
		if orbits[character] == record then
			orbits[character] = nil
			character:SetAttribute("OrbitStones", nil)
		end
	end)
	return true
end

-- Last Stand: for a while the caster cannot drop below 1 HP (see the hook).
function handlers.DeathDefy(cast, character, root, _aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	defies[character] = os.clock() + p.time
	fx(cast, context.kit, { kind = "Ring", position = root.Position, radius = 4 })
	return true
end

-- Restoring Spring also puts out Scorch on allies; Mercy Pulse and Ancestor's Blessing are the Aid frame as it is.
function handlers.Heal(cast, _character, _root, aim, context)
	local radius = Frames.byId.Aid.radius
	context.kit.aid(cast, aim, radius)
	if cast.technique.id == "Water.RestoringSpring" then
		for _, ally in context.kit.allies(aim, radius) do
			Status.consume(ally, "Scorch")
		end
	end
	return true
end

-- Antidote Ward: cleanse, clear Toxin, and no Toxin damage for a short while.
function handlers.Cleanse(cast, _character, _root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local radius = Frames.byId.Aid.radius
	context.kit.aid(cast, aim, radius)
	for _, ally in context.kit.allies(aim, radius) do
		Status.consume(ally, "Toxin")
		toxinGuards[ally] = os.clock() + p.resist
	end
	return true
end

-- Tailwind: speed for the caster and allies in a cone. Mind Link: faster casting for one ally (the caster when
-- no ally is near the aim). Haste Pulse and Harmony are the Aid frame as it is.
function handlers.Haste(cast, character, root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local kit = context.kit
	if cast.technique.id == "Wind.Tailwind" then
		local look = kit.flatLook(root, aim)
		fx(cast, kit, { kind = "Ring", position = root.Position, radius = 6 })
		for _, ally in kit.allies(root.Position, Frames.byId.Aid.range) do
			local offset = ((Core.root(ally) :: BasePart).Position - root.Position) * FLAT
			if ally == character or (offset.Magnitude > 0.1 and offset.Unit:Dot(look) >= p.cone) then
				Status.boostFor(ally, cast.options.allySpeed or 0.2, p.time)
			end
		end
		return true
	end
	local linked = nearestAlly(kit, aim, p.pick, character) or character
	local linkedRoot = Core.root(linked) :: BasePart
	linked:SetAttribute("HasteUntil", workspace:GetServerTimeNow() + p.time)
	fx(cast, kit, { kind = "Ring", position = linkedRoot.Position, radius = 3 })
	if linked ~= character then
		fx(cast, kit, { kind = "Beam", from = root.Position, to = linkedRoot.Position })
	end
	return true
end

-- Blood Thread on an ally: for a while, health either of the two gains is also given to the other. A pair has
-- one thread at a time (a new one replaces it), and health a thread gave is never shared on by any thread:
-- otherwise two threads over the same people would echo one heal back and forth up to full health.
local function shareHealing(cast: Hit.Cast, kit: any, character: Model, ally: Model, duration: number)
	local own, other = Core.humanoid(character), Core.humanoid(ally)
	if own == nil or other == nil then
		return
	end
	local token = {}
	for a, b in { [character] = ally, [ally] = character } do
		local links = threads[a] or weak()
		threads[a] = links
		links[b] = token
	end
	local function give(to: Model, amount: number)
		threadGiven[to] = (threadGiven[to] or 0) + Core.heal(to, amount, cast.player)
	end
	task.spawn(function()
		local lastOwn, lastOther = own.Health, other.Health
		local givenOwn, givenOther = threadGiven[character] or 0, threadGiven[ally] or 0
		local finish = os.clock() + duration
		local nextBeam = 0
		while
			os.clock() < finish
			and threads[character][ally] == token
			and Core.alive(character)
			and Core.alive(ally)
		do
			-- what each gained since the last look, without what threads (this one or another) gave them
			local gainOwn = own.Health - lastOwn - ((threadGiven[character] or 0) - givenOwn)
			local gainOther = other.Health - lastOther - ((threadGiven[ally] or 0) - givenOther)
			if gainOwn > 0.5 then
				give(ally, gainOwn)
			end
			if gainOther > 0.5 then
				give(character, gainOther)
			end
			lastOwn, lastOther = own.Health, other.Health
			givenOwn, givenOther = threadGiven[character] or 0, threadGiven[ally] or 0
			local a, b = Core.root(character), Core.root(ally)
			if a and b and os.clock() >= nextBeam then
				nextBeam = os.clock() + 1
				fx(cast, kit, { kind = "Beam", from = a.Position, to = b.Position })
			end
			task.wait(0.25)
		end
		if threads[character] and threads[character][ally] == token then
			threads[character][ally] = nil
			if threads[ally] then
				threads[ally][character] = nil
			end
		end
	end)
end

-- Blood Thread on an enemy: drains it in ticks, healing the caster for the damage, until it is out of range.
local function drain(cast: Hit.Cast, kit: any, character: Model, enemy: Model, p: { [string]: number })
	local perTick = (cast.options.heal or 0.4) / p.ticks
	task.spawn(function()
		for tick = 1, p.ticks do
			local own, enemyRoot = Core.root(character), Core.root(enemy)
			if own == nil or enemyRoot == nil or not Core.alive(character) or not Core.alive(enemy) then
				return
			end
			if (enemyRoot.Position - own.Position).Magnitude > p.range then
				Core.notice(cast.player, "Thread broken")
				return
			end
			fx(cast, kit, { kind = "Beam", from = own.Position, to = enemyRoot.Position })
			-- the first tick is the technique's hit (Sanguine, reactions); the rest is damage over time
			local dealt = if tick == 1
				then Hit.apply(cast, enemy, perTick / cast.coef)
				else Core.damage(
					enemy,
					{ source = cast.player, kind = "Dot", coef = perTick, domain = cast.domain }
				)
			Core.heal(character, dealt, cast.player)
			task.wait(p.period)
		end
	end)
end

function handlers.Tether(cast, character, _root, aim, context)
	local p = PARAMS[cast.technique.id]
	if p == nil then
		return false
	end
	local ally = nearestAlly(context.kit, aim, p.pick, character)
	if ally then
		shareHealing(cast, context.kit, character, ally, p.share)
		return true
	end
	local enemy = ReactionEngine.enemiesNear(aim, p.pick, nil, cast.player)[1]
	if enemy then
		drain(cast, context.kit, character, enemy, p)
	else
		Core.notice(cast.player, "No one at the aim point to link")
	end
	return true
end

return handlers
