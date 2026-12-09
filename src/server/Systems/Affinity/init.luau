--!strict
-- Affinity system: one active affinity per player (saved), equip rules, lineage attributes and the effect
-- primitives that hook into Combat events. Affinities never change a technique's domain or reactions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Affinities = require(ReplicatedStorage.Shared.Affinity.Affinities)
local Attributes = require(ReplicatedStorage.Shared.Affinity.Attributes)
local Combat = require(script.Parent.Combat)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)
local Primitives = require(ReplicatedStorage.Shared.Affinity.Primitives)
local Stats = require(script.Parent.Stats)

local Core = Combat.Core
local Status = Combat.Status

type Effect = Affinities.Effect
type Stats = typeof(Core.emptyStats())
type Provider = typeof(Core.provider)
type StackEntry = { count: number, last: number }

type Runtime = {
	id: string,
	effects: { Effect },
	ready: { [Effect]: number },
	markHits: { [Effect]: { [Model]: number } },
	stacks: { [Effect]: StackEntry },
	consecutive: number,
	lastCastLanded: boolean,
	lastCountedCast: number,
	lastDodge: number,
	shieldBreakUntil: number,
	recoveredUntil: number,
	movingSince: number,
	moveEmpowered: boolean,
	lifestealWindow: number,
	lifestealUsed: number,
	nextCleanse: number,
}

local Affinity = {}

local MAX_ID_LENGTH = 40
local TAKEDOWN_STACK_TIME = 20
local SUMMON_SHARE = 0.5
local MARK_TIME = 6

local runtimes: { [Player]: Runtime } = {}

--[[
	The affinity and its ancestors (own lineage only). A hybrid stands alone.
]]
local function lineage(id: string): { Affinities.Affinity }
	local chain = {}
	local current = Affinities.byId[id]
	while current do
		table.insert(chain, current)
		if current.tier == 4 or #current.parents == 0 then
			break
		end
		current = Affinities.byId[current.parents[1]]
	end
	return chain
end

-- Lineage attributes plus level and gear bonuses (Stats.bonuses); the engine cap applies to the total.
local function buildStats(player: Player, id: string): Stats
	local stats = Core.emptyStats()
	local function add(key: string, value: number)
		local cap = (Attributes :: any)[key]
		if cap then
			(stats :: any)[key] = math.min(((stats :: any)[key] or 0) + value, cap)
		end
	end
	for _, node in lineage(id) do
		for key, value in node.attributes do
			add(key, value)
		end
	end
	for key, value in Stats.bonuses(player) do
		add(key, value)
	end
	return stats
end

local function buildEffects(id: string): { Effect }
	local effects = {}
	for _, node in lineage(id) do
		for _, effect in node.effects do
			table.insert(effects, effect)
		end
	end
	return effects
end

local function newRuntime(id: string): Runtime
	return {
		id = id,
		effects = buildEffects(id),
		ready = {},
		markHits = {},
		stacks = {},
		consecutive = 0,
		lastCastLanded = true,
		lastCountedCast = 0,
		lastDodge = -100,
		shieldBreakUntil = 0,
		recoveredUntil = 0,
		movingSince = 0,
		moveEmpowered = false,
		lifestealWindow = 0,
		lifestealUsed = 0,
		nextCleanse = 0,
	}
end

local function each(player: Player, name: string): { Effect }
	local state = runtimes[player]
	local found = {}
	if state then
		for _, effect in state.effects do
			if effect.p == name then
				table.insert(found, effect)
			end
		end
	end
	return found
end

local function useCooldown(state: Runtime, effect: Effect, seconds: number): boolean
	local now = os.clock()
	if (state.ready[effect] or 0) > now then
		return false
	end
	state.ready[effect] = now + seconds
	return true
end

local function maxHealth(player: Player): number
	local humanoid = Core.humanoid(player.Character)
	return if humanoid then humanoid.MaxHealth else Core.PLAYER_HEALTH
end

local function healthFraction(model: Model?): number
	local humanoid = Core.humanoid(model)
	return if humanoid and humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1
end

local function addStack(state: Runtime, on: string)
	for _, effect in state.effects do
		if effect.p == "Stacks" and effect.on == on then
			local entry: StackEntry = state.stacks[effect] or { count = 0, last = 0 }
			entry.count = math.min(entry.count + 1, effect.max)
			entry.last = os.clock()
			state.stacks[effect] = entry
		end
	end
end

local function conceal(character: Model, duration: number)
	local modelState = Core.state(character)
	modelState.concealUntil = os.clock() + duration
	character:SetAttribute("Concealed", true)
	task.delay(duration, function()
		if os.clock() >= modelState.concealUntil then
			character:SetAttribute("Concealed", false)
		end
	end)
end

local provider: Provider = {
	outgoing = function(player, target, hit)
		local state = runtimes[player]
		if state == nil then
			return 0
		end
		local now = os.clock()
		local bonus = 0
		local character = player.Character
		local airborne = Status.has(target, "Lifted") or (character ~= nil and Core.airborne(character))
		local targetRoot = Core.root(target)
		local behind = hit.position ~= nil
			and targetRoot ~= nil
			and targetRoot.CFrame.LookVector:Dot(((hit.position :: Vector3) - targetRoot.Position).Unit) < -0.3
		local conditions: { [string]: (effect: Effect) -> boolean } = {
			Finisher = function(effect)
				return healthFraction(target) < effect.below
			end,
			Berserk = function(effect)
				return healthFraction(character) < effect.below
			end,
			Precision = function(effect)
				return state.consecutive >= effect.hits
			end,
			Flank = function()
				return behind
			end,
			EmpowerAfterDodge = function(effect)
				return now - state.lastDodge <= effect.window
			end,
			VsDebuffed = function()
				return Status.hasAnyDebuff(target)
			end,
			OpeningHit = function()
				return healthFraction(target) >= 0.999
			end,
			MoveEmpower = function()
				return state.moveEmpowered
			end,
			AirborneBonus = function()
				return airborne
			end,
			ShieldBreakEmpower = function()
				return now < state.shieldBreakUntil
			end,
			EmpowerAfterRecovery = function()
				return now < state.recoveredUntil
			end,
		}
		for _, effect in state.effects do
			local p = effect.p
			local condition = conditions[p]
			if condition and condition(effect) then
				bonus += effect.bonus
			elseif p == "Stacks" and state.stacks[effect] then
				bonus += state.stacks[effect].count * effect.bonus
			elseif p == "MarkOnHit" and Status.consumeMark(target, effect.mark, player) then
				bonus += effect.damage
				if effect.heal > 0 and character then
					Core.heal(character, maxHealth(player) * effect.heal, player)
				end
			end
		end
		return if hit.kind == "Summon" then bonus * SUMMON_SHARE else bonus
	end,

	incoming = function(player, _hit)
		local state = runtimes[player]
		local character = player.Character
		local mitigation = 0
		local evaded = false
		if state then
			for _, effect in state.effects do
				if effect.p == "Evasion" and math.random() < effect.chance then
					evaded = true
				elseif effect.p == "Mitigation" then
					mitigation += effect.frac
				elseif effect.p == "LastStand" and healthFraction(character) < effect.below then
					mitigation += effect.reduction
				end
			end
		end
		local root = Core.root(character)
		if root then
			for other, otherState in runtimes do
				local otherRoot = Core.root(other.Character)
				if other ~= player and otherRoot and Core.alive(other.Character) then
					for _, effect in otherState.effects do
						if
							effect.p == "AllyAura"
							and (otherRoot.Position - root.Position).Magnitude <= effect.radius
						then
							mitigation += effect.mitigation
						end
					end
				end
			end
		end
		return mitigation, evaded
	end,

	onHit = function(player, target, dealt, hit)
		local state = runtimes[player]
		local character = player.Character
		if state == nil or character == nil then
			return
		end
		local share = if hit.kind == "Summon" then SUMMON_SHARE else 1
		local power = Core.power(player)
		if hit.castId and hit.castId ~= state.lastCountedCast and hit.kind == "Direct" then
			state.lastCountedCast = hit.castId
			state.lastCastLanded = true
			state.consecutive += 1
		end
		addStack(state, "Hit")
		for _, effect in state.effects do
			local p = effect.p
			if p == "ShieldOnHit" and useCooldown(state, effect, effect.icd) then
				Core.addShield(character, effect.coef * power * share, 6)
			elseif p == "Lifesteal" then
				local now = os.clock()
				if now - state.lifestealWindow >= 1 then
					state.lifestealWindow = now
					state.lifestealUsed = 0
				end
				local budget = effect.cap * maxHealth(player) - state.lifestealUsed
				local amount = math.clamp(dealt * effect.frac * share, 0, math.max(budget, 0))
				if amount > 0 then
					state.lifestealUsed += amount
					Core.heal(character, amount, player)
				end
			elseif p == "SlowOnHit" and useCooldown(state, effect, effect.icd) then
				Status.slowFor(target, effect.slow, effect.duration)
			elseif p == "MarkOnHit" then
				local counts = state.markHits[effect] or {}
				state.markHits[effect] = counts
				counts[target] = (counts[target] or 0) + 1
				if counts[target] >= effect.hits then
					counts[target] = 0
					Status.applyMark(target, effect.mark, player, MARK_TIME)
				end
			elseif p == "Echo" and math.random() < effect.chance * share then
				task.delay(0.4, function()
					Core.damage(target, { source = player, kind = "Echo", coef = effect.coef })
				end)
			elseif p == "ExplodeOnHit" and math.random() < effect.chance * share then
				local root = Core.root(target)
				if root then
					Core.fx({
						kind = "Blast",
						position = root.Position,
						radius = effect.radius,
						color = Color3.fromRGB(255, 140, 60),
					})
					for _, enemy in Combat.Core.enemyFolder:GetChildren() do
						local enemyRoot = if enemy:IsA("Model") then Core.root(enemy) else nil
						if
							enemy:IsA("Model")
							and enemyRoot
							and (enemyRoot.Position - root.Position).Magnitude <= effect.radius
						then
							Core.damage(enemy, { source = player, kind = "Affinity", coef = effect.coef })
						end
					end
				end
			elseif p == "StaggerPower" then
				Core.addStagger(target, effect.bonus * 100 * share)
			end
		end
	end,

	onDamageTaken = function(player, dealt, _hit)
		local state = runtimes[player]
		local character = player.Character
		if state == nil or character == nil then
			return
		end
		for _, effect in state.effects do
			if effect.p == "AbsorbShield" and useCooldown(state, effect, effect.icd) then
				Core.addShield(character, dealt * effect.frac, 5)
			elseif effect.p == "EmergencyHeal" and healthFraction(character) < effect.below then
				if useCooldown(state, effect, effect.cooldown) then
					Core.heal(character, maxHealth(player) * effect.frac, player)
					state.recoveredUntil = os.clock() + 4
				end
			end
		end
	end,

	onCast = function(player, _techniqueId)
		local state = runtimes[player]
		if state == nil then
			return 0
		end
		if not state.lastCastLanded then
			state.consecutive = 0
		end
		state.lastCastLanded = false
		addStack(state, "Cast")
		local refund = 0
		for _, effect in state.effects do
			if effect.p == "CooldownRefund" and math.random() < effect.chance then
				refund += effect.frac
			end
		end
		state.moveEmpowered = false
		return refund
	end,

	onDodge = function(player)
		local state = runtimes[player]
		local character = player.Character
		if state == nil or character == nil then
			return
		end
		state.lastDodge = os.clock()
		addStack(state, "Dodge")
		for _, effect in state.effects do
			if effect.p == "EnergyOnDodge" then
				local energy = character:GetAttribute("Energy")
				if type(energy) == "number" then
					character:SetAttribute("Energy", math.min(100, energy + effect.amount))
				end
			elseif effect.p == "ShieldOnDodge" and useCooldown(state, effect, effect.icd) then
				Core.addShield(character, effect.coef * Core.power(player), 4)
			end
		end
	end,

	onTakedown = function(player, _target)
		local state = runtimes[player]
		local character = player.Character
		if state == nil or character == nil then
			return
		end
		addStack(state, "Takedown")
		for _, effect in state.effects do
			if effect.p == "ConcealOnTakedown" then
				conceal(character, effect.duration)
			elseif effect.p == "HealOnTakedown" then
				Core.heal(character, maxHealth(player) * effect.frac, player)
			end
		end
	end,

	preventDeath = function(player, humanoid)
		local state = runtimes[player]
		if state == nil then
			return false
		end
		for _, effect in state.effects do
			if effect.p == "CheatDeath" and useCooldown(state, effect, effect.cooldown) then
				humanoid.Health = humanoid.MaxHealth * effect.heal
				state.recoveredUntil = os.clock() + 4
				local root = Core.root(player.Character)
				if root then
					Core.popup(root.Position + Vector3.new(0, 3, 0), "Cheated death", Color3.fromRGB(255, 205, 70))
				end
				return true
			end
		end
		return false
	end,

	onShieldBreak = function(player)
		local state = runtimes[player]
		if state and #each(player, "ShieldBreakEmpower") > 0 then
			state.shieldBreakUntil = os.clock() + 4
		end
	end,

	onHealed = function(player, amount)
		local state = runtimes[player]
		if state and amount >= maxHealth(player) * 0.05 then
			for _, effect in each(player, "EmpowerAfterRecovery") do
				state.recoveredUntil = math.max(state.recoveredUntil, os.clock() + effect.window)
			end
		end
	end,
}

local function activate(player: Player, id: string)
	runtimes[player] = newRuntime(id)
	local debuffBonus = 0
	for _, effect in runtimes[player].effects do
		if effect.p == "DebuffDuration" then
			debuffBonus += effect.bonus
		end
	end
	if debuffBonus > 0 then
		Core.debuffBonus[player] = debuffBonus
	else
		Core.debuffBonus[player] = nil
	end
	Combat.applyStats(player, buildStats(player, id))
	player:SetAttribute("Affinity", id)
end

local function onEquip(player: Player, id: string)
	if not Core.alive(player.Character) then
		return
	end
	if Combat.inCombat(player) then
		Core.notice(player, "You can't change affinity in combat")
		return
	end
	local data = PlayerData.get(player)
	if data then
		data.Affinity.Active = id
	end
	activate(player, id)
	Core.notice(player, `Affinity: {Affinities.byId[id].name}`)
end

local function periodic(dt: number)
	local now = os.clock()
	for player, state in runtimes do
		local character = player.Character
		local humanoid = Core.humanoid(character)
		if character == nil or humanoid == nil or humanoid.Health <= 0 then
			continue
		end
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		if not moving then
			state.movingSince = now
		end
		for effect, entry in state.stacks do
			local decay = if effect.on == "Takedown" then math.max(effect.decay, TAKEDOWN_STACK_TIME) else effect.decay
			if now - entry.last > decay then
				state.stacks[effect] = nil
			end
		end
		for _, effect in state.effects do
			local p = effect.p
			if p == "Regen" then
				Core.heal(character, humanoid.MaxHealth * effect.perSec * dt, player)
			elseif p == "MoveEmpower" and moving and now - state.movingSince >= effect.after then
				state.moveEmpowered = true
			elseif p == "Cleanse" and now >= state.nextCleanse then
				state.nextCleanse = now + effect.interval
				Status.cleanseOne(character)
			elseif p == "AllyAura" and effect.heal > 0 then
				local root = Core.root(character)
				for _, other in Players:GetPlayers() do
					local otherRoot = Core.root(other.Character)
					if other ~= player and other.Character and root and otherRoot then
						if (otherRoot.Position - root.Position).Magnitude <= effect.radius then
							local otherHumanoid = Core.humanoid(other.Character)
							if otherHumanoid then
								Core.heal(other.Character, otherHumanoid.MaxHealth * effect.heal * dt, player)
							end
						end
					end
				end
			end
		end
	end
end

local function onPlayerAdded(player: Player)
	activate(player, "Unbound")
	local data = PlayerData.whenLoaded(player)
	if data and Affinities.byId[data.Affinity.Active] then
		activate(player, data.Affinity.Active)
	end
end

function Affinity.start()
	for _, effect in Affinities.list do
		for _, entry in effect.effects do
			assert((Primitives :: any)[entry.p], `[Affinity] {effect.id} uses unknown primitive {entry.p}`)
		end
	end
	Combat.setProvider(provider)
	Stats.onChanged(function(player)
		local state = runtimes[player]
		if state then
			Combat.applyStats(player, buildStats(player, state.id))
		end
	end)
	Net.on("Affinity.Equip", {
		check = function(_player, id)
			return type(id) == "string" and #id <= MAX_ID_LENGTH and Affinities.byId[id] ~= nil
		end,
		perSecond = 3,
	}, onEquip)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		runtimes[player] = nil
	end)
	task.spawn(function()
		while true do
			periodic(task.wait(1))
		end
	end)
end

return Affinity
