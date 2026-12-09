--!strict
-- Checks the item table: unique ids, valid slots and stat keys, sane upgrade costs, materials stack and do not equip.
local Items = require(script.Parent.Items)
local StatKeys = require(script.Parent.StatKeys)
local Weather = require(script.Parent.Parent.Weather)

local SLOTS = { Weapon = true, Armor = true, Relic = true, Material = true }

return function()
	local valid: { [string]: boolean } = {}
	for _, key in StatKeys do
		valid[key] = true
	end
	local byId: { [string]: any } = {}
	for _, item in Items.list do
		assert(item.id ~= "" and byId[item.id] == nil, `duplicate or empty id {item.id}`)
		byId[item.id] = item
		assert(SLOTS[item.slot], `{item.id}: bad slot`)
		assert(item.level >= 1 and item.level <= 10, `{item.id}: level out of 1-10`)
		assert(item.maxStack >= 1, `{item.id}: maxStack`)
		for key, value in item.stats do
			assert(valid[key], `{item.id}: unknown stat {key}`)
			assert(value > 0 and value <= 0.3, `{item.id}: stat {key} out of range`)
		end
	end
	for _, item in Items.list do
		if item.slot == "Material" then
			assert(next(item.stats) == nil and item.maxUpgrade == 0 and item.maxStack > 1, `{item.id}: material shape`)
		else
			assert(item.maxStack == 1, `{item.id}: gear does not stack`)
			assert(next(item.stats) ~= nil, `{item.id}: gear needs stats`)
			assert(item.maxUpgrade >= 1 and item.upgrade.gold > 0, `{item.id}: upgrade cost`)
			for mat, n in item.upgrade.materials do
				assert(byId[mat] and byId[mat].slot == "Material" and n >= 1, `{item.id}: bad upgrade material {mat}`)
				assert(
					table.find(Weather.materials(), mat) == nil,
					`{item.id}: upgrade materials must not use weather materials`
				)
			end
		end
	end
	for _, item in Items.list do
		local any = item.upgrade.anyWeather
		assert(any == nil or (item.slot ~= "Material" and any >= 1), `{item.id}: anyWeather only on gear, at least 1`)
	end
	assert(Items.upgradeGain > 0 and Items.upgradeGain <= 0.5, "upgradeGain")
end
