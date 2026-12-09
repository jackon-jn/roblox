--!strict
-- Checks the loot table: known items, sane chances and counts, and the three enemy kinds are covered.
local Items = require(script.Parent.Items)
local Loot = require(script.Parent.Loot)
local Weather = require(script.Parent.Parent.Weather)

return function()
	local known: { [string]: boolean } = {}
	for _, item in Items.list do
		known[item.id] = true
	end
	for _, kind in { "Bandit", "Scrapper", "DeepFloor" } do
		assert(Loot[kind] ~= nil, `no loot for {kind}`)
	end
	assert(Loot.Boss == nil and Loot.Dummy == nil, "the dummies drop nothing")
	-- every item that is not a weather item or a plain upgrade material has a drop source
	local weather: { [string]: boolean } = {}
	for _, id in Weather.order do
		local def = Weather.types[id]
		weather[def.material], weather[def.weapon], weather[def.armor] = true, true, true
	end
	local sourced: { [string]: boolean } = {}
	for _, drops in Loot do
		for _, drop in drops do
			sourced[drop.item] = true
		end
	end
	for _, item in Items.list do
		assert(sourced[item.id] or weather[item.id], `{item.id} has no drop source`)
	end
	for kind, drops in Loot do
		for _, drop in drops do
			assert(known[drop.item], `{kind}: unknown item {drop.item}`)
			assert(drop.chance > 0 and drop.chance <= 1, `{kind}: chance`)
			assert(drop.min >= 1 and drop.max >= drop.min, `{kind}: min/max`)
		end
	end
end
