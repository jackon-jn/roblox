--!strict
-- Sound settings: a dock button (Inventory/Dock) that opens a panel with three sliders (master, music, effects).

local UserInputService = game:GetService("UserInputService")

local Dock = require(script.Parent.Parent.Inventory.Dock)
local Settings = require(script.Parent.Settings)
local Theme = require(script.Parent.Parent.Parent.Theme)

local Panel = {}

type Name = "master" | "music" | "sfx"
local ROWS: { { any } } = { { "master", "Master" }, { "music", "Music" }, { "sfx", "Effects" } }

local ROW = 48 -- slider row: a 44+ px touch area around a thin track

local function slider(parent: Instance, name: Name, title: string, y: number)
	Theme.label(parent, title, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.fromOffset(80, ROW),
		FontFace = Theme.font.bold,
		TextSize = Theme.type.body,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	-- `hit` is the whole row height and takes the input; `track` is the thin bar drawn inside it
	-- Active: the row takes the press, so it never falls through to the scrim behind (which would close the panel)
	local hit = Theme.box(parent, {
		Position = UDim2.fromOffset(86, y),
		Size = UDim2.new(1, -86, 0, ROW),
		Active = true,
	})
	local track = Theme.box(hit, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, -52, 0, 12),
		BackgroundColor3 = Theme.color.ink,
		BackgroundTransparency = 0, -- Theme.box is transparent by default: a coloured bar must say so
	})
	Theme.corner(track)
	Theme.stroke(track)
	local fill = Theme.box(track, { BackgroundColor3 = Theme.color.gold, BackgroundTransparency = 0 })
	Theme.corner(fill)
	local knob = Theme.box(track, {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Theme.color.text,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
	Theme.corner(knob, 11)
	Theme.stroke(knob, Theme.color.gold, 2)
	local percent = Theme.label(hit, "", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(46, ROW),
		FontFace = Theme.font.bold,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local function show()
		local value = Settings.get()[name]
		fill.Size = UDim2.fromScale(value, 1)
		knob.Position = UDim2.fromScale(value, 0.5)
		percent.Text = `{math.floor(value * 100 + 0.5)}%`
	end
	local function setFrom(x: number)
		Settings.set(name, (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1))
	end
	local dragging = false
	hit.InputBegan:Connect(function(input)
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
	-- a centred modal like the Quest Board: the scrim covers the whole screen (no insets), the window stays safe
	local scrimGui = Theme.screen("AudioScrim", 5)
	scrimGui.ScreenInsets = Enum.ScreenInsets.None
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

	local gui = Theme.screen("Audio", 6)
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(320, 68 + #ROWS * ROW + 20),
		Visible = false,
		Active = true, -- a press on the panel's own background must not reach the scrim and close it
	})
	Theme.stroke(panel, Theme.color.gold, Theme.line.normal)
	Theme.pad(panel, 10)
	Theme.label(panel, "Sound", {
		Size = UDim2.new(1, -52, 0, 40),
		FontFace = Theme.font.title,
		TextSize = Theme.type.title,
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local close = Theme.button(panel, "X", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
		FontFace = Theme.font.bold,
		TextSize = Theme.type.heading,
	})
	Theme.stroke(close)
	Theme.box(panel, {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.color.gold,
		BackgroundTransparency = 0.4,
	})
	local rows = Theme.box(panel, { Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 1, -60) })
	for i, row in ROWS do
		slider(rows, row[1], row[2], (i - 1) * ROW)
	end
	local function setOpen(open: boolean)
		panel.Visible = open
		scrim.Visible = open
	end
	close.Activated:Connect(function()
		setOpen(false)
	end)
	scrim.Activated:Connect(function()
		setOpen(false)
	end)
	Dock.add("Sound", 3, function()
		setOpen(not panel.Visible)
	end)
end

return Panel
