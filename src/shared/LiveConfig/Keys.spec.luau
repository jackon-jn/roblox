--!strict
-- Checks the LiveConfig key list: defaults in range, names, the 100-key cap, and `clamp` on bad input.
local Keys = require(script.Parent.Keys)

local count = 0
for key, def in Keys.defs do
	count += 1
	assert(key:match("^%u%w*%.%l%w*$") ~= nil, key .. " must be named Feature.name")
	if def.min == nil and def.max == nil then
		assert(type(def.default) == "boolean", key .. " flag default must be a boolean")
	else
		local min, max, default = def.min, def.max, def.default
		assert(min and max and type(default) == "number", key .. " needs min, max and a number default")
		assert(min <= max, key .. " min must be <= max")
		assert(default >= min and default <= max, key .. " default must be in range")
	end
	assert(Keys.clamp(key, nil) == def.default, key .. " nil gives the default")
end
assert(count > 0 and count <= Keys.MAX_KEYS, "at most 100 keys")

assert(Keys.clamp("Rewards.xpMult", 99) == 3, "above max clamps to max")
assert(Keys.clamp("Rewards.xpMult", -5) == 0, "below min clamps to min")
assert(Keys.clamp("Rewards.xpMult", 1.5) == 1.5, "a valid value passes")
assert(Keys.clamp("Rewards.xpMult", "abc") == 1, "a string gives the default")
assert(Keys.clamp("Rewards.xpMult", 0 / 0) == 1, "NaN gives the default")
assert(Keys.clamp("Rewards.xpMult", math.huge) == 3, "infinity clamps to max")
assert(Keys.clamp("Rewards.xpMult", true) == 1, "a boolean on a number key gives the default")
assert(Keys.clamp("Enemies.healthMult", 0.1) == 0.5, "enemy health never below 0.5")

assert(Keys.clamp("GateSurge.enabled", false) == false, "a valid flag passes")
assert(Keys.clamp("GateSurge.enabled", "false") == true, "a string flag gives the default")
assert(Keys.clamp("GateSurge.enabled", 0) == true, "a number flag gives the default")

assert(not pcall(Keys.clamp, "Nope.missing", 1), "an unknown key is an error")
assert(Keys.isFlag("GateSurge.enabled") and not Keys.isFlag("Rewards.xpMult"), "isFlag tells flags from numbers")
assert(not pcall(Keys.isFlag, "Nope.missing"), "isFlag on an unknown key is an error")
