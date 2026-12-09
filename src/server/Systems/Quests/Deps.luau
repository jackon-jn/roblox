--!strict
-- The other systems' functions that Quests calls (docs/MVP-SPEC.md, "Server functions between systems").
-- Each one uses the real system once it has the function, otherwise a stub with the same signature, so merging the
-- other builders' PRs needs no edit here. Delete the stubs below as their PRs merge.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Systems = script.Parent.Parent

export type SpawnOpts = { respawn: boolean?, level: number?, attributes: { [string]: any }? }
export type Killed = (kind: string, model: Model, credit: { [Player]: number }) -> ()

local function real(name: string): any
	local module = Systems:FindFirstChild(name)
	return if module then (require :: any)(module) else nil -- dynamic on purpose: the module may not exist yet
end

-- stub: until #56 merges (Enemies.spawn, Enemies.onKilled). A bare humanoid that dies when its health hits 0.
local killedCallbacks: { Killed } = {}
local function stubSpawn(kind: string, at: CFrame, opts: SpawnOpts?): Model?
	local model = Instance.new("Model")
	model.Name = kind
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 5, 2)
	root.Anchored = true
	root.CFrame = at + Vector3.new(0, 3, 0)
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.PrimaryPart = root
	local attributes: { [string]: any } = if opts and opts.attributes then opts.attributes else {}
	for key, value in attributes do
		model:SetAttribute(key, value)
	end
	CollectionService:AddTag(model, "Enemy")
	model.Parent = workspace
	humanoid.Died:Once(function()
		local ownerId = model:GetAttribute("QuestOwner")
		local owner = if type(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
		for _, callback in killedCallbacks do
			callback(kind, model, if owner then { [owner] = 1 } else {})
		end
	end)
	return model
end
local function stubOnKilled(callback: Killed)
	table.insert(killedCallbacks, callback)
end

-- stub: until #52 merges (Progression). Shows the grants as player attributes.
local function bump(player: Player, name: string, amount: number)
	local current = player:GetAttribute(name)
	player:SetAttribute(name, (if type(current) == "number" then current else 0) + amount)
end

-- stub: until #53 merges (Inventory.add).
local function stubAdd(player: Player, itemId: string, count: number): boolean
	bump(player, `Item_{itemId}`, count)
	return true
end

local enemies = real("Enemies")
local progression = real("Progression")
local inventory = real("Inventory")

local Deps = {}

Deps.Enemies = {
	spawn = (enemies and enemies.spawn or stubSpawn) :: (kind: string, at: CFrame, opts: SpawnOpts?) -> Model?,
	onKilled = (enemies and enemies.onKilled or stubOnKilled) :: (callback: Killed) -> (),
}

Deps.Progression = {
	addXp = (progression and progression.addXp or function(player: Player, amount: number, _source: string)
		bump(player, "Xp", amount)
	end) :: (player: Player, amount: number, source: string) -> (),
	addGold = (progression and progression.addGold or function(player: Player, amount: number, _source: string)
		bump(player, "Gold", amount)
	end) :: (player: Player, amount: number, source: string) -> (),
	level = (progression and progression.level or function(player: Player): number
		local level = player:GetAttribute("Level")
		return if type(level) == "number" then level else 1
	end) :: (player: Player) -> number,
}

Deps.Inventory = {
	add = (inventory and inventory.add or stubAdd) :: (player: Player, itemId: string, count: number) -> boolean,
}

return Deps
