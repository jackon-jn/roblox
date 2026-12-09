--!strict
-- NPC merchant, server half: a ProximityPrompt on every part tagged "Merchant" opens the shop (Shop.Open); the
-- client sends Shop.Sell and Shop.Buy with an item id and a count. Every request re-checks distance, life, dungeon,
-- gold, the count owned and the room in the bag, then does the whole trade in one step with no yield.
-- shortcut: the sale pays through Progression.addGold, so the live Rewards.goldMult applies to sales; keep it at 1 or below 4.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Shop = require(ReplicatedStorage.Shared.World.Shop)
local Dungeon = require(script.Parent.Dungeon)
local Inventory = require(script.Parent.Inventory)
local PlayerData = require(script.Parent.PlayerData)
local Progression = require(script.Parent.Progression)

local MAX_ID_LENGTH = 40
local TAG = "Merchant"

local Module = {}

local function nearMerchant(player: Player): boolean
	local root = if player.Character then player.Character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, part in CollectionService:GetTagged(TAG) do
		if part:IsA("PVInstance") and (part:GetPivot().Position - root.Position).Magnitude <= Shop.RANGE then
			return true
		end
	end
	return false
end

local function alive(player: Player): boolean
	local humanoid = if player.Character then player.Character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

local function gold(player: Player): number
	local value = player:GetAttribute("Gold")
	return if type(value) == "number" then value else 0
end

local function reply(player: Player, action: string, ok: boolean, reason: string?)
	Net.fire("Shop.Result", player, { action = action, ok = ok, reason = reason, gold = gold(player) })
end

-- The common checks; returns the reason a request is refused, or nil.
local function refusal(player: Player): string?
	if not alive(player) then
		return "You can't trade right now."
	elseif Dungeon.inRun(player) then
		return "Not in a dungeon."
	elseif not nearMerchant(player) then
		return "Too far from the merchant."
	end
	return nil
end

local function onSell(player: Player, itemId: string, count: number)
	local reason = refusal(player)
	local price = Shop.sell[itemId]
	local saved: any = PlayerData.get(player)
	if reason == nil and (price == nil or saved == nil) then
		reason = "The merchant doesn't buy that."
	end
	if reason then
		return reply(player, "sell", false, reason)
	end
	local inv = saved.Inventory
	local sellable =
		Shop.sellable(inv.Items[itemId] or 0, inv.Upgrades[itemId] or 0, Inventory.isEquipped(player, itemId))
	if count > sellable then
		return reply(player, "sell", false, "You don't have that many to sell.")
	end
	if gold(player) + price * count > Shop.GOLD_CAP then
		return reply(player, "sell", false, "Your gold is full.")
	end
	if not Inventory.remove(player, itemId, count) then
		return reply(player, "sell", false, "Trade failed.")
	end
	Progression.addGold(player, price * count, "Shop.Sell")
	reply(player, "sell", true, nil)
end

local function onBuy(player: Player, itemId: string, count: number)
	local reason = refusal(player)
	local price = Shop.buy[itemId]
	if reason == nil and price == nil then
		reason = "The merchant doesn't sell that."
	end
	if reason then
		return reply(player, "buy", false, reason)
	end
	if count > Shop.room(itemId, Inventory.count(player, itemId)) then
		return reply(player, "buy", false, "Your bag has no room for that.")
	end
	if not Progression.spendGold(player, price * count, "Shop.Buy") then
		return reply(player, "buy", false, "Not enough gold.")
	end
	Inventory.add(player, itemId, count)
	reply(player, "buy", true, nil)
end

local function validRequest(_player: Player, itemId: any, count: any): boolean
	return type(itemId) == "string"
		and #itemId <= MAX_ID_LENGTH
		and type(count) == "number"
		and count % 1 == 0
		and count >= 1
		and count <= Shop.MAX_COUNT
end

local function addPrompt(part: Instance)
	if not part:IsA("BasePart") or part:FindFirstChild("TradePrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TradePrompt"
	prompt.ActionText = "Trade"
	prompt.ObjectText = "Merchant"
	prompt.MaxActivationDistance = Shop.RANGE - 4
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player: Player)
		if refusal(player) == nil then
			Net.fire("Shop.Open", player, {})
		end
	end)
	prompt.Parent = part
end

function Module.start()
	Net.declare("Shop.Open")
	Net.declare("Shop.Result")
	Net.on("Shop.Sell", { check = validRequest, perSecond = 5 }, onSell)
	Net.on("Shop.Buy", { check = validRequest, perSecond = 5 }, onBuy)
	for _, part in CollectionService:GetTagged(TAG) do
		addPrompt(part)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(addPrompt)
end

return Module
