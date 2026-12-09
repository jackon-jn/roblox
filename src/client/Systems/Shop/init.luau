--!strict
-- Merchant, client half: Shop.Open (from the server's Trade prompt) shows a small screen with what the merchant
-- buys and sells. The buttons only ask (Shop.Sell, Shop.Buy one at a time); the server decides and answers Shop.Result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Items = require(ReplicatedStorage.Shared.Items.Items)
local Shop = require(ReplicatedStorage.Shared.World.Shop)
local Theme = require(script.Parent.Parent.Theme)

local ShopClient = {}

local ROW_HEIGHT = 52
local CLOSE_RANGE = Shop.RANGE + 6

local function sortedIds(prices: { [string]: number }): { string }
	local ids = {}
	for id in prices do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

function ShopClient.start()
	local gui = Theme.screen("Shop", 4)
	local window = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.8),
		Visible = false,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(440, 460)
	limit.Parent = window
	Theme.pad(window, 10)
	Theme.label(window, "Merchant", {
		Size = UDim2.new(1, -52, 0, 44),
		FontFace = Theme.font.title,
		TextSize = Theme.size.heading + 4,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local close = Theme.button(window, "X", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(44, 44),
	})
	local status = Theme.label(window, "", {
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = Theme.size.small,
		TextColor3 = Theme.color.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local list = Theme.scroll(window, { Position = UDim2.fromOffset(0, 68), Size = UDim2.new(1, 0, 1, -68) })
	Theme.list(list, Enum.FillDirection.Vertical)

	local order = 0
	local function row(text: string, button: string, remote: string, itemId: string): Frame
		order += 1
		local card = Theme.panel(list, { Size = UDim2.new(1, -8, 0, ROW_HEIGHT), LayoutOrder = order })
		Theme.pad(card, 6)
		Theme.label(card, text, {
			Size = UDim2.new(1, -92, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local press = Theme.button(card, button, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(84, 44),
		})
		press.Activated:Connect(function()
			Net.fireServer(remote, itemId, 1)
		end)
		return card
	end
	local function heading(text: string)
		order += 1
		Theme.label(list, text, {
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = order,
			FontFace = Theme.font.bold,
			TextColor3 = Theme.color.gold,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
	end
	heading("Buy")
	for _, id in sortedIds(Shop.buy) do
		local item = Items.byId[id]
		row(`{item.name}: {Shop.buy[id]} gold`, "Buy", "Shop.Buy", id)
	end
	heading("Sell")
	local sellRows: { [string]: Frame } = {}
	for _, id in sortedIds(Shop.sell) do
		local item = Items.byId[id]
		sellRows[id] = row(`{item.name}: {Shop.sell[id]} gold`, "Sell", "Shop.Sell", id)
		sellRows[id].Visible = false
	end
	-- Only what the player can sell (the server's own rule) is listed; the snapshot is the server's Inventory.Sync.
	Net.onClient("Inventory.Sync", function(snapshot: any)
		local equipped = {}
		for _, id in snapshot.equipped do
			equipped[id] = true
		end
		for id, card in sellRows do
			card.Visible = Shop.sellable(snapshot.items[id] or 0, snapshot.upgrades[id] or 0, equipped[id] == true) > 0
		end
	end)

	close.Activated:Connect(function()
		window.Visible = false
	end)
	Net.onClient("Shop.Open", function()
		window.Visible = true
		status.Text = ""
		Net.fireServer("Inventory.Request") -- the join snapshot may have come before this listener; Sync fills the Sell rows
	end)
	Net.onClient("Shop.Result", function(result: any)
		if type(result) == "table" then
			status.Text = if result.ok then `Done. {result.gold} gold.` else tostring(result.reason or "Refused.")
		end
	end)
	Net.onClient("Dungeon.State", function(state: any)
		if type(state) == "table" then
			window.Visible = false
		end
	end)
	task.spawn(function()
		local CollectionService = game:GetService("CollectionService")
		while true do
			task.wait(0.5)
			local character = Players.LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if window.Visible and root and root:IsA("BasePart") then
				local near = false
				for _, part in CollectionService:GetTagged("Merchant") do
					if
						part:IsA("PVInstance")
						and (part:GetPivot().Position - root.Position).Magnitude <= CLOSE_RANGE
					then
						near = true
						break
					end
				end
				if not near then
					window.Visible = false
				end
			end
		end
	end)
end

return ShopClient
