--!strict
-- Items, equip and upgrade at a Forge, and item drops for kills. The server owns every number: the client sends item
-- ids and intent only. Saved under PlayerData.Inventory (written only here). See docs/MVP-SPEC.md, "Progression, items".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items.Items)
local Loot = require(ReplicatedStorage.Shared.Items.Loot)
local Net = require(ReplicatedStorage.Shared.Net)
local Roll = require(ReplicatedStorage.Shared.Items.Roll)
local Weather = require(ReplicatedStorage.Shared.Weather)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)

local Forge = require(script.Forge)
local Combat = require(script.Parent.Combat)
local Enemies = require(script.Parent.Enemies)
local LiveConfig = require(script.Parent.LiveConfig)
local PlayerData = require(script.Parent.PlayerData)
local Progression = require(script.Parent.Progression)

local SLOTS = { Weapon = true, Armor = true, Relic = true }
local IS_DEV = WorldEvents.DEV_PLACE_IDS[game.PlaceId] == true

type Saved = {
	Items: { [string]: number },
	Equipped: { [string]: string },
	Upgrades: { [string]: number },
	Forge: { Pity: { [string]: number }, History: { [string]: any }, Elements: { [string]: string } }?, -- created by Forge
}

local Inventory = {}

local equipCallbacks: { (Player) -> () } = {}

-- The player's saved table, or nil until their data has loaded.
local function saved(player: Player): Saved?
	local data: any = PlayerData.get(player)
	return if data then data.Inventory else nil
end

-- Sends the snapshot. `equipAffected` also tells the onEquipChanged listeners (the gear's stats changed).
local function changed(player: Player, equipAffected: boolean?)
	local inv = saved(player)
	if inv then
		Net.fire("Inventory.Sync", player, {
			items = inv.Items,
			equipped = inv.Equipped,
			upgrades = inv.Upgrades,
			forge = inv.Forge or { Pity = {}, History = {}, Elements = {} },
		})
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

function Inventory.count(player: Player, itemId: string): number
	local inv = saved(player)
	return if inv then inv.Items[itemId] or 0 else 0
end

function Inventory.isEquipped(player: Player, itemId: string): boolean
	local inv = saved(player)
	if inv then
		for _, equipped in inv.Equipped do
			if equipped == itemId then
				return true
			end
		end
	end
	return false
end

-- Adds up to maxStack; false for an unknown id, a bad count or when nothing fits.
function Inventory.add(player: Player, itemId: string, count: number): boolean
	local inv = saved(player)
	local item = Items.byId[itemId]
	if inv == nil or item == nil or count ~= count or count < 1 or count % 1 ~= 0 then
		return false
	end
	local current = inv.Items[itemId] or 0
	local total = math.min(current + count, item.maxStack)
	if total == current then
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
	return if drops then Roll.roll(drops, (luck or 1) * LiveConfig.number("Loot.chanceMult"), math.random) else {}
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

-- Kill credit: each player who damaged the enemy rolls their own drops. Dungeon enemies (RunId) drop into the run bag.
local function onKilled(kind: string, model: Model, credit: { [Player]: number })
	if model:GetAttribute("RunId") ~= nil then
		return
	end
	local weather = if workspace:GetAttribute("WeatherPhase") == "active"
		then workspace:GetAttribute("Weather")
		else nil
	local boost = workspace:GetAttribute("WeatherDropBoost")
	local mult = if IS_DEV and type(boost) == "number" then math.clamp(boost, 0, 100) else 1
	for player, share in credit do
		if share > 0 and player.Parent == Players then
			for itemId, count in Inventory.rollLoot(kind) do
				Inventory.add(player, itemId, count)
			end
			if type(weather) == "string" then
				for itemId, count in Weather.roll(weather, kind, false, mult, math.random) do
					Inventory.add(player, itemId, count)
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

	Forge.start({
		saved = saved,
		changed = changed,
		alive = alive,
		free = function(player)
			return alive(player) and not Combat.inCombat(player)
		end,
		nextCost = nextCost,
		count = Inventory.count,
		remove = Inventory.remove,
	})

	Enemies.onKilled(onKilled)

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
