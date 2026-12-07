--!strict
-- First-join body picker: the server asks with Avatar.PickBody, the player taps Boy or Girl.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Avatar = {}

local gui: ScreenGui? = nil

local function close()
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function show()
	if gui then
		return
	end
	local screen = Theme.screen("AvatarPicker", 100)
	screen.ScreenInsets = Enum.ScreenInsets.None -- the backdrop covers the whole screen
	gui = screen

	local backdrop = Theme.box(screen, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.color.ink,
		Active = true, -- clicks do not reach the world behind
	})

	local title = Theme.label(backdrop, "Choose your hero", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.17),
		Size = UDim2.fromScale(0.8, 0.14),
		FontFace = Theme.font.title,
		TextColor3 = Theme.color.gold,
	})
	Theme.fitText(title, 48)

	for index, body in { "Boy", "Girl" } do
		local card = Theme.button(backdrop, body, {
			Name = body,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(if index == 1 then 0.32 else 0.68, 0.58),
			Size = UDim2.fromScale(0.3, 0.52),
			FontFace = Theme.font.title,
			BackgroundColor3 = Theme.color.panel,
		})
		Theme.fitText(card, 44)
		Theme.pad(card, 16)
		Theme.stroke(card, Theme.color.gold, 2)
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(280, 320)
		limit.Parent = card
		card.Activated:Connect(function()
			close() -- first, so a double tap cannot send twice
			Net.fireServer("Avatar.ChooseBody", body)
		end)
	end

	Theme.label(backdrop, "You can switch later in the Test panel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.92),
		Size = UDim2.new(0.9, 0, 0, 20),
		TextColor3 = Theme.color.muted,
	})
end

function Avatar.start()
	Net.onClient("Avatar.PickBody", show)
end

return Avatar
