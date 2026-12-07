--!strict
-- Visual effects: draws Combat.Fx and Combat.Popup, and status chips + stagger bars above characters and enemies.
-- Everything here is local decoration from pooled parts; nothing affects gameplay.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage.Shared.Net)
local Statuses = require(ReplicatedStorage.Shared.Abilities.Statuses)
local Theme = require(script.Parent.Parent.Theme)

local Fx = {}

local MAX_LIVE_PARTS = 120
local ENEMY_TAG = "Enemy"

type Bolt = { part: BasePart, origin: Vector3, direction: Vector3, speed: number, range: number, travelled: number }
type Tracked = {
	gui: BillboardGui,
	chips: Frame,
	stagger: Frame,
	staggerFill: Frame,
	connections: { RBXScriptConnection },
}

local folder: Folder? = nil
local free: { [string]: { BasePart } } = {} -- pooled parts by kind
local live: { [BasePart]: boolean } = {} -- parts handed out by acquire and not yet released
local liveParts = 0
local bolts: { [any]: Bolt } = {}
local tracked: { [Model]: Tracked } = {}

-- Pool ----------------------------------------------------------------------------------------------------------

local function getFolder(): Folder
	local current = folder
	if current and current.Parent == workspace.CurrentCamera then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "Fx"
	created.Parent = workspace.CurrentCamera
	folder = created
	return created
end

local function newPart(kind: string): BasePart
	local part = Instance.new("Part")
	part.Name = kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	if kind == "Ball" then
		part.Shape = Enum.PartType.Ball
	elseif kind == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
	elseif kind == "Ring" then
		-- a ring drawn by a UIStroke on the top face: one part, no mesh asset
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Top
		surface.CanvasSize = Vector2.new(200, 200)
		surface.LightInfluence = 0
		local circle = Theme.box(surface, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.88, 0.88),
		})
		Theme.corner(circle, 100)
		Theme.stroke(circle, nil, 10)
		surface.Parent = part
	elseif kind == "Popup" then
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromOffset(180, 32)
		billboard.AlwaysOnTop = true
		billboard.LightInfluence = 0
		billboard.MaxDistance = 150
		Theme.label(billboard, "", {
			Size = UDim2.fromScale(1, 1),
			FontFace = Theme.font.bold,
			TextSize = 20,
			TextStrokeColor3 = Theme.color.ink,
		})
		billboard.Parent = part
	end
	return part
end

-- Returns nil when the cap is reached: the effect is skipped, the game goes on.
local function acquire(kind: string, color: Color3, transparency: number): BasePart?
	if liveParts >= MAX_LIVE_PARTS then
		return nil
	end
	liveParts += 1
	local pool = free[kind]
	local part = (pool and table.remove(pool)) or newPart(kind)
	live[part] = true
	part.Color = color
	part.Transparency = transparency
	return part
end

local function release(part: BasePart)
	if not live[part] then
		return -- already released
	end
	live[part] = nil
	liveParts -= 1
	if part.Parent == nil then
		return -- its folder went away with the old camera, so the part is destroyed: count it back, do not pool it
	end
	part.Parent = nil
	free[part.Name] = free[part.Name] or {}
	table.insert(free[part.Name], part)
end

local function tween(instance: Instance, seconds: number, goals: { [string]: any })
	TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals):Play()
end

-- Shows the part, tweens it to `goals` and returns it to the pool afterwards.
local function play(part: BasePart, seconds: number, goals: { [string]: any })
	part.Parent = getFolder()
	tween(part, seconds, goals)
	task.delay(seconds, release, part)
end

-- Combat.Fx -----------------------------------------------------------------------------------------------------

local function flatDisc(position: Vector3, radius: number): (CFrame, Vector3)
	-- a Cylinder's axis is X, so it is turned to lie flat
	return CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(0.1, radius * 2, radius * 2)
end

local function endBolt(id: any)
	local bolt = bolts[id]
	if bolt then
		bolts[id] = nil
		release(bolt.part)
	end
end

local handlers: { [string]: (fx: any, color: Color3) -> () } = {}

function handlers.Bolt(fx, color)
	endBolt(fx.id)
	local part = if fx.direction.Magnitude > 0 then acquire("Ball", color, 0) else nil
	if part then
		part.Size = Vector3.one * (fx.size or 1)
		part.Position = fx.origin
		part.Parent = getFolder()
		bolts[fx.id] = {
			part = part,
			origin = fx.origin,
			direction = fx.direction.Unit,
			speed = fx.speed,
			range = fx.range,
			travelled = 0,
		}
	end
end

function handlers.BoltEnd(fx)
	endBolt(fx.id)
end

function handlers.Slash(fx, color)
	local part = if fx.direction.Magnitude > 0 then acquire("Block", color, 0.1) else nil
	if part then
		-- a thin bright edge that sweeps forward through the hit area
		local direction = fx.direction.Unit
		part.Size = Vector3.new(fx.range * 1.2, 0.15, 0.5)
		part.CFrame = CFrame.lookAt(fx.origin + direction * fx.range * 0.4, fx.origin + direction * fx.range)
		play(part, 0.15, { CFrame = part.CFrame + direction * fx.range * 0.6, Transparency = 1 })
	end
end

function handlers.Telegraph(fx, color)
	local part = acquire("Cylinder", color, 0.85)
	if part then
		part.CFrame, part.Size = flatDisc(fx.position, fx.radius)
		play(part, fx.duration, { Transparency = 0.4 })
	end
end

function handlers.Blast(fx, color)
	local part = acquire("Ball", color, 0.25)
	if part then
		part.Size = Vector3.one * fx.radius * 0.4
		part.Position = fx.position
		play(part, 0.3, { Size = Vector3.one * fx.radius * 2, Transparency = 1 })
	end
end

function handlers.Beam(fx, color)
	local length = (fx.to - fx.from).Magnitude
	local part = if length > 0 then acquire("Block", color, 0) else nil
	if part then
		part.Size = Vector3.new(0.35, 0.35, length)
		part.CFrame = CFrame.lookAt((fx.from + fx.to) / 2, fx.to)
		play(part, 0.2, { Transparency = 1 })
	end
end

function handlers.Ring(fx, color)
	local part = acquire("Ring", color, 1)
	if part then
		local stroke = part:FindFirstChildWhichIsA("UIStroke", true) :: UIStroke
		stroke.Color = color
		stroke.Transparency = 0
		part.Size = Vector3.new(fx.radius * 0.4, 0.05, fx.radius * 0.4)
		part.Position = fx.position + Vector3.new(0, 0.15, 0)
		tween(stroke, 0.4, { Transparency = 1 })
		play(part, 0.4, { Size = Vector3.new(fx.radius * 2, 0.05, fx.radius * 2) })
	end
end

local function onFx(fx: any)
	local handler = if type(fx) == "table" then handlers[fx.kind] else nil
	if handler then
		handler(fx, if typeof(fx.color) == "Color3" then fx.color else Theme.color.text)
	end
end

local function stepBolts(dt: number)
	for id, bolt in bolts do
		bolt.travelled += bolt.speed * dt
		if bolt.travelled >= bolt.range then
			endBolt(id)
		else
			bolt.part.Position = bolt.origin + bolt.direction * bolt.travelled
		end
	end
end

-- Combat.Popup --------------------------------------------------------------------------------------------------

local function onPopup(position: any, text: any, color: any)
	if typeof(position) ~= "Vector3" or type(text) ~= "string" then
		return
	end
	local part = acquire("Popup", Theme.color.text, 1)
	if part then
		local label = part:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel
		label.Text = text
		label.TextColor3 = if typeof(color) == "Color3" then color else Theme.color.text
		label.TextTransparency = 0
		label.TextStrokeTransparency = 0.3
		part.Size = Vector3.one * 0.2
		-- a small sideways offset keeps numbers that land together readable
		part.Position = position + Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1)
		tween(label, 1, { TextTransparency = 1, TextStrokeTransparency = 1 })
		play(part, 1, { Position = part.Position + Vector3.new(0, 3.5, 0) })
	end
end

-- Status chips and stagger bars ---------------------------------------------------------------------------------

local function anchorOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function refresh(model: Model, entry: Tracked)
	entry.gui.Adornee = anchorOf(model) :: any -- nil until a part exists

	local statuses = model:GetAttribute("Statuses")
	local stagger = model:GetAttribute("Stagger")
	local staggerValue = if type(stagger) == "number" then stagger else 0

	Theme.clear(entry.chips)
	local count = 0
	for _, id in string.split(if type(statuses) == "string" then statuses else "", ",") do
		if id == "" then
			continue
		end
		count += 1
		-- affinity marks arrive as "~Name": muted gold, without the "~"
		local isMark = string.sub(id, 1, 1) == "~"
		local status = Statuses.byId[id]
		local color = if isMark then Theme.color.mutedGold elseif status then status.color else Theme.color.muted
		local chip = Theme.label(entry.chips, if isMark then string.sub(id, 2) else id, {
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
			TextColor3 = Theme.onColor(color),
			TextSize = 13,
			FontFace = Theme.font.bold,
			TextWrapped = false,
			LayoutOrder = count,
		})
		Theme.corner(chip, 3)
		Theme.pad(chip, 3)
	end

	entry.stagger.Visible = staggerValue > 0
	entry.staggerFill.Size = UDim2.fromScale(math.clamp(staggerValue / Statuses.STAGGER_THRESHOLD, 0, 1), 1)
	entry.gui.Enabled = count > 0 or staggerValue > 0
end

local function untrack(model: Model)
	local entry = tracked[model]
	if entry then
		tracked[model] = nil
		for _, connection in entry.connections do
			connection:Disconnect()
		end
		entry.gui:Destroy()
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or tracked[model] then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "StatusChips"
	gui.Size = UDim2.fromOffset(220, 52)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Enabled = false

	local column = Theme.list(gui, Enum.FillDirection.Vertical, 3)
	column.HorizontalAlignment = Enum.HorizontalAlignment.Center
	column.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local chips = Theme.box(gui, { Name = "Chips", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
	local row = Theme.list(chips, Enum.FillDirection.Horizontal, 3)
	row.HorizontalAlignment = Enum.HorizontalAlignment.Center
	row.Wraps = true
	local stagger, staggerFill = Theme.bar(gui, Theme.color.stagger, {
		Name = "Stagger",
		Size = UDim2.fromOffset(80, 6),
		LayoutOrder = 2,
		Visible = false,
	})
	gui.Parent = getFolder()

	local entry: Tracked = { gui = gui, chips = chips, stagger = stagger, staggerFill = staggerFill, connections = {} }
	tracked[model] = entry
	local function update()
		refresh(model, entry)
	end
	entry.connections = {
		model:GetAttributeChangedSignal("Statuses"):Connect(update),
		model:GetAttributeChangedSignal("Stagger"):Connect(update),
		model.ChildAdded:Connect(update), -- the head can arrive after the model
		model.AncestryChanged:Connect(function()
			if not model:IsDescendantOf(workspace) then
				untrack(model)
			end
		end),
	}
	update()
end

local function watchPlayer(player: Player)
	-- these connections end by themselves when the Player is destroyed on leave
	player.CharacterAdded:Connect(track)
	player.CharacterRemoving:Connect(untrack)
	if player.Character then
		track(player.Character)
	end
end

function Fx.start()
	RunService.Heartbeat:Connect(stepBolts)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(function(instance)
		if instance:IsA("Model") then
			untrack(instance)
		end
	end)
	for _, enemy in CollectionService:GetTagged(ENEMY_TAG) do
		track(enemy)
	end

	Net.onClient("Combat.Popup", onPopup)
	Net.onClient("Combat.Fx", onFx)
end

return Fx
