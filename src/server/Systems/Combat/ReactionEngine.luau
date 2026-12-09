--!strict
-- Picks and runs status-pair reactions (Ability GDD section 11, 13): first match in R-number order, one per target
-- per cast, at most 3 per cast, per-target locks. Reaction effects never trigger further reactions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Core)
local ReactionData = require(ReplicatedStorage.Shared.Abilities.Reactions)
local Status = require(script.Parent.Status)

export type CastContext = { id: number, reactions: number, reacted: { [Model]: boolean } }

local ReactionEngine = {}

local REACTION_COLOR = Color3.fromRGB(255, 205, 70)
local HIT_REACTIONS: { ReactionData.Reaction } = {}
for _, reaction in ReactionData.list do
	if reaction.kind == "Hit" then
		table.insert(HIT_REACTIONS, reaction)
	end
end

ReactionEngine.cloudSpawner =
	nil :: ((position: Vector3, radius: number, duration: number, owner: Player?, kind: string) -> ())?

local function pairMatches(pair: ReactionData.Pair, reaction: ReactionData.Reaction, domain: string): boolean
	if pair.domain == "*" then
		return domain ~= reaction.except
	end
	return pair.domain == domain
end

--[[
	The reaction an incoming hit of a domain would trigger on a target, and the status it uses, or nil.
]]
function ReactionEngine.select(target: Model, domain: string, cast: CastContext?): (ReactionData.Reaction?, string?)
	local state = Core.states[target]
	if state == nil then
		return nil, nil
	end
	if cast and (cast.reactions >= ReactionData.MAX_PER_CAST or cast.reacted[target]) then
		return nil, nil
	end
	local now = os.clock()
	for _, reaction in HIT_REACTIONS do
		if (state.locks[reaction.id] or 0) > now then
			continue
		end
		for _, pair in reaction.pairs :: { ReactionData.Pair } do
			local record = state.statuses[pair.status]
			if record and record.expiry > now and not record.noReact and pairMatches(pair, reaction, domain) then
				return reaction, pair.status
			end
		end
	end
	return nil, nil
end

-- Enemies (and, with an `owner`, their PvP opponents) within `radius`, nearest first.
local function enemiesNear(position: Vector3, radius: number, except: Model?, owner: Player?): { Model }
	local found: { Model } = {}
	local distances: { [Model]: number } = {}
	local pool: { Instance } = if owner then Core.combatants() :: any else Core.enemyFolder:GetChildren()
	for _, item in pool do
		if not item:IsA("Model") then
			continue
		end
		local model = item :: Model
		local fair = if owner then Core.hostileTo(owner, model) else true
		if model ~= except and fair and Core.alive(model) then
			local root = Core.root(model)
			local distance = if root then (root.Position - position).Magnitude else math.huge
			if distance <= radius then
				table.insert(found, model)
				distances[model] = distance
			end
		end
	end
	-- sorted by the distances measured above: the comparator must not look anything up in the instance tree
	table.sort(found, function(a, b)
		return distances[a] < distances[b]
	end)
	return found
end
ReactionEngine.enemiesNear = enemiesNear

local function addStamina(player: Player?, amount: number)
	local character = if player then player.Character else nil
	if character then
		local current = character:GetAttribute("Stamina")
		character:SetAttribute("Stamina", math.min(100, (if type(current) == "number" then current else 0) + amount))
	end
end

local function nearestAlly(player: Player, position: Vector3): Model?
	local best, bestDistance = player.Character, math.huge
	for _, other in Players:GetPlayers() do
		local character = other.Character
		local root = Core.root(character)
		if other ~= player and character and root and Core.alive(character) then
			local distance = (root.Position - position).Magnitude
			if distance < 30 and distance < bestDistance then
				best, bestDistance = character, distance
			end
		end
	end
	return best
end

--[[
	Runs a chosen reaction on a target. The trigger owner gets the reaction; the player who applied the consumed
	status gets an assist.
]]
function ReactionEngine.run(
	reaction: ReactionData.Reaction,
	target: Model,
	statusId: string,
	trigger: Player?,
	cast: CastContext?
)
	local root = Core.root(target)
	if root == nil then
		return
	end
	local position = root.Position
	local state = Core.state(target)
	local now = os.clock()
	local record = if reaction.consume then Status.consume(target, statusId) else state.statuses[statusId]
	state.locks[reaction.id] = now + reaction.lock
	if cast then
		cast.reactions += 1
		cast.reacted[target] = true
	end
	Core.reaction(position, reaction.name, trigger, target)
	local marker = if record then record.owner else nil
	if marker and trigger and marker ~= trigger then
		Core.notice(marker, `Assist: {reaction.name}`)
	end

	local power = Core.power(trigger)
	-- class bonuses: Elemental reactions, Convergence's first reaction of a cast, Rune detonations (R35)
	local scale = 1
		+ Core.mod(trigger, "reactionDamage")
		+ (if cast and cast.reactions == 1 then Core.mod(trigger, "firstReaction") else 0)
		+ (if reaction.id == "R35" then Core.mod(trigger, "detonation") else 0)
	local function reactionHit(model: Model, coef: number)
		Core.damage(model, { source = trigger, kind = "Reaction", coef = coef * scale, domain = reaction.id })
	end

	if reaction.damage then
		reactionHit(target, reaction.damage)
	end
	if reaction.splash then
		local splash = reaction.splash
		Core.fx({
			kind = "Blast",
			position = position,
			radius = splash.radius,
			color = REACTION_COLOR,
			reaction = reaction.id,
		})
		for index, model in enemiesNear(position, splash.radius, nil) do
			if index > splash.max then
				break
			end
			reactionHit(model, splash.coef)
		end
	end
	if reaction.arc then
		local arc = reaction.arc
		local targets = enemiesNear(position, arc.radius, target)
		local count = math.min(arc.count, #targets)
		for index = 1, count do
			local other = targets[index]
			local otherRoot = Core.root(other)
			if otherRoot then
				Core.fx({
					kind = "Beam",
					from = position,
					to = otherRoot.Position,
					color = REACTION_COLOR,
					reaction = reaction.id,
				})
			end
			reactionHit(other, arc.coef / count)
		end
	end
	if reaction.freeze then
		if Core.isBoss(target) then
			Status.apply(target, "Frozen", trigger, nil, false)
		else
			-- Frost Devoted: a longer freeze, never on players
			local npcFreeze = reaction.freeze + (if Core.perk(trigger, "LongFreeze") then 0.3 else 0)
			state.frozenUntil = now + (if Players:GetPlayerFromCharacter(target) then 0.6 else npcFreeze)
			Status.apply(target, "Frozen", trigger, nil, false)
		end
	end
	if reaction.stagger then
		Core.addStagger(target, reaction.stagger)
	end
	if reaction.applyStatus then
		Status.apply(target, reaction.applyStatus, trigger, nil, true)
	end
	if reaction.spread then
		local spread = reaction.spread
		for index, model in enemiesNear(position, spread.radius, target) do
			if index > spread.count then
				break
			end
			Status.apply(model, spread.status, trigger, nil, true)
		end
	end
	if reaction.cloud and ReactionEngine.cloudSpawner then
		local kind = if reaction.id == "R10" then "Puddle" else "Steam"
		ReactionEngine.cloudSpawner(position, reaction.cloud.radius, reaction.cloud.duration, trigger, kind)
	end
	if reaction.heal and trigger and trigger.Character then
		local humanoid = Core.humanoid(trigger.Character)
		if humanoid then
			local amount = math.min(reaction.heal * power, (reaction.healCap or 1) * humanoid.MaxHealth)
			Core.heal(trigger.Character, amount, trigger)
		end
	end
	if reaction.shieldAlly and trigger then
		local ally = nearestAlly(trigger, position)
		if ally then
			Core.addShield(ally, reaction.shieldAlly * power, 6)
		end
	end
	if reaction.delayed then
		local delayed = reaction.delayed
		task.delay(delayed.delay, function()
			if Core.alive(target) then
				Core.fx({
					kind = "Blast",
					position = position,
					radius = 3,
					color = REACTION_COLOR,
					reaction = reaction.id,
				})
				reactionHit(target, delayed.coef)
			end
		end)
	end
	if reaction.healCut then
		state.healCut = reaction.healCut.frac
		state.healCutUntil = now + reaction.healCut.duration
	end
	if reaction.stamina then
		addStamina(trigger, reaction.stamina)
		if marker ~= trigger then
			addStamina(marker, reaction.stamina)
		end
	end
	if reaction.pull then
		local strength = reaction.pull.strength * (1 + Core.mod(trigger, "displacement"))
		for _, model in enemiesNear(position, reaction.pull.radius, target) do
			local otherRoot = Core.root(model)
			if otherRoot then
				local offset = position - otherRoot.Position
				Status.shove(model, offset.Unit * math.min(strength, offset.Magnitude))
			end
		end
	end
	if reaction.disrupt then
		state.disruptUntil = now + reaction.disrupt
	end
end

return ReactionEngine
