--!strict
-- Story: walks each player through the chapter steps in shared/Story/Chapters. The server advances a step only from
-- its own checks (a StoryNpc prompt it saw triggered, the player's position near a StoryPoint, kill credit from
-- Enemies, Progression.level, the InDungeon attribute); the client sends nothing. A step's reward is given once: the
-- step counter moves on (in the saved data) before the reward is granted.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chapters = require(ReplicatedStorage.Shared.Story.Chapters)
local Enemies = require(script.Parent.Enemies)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)
local Progression = require(script.Parent.Progression)

local Story = {}

local REACH_INTERVAL = 0.5
local DEFAULT_RADIUS = 12
local RESEND_DELAY = 4 -- a client that connected after the first State still gets the objective

-- Events Story checks by itself: a caller of Story.progress cannot report these.
local OWN_EVENTS = { reach = true, level = true, enterDungeon = true }

local function saved(player: Player)
	local data = PlayerData.get(player)
	return if data then data.Story else nil
end

-- The first chapter in the list the player has not finished ("" when all are done).
local function nextChapterId(story): string
	for _, chapter in Chapters.list do
		if story.Done[chapter.id] == nil then
			return chapter.id
		end
	end
	return ""
end

local function current(player: Player): (Chapters.Chapter?, Chapters.Step?)
	local story = saved(player)
	local chapter = if story then Chapters.byId[story.Chapter] else nil
	return chapter, if chapter and story then chapter.steps[story.Step] else nil
end

-- Where the objective pointer aims: the NPC or point the step names, or the first camp of the enemy kind.
-- shortcut: first match only, so a kill step with several camps points at one; pick the nearest if that matters.
local function targetOf(step: Chapters.Step): Vector3?
	local tag = if step.event == "talk"
		then "StoryNpc"
		elseif step.event == "reach" then "StoryPoint"
		elseif step.event == "kill" then "BanditCamp"
		else nil
	if tag == nil then
		return nil
	end
	local attribute = if step.event == "kill" then "Kind" else "StoryId"
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("PVInstance") and instance:GetAttribute(attribute) == step.key then
			return instance:GetPivot().Position
		end
	end
	return nil
end

local function sendState(player: Player, dialogue: { Chapters.Line }?)
	local story = saved(player)
	local chapter, step = current(player)
	if story == nil or chapter == nil or step == nil then
		Net.fire("Story.State", player, nil)
		return
	end
	Net.fire("Story.State", player, {
		chapter = chapter.id,
		step = story.Step,
		text = step.text,
		event = step.event,
		count = story.Count,
		goal = if step.event == "level" then 1 else step.count,
		dialogue = dialogue,
		target = targetOf(step),
	})
end

local advance

-- Moves on when the player's level or dungeon state already satisfies the current step.
local function checkConditions(player: Player)
	local _, step = current(player)
	if step == nil then
		return
	end
	local met = if step.event == "level"
		then Progression.level(player) >= step.count
		else step.event == "enterDungeon" and player:GetAttribute("InDungeon") == true
	if met then
		advance(player)
	end
end

function advance(player: Player)
	local story = saved(player)
	local chapter, step = current(player)
	if story == nil or chapter == nil or step == nil then
		return
	end
	story.Step += 1 -- saved before the reward below, so a step pays once
	story.Count = 0
	local reward = step.reward
	if reward and (reward.xp > 0 or reward.gold > 0) then
		Progression.grant(player, reward.xp, reward.gold, `story:{chapter.id}/{step.id}`)
	end
	if story.Step > #chapter.steps then
		story.Done[chapter.id] = os.time()
		story.Chapter = nextChapterId(story)
		story.Step = if story.Chapter == "" then 0 else 1
		sendState(player)
		local xp, gold = 0, 0
		for _, each in chapter.steps do
			xp += if each.reward then each.reward.xp else 0
			gold += if each.reward then each.reward.gold else 0
		end
		Net.fire("Story.ChapterDone", player, {
			chapter = chapter.id,
			name = chapter.name,
			xp = xp,
			gold = gold,
			next = chapter.unlocks or {},
		})
		checkConditions(player)
	else
		sendState(player, step.dialogue)
		checkConditions(player)
	end
end

--[[
	Other server systems report a player's action here ("equip", "upgrade", "questDone", "floor"; Story itself
	reports talk and kill). Counts toward the current step when its event and key match.
]]
function Story.progress(player: Player, event: string, key: string?)
	local story = saved(player)
	local _, step = current(player)
	if story == nil or step == nil or OWN_EVENTS[event] or step.event ~= event then
		return
	end
	if step.key ~= nil and step.key ~= key then
		return
	end
	story.Count += 1
	if story.Count >= step.count then
		advance(player)
	else
		sendState(player)
	end
end

local hooked: { [Instance]: boolean } = {}

local function hookNpc(npc: Instance)
	if hooked[npc] then
		return
	end
	local prompt = npc:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt == nil then
		warn(`[Story] StoryNpc {npc:GetFullName()} has no ProximityPrompt`)
		return
	end
	hooked[npc] = true
	prompt.Triggered:Connect(function(player: Player)
		local id = npc:GetAttribute("StoryId")
		if type(id) == "string" then
			Story.progress(player, "talk", id)
		end
	end)
end

local function reachedPoint(player: Player, key: string): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, point in CollectionService:GetTagged("StoryPoint") do
		if point:IsA("BasePart") and point:GetAttribute("StoryId") == key then
			local radius = point:GetAttribute("Radius")
			local limit = if type(radius) == "number" and radius > 0 then radius else DEFAULT_RADIUS
			if (root.Position - point.Position).Magnitude <= limit then
				return true
			end
		end
	end
	return false
end

local function onKilled(kind: string, _model: Model, credit: { [Player]: number })
	for player, share in credit do
		if player.Parent == Players and type(share) == "number" and share > 0 then
			Story.progress(player, "kill", kind)
		end
	end
end

local function onPlayer(player: Player)
	local data = PlayerData.whenLoaded(player)
	if data == nil then
		return
	end
	local story = data.Story
	local chapter = Chapters.byId[story.Chapter]
	if chapter == nil or story.Step < 1 or story.Step > #chapter.steps then
		story.Chapter, story.Count = nextChapterId(story), 0
		story.Step = if story.Chapter == "" then 0 else 1
	end
	player:GetAttributeChangedSignal("InDungeon"):Connect(function()
		checkConditions(player)
	end)
	sendState(player)
	checkConditions(player)
	task.delay(RESEND_DELAY, function()
		if player.Parent == Players then
			sendState(player)
		end
	end)
end

function Story.start()
	Net.declare("Story.State")
	Net.declare("Story.ChapterDone")
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	CollectionService:GetInstanceAddedSignal("StoryNpc"):Connect(hookNpc)
	for _, npc in CollectionService:GetTagged("StoryNpc") do
		hookNpc(npc)
	end
	Progression.onLevelChanged(checkConditions)
	Enemies.onKilled(onKilled)
	while true do
		task.wait(REACH_INTERVAL)
		for _, player in Players:GetPlayers() do
			local _, step = current(player)
			if step and step.event == "reach" and step.key and reachedPoint(player, step.key) then
				advance(player)
			end
		end
	end
end

return Story
