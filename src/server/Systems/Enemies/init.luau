--!strict
-- Test enemies: training dummies, a boss dummy and simple bandits that chase and hit players. Spawn points are
-- found by CollectionService tag (TrainingDummySpawn, BossDummySpawn, BanditSpawn, BanditCamp). One AI loop.
-- Other systems use `spawn` (one-off enemies) and `onKilled` (death callbacks with each player's credit).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Combat = require(script.Parent.Combat)

local Core = Combat.Core

type Kind = "Dummy" | "Boss" | "Bandit" | "Scrapper"
-- An attack in its windup: the strike lands at `endsAt` (os.clock) in the box fixed at the start (`origin`, `direction`).
type Windup =
	{ target: Model, origin: Vector3, direction: Vector3, endsAt: number, marker: Part, highlight: Highlight? }
type Enemy = {
	model: Model,
	kind: Kind,
	home: CFrame,
	nextAttack: number,
	lastHurt: number,
	lastHealth: number,
	level: number,
	windup: Windup?,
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
local CREDIT_SHARE = 0.1 -- least share of the damage that earns a kill's credit
local LEVEL_SCALE = 0.2 -- health and damage added per level above 1
local WINDUP = 0.6 -- seconds from the red marker to the strike
local HEAVY_WINDUP = 1.0
local EXPOSE_SECONDS = 2 -- how long a parried or dodged enemy stays Exposed (a SETTINGS row may set less)
local STRIKE_WIDTH = 7 -- width of the strike box and its marker, studs
local STRIKE_BACK = 1 -- the box starts this far behind the enemy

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
		heavy: boolean?, -- longer windup and a red Highlight on the enemy
		exposeSeconds: number?, -- Exposed time after a parry or dodge, at most EXPOSE_SECONDS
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
			heavy = true,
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

-- Everyone who took at least CREDIT_SHARE of the model's damage gets full credit (1), so the last hitter cannot take
-- a kill from the others; the last hitter alone still gets it when nobody reaches the share.
local function creditFor(model: Model): { [Player]: number }
	local state = Core.state(model)
	local total = 0
	for _, dealt in state.damageBy do
		total += dealt
	end
	local credit = {}
	for player, dealt in state.damageBy do
		if player.Parent == Players and total > 0 and dealt >= total * CREDIT_SHARE then
			credit[player] = 1
		end
	end
	local last = state.lastAttacker
	if next(credit) == nil and last and last.Parent == Players then
		credit[last] = 1
	end
	return credit
end

-- Ends the enemy's windup (struck, cancelled, dead or destroyed): the marker and Highlight go, the attribute clears.
local function endWindup(enemy: Enemy)
	local windup = enemy.windup
	if windup == nil then
		return
	end
	enemy.windup = nil
	windup.marker:Destroy()
	if windup.highlight then
		windup.highlight:Destroy()
	end
	enemy.model:SetAttribute("Windup", nil)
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
	}
	table.insert(enemies, enemy)
	-- Destroying a model without killing it (quest abandoned, dungeon run over) must free its slot too.
	model.Destroying:Once(function()
		endWindup(enemy)
		local index = table.find(enemies, enemy)
		if index then
			table.remove(enemies, index)
		end
	end)
	humanoid.Died:Once(function()
		endWindup(enemy)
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
		if character and root and Core.alive(character) and not Combat.isHidden(character) then
			local distance = (root.Position - position).Magnitude
			if distance < bestDistance and (root.Position - enemy.home.Position).Magnitude < BANDIT_LEASH then
				best, bestDistance = character, distance
			end
		end
	end
	local bestRoot = Core.root(best)
	return best, if bestRoot then bestRoot.Position else nil
end

-- The windup ended: re-check the strike box (stepping out of it means no damage), then hit. A parry or dodge leaves
-- the enemy Exposed.
local function strike(enemy: Enemy, windup: Windup)
	if enemy.windup ~= windup then
		return -- cancelled meanwhile
	end
	endWindup(enemy)
	local target = windup.target
	local targetRoot = Core.root(target)
	if targetRoot == nil or not Core.alive(target) or not Core.alive(enemy.model) then
		return
	end
	if not Combat.canAct(enemy.model) or Combat.isDisrupted(enemy.model) then
		return
	end
	Core.fx({
		kind = "Slash",
		origin = windup.origin,
		direction = windup.direction,
		range = BANDIT_REACH,
		color = Color3.fromRGB(255, 80, 80),
	})
	local offset = (targetRoot.Position - windup.origin) * Vector3.new(1, 0, 1)
	local along = offset:Dot(windup.direction)
	local side = math.abs(offset:Dot(windup.direction:Cross(Vector3.yAxis)))
	if along < -STRIKE_BACK or along > BANDIT_REACH or side > STRIKE_WIDTH / 2 then
		return
	end
	if Combat.Status.has(enemy.model, "Disoriented") and math.random() < 0.1 then
		return
	end
	local settings = SETTINGS[enemy.kind]
	local _, avoided =
		Combat.enemyHit(enemy.model, target, (settings.damage or BANDIT_DAMAGE) * (1 + LEVEL_SCALE * (enemy.level - 1)))
	if avoided then
		Combat.expose(enemy.model, math.min(EXPOSE_SECONDS, settings.exposeSeconds or EXPOSE_SECONDS))
	end
end

-- Starts an attack: a red marker on the ground where it will land (and a red Highlight on a heavy one), the `Windup`
-- attribute (server time the strike lands), then `strike`.
local function beginWindup(enemy: Enemy, humanoid: Humanoid, root: BasePart, target: Model, targetPosition: Vector3)
	local flat = (targetPosition - root.Position) * Vector3.new(1, 0, 1)
	local direction = if flat.Magnitude > 0.01 then flat.Unit else root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if direction.Magnitude < 0.01 then
		return
	end
	direction = direction.Unit
	local heavy = SETTINGS[enemy.kind].heavy == true
	local seconds = if heavy then HEAVY_WINDUP else WINDUP
	local length = BANDIT_REACH + STRIKE_BACK
	local feet = root.Position - Vector3.new(0, root.Size.Y / 2 + humanoid.HipHeight - 0.1, 0)
	local marker = Instance.new("Part")
	marker.Name = "StrikeMarker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.CastShadow = false
	marker.Material = Enum.Material.Neon
	marker.Color = Color3.fromRGB(255, 40, 40)
	marker.Transparency = 0.55
	marker.Size = Vector3.new(STRIKE_WIDTH, 0.2, length)
	local center = feet + direction * ((BANDIT_REACH - STRIKE_BACK) / 2)
	marker.CFrame = CFrame.lookAt(center, center + direction)
	marker.Parent = enemy.model
	local highlight: Highlight? = nil
	if heavy then
		highlight = Instance.new("Highlight")
		local glow = highlight :: Highlight
		glow.FillColor = Color3.fromRGB(255, 40, 40)
		glow.FillTransparency = 0.6
		glow.OutlineColor = Color3.fromRGB(255, 40, 40)
		glow.Adornee = enemy.model
		glow.Parent = enemy.model
	end
	local windup: Windup = {
		target = target,
		origin = root.Position,
		direction = direction,
		endsAt = os.clock() + seconds,
		marker = marker,
		highlight = highlight,
	}
	enemy.windup = windup
	enemy.model:SetAttribute("Windup", workspace:GetServerTimeNow() + seconds)
	task.delay(seconds, strike, enemy, windup)
end

local function banditThink(enemy: Enemy, humanoid: Humanoid, root: BasePart, now: number)
	local windup = enemy.windup
	if windup and not Core.alive(windup.target) then
		endWindup(enemy) -- the target died or left: the attack is cancelled
	end
	if not Combat.canAct(enemy.model) or Combat.isDisrupted(enemy.model) then
		endWindup(enemy) -- staggered, frozen or Exposed mid-windup: the attack is cancelled
		humanoid:MoveTo(root.Position)
		return
	end
	if enemy.windup then
		humanoid:MoveTo(root.Position) -- hold still while winding up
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
		beginWindup(enemy, humanoid, root, target, targetPosition)
	end
end

local function think(now: number)
	for _, enemy in enemies do
		local humanoid = Core.humanoid(enemy.model)
		local root = Core.root(enemy.model)
		if humanoid == nil or root == nil or humanoid.Health <= 0 then
			continue
		end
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
