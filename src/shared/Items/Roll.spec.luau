--!strict
-- Checks the loot roll is pure (no change to its inputs, same random numbers give the same result) and honours chance, counts and luck.
local Loot = require(script.Parent.Loot)
local Roll = require(script.Parent.Roll)

local function sequence(values: { number }): () -> number
	local i = 0
	return function()
		i += 1
		return values[(i - 1) % #values + 1]
	end
end

local function serialize(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local keys = {}
	for k in value do
		table.insert(keys, tostring(k))
	end
	table.sort(keys)
	local parts = {}
	for _, k in keys do
		table.insert(parts, k .. "=" .. serialize(value[k] or value[tonumber(k) :: number]))
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

return function()
	local before = serialize(Loot)
	local a = Roll.roll(Loot.Bandit, 1, sequence({ 0.3, 0.5 }))
	local b = Roll.roll(Loot.Bandit, 1, sequence({ 0.3, 0.5 }))
	assert(serialize(a) == serialize(b), "same random numbers give the same result")
	assert(serialize(Loot) == before, "the loot table is unchanged by a roll")

	assert(next(Roll.roll(Loot.Bandit, 1, sequence({ 0.9999 }))) == nil, "a high roll drops nothing below chance 1")
	local all = Roll.roll(Loot.Bandit, 1, sequence({ 0 }))
	assert(all.iron_ore == 1, "a zero roll takes the minimum count")
	local top = Roll.roll({ { item = "iron_ore", chance = 1, min = 1, max = 3 } }, 1, sequence({ 0, 0.9999 }))
	assert(top.iron_ore == 3, "a high count roll takes the maximum")
	assert(next(Roll.roll(Loot.Bandit, 0, sequence({ 0 }))) == nil, "zero luck drops nothing")
	local lucky = Roll.roll({ { item = "iron_ore", chance = 0.1, min = 1, max = 1 } }, 5, sequence({ 0.4, 0 }))
	assert(lucky.iron_ore == 1, "luck raises the chance")
end
