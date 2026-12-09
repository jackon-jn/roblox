--!strict
-- Headless spec for Shop: every price is for a real item, buying and selling back loses at least 75%, and the
-- sell-count rules (`lune run test`).
local Items = require(script.Parent.Parent.Items.Items)
local Shop = require(script.Parent.Shop)

return function()
	for _, prices in { Shop.sell, Shop.buy } do
		for id, gold in prices do
			assert(Items.byId[id] ~= nil, `{id}: unknown item`)
			assert(gold >= 1 and gold % 1 == 0, `{id}: price is a whole number of gold`)
		end
	end
	for id, sellGold in Shop.sell do
		local buyGold = Shop.buy[id]
		if buyGold then
			assert(sellGold <= buyGold / 4, `{id}: sell price must be at most a quarter of the buy price`)
		end
	end
	assert(Shop.sell.charm_forge == nil and Shop.sell.steel_blade == nil, "pity and boss items are not sellable")

	assert(Shop.sellable(5, 0, false) == 5, "all copies of an unequipped item")
	assert(Shop.sellable(2, 0, true) == 1, "one copy stays while equipped")
	assert(Shop.sellable(1, 0, true) == 0, "the only copy stays when equipped")
	assert(Shop.sellable(3, 1, false) == 0, "an upgraded id is never sold")

	assert(Shop.room("iron_ore", 90) == 9, "room is maxStack minus owned")
	assert(Shop.room("iron_sword", 1) == 0, "gear holds one copy")
	assert(Shop.room("nope", 0) == 0, "unknown id has no room")
end
