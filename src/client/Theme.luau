--!strict
-- Design tokens (colours, fonts, sizes) and the small UI helpers every client screen is built from.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Theme = {}

type Props = { [string]: any }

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
}

Theme.font = {
	title = Font.fromEnum(Enum.Font.Fondamento),
	body = Font.fromEnum(Enum.Font.GothamMedium),
	bold = Font.fromEnum(Enum.Font.GothamBold),
}

Theme.size = {
	title = 30,
	heading = 18,
	body = 14,
	small = 12,
	corner = 4,
	gap = 6,
	row = 36, -- height of a button row; big enough for a thumb
}

-- Named text sizes (px), phone-safe. Use these for new text; `size` above is what older screens use.
Theme.type = {
	title = 30,
	heading = 20,
	body = 16,
	hud = 14, -- numbers on bars and slots
	caption = 12, -- the floor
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

function Theme.stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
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
	Theme.stroke(frame, nil, Theme.line.normal)
	local shade = Instance.new("UIGradient")
	shade.Color = Theme.gradient.panel
	shade.Rotation = 90
	shade.Parent = frame
	apply(frame, props, parent)
	return frame
end

-- An invisible container.
function Theme.box(parent: Instance?, props: Props?): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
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
	button.AutoButtonColor = true
	button.FontFace = Theme.font.bold
	button.TextSize = Theme.size.body
	button.TextColor3 = Theme.color.text
	button.TextWrapped = true
	button.Text = text
	Theme.corner(button)
	apply(button, props, parent)
	return button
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
