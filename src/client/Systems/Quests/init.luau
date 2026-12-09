--!strict
-- Quest board, client half: the "Quests" prompt on every QuestBoard (made by the server) opens a small screen listing the quests you can
-- accept and the ones you are on (with progress), with Accept and Abandon buttons. The server (Systems/Quests)
-- decides everything and sends Quests.Sync; this only asks and shows.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Dock = require(script.Parent.Inventory.Dock)
local Net = require(ReplicatedStorage.Shared.Net)
local QuestData = require(ReplicatedStorage.Shared.Quests.Quests)
local Rules = require(ReplicatedStorage.Shared.Quests.Rules)
local Theme = require(script.Parent.Parent.Theme)

local Quests = {}

type Sync = { active: { [string]: { progress: number, goal: number } }, available: { string } }

local PROMPT_NAME = "QuestPrompt"
local ROW_HEIGHT = 64
local OFFER_HEIGHT = 80 -- an Available card has one more line (the objective)
local CLOSE_RANGE = QuestData.BOARD_RANGE + 8 -- the board screen closes this far from every board
-- Theme has no danger colour for text (Theme.color.health is too dark to read on the card), so Abandon's red lives here
local DANGER_TEXT = Color3.fromRGB(240, 110, 100)

local function rewardText(rewards: { xp: number, gold: number, items: { [string]: number } }): string
	local text = `{rewards.xp} XP, {rewards.gold} gold`
	for itemId, count in rewards.items do
		text ..= `, {count}x {itemId}`
	end
	return text
end

-- One short line of what to do, from the quest data (rules: server Systems/Quests/Encounters). No description field exists.
local function objectiveText(quest: QuestData.Quest): string
	if quest.type == "Bounty" then
		return `Hunt down {quest.target or "the target"}`
	elseif quest.type == "Survival" then
		return `Defeat {quest.goal} {quest.kind}s in waves`
	elseif quest.type == "Rescue" then
		return `Defeat {quest.goal - 1} guards, then free the captive`
	end
	return quest.type
end

-- One quest card: a gold edge (bright = open, dim = in progress), the name, a reward line or a progress bar,
-- and one button on the right. `progress` is 0..1 for an active quest; `primary` is the gold Accept, else a quiet red Abandon.
local function row(
	parent: Instance,
	order: number,
	title: string,
	detail: string,
	button: string,
	primary: boolean,
	progress: number?,
	objective: string?,
	onPress: () -> ()
)
	local card = Theme.panel(parent, {
		Size = UDim2.new(1, -8, 0, if objective then OFFER_HEIGHT else ROW_HEIGHT),
		LayoutOrder = order,
		BackgroundColor3 = Theme.color.ink,
	})
	Theme.box(card, {
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundTransparency = 0,
		BackgroundColor3 = if progress then Theme.color.mutedGold else Theme.color.gold,
	})
	local body = Theme.box(card, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -108, 1, 0) })
	Theme.label(body, title, {
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 22),
		FontFace = Theme.font.title, -- the fantasy serif for names; the sans stays for numbers
		TextSize = 21,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if progress then
		local back, fill = Theme.bar(body, Theme.color.mutedGold, {
			Position = UDim2.fromOffset(0, 34),
			Size = UDim2.new(1, -8, 0, 20),
		})
		fill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
		Theme.label(back, detail, {
			Size = UDim2.fromScale(1, 1),
			TextSize = 15,
			FontFace = Theme.font.bold,
			ZIndex = 3,
		})
	else
		Theme.label(body, detail, {
			Position = UDim2.fromOffset(0, if objective then 54 else 32),
			Size = UDim2.new(1, 0, 0, 20),
			TextSize = 15,
			TextColor3 = Theme.color.gold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
	if objective then
		Theme.label(body, objective, {
			Position = UDim2.fromOffset(0, 32),
			Size = UDim2.new(1, 0, 0, 20),
			TextSize = 15,
			TextColor3 = Theme.color.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextTruncate = Enum.TextTruncate.AtEnd, -- a long line must not wrap onto the reward line
			TextWrapped = false,
		})
	end
	local press = Theme.button(card, button, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(84, 44), -- a full thumb target
		FontFace = Theme.font.bold,
		-- Accept is the one filled gold button; Abandon is a quiet red outline
		TextColor3 = if primary then Theme.color.ink else DANGER_TEXT,
		BackgroundColor3 = if primary then Theme.color.gold else Theme.color.ink,
	})
	Theme.stroke(press, if primary then Theme.color.gold else Theme.color.stroke, 1)
	press.Activated:Connect(onPress)
	return press
end

function Quests.start()
	-- the scrim covers the whole screen (no insets); the window sits in the safe area, clear of the Roblox topbar
	local scrimGui = Theme.screen("QuestsScrim", 29)
	scrimGui.ScreenInsets = Enum.ScreenInsets.None
	local gui = Theme.screen("Quests", 30) -- above every HUD panel: a modal
	-- a dark scrim behind the window; tapping it closes the window
	local scrim = Instance.new("TextButton")
	scrim.Name = "Scrim"
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BackgroundColor3 = Color3.new(0, 0, 0)
	scrim.BackgroundTransparency = 0.3
	scrim.BorderSizePixel = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Visible = false
	scrim.Parent = scrimGui
	local window = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.8),
		Visible = false,
		Active = true, -- a press on the window's own background must not reach the scrim and close it
	})
	local function fitWindow()
		-- a phone is short: use the height, the scrim hides the HUD
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		window.Size = UDim2.fromScale(0.9, if touch then 0.92 else 0.8)
	end
	fitWindow()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fitWindow)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, 460)
	limit.Parent = window
	Theme.stroke(window, Theme.color.gold, Theme.line.normal)
	Theme.pad(window, 10)
	Theme.label(window, "Quest Board", {
		Size = UDim2.new(1, -52, 0, 40),
		FontFace = Theme.font.title,
		TextSize = Theme.type.title,
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local close = Theme.button(window, "X", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
		FontFace = Theme.font.bold,
		TextSize = Theme.type.heading,
		TextColor3 = Theme.color.text,
	})
	Theme.stroke(close)
	Theme.box(window, {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundTransparency = 0.4,
		BackgroundColor3 = Theme.color.gold,
	})
	local list = Theme.scroll(window, {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -56),
		ScrollBarThickness = 6,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always, -- the bar sits beside the cards, not over them
	})
	Theme.list(list, Enum.FillDirection.Vertical, 8)

	-- true when a board is within accept range of the player (the server checks the same range again)
	local function boardWithin(range: number): boolean
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return false
		end
		for _, board in CollectionService:GetTagged("QuestBoard") do
			if board:IsA("PVInstance") and (board:GetPivot().Position - root.Position).Magnitude <= range then
				return true
			end
		end
		return false
	end
	local atBoard = boardWithin(QuestData.BOARD_RANGE)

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
				Size = UDim2.new(1, 0, 0, 26),
				LayoutOrder = order,
				FontFace = Theme.font.title,
				TextSize = Theme.type.heading,
				TextColor3 = Theme.color.gold,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		-- your own quests first: on a short phone screen the progress must show without scrolling
		local headed = false
		for id, state in sync.active do
			local quest = Rules.find(id)
			if quest then
				if not headed then
					headed = true
					heading("Active")
				end
				order += 1
				row(
					list,
					order,
					quest.name,
					`{state.progress} / {state.goal}`,
					"Abandon",
					false,
					state.progress / math.max(state.goal, 1),
					nil,
					function()
						Net.fireServer("Quests.Abandon", id)
					end
				)
			end
		end
		heading("Side quests")
		if not atBoard then
			order += 1
			Theme.label(list, "Visit a Quest Board to accept", {
				Name = "BoardHint",
				Size = UDim2.new(1, 0, 0, 22),
				LayoutOrder = order,
				TextSize = 15,
				TextColor3 = Theme.color.muted,
				TextXAlignment = Enum.TextXAlignment.Left,
			})
		end
		local offers = {}
		for _, id in sync.available do
			local quest = Rules.find(id)
			if quest then
				table.insert(offers, { id = id, quest = quest })
			end
		end
		table.sort(offers, function(a, b)
			return a.quest.level < b.quest.level
		end)
		for _, offer in offers do
			local id, quest = offer.id, offer.quest
			order += 1
			local accept = row(
				list,
				order,
				`{quest.name} (Lv {quest.level})`,
				rewardText(quest.rewards),
				"Accept",
				true,
				nil,
				objectiveText(quest),
				function()
					Net.fireServer("Quests.Accept", id)
				end
			)
			if not atBoard then
				accept.Active = false -- an inactive button fires no Activated
				accept.AutoButtonColor = false
				accept.BackgroundColor3 = Theme.color.ink
				accept.TextColor3 = Theme.color.muted
			end
		end
	end

	close.Activated:Connect(function()
		window.Visible = false
	end)
	scrim.Activated:Connect(function()
		window.Visible = false
	end)
	window:GetPropertyChangedSignal("Visible"):Connect(function()
		scrim.Visible = window.Visible
	end)
	Net.onClient("Quests.Sync", function(payload: any)
		if type(payload) == "table" and type(payload.active) == "table" and type(payload.available) == "table" then
			latest = payload :: Sync
			render()
		end
	end)
	render()

	-- only a window opened at the board closes when you walk away; one opened from the Dock stays (any range)
	local openedAtBoard = false
	Dock.add("Quests", 2, function()
		openedAtBoard = false
		window.Visible = not window.Visible
	end)

	-- the server makes the prompt (so it can resync the list when it is used); this only opens the screen
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == PROMPT_NAME then
			openedAtBoard = true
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
			local now = boardWithin(QuestData.BOARD_RANGE)
			if now ~= atBoard then
				atBoard = now
				render() -- Accept switches on or off as you walk to or from a board
			end
			if window.Visible and openedAtBoard and not boardWithin(CLOSE_RANGE) then
				window.Visible = false
			end
		end
	end)
end

return Quests
