--!strict
-- Quest board, server half: players accept up to 3 quests (Bounty, Survival, Rescue) at a QuestBoard, kill or free
-- their way to the goal, and get the reward once. Active progress and Done times are saved under the player's
-- "Quests" key. The client only sends ids (Quests.Accept, Quests.Abandon) and receives Quests.Sync.
-- shortcut: enemies are not saved, so on rejoin each active quest restarts its encounter with progress 0.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Quests = require(ReplicatedStorage.Shared.Quests.Quests)
local Rules = require(ReplicatedStorage.Shared.Quests.Rules)
local PlayerData = require(script.Parent.PlayerData)
local Deps = require(script.Deps)
local Story = require(script.Parent.Story)
local Encounters = require(script.Encounters)

type Save = { Active: { [string]: number }, Done: { [string]: number } }

local Module = {}

local MAX_ID_LENGTH = 40

local function save(player: Player): Save?
	local data: any = PlayerData.get(player)
	if data == nil then
		return nil
	end
	if data.Quests == nil then
		data.Quests = { Active = {}, Done = {} } -- stub: until #56 adds the Quests key to the PlayerData TEMPLATE
	end
	return data.Quests
end

local function count(active: { [string]: number }): number
	local total = 0
	for _ in active do
		total += 1
	end
	return total
end

local function standing(player: Player, s: Save, quest: Quests.Quest): Rules.Standing
	return {
		level = Deps.Progression.level(player),
		now = os.time(),
		activeCount = count(s.Active),
		isActive = s.Active[quest.id] ~= nil,
		lastDone = s.Done[quest.id],
	}
end

local function sync(player: Player)
	local s = save(player)
	if s == nil then
		return
	end
	local active, available = {}, {}
	for id, progress in s.Active do
		local quest = Rules.find(id)
		if quest then
			active[id] = { progress = progress, goal = quest.goal }
		end
	end
	for _, quest in Quests.list do
		if Rules.canAccept(quest, standing(player, s, quest)) then
			table.insert(available, quest.id)
		end
	end
	Net.fire("Quests.Sync", player, { active = active, available = available })
end

local function nearBoard(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) then
		return false
	end
	for _, board in CollectionService:GetTagged("QuestBoard") do
		if board:IsA("PVInstance") and (board:GetPivot().Position - root.Position).Magnitude <= Quests.BOARD_RANGE then
			return true
		end
	end
	return false
end

local function complete(player: Player, quest: Quests.Quest, s: Save)
	s.Active[quest.id] = nil -- cleared first, so the reward below can only ever be paid once
	s.Done[quest.id] = os.time()
	Encounters.stop(player, quest.id)
	local rewards = quest.rewards
	Deps.Progression.grant(player, rewards.xp, rewards.gold, `Quest:{quest.id}`, rewards.items)
	for itemId, amount in rewards.items do
		Deps.Inventory.add(player, itemId, amount)
	end
	sync(player)
	Story.progress(player, "questDone", quest.id)
end

local function advance(player: Player, questId: string, amount: number)
	local s, quest = save(player), Rules.find(questId)
	if s == nil or quest == nil or s.Active[questId] == nil then
		return
	end
	local progress = math.min(s.Active[questId] + amount, quest.goal)
	s.Active[questId] = progress
	if progress >= quest.goal then
		complete(player, quest, s)
	else
		sync(player)
	end
end

-- Marks the quest active first (Encounters.begin can yield, and a second Accept must not slip past the checks),
-- then starts the encounter; undoes the mark if nothing could start.
local function activate(player: Player, quest: Quests.Quest, s: Save): boolean
	s.Active[quest.id] = 0
	local started = Encounters.begin(player, quest, function(amount: number)
		advance(player, quest.id, amount)
	end)
	-- a newer Accept may have started its own run while this one yielded: only undo the mark if none is running
	if not started and s.Active[quest.id] == 0 and not Encounters.isRunning(player, quest.id) then
		s.Active[quest.id] = nil
	end
	return started
end

local function accept(player: Player, questId: string)
	local quest, s = Rules.find(questId), save(player)
	if quest == nil or s == nil or not nearBoard(player) then
		return
	end
	if Rules.canAccept(quest, standing(player, s, quest)) then
		if not activate(player, quest, s) then
			Net.fire("Combat.Notice", player, "This quest can't start right now. Try again soon.")
		end
		sync(player)
	else
		Net.fire("Combat.Notice", player, "You can't take this quest yet.")
		sync(player) -- the list on screen was out of date
	end
end

local function abandon(player: Player, questId: string)
	local s = save(player)
	if s and s.Active[questId] ~= nil then
		s.Active[questId] = nil
		s.Done[questId] = os.time() -- abandoning starts the repeat cooldown, so Abandon/Accept cannot farm enemies
		Encounters.stop(player, questId)
		sync(player)
	end
end

local function onPlayer(player: Player)
	local data = PlayerData.whenLoaded(player)
	if data == nil or player.Parent ~= Players then
		return
	end
	local s = save(player)
	if s == nil then
		return
	end
	local ids = {}
	for id in s.Active do
		table.insert(ids, id)
	end
	for _, id in ids do
		if player.Parent ~= Players then
			return -- left during the loop
		end
		local quest = Rules.find(id)
		-- an unknown id (quest removed from the table) or an encounter that cannot start is dropped
		if quest == nil or not activate(player, quest, s) then
			s.Active[id] = nil
		end
	end
	sync(player)
	player.CharacterAdded:Connect(function()
		sync(player) -- the client may not have been listening yet on the first send
	end)
	player:GetAttributeChangedSignal("Level"):Connect(function()
		sync(player) -- a level-up can unlock quests
	end)
end

-- The board's prompt is made here so that using it can resync the list (a cooldown may have ended meanwhile).
local function addPrompt(board: Instance)
	local part = if board:IsA("BasePart")
		then board
		elseif board:IsA("Model") then board.PrimaryPart or board:FindFirstChildWhichIsA("BasePart", true)
		else nil
	if part == nil or part:FindFirstChild("QuestPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "QuestPrompt"
	prompt.ActionText = "Quests"
	prompt.ObjectText = "Quest Board"
	prompt.MaxActivationDistance = Quests.BOARD_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(sync)
	prompt.Parent = part
end

local function validId(_player: Player, questId: any): boolean
	return type(questId) == "string" and #questId <= MAX_ID_LENGTH
end

function Module.start()
	Net.declare("Quests.Sync")
	Net.on("Quests.Accept", { check = validId, perSecond = 2 }, accept)
	Net.on("Quests.Abandon", { check = validId, perSecond = 2 }, abandon)
	Encounters.start()
	for _, board in CollectionService:GetTagged("QuestBoard") do
		addPrompt(board)
	end
	CollectionService:GetInstanceAddedSignal("QuestBoard"):Connect(addPrompt)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return Module
