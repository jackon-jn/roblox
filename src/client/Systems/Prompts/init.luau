--!strict
-- Themed interaction prompts. Every ProximityPrompt in the workspace is switched to the Custom style (on this client
-- only) and drawn here instead of with Roblox's default bubble: a row with a key cap (none on touch, where the whole
-- row is the tap area), the action text in the title font and the object text under it. The row fills gold while a
-- hold is in progress. The rows stack mid-screen, clear of the Dock and the touch thumbstick and jump button. The
-- server still decides what a trigger does; this only draws the prompt and forwards the press.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Theme = require(script.Parent.Parent.Theme)

local ROW_WIDTH = 240
local ROW_HEIGHT = 48 -- a thumb target (44 px or more)
local CAP = 36

local Prompts = {}

type Row = { button: TextButton, fill: Frame }

local rows: { [ProximityPrompt]: Row } = {}
local holder: Frame

local function customize(instance: Instance)
	if instance:IsA("ProximityPrompt") then
		instance.Style = Enum.ProximityPromptStyle.Custom
	end
end

local function show(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	if rows[prompt] then
		return
	end
	local touch = inputType == Enum.ProximityPromptInputType.Touch
	local button = Theme.button(holder, "", {
		Size = UDim2.fromOffset(ROW_WIDTH, ROW_HEIGHT),
		BackgroundColor3 = Theme.color.panel,
		AutoButtonColor = false,
		ClipsDescendants = true,
	})
	Theme.stroke(button, Theme.color.gold, Theme.line.thin)
	local fill = Theme.box(button, { Size = UDim2.fromScale(0, 1), ZIndex = 1 })
	fill.BackgroundColor3 = Theme.color.gold
	fill.BackgroundTransparency = 0.6
	local textLeft = 10
	if not touch then
		local key = if inputType == Enum.ProximityPromptInputType.Gamepad
			then prompt.GamepadKeyCode.Name
			else prompt.KeyboardKeyCode.Name
		local cap = Theme.label(button, key, {
			Position = UDim2.fromOffset(6, (ROW_HEIGHT - CAP) // 2),
			Size = UDim2.fromOffset(CAP, CAP),
			BackgroundColor3 = Theme.color.raised,
			BackgroundTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = Theme.font.bold,
			TextSize = Theme.type.body,
			ZIndex = 2,
		})
		Theme.corner(cap)
		Theme.stroke(cap, Theme.color.stroke, Theme.line.thin)
		textLeft = CAP + 14
	end
	local hasObject = prompt.ObjectText ~= ""
	Theme.label(button, prompt.ActionText, {
		Position = UDim2.fromOffset(textLeft, if hasObject then 3 else 0),
		Size = UDim2.new(1, -(textLeft + 8), 0, if hasObject then 24 else ROW_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.font.title,
		TextSize = Theme.type.heading,
		ZIndex = 2,
	})
	if hasObject then
		Theme.label(button, prompt.ObjectText, {
			Position = UDim2.fromOffset(textLeft, 26),
			Size = UDim2.new(1, -(textLeft + 8), 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.color.muted,
			TextSize = Theme.type.hud,
			ZIndex = 2,
		})
	end
	-- the engine already handles the keyboard and gamepad; a tap or click on the row forwards a press
	button.MouseButton1Down:Connect(function()
		prompt:InputHoldBegin()
	end)
	button.MouseButton1Up:Connect(function()
		prompt:InputHoldEnd()
	end)
	button.MouseLeave:Connect(function()
		prompt:InputHoldEnd()
	end)
	rows[prompt] = { button = button, fill = fill }
end

function Prompts.start()
	local gui = Theme.screen("Prompts", 2)
	holder = Theme.box(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(ROW_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, Theme.size.gap)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = holder

	-- the Story dialogue box takes the same spot: hide the rows while any child of the Story gui is up
	task.spawn(function()
		local story = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("Story")
		local function refresh()
			local up = false
			for _, child in story:GetChildren() do
				if child:IsA("GuiObject") and child.Visible then
					up = true
					break
				end
			end
			holder.Visible = not up
		end
		local function watch(child: Instance)
			if child:IsA("GuiObject") then
				child:GetPropertyChangedSignal("Visible"):Connect(refresh)
			end
		end
		for _, child in story:GetChildren() do
			watch(child)
		end
		story.ChildAdded:Connect(function(child)
			watch(child)
			refresh()
		end)
		refresh()
	end)

	ProximityPromptService.PromptShown:Connect(show)
	ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
		local row = rows[prompt]
		if row then
			row.button:Destroy()
			rows[prompt] = nil
		end
	end)
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt)
		local row = rows[prompt]
		if row then
			row.fill.Size = UDim2.fromScale(0, 1)
			Theme.tween(row.fill, math.max(prompt.HoldDuration, 0.1), { Size = UDim2.fromScale(1, 1) })
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt: ProximityPrompt)
		local row = rows[prompt]
		if row then
			row.fill.Size = UDim2.fromScale(0, 1)
		end
	end)

	workspace.DescendantAdded:Connect(customize)
	for _, instance in workspace:GetDescendants() do
		customize(instance)
	end
end

return Prompts
