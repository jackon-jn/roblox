--!strict
-- Story on this player's screen: the objective line with a pointer and distance to its target, the dialogue panel
-- (paged and typed out here, on the client only) and the chapter card with its reward recap. Display only: the server
-- decides every step and the client sends nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage.Shared.Net)
local Banners = require(script.Parent.Banners)
local Theme = require(script.Parent.Parent.Theme)

local Story = {}

local POINTER_COLOR = Color3.fromRGB(64, 190, 178)
local METRES_PER_STUD = 0.28
local TYPE_SPEED = 45 -- characters per second
local BUTTON_HEIGHT = 44 -- a thumb-sized target
local LAST_LINE_BUTTON = "I'll go"
local WALK_AWAY = 20 -- studs from where the talk began before the panel closes
local ATTACK_HINTS: { [Enum.PreferredInput]: string } = {
	[Enum.PreferredInput.KeyboardAndMouse] = "Click to attack.",
	[Enum.PreferredInput.Touch] = "Tap Attack.",
	[Enum.PreferredInput.Gamepad] = "Press RT.",
}

function Story.start()
	local player = Players.LocalPlayer
	local gui = Theme.screen("Story", 5)

	-- the objective line, in the shared banner column; the pointer sits under the text inside the same panel
	local objective = Banners.slot("Objective", Banners.PRIORITY.Objective)
	Theme.pad(objective, 6)
	local objectiveText = Theme.label(objective, "", { Size = UDim2.new(1, 0, 0, 24), FontFace = Theme.font.bold })
	Theme.fitText(objectiveText, Theme.size.body)
	local pointer = Theme.box(objective, {
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, 0, 0, 28),
		Visible = false,
	})
	local arrow = Theme.label(pointer, "▲", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, -30, 0, 0),
		Size = UDim2.fromOffset(28, 28),
		TextSize = 22,
		TextColor3 = POINTER_COLOR,
		FontFace = Theme.font.bold,
	})
	local distance = Theme.label(pointer, "", {
		Position = UDim2.new(0.5, -10, 0, 0),
		Size = UDim2.fromOffset(80, 28),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = POINTER_COLOR,
		FontFace = Theme.font.bold,
	})
	local target: Vector3? = nil

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local show = target ~= nil
			and objective.Visible
			and player:GetAttribute("InDungeon") ~= true
			and camera ~= nil
			and root ~= nil
			and root:IsA("BasePart")
		pointer.Visible = show
		objective.Size = UDim2.new(1, 0, 0, if show then 62 else 36)
		if not show or target == nil or camera == nil or root == nil then
			return
		end
		local offset = target - (root :: BasePart).Position
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local look, right = camera.CFrame.LookVector, camera.CFrame.RightVector
		arrow.Rotation = math.deg(math.atan2(flat:Dot(right), flat:Dot(Vector3.new(look.X, 0, look.Z))))
		distance.Text = `{math.floor(offset.Magnitude * METRES_PER_STUD + 0.5)} m`
	end)

	-- the dialogue panel: wide at the bottom, same anchor as before (the forge panel shares this spot)
	local box = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.62, -12), -- ends above the prompt rows (they start at 62%) and the Dock
		Size = UDim2.new(0.6, 0, 0, 110),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(760, 110)
	limit.Parent = box
	Theme.pad(box, 12)
	local tab = Theme.panel(box, {
		Position = UDim2.fromOffset(70, -40),
		Size = UDim2.fromOffset(170, 32),
	})
	local speaker = Theme.label(tab, "", {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading,
		TextColor3 = Theme.color.gold,
	})
	local line = Theme.label(box, "", {
		Size = UDim2.new(1, -160, 1, 0), -- the button sits beside the text, not under it
		TextSize = Theme.type.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local more = Theme.label(box, "▼", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -128, 1, 0),
		Size = UDim2.fromOffset(28, BUTTON_HEIGHT),
		TextColor3 = Theme.color.gold,
		Visible = false,
	})
	TweenService:Create(
		more,
		TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ TextTransparency = 0.7 }
	):Play()
	local nextButton = Theme.button(box, "Next", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(120, BUTTON_HEIGHT),
	})

	local pages: { { speaker: string, line: string } } = {}
	local pageIndex = 0
	local typing = 0 -- bumped for every page, so a stale typing loop stops
	local typed = true
	local function showPage()
		typing += 1
		local page = pages[pageIndex]
		if page == nil then
			box.Visible = false
			return
		end
		local mine = typing
		speaker.Text = page.speaker
		line.Text = page.line
		line.MaxVisibleGraphemes = 0
		typed = false
		more.Visible = false
		nextButton.Text = if pageIndex < #pages then "Next" else LAST_LINE_BUTTON
		box.Visible = true
		task.spawn(function()
			local total = utf8.len(page.line) or #page.line
			for shown = 1, total do
				if typing ~= mine then
					return
				end
				line.MaxVisibleGraphemes = shown
				task.wait(1 / TYPE_SPEED)
			end
			if typing == mine then
				line.MaxVisibleGraphemes = -1
				typed = true
				more.Visible = pageIndex < #pages
			end
		end)
	end
	nextButton.Activated:Connect(function()
		if not typed then
			typing += 1 -- first press shows the whole line
			line.MaxVisibleGraphemes = -1
			typed = true
			more.Visible = pageIndex < #pages
			return
		end
		pageIndex += 1
		showPage()
	end)

	-- walking away from the speaker closes the panel (the player opened it within prompt range, so the spot they stood on is near the NPC)
	local talkFrom: Vector3? = nil
	RunService.Heartbeat:Connect(function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if
			box.Visible
			and talkFrom
			and root
			and root:IsA("BasePart")
			and (root.Position - talkFrom).Magnitude > WALK_AWAY
		then
			typing += 1
			box.Visible = false
		end
	end)

	-- the chapter card
	local card = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 82), -- under the objective banner (ends at y 74)
		Size = UDim2.new(0, 360, 1, -92),
		Visible = false,
	})
	local cardLimit = Instance.new("UISizeConstraint")
	cardLimit.MaxSize = Vector2.new(360, 400)
	cardLimit.Parent = card
	Theme.pad(card, 12)
	local cardTitle = Theme.label(card, "Chapter complete", {
		Size = UDim2.new(1, 0, 0, 40),
		FontFace = Theme.font.title,
		TextSize = Theme.size.title,
		TextColor3 = Theme.color.gold,
	})
	local popScale = Instance.new("UIScale")
	popScale.Parent = cardTitle
	local cardName = Theme.label(card, "", {
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = Theme.color.muted,
	})
	local recap = Theme.label(card, "", {
		Position = UDim2.fromOffset(0, 66),
		Size = UDim2.new(1, 0, 0, 28),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
	})
	local choices = Theme.scroll(card, {
		Position = UDim2.fromOffset(0, 102),
		Size = UDim2.new(1, 0, 1, -102 - BUTTON_HEIGHT - 6),
	})
	Theme.list(choices, Enum.FillDirection.Vertical)
	local closeButton = Theme.button(card, "Close", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(140, BUTTON_HEIGHT),
	})
	closeButton.Activated:Connect(function()
		card.Visible = false
	end)

	-- the dialogue panel reaches up over the banner column on short screens: show one at a time
	local hasObjective = false
	box:GetPropertyChangedSignal("Visible"):Connect(function()
		objective.Visible = hasObjective and not box.Visible
	end)

	Net.onClient("Story.State", function(state: any)
		if type(state) ~= "table" or type(state.text) ~= "string" then
			hasObjective = false
			objective.Visible = false
			target = nil
			return
		end
		local text = state.text
		if type(state.goal) == "number" and state.goal > 1 and type(state.count) == "number" then
			text = `{text} ({state.count}/{state.goal})`
		end
		if state.event == "kill" then
			local hint = ATTACK_HINTS[UserInputService.PreferredInput]
			if hint then
				text = `{text} {hint}`
			end
		end
		objectiveText.Text = text
		hasObjective = true
		objective.Visible = not box.Visible
		target = if typeof(state.target) == "Vector3" then state.target else nil
		if type(state.dialogue) == "table" then
			pages = state.dialogue
			pageIndex = 1
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			talkFrom = if root and root:IsA("BasePart") then root.Position else nil
			showPage()
		end
	end)

	Net.onClient("Story.ChapterDone", function(done: any)
		if type(done) ~= "table" or type(done.next) ~= "table" then
			return
		end
		cardName.Text = if type(done.name) == "string" then done.name else ""
		recap.Text = `+{tonumber(done.xp) or 0} XP   +{tonumber(done.gold) or 0} gold`
		Theme.clear(choices)
		for _, choice in done.next do
			if type(choice) == "table" and type(choice.text) == "string" then
				local button = Theme.button(choices, choice.text, {
					Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
					TextXAlignment = Enum.TextXAlignment.Left,
				})
				Theme.pad(button, 8)
				button.Activated:Connect(function()
					card.Visible = false
				end)
			end
		end
		-- no unlock rows (the last chapter): a short card instead of an empty box
		card.Size = if #choices:GetChildren() > 1 then UDim2.new(0, 360, 1, -92) else UDim2.fromOffset(360, 170)
		card.Visible = true
		popScale.Scale = 1.25
		TweenService
			:Create(popScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end)
end

return Story
