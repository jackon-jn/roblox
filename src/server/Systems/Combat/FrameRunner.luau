--!strict
-- Executes a validated cast. A technique's mechanic (Shared.Abilities.Mechanics) is run by its handler in
-- Combat/Mechanics/*; a mechanic without a handler, or a handler that returns false, falls back to the frame's
-- baseline behaviour below (Bolt, Strike, Burst, Field, Dash, Guard, Aid, Wall, Summon, Trap).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = require(script.Parent.Core)
local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Entities = require(script.Parent.Entities)
local Frames = require(ReplicatedStorage.Shared.Abilities.Frames)
local Hit = require(script.Parent.Hit)
local Net = require(ReplicatedStorage.Shared.Net)
local Projectiles = require(script.Parent.Projectiles)
local ReactionEngine = require(script.Parent.ReactionEngine)
local Status = require(script.Parent.Status)

local FrameRunner = {}

--[[
	Passed to every mechanic handler. phase: "Fire" (normal), "Start" / "Release" (Hold mechanics: Start after the
	windup, Release when the key comes up or at maxHold, with hold = 0..1), "Recast" (second press of a Recast
	mechanic, recast = the open window). openRecast(data) opens the technique's recast window; closeRecast() ends it.
]]
export type Context = {
	phase: "Fire" | "Start" | "Release" | "Recast",
	hold: number,
	lob: boolean?, -- a Hold let go with a right click: thrown close in an arc instead of straight
	predicted: boolean?, -- the caster's client already started this move itself (do not send it Combat.Move)
	recast: { expires: number, step: number, data: { [string]: any } }?,
	openRecast: (data: { [string]: any }?) -> (),
	closeRecast: () -> (),
	kit: { [string]: any }?,
}

export type Handler = (cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3, context: Context) -> boolean

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
overlap.FilterDescendantsInstances = { Core.enemyFolder }
table.insert(Core.fightersChanged, function()
	overlap.FilterDescendantsInstances = Core.targetRoots() -- PvP fighters can be caught by area queries
end)

local guards: { [Model]: { expiry: number, cast: Hit.Cast } } = setmetatable({}, { __mode = "k" }) :: any

-- mechanic id -> handler, from every module in Combat/Mechanics
local handlers: { [string]: Handler } = {}
for _, module in script.Parent.Mechanics:GetChildren() do
	if module:IsA("ModuleScript") then
		for id, handler in (require :: any)(module) do
			assert(handlers[id] == nil, `mechanic {id} has two handlers`)
			handlers[id] = handler
		end
	end
end

local function colorOf(cast: Hit.Cast): Color3
	return Domains.byId[cast.domain].color
end

--[[
	The models those parts belong to that `owner` may hit: enemies, and their PvP opponents. Without an owner,
	enemies only.
]]
local function enemiesInParts(parts: { BasePart }, owner: Player?): { Model }
	local seen: { [Model]: boolean } = {}
	local found = {}
	for _, part in parts do
		local model = Core.modelFromPart(part)
		local fair = model ~= nil and (if owner then Core.hostileTo(owner, model) else Core.isEnemy(model))
		if model and fair and not seen[model] and Core.alive(model) then
			seen[model] = true
			table.insert(found, model)
		end
	end
	return found
end

local function areaHit(cast: Hit.Cast, position: Vector3, radius: number)
	for _, enemy in enemiesInParts(workspace:GetPartBoundsInRadius(position, radius, overlap), cast.player) do
		Hit.apply(cast, enemy)
	end
end

local function chain(cast: Hit.Cast, first: Model, count: number)
	local firstRoot = Core.root(first)
	if firstRoot == nil then
		return
	end
	for index, other in ReactionEngine.enemiesNear(firstRoot.Position, 10, first, cast.player) do
		if index > count then
			break
		end
		local otherRoot = Core.root(other)
		if otherRoot then
			Core.fx({
				kind = "Beam",
				from = firstRoot.Position,
				to = otherRoot.Position,
				color = colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
			})
		end
		Hit.apply(cast, other, 1 / (count + 1), Hit.chainBonus(cast, other))
	end
end

local function allies(position: Vector3, radius: number): { Model }
	local found = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = Core.root(character)
		if character and root and Core.alive(character) and (root.Position - position).Magnitude <= radius then
			table.insert(found, character)
		end
	end
	return found
end

local function conceal(character: Model, duration: number)
	local state = Core.state(character)
	state.concealUntil = math.max(state.concealUntil, os.clock() + duration)
	state.ambushUntil = math.max(state.ambushUntil, state.concealUntil) -- Illusion Devoted: first hit from stealth
	character:SetAttribute("Concealed", true)
	task.delay(duration, function()
		if os.clock() >= state.concealUntil then
			character:SetAttribute("Concealed", false)
		end
	end)
end

local function bolt(cast: Hit.Cast, root: BasePart, aim: Vector3)
	local frame = Frames.byId.Bolt
	local origin = root.Position + Vector3.new(0, 1, 0)
	local direction = aim - origin
	Projectiles.fire(
		origin,
		direction,
		Frames.BOLT_SPEED,
		frame.range,
		frame.radius,
		cast.options.pierce or 0,
		colorOf(cast),
		{ domain = cast.domain, technique = cast.technique.id },
		function(target, _position, index)
			Hit.apply(cast, target, if index > 1 then 0.65 else 1)
			if index == 1 and cast.options.chain then
				chain(cast, target, cast.options.chain)
			end
		end,
		nil,
		cast.player
	)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

--[[
	The ground point under a position (or the position itself if there is no ground nearby).
]]
local function groundBelow(position: Vector3, character: Model): Vector3
	groundParams.FilterDescendantsInstances = { character, Core.entityFolder, Core.enemyFolder }
	local result = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), groundParams)
	return if result then result.Position else position
end

local function flatLook(root: BasePart, aim: Vector3): Vector3
	local flat = (aim - root.Position) * Vector3.new(1, 0, 1)
	return if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
end

function FrameRunner.strike(cast: Hit.Cast, root: BasePart, reach: number, width: number, aim: Vector3)
	local look = flatLook(root, aim)
	local center = CFrame.lookAt(root.Position, root.Position + look) * CFrame.new(0, 0, -reach / 2 - 0.5)
	Core.fx({
		kind = "Slash",
		origin = root.Position,
		direction = look,
		range = reach,
		color = colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	local parts = workspace:GetPartBoundsInBox(center, Vector3.new(width, 7, reach + 1), overlap)
	for _, enemy in enemiesInParts(parts, cast.player) do
		Hit.apply(cast, enemy)
	end
	Entities.constructReactions(cast.domain, center.Position, reach / 2, cast.player)
end

local function burst(cast: Hit.Cast, position: Vector3, radius: number)
	local options = cast.options
	Core.fx({
		kind = "Blast",
		position = position,
		radius = radius,
		color = colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	if not options.nonDamaging then
		areaHit(cast, position, radius)
	end
	if options.heal then
		for _, ally in allies(position, radius) do
			Core.heal(ally, options.heal * Core.power(cast.player), cast.player)
		end
	end
	if cast.domain == "Wind" then
		Entities.disperse(position, radius)
	end
	Entities.constructReactions(cast.domain, position, radius, cast.player)
end

local function dash(cast: Hit.Cast, character: Model, root: BasePart, aim: Vector3)
	local frame = Frames.byId.Dash
	local options = cast.options
	local flat = (aim - root.Position) * Vector3.new(1, 0, 1)
	local direction = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
	local start = root.Position
	if options.decoy then
		Entities.decoy(cast.player, start, 4)
	end
	if options.teleport then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character, Core.entityFolder, Core.enemyFolder }
		local result = workspace:Raycast(start, direction * frame.range, params)
		local distance = if result then math.max(0, (result.Position - start).Magnitude - 2) else frame.range
		character:PivotTo(CFrame.new(start + direction * distance) * root.CFrame.Rotation)
		Core.fx({
			kind = "Ring",
			position = start,
			radius = 3,
			color = colorOf(cast),
			domain = cast.domain,
			technique = cast.technique.id,
		})
		Core.fx({
			kind = "Ring",
			position = start + direction * distance,
			radius = 3,
			color = colorOf(cast),
			domain = cast.domain,
			technique = cast.technique.id,
		})
	else
		local duration = 0.3
		Net.fire("Combat.Move", cast.player, direction, frame.range, duration)
		local hitAlready: { [Model]: boolean } = {}
		local finishAt = os.clock() + duration + 0.15
		local connection: RBXScriptConnection
		connection = RunService.Heartbeat:Connect(function()
			if os.clock() > finishAt or not Core.alive(character) then
				connection:Disconnect()
				return
			end
			local parts = workspace:GetPartBoundsInRadius(root.Position, frame.radius, overlap)
			for _, enemy in enemiesInParts(parts, cast.player) do
				if not hitAlready[enemy] then
					hitAlready[enemy] = true
					Hit.apply(cast, enemy)
				end
			end
		end)
		if options.trail then
			local trailCast = table.clone(cast)
			trailCast.coef = cast.coef * 0.5
			for step = 1, 3 do
				Entities.field(trailCast, start + direction * (frame.range * step / 3), 2.5, 2, "Trail")
			end
		end
	end
	if options.conceal then
		conceal(character, options.conceal)
	end
end

local function guard(cast: Hit.Cast, character: Model)
	local frame = Frames.byId.Guard
	local options = cast.options
	local power = Core.power(cast.player)
	Core.addShield(character, (options.shield or frame.magnitude) * power, frame.life)
	guards[character] = { expiry = os.clock() + frame.life, cast = cast }
	local root = Core.root(character)
	if root then
		Core.fx({
			kind = "Ring",
			position = root.Position,
			radius = 4,
			color = colorOf(cast),
			domain = cast.domain,
			technique = cast.technique.id,
		})
		if options.decoy then
			Entities.decoy(cast.player, root.Position + root.CFrame.RightVector * 4, frame.life)
		end
		if cast.domain == "Metal" then
			Entities.alloy(root.Position, 12)
		end
		if options.reinforce or cast.domain == "Rune" then
			Entities.reinforce(root.Position, 12)
		end
	end
end

local function aid(cast: Hit.Cast, position: Vector3, radius: number)
	local frame = Frames.byId.Aid
	local options = cast.options
	local power = Core.power(cast.player)
	local healCoef = if options.heal ~= nil then options.heal else frame.magnitude
	Core.fx({
		kind = "Ring",
		position = position,
		radius = radius,
		color = colorOf(cast),
		domain = cast.domain,
		technique = cast.technique.id,
	})
	local reinforced = if options.reinforce then Entities.reinforce(position, radius + 4) else 0
	for _, ally in allies(position, radius) do
		if healCoef > 0 then
			local amount = healCoef * power
			if cast.domain == "Light" and Status.consume(ally, "Blessing") then
				amount *= 1.15
				Core.reaction((Core.root(ally) :: BasePart).Position, "Renewed Grace", cast.player, ally)
			end
			Core.heal(ally, amount, cast.player)
		end
		if options.shield and reinforced == 0 then
			Core.addShield(ally, options.shield * power, 6)
		end
		if options.cleanse then
			Status.cleanseOne(ally)
		end
		if options.allyStatus then
			Status.apply(ally, options.allyStatus, cast.player, nil, true)
		end
		if options.allySpeed then
			Status.boostFor(ally, options.allySpeed, 4)
		end
		for attribute, amount in
			{ Energy = options.allyEnergy or 0, Stamina = options.allyStamina or 0 } :: { [string]: number }
		do
			local current = ally:GetAttribute(attribute)
			if amount > 0 and type(current) == "number" then
				ally:SetAttribute(attribute, math.min(100, current + amount))
			end
		end
		if options.allyHaste then
			ally:SetAttribute("HasteUntil", workspace:GetServerTimeNow() + 5)
		end
	end
	if cast.status then
		for _, enemy in ReactionEngine.enemiesNear(position, radius, nil, cast.player) do
			Status.apply(enemy, cast.status, cast.player, nil, false)
		end
	end
end

--[[
	Runs a cast after the server accepted it and its windup has passed.
]]
function FrameRunner.run(cast: Hit.Cast, character: Model, aim: Vector3, context: Context?)
	local root = Core.root(character)
	if root == nil then
		return
	end
	local technique = cast.technique
	local handler = handlers[technique.mechanic]
	if handler and context then
		context.kit = FrameRunner.kit
		if handler(cast, character, root, aim, context) then
			return
		end
	end
	if context and context.phase ~= "Fire" and context.phase ~= "Release" then
		return -- Start and Recast phases do nothing without a handler
	end
	local frame = Frames.byId[technique.frame]
	local options = cast.options
	local point = aim

	if options.speedBoost then
		Status.boostFor(character, options.speedBoost, 2)
	end
	if technique.frame == "Bolt" then
		bolt(cast, root, aim)
	elseif technique.frame == "Strike" then
		if options.repair and Entities.repair(cast.player, root.Position + root.CFrame.LookVector * 4, 6, 0.25) then
			Core.fx({
				kind = "Ring",
				position = root.Position + root.CFrame.LookVector * 4,
				radius = 3,
				color = colorOf(cast),
				domain = cast.domain,
				technique = cast.technique.id,
			})
			return
		end
		FrameRunner.strike(cast, root, frame.range, frame.radius * 2, aim)
	elseif technique.frame == "Burst" then
		Core.fx({
			kind = "Telegraph",
			position = point,
			radius = frame.radius,
			duration = options.delayed or 0.2,
			color = colorOf(cast),
			domain = cast.domain,
			technique = cast.technique.id,
		})
		if options.pull then
			for _, enemy in ReactionEngine.enemiesNear(point, frame.radius + 4, nil, cast.player) do
				local enemyRoot = Core.root(enemy)
				if enemyRoot then
					local offset = point - enemyRoot.Position
					local pull = options.pull * (1 + Core.mod(cast.player, "displacement"))
					Status.shove(enemy, offset.Unit * math.min(pull, offset.Magnitude))
				end
			end
		end
		if options.delayed then
			task.delay(options.delayed, function()
				if cast.player.Parent and Core.alive(character) then
					burst(Hit.delayed(cast), point, frame.radius)
				end
			end)
		else
			burst(cast, point, frame.radius)
		end
	elseif technique.frame == "Field" and options.gates then
		Entities.gates(cast, groundBelow(root.Position + root.CFrame.LookVector * 3, character), point, frame.life)
	elseif technique.frame == "Field" then
		Entities.field(cast, point, frame.radius, frame.life)
		if options.decoy then
			Entities.decoy(cast.player, point + Vector3.new(2, 2.5, 0), frame.life)
			Entities.decoy(cast.player, point + Vector3.new(-2, 2.5, 0), frame.life)
		end
		if options.pull then
			for _, enemy in ReactionEngine.enemiesNear(point, frame.radius + 2, nil, cast.player) do
				local enemyRoot = Core.root(enemy)
				if enemyRoot then
					local offset = point - enemyRoot.Position
					if Core.isBoss(enemy) then
						Status.slowFor(enemy, 0.2, frame.life)
					else
						local pull = options.pull * (1 + Core.mod(cast.player, "displacement"))
						Status.shove(enemy, offset.Unit * math.min(pull, offset.Magnitude))
					end
				end
			end
		end
	elseif technique.frame == "Dash" then
		dash(cast, character, root, aim)
	elseif technique.frame == "Guard" then
		guard(cast, character)
	elseif technique.frame == "Aid" then
		local near = (aim - root.Position).Magnitude <= frame.range
		aid(cast, if near then aim else root.Position, frame.radius)
	elseif technique.frame == "Wall" then
		local facing = (root.Position - point) * Vector3.new(1, 0, 1)
		local look = flatLook(root, aim)
		local tooClose = ((point - root.Position) * Vector3.new(1, 0, 1)).Magnitude < 4
		local position = if options.follow or tooClose then groundBelow(root.Position + look * 6, character) else point
		Entities.wall(cast, position, facing, frame.magnitude * Core.power(cast.player), frame.life)
	elseif technique.frame == "Summon" then
		Entities.summon(cast, point, options.summon or "Melee", options.slots or 1, frame.life)
	elseif technique.frame == "Trap" then
		if options.anchor then
			Entities.setAnchor(cast.player, groundBelow(root.Position, character), frame.life * 2)
		elseif options.gates then
			Entities.gates(cast, groundBelow(root.Position + root.CFrame.LookVector * 3, character), point, frame.life)
		else
			Entities.trap(cast, point, frame.radius, frame.life)
		end
	end
end

--[[
	Called when an enemy lands a melee hit on a player: guard techniques react to the attacker.
]]
function FrameRunner.onGuardedHit(character: Model, attacker: Model)
	local active = guards[character]
	if active == nil or os.clock() > active.expiry then
		guards[character] = nil
		return
	end
	local cast = active.cast
	if cast.options.reflect and cast.status then
		Status.apply(attacker, cast.status, cast.player, nil, false)
		guards[character] = nil
	end
	if cast.options.revealOnHit then
		Core.reveal(attacker, cast.player)
	end
end

local STRING_STEP = 2.5 -- each hit of the string steps the attacker forward (studs)
local STRING_KNOCKBACK = 14 -- the last hit
local STRING_REACH = 3.2 -- the string stops stepping this close to an enemy
local WALL_SLAM_STAGGER = 30
local stringWall = RaycastParams.new()
stringWall.FilterType = Enum.RaycastFilterType.Exclude

--[[
	A basic attack: one hit of the 4-hit string (step 1..last). Each hit steps forward; the last hit is heavier and
	knocks back, and a target knocked into a wall is staggered. While an aura (Ember Mantle) burns on the attacker,
	the string carries its domain: coloured, and each hit sets the domain's status.
]]
function FrameRunner.basic(player: Player, root: BasePart, aim: Vector3, step: number, last: number)
	local look = flatLook(root, aim)
	local character = root.Parent :: Model
	local mantle = character:GetAttribute("Mantle")
	local domain = if type(mantle) == "string" and Domains.byId[mantle] then mantle else nil
	local finisher = step == last
	-- step in, but stop at arm's length from the nearest enemy ahead (never run into or past it)
	local stepLength = STRING_STEP
	local ahead = workspace:GetPartBoundsInBox(
		CFrame.lookAt(root.Position, root.Position + look) * CFrame.new(0, 0, -5),
		Vector3.new(6, 7, 10),
		overlap
	)
	for _, enemy in enemiesInParts(ahead, player) do
		local enemyRoot = Core.root(enemy)
		if enemyRoot then
			local gap = ((enemyRoot.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
			stepLength = math.min(stepLength, math.max(gap - STRING_REACH, 0))
		end
	end
	if stepLength > 0.2 then
		Net.fire("Combat.Move", player, look, stepLength, 0.1, false)
	end
	Core.fx({
		kind = "Slash",
		origin = root.Position,
		direction = look,
		range = 5,
		color = if domain then Domains.byId[domain].color else Color3.fromRGB(235, 235, 235),
		domain = domain or "Basic",
		caster = character,
		step = step,
		finisher = finisher,
	})
	-- HuntReach: a server-set bonus (Hunt streak tier 30) on the character, at most +25% reach
	local huntReach = character:GetAttribute("HuntReach")
	local reachScale = 1 + (if type(huntReach) == "number" then math.clamp(huntReach, 0, 0.25) else 0)
	local center = CFrame.lookAt(root.Position, root.Position + look) * CFrame.new(0, 0, -3.5 * reachScale)
	local parts = workspace:GetPartBoundsInBox(center, Vector3.new(6, 7, 7 * reachScale), overlap)
	for _, enemy in enemiesInParts(parts, player) do
		Entities.assist(player, enemy)
		Core.damage(
			enemy,
			{ source = player, kind = "Basic", coef = Frames.BASIC_ATTACK * (if finisher then 1.6 else 1) }
		)
		if domain then
			local status = Domains.byId[domain].status
			if status then
				Status.apply(enemy, status, player, nil, true)
			end
		end
		if finisher then
			local enemyRoot = Core.root(enemy)
			Status.shove(enemy, look * STRING_KNOCKBACK)
			if enemyRoot then
				stringWall.FilterDescendantsInstances = { Core.entityFolder, Core.enemyFolder, character }
				local wall = workspace:Raycast(enemyRoot.Position, look * (STRING_KNOCKBACK + 2), stringWall)
				if wall then
					Core.addStagger(enemy, WALL_SLAM_STAGGER)
					Core.fx({
						kind = "WallSlam",
						position = wall.Position,
						normal = wall.Normal,
						color = if domain then Domains.byId[domain].color else Color3.fromRGB(235, 235, 235),
						delay = (wall.Position - enemyRoot.Position).Magnitude / STRING_KNOCKBACK * 0.2,
					})
				end
			end
		end
	end
end

function FrameRunner.clear(character: Model)
	guards[character] = nil
end

-- Helpers the mechanic handlers reuse (passed in context.kit to avoid a require cycle).
FrameRunner.kit = {
	colorOf = colorOf,
	enemiesInParts = enemiesInParts,
	areaHit = areaHit,
	chain = chain,
	allies = allies,
	conceal = conceal,
	bolt = bolt,
	burst = burst,
	dash = dash,
	guard = guard,
	aid = aid,
	strike = FrameRunner.strike,
	groundBelow = groundBelow,
	flatLook = flatLook,
	overlap = overlap,
}

return FrameRunner
