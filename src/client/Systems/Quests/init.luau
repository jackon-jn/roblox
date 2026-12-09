--!strict
-- Quest board, client half: the "Quests" prompt on every QuestBoard (made by the server) opens a small screen listing the quests you can
-- accept and the ones you are on (with progress), with Accept and Abandon buttons. The server (Systems/Quests)
-- decides everything and sends Quests.Sync; this only asks and shows.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Dock = require(script.Parent.Inventory.Dock)
local Net = require(ReplicatedStorage.Shared.Net)
local QuestData = require(ReplicatedStorage.Shared.Quests.Quests)
local Rules = require(ReplicatedStorage.Shared.Quests.Rules)
local Theme = require(script.Parent.Parent.Theme)

local Quests = {}

type Sync = { active: { [string]: { progress: number, goal: number } }, available: { string } }

local PROMPT_NAME = "QuestPrompt"
local ROW_HEIGHT = 64
local CLOSE_RANGE = QuestData.BOARD_RANGE + 8 -- the board screen closes this far from every board

local function rewardText(rewards: { xp: number, gold: number, items: { [string]: number } }): string
	local text = `{rewards.xp} XP, {rewards.gold} gold`
	for itemId, count in rewards.items do
		text ..= `, {count}x {itemId}`
	end
	return text
end

-- One quest row: name and reward on the left, one button on the right.
local function row(parent: Instance, order: number, title: string, detail: string, button: string, onPress: () -> ())
	local card = Theme.panel(parent, { Size = UDim2.new(1, -8, 0, ROW_HEIGHT), LayoutOrder = order })
	Theme.pad(card, 6)
	Theme.label(card, title, {
		Size = UDim2.new(1, -92, 0, 22),
		FontFace = Theme.font.bold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Theme.label(card, detail, {
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, -92, 1, -22),
		TextSize = Theme.size.small,
		TextColor3 = Theme.color.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local press = Theme.button(card, button, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(84, 44), -- a full thumb target
	})
	press.Activated:Connect(onPress)
	return press
end

function Quests.start()
	local gui = Theme.screen("Quests", 4)
	local window = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.8),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, 460)
	limit.Parent = window
	Theme.pad(window, 10)
	Theme.label(window, "Quest Board", {
		Size = UDim2.new(1, -52, 0, 44),
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading + 4,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local close = Theme.button(window, "X", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
	})
	local list = Theme.scroll(window, { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 1, -52) })
	Theme.list(list, Enum.FillDirection.Vertical)

	local latest: Sync? = nil
	local function render()
		Theme.clear(list)
		local sync = latest
		if sync == nil then
			Theme.label(list, "Loading quests...", { Size = UDim2.new(1, 0, 0, 30) })
			return
		end
		local order = 0
		local function heading(text: string)
			order += 1
			Theme.label(list, text, {
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = order,
				FontFace = Theme.font.bold,
				TextColor3 = Theme.color.gold,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		heading("Active")
		local anyActive = false
		for id, state in sync.active do
			local quest = Rules.find(id)
			if quest then
				anyActive = true
				order += 1
				row(list, order, quest.name, `{state.progress}/{state.goal} - {quest.type}`, "Abandon", function()
					Net.fireServer("Quests.Abandon", id)
				end)
			end
		end
		if not anyActive then
			order += 1
			Theme.label(list, "No active quests.", {
				Size = UDim2.new(1, 0, 0, 24),
				LayoutOrder = order,
				TextColor3 = Theme.color.muted,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		heading("Available")
		for _, id in sync.available do
			local quest = Rules.find(id)
			if quest then
				order += 1
				row(list, order, `{quest.name} (Lv {quest.level})`, rewardText(quest.rewards), "Accept", function()
					Net.fireServer("Quests.Accept", id)
				end)
			end
		end
	end

	close.Activated:Connect(function()
		window.Visible = false
	end)
	Net.onClient("Quests.Sync", function(payload: any)
		if type(payload) == "table" and type(payload.active) == "table" and type(payload.available) == "table" then
			latest = payload :: Sync
			render()
		end
	end)
	render()

	Dock.add("Quests", 2, function()
		window.Visible = not window.Visible
	end)

	-- the server makes the prompt (so it can resync the list when it is used); this only opens the screen
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == PROMPT_NAME then
			window.Visible = true
		end
	end)

	-- the screen closes when you walk off from the board or go into the dungeon
	Net.onClient("Dungeon.State", function(state: any)
		if type(state) == "table" then
			window.Visible = false
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			local character = Players.LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if window.Visible and root and root:IsA("BasePart") then
				local near = false
				for _, board in CollectionService:GetTagged("QuestBoard") do
					if
						board:IsA("PVInstance")
						and (board:GetPivot().Position - root.Position).Magnitude <= CLOSE_RANGE
					then
						near = true
						break
					end
				end
				if not near then
					window.Visible = false
				end
			end
		end
	end)
end

return Quests
