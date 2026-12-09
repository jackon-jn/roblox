--!strict
-- Test enemies: training dummies, a boss dummy and simple bandits that chase and hit players. Spawn points are
-- found by CollectionService tag (TrainingDummySpawn, BossDummySpawn, BanditSpawn, BanditCamp). One AI loop.
-- Other systems use `spawn` (one-off enemies) and `onKilled` (death callbacks with each player's credit).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Combat = require(script.Parent.Combat)

local Core = Combat.Core

type Kind = "Dummy" | "Boss" | "Bandit" | "Scrapper"
type Enemy = {
	model: Model,
	kind: Kind,
	home: CFrame,
	nextAttack: number,
	lastHurt: number,
	lastHealth: number,
	level: number,
	baseMax: number, -- MaxHealth at spawn, before any co-op scaling
}
export type SpawnOptions = { respawn: boolean?, level: number?, attributes: { [string]: any }? }
export type KilledCallback = (kind: string, model: Model, credit: { [Player]: number }) -> ()

local Enemies = {}

local AI_TICK = 0.2
local RESPAWN_TIME = 8
local DUMMY_REGEN_DELAY = 4
local BANDIT_SIGHT = 60
local BANDIT_LEASH = 90
local BANDIT_REACH = 5
local BANDIT_DAMAGE = 30
local BANDIT_ATTACK_TIME = 1.5
local BANDITS_PER_CAMP = 3
local MAX_ENEMIES = 40
local MAX_LEVEL = 100
local LEVEL_SCALE = 0.2 -- health and damage added per level above 1

local SETTINGS: {
	[Kind]: {
		health: number,
		speed: number,
		name: string,
		skin: Color3,
		shirt: Color3,
		pants: Color3,
		damage: number?,
		attackTime: number?,
	},
} =
	{
		Dummy = {
			health = 5000,
			speed = 0,
			name = "Training Dummy",
			skin = Color3.fromRGB(196, 160, 110),
			shirt = Color3.fromRGB(150, 115, 75),
			pants = Color3.fromRGB(120, 90, 60),
		},
		Boss = {
			health = 20000,
			speed = 0,
			name = "Boss Dummy",
			skin = Color3.fromRGB(90, 80, 100),
			shirt = Color3.fromRGB(70, 40, 90),
			pants = Color3.fromRGB(40, 30, 50),
		},
		Bandit = {
			health = 300,
			speed = 14,
			name = "Bandit",
			skin = Color3.fromRGB(215, 170, 130),
			shirt = Color3.fromRGB(110, 40, 35),
			pants = Color3.fromRGB(55, 45, 40),
		},
		Scrapper = {
			health = 60,
			speed = 12,
			damage = 10,
			attackTime = 2.2,
			name = "Scrapper",
			skin = Color3.fromRGB(200, 165, 130),
			shirt = Color3.fromRGB(120, 105, 80),
			pants = Color3.fromRGB(70, 60, 50),
		},
	}

local CAMP_KINDS: { [string]: boolean } = { Bandit = true, Scrapper = true }

local enemies: { Enemy } = {}
local killedCallbacks: { KilledCallback } = {}
-- Co-op: returns the health multiplier (at least 1) for an enemy at a position. None set means no scaling.
local healthScaler: ((model: Model, position: Vector3) -> number)? = nil

local function build(kind: Kind, at: CFrame, level: number): Model?
	local settings = SETTINGS[kind]
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = settings.skin
	description.LeftArmColor = settings.shirt
	description.RightArmColor = settings.shirt
	description.TorsoColor = settings.shirt
	description.LeftLegColor = settings.pants
	description.RightLegColor = settings.pants
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if not ok or model == nil then
		warn(`[Enemies] could not build {kind}: {model}`)
		return nil
	end
	model.Name = settings.name
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local health = settings.health * (1 + LEVEL_SCALE * (level - 1))
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.WalkSpeed = settings.speed
	humanoid.DisplayName = settings.name
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.BreakJointsOnDeath = false
	model:SetAttribute("Level", level)
	model:SetAttribute("BaseSpeed", settings.speed)
	model:SetAttribute("Statuses", "")
	model:SetAttribute("Stagger", 0)
	model:SetAttribute("Shield", 0)
	if kind == "Boss" then
		model:SetAttribute("IsBoss", true)
		model:ScaleTo(1.6)
	end
	model:PivotTo(at + Vector3.new(0, 4, 0))
	CollectionService:AddTag(model, "Enemy")
	model.Parent = Core.enemyFolder
	local root = Core.root(model)
	if root then
		root:SetNetworkOwner(nil)
	end
	return model
end

-- Last hitter takes the whole credit: Combat does not track damage per player (shortcut: upgrade when it does).
local function creditFor(model: Model): { [Player]: number }
	local last = Core.state(model).lastAttacker
	if last and last.Parent == Players then
		return { [last] = 1 }
	end
	return {}
end

local function spawnEnemy(kind: Kind, at: CFrame, opts: SpawnOptions?): Model?
	if #enemies >= MAX_ENEMIES then
		return nil
	end
	local level = if opts and opts.level then math.clamp(math.floor(opts.level), 1, MAX_LEVEL) else 1
	local model = build(kind, at, level)
	if model == nil then
		return nil
	end
	if opts and opts.attributes then
		for name, value in opts.attributes do
			model:SetAttribute(name, value)
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local enemy: Enemy = {
		model = model,
		kind = kind,
		home = at,
		nextAttack = 0,
		lastHurt = 0,
		lastHealth = humanoid.Health,
		level = level,
		baseMax = humanoid.MaxHealth,
	}
	table.insert(enemies, enemy)
	-- Destroying a model without killing it (quest abandoned, dungeon run over) must free its slot too.
	model.Destroying:Once(function()
		local index = table.find(enemies, enemy)
		if index then
			table.remove(enemies, index)
		end
	end)
	humanoid.Died:Once(function()
		local credit = creditFor(model)
		for _, callback in killedCallbacks do
			task.spawn(callback, kind, model, credit)
		end
		task.wait(RESPAWN_TIME)
		local index = table.find(enemies, enemy)
		if index then
			table.remove(enemies, index)
		end
		model:Destroy()
		if opts and opts.respawn == false then
			return
		end
		while spawnEnemy(kind, at, opts) == nil do
			task.wait(RESPAWN_TIME)
		end
	end)
	return model
end

local function nearestTarget(enemy: Enemy, position: Vector3): (Model?, Vector3?)
	local decoy = Combat.decoyNear(position, 30)
	if decoy then
		return nil, decoy.Position
	end
	local best, bestDistance = nil, BANDIT_SIGHT
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = Core.root(character)
		if
			character
			and root
			and Core.alive(character)
			and character:GetAttribute("Downed") ~= true
			and not Combat.isHidden(character)
		then
			local distance = (root.Position - position).Magnitude
			if distance < bestDistance and (root.Position - enemy.home.Position).Magnitude < BANDIT_LEASH then
				best, bestDistance = character, distance
			end
		end
	end
	local bestRoot = Core.root(best)
	return best, if bestRoot then bestRoot.Position else nil
end

local function banditThink(enemy: Enemy, humanoid: Humanoid, root: BasePart, now: number)
	if not Combat.canAct(enemy.model) or Combat.isDisrupted(enemy.model) then
		humanoid:MoveTo(root.Position)
		return
	end
	local target, targetPosition = nearestTarget(enemy, root.Position)
	if targetPosition == nil then
		if (root.Position - enemy.home.Position).Magnitude > 6 then
			humanoid:MoveTo(enemy.home.Position)
		end
		return
	end
	local distance = (targetPosition - root.Position).Magnitude
	if distance > BANDIT_REACH - 1 then
		humanoid:MoveTo(targetPosition)
	end
	if target and distance <= BANDIT_REACH and now >= enemy.nextAttack then
		enemy.nextAttack = now + (SETTINGS[enemy.kind].attackTime or BANDIT_ATTACK_TIME)
		Core.fx({
			kind = "Slash",
			origin = root.Position,
			direction = (targetPosition - root.Position).Unit,
			range = BANDIT_REACH,
			color = Color3.fromRGB(255, 80, 80),
		})
		local miss = if Combat.Status.has(enemy.model, "Disoriented") then 0.1 else 0
		if math.random() >= miss then
			Combat.enemyHit(
				enemy.model,
				target,
				(SETTINGS[enemy.kind].damage or BANDIT_DAMAGE) * (1 + LEVEL_SCALE * (enemy.level - 1))
			)
		end
	end
end

-- Co-op scaling: MaxHealth follows the scaler, Health keeps its fraction. Training dummies and event enemies
-- (EventId: the world director already scales those by count) are left alone.
local function applyScale(enemy: Enemy, humanoid: Humanoid, root: BasePart)
	local scaler = healthScaler
	if scaler == nil or enemy.kind == "Dummy" or enemy.model:GetAttribute("EventId") ~= nil then
		return
	end
	local target = enemy.baseMax * math.max(1, scaler(enemy.model, root.Position))
	if math.abs(humanoid.MaxHealth - target) > 0.5 then
		local fraction = humanoid.Health / humanoid.MaxHealth
		humanoid.MaxHealth = target
		humanoid.Health = target * fraction
	end
end

local function think(now: number)
	for _, enemy in enemies do
		local humanoid = Core.humanoid(enemy.model)
		local root = Core.root(enemy.model)
		if humanoid == nil or root == nil or humanoid.Health <= 0 then
			continue
		end
		applyScale(enemy, humanoid, root)
		if humanoid.Health < enemy.lastHealth then
			enemy.lastHurt = now
		end
		enemy.lastHealth = humanoid.Health
		if enemy.kind == "Bandit" or enemy.kind == "Scrapper" then
			banditThink(enemy, humanoid, root, now)
		elseif now - enemy.lastHurt > DUMMY_REGEN_DELAY then
			if humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = humanoid.MaxHealth
				enemy.lastHealth = humanoid.MaxHealth
			end
			if (root.Position - enemy.home.Position).Magnitude > 4 then
				enemy.model:PivotTo(enemy.home + Vector3.new(0, 4, 0))
			end
		end
	end
end

local function spawnFromTag(tag: string, kind: Kind)
	local function onTagged(instance: Instance)
		if not instance:IsA("BasePart") then
			return
		end
		if tag == "BanditCamp" then
			-- The camp's `Kind` attribute picks the enemy; anything not in CAMP_KINDS means Bandit.
			local attribute = instance:GetAttribute("Kind")
			local campKind: Kind = if type(attribute) == "string" and CAMP_KINDS[attribute]
				then attribute :: Kind
				else kind
			local radius = instance:GetAttribute("Radius")
			local spread = math.min(if type(radius) == "number" then radius * 0.4 else 12, 20)
			for index = 1, BANDITS_PER_CAMP do
				local angle = index / BANDITS_PER_CAMP * math.pi * 2
				spawnEnemy(
					campKind,
					instance.CFrame + Vector3.new(math.cos(angle) * spread, 0, math.sin(angle) * spread)
				)
			end
		else
			spawnEnemy(kind, instance.CFrame)
		end
	end
	for _, instance in CollectionService:GetTagged(tag) do
		task.spawn(onTagged, instance)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(onTagged)
end

--[[
	A one-off enemy for quests and dungeon floors (no respawn unless `opts.respawn` is true), scaled by `opts.level`.
	Returns nil for an unknown kind or when the enemy cap is reached.
]]
function Enemies.spawn(kind: string, at: CFrame, opts: SpawnOptions?): Model?
	if SETTINGS[kind :: Kind] == nil then
		return nil
	end
	local options: SpawnOptions = opts or {}
	return spawnEnemy(kind :: Kind, at, {
		respawn = options.respawn == true,
		level = options.level,
		attributes = options.attributes,
	})
end

--[[
	Calls `callback(kind, model, credit)` once per enemy death; `credit` maps each player to a 0-1 share.
]]
function Enemies.onKilled(callback: KilledCallback)
	table.insert(killedCallbacks, callback)
end

--[[
	Co-op: `scaler(model, position)` returns the health multiplier for an enemy (values below 1 count as 1).
	Called every AI tick per enemy. Party sets it; without it nothing is scaled.
]]
function Enemies.setHealthScaler(scaler: (model: Model, position: Vector3) -> number)
	healthScaler = scaler
end

function Enemies.start()
	spawnFromTag("TrainingDummySpawn", "Dummy")
	spawnFromTag("BossDummySpawn", "Boss")
	spawnFromTag("BanditSpawn", "Bandit")
	spawnFromTag("BanditCamp", "Bandit")
	task.spawn(function()
		while true do
			task.wait(AI_TICK)
			think(os.clock())
		end
	end)
end

return Enemies
