--!strict
-- Persistent combat entities: fields, clouds, traps, walls, summons, decoys, gates and time anchors. Each is a
-- server part in workspace.CombatEntities with a per-player cap (oldest replaced). Also runs the field and
-- construct reactions (R08-R10, R13-R15, R17, R18, R20, R28) in a simple form.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = require(script.Parent.Core)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Hit)
local Hold = require(script.Parent.Hold)
local ReactionEngine = require(script.Parent.ReactionEngine)
local Status = require(script.Parent.Status)

export type Kind =
	"Field"
	| "Trail"
	| "Cloud"
	| "Trap"
	| "Wall"
	| "Summon"
	| "Decoy"
	| "Gate"
	| "Anchor"
	| "Lane"
	| "Mud"
	| "Segment" -- one breakable piece of a cage ring (no cap; it lives as long as its cage)
	| "Image" -- a visual-only marker with a script (afterimage)

export type Entity = {
	kind: Kind,
	owner: Player?,
	part: BasePart,
	exit: BasePart?,
	domain: string?,
	radius: number,
	created: number,
	expiry: number,
	nextTick: number,
	nextAttack: number,
	cast: Hit.Cast?,
	slots: number,
	summon: string?,
	health: number,
	maxHealth: number,
	baseHealth: number,
	reinforced: boolean,
	alloyed: boolean,
	living: boolean,
	cloud: boolean,
	grown: boolean,
	reacted: { [Entity]: boolean },
	gateLocks: { [Player]: number },
	lastDrift: number,
	-- set by mechanic handlers (Combat/Mechanics/Area) after the entity is created:
	act: ((entity: Entity, now: number) -> ())?, -- runs every tick while the entity lives
	onExpire: ((entity: Entity) -> ())?, -- runs once when its life runs out (not when it is replaced or broken)
	onTouch: ((entity: Entity, enemy: Model) -> ())?, -- walls: an enemy touches it (at most once per 2 s each)
	touched: { [Model]: number },
	empower: number?, -- field: the owner's summons inside deal this fraction more damage
	prefer: string?, -- summon: attacks enemies with this status first
	wakeAt: number?, -- summon: still climbing out of the ground until then (no moving, no attacks)
	focus: Model?, -- summon: the enemy its owner pointed it at (recast or the owner's own hits)
	goal: Vector3?, -- summon: a point its owner sent it to
	rushUntil: number?, -- summon: sprinting to a commanded target until then
	commandedAt: number?, -- summon: when its owner last commanded it (commands have a cooldown)
	flank: number?, -- summon in a pack: the side (radians) it takes round a target, so the pack surrounds it
	projectiles: string?, -- wall: what an enemy projectile does on it ("Reflect" or "Absorb")
	absorbLeft: number,
	removed: boolean, -- set by remove(): the update loop skips the rest of a tick for an entity that removed itself
}

local Entities = {}

local CAPS: { [string]: number } =
	{ Field = 2, Cloud = 2, Trap = 3, Wall = 2, Summon = 2, Decoy = 2, Gate = 1, Anchor = 1 }
local REACTION_COLOR = Color3.fromRGB(255, 205, 70)
local EMERGE = 1.1 -- seconds a melee summon takes to climb out of the ground
local MELEE_SPEED = 15 -- studs per second
local RUSH_SPEED = 32 -- answering a command
local MELEE_PERIOD = 1.2 -- seconds between a melee summon's strikes
local COMMAND_REACH = 8 -- a command lands on the enemy nearest the aim within this
local TAG_GRAB = 1.2 -- seconds a commanded melee summon holds its target for the owner
local COMMAND_GAP = 1.5 -- seconds between two commands to the same summon
local LEASH = 40 -- studs: a summon gives up a target this far from it or from its owner
local TICK = 0.1
-- kinds the Arcane group bonus (entityLife) keeps alive longer: fields, walls, traps and summons
local LONG_LIFE: { [string]: boolean } =
	{ Field = true, Trail = true, Cloud = true, Trap = true, Wall = true, Segment = true, Summon = true, Gate = true }

local list: { Entity } = {}

local function domainColor(domain: string?): Color3
	local data = if domain then Domains.byId[domain] else nil
	return if data then data.color else Color3.fromRGB(220, 220, 220)
end

local function makePart(shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = Core.entityFolder
	return part
end

local function disc(position: Vector3, radius: number, color: Color3, transparency: number): Part
	return makePart(
		Enum.PartType.Cylinder,
		Vector3.new(0.3, radius * 2, radius * 2),
		CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		transparency
	)
end

local function remove(entity: Entity)
	entity.removed = true
	local index = table.find(list, entity)
	if index then
		table.remove(list, index)
	end
	entity.part:Destroy()
	if entity.exit then
		entity.exit:Destroy()
	end
end

local function newEntity(
	kind: Kind,
	owner: Player?,
	part: BasePart,
	life: number,
	domain: string?,
	radius: number
): Entity
	local now = os.clock()
	if LONG_LIFE[kind] then
		life *= 1 + Core.mod(owner, "entityLife")
	elseif kind == "Decoy" then
		life += Core.mod(owner, "decoySeconds") -- Illusion Attuned
	end
	local entity: Entity = {
		kind = kind,
		owner = owner,
		part = part,
		exit = nil,
		domain = domain,
		radius = radius,
		created = now,
		expiry = now + life,
		nextTick = now,
		nextAttack = now + Frames.SUMMON_PERIOD,
		cast = nil,
		slots = 1,
		summon = nil,
		health = 0,
		maxHealth = 0,
		baseHealth = 0,
		reinforced = false,
		alloyed = false,
		living = false,
		cloud = false,
		grown = false,
		reacted = {},
		gateLocks = {},
		lastDrift = 0,
		touched = {},
		absorbLeft = 0,
		removed = false,
	}
	if owner then
		part:SetAttribute("OwnerId", owner.UserId)
	end
	-- the client Fx reads these two to pick the look (a handler may set a finer EntityKind, e.g. "Storm")
	part:SetAttribute("EntityKind", kind)
	part:SetAttribute("Domain", domain or "Basic")
	part:SetAttribute("Born", workspace:GetServerTimeNow()) -- the client plays a field's intro only when it is new
	return entity
end

--[[
	Adds an entity, removing the owner's oldest entities of the same kind beyond the cap.
]]
local function add(entity: Entity)
	local cap = CAPS[entity.kind]
	if cap and entity.kind == "Summon" then
		cap += Core.mod(entity.owner, "summonSlots") -- Undead Devoted
	end
	if cap and entity.owner then
		local used = entity.slots
		local owned = {}
		for _, other in list do
			if other.owner == entity.owner and other.kind == entity.kind then
				table.insert(owned, other)
				used += other.slots
			end
		end
		table.sort(owned, function(a, b)
			return a.created < b.created
		end)
		local index = 1
		while used > cap and owned[index] do
			used -= owned[index].slots
			remove(owned[index])
			index += 1
		end
	end
	table.insert(list, entity)
end

type Seen = { model: Model, root: BasePart, humanoid: Humanoid }

-- Every enemy with a root and a humanoid. The update loop takes one snapshot per tick and every entity in that
-- tick reads it, instead of each trap, wall and summon walking the enemy folder again.
local function scanEnemies(): { Seen }
	local seen = {}
	for _, model in Core.combatants() do -- enemies and PvP fighters; queries filter by their owner
		local root = Core.root(model)
		local humanoid = if root then Core.humanoid(model :: Model) else nil
		if root and humanoid then
			table.insert(seen, { model = model :: Model, root = root, humanoid = humanoid })
		end
	end
	return seen
end

local snapshot: { Seen }? = nil -- set only while the update loop runs

-- Calls visit(enemy, flat distance) for each living enemy standing in a circle on the ground. Measured flat: an
-- entity lies on the ground and a root is about 3 studs above it, so a plain distance check would shrink every
-- small trap to nothing.
local function eachEnemyIn(
	position: Vector3,
	radius: number,
	visit: (enemy: Model, distance: number) -> (),
	owner: Player? -- with an owner, their PvP opponents count too; without, enemies only
)
	for _, seen in snapshot or scanEnemies() do
		local fair = if owner then Core.hostileTo(owner, seen.model) else Core.isEnemy(seen.model)
		if fair and seen.humanoid.Health > 0 and seen.model.Parent then
			local offset = seen.root.Position - position
			local distance = (offset * Vector3.new(1, 0, 1)).Magnitude
			if distance <= radius and math.abs(offset.Y) <= 8 then
				visit(seen.model, distance)
			end
		end
	end
end

-- Enemies standing in a circle on the ground, nearest first.
local function enemiesIn(position: Vector3, radius: number, owner: Player?): { Model }
	local found: { Model } = {}
	local distances: { [Model]: number } = {}
	eachEnemyIn(position, radius, function(enemy, distance)
		table.insert(found, enemy)
		distances[enemy] = distance
	end, owner)
	table.sort(found, function(a, b)
		return distances[a] < distances[b]
	end)
	return found
end
Entities.enemiesIn = enemiesIn

local function tickCast(cast: Hit.Cast, coef: number, kind: "Direct" | "Summon"): Hit.Cast
	local copy = table.clone(cast)
	copy.coef = coef
	copy.kind = kind
	copy.marked = {}
	copy.reacted = {}
	copy.reactions = 0
	return copy
end

local function reactionPopup(position: Vector3, name: string, owner: Player?)
	Core.reaction(position, name, owner, nil)
end

function Entities.field(cast: Hit.Cast, position: Vector3, radius: number, life: number, kind: Kind?): Entity
	local options = cast.options
	local transparency = if options.cloud then 0.45 else 0.65
	local part = disc(position, radius, domainColor(cast.domain), transparency)
	if options.cloud then
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.new(radius * 2, radius * 1.2, radius * 2)
		part.CFrame = CFrame.new(position + Vector3.new(0, radius * 0.3, 0))
		part.Material = Enum.Material.ForceField
	end
	local entity = newEntity(kind or "Field", cast.player, part, life, cast.domain, radius)
	part:SetAttribute("Technique", cast.technique.id) -- the client dresses a technique's own field (Fx signatures)
	entity.cast = cast
	entity.living = options.living == true
	entity.cloud = options.cloud == true
	add(entity)
	return entity
end

--[[
	A non-damaging cloud (steam, a melt puddle, smoke). Enemies inside a steam or smoke cloud cannot see players.
]]
function Entities.cloud(position: Vector3, radius: number, duration: number, owner: Player?, kind: string)
	local color = if kind == "Puddle" then Domains.byId.Water.color else Color3.fromRGB(235, 235, 240)
	local part = makePart(
		Enum.PartType.Ball,
		Vector3.new(radius * 2, radius * 1.2, radius * 2),
		CFrame.new(position),
		color,
		0.4
	)
	part.Material = Enum.Material.ForceField
	local entity = newEntity("Cloud", owner, part, duration, if kind == "Puddle" then "Water" else nil, radius)
	part:SetAttribute("Domain", "Water") -- steam and puddles
	entity.cloud = kind ~= "Puddle"
	add(entity)
end

function Entities.trap(cast: Hit.Cast, position: Vector3, radius: number, life: number): Entity
	local part = disc(position + Vector3.new(0, 0.2, 0), radius, domainColor(cast.domain), 0.3)
	local entity = newEntity("Trap", cast.player, part, life, cast.domain, radius)
	entity.cast = cast
	add(entity)
	return entity
end

function Entities.wall(cast: Hit.Cast, position: Vector3, facing: Vector3, health: number, life: number): Entity
	local look = if facing.Magnitude > 0.1 then facing.Unit else Vector3.zAxis
	local part = makePart(
		Enum.PartType.Block,
		Vector3.new(10, 7, 1.5),
		CFrame.lookAt(position + Vector3.new(0, 3.5, 0), position + Vector3.new(0, 3.5, 0) + look),
		domainColor(cast.domain),
		0.2
	)
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = true
	local entity = newEntity("Wall", cast.player, part, life, cast.domain, 6)
	health *= 1 + Core.mod(cast.player, "entityHealth") -- Earth Devoted, Construct Attuned
	entity.cast = cast
	entity.health = health
	entity.maxHealth = health
	entity.baseHealth = health
	part:SetAttribute("Health", math.floor(health))
	if cast.options.absorb then
		entity.projectiles = "Absorb"
		entity.absorbLeft = cast.options.absorb
	end
	if cast.options.markOnTouch and cast.status then
		local status = cast.status
		entity.onTouch = function(_, enemy)
			Status.apply(enemy, status, cast.player, nil, false)
		end
	end
	add(entity)
	return entity
end

--[[
	A summon at `position`. `slots` below 1 makes a small pack fighter (smaller body, weaker). `delay` seconds
	before it starts climbing out of the ground (a pack comes out one after another).
]]
function Entities.summon(
	cast: Hit.Cast,
	position: Vector3,
	kind: string,
	slots: number,
	life: number,
	delay: number?
): Entity
	local size = if slots > 1 then 3.5 elseif slots < 1 then 1.9 else 2.4
	local part = makePart(
		if kind == "Melee" then Enum.PartType.Block else Enum.PartType.Ball,
		Vector3.new(size, size, size),
		CFrame.new(position + Vector3.new(0, size / 2 + 0.5, 0)),
		domainColor(cast.domain),
		if kind == "Decoy" then 0.5 else 0
	)
	part.Material = if kind == "Decoy" then Enum.Material.ForceField else Enum.Material.SmoothPlastic
	if kind == "Decoy" then
		life *= 1 + Core.mod(cast.player, "entityLife") -- a summoned decoy is a summon too
	end
	local entity = newEntity(if kind == "Decoy" then "Decoy" else "Summon", cast.player, part, life, cast.domain, 0)
	entity.cast = cast
	entity.slots = slots
	entity.summon = kind
	local late = delay or 0
	if late > 0 then
		part:SetAttribute("Born", workspace:GetServerTimeNow() + late) -- the client starts the climb out then
	end
	if kind == "Melee" then
		entity.wakeAt = os.clock() + late + EMERGE
		entity.nextAttack = os.clock() + late + EMERGE + 0.2
	end
	part:SetAttribute("Summon", kind) -- the client Fx picks the summon's look from this
	entity.health = Frames.byId.Summon.magnitude
		* math.min(slots, 1)
		* Core.power(cast.player)
		* (1 + Core.mod(cast.player, "entityHealth") + Core.mod(cast.player, "minionHealth"))
	entity.maxHealth = entity.health
	entity.baseHealth = entity.health
	part:SetAttribute("Health", math.floor(entity.health))
	add(entity)
	return entity
end

function Entities.decoy(owner: Player, position: Vector3, life: number): Entity
	local part =
		makePart(Enum.PartType.Block, Vector3.new(2, 5, 1), CFrame.new(position), Color3.fromRGB(255, 180, 255), 0.5)
	part.Material = Enum.Material.ForceField
	local entity = newEntity("Decoy", owner, part, life, "Illusion", 0)
	add(entity)
	return entity
end

--[[
	Building blocks for the mechanic handlers: make a part, register it as an entity (caps and cleanup apply),
	then set `act` / `onExpire` / `onTouch` on the returned entity.
]]
Entities.makePart = makePart
Entities.disc = disc
Entities.remove = remove
Entities.tickCast = tickCast

function Entities.spawn(
	kind: Kind,
	owner: Player?,
	part: BasePart,
	life: number,
	domain: string?,
	radius: number,
	health: number?
): Entity
	local entity = newEntity(kind, owner, part, life, domain, radius)
	if health then
		health *= 1 + Core.mod(owner, "entityHealth") -- cage segments, nodes
		entity.health, entity.maxHealth, entity.baseHealth = health, health, health
		part:SetAttribute("Health", math.floor(health))
	end
	add(entity)
	return entity
end

local function entityOf(part: BasePart): Entity?
	for _, entity in list do
		if entity.part == part then
			return entity
		end
	end
	return nil
end

--[[
	Damages a construct with health (wall, cage segment, summon) through its part. Breaks it at 0. Returns true
	if the part was a construct. Hook for enemy attacks and PvP: nothing hostile targets constructs yet.
]]
function Entities.damage(part: BasePart, amount: number): boolean
	local entity = entityOf(part)
	if entity == nil or entity.maxHealth <= 0 then
		return false
	end
	entity.health -= amount
	part:SetAttribute("Health", math.max(0, math.floor(entity.health)))
	if entity.health <= 0 then
		remove(entity)
	end
	return true
end

local function inWall(entity: Entity, position: Vector3, margin: number): boolean
	local size = entity.part.Size
	local offset = entity.part.CFrame:PointToObjectSpace(position)
	return math.abs(offset.X) <= size.X / 2 + 1
		and math.abs(offset.Y) <= size.Y / 2 + 3
		and math.abs(offset.Z) <= size.Z / 2 + margin
end

--[[
	Hook for enemy projectiles (none exist yet): what happens to one at this position. "Reflect" = send it back
	(Vector Wall), "Absorb" = remove it (Sonic Screen, counted), "Block" = any other wall, nil = nothing in the way.
]]
function Entities.projectileBlocked(position: Vector3): string?
	for _, entity in list do
		if (entity.kind == "Wall" or entity.kind == "Segment") and inWall(entity, position, 1) then
			if entity.projectiles == "Absorb" then
				entity.absorbLeft -= 1
				if entity.absorbLeft <= 0 then
					remove(entity)
				end
			end
			return entity.projectiles or "Block"
		end
	end
	return nil
end

--[[
	Hook for enemy projectiles (none exist yet): the speed factor at this position (Still Field halves it).
]]
function Entities.projectileSpeed(position: Vector3): number
	for _, entity in list do
		local cast = entity.cast
		if entity.kind == "Field" and cast and cast.options.slowProjectiles then
			if (entity.part.Position - position).Magnitude <= entity.radius then
				return 0.5
			end
		end
	end
	return 1
end

--[[
	Rain douses fire: removes Fire fields and trails overlapping the area.
]]
function Entities.douse(position: Vector3, radius: number)
	for index = #list, 1, -1 do
		local entity = list[index]
		if (entity.kind == "Field" or entity.kind == "Trail") and entity.domain == "Fire" then
			if (entity.part.Position - position).Magnitude <= radius + entity.radius then
				remove(entity)
			end
		end
	end
end

--[[
	The damage bonus for an owner's summon standing in one of their empowering fields (Grave Ring).
]]
local function empowerAt(owner: Player?, position: Vector3): number
	local best = 0
	for _, entity in list do
		if entity.empower and entity.owner == owner then
			if (entity.part.Position - position).Magnitude <= entity.radius then
				best = math.max(best, entity.empower)
			end
		end
	end
	return best
end

function Entities.gates(cast: Hit.Cast, entrance: Vector3, exit: Vector3, life: number)
	local color = domainColor(cast.domain)
	local first = disc(entrance + Vector3.new(0, 0.3, 0), 3, color, 0.2)
	local entity = newEntity("Gate", cast.player, first, life, cast.domain, 3)
	local exitPart = disc(exit + Vector3.new(0, 0.3, 0), 3, color, 0.2)
	exitPart:SetAttribute("EntityKind", "Gate")
	exitPart:SetAttribute("Domain", cast.domain)
	exitPart:SetAttribute("OwnerId", cast.player.UserId)
	entity.exit = exitPart
	add(entity)
end

function Entities.setAnchor(owner: Player, position: Vector3, life: number)
	local part = disc(position + Vector3.new(0, 0.2, 0), 1.5, Domains.byId.Time.color, 0.2)
	add(newEntity("Anchor", owner, part, life, "Time", 1.5))
end

--[[
	Removes the player's time anchor and returns where it was, or nil if there is none.
]]
function Entities.takeAnchor(owner: Player): Vector3?
	for _, entity in list do
		if entity.kind == "Anchor" and entity.owner == owner then
			local position = entity.part.Position
			remove(entity)
			return position
		end
	end
	return nil
end

--[[
	True if a position is inside a steam or smoke cloud (enemies cannot see in).
]]
function Entities.inCloud(position: Vector3): boolean
	for _, entity in list do
		if (entity.kind == "Cloud" or entity.kind == "Field") and entity.cloud then
			if (entity.part.Position - position).Magnitude <= entity.radius then
				return true
			end
		end
	end
	return false
end

--[[
	The nearest player-made decoy (or decoy summon) within range of a position, for enemy targeting.
]]
function Entities.decoyNear(position: Vector3, range: number): BasePart?
	local best, bestDistance = nil, range
	for _, entity in list do
		if entity.kind == "Decoy" then
			local distance = (entity.part.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = entity.part, distance
			end
		end
	end
	return best
end

--[[
	R13 Reinforce: +20% durability to allied constructs and summons in range, once each, never above 120%.
]]
function Entities.reinforce(position: Vector3, radius: number): number
	local count = 0
	for _, entity in list do
		if (entity.kind == "Wall" or entity.kind == "Summon") and not entity.reinforced then
			if (entity.part.Position - position).Magnitude <= radius then
				entity.reinforced = true
				entity.maxHealth = math.min(entity.maxHealth + entity.baseHealth * 0.2, entity.baseHealth * 1.2)
				entity.health = math.min(entity.health + entity.baseHealth * 0.2, entity.maxHealth)
				entity.part:SetAttribute("Health", math.floor(entity.health))
				reactionPopup(entity.part.Position, "Reinforce", entity.owner)
				count += 1
			end
		end
	end
	return count
end

--[[
	R15 Alloy Fortification: Metal reinforces allied Earth or Construct walls in range (repair 10%, max 120%).
]]
function Entities.alloy(position: Vector3, radius: number)
	for _, entity in list do
		if
			entity.kind == "Wall"
			and not entity.alloyed
			and (entity.domain == "Earth" or entity.domain == "Construct")
		then
			if (entity.part.Position - position).Magnitude <= radius then
				entity.alloyed = true
				entity.maxHealth = math.min(entity.maxHealth + entity.baseHealth * 0.1, entity.baseHealth * 1.2)
				entity.health = math.min(entity.health + entity.baseHealth * 0.1, entity.maxHealth)
				entity.part:SetAttribute("Health", math.floor(entity.health))
				reactionPopup(entity.part.Position, "Alloy Fortification", entity.owner)
			end
		end
	end
end

function Entities.repair(owner: Player, position: Vector3, radius: number, fraction: number): boolean
	local repaired = false
	for _, entity in list do
		if entity.owner == owner and (entity.kind == "Wall" or entity.kind == "Summon") then
			if (entity.part.Position - position).Magnitude <= radius and entity.health < entity.maxHealth then
				entity.health = math.min(entity.maxHealth, entity.health + entity.baseHealth * fraction)
				entity.part:SetAttribute("Health", math.floor(entity.health))
				repaired = true
			end
		end
	end
	return repaired
end

--[[
	Construct reactions for a Force or Fire area hit near allied ice or bone constructs: R08 Shard Burst, R10 Melt.
]]
function Entities.constructReactions(domain: string, position: Vector3, radius: number, trigger: Player)
	for index = #list, 1, -1 do
		local entity = list[index]
		if entity.kind ~= "Wall" or (entity.part.Position - position).Magnitude > radius + 5 then
			continue
		end
		local at = entity.part.Position
		if domain == "Force" and (entity.domain == "Frost" or entity.domain == "Undead") then
			remove(entity)
			reactionPopup(at, "Shard Burst", trigger)
			Core.fx({ kind = "Blast", position = at, radius = 6, color = REACTION_COLOR, reaction = "R08" })
			for count, enemy in enemiesIn(at, 6) do
				if count > 4 then
					break
				end
				Core.damage(enemy, { source = trigger, kind = "Reaction", coef = 0.35, domain = "R08" })
			end
		elseif domain == "Fire" and entity.domain == "Frost" then
			remove(entity)
			reactionPopup(at, "Melt", trigger)
			Entities.cloud(at - Vector3.new(0, 3, 0), 5, 3, trigger, "Puddle")
		end
	end
end

--[[
	R18 Disperse: a Wind burst removes steam and smoke clouds it covers.
]]
function Entities.disperse(position: Vector3, radius: number)
	for index = #list, 1, -1 do
		local entity = list[index]
		if entity.cloud and (entity.part.Position - position).Magnitude <= radius + entity.radius then
			reactionPopup(entity.part.Position, "Disperse", entity.owner)
			remove(entity)
		end
	end
end

function Entities.clearOwner(owner: Player)
	for index = #list, 1, -1 do
		if list[index].owner == owner then
			remove(list[index])
		end
	end
end

local function fieldPairs(entity: Entity, now: number)
	for _, other in list do
		if other == entity or other.kind ~= "Field" or entity.reacted[other] then
			continue
		end
		local a, b = entity.domain, other.domain
		local gap = (entity.part.Position - other.part.Position).Magnitude
		if gap > entity.radius + other.radius then
			continue
		end
		local middle = (entity.part.Position + other.part.Position) / 2
		if a == "Water" and b == "Frost" then
			entity.reacted[other] = true
			reactionPopup(middle, "Ice Lane", entity.owner)
			local lane = disc(middle, 4, Color3.fromRGB(200, 240, 255), 0.3)
			add(newEntity("Lane", entity.owner, lane, math.min(6, entity.expiry - now), "Frost", 4))
		elseif a == "Earth" and b == "Water" then
			entity.reacted[other] = true
			reactionPopup(middle, "Mud", entity.owner)
			local mud = disc(middle, 5, Color3.fromRGB(110, 80, 50), 0.2)
			add(newEntity("Mud", entity.owner, mud, math.min(5, entity.expiry - now), "Earth", 5))
		elseif a == "Nature" and b == "Water" and entity.living and not entity.grown then
			entity.grown = true
			entity.reacted[other] = true
			entity.radius *= 1.2
			entity.part.Size = Vector3.new(entity.part.Size.X, entity.radius * 2, entity.radius * 2)
			reactionPopup(entity.part.Position, "Overgrowth", entity.owner)
		elseif a == "Poison" and entity.cloud and b == "Wind" and now - entity.lastDrift >= 3 then
			entity.lastDrift = now
			local away = (entity.part.Position - other.part.Position) * Vector3.new(1, 0, 1)
			local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			entity.part.CFrame += direction * 6
			reactionPopup(entity.part.Position, "Toxic Drift", entity.owner)
		end
	end
end

-- The nearest enemy in a circle (no sort); with `prefer`, the nearest one carrying that status comes first.
local function nearestEnemy(position: Vector3, range: number, prefer: string?, owner: Player?): Model?
	local best: Model?, bestDistance = nil, math.huge
	local bestPreferred: Model?, preferredDistance = nil, math.huge
	eachEnemyIn(position, range, function(enemy, distance)
		if distance < bestDistance then
			best, bestDistance = enemy, distance
		end
		if prefer and distance < preferredDistance and Status.has(enemy, prefer) then
			bestPreferred, preferredDistance = enemy, distance
		end
	end, owner)
	return bestPreferred or best
end

local function summonAct(entity: Entity, now: number)
	local cast = entity.cast
	if cast == nil then
		return
	end
	local ownerRoot = Core.root(cast.player.Character)
	local position = entity.part.Position
	local kind = entity.summon
	if entity.wakeAt and now < entity.wakeAt then
		return -- still climbing out of the ground
	end
	local focusRoot = Core.root(entity.focus)
	if
		entity.focus
		and (
			not Core.alive(entity.focus)
			or focusRoot == nil
			or (focusRoot.Position - position).Magnitude > LEASH
			or (ownerRoot and (focusRoot.Position - ownerRoot.Position).Magnitude > LEASH)
		)
	then
		entity.focus = nil
	end
	if kind == "Melee" then
		-- its owner's pick first (command or the owner's own hits), else the nearest enemy
		local target = entity.focus or nearestEnemy(position, 40, entity.prefer, entity.owner)
		local targetRoot = Core.root(target)
		local speed = if entity.rushUntil and now < entity.rushUntil then RUSH_SPEED else MELEE_SPEED
		local goal = if targetRoot then targetRoot.Position else entity.goal
		local flank = entity.flank
		if goal and flank then
			-- a pack spreads round its target (or the commanded spot) instead of stacking on one side
			goal += Vector3.new(math.cos(flank), 0, math.sin(flank)) * (if targetRoot then 3 else 2.5)
		end
		if goal then
			local offset = (goal - position) * Vector3.new(1, 0, 1)
			local stop = if targetRoot and not flank then 3.5 else 0.5
			if offset.Magnitude > stop and offset.Magnitude > 0.05 then
				local step = offset.Unit * math.min(offset.Magnitude - stop, speed * TICK)
				entity.part.CFrame = CFrame.lookAlong(position + step, offset.Unit)
			elseif targetRoot then
				local face = (targetRoot.Position - position) * Vector3.new(1, 0, 1)
				if face.Magnitude > 0.05 then
					entity.part.CFrame = CFrame.lookAlong(position, face.Unit)
				end
			else
				entity.goal = nil
			end
		end
		if now < entity.nextAttack or target == nil or targetRoot == nil then
			return
		end
		if ((targetRoot.Position - position) * Vector3.new(1, 0, 1)).Magnitude > 6 then
			return
		end
		entity.nextAttack = now + MELEE_PERIOD
		local rushed = entity.rushUntil ~= nil and now < entity.rushUntil + 0.5
		entity.rushUntil = nil
		Core.fx({
			kind = "SummonStrike",
			summon = entity.part,
			target = target,
			color = domainColor(entity.domain),
			domain = entity.domain,
			grab = rushed,
		})
		local magnitude = Frames.SUMMON_HIT
			* (if entity.slots > 1 then 1.6 else math.max(entity.slots, 0.375))
			* (if rushed then 1.5 else 1)
		Hit.apply(tickCast(cast, magnitude, "Summon"), target, nil, empowerAt(entity.owner, position))
		if rushed then
			-- the commanded strike ends in a hold: the summon pins its target for the owner
			Hold.grab(nil, target, TAG_GRAB, Vector3.new(0, 0.5, -2.6), entity.part)
		end
		return
	elseif (kind == "Shield" or kind == "Repair") and ownerRoot then
		local offset = ownerRoot.Position + Vector3.new(2, 3, 2) - position
		entity.part.CFrame += offset * 0.3
	end
	if now < entity.nextAttack then
		return
	end
	-- Construct Devoted: turrets fire faster
	local rate = if kind == "Turret" then 1 + Core.mod(cast.player, "turretRate") else 1
	entity.nextAttack = now + Frames.SUMMON_PERIOD / rate
	local power = Core.power(cast.player)
	local magnitude = Frames.SUMMON_HIT * (if entity.slots > 1 then 1.6 else 1)
	-- Grave Ring: sent as hit bonus, so it stays inside Core's +35% clamp
	local empower = empowerAt(entity.owner, position)
	if kind == "Melee" or kind == "Ranged" or kind == "Turret" or kind == "Plant" then
		local reach = if kind == "Melee" then 6 else 30
		local target = nearestEnemy(position, reach, entity.prefer, entity.owner)
		local targetRoot = Core.root(target)
		if target and targetRoot then
			Core.fx({
				kind = "Beam",
				from = position,
				to = targetRoot.Position,
				color = domainColor(entity.domain),
				domain = entity.domain,
			})
			Hit.apply(tickCast(cast, magnitude, "Summon"), target, nil, empower)
		end
	elseif kind == "Shield" then
		for _, player in Players:GetPlayers() do
			local root = Core.root(player.Character)
			if player.Character and root and (root.Position - position).Magnitude <= 12 then
				Core.addShield(player.Character, magnitude * (1 + empower) * power, 4)
			end
		end
	elseif kind == "Repair" then
		Entities.repair(cast.player, position, 15, 0.1)
	end
end

--[[
	The owner commands their summons: at an enemy near the aim, they sprint to it and strike (a melee summon then
	holds it, the tag-team); at the ground, they go there. Returns false if the owner has no summon left.
]]
function Entities.command(owner: Player, aim: Vector3, techniqueId: string): boolean
	local target = nearestEnemy(aim, COMMAND_REACH, nil, owner)
	local any = false
	local now = os.clock()
	for _, entity in list do
		local mine = entity.owner == owner and entity.kind == "Summon" and not entity.removed
		if not (mine and entity.cast and entity.cast.technique.id == techniqueId) then
			continue
		end
		any = true
		-- a command is not a way to attack faster: one per COMMAND_GAP, and the strike comes no sooner than
		-- half its normal period after the last one
		if now - (entity.commandedAt or 0) >= COMMAND_GAP then
			entity.commandedAt = now
			entity.focus = target
			entity.goal = if target then nil else aim
			entity.rushUntil = now + 1.5
			entity.nextAttack = math.min(entity.nextAttack, math.max(now + 0.1, entity.nextAttack - MELEE_PERIOD / 2))
			Core.fx({
				kind = "SummonCommand",
				summon = entity.part,
				target = target,
				point = aim,
				color = domainColor(entity.domain),
			})
		end
	end
	return any
end

-- The owner hit an enemy: summons with no command of their own turn on it.
function Entities.assist(owner: Player, enemy: Model)
	for _, entity in list do
		if entity.owner == owner and entity.kind == "Summon" and entity.focus == nil and entity.goal == nil then
			entity.focus = enemy
		end
	end
end

local function gateAct(entity: Entity, now: number)
	local exit = entity.exit
	if exit == nil then
		return
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = Core.root(character)
		if character and root and (entity.gateLocks[player] or 0) < now then
			if (root.Position - entity.part.Position).Magnitude <= entity.radius then
				entity.gateLocks[player] = now + 2
				character:PivotTo(CFrame.new(exit.Position + Vector3.new(0, 3, 0)) * root.CFrame.Rotation)
				reactionPopup(exit.Position, "Gate Transit", player)
			end
		end
	end
end

local function fieldAct(entity: Entity, now: number)
	local cast = entity.cast
	if cast == nil then
		return
	end
	local frame = Frames.byId.Field
	local coef = cast.coef / math.max(frame.life, 1)
	local tick = tickCast(cast, coef, "Direct")
	for _, enemy in enemiesIn(entity.part.Position, entity.radius, entity.owner) do
		Hit.apply(tick, enemy)
		if cast.options.npcConfuse then
			Core.state(enemy).disruptUntil = now + 1.2
		end
	end
	fieldPairs(entity, now)
end

local function trapAct(entity: Entity, now: number)
	local cast = entity.cast
	if cast == nil then
		return
	end
	if cast.options.chain then
		if now >= entity.nextAttack then
			entity.nextAttack = now + Frames.SUMMON_PERIOD
			local target = nearestEnemy(entity.part.Position, 8, nil, entity.owner)
			local targetRoot = Core.root(target)
			if target and targetRoot then
				Core.fx({
					kind = "Beam",
					from = entity.part.Position,
					to = targetRoot.Position,
					color = domainColor(entity.domain),
					domain = entity.domain,
				})
				Hit.apply(tickCast(cast, cast.coef * 0.4, "Direct"), target)
			end
		end
		return
	end
	local target = nearestEnemy(entity.part.Position, entity.radius, nil, entity.owner)
	if target then
		Core.fx({
			kind = "Blast",
			position = entity.part.Position,
			radius = entity.radius,
			color = domainColor(entity.domain),
			domain = entity.domain,
		})
		Hit.apply(tickCast(cast, cast.coef, "Direct"), target)
		remove(entity)
	end
end

local function update(now: number)
	for index = #list, 1, -1 do
		local entity = list[index]
		if entity == nil then
			continue
		end
		if now >= entity.expiry or entity.part.Parent == nil then
			if entity.onExpire and entity.part.Parent then
				entity.onExpire(entity)
			end
			remove(entity)
			continue
		end
		local kind = entity.kind
		if entity.act then
			entity.act(entity, now)
			if entity.removed then
				continue -- it removed itself
			end
		end
		local onTouch = entity.onTouch
		if onTouch then
			eachEnemyIn(entity.part.Position, entity.part.Size.Magnitude, function(enemy)
				local root = Core.root(enemy)
				if root and (entity.touched[enemy] or 0) <= now and inWall(entity, root.Position, 2.5) then
					entity.touched[enemy] = now + 2
					onTouch(entity, enemy)
				end
			end)
		end
		if kind == "Wall" and entity.cast and entity.cast.options.follow then
			local root = Core.root(entity.cast.player.Character)
			if root then
				local front = root.Position + root.CFrame.LookVector * 5
				entity.part.CFrame = CFrame.lookAt(front, front + root.CFrame.LookVector)
			end
		end
		if kind == "Summon" then
			summonAct(entity, now)
		elseif kind == "Gate" then
			gateAct(entity, now)
		elseif kind == "Trap" then
			trapAct(entity, now)
		end
		if now < entity.nextTick then
			continue
		end
		entity.nextTick = now + 1
		if kind == "Field" or kind == "Trail" then
			fieldAct(entity, now)
		elseif kind == "Cloud" and entity.domain == "Water" then
			for _, enemy in enemiesIn(entity.part.Position, entity.radius, entity.owner) do
				if not Status.has(enemy, "Wet") then
					Status.apply(enemy, "Wet", entity.owner, nil, false)
				end
			end
		elseif kind == "Mud" then
			for _, enemy in enemiesIn(entity.part.Position, entity.radius, entity.owner) do
				Status.slowFor(enemy, 0.2, 1.1)
			end
		elseif kind == "Lane" then
			for _, player in Players:GetPlayers() do
				local root = Core.root(player.Character)
				if
					player.Character
					and root
					and (root.Position - entity.part.Position).Magnitude <= entity.radius + 2
				then
					Status.boostFor(player.Character, 0.25, 1.1)
				end
			end
		end
	end
end

function Entities.start()
	ReactionEngine.cloudSpawner = Entities.cloud
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < TICK then
			return
		end
		elapsed = 0
		snapshot = scanEnemies() -- one enemy scan for every entity this tick
		update(os.clock())
		snapshot = nil
	end)
	Players.PlayerRemoving:Connect(Entities.clearOwner)
end

return Entities
