--!strict
-- Inventory screen: owned items, the three equipped slots, and Equip / Unequip / Upgrade buttons. Opens with the Bag
-- button or the B key. The client only shows the server's snapshot (Inventory.Sync) and sends item ids; the server
-- decides every result (level, combat, forge distance, gold and materials).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Forge = require(ReplicatedStorage.Shared.Items.Forge)
local ForgePanel = require(script.ForgePanel)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)
local Weather = require(ReplicatedStorage.Shared.Weather)

local PANEL_MAX = Vector2.new(480, 420)

type Snapshot = { items: { [string]: number }, equipped: { [string]: string }, upgrades: { [string]: number } }

local Inventory = {}

local snapshot: Snapshot = { items = {}, equipped = { Weapon = "", Armor = "", Relic = "" }, upgrades = {} }
local panel: Frame
local summary: TextLabel
local list: ScrollingFrame

local function itemName(itemId: string): string
	local item = Items.byId[itemId]
	return if item then item.name else "-"
end

local function statText(itemId: string): string
	local item = Items.byId[itemId]
	local scale = 1 + Items.upgradeGain * (snapshot.upgrades[itemId] or 0)
	local parts = {}
	for stat, value in item.stats do
		table.insert(parts, `{stat} +{math.floor(value * scale * 1000 + 0.5) / 10}%`)
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- " +N weather" when reaching `target` also costs any-weather materials (the server takes them, most plentiful first).
local function weatherCost(item: Items.Item, target: number): string
	local n = (item.upgrade.anyWeather or 0) * math.max(0, target - 3)
	return if n > 0 then ` +{n} weather` else ""
end

local function refresh()
	local player = Players.LocalPlayer
	summary.Text = `Level {player:GetAttribute("Level") or 1}   Gold {player:GetAttribute("Gold") or 0}\n`
		.. `Weapon: {itemName(snapshot.equipped.Weapon)}   Armor: {itemName(snapshot.equipped.Armor)}   Relic: {itemName(
			snapshot.equipped.Relic
		)}`

	Theme.clear(list)
	local order = 0
	for _, item in Items.list do
		local count = snapshot.items[item.id]
		if count == nil then
			continue
		end
		order += 1
		local isGear = item.slot ~= "Material"
		local row =
			Theme.box(list, { Size = UDim2.new(1, -8, 0, Theme.size.row * 2 + Theme.size.gap), LayoutOrder = order })
		local level = snapshot.upgrades[item.id] or 0
		local title = if isGear
			then `{item.name}{if level > 0 then " +" .. level else ""}  (Lv {item.level} {item.slot})`
			else `{item.name} x{count}`
		Theme.label(row, title, {
			Size = UDim2.new(1, 0, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Theme.font.bold,
		})
		if not isGear then
			continue
		end
		Theme.label(row, statText(item.id), {
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.fromOffset(0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = Theme.color.muted,
			TextSize = Theme.size.small,
		})
		local buttons = Theme.box(
			row,
			{ Size = UDim2.new(1, 0, 0, Theme.size.row), Position = UDim2.new(0, 0, 1, -Theme.size.row) }
		)
		Theme.list(buttons, Enum.FillDirection.Horizontal)
		local equipped = snapshot.equipped[item.slot] == item.id
		local equip =
			Theme.button(buttons, if equipped then "Unequip" else "Equip", { Size = UDim2.new(0.5, -3, 1, 0) })
		equip.Activated:Connect(function()
			if equipped then
				Net.fireServer("Inventory.Unequip", item.slot)
			else
				Net.fireServer("Inventory.Equip", item.id)
			end
		end)
		local target = level + 1
		local label = if target > item.maxUpgrade
			then "Max"
			else `Forge +{target} ({math.floor(Forge.chance(target, 0, false, ForgePanel.weather) * 100)}%, {item.upgrade.gold * target}g{weatherCost(
				item,
				target
			)})`
		local upgrade = Theme.button(buttons, label, { Size = UDim2.new(0.5, -3, 1, 0) })
		upgrade.Activated:Connect(function()
			panel.Visible = false
			Net.fireServer("Forge.Begin", item.id, ForgePanel.essence, ForgePanel.charm, ForgePanel.weather)
		end)
	end
end

local function build()
	local gui = Theme.screen("Inventory", 20)
	local open = Theme.button(gui, "Bag", {
		Size = UDim2.fromOffset(64, Theme.size.row),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 96), -- below the Roblox top bar and menu buttons
	})
	panel = Theme.panel(gui, {
		Size = UDim2.fromScale(0.92, 0.8),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = PANEL_MAX
	limit.Parent = panel
	Theme.pad(panel, 10)

	local close = Theme.button(panel, "X", {
		Size = UDim2.fromOffset(Theme.size.row, Theme.size.row),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
	})
	Theme.label(panel, "Bag", {
		Size = UDim2.new(1, -Theme.size.row - 6, 0, Theme.size.row),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading,
	})
	summary = Theme.label(panel, "", {
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, Theme.size.row + 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.color.gold,
		TextSize = Theme.size.small,
	})
	-- what the next forge attempt uses; the server checks that the player owns them
	local options =
		Theme.box(panel, { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, Theme.size.row + 46) })
	Theme.list(options, Enum.FillDirection.Horizontal)
	local weather = Theme.button(options, `Weather: {ForgePanel.weather}`, { Size = UDim2.new(1 / 3, -4, 1, 0) })
	weather.Activated:Connect(function()
		ForgePanel.weather = (ForgePanel.weather + 1) % (Weather.FORGE_MAX + 1)
		weather.Text = `Weather: {ForgePanel.weather}`
		refresh()
	end)
	local charm = Theme.button(options, "Charm: off", { Size = UDim2.new(1 / 3, -4, 1, 0) })
	charm.Activated:Connect(function()
		ForgePanel.charm = not ForgePanel.charm
		charm.Text = if ForgePanel.charm then "Charm: on" else "Charm: off"
	end)
	local essence = Theme.button(options, "Essence: none", { Size = UDim2.new(1 / 3, -4, 1, 0) })
	essence.Activated:Connect(function()
		ForgePanel.cycleEssence()
		local item = if ForgePanel.essence then Items.byId[ForgePanel.essence] else nil
		essence.Text = `Essence: {if item then item.name else "none"}`
	end)
	list = Theme.scroll(
		panel,
		{ Size = UDim2.new(1, 0, 1, -(Theme.size.row + 82)), Position = UDim2.fromOffset(0, Theme.size.row + 82) }
	)
	Theme.list(list, Enum.FillDirection.Vertical, 8)

	local function toggle()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refresh()
		end
	end
	open.Activated:Connect(toggle)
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
			refresh()
		end
	end)
	for _, name in { "Level", "Gold" } do
		Players.LocalPlayer:GetAttributeChangedSignal(name):Connect(function()
			if panel.Visible then
				refresh()
			end
		end)
	end
	Net.fireServer("Inventory.Request") -- the join snapshot may have been sent before this listener existed
end

return Inventory
