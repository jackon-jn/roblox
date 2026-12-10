--!strict
-- Inventory screen (the Bag): the three equipped slots, a grid of everything you own with the selected item's details
-- below it, and the forge options (weather, charm, essence) as action chips. Opens with the Bag dock button or the
-- B key. The client only shows the server's snapshot (Inventory.Sync) and sends item ids; the server decides every
-- result (level, combat, forge distance, gold and materials).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Dock = require(script.Dock)
local Forge = require(ReplicatedStorage.Shared.Items.Forge)
local ForgePanel = require(script.ForgePanel)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)
local Weather = require(ReplicatedStorage.Shared.Weather)

local PANEL_MAX = Vector2.new(600, 400)
local LEFT_WIDTH = 176 -- equipment column
local TOUCH = UserInputService.PreferredInput == Enum.PreferredInput.Touch
local CELL = if TOUCH then 58 else 56
local DETAIL_WIDTH = 184 -- phone: the details sit beside the grid, not under it
local DANGER_TEXT = Color3.fromRGB(240, 110, 100) -- quiet red, as the Quest Board Abandon
local DETAIL_HEIGHT = 112
local TARGET = 44 -- every button is at least this tall (44 px: a thumb)
local SLOTS = { "Weapon", "Armor", "Relic" }

type Snapshot = { items: { [string]: number }, equipped: { [string]: string }, upgrades: { [string]: number } }
type SlotCard = { button: TextButton, name: TextLabel, stat: TextLabel }

local Inventory = {}

local snapshot: Snapshot = { items = {}, equipped = { Weapon = "", Armor = "", Relic = "" }, upgrades = {} }
local selected: string? = nil
local panel: Frame
local summary: TextLabel
local grid: ScrollingFrame
local emptyNote: TextLabel
local slotCards: { [string]: SlotCard } = {}
local detailName: TextLabel
local detailInfo: TextLabel
local detailButtons: Frame
local primary: TextButton
local forge: TextButton
local chips: { weather: TextButton, charm: TextButton, essence: TextButton }

local function itemName(itemId: string): string
	local item = Items.byId[itemId]
	return if item then item.name else "-"
end

local STAT_NAMES: { [string]: string } = {
	maxHealth = "Max health",
	staggerResist = "Stagger resist",
}

local function statText(itemId: string): string
	local item = Items.byId[itemId]
	local scale = 1 + Items.upgradeGain * (snapshot.upgrades[itemId] or 0)
	local parts = {}
	for stat, value in item.stats do
		local name = STAT_NAMES[stat] or (stat:sub(1, 1):upper() .. stat:sub(2))
		table.insert(parts, `{name} +{math.floor(value * scale * 1000 + 0.5) / 10}%`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- " +N weather" when reaching `target` also costs any-weather materials (the server takes them, most plentiful first).
local function weatherCost(item: Items.Item, target: number): string
	local n = (item.upgrade.anyWeather or 0) * math.max(0, target - 3)
	return if n > 0 then ` +{n} weather` else ""
end

local function upgradeText(item: Items.Item, level: number): string
	local target = level + 1
	if target > item.maxUpgrade then
		return "Max"
	end
	local chance = math.floor(Forge.chance(target, 0, false, ForgePanel.weather) * 100)
	local costs = { `{item.upgrade.gold * target}g` }
	local ids = {}
	for id in item.upgrade.materials do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		table.insert(costs, `{item.upgrade.materials[id] * target} {itemName(id)}`)
	end
	-- two lines so the cost stays readable in the phone-width button
	return `Forge +{target} ({chance}%)\n{table.concat(costs, " · ")}{weatherCost(item, target)}`
end

-- True when a part tagged Forge is within the server's range of the player (the server checks again).
local function nearForge(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, part in CollectionService:GetTagged("Forge") do
		if part:IsA("PVInstance") and (part:GetPivot().Position - root.Position).Magnitude <= Forge.RANGE then
			return true
		end
	end
	return false
end

-- First thing the player lacks for the next Forge attempt, or nil. Mirrors the server's begin() checks; the server decides.
local function missingForCost(item: Items.Item): string?
	local target = (snapshot.upgrades[item.id] or 0) + 1
	local gold = item.upgrade.gold * target
	if (Players.LocalPlayer:GetAttribute("Gold") or 0) < gold then
		return `Need {gold} gold`
	end
	local ids = {}
	for id in item.upgrade.materials do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local need = item.upgrade.materials[id] * target
		if (snapshot.items[id] or 0) < need then
			return `Need {need} {itemName(id)}`
		end
	end
	local weather = (item.upgrade.anyWeather or 0) * math.max(0, target - 3) + ForgePanel.weather
	local owned = 0
	for _, id in Weather.materials() do
		owned += snapshot.items[id] or 0
	end
	if owned < weather then
		return `Need {weather} weather materials`
	end
	if ForgePanel.charm and (snapshot.items[Forge.CHARM] or 0) < 1 then
		return `Need {itemName(Forge.CHARM)}`
	end
	if ForgePanel.essence and (snapshot.items[ForgePanel.essence] or 0) < 1 then
		return `Need {itemName(ForgePanel.essence)}`
	end
	return nil
end

-- A raised button with a border that turns gold when `on`.
local function mark(button: TextButton, on: boolean)
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if on then Theme.color.gold else Theme.color.stroke
		stroke.Thickness = if on then Theme.line.strong else Theme.line.thin
	end
end

local function refreshChips()
	local essence = if ForgePanel.essence then Items.byId[ForgePanel.essence] else nil
	chips.weather.Text = `Weather\n{ForgePanel.weather}`
	chips.charm.Text = `Charm\n{if ForgePanel.charm then "on" else "off"}`
	chips.essence.Text = `Essence\n{if essence then essence.name else "none"}`
	mark(chips.weather, ForgePanel.weather > 0)
	mark(chips.charm, ForgePanel.charm)
	mark(chips.essence, essence ~= nil)
end

local function refreshDetail()
	local id = selected
	local item = if id then Items.byId[id] else nil
	local count = if id then snapshot.items[id] else nil
	if item == nil or count == nil then
		selected = nil
		detailName.Text = "Select an item"
		detailName.TextColor3 = Theme.color.muted
		detailInfo.Text = "Tap an item or a slot to see what it does."
		detailButtons.Visible = false
		return
	end
	local isGear = item.slot ~= "Material"
	local level = snapshot.upgrades[item.id] or 0
	detailName.TextColor3 = Theme.color.text
	detailName.Text = if isGear then `{item.name}{if level > 0 then " +" .. level else ""}` else `{item.name} x{count}`
	detailButtons.Visible = isGear
	if not isGear then
		detailInfo.Text = "Crafting material, used at the forge."
		return
	end
	detailInfo.Text = `Lv {item.level} {item.slot}: {statText(item.id)}`
	local equipped = snapshot.equipped[item.slot] == item.id
	local tooLow = not equipped and (Players.LocalPlayer:GetAttribute("Level") or 1) < item.level
	primary.Text = if equipped then "Unequip" elseif tooLow then `Needs Lv {item.level}` else "Equip"
	primary.BackgroundTransparency = if tooLow then 0.6 else 0 -- the server still decides; this only says why it would refuse
	-- Equip is the gold primary; Unequip is a quiet red outline
	primary.BackgroundColor3 = if equipped then Theme.color.ink else Theme.color.gold
	primary.TextColor3 = if equipped then DANGER_TEXT else Theme.color.ink
	local line = primary:FindFirstChildOfClass("UIStroke")
	if line then
		line.Color = if equipped then Theme.color.stroke else Theme.color.gold
	end
	forge.Text = upgradeText(item, level)
end

local function refreshSlots()
	for _, slot in SLOTS do
		local card = slotCards[slot]
		local id = snapshot.equipped[slot]
		local has = id ~= nil and id ~= "" and Items.byId[id] ~= nil
		card.name.Text = if has then itemName(id) else "Empty"
		card.name.TextColor3 = if has then Theme.color.text else Theme.color.muted
		card.stat.Text = if has then statText(id) else ""
		mark(card.button, has and selected == id)
	end
end

local function refreshGrid()
	Theme.clear(grid)
	local order = 0
	for _, item in Items.list do
		local count = snapshot.items[item.id]
		if count == nil then
			continue
		end
		order += 1
		local cell = Theme.button(grid, "", { LayoutOrder = order })
		local equipped = item.slot ~= "Material" and snapshot.equipped[item.slot] == item.id
		Theme.stroke(cell, Theme.color.stroke, Theme.line.thin)
		mark(cell, selected == item.id) -- the border is the selection; an equipped item has a gold name
		local name = Theme.label(cell, item.name, {
			Position = UDim2.fromOffset(3, 3),
			Size = UDim2.new(1, -6, 1, -16),
			TextColor3 = if equipped then Theme.color.gold else Theme.color.text,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		Theme.fitText(name, if TOUCH then Theme.type.hud else Theme.type.caption)
		if count > 1 then
			Theme.label(cell, `x{count}`, {
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -4, 1, -2),
				Size = UDim2.fromOffset(CELL - 8, 16),
				TextXAlignment = Enum.TextXAlignment.Right,
				TextColor3 = Theme.color.gold,
				TextSize = if TOUCH then Theme.type.hud else Theme.type.caption,
				FontFace = Theme.font.bold,
			})
		end
		cell.Activated:Connect(function()
			selected = item.id
			Inventory.refresh()
		end)
	end
	emptyNote.Visible = order == 0
end

function Inventory.refresh()
	local player = Players.LocalPlayer
	summary.Text = `Lv {player:GetAttribute("Level") or 1}   {player:GetAttribute("Gold") or 0} gold`
	refreshGrid()
	refreshSlots()
	refreshDetail()
	refreshChips()
end

-- An item card inside a column (slot cards and chips): raised, thin border.
local function card(parent: Instance, props: { [string]: any }): TextButton
	local button = Theme.button(parent, "", props)
	Theme.stroke(button, Theme.color.stroke, Theme.line.thin)
	return button
end

-- A dark inset behind the grid and the details.
local function well(parent: Instance, props: { [string]: any }): Frame
	local frame = Theme.box(parent, props)
	frame.BackgroundColor3 = Theme.color.ink
	frame.BackgroundTransparency = 0.45
	Theme.corner(frame)
	Theme.stroke(frame, Theme.color.stroke, Theme.line.thin)
	return frame
end

local function buildSlots(left: Frame)
	for index, slot in SLOTS do
		local button = card(left, {
			Position = UDim2.fromOffset(0, (index - 1) * 46), -- 3 cards + the chip row fit a 188 px body on the smallest phone
			Size = UDim2.new(1, 0, 0, 42),
		})
		Theme.label(button, string.upper(slot), {
			Position = UDim2.fromOffset(6, 2),
			Size = UDim2.new(1, -12, 0, if TOUCH then 14 else 11),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.color.muted,
			TextSize = if TOUCH then Theme.type.hud else Theme.type.caption - 1,
		})
		local name = Theme.label(button, "", {
			Position = UDim2.fromOffset(6, if TOUCH then 17 else 12),
			Size = UDim2.new(1, -12, 0, if TOUCH then 22 else 16),
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Theme.font.bold,
		})
		Theme.fitText(name, Theme.type.hud)
		-- the phone card has no room for the stats line: tap the card to read them in the details
		local stat = Theme.label(button, "", {
			Position = UDim2.fromOffset(6, 28),
			Size = UDim2.new(1, -12, 0, 13),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.color.muted,
			Visible = not TOUCH,
		})
		Theme.fitText(stat, Theme.type.caption)
		button.Activated:Connect(function()
			local id = snapshot.equipped[slot]
			if id ~= "" and Items.byId[id] then
				selected = id
				Inventory.refresh()
			end
		end)
		slotCards[slot] = { button = button, name = name, stat = stat }
	end
end

local function buildChips(left: Frame)
	-- what the next forge attempt uses; the server checks that the player owns them
	local row = Theme.box(left, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, TARGET),
	})
	local function chip(index: number): TextButton
		local button = card(row, {
			Position = UDim2.new((index - 1) / 3, if index == 1 then 0 else 2, 0, 0),
			Size = UDim2.new(1 / 3, if index == 3 then -2 else -4, 1, 0),
		})
		Theme.fitText(button, if TOUCH then Theme.type.hud else Theme.type.caption)
		return button
	end
	chips = { weather = chip(1), charm = chip(2), essence = chip(3) }
	chips.weather.Activated:Connect(function()
		ForgePanel.weather = (ForgePanel.weather + 1) % (Weather.FORGE_MAX + 1)
		Inventory.refresh()
	end)
	chips.charm.Activated:Connect(function()
		ForgePanel.charm = not ForgePanel.charm
		Inventory.refresh()
	end)
	chips.essence.Activated:Connect(function()
		ForgePanel.cycleEssence()
		Inventory.refresh()
	end)
end

local function buildRight(right: Frame)
	local gridWell = well(right, {
		Size = if TOUCH then UDim2.new(1, -(DETAIL_WIDTH + 6), 1, 0) else UDim2.new(1, 0, 1, -(DETAIL_HEIGHT + 6)),
	})
	Theme.pad(gridWell, 6)
	grid = Theme.scroll(gridWell, { Size = UDim2.fromScale(1, 1) })
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CELL, CELL)
	layout.CellPadding = UDim2.fromOffset(6, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	emptyNote =
		Theme.label(gridWell, "Nothing here yet. Defeat enemies and finish quests to find gear and materials.", {
			Size = UDim2.fromScale(1, 1),
			TextColor3 = Theme.color.muted,
			Visible = false,
		})

	local detail = well(right, {
		AnchorPoint = if TOUCH then Vector2.new(1, 0) else Vector2.new(0, 1),
		Position = if TOUCH then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 1),
		Size = if TOUCH then UDim2.new(0, DETAIL_WIDTH, 1, 0) else UDim2.new(1, 0, 0, DETAIL_HEIGHT),
	})
	Theme.pad(detail, 8)
	detailName = Theme.label(detail, "", {
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.font.bold,
		TextSize = Theme.type.body,
	})
	-- phone: the text wraps (at 14 px) above two stacked full-width buttons
	local stackHeight = TARGET * 2 + 6
	detailInfo = Theme.label(detail, "", {
		Position = UDim2.fromOffset(0, 24),
		Size = if TOUCH then UDim2.new(1, 0, 1, -(24 + stackHeight + 4)) else UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Theme.color.muted,
	})
	if TOUCH then
		detailInfo.TextWrapped = true
		detailInfo.TextSize = Theme.type.hud
	else
		detailInfo.Position = UDim2.fromOffset(0, 22)
		Theme.fitText(detailInfo, Theme.type.caption)
	end
	detailButtons = Theme.box(detail, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, if TOUCH then stackHeight else TARGET),
	})
	primary = Theme.button(detailButtons, "Equip", {
		Size = if TOUCH then UDim2.new(1, 0, 0, TARGET) else UDim2.new(0.4, -3, 1, 0),
		BackgroundColor3 = Theme.color.gold,
		TextColor3 = Theme.color.ink,
	})
	Theme.stroke(primary, Theme.color.gold, Theme.line.thin)
	forge = Theme.button(detailButtons, "", {
		AnchorPoint = if TOUCH then Vector2.new(0, 1) else Vector2.new(1, 0),
		Position = if TOUCH then UDim2.fromScale(0, 1) else UDim2.fromScale(1, 0),
		Size = if TOUCH then UDim2.new(1, 0, 0, TARGET) else UDim2.new(0.6, -3, 1, 0),
	})
	Theme.stroke(forge, Theme.color.stroke, Theme.line.thin)
	Theme.fitText(forge, if TOUCH then Theme.type.hud else Theme.type.caption + 1)
	primary.Activated:Connect(function()
		local item = if selected then Items.byId[selected] else nil
		if item == nil then
			return
		end
		if snapshot.equipped[item.slot] == item.id then
			Net.fireServer("Inventory.Unequip", item.slot)
		else
			Net.fireServer("Inventory.Equip", item.id)
		end
	end)
	forge.Activated:Connect(function()
		local item = if selected then Items.byId[selected] else nil
		if item == nil or item.slot == "Material" then
			return
		end
		if not nearForge() then
			detailInfo.Text = "Stand at a forge to forge"
			return
		end
		local missing = missingForCost(item)
		if missing then
			detailInfo.Text = missing
			return
		end
		panel.Visible = false
		Net.fireServer("Forge.Begin", item.id, ForgePanel.essence, ForgePanel.charm, ForgePanel.weather)
	end)
end

local function build()
	local gui = Theme.screen("Inventory", 20)
	panel = Theme.panel(gui, {
		Size = UDim2.fromScale(0.94, 0.92),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = PANEL_MAX
	limit.Parent = panel
	Theme.pad(panel, 10)

	local close = Theme.button(panel, "X", {
		Size = UDim2.fromOffset(TARGET, TARGET),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
	})
	Theme.label(panel, "Bag", {
		Size = UDim2.fromOffset(90, TARGET),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.font.title,
		TextSize = Theme.type.title - 4,
	})
	summary = Theme.label(panel, "", {
		Position = UDim2.fromOffset(90, 0),
		Size = UDim2.new(1, -90 - TARGET - 6, 0, TARGET),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.color.gold,
		FontFace = Theme.font.bold,
	})
	Theme.fitText(summary, Theme.type.body)

	local body =
		Theme.box(panel, { Position = UDim2.fromOffset(0, TARGET + 6), Size = UDim2.new(1, 0, 1, -(TARGET + 6)) })
	local left = Theme.box(body, { Size = UDim2.new(0, LEFT_WIDTH, 1, 0) })
	buildSlots(left)
	buildChips(left)
	local right = Theme.box(body, {
		Position = UDim2.fromOffset(LEFT_WIDTH + 8, 0),
		Size = UDim2.new(1, -(LEFT_WIDTH + 8), 1, 0),
	})
	buildRight(right)

	local function toggle()
		panel.Visible = not panel.Visible
		if panel.Visible then
			Inventory.refresh()
		end
	end
	Dock.add("Bag", 1, toggle)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.B then
			toggle()
		end
	end)
end

function Inventory.start()
	build()
	ForgePanel.start()
	Net.onClient("Inventory.Sync", function(data: Snapshot)
		snapshot = data
		if panel.Visible then
			Inventory.refresh()
		end
	end)
	for _, name in { "Level", "Gold" } do
		Players.LocalPlayer:GetAttributeChangedSignal(name):Connect(function()
			if panel.Visible then
				Inventory.refresh()
			end
		end)
	end
	Net.fireServer("Inventory.Request") -- the join snapshot may have been sent before this listener existed
end

return Inventory
