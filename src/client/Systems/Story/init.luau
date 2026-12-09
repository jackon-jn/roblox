--!strict
-- Story on this player's screen: the objective line, the dialogue box (paged here, on the client only) and the
-- "what next" card at the end of a chapter. Display only: the server decides every step and the client sends nothing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Story = {}

function Story.start()
	local gui = Theme.screen("Story", 5)

	-- the objective line
	local objective = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(300, 34),
		Visible = false,
	})
	Theme.pad(objective, 6)
	local objectiveText = Theme.label(objective, "", { Size = UDim2.fromScale(1, 1), FontFace = Theme.font.bold })
	Theme.fitText(objectiveText, Theme.size.body)

	-- the dialogue box
	local box = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -90),
		Size = UDim2.fromOffset(340, 130),
		Visible = false,
	})
	Theme.pad(box, 8)
	local speaker = Theme.label(box, "", {
		Size = UDim2.new(1, 0, 0, 20),
		FontFace = Theme.font.bold,
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local line = Theme.label(box, "", {
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 1, -24 - Theme.size.row),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})
	local nextButton = Theme.button(box, "Next", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(100, Theme.size.row),
	})

	local pages: { { speaker: string, line: string } } = {}
	local pageIndex = 0
	local function showPage()
		local page = pages[pageIndex]
		if page == nil then
			box.Visible = false
			return
		end
		speaker.Text = page.speaker
		line.Text = page.line
		nextButton.Text = if pageIndex < #pages then "Next" else "Close"
		box.Visible = true
	end
	nextButton.Activated:Connect(function()
		pageIndex += 1
		showPage()
	end)

	-- the what-next card
	local card = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(320, 260),
		Visible = false,
	})
	Theme.pad(card, 10)
	local cardTitle = Theme.label(card, "", {
		Size = UDim2.new(1, 0, 0, 28),
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading,
		TextColor3 = Theme.color.gold,
	})
	Theme.label(card, "To be continued...", {
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = Theme.color.muted,
	})
	local choices = Theme.box(card, {
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -58 - Theme.size.row - 6),
	})
	Theme.list(choices, Enum.FillDirection.Vertical)
	local closeButton = Theme.button(card, "Close", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(120, Theme.size.row),
	})
	closeButton.Activated:Connect(function()
		card.Visible = false
	end)

	Net.onClient("Story.State", function(state: any)
		if type(state) ~= "table" or type(state.text) ~= "string" then
			objective.Visible = false
			return
		end
		local text = state.text
		if type(state.goal) == "number" and state.goal > 1 and type(state.count) == "number" then
			text = `{text} ({state.count}/{state.goal})`
		end
		objectiveText.Text = text
		objective.Visible = true
		if type(state.dialogue) == "table" then
			pages = state.dialogue
			pageIndex = 1
			showPage()
		end
	end)

	Net.onClient("Story.ChapterDone", function(done: any)
		if type(done) ~= "table" or type(done.next) ~= "table" then
			return
		end
		cardTitle.Text = "Chapter complete"
		Theme.clear(choices)
		for _, choice in done.next do
			if type(choice) == "table" and type(choice.text) == "string" then
				Theme.label(choices, choice.text, {
					Size = UDim2.new(1, 0, 0, 24),
					TextXAlignment = Enum.TextXAlignment.Left,
				})
			end
		end
		card.Visible = true
	end)
end

return Story
