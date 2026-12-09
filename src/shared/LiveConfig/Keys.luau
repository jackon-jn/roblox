--!strict
-- The live-tunable keys (ConfigService) with their default and allowed range, and the pure `clamp` that turns whatever
-- the config holds into a safe value. Numeric keys are multipliers on the data tables, default 1. A key with no `min`
-- is an on/off flag. At most 100 keys (the ConfigService limit). See docs/MVP-SPEC.md, "LiveConfig".

export type Def = { default: number | boolean, min: number?, max: number? }

local Keys = {}

Keys.MAX_KEYS = 100

Keys.defs = {
	["GateSurge.enabled"] = { default = true },
	["Dungeon.enabled"] = { default = true },
	["GateSurge.intervalMult"] = { default = 1, min = 0.25, max = 4 },
	["GateSurge.enemyCountMult"] = { default = 1, min = 0.5, max = 2 },
	["GateSurge.rewardMult"] = { default = 1, min = 0, max = 3 },
	["Rewards.xpMult"] = { default = 1, min = 0, max = 3 },
	["Rewards.goldMult"] = { default = 1, min = 0, max = 3 },
	["Enemies.healthMult"] = { default = 1, min = 0.5, max = 2 },
	["Enemies.damageMult"] = { default = 1, min = 0.5, max = 2 },
	["Loot.chanceMult"] = { default = 1, min = 0, max = 3 },
} :: { [string]: Def }

-- True for an on/off flag, false for a numeric key. An unknown key is an error.
function Keys.isFlag(key: string): boolean
	local def = Keys.defs[key]
	if def == nil then
		error(`LiveConfig: unknown key "{key}"`, 2)
	end
	return def.min == nil or def.max == nil
end

-- The safe value for `raw` (anything, including nil): the key's default when `raw` has the wrong type or is NaN,
-- else a number clamped to [min, max]. An unknown key is an error so a typo shows in the first playtest.
function Keys.clamp(key: string, raw: any): number | boolean
	local def = Keys.defs[key]
	if def == nil then
		error(`LiveConfig: unknown key "{key}"`, 2)
	end
	if def.min == nil or def.max == nil then
		return if type(raw) == "boolean" then raw else def.default
	end
	if type(raw) ~= "number" or raw ~= raw then
		return def.default
	end
	return math.clamp(raw, def.min, def.max)
end

return Keys
