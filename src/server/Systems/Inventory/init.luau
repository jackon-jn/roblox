--!strict
-- Items, equip and upgrade at a Forge, and item drops for kills. The server owns every number: the client sends item
-- ids and intent only. Saved under PlayerData.Inventory (written only here). See docs/MVP-SPEC.md, "Progression, items".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items.Items)
local Loot = require(ReplicatedStorage.Shared.Items.Loot)
local Net = require(ReplicatedStorage.Shared.Net)
local Roll = require(ReplicatedStorage.Shared.Items.Roll)

local Combat = require(script.Parent.Combat)
local Enemies = require(script.Parent.Enemies)
local PlayerData = require(script.Parent.PlayerData)

local FORGE_RANGE = 12
local SLOTS = { Weapon = true, Armor = true, Relic = true }

type Saved = { Items: { [string]: number }, Equipped: { [string]: string }, Upgrades: { [string]: number } }

-- stub: until the progression PRs merge (Progression.level, Progression.spendGold). Reads and writes the `Level` and
-- `Gold` player attributes the contract promises, so the upgrade path can be tested.
local Progression = {
	level = function(player: Player): number
		return (player:GetAttribute("Level") :: number?) or 1
	end,
	spendGold = function(player: Player, amount: number, _reason: string): boolean
		local gold = (player:GetAttribute("Gold") :: number?) or 0
		if amount < 0 or gold < amount then
			return false
		end
		player:SetAttribute("Gold", gold - amount)
		return true
	end,
}

local Inventory = {}

local equipCallbacks: { (Player) -> () } = {}

-- The player's saved table, or nil until their data has loaded. Adds the key if the template has not got it yet.
local function saved(player: Player): Saved?
	local data: any = PlayerData.get(player)
	if data == nil then
		return nil
	end
	if data.Inventory == nil then
		data.Inventory = { Items = {}, Equipped = { Weapon = "", Armor = "", Relic = "" }, Upgrades = {} }
	end
	return data.Inventory
end

-- Sends the snapshot. `equipAffected` also tells the onEquipChanged listeners (the gear's stats changed).
local function changed(player: Player, equipAffected: boolean?)
	local inv = saved(player)
	if inv then
		Net.fire("Inventory.Sync", player, { items = inv.Items, equipped = inv.Equipped, upgrades = inv.Upgrades })
	end
	if equipAffected then
		for _, callback in equipCallbacks do
			task.spawn(callback, player)
		end
	end
end

local function isGear(itemId: any): boolean
	local item = if type(itemId) == "string" then Items.byId[itemId] else nil
	return item ~= nil and SLOTS[item.slot] == true
end

local function alive(player: Player): boolean
	local humanoid = if player.Character then player.Character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

local function nearForge(player: Player): boolean
	local root = if player.Character then player.Character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, forge in CollectionService:GetTagged("Forge") do
		local position = if forge:IsA("BasePart")
			then forge.Position
			elseif forge:IsA("Model") then forge:GetPivot().Position
			else nil
		if position and (position - root.Position).Magnitude <= FORGE_RANGE then
			return true
		end
	end
	return false
end

function Inventory.count(player: Player, itemId: string): number
	local inv = saved(player)
	return if inv then inv.Items[itemId] or 0 else 0
end

-- False for an unknown id, a bad count or a stack that would pass maxStack; nothing is added then.
function Inventory.add(player: Player, itemId: string, count: number): boolean
	local inv = saved(player)
	local item = Items.byId[itemId]
	if inv == nil or item == nil or count ~= count or count < 1 or count % 1 ~= 0 then
		return false
	end
	local total = (inv.Items[itemId] or 0) + count
	if total > item.maxStack then
		return false
	end
	inv.Items[itemId] = total
	changed(player)
	return true
end

-- False if the player has fewer than `count`; nothing is taken then. Removing the last copy unequips it.
function Inventory.remove(player: Player, itemId: string, count: number): boolean
	local inv = saved(player)
	if inv == nil or count ~= count or count < 1 or count % 1 ~= 0 or (inv.Items[itemId] or 0) < count then
		return false
	end
	local left = (inv.Items[itemId] or 0) - count
	if left > 0 then
		inv.Items[itemId] = left
	else
		inv.Items[itemId] = nil
	end
	local unequipped = false
	if left == 0 then
		for slot, equipped in inv.Equipped do
			if equipped == itemId then
				inv.Equipped[slot] = ""
				unequipped = true
			end
		end
	end
	changed(player, unequipped)
	return true
end

-- A pure roll on the loot table: no state is read or written besides math.random.
function Inventory.rollLoot(kind: string, luck: number?): { [string]: number }
	local drops = Loot[kind]
	return if drops then Roll.roll(drops, luck, math.random) else {}
end

-- The equipped gear's stats with upgrades applied, as Combat/Core Stats fractions.
function Inventory.bonuses(player: Player): { [string]: number }
	local result: { [string]: number } = {}
	local inv = saved(player)
	if inv == nil then
		return result
	end
	for _, itemId in inv.Equipped do
		local item = Items.byId[itemId]
		if item then
			local scale = 1 + Items.upgradeGain * (inv.Upgrades[itemId] or 0)
			for stat, value in item.stats do
				result[stat] = (result[stat] or 0) + value * scale
			end
		end
	end
	return result
end

-- Fires after the equipped gear's stats change: an equip, an unequip, an upgrade of an equipped item, losing an
-- equipped item, and once when a player's data loads. `Stats` (#52) uses it to rebuild the bonuses.
function Inventory.onEquipChanged(callback: (Player) -> ())
	table.insert(equipCallbacks, callback)
end

local function canEquip(player: Player, itemId: any): boolean
	local inv = saved(player)
	return inv ~= nil
		and isGear(itemId)
		and (inv.Items[itemId] or 0) >= 1
		and Progression.level(player) >= Items.byId[itemId].level
		and alive(player)
		and not Combat.inCombat(player)
end

local function canUnequip(player: Player, slot: any): boolean
	return saved(player) ~= nil
		and type(slot) == "string"
		and SLOTS[slot] == true
		and alive(player)
		and not Combat.inCombat(player)
end

-- Cost of the next upgrade level of an item the player owns, or nil if it cannot be upgraded.
local function nextCost(player: Player, itemId: any): (number?, { [string]: number }?)
	local inv = saved(player)
	if inv == nil or not isGear(itemId) or (inv.Items[itemId] or 0) < 1 then
		return nil, nil
	end
	local item = Items.byId[itemId]
	local target = (inv.Upgrades[itemId] or 0) + 1
	if target > item.maxUpgrade then
		return nil, nil
	end
	local materials: { [string]: number } = {}
	for material, n in item.upgrade.materials do
		materials[material] = n * target
	end
	return item.upgrade.gold * target, materials
end

local function canUpgrade(player: Player, itemId: any): boolean
	return nextCost(player, itemId) ~= nil and nearForge(player)
end

local function upgrade(player: Player, itemId: string)
	local inv = saved(player)
	local gold, materials = nextCost(player, itemId)
	if inv == nil or gold == nil or materials == nil then
		return
	end
	-- Check every material first, then take the gold, then the materials: never part of the cost.
	for material, n in materials do
		if Inventory.count(player, material) < n then
			return
		end
	end
	if not Progression.spendGold(player, gold, "Upgrade " .. itemId) then
		return
	end
	for material, n in materials do
		Inventory.remove(player, material, n) -- cannot fail: counted above, and nothing yields in between
	end
	inv.Upgrades[itemId] = (inv.Upgrades[itemId] or 0) + 1
	local slot = Items.byId[itemId].slot
	changed(player, inv.Equipped[slot] == itemId)
end

-- Kill credit: each player who damaged the enemy rolls their own drops. Dungeon enemies (RunId) drop into the run bag.
local function onKilled(kind: string, model: Model, credit: { [Player]: number })
	if model:GetAttribute("RunId") ~= nil then
		return
	end
	for player, share in credit do
		if share > 0 and player.Parent == Players then
			for itemId, count in Inventory.rollLoot(kind) do
				local item = Items.byId[itemId]
				local room = item.maxStack - Inventory.count(player, itemId)
				if room >= 1 then
					Inventory.add(player, itemId, math.min(count, room))
				end
			end
		end
	end
end

function Inventory.start()
	Net.declare("Inventory.Sync")

	Net.on("Inventory.Request", {
		check = function(player)
			return saved(player) ~= nil
		end,
		perSecond = 1,
	}, function(player)
		changed(player)
	end)

	Net.on("Inventory.Equip", {
		check = function(player, itemId)
			return canEquip(player, itemId)
		end,
		perSecond = 3,
	}, function(player, itemId: string)
		local inv = saved(player)
		if inv then
			inv.Equipped[Items.byId[itemId].slot] = itemId
			changed(player, true)
		end
	end)

	Net.on("Inventory.Unequip", {
		check = function(player, slot)
			return canUnequip(player, slot)
		end,
		perSecond = 3,
	}, function(player, slot: string)
		local inv = saved(player)
		if inv and inv.Equipped[slot] ~= "" then
			inv.Equipped[slot] = ""
			changed(player, true)
		end
	end)

	Net.on("Inventory.Upgrade", {
		check = function(player, itemId)
			return canUpgrade(player, itemId)
		end,
		perSecond = 2,
	}, upgrade)

	-- stub: until Enemies.onKilled merges (#56 part 2), kills give no drops.
	local onKilledHook = (Enemies :: any).onKilled
	if type(onKilledHook) == "function" then
		onKilledHook(onKilled)
	end

	local function sendWhenLoaded(player: Player)
		if PlayerData.whenLoaded(player) then
			changed(player, true)
		end
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(sendWhenLoaded, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(sendWhenLoaded, player)
	end
end

return Inventory
