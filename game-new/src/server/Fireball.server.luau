--!strict
-- Server half of Ember Bolt (the Fire fireball). The client only says "start charging" and "throw here"; this
-- script owns the charge clock, the cooldown, the flight, the hits and every damage number.
-- Remotes (in ReplicatedStorage.FireballRemotes):
--   Cast(aim: Vector3)                  client -> server: start a charge
--   Release(aim: Vector3, lob: boolean) client -> server: throw it (far) or lob it (close crater)
--   Fx(kind: string, payload: table)    server -> clients: what to draw (client/FireballFx/LeashedSun)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Fireball.Config)

local ABILITY = "EmberBolt" -- cooldown and rate-limit key
local TARGET_TAG = "FireballTarget" -- test dummies; every Humanoid that is not the caster can be hit anyway
local FLAT = Vector3.new(1, 0, 1)

local remotes = Instance.new("Folder")
remotes.Name = "FireballRemotes"
local castRemote = Instance.new("RemoteEvent")
castRemote.Name = "Cast"
castRemote.Parent = remotes
local releaseRemote = Instance.new("RemoteEvent")
releaseRemote.Name = "Release"
releaseRemote.Parent = remotes
local fxRemote = Instance.new("RemoteEvent")
fxRemote.Name = "Fx"
fxRemote.Parent = remotes
remotes.Parent = ReplicatedStorage

type Charge = { startedAt: number, aim: Vector3 }
type Target = { model: Model, humanoid: Humanoid, root: BasePart }

local charges: { [Player]: Charge } = {}
local cooldownUntil: { [string]: number } = {} -- "<userId>:<ability>"
local lastCall: { [string]: number } = {} -- "<userId>:<remote>"
local burns: { [Humanoid]: { stacks: number, ends: number } } = {}

-- Checks -----------------------------------------------------------------------------------------------------------

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

-- The aim point if it is a real Vector3 within reach of the caster, else nil.
local function validAim(value: unknown, root: BasePart): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local aim = value :: Vector3
	if not (isFinite(aim.X) and isFinite(aim.Y) and isFinite(aim.Z)) then
		return nil
	end
	if (aim - root.Position).Magnitude > Config.MAX_AIM_DISTANCE then
		return nil
	end
	return aim
end

-- At most one call per MIN_CALL_GAP for each player and remote.
local function rateOk(player: Player, remoteName: string): boolean
	local key = `{player.UserId}:{ABILITY}.{remoteName}`
	local now = os.clock()
	if now - (lastCall[key] or 0) < Config.MIN_CALL_GAP then
		return false
	end
	lastCall[key] = now
	return true
end

-- The player's living character parts, or nil.
local function casterOf(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if character == nil or humanoid == nil or root == nil or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	if humanoid.Health <= 0 or humanoid:GetState() == Enum.HumanoidStateType.Dead then
		return nil, nil, nil
	end
	return character, humanoid, root
end

-- The hotbar Tool is in the character's hands (players can only equip what the server gave them).
local function equipped(character: Model): boolean
	local tool = character:FindFirstChild(Config.TOOL_NAME)
	return tool ~= nil and tool:IsA("Tool")
end

-- Bodies -----------------------------------------------------------------------------------------------------------

-- The model with a Humanoid that owns this part, if any.
local function bodyOf(part: Instance): Model?
	local model = part:FindFirstAncestorOfClass("Model")
	while model and model:FindFirstChildOfClass("Humanoid") == nil do
		model = model:FindFirstAncestorOfClass("Model")
	end
	return model
end

local function targetOf(model: Model, caster: Model): Target?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if model == caster or humanoid == nil or root == nil or not root:IsA("BasePart") then
		return nil
	end
	if not Config.HIT_PLAYERS and Players:GetPlayerFromCharacter(model) then
		return nil
	end
	if humanoid.Health <= 0 or model:FindFirstChildOfClass("ForceField") then
		return nil
	end
	return { model = model, humanoid = humanoid, root = root }
end

-- Every living body (not the caster) whose root is within `radius` of `position`, by 3D distance.
local function targetsNear(position: Vector3, radius: number, caster: Model): { Target }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { caster }
	local found: { Target } = {}
	local seen: { [Model]: boolean } = {}
	-- a body's parts reach a few studs from its root, so look a little wider and then test the root
	for _, part in workspace:GetPartBoundsInRadius(position, radius + 4, params) do
		local model = bodyOf(part)
		if model and not seen[model] then
			seen[model] = true
			local target = targetOf(model, caster)
			if target and (target.root.Position - position).Magnitude <= radius then
				table.insert(found, target)
			end
		end
	end
	return found
end

-- Characters a ground ray must look through.
local function bodiesToIgnore(caster: Model): { Instance }
	local list: { Instance } = CollectionService:GetTagged(TARGET_TAG)
	table.insert(list, caster)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Damage and effects on a body ---------------------------------------------------------------------------------------

-- Slides a body `displacement` studs over 0.2 s: an NPC by a mover, a player by their own client.
local function shove(target: Target, from: Vector3, studs: number)
	local away = (target.root.Position - from) * FLAT
	if studs < 0.1 or away.Magnitude < 0.01 then
		return
	end
	local displacement = away.Unit * studs
	local victim = Players:GetPlayerFromCharacter(target.model)
	if victim then
		fxRemote:FireClient(victim, "Shove", { displacement = displacement, seconds = Config.PUSH_TIME })
		return
	end
	-- an NPC's Humanoid brakes against a set velocity while it runs, so it goes limp for the shove
	target.humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	local attachment = Instance.new("Attachment")
	attachment.Parent = target.root
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.MaxForce = 1e6
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VectorVelocity = displacement / Config.PUSH_TIME
	mover.Parent = target.root
	task.delay(Config.PUSH_TIME, function()
		mover:Destroy()
		attachment:Destroy()
		if target.humanoid.Parent and target.humanoid.Health > 0 then
			target.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

-- Scorch: a burn that ticks every second; a second hit adds a stack (up to BURN_MAX_STACKS) and restarts the clock.
local function ignite(humanoid: Humanoid)
	local burn = burns[humanoid]
	if burn then
		burn.stacks = math.min(burn.stacks + 1, Config.BURN_MAX_STACKS)
		burn.ends = os.clock() + Config.BURN_TIME
		return
	end
	local fresh = { stacks = 1, ends = os.clock() + Config.BURN_TIME }
	burns[humanoid] = fresh
	task.spawn(function()
		while true do
			task.wait(1)
			if humanoid.Parent == nil or humanoid.Health <= 0 then
				break
			end
			humanoid:TakeDamage(Config.BURN_DPS_PER_STACK * fresh.stacks)
			if os.clock() >= fresh.ends then
				break
			end
		end
		burns[humanoid] = nil
	end)
end

-- One cast's hits: a body takes the burn once, whatever hits it.
type Cast = { burned: { [Humanoid]: boolean }, hit: { [Model]: boolean }, origin: Vector3, caster: Model }

local function strike(cast: Cast, target: Target, scale: number, push: number, from: Vector3)
	cast.hit[target.model] = true
	target.humanoid:TakeDamage(Config.damage(scale))
	shove(target, from, push)
	if not cast.burned[target.humanoid] then
		cast.burned[target.humanoid] = true
		ignite(target.humanoid)
	end
end

-- Messages to the clients ---------------------------------------------------------------------------------------------

local function fireAll(kind: string, payload: { [string]: any })
	fxRemote:FireAllClients(kind, payload)
end

-- The far throw: a sphere flies from the muzzle, stops at a wall or a body it cannot pierce, and a full one explodes
-- where it ends.
local function throwBolt(cast: Cast, root: BasePart, aim: Vector3, grown: number)
	local origin = root.Position + Vector3.new(0, Config.MUZZLE_HEIGHT, 0)
	-- the aim is levelled so the bolt flies at chest height, not at the ground point under the pointer
	local level = Vector3.new(aim.X, math.max(aim.Y, origin.Y - Config.LEVEL_DROP), aim.Z)
	local direction = level - origin
	direction = if direction.Magnitude > 0.1 then direction.Unit else root.CFrame.LookVector
	local radius = Config.SMALL_RADIUS + (Config.FULL_RADIUS - Config.SMALL_RADIUS) * grown
	local speed = Config.SPEED * (Config.SPEED_SMALL - Config.SPEED_FULL_LESS * grown)
	local full = grown >= Config.FULL_GROWN
	local pierceLeft = if full then Config.PIERCE_FULL else 0
	local scale = Config.DIRECT_BASE + Config.DIRECT_GROWN * grown
	local push = Config.PUSH_BASE + Config.PUSH_GROWN * grown

	fireAll("Bolt", {
		origin = origin,
		direction = direction,
		speed = speed,
		flight = Config.RANGE / speed,
		size = radius * 1.6,
	})

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { cast.caster }
	params.FilterDescendantsInstances = ignore
	local position, travelled = origin, 0
	local connection: RBXScriptConnection
	local function finish(hitSomething: boolean)
		connection:Disconnect()
		if hitSomething or full then
			fireAll("BoltEnd", { position = position, direction = direction })
		end
		if full then
			fireAll("Blast", { position = position, radius = Config.BLAST_RADIUS, lob = false, life = 0 })
			for _, target in targetsNear(position, Config.BLAST_RADIUS, cast.caster) do
				if not cast.hit[target.model] then
					strike(cast, target, Config.BLAST_SCALE, Config.BLAST_PUSH, position)
				end
			end
		end
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		local remaining = math.min(speed * dt, Config.RANGE - travelled)
		-- cast again from the same spot after skipping a body that is pierced or not hittable
		for _ = 1, 8 do
			local result = workspace:Spherecast(position, radius, direction * remaining, params)
			if result == nil then
				position += direction * remaining
				travelled += remaining
				if travelled >= Config.RANGE - 0.01 then
					finish(false)
				end
				return
			end
			local model = bodyOf(result.Instance)
			local target = if model then targetOf(model, cast.caster) else nil
			if target and not cast.hit[target.model] then
				strike(cast, target, scale, push, origin)
				if pierceLeft <= 0 then
					position += direction * result.Distance
					finish(true)
					return
				end
				pierceLeft -= 1
				table.insert(ignore, target.model)
				params.FilterDescendantsInstances = ignore
			elseif model or not result.Instance.CanCollide then
				-- a body that cannot be hit (dead, shielded, already hit) or a decoration: the bolt flies through
				table.insert(ignore, model or result.Instance)
				params.FilterDescendantsInstances = ignore
			else
				position += direction * result.Distance
				finish(true)
				return
			end
		end
	end)
end

-- The close lob: the ball goes up, spikes down onto the ground near the pointer and leaves a burning crater.
local function lobBolt(cast: Cast, root: BasePart, aim: Vector3, grown: number)
	local flat = (aim - root.Position) * FLAT
	if flat.Magnitude > Config.LOB_RANGE then
		flat = flat.Unit * Config.LOB_RANGE
	end
	local above = root.Position + flat + Vector3.new(0, 8, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = bodiesToIgnore(cast.caster)
	local result = workspace:Raycast(above, Vector3.new(0, -40, 0), params)
	local landing = if result then result.Position else above - Vector3.new(0, 11, 0)
	local radius = Config.LOB_RADIUS_BASE + Config.LOB_RADIUS_GROWN * grown
	local size = Config.SMALL_BALL + 3.5 * grown
	local origin = root.Position + Vector3.new(0, Config.LOB_LAUNCH_HEIGHT + size / 2, 0)
	local fieldLife = Config.FIELD_BASE + Config.FIELD_GROWN * grown
	local scale = Config.LOB_SCALE_BASE + Config.LOB_SCALE_GROWN * grown
	local caster = cast.caster

	fireAll("Bolt", {
		origin = origin,
		direction = (landing - origin).Unit,
		speed = (landing - origin).Magnitude / Config.LOB_FLIGHT,
		flight = Config.LOB_FLIGHT,
		size = size,
		to = landing,
	})
	task.delay(Config.LOB_FLIGHT, function()
		fireAll("Blast", { position = landing, radius = radius, lob = true, life = fieldLife })
		for _, target in targetsNear(landing, radius, caster) do
			strike(cast, target, scale, 0, landing)
		end
		-- the burning ground: a tick every second to everyone standing in it
		for _ = 1, math.floor(fieldLife) do
			task.wait(1)
			for _, target in targetsNear(landing, radius, caster) do
				target.humanoid:TakeDamage(Config.FIELD_DPS)
			end
		end
	end)
end

-- Charging and releasing ---------------------------------------------------------------------------------------------

local function endCharge(player: Player, character: Model?)
	charges[player] = nil
	if character then
		fireAll("End", { caster = character })
	end
end

local function release(player: Player, aim: Vector3, lob: boolean)
	local charge = charges[player]
	if charge == nil then
		return
	end
	charges[player] = nil
	local character, humanoid, root = casterOf(player)
	if character == nil or humanoid == nil or root == nil then
		if player.Character then
			fireAll("End", { caster = player.Character })
		end
		return
	end
	if not equipped(character) then -- put away mid-charge: cancelled, cooldown still spent
		endCharge(player, character)
		return
	end
	local grown = math.clamp((os.clock() - charge.startedAt - Config.WINDUP) / Config.GROW_TIME, 0, 1)
	fireAll("Throw", { caster = character, aim = aim, grown = grown, lob = lob })
	local cast: Cast = { burned = {}, hit = {}, origin = root.Position, caster = character }
	task.delay(if lob then Config.HOP_TIME else Config.SPIN_TIME, function()
		-- the caster left, died or respawned during the beat: nothing is thrown
		local now, nowHumanoid, nowRoot = casterOf(player)
		if now ~= character or nowHumanoid == nil or nowRoot == nil then
			return
		end
		if lob then
			lobBolt(cast, nowRoot, aim, grown)
		else
			throwBolt(cast, nowRoot, aim, grown)
		end
	end)
end

castRemote.OnServerEvent:Connect(function(player: Player, aimValue: unknown)
	if not rateOk(player, "Cast") then
		return
	end
	local character, _, root = casterOf(player)
	local aim = if root then validAim(aimValue, root) else nil
	local cooldownKey = `{player.UserId}:{ABILITY}`
	local now = os.clock()
	if
		character == nil
		or aim == nil
		or not equipped(character)
		or charges[player]
		or now < (cooldownUntil[cooldownKey] or 0)
	then
		fxRemote:FireClient(player, "Denied", {})
		return
	end
	cooldownUntil[cooldownKey] = now + Config.COOLDOWN
	local charge: Charge = { startedAt = now, aim = aim }
	charges[player] = charge
	fireAll("Charge", { caster = character, windup = Config.WINDUP + Config.MAX_HOLD })
	-- held too long: it throws itself
	task.delay(Config.WINDUP + Config.MAX_HOLD, function()
		if charges[player] == charge then
			release(player, charge.aim, false)
		end
	end)
end)

releaseRemote.OnServerEvent:Connect(function(player: Player, aimValue: unknown, lobValue: unknown)
	if not rateOk(player, "Release") then
		return
	end
	if type(lobValue) ~= "boolean" or charges[player] == nil then
		return
	end
	local _, _, root = casterOf(player)
	local aim = if root then validAim(aimValue, root) else nil
	if aim == nil then
		return
	end
	release(player, aim, lobValue)
end)

local function watch(player: Player)
	player.CharacterRemoving:Connect(function(character)
		if charges[player] then
			endCharge(player, character)
		end
	end)
end
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerAdded:Connect(watch)
Players.PlayerRemoving:Connect(function(player)
	charges[player] = nil
	for _, key in { `{player.UserId}:{ABILITY}.Cast`, `{player.UserId}:{ABILITY}.Release` } do
		lastCall[key] = nil
	end
	cooldownUntil[`{player.UserId}:{ABILITY}`] = nil
end)
