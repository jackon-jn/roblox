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
}

local Entities = {}

local CAPS: { [string]: number } =
	{ Field = 2, Cloud = 2, Trap = 3, Wall = 2, Summon = 2, Decoy = 2, Gate = 1, Anchor = 1 }
local REACTION_COLOR = Color3.fromRGB(255, 205, 70)
local TICK = 0.1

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
	}
	if owner then
		part:SetAttribute("OwnerId", owner.UserId)
	end
	part:SetAttribute("EntityKind", kind)
	return entity
end

--[[
	Adds an entity, removing the owner's oldest entities of the same kind beyond the cap.
]]
local function add(entity: Entity)
	local cap = CAPS[entity.kind]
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

local function enemiesIn(position: Vector3, radius: number): { Model }
	return ReactionEngine.enemiesNear(position, radius, nil)
end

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

function Entities.field(cast: Hit.Cast, position: Vector3, radius: number, life: number, kind: Kind?)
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
	entity.cast = cast
	entity.living = options.living == true
	entity.cloud = options.cloud == true
	add(entity)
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
	entity.cloud = kind ~= "Puddle"
	add(entity)
end

function Entities.trap(cast: Hit.Cast, position: Vector3, radius: number, life: number)
	local part = disc(position + Vector3.new(0, 0.2, 0), radius, domainColor(cast.domain), 0.3)
	local entity = newEntity("Trap", cast.player, part, life, cast.domain, radius)
	entity.cast = cast
	add(entity)
end

function Entities.wall(cast: Hit.Cast, position: Vector3, facing: Vector3, health: number, life: number)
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
	entity.cast = cast
	entity.health = health
	entity.maxHealth = health
	entity.baseHealth = health
	part:SetAttribute("Health", health)
	add(entity)
	if cast.options.markOnTouch and cast.status then
		for _, enemy in enemiesIn(position, 7) do
			Status.apply(enemy, cast.status, cast.player, nil, false)
		end
	end
end

function Entities.summon(cast: Hit.Cast, position: Vector3, kind: string, slots: number, life: number)
	local size = if slots > 1 then 3.5 else 2.4
	local part = makePart(
		if kind == "Melee" then Enum.PartType.Block else Enum.PartType.Ball,
		Vector3.new(size, size, size),
		CFrame.new(position + Vector3.new(0, size / 2 + 0.5, 0)),
		domainColor(cast.domain),
		if kind == "Decoy" then 0.5 else 0
	)
	part.Material = if kind == "Decoy" then Enum.Material.ForceField else Enum.Material.SmoothPlastic
	local entity = newEntity(if kind == "Decoy" then "Decoy" else "Summon", cast.player, part, life, cast.domain, 0)
	entity.cast = cast
	entity.slots = slots
	entity.summon = kind
	entity.health = Frames.byId.Summon.magnitude * Core.power(cast.player)
	entity.maxHealth = entity.health
	entity.baseHealth = entity.health
	add(entity)
end

function Entities.decoy(owner: Player, position: Vector3, life: number)
	local part =
		makePart(Enum.PartType.Block, Vector3.new(2, 5, 1), CFrame.new(position), Color3.fromRGB(255, 180, 255), 0.5)
	part.Material = Enum.Material.ForceField
	add(newEntity("Decoy", owner, part, life, "Illusion", 0))
end

function Entities.gates(cast: Hit.Cast, entrance: Vector3, exit: Vector3, life: number)
	local color = domainColor(cast.domain)
	local first = disc(entrance + Vector3.new(0, 0.3, 0), 3, color, 0.2)
	local entity = newEntity("Gate", cast.player, first, life, cast.domain, 3)
	entity.exit = disc(exit + Vector3.new(0, 0.3, 0), 3, color, 0.2)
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

local function nearestEnemy(position: Vector3, range: number): Model?
	return enemiesIn(position, range)[1]
end

local function summonAct(entity: Entity, now: number)
	local cast = entity.cast
	if cast == nil then
		return
	end
	local ownerRoot = Core.root(cast.player.Character)
	local position = entity.part.Position
	local kind = entity.summon
	if kind == "Melee" then
		local target = nearestEnemy(position, 40)
		local targetRoot = Core.root(target)
		if targetRoot then
			local offset = (targetRoot.Position - position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > 4 then
				entity.part.CFrame += offset.Unit * math.min(offset.Magnitude - 3, 12 * TICK)
			end
		end
	elseif (kind == "Shield" or kind == "Repair") and ownerRoot then
		local offset = ownerRoot.Position + Vector3.new(2, 3, 2) - position
		entity.part.CFrame += offset * 0.3
	end
	if now < entity.nextAttack then
		return
	end
	entity.nextAttack = now + Frames.SUMMON_PERIOD
	local power = Core.power(cast.player)
	local magnitude = Frames.SUMMON_HIT * (if entity.slots > 1 then 1.6 else 1)
	if kind == "Melee" or kind == "Ranged" or kind == "Turret" or kind == "Plant" then
		local reach = if kind == "Melee" then 6 else 30
		local target = nearestEnemy(position, reach)
		local targetRoot = Core.root(target)
		if target and targetRoot then
			Core.fx({
				kind = "Beam",
				from = position,
				to = targetRoot.Position,
				color = domainColor(entity.domain),
				domain = entity.domain,
			})
			Hit.apply(tickCast(cast, magnitude, "Summon"), target)
		end
	elseif kind == "Shield" then
		for _, player in Players:GetPlayers() do
			local root = Core.root(player.Character)
			if player.Character and root and (root.Position - position).Magnitude <= 12 then
				Core.addShield(player.Character, magnitude * power, 4)
			end
		end
	elseif kind == "Repair" then
		Entities.repair(cast.player, position, 15, 0.1)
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
	for _, enemy in enemiesIn(entity.part.Position, entity.radius) do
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
			local target = nearestEnemy(entity.part.Position, 8)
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
	local target = enemiesIn(entity.part.Position, entity.radius)[1]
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
			remove(entity)
			continue
		end
		local kind = entity.kind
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
			for _, enemy in enemiesIn(entity.part.Position, entity.radius) do
				if not Status.has(enemy, "Wet") then
					Status.apply(enemy, "Wet", entity.owner, nil, false)
				end
			end
		elseif kind == "Mud" then
			for _, enemy in enemiesIn(entity.part.Position, entity.radius) do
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
		elseif kind == "Wall" and entity.cast and entity.cast.options.markOnTouch and entity.cast.status then
			for _, enemy in enemiesIn(entity.part.Position, 7) do
				Status.apply(enemy, entity.cast.status, entity.owner, nil, false)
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
		update(os.clock())
	end)
	Players.PlayerRemoving:Connect(Entities.clearOwner)
end

return Entities
