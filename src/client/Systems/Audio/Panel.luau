--!strict
-- Sound settings: a small button that opens a panel with three sliders (master, music, effects).

local UserInputService = game:GetService("UserInputService")

local Settings = require(script.Parent.Settings)
local Theme = require(script.Parent.Parent.Parent.Theme)

local Panel = {}

type Name = "master" | "music" | "sfx"
local ROWS: { { any } } = { { "master", "Master" }, { "music", "Music" }, { "sfx", "Effects" } }

local function slider(parent: Instance, name: Name, title: string, y: number)
	Theme.label(parent, title, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(70, Theme.size.row),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local track = Theme.box(parent, {
		Position = UDim2.fromOffset(76, y + 8),
		Size = UDim2.new(1, -76, 0, Theme.size.row - 16),
		BackgroundColor3 = Theme.color.ink,
	})
	Theme.corner(track)
	local fill = Theme.box(track, { BackgroundColor3 = Theme.color.gold, BorderSizePixel = 0 })
	Theme.corner(fill)

	local function show()
		fill.Size = UDim2.fromScale(Settings.get()[name], 1)
	end
	local function setFrom(x: number)
		Settings.set(name, (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1))
	end
	local dragging = false
	track.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			if dragging then
				dragging = false
				Settings.save()
			end
		end
	end)
	Settings.changed:Connect(show)
	show()
end

function Panel.build()
	local gui = Theme.screen("Audio", 6)
	local toggle = Theme.button(gui, "Sound", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(72, Theme.size.row),
	})
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12 + Theme.size.row + Theme.size.gap),
		Size = UDim2.fromOffset(240, #ROWS * Theme.size.row + 16),
		Visible = false,
	})
	Theme.pad(panel, 8)
	for i, row in ROWS do
		slider(panel, row[1], row[2], (i - 1) * Theme.size.row)
	end
	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)
end

return Panel
