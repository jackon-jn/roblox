--!strict
-- The one button dock at the top right (under the Roblox menu buttons): Bag, Quests and Sound each add their own
-- button with Dock.add, so the three sit together in a row. Buttons are at least 44 px tall, as a thumb needs.

local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Parent.Parent.Theme)

local Dock = {}

Dock.TOP = 96 -- below the Roblox top bar and menu buttons
Dock.HEIGHT = 44
Dock.BOTTOM = Dock.TOP + Dock.HEIGHT -- panels that hang from the dock start at BOTTOM + gap

local BUTTON_WIDTH = 60
-- On a phone the Attack and Jump buttons fill the right edge up to 96 px in, so the row sits left of them.
-- shortcut: read once at build; upgrade if input can switch mid-session and the row must follow.
local RIGHT_MARGIN = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 104 else 8
local row: Frame? = nil

local function dockRow(): Frame
	if row then
		return row
	end
	local gui = Theme.screen("Dock", 3) -- under every screen that opens from it
	local made = Theme.box(gui, {
		Name = "Dock",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -RIGHT_MARGIN, 0, Dock.TOP),
		Size = UDim2.fromOffset(0, Dock.HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	local layout = Theme.list(made, Enum.FillDirection.Horizontal)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	row = made
	return made
end

-- Adds a dock button; `order` fixes its place from left to right. Returns the button.
function Dock.add(name: string, order: number, onPress: () -> ()): TextButton
	local button = Theme.button(dockRow(), name, {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.fromOffset(BUTTON_WIDTH, Dock.HEIGHT),
		BackgroundColor3 = Theme.color.panel,
	})
	Theme.stroke(button, Theme.color.stroke, Theme.line.normal)
	Theme.fitText(button, Theme.type.hud)
	button.Activated:Connect(onPress)
	return button
end

return Dock
