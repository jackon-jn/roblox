--!strict
-- Domain statuses and affinity marks on targets: apply, refresh, consume, expire, damage over time, slows, roots,
-- lifts, and the movement speed that results. Replicated to clients as the `Statuses` attribute.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Core)
local Net = require(ReplicatedStorage.Shared.Net)
local StatusData = require(ReplicatedStorage.Shared.Abilities.Statuses)

local Status = {}

local TICK = 0.1
local MAX_SLOW = 0.3
local MAX_SPEED_BONUS = 0.25
local ENEMY_BASE_SPEED = 14
local DEBUFF_KINDS = { Dot = true, Slow = true, Root = true, Mark = true, Stagger = true, Lift = true, Control = true }

--[[
	Rebuilds the replicated status list of a model.
]]
function Status.sync(target: Model)
	local state = Core.states[target]
	if state == nil then
		return
	end
	local names = {}
	for id in state.statuses do
		table.insert(names, id)
	end
	table.sort(names)
	local marks = {}
	for id in state.marks do
		table.insert(marks, `~{id}`)
	end
	table.sort(marks)
	table.move(marks, 1, #marks, #names + 1, names)
	target:SetAttribute("Statuses", table.concat(names, ","))
end

function Status.has(target: Model, id: string): boolean
	local state = Core.states[target]
	return state ~= nil and state.statuses[id] ~= nil and state.statuses[id].expiry > os.clock()
end

--[[
	Removes a status and returns its record, so a reaction can credit the player who applied it.
]]
function Status.consume(target: Model, id: string): Core.StatusRecord?
	local state = Core.states[target]
	local record = if state then state.statuses[id] else nil
	if state and record then
		state.statuses[id] = nil
		Status.sync(target)
	end
	return record
end

local LIFT_SPEED = 65 -- about 11 studs up, 0.65 s in the air: time for the launcher to chase
local CHASE_WINDOW = 1.2

-- Launches a target into a tumble and opens the launcher's chase window (Combat.Chase tells their HUD).
local GRAVITY = 196.2

-- A high launch would outlast FallingDown (the humanoid stands up by itself in mid-air): the body goes limp
-- (Physics, which never ends by itself) and is stood up here once it is back on the ground.
local function getUpOnLanding(target: Model, root: BasePart, humanoid: Humanoid)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { target }
	local started = os.clock()
	task.spawn(function()
		while os.clock() - started < 4 do
			task.wait(0.1)
			if root.Parent == nil or humanoid.Health <= 0 then
				return
			end
			local state = Core.state(target)
			local held = state.heldUntil > os.clock() -- a chase grab owns the body now (Hold stands it up)
			local ground = workspace:Raycast(root.Position, Vector3.new(0, -4, 0), params)
			if not held and os.clock() - started > 0.3 and ground and root.AssemblyLinearVelocity.Y > -2 then
				break
			end
		end
		if root.Parent and humanoid.Health > 0 and Core.state(target).heldUntil <= os.clock() then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local PVP_LAUNCH = 110 -- studs/s at most for a launched player (about 31 studs up)

local function liftTarget(target: Model, owner: Player?, speed: number?)
	local root = Core.root(target)
	local humanoid = Core.humanoid(target)
	if root == nil or humanoid == nil or Core.isBoss(target) then
		return
	end
	local up = speed or LIFT_SPEED
	local victim = Players:GetPlayerFromCharacter(target)
	if victim then
		-- PvP: the victim's own client throws its body up (the server cannot move a player's character)
		if owner == nil or not Core.pvp(owner, victim) then
			return
		end
		up = math.min(up, PVP_LAUNCH)
		Net.fire("Combat.Displace", victim, "launch", { velocity = Vector3.new(0, up, 0) })
		local window = math.max(CHASE_WINDOW, 1.6 * up / GRAVITY)
		local state = Core.state(target)
		state.liftedBy = owner
		state.chaseUntil = os.clock() + window
		Net.fire("Combat.Chase", owner, target, window)
		return
	end
	if up > LIFT_SPEED then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		getUpOnLanding(target, root, humanoid)
	else
		humanoid:ChangeState(Enum.HumanoidStateType.FallingDown) -- tumbles, gets up by itself on landing
	end
	root.AssemblyLinearVelocity =
		Vector3.new(root.AssemblyLinearVelocity.X * 0.3, up, root.AssemblyLinearVelocity.Z * 0.3)
	root.AssemblyAngularVelocity = root.CFrame.RightVector * (if math.random() < 0.5 then -6 else 6)
	-- the chase can start until the body is well on its way down
	local window = math.max(CHASE_WINDOW, 1.6 * up / GRAVITY)
	local state = Core.state(target)
	state.liftedBy = owner
	state.chaseUntil = os.clock() + window
	if owner then
		Net.fire("Combat.Chase", owner, target, window)
	end
end

--[[
	Blasts an enemy straight up at `speed` studs/s (Inferno Pillar: about 57 studs high); its launcher can chase.
]]
function Status.launch(target: Model, owner: Player?, speed: number)
	liftTarget(target, owner, speed)
end

--[[
	Applies a domain status. A new application refreshes the timer (8 s maximum) and adds a stack where allowed.
]]
-- hard controls are shorter on players (GDD PvP rule)
local PVP_DURATION: { [string]: number } = { Silenced = 0.6, Sealed = 1.5, Blinded = 0.4 }

function Status.apply(target: Model, id: string, owner: Player?, durationBonus: number?, noReact: boolean?)
	local data = StatusData.byId[id]
	if data == nil or not Core.alive(target) then
		return
	end
	local state = Core.state(target)
	local now = os.clock()
	local modifiers = Core.resonance(owner)
	local extra = ((modifiers.statusSeconds or {})[id] or 0)
		+ Core.mod(owner, "allStatusSeconds")
		+ (if data.kind == "Mark" then Core.mod(owner, "markSeconds") else 0)
	local duration = math.min(data.duration * (1 + (durationBonus or 0)) + extra, StatusData.MAX_DURATION)
	local pvp = PVP_DURATION[id]
	if pvp and Players:GetPlayerFromCharacter(target) then
		duration = math.min(duration, pvp)
	end
	local record = state.statuses[id]
	if record and record.expiry > now then
		record.expiry = math.min(math.max(record.expiry, now + duration), now + StatusData.MAX_DURATION)
		record.stacks = math.min(record.stacks + 1, data.maxStacks)
		record.owner = owner or record.owner
		record.noReact = noReact == true
	else
		state.statuses[id] =
			{ owner = owner, expiry = now + duration, stacks = 1, potency = 1, noReact = noReact == true }
	end

	if data.root then
		if Core.isBoss(target) then
			Core.addStagger(target, 15)
		else
			-- players keep the PvP 0.3 s root; class bonuses only lengthen roots on NPCs
			local rootTime = if Players:GetPlayerFromCharacter(target)
				then 0.3
				else data.root + Core.mod(owner, "rootSeconds")
			state.rootUntil = math.max(state.rootUntil, now + rootTime)
		end
	end
	if data.stagger then
		Core.addStagger(target, data.stagger)
	end
	if data.kind == "Lift" then
		liftTarget(target, owner)
	end
	Status.sync(target)
end

--[[
	Applies an affinity mark. Affinity marks are their own namespace and never take part in domain reactions.
]]
function Status.applyMark(target: Model, mark: string, owner: Player?, duration: number)
	if not Core.alive(target) then
		return
	end
	local state = Core.state(target)
	state.marks[mark] = { owner = owner, expiry = os.clock() + duration }
	Status.sync(target)
end

function Status.consumeMark(target: Model, mark: string, owner: Player?): boolean
	local state = Core.states[target]
	local record = if state then state.marks[mark] else nil
	if state == nil or record == nil or record.expiry < os.clock() then
		return false
	end
	if owner and record.owner ~= owner then
		return false
	end
	state.marks[mark] = nil
	Status.sync(target)
	return true
end

function Status.hasAnyDebuff(target: Model): boolean
	local state = Core.states[target]
	if state == nil then
		return false
	end
	for id in state.statuses do
		local data = StatusData.byId[id]
		if data and DEBUFF_KINDS[data.kind] then
			return true
		end
	end
	return next(state.marks) ~= nil
end

--[[
	Removes one harmful status from an ally. Returns true if something was removed.
]]
function Status.cleanseOne(target: Model): boolean
	local state = Core.states[target]
	if state == nil then
		return false
	end
	for id in state.statuses do
		local data = StatusData.byId[id]
		if data and data.kind ~= "Buff" then
			state.statuses[id] = nil
			state.rootUntil = 0
			Status.sync(target)
			return true
		end
	end
	if os.clock() < state.healCutUntil then
		state.healCutUntil = 0
		return true
	end
	return false
end

-- The caster slows itself (channel beam, hold block, armor): applied after the PvP slow cap. Each source has
-- its own `key`; the strongest active one counts. Call with duration 0 to end that source's slow early.
function Status.selfSlow(target: Model, amount: number, duration: number, key: string)
	local slows = Core.state(target).selfSlows
	if duration > 0 then
		slows[key] = { amount = math.clamp(amount, 0, 0.9), expires = os.clock() + duration }
	else
		slows[key] = nil
	end
end

function Status.slowFor(target: Model, amount: number, duration: number)
	local state = Core.state(target)
	local now = os.clock()
	if now >= state.slowExtraUntil or amount >= state.slowExtra then
		state.slowExtra = amount
		state.slowExtraUntil = now + duration
	end
end

function Status.boostFor(target: Model, amount: number, duration: number)
	local state = Core.state(target)
	state.speedBoost = math.max(if os.clock() < state.speedBoostUntil then state.speedBoost else 0, amount)
	state.speedBoostUntil = os.clock() + duration
end

--[[
	Moves an enemy by a displacement over a short time (push, pull, knockback). Bosses and players are not moved.
]]
function Status.shove(target: Model, displacement: Vector3)
	local root = Core.root(target)
	local magnitude = displacement.Magnitude
	if root == nil or Core.isBoss(target) or Core.armored(target) or not (magnitude >= 0.1) then
		return
	end
	local victim = Players:GetPlayerFromCharacter(target)
	if victim then
		-- PvP knockback: the victim's client slides its own body (callers pass only the caster's PvP opponents)
		Net.fire("Combat.Displace", victim, "shove", { displacement = Vector3.new(displacement.X, 0, displacement.Z) })
		return
	end
	local duration = 0.2
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.MaxForce = 1e6
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VectorVelocity = Vector3.new(displacement.X, 0, displacement.Z) / duration
	mover.Parent = root
	task.delay(duration, function()
		mover:Destroy()
		attachment:Destroy()
	end)
end

local function baseSpeed(target: Model): number
	local player = Players:GetPlayerFromCharacter(target)
	if player then
		return Core.BASE_SPEED * (1 + math.min(Core.statsOf(player).speed, MAX_SPEED_BONUS))
	end
	local custom = target:GetAttribute("BaseSpeed")
	return if type(custom) == "number" then custom else ENEMY_BASE_SPEED
end

local function walkSpeed(target: Model, state: Core.ModelState, now: number): number
	if now < state.rootUntil or now < state.frozenUntil or now < state.staggerUntil then
		return 0
	end
	local slow = if now < state.slowExtraUntil then state.slowExtra else 0
	for id, record in state.statuses do
		local data = StatusData.byId[id]
		if data and data.slow then
			local extra = (Core.resonance(record.owner).statusSlow or {})[id] or 0 -- class bonus of whoever applied it
			slow = math.max(slow, data.slow + extra)
		end
	end
	local cap = if Players:GetPlayerFromCharacter(target) then 0.2 else MAX_SLOW
	local boost = if now < state.speedBoostUntil then math.min(state.speedBoost, MAX_SPEED_BONUS) else 0
	local own = 0
	for key, record in state.selfSlows do
		if now < record.expires then
			own = math.max(own, record.amount)
		else
			state.selfSlows[key] = nil
		end
	end
	return baseSpeed(target) * (1 - math.min(slow, cap)) * (1 + boost) * (1 - own)
end

local DEFAULT_JUMP_HEIGHT = 7.2

local function tickModel(target: Model, state: Core.ModelState, now: number)
	local changed = false
	for id, record in state.statuses do
		if record.expiry <= now then
			state.statuses[id] = nil
			changed = true
		end
	end
	for id, record in state.marks do
		if record.expiry <= now then
			state.marks[id] = nil
			changed = true
		end
	end
	if changed then
		Status.sync(target)
	end
	Core.expireShield(target, state)

	if state.nextDot <= now then
		state.nextDot = now + 1
		for id, record in state.statuses do
			local data = StatusData.byId[id]
			if data and data.dot then
				Core.damage(target, {
					source = record.owner,
					kind = "Dot",
					coef = data.dot
						* record.stacks
						/ data.duration
						* (1 + ((Core.resonance(record.owner).dot or {})[id] or 0)),
					domain = id,
				})
			end
		end
		if state.stagger > 0 and now > state.staggerUntil then
			state.stagger = math.max(0, state.stagger - 5)
			target:SetAttribute("Stagger", math.floor(state.stagger))
		end
	end

	local humanoid = Core.humanoid(target)
	if humanoid and humanoid.Health > 0 then
		local speed = walkSpeed(target, state, now)
		if math.abs(humanoid.WalkSpeed - speed) > 0.05 then
			humanoid.WalkSpeed = speed
		end
		-- Weighted: cannot jump (Mass Bolt)
		local jump = if state.statuses.Weighted then 0 else DEFAULT_JUMP_HEIGHT
		if humanoid.JumpHeight ~= jump then
			humanoid.JumpHeight = jump
		end
	end
end

function Status.start()
	local elapsed = 0
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < TICK then
			return
		end
		elapsed = 0
		local now = os.clock()
		for target, state in Core.states do
			if target.Parent == nil then
				Core.states[target] = nil
			else
				tickModel(target, state, now)
			end
		end
	end)
end

return Status
