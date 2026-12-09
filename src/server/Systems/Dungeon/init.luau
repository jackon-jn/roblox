--!strict
-- The endless dungeon: one private run per player. Floors are greybox rooms built by code far above the map,
-- enemies come from Enemies.spawn with a RunId, kills fill the run bag (gold + loot), and between floors the player
-- picks Continue or Leave. Leave banks the bag once; dying or leaving the game loses it (XP is never touched here).
-- The server owns the whole run; the client only asks (Dungeon.Enter / Continue / Leave) and shows Dungeon.State.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(script.Parent.Combat)
local Deps = require(script.Deps)
local LiveConfig = require(script.Parent.LiveConfig)
local Story = require(script.Parent.Story)
local Net = require(ReplicatedStorage.Shared.Net)
local Plan = require(ReplicatedStorage.Shared.Dungeon.Plan)

local Core = Combat.Core

type Bag = { gold: number, items: { [string]: number } }
type Run = {
	id: string,
	owner: Player,
	slot: number,
	floor: number,
	cleared: boolean,
	spawning: boolean, -- true while the floor's enemies are still being created: no clear before the last one exists
	bag: Bag,
	pending: { [Model]: boolean }, -- enemies of the current floor still alive
	room: Folder?,
	returnTo: CFrame,
}

local Dungeon = {}

local ENTRANCE_TAG = "DungeonEntrance"
local ENTER_RANGE = 12 -- studs from an entrance part
local ROOM_SIZE = 110 -- studs, square
local FLOOR_HEAL = 0.5 -- share of MaxHealth restored when a floor is cleared
local DEEP_FLOOR = 10 -- from this floor on, kills also roll Loot.DeepFloor (the level-9 gear)
local SLOT_SPACING = 600 -- studs between two players' rooms: more than twice the longest reach (Bolt range 300), so no hit crosses rooms
local ROOM_HEIGHT = 3000 -- far above the map, so no player walks into a room by accident
local SPAWN_BACK = 40 -- the player starts this far behind the room centre

local runs: { [Player]: Run } = {}
local byId: { [string]: Run } = {}
local nextId = 0

function Dungeon.inRun(player: Player): boolean
	return runs[player] ~= nil
end

local function send(run: Run)
	Net.fire("Dungeon.State", run.owner, {
		floor = run.floor,
		cleared = run.cleared,
		bag = { gold = run.bag.gold, items = run.bag.items },
	})
end

local function freeSlot(): number
	local used: { [number]: boolean } = {}
	for _, run in runs do
		used[run.slot] = true
	end
	local slot = 0
	while used[slot] do
		slot += 1
	end
	return slot
end

local function centre(run: Run): Vector3
	return Vector3.new(run.slot * SLOT_SPACING, ROOM_HEIGHT, 0)
end

local function wall(room: Folder, name: string, size: Vector3, position: Vector3, color: Color3)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = Enum.Material.Slate
	part.TopSurface = Enum.SurfaceType.Smooth
	part.Parent = room
end

local function buildRoom(run: Run)
	if run.room then
		run.room:Destroy()
	end
	local room = Instance.new("Folder")
	room.Name = `Run_{run.owner.UserId}`
	local middle = centre(run)
	local half, wallHeight = ROOM_SIZE / 2, 24
	wall(room, "Floor", Vector3.new(ROOM_SIZE, 2, ROOM_SIZE), middle - Vector3.new(0, 1, 0), Color3.fromRGB(70, 62, 56))
	for _, side in { -1, 1 } do
		wall(
			room,
			"WallX",
			Vector3.new(2, wallHeight, ROOM_SIZE),
			middle + Vector3.new(side * half, wallHeight / 2, 0),
			Color3.fromRGB(48, 42, 38)
		)
		wall(
			room,
			"WallZ",
			Vector3.new(ROOM_SIZE, wallHeight, 2),
			middle + Vector3.new(0, wallHeight / 2, side * half),
			Color3.fromRGB(48, 42, 38)
		)
	end
	wall(
		room,
		"Roof",
		Vector3.new(ROOM_SIZE, 2, ROOM_SIZE),
		middle + Vector3.new(0, wallHeight + 1, 0),
		Color3.fromRGB(48, 42, 38)
	)
	room.Parent = workspace
	run.room = room
end

local function teleport(player: Player, cframe: CFrame)
	local character = player.Character
	if character and Core.alive(character) then
		character:PivotTo(cframe)
	end
end

-- Ends the run exactly once. "bank" pays the bag out; anything else drops it.
local function finish(run: Run, outcome: "bank" | "died" | "left")
	if runs[run.owner] ~= run then
		return
	end
	runs[run.owner] = nil
	byId[run.id] = nil
	local player = run.owner
	for model in run.pending do
		model:Destroy()
	end
	run.pending = {}
	if run.room then
		run.room:Destroy()
		run.room = nil
	end
	if outcome == "bank" then
		if run.bag.gold > 0 then
			Deps.addGold(player, run.bag.gold)
		end
		for itemId, count in run.bag.items do
			Deps.addItem(player, itemId, count)
		end
	end
	if outcome ~= "left" then
		player:SetAttribute("InDungeon", false)
		Net.fire("Dungeon.State", player, nil)
		if outcome == "bank" then
			teleport(player, run.returnTo)
		end
	end
end

local function markCleared(run: Run)
	run.cleared = true
	local humanoid = Core.humanoid(run.owner.Character)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * FLOOR_HEAL)
	end
	local saved = Deps.saved(run.owner)
	if saved and run.floor > saved.BestFloor then
		saved.BestFloor = run.floor
	end
	Story.progress(run.owner, "floor", tostring(run.floor))
end

local function spawnFloor(run: Run)
	local plan = Plan.forFloor(run.floor)
	local floor = run.floor
	local middle = centre(run)
	run.cleared = false
	run.spawning = true
	run.pending = {}
	buildRoom(run)
	teleport(run.owner, CFrame.new(middle + Vector3.new(-SPAWN_BACK, 4, 0), middle + Vector3.new(0, 4, 0)))
	send(run)

	local total = 0
	for _, entry in plan.enemies do
		total += entry.count
	end
	local spawned = 0
	local index = 0
	for _, entry in plan.enemies do
		for _ = 1, entry.count do
			index += 1
			-- spread in a column on the far half of the room
			local row = (index - 0.5) / total - 0.5
			local at = CFrame.new(middle + Vector3.new(SPAWN_BACK * 0.5, 0, row * (ROOM_SIZE - 30)))
			local model = Deps.spawn(entry.kind, at, plan.level, run.id)
			if model then
				if runs[run.owner] ~= run or run.floor ~= floor then
					model:Destroy() -- the run moved on while the enemy was being built
					return
				end
				run.pending[model] = true
				spawned += 1
			end
		end
	end
	run.spawning = false
	if spawned == 0 then
		finish(run, "bank") -- nothing could spawn: pay out what the player has instead of trapping them
	elseif next(run.pending) == nil then
		markCleared(run) -- every enemy died while the loop was still running
		send(run)
	end
end

local function distanceToEntrance(player: Player): number
	local root = Core.root(player.Character)
	local best = math.huge
	if root then
		for _, part in CollectionService:GetTagged(ENTRANCE_TAG) do
			if part:IsA("BasePart") then
				best = math.min(best, (part.Position - root.Position).Magnitude)
			end
		end
	end
	return best
end

local function enter(player: Player)
	local character = player.Character
	local root = Core.root(character)
	if
		runs[player]
		or not LiveConfig.flag("Dungeon.enabled")
		or root == nil
		or not Core.alive(character)
		or Core.inCombat(player)
		or (Core.duels :: any)[player] ~= nil
		or distanceToEntrance(player) > ENTER_RANGE
		or Deps.saved(player) == nil
	then
		return
	end
	nextId += 1
	local run: Run = {
		id = `run{nextId}`,
		owner = player,
		slot = freeSlot(),
		floor = 1,
		cleared = false,
		spawning = false,
		bag = { gold = 0, items = {} },
		pending = {},
		room = nil,
		returnTo = root.CFrame,
	}
	runs[player] = run
	byId[run.id] = run
	player:SetAttribute("InDungeon", true)
	local humanoid = Core.humanoid(character)
	if humanoid then
		humanoid.Died:Once(function()
			finish(run, "died") -- a no-op if the run already ended
		end)
	end
	spawnFloor(run)
end

local function onKilled(kind: string, model: Model, credit: { [Player]: number })
	local runId = model:GetAttribute("RunId")
	local run = if type(runId) == "string" then byId[runId] else nil
	if run == nil or not run.pending[model] then
		return
	end
	run.pending[model] = nil
	local plan = Plan.forFloor(run.floor)
	-- only a player who damaged the enemy earns from it
	if (credit[run.owner] or 0) > 0 then
		run.bag.gold += Deps.goldFor(kind)
		for itemId, count in Deps.rollLoot(kind, plan.luck) do
			run.bag.items[itemId] = (run.bag.items[itemId] or 0) + count
		end
		if run.floor >= DEEP_FLOOR then
			for itemId, count in Deps.rollLoot("DeepFloor", plan.luck) do
				run.bag.items[itemId] = (run.bag.items[itemId] or 0) + count
			end
		end
	end
	if not run.spawning and next(run.pending) == nil then
		markCleared(run)
	end
	send(run)
end

local function acceptsNothing(): boolean
	return true
end

function Dungeon.start()
	Net.declare("Dungeon.State")
	Deps.onKilled(onKilled)

	Net.on("Dungeon.Enter", { check = acceptsNothing, perSecond = 1 }, enter)
	Net.on("Dungeon.Continue", { check = acceptsNothing, perSecond = 1 }, function(player: Player)
		local run = runs[player]
		if run == nil or not run.cleared or not Core.alive(player.Character) then
			return
		end
		run.floor += 1
		spawnFloor(run)
	end)
	Net.on("Dungeon.Leave", { check = acceptsNothing, perSecond = 1 }, function(player: Player)
		local run = runs[player]
		if run == nil or not run.cleared then
			return
		end
		finish(run, "bank")
	end)

	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			finish(run, "left")
		end
	end)
end

return Dungeon
