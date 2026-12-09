--!strict
-- Design tokens (colours, fonts, sizes) and the small UI helpers every client screen is built from.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = {}

type Props = { [string]: any }

-- shortcut: read once at load, like the other screens; a live input switch needs a rebuild
local TOUCH = UserInputService.PreferredInput == Enum.PreferredInput.Touch

Theme.color = {
	ink = Color3.fromRGB(20, 16, 12), -- darkest background
	panel = Color3.fromRGB(36, 29, 22), -- panel fill
	raised = Color3.fromRGB(56, 45, 33), -- buttons and cards
	stroke = Color3.fromRGB(98, 79, 53), -- borders
	gold = Color3.fromRGB(218, 174, 84), -- accent: selected, equipped
	mutedGold = Color3.fromRGB(168, 142, 88), -- affinity marks
	text = Color3.fromRGB(238, 226, 202), -- parchment
	muted = Color3.fromRGB(168, 153, 128), -- secondary text
	health = Color3.fromRGB(190, 52, 46),
	shield = Color3.fromRGB(226, 232, 244),
	energy = Color3.fromRGB(70, 120, 190), -- bars other than health are muted so health reads first
	stamina = Color3.fromRGB(120, 165, 95),
	stagger = Color3.fromRGB(240, 200, 90),
	bronze = Color3.fromRGB(140, 98, 52), -- button and panel borders at rest
	goldHi = Color3.fromRGB(247, 214, 140), -- light end of the gold: primary buttons, highlights
	ember = Color3.fromRGB(232, 120, 48), -- warm alert accent
	teal = Color3.fromRGB(64, 190, 178), -- cool accent: objectives, distance
	danger = Color3.fromRGB(190, 52, 46), -- destructive actions
}

Theme.font = {
	title = Font.fromEnum(Enum.Font.Fondamento),
	body = Font.fromEnum(Enum.Font.GothamMedium),
	bold = Font.fromEnum(Enum.Font.GothamBold),
	num = Font.fromEnum(Enum.Font.GothamBold), -- numbers (Gotham digits are tabular, so counters do not jitter)
}

Theme.size = {
	title = 30,
	heading = 18,
	body = 14,
	small = if TOUCH then 14 else 12, -- 14 px is the floor on a phone
	corner = 4,
	gap = 6,
	row = if TOUCH then 44 else 36, -- height of a button row; big enough for a thumb
}

-- Named text sizes (px), phone-safe. Use these for new text; `size` above is what older screens use.
Theme.type = {
	title = 30,
	heading = 20,
	body = 16,
	hud = 14, -- numbers on bars and slots
	caption = if TOUCH then 14 else 12, -- the floor
}

-- Border thickness (px).
Theme.line = {
	thin = 1,
	normal = 2,
	strong = 3,
}

Theme.gradient = {
	-- multiplies the fill: top as is, bottom about 13% darker
	panel = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(222, 222, 222)),
	border = ColorSequence.new(Color3.fromRGB(196, 150, 82), Color3.fromRGB(98, 70, 40)), -- panel border, top to bottom
	primary = ColorSequence.new(Color3.fromRGB(247, 214, 140), Color3.fromRGB(176, 128, 56)), -- primary button fill
}

local function apply(instance: Instance, props: Props?, parent: Instance?)
	if props then
		for key, value in props do
			(instance :: any)[key] = value
		end
	end
	instance.Parent = parent
end

-- A ScreenGui under PlayerGui that survives respawn.
function Theme.screen(name: string, displayOrder: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = displayOrder or 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function Theme.corner(parent: Instance, radius: number?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or Theme.size.corner)
	corner.Parent = parent
end

-- A border. A panel or button already has its "Border" stroke: that one is restyled (its gradient dropped, so the
-- colour given is the colour shown) instead of a second one being stacked on top.
function Theme.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local existing = parent:FindFirstChild("Border")
	local stroke = if existing and existing:IsA("UIStroke") then existing else Instance.new("UIStroke")
	local gradient = stroke:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient:Destroy()
	end
	stroke.Name = "Border"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color or Theme.color.stroke
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

-- The one UI tween: Quad Out, started at once. Fades use it so they all feel alike.
function Theme.tween(instance: Instance, seconds: number, goal: Props): Tween
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(instance, info, goal)
	tween:Play()
	return tween
end

function Theme.pad(parent: Instance, pixels: number)
	local padding = Instance.new("UIPadding")
	local inset = UDim.new(0, pixels)
	padding.PaddingTop, padding.PaddingBottom, padding.PaddingLeft, padding.PaddingRight = inset, inset, inset, inset
	padding.Parent = parent
end

function Theme.list(parent: Instance, direction: Enum.FillDirection, gap: number?): UIListLayout
	local hairline = parent:FindFirstChild("Hairline") -- a panel's hairline would become a row of the list
	if hairline then
		hairline:Destroy()
	end
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap or Theme.size.gap)
	layout.Parent = parent
	return layout
end

function Theme.panel(parent: Instance?, props: Props?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Theme.color.panel
	frame.BorderSizePixel = 0
	Theme.corner(frame)
	local border = Theme.stroke(frame, Color3.new(1, 1, 1), Theme.line.normal)
	local edge = Instance.new("UIGradient") -- lit bronze at the top, dark at the bottom
	edge.Color = Theme.gradient.border
	edge.Rotation = 90
	edge.Parent = border
	local shade = Instance.new("UIGradient")
	shade.Color = Theme.gradient.panel
	shade.Rotation = 90
	shade.Parent = frame
	-- a gold hairline 3 px inside the border; Theme.list removes it from panels that lay out their children
	local hairline = Theme.box(frame, {
		Name = "Hairline",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
	})
	Theme.corner(hairline, math.max(Theme.size.corner - 1, 0))
	local line = Instance.new("UIStroke")
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Color = Theme.color.gold
	line.Thickness = Theme.line.thin
	line.Transparency = 0.75
	line.Parent = hairline
	apply(frame, props, parent)
	return frame
end

-- An invisible container; with a BackgroundColor3 and no BackgroundTransparency it is a visible fill.
function Theme.box(parent: Instance?, props: Props?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = if props
			and props.BackgroundColor3
			and props.BackgroundTransparency == nil
		then 0
		else 1
	frame.BorderSizePixel = 0
	apply(frame, props, parent)
	return frame
end

function Theme.label(parent: Instance?, text: string, props: Props?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = Theme.font.body
	label.TextSize = Theme.size.body
	label.TextColor3 = Theme.color.text
	label.TextWrapped = true
	label.Text = text
	apply(label, props, parent)
	return label
end

-- A wrapped text block that grows downward to fit its text (for lists).
function Theme.paragraph(parent: Instance?, text: string, props: Props?): TextLabel
	local label = Theme.label(nil, text, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	apply(label, props, parent)
	return label
end

function Theme.button(parent: Instance?, text: string, props: Props?): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = Theme.color.raised
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.FontFace = Theme.font.bold
	button.TextSize = Theme.size.body
	button.TextColor3 = Theme.color.text
	button.TextWrapped = true
	button.Text = text
	Theme.corner(button)
	local border = Theme.stroke(button, Theme.color.bronze, Theme.line.thin)
	local scale = Instance.new("UIScale")
	scale.Parent = button

	-- hover and gamepad selection: gold border, 1.03x; press: 0.96x; Interactable = false: dimmed text
	local lit, pressed = false, false
	local rest = border.Color
	local function refresh()
		local goal = if not button.Interactable then 1 elseif pressed then 0.96 elseif lit then 1.03 else 1
		if GuiService.ReducedMotionEnabled then
			scale.Scale = goal
		else
			Theme.tween(scale, 0.08, { Scale = goal })
		end
	end
	local function setLit(on: boolean)
		if on == lit then
			return
		end
		lit = on
		if on then
			rest = border.Color -- whatever the screen set (a selected card keeps its colour when the pointer leaves)
			border.Color = Theme.color.gold
		else
			border.Color = rest
			pressed = false
		end
		refresh()
	end
	button.MouseEnter:Connect(function()
		setLit(button.Interactable)
	end)
	button.MouseLeave:Connect(function()
		setLit(false)
	end)
	button.SelectionGained:Connect(function()
		setLit(button.Interactable)
	end)
	button.SelectionLost:Connect(function()
		setLit(false)
	end)
	button.MouseButton1Down:Connect(function()
		pressed = button.Interactable
		refresh()
	end)
	button.MouseButton1Up:Connect(function()
		pressed = false
		refresh()
	end)
	button:GetPropertyChangedSignal("Interactable"):Connect(function()
		button.TextTransparency = if button.Interactable then 0 else 0.5
		if not button.Interactable then
			setLit(false)
		end
		refresh()
	end)
	apply(button, props, parent)
	return button
end

-- Makes a button the primary action: a gold gradient fill with dark text.
function Theme.primary(button: TextButton)
	button.BackgroundColor3 = Color3.new(1, 1, 1)
	button.TextColor3 = Theme.color.ink
	local fill = Instance.new("UIGradient")
	fill.Color = Theme.gradient.primary
	fill.Rotation = 90
	fill.Parent = button
end

type Opening = { home: UDim2, scrimAlpha: number?, tweens: { Tween } }
local opening: { [GuiObject]: Opening } = setmetatable({}, { __mode = "k" }) :: any

-- Opens a window: it rises 10 px and grows from 0.94x over 0.14 s, and its scrim (if any) fades in over 0.2 s.
-- Call it right after setting Visible = true. Skipped when the player asked for reduced motion.
function Theme.open(window: GuiObject, scrim: GuiObject?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local state = opening[window]
	if state then -- opened again mid-animation: stop it and start from the real resting place, not from the offset
		for _, tween in state.tweens do
			tween:Cancel()
		end
	else
		state =
			{ home = window.Position, scrimAlpha = if scrim then scrim.BackgroundTransparency else nil, tweens = {} }
		opening[window] = state
	end
	local current = state :: Opening
	current.tweens = {}
	local found = window:FindFirstChild("OpenScale")
	local scaleObject = if found and found:IsA("UIScale") then found else Instance.new("UIScale")
	scaleObject.Name = "OpenScale"
	scaleObject.Parent = window
	scaleObject.Scale = 0.94
	window.Position = current.home + UDim2.fromOffset(0, 10)
	table.insert(current.tweens, Theme.tween(scaleObject, 0.14, { Scale = 1 }))
	local rise = Theme.tween(window, 0.14, { Position = current.home })
	table.insert(current.tweens, rise)
	rise.Completed:Once(function(status)
		if status == Enum.PlaybackState.Completed and opening[window] == current then
			opening[window] = nil -- a later open reads the window's position afresh
		end
	end)
	if scrim and current.scrimAlpha then
		scrim.BackgroundTransparency = 1
		table.insert(current.tweens, Theme.tween(scrim, 0.2, { BackgroundTransparency = current.scrimAlpha }))
	end
end

-- Shrinks the text to fit its box instead of clipping, never above maxSize.
function Theme.fitText(label: TextLabel | TextButton, maxSize: number?)
	(label :: any).TextScaled = true
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MaxTextSize = maxSize or Theme.size.body
	constraint.MinTextSize = 8
	constraint.Parent = label
end

-- A progress bar. Set the fill with `fill.Size = UDim2.fromScale(fraction, 1)`.
function Theme.bar(parent: Instance?, color: Color3, props: Props?): (Frame, Frame)
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Theme.color.ink
	back.BorderSizePixel = 0
	back.ClipsDescendants = true
	Theme.corner(back, 3)
	Theme.stroke(back, nil, Theme.line.normal)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	Theme.corner(fill, 3)
	fill.Parent = back
	apply(back, props, parent)
	return back, fill
end

-- A vertical list that scrolls when its content is taller than the frame.
function Theme.scroll(parent: Instance?, props: Props?): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.color.gold
	apply(scroll, props, parent)
	return scroll
end

-- Readable text colour on top of a coloured fill (dark ink on light colours, parchment on dark ones).
-- WCAG relative luminance (linearised sRGB); 0.18 is about where ink and parchment contrast equally.
function Theme.onColor(color: Color3): Color3
	local function linear(channel: number): number
		return if channel <= 0.04045 then channel / 12.92 else ((channel + 0.055) / 1.055) ^ 2.4
	end
	local luminance = 0.2126 * linear(color.R) + 0.7152 * linear(color.G) + 0.0722 * linear(color.B)
	return if luminance > 0.18 then Theme.color.ink else Theme.color.text
end

-- Destroys the GuiObject children of a container and keeps its layout and padding.
function Theme.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

return Theme
