--!strict
-- Checks the loot table: known items, sane chances and counts, and the three enemy kinds are covered.
local Items = require(script.Parent.Items)
local Loot = require(script.Parent.Loot)

return function()
	local known: { [string]: boolean } = {}
	for _, item in Items.list do
		known[item.id] = true
	end
	for _, kind in { "Dummy", "Bandit", "Boss" } do
		assert(Loot[kind] ~= nil, `no loot for {kind}`)
	end
	for kind, drops in Loot do
		for _, drop in drops do
			assert(known[drop.item], `{kind}: unknown item {drop.item}`)
			assert(drop.chance > 0 and drop.chance <= 1, `{kind}: chance`)
			assert(drop.min >= 1 and drop.max >= drop.min, `{kind}: min/max`)
		end
	end
end
