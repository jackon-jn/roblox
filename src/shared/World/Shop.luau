--!strict
-- NPC merchant data and pure rules (docs/MVP-SPEC.md "NPC merchant"). Prices are starting proposals. The server
-- (Systems/Shop) re-checks everything on every sale; this module only holds the numbers and the arithmetic.

local Items = require(script.Parent.Parent.Items.Items)

local Shop = {}

Shop.RANGE = 14 -- studs from a Merchant part
Shop.MAX_COUNT = 99
Shop.GOLD_CAP = 1e9

-- Only ids listed here can be sold; charm_forge and boss gear are left out on purpose.
Shop.sell = {
	iron_ore = 3,
	spirit_shard = 12,
	essence_fire = 10,
	essence_frost = 10,
	iron_sword = 25,
	leather_vest = 25,
} :: { [string]: number }

Shop.buy = {
	iron_sword = 100,
	leather_vest = 100,
	iron_ore = 12,
} :: { [string]: number }

-- Copies of `itemId` the player may sell: gear with upgrade levels is never sold, and one copy stays equipped.
function Shop.sellable(count: number, upgradeLevel: number, equipped: boolean): number
	if upgradeLevel > 0 then
		return 0
	end
	return math.max(0, count - (if equipped then 1 else 0))
end

-- Copies that still fit in the bag.
function Shop.room(itemId: string, owned: number): number
	local item = Items.byId[itemId]
	return if item then math.max(0, item.maxStack - owned) else 0
end

return Shop
