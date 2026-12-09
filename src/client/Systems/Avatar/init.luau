--!strict
-- Character creator screen. The server opens it with Avatar.OpenCreator: no look = first join (must be completed),
-- a look = reopened at a mirror or from the Test panel (can be cancelled). The player picks body, skin, face, hair,
-- hair colour and outfit on a live 3D preview (a dressed copy of their own character), and Confirm sends the look
-- with Avatar.SaveLook. The server validates it and dresses the real character.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Builder = require(ReplicatedStorage.Shared.Avatar.Builder)
local Net = require(ReplicatedStorage.Shared.Net)
local Options = require(ReplicatedStorage.Shared.Avatar.Options)
local Theme = require(script.Parent.Parent.Theme)

local Avatar = {}

type Look = Options.Look

local CELL = 44 -- side of a swatch and height of every option button: a full thumb target
local NAMED = 104 -- width of a button with a name on it
local HEAD = 40 -- title height
local FOOT = 48 -- Confirm / Cancel row height
local GAP = 8
local SHORT = 420 -- a window lower than this is a phone on its side
local SPIN = 0.5 -- radians per second, until the player drags the preview
local DRAG = 0.01 -- radians per dragged pixel
local FOV = 30
local OUTFIT_NAMES: { [string]: string } = { linen = "Linen tunic", leather = "Leather vest", wool = "Wool hood" }

local player = Players.LocalPlayer

local gui: ScreenGui? = nil
local connections: { RBXScriptConnection } = {}

local function close()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function titleCase(word: string): string
	return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
end

-- Marks a button as the chosen one: thick gold border.
local function mark(stroke: UIStroke, on: boolean)
	stroke.Color = if on then Theme.color.gold else Theme.color.stroke
	stroke.Thickness = if on then 3 else 1
end

--[[
	The preview: a copy of the player's character in a ViewportFrame, turning slowly until dragged.
	Returns the function that dresses the copy in a look (a no-op until the character has arrived).
]]
local function buildPreview(viewport: ViewportFrame, screen: ScreenGui): (look: Look) -> ()
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local clone: Model? = nil
	local pending: Look? = nil
	local yaw, spinning, dragging = 0, true, false
	local centreY, halfHeight, halfWidth = 0, 3, 2

	local function frame()
		local size = viewport.AbsoluteSize
		local aspect = if size.Y > 0 then size.X / size.Y else 1
		local tangent = math.tan(math.rad(FOV / 2))
		local distance = math.max(halfHeight / tangent, halfWidth / (tangent * aspect)) * 1.2
		-- the character faces -Z, so the camera stands on that side
		local y = centreY - halfHeight * 0.1 -- aim a little low: the character sits clear of the hint at the bottom
		camera.CFrame = CFrame.lookAt(Vector3.new(0, y, -distance), Vector3.new(0, y, 0))
	end
	viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(frame)

	local function dress(look: Look)
		pending = look
		local kit = ReplicatedStorage:FindFirstChild("CharacterKit")
		if clone and kit then
			local affinity = player:GetAttribute("Affinity")
			Builder.apply(clone, look, if type(affinity) == "string" then affinity else nil, kit)
		end
	end

	task.spawn(function()
		local character = player.Character or player.CharacterAdded:Wait()
		character:WaitForChild("HumanoidRootPart", 10)
		character:WaitForChild("Head", 10)
		if gui ~= screen then
			return -- closed while waiting
		end
		character.Archivable = true
		local copy = character:Clone()
		for _, descendant in copy:GetDescendants() do
			if descendant:IsA("LuaSourceContainer") or descendant:IsA("ForceField") then
				descendant:Destroy()
			elseif descendant:IsA("Motor6D") then
				descendant.Transform = CFrame.identity -- stand straight, not frozen mid-animation
			end
		end
		local root = copy:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.Anchored = true
		end
		copy:PivotTo(CFrame.identity)
		copy.Parent = world
		clone = copy
		if pending then
			dress(pending)
		end
		local box, size = copy:GetBoundingBox()
		centreY, halfHeight, halfWidth = box.Position.Y, size.Y / 2, math.max(size.X, size.Z) / 2
		frame()
	end)

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			if spinning then
				yaw += dt * SPIN
			end
			if clone then
				clone:PivotTo(CFrame.Angles(0, yaw, 0))
			end
		end)
	)
	local function pointer(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	viewport.InputBegan:Connect(function(input)
		if pointer(input) then
			dragging, spinning = true, false
		end
	end)
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local moved = input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			if dragging and moved then
				yaw += input.Delta.X * DRAG
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if pointer(input) then
				dragging = false
			end
		end)
	)
	return dress
end

local function show(start: Look?)
	if gui then
		return
	end
	-- the outfit the server sent is owned, even when it is an earned one this screen does not list as a starter
	local owned: { [string]: boolean } = {}
	if type(start) == "table" and type(start.Outfit) == "string" then
		owned[start.Outfit] = true
	end
	local closable = start ~= nil
	local look: Look = table.clone(if start ~= nil and Options.valid(start, owned) then start else Options.DEFAULT)

	local screen = Theme.screen("CharacterCreator", 100)
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.ClipToDeviceSafeArea = false -- the backdrop below is oversized so it also covers the notch and top bar
	gui = screen

	Theme.box(screen, {
		Name = "Backdrop",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(3, 3),
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.color.ink,
		Active = true, -- clicks do not reach the world behind
	})
	local content = Theme.box(screen, {
		Name = "Content",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(1000, 700)
	limit.Parent = content
	Theme.pad(content, GAP)

	local title = Theme.label(content, "Create your hero", {
		Name = "Title",
		Size = UDim2.new(1, 0, 0, HEAD),
		FontFace = Theme.font.title,
		TextColor3 = Theme.color.gold,
	})
	Theme.fitText(title, Theme.size.title)

	local preview = Instance.new("ViewportFrame")
	preview.Name = "Preview"
	preview.BackgroundColor3 = Theme.color.panel
	preview.BorderSizePixel = 0
	preview.Ambient = Color3.fromRGB(170, 160, 150)
	preview.LightColor = Color3.fromRGB(255, 244, 224)
	preview.LightDirection = Vector3.new(0.5, -1, 1)
	preview.Active = true
	Theme.corner(preview)
	Theme.stroke(preview)
	preview.Parent = content
	Theme.label(preview, "Drag to turn", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, 0, 0, 16),
		TextSize = Theme.size.small,
		TextColor3 = Theme.color.muted,
	})
	local dress = buildPreview(preview, screen)

	local options = Theme.scroll(content, { Name = "Options", ScrollBarThickness = 8 }) -- 4 px is easy to miss: the player must see there is more below
	Theme.list(options, Enum.FillDirection.Vertical, GAP)
	Theme.pad(options, 4)

	local footer = Theme.box(content, { Name = "Footer", AnchorPoint = Vector2.new(0, 1) })

	-- Sections --------------------------------------------------------------------------------------------------
	local refreshers: { () -> () } = {}
	local function refresh()
		for _, run in refreshers do
			run()
		end
		dress(look)
	end

	--[[
		One titled group of choices. `count` buttons; `selected(i)` says which is chosen, `pick(i)` chooses one,
		`style(button, i)` (re)draws a button and runs again after every change.
	]]
	local function section(
		order: number,
		name: string,
		count: number,
		width: number,
		selected: (number) -> boolean,
		pick: (number) -> (),
		style: (TextButton, number) -> ()
	)
		local box = Theme.box(options, {
			Name = name,
			LayoutOrder = order,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		})
		Theme.list(box, Enum.FillDirection.Vertical, 4)
		Theme.label(box, name, {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 20),
			FontFace = Theme.font.title,
			TextSize = Theme.size.heading,
			TextColor3 = Theme.color.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local cells = Theme.box(box, {
			Name = "Cells",
			LayoutOrder = 2,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		})
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.fromOffset(width, CELL)
		grid.CellPadding = UDim2.fromOffset(GAP, GAP)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = cells
		Theme.pad(cells, 3) -- room for the thick border of the chosen cell
		for index = 1, count do
			local button = Theme.button(cells, "", { Name = tostring(index), LayoutOrder = index })
			local stroke = Theme.stroke(button)
			button.Activated:Connect(function()
				pick(index)
				refresh()
			end)
			table.insert(refreshers, function()
				mark(stroke, selected(index))
				style(button, index)
			end)
		end
	end

	local function named(names: { string }): (TextButton, number) -> ()
		return function(button, index)
			button.Text = names[index]
		end
	end
	local function swatches(colours: { Color3 }): (TextButton, number) -> ()
		return function(button, index)
			button.BackgroundColor3 = colours[index]
		end
	end

	section(1, "Body", #Options.BODIES, NAMED, function(index)
		return look.Body == Options.BODIES[index]
	end, function(index)
		look.Body = Options.BODIES[index]
	end, named(Options.BODIES))

	section(2, "Skin", #Options.SKIN, CELL, function(index)
		return look.Skin == index
	end, function(index)
		look.Skin = index
	end, swatches(Options.SKIN))

	-- a face tile shows the sticker on the chosen skin; a sticker not uploaded yet shows its number
	section(3, "Face", #Options.FACES.Boy, CELL, function(index)
		return look.Face == index
	end, function(index)
		look.Face = index
	end, function(button, index)
		local skin = Options.SKIN[look.Skin]
		local texture = Options.FACES[look.Body][index]
		local found = button:FindFirstChildOfClass("ImageLabel")
		local image: ImageLabel = found or Instance.new("ImageLabel")
		if found == nil then
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			-- the sticker is the front cell (top-left) of the head's 3 x 2 atlas (tools/looks/custom_layers.py)
			image.ImageRectSize = Vector2.new(340, 340)
			image.Parent = button
		end
		image.Image = texture
		button.BackgroundColor3 = skin
		button.TextColor3 = Theme.onColor(skin)
		button.Text = if texture == "" then tostring(index) else ""
	end)

	local hairNames = {}
	for index, style in Options.HAIR_STYLES do
		hairNames[index] = titleCase(style)
	end
	section(4, "Hair", #hairNames, NAMED, function(index)
		return look.Hair == index
	end, function(index)
		look.Hair = index
	end, named(hairNames))

	section(5, "Hair colour", #Options.HAIR_COLORS, CELL, function(index)
		return look.HairColor == index
	end, function(index)
		look.HairColor = index
	end, swatches(Options.HAIR_COLORS))

	local outfits = table.clone(Options.STARTER_OUTFITS)
	if table.find(outfits, look.Outfit) == nil then
		table.insert(outfits, look.Outfit) -- an earned outfit the player is wearing stays selectable
	end
	local outfitNames = {}
	for index, id in outfits do
		outfitNames[index] = OUTFIT_NAMES[id] or titleCase(id)
	end
	section(6, "Outfit", #outfits, NAMED, function(index)
		return look.Outfit == outfits[index]
	end, function(index)
		look.Outfit = outfits[index]
	end, named(outfitNames))

	-- Footer ----------------------------------------------------------------------------------------------------
	local confirm = Theme.button(footer, "Confirm", {
		Name = "Confirm",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = if closable then UDim2.new(0.62, -GAP / 2, 1, 0) else UDim2.fromScale(1, 1),
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading + 4,
		TextColor3 = Theme.color.gold,
	})
	Theme.stroke(confirm, Theme.color.gold, 2)
	confirm.Activated:Connect(function()
		if not Options.valid(look, owned) then
			return
		end
		close() -- first, so a double tap cannot send twice
		Net.fireServer("Avatar.SaveLook", look)
	end)
	if closable then
		local cancel = Theme.button(footer, "Cancel", {
			Name = "Cancel",
			Size = UDim2.new(0.38, -GAP / 2, 1, 0),
			TextSize = Theme.size.heading,
		})
		Theme.stroke(cancel)
		cancel.Activated:Connect(close)
	end

	-- Layout: preview on the left in a wide window, on top in a tall one (phone held upright). A short window
	-- (phone on its side) drops the title and puts Confirm under the preview, so the options get the full height.
	local function layout()
		local size = content.AbsoluteSize
		local short = size.Y < SHORT
		local head = if short then 0 else HEAD
		title.Visible = not short
		if size.Y > size.X then
			preview.Position = UDim2.fromOffset(0, HEAD)
			preview.Size = UDim2.new(1, 0, 0.38, -HEAD)
			options.Position = UDim2.new(0, 0, 0.38, GAP)
			options.Size = UDim2.new(1, 0, 0.62, -(FOOT + 2 * GAP))
			footer.Position = UDim2.fromScale(0, 1)
			footer.Size = UDim2.new(1, 0, 0, FOOT)
		else
			preview.Position = UDim2.fromOffset(0, head)
			preview.Size = UDim2.new(0.42, -GAP, 1, -head - (if short then FOOT + GAP else 0))
			options.Position = UDim2.new(0.42, 0, 0, head)
			options.Size = UDim2.new(0.58, 0, 1, -head - (if short then 0 else FOOT + GAP))
			footer.Position = UDim2.fromScale(if short then 0 else 0.42, 1)
			footer.Size = if short then UDim2.new(0.42, -GAP, 0, FOOT) else UDim2.new(0.58, 0, 0, FOOT)
		end
	end
	content:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	refresh()
end

function Avatar.start()
	Net.onClient("Avatar.OpenCreator", show)
end

return Avatar
