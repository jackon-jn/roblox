--!strict
-- The one button dock at the top right (under the Roblox menu buttons): Bag, Quests and Sound each add their own
-- button with Dock.add, so the three sit together in a row. Buttons are at least 44 px tall, as a thumb needs.
-- The dock hides while a modal (Bag, Quests, Sound, Merchant, floor-clear, chapter card) is open.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require(script.Parent.Parent.Parent.Theme)

local Dock = {}

Dock.TOP = 96 -- below the Roblox top bar and menu buttons
Dock.HEIGHT = 44
Dock.BOTTOM = Dock.TOP + Dock.HEIGHT -- panels that hang from the dock start at BOTTOM + gap

local BUTTON_WIDTH = 60
-- On a phone the right side belongs to Attack, Jump, Dodge and the ability slots, and the row would also hide
-- ProximityPrompts, so it sits top left under the XP panel and the Test button instead.
local TOUCH_TOP = 152
-- ScreenGuis whose big children (a window, a scrim) are modals. Found by name so those systems stay untouched.
local MODAL_GUIS: { [string]: boolean } = {
	Inventory = true,
	Quests = true,
	QuestsScrim = true,
	Audio = true,
	AudioScrim = true,
	Shop = true,
	DungeonScrim = true,
	Story = true,
}
local MODAL_HEIGHT = 0.4 -- of the screen: a bigger visible child is a modal, a banner or dialogue line is not
local row: Frame? = nil
local dockGui: ScreenGui? = nil

local function place()
	local made = row
	if made == nil then
		return
	end
	local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	made.AnchorPoint = Vector2.new(if touch then 0 else 1, 0)
	made.Position = if touch then UDim2.fromOffset(8, TOUCH_TOP) else UDim2.new(1, -8, 0, Dock.TOP)
	local layout = made:FindFirstChildWhichIsA("UIListLayout")
	if layout then
		layout.HorizontalAlignment = if touch then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Right
	end
end

local function modalOpen(playerGui: Instance): boolean
	for name in MODAL_GUIS do
		local gui = playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") and gui.Enabled then
			for _, child in gui:GetChildren() do
				if
					child:IsA("GuiObject")
					and child.Visible
					and child.AbsoluteSize.Y >= gui.AbsoluteSize.Y * MODAL_HEIGHT
				then
					return true
				end
			end
		end
	end
	return false
end

local function watchGui(playerGui: Instance, gui: Instance)
	local function refresh()
		if dockGui then
			dockGui.Enabled = not modalOpen(playerGui)
		end
	end
	local function watchChild(child: Instance)
		if child:IsA("GuiObject") then
			child:GetPropertyChangedSignal("Visible"):Connect(refresh)
			child:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
		end
	end
	gui.ChildAdded:Connect(function(child)
		watchChild(child)
		refresh()
	end)
	for _, child in gui:GetChildren() do
		watchChild(child)
	end
end

local function dockRow(): Frame
	if row then
		return row
	end
	local gui = Theme.screen("Dock", 3) -- under every screen that opens from it
	dockGui = gui
	local made = Theme.box(gui, {
		Name = "Dock",
		Size = UDim2.fromOffset(0, Dock.HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
	})
	Theme.list(made, Enum.FillDirection.Horizontal)
	row = made
	place()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, child in playerGui:GetChildren() do
		if MODAL_GUIS[child.Name] then
			watchGui(playerGui, child)
		end
	end
	playerGui.ChildAdded:Connect(function(child)
		if MODAL_GUIS[child.Name] then
			watchGui(playerGui, child)
		end
	end)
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
