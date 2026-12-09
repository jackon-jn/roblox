--!strict
-- Live tuning from ConfigService: `number(key)` and `flag(key)` return the published value, clamped to the key's range,
-- or its default when the value is missing, of the wrong type or NaN, or when configs failed to load. Server only; no
-- remote and no client input. Keys and ranges live in src/shared/LiveConfig/Keys.luau. See docs/MVP-SPEC.md, "LiveConfig".

local ConfigService = game:GetService("ConfigService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(ReplicatedStorage.Shared.LiveConfig.Keys)

local RETRY_FIRST = 5
local RETRY_MAX = 120

local LiveConfig = {}

local snapshot: ConfigSnapshot? = nil
local started = false

local function read(key: string): number | boolean
	local raw: any = nil
	local current = snapshot
	if current then
		local ok, value = pcall(function()
			return current:GetValue(key)
		end)
		if ok then
			raw = value
		end
	end
	return Keys.clamp(key, raw)
end

-- Callers read at the moment of use, so a refresh never changes a value mid-wave.
-- Asking a flag for a number (or the reverse) is an error, so the mix-up shows at the call, not later in arithmetic.
function LiveConfig.number(key: string): number
	if Keys.isFlag(key) then
		error(`LiveConfig.number: "{key}" is a flag, use LiveConfig.flag`, 2)
	end
	return read(key) :: number
end

function LiveConfig.flag(key: string): boolean
	if not Keys.isFlag(key) then
		error(`LiveConfig.flag: "{key}" is a number, use LiveConfig.number`, 2)
	end
	return read(key) :: boolean
end

function LiveConfig.start()
	if started then
		return
	end
	started = true
	-- Until the first load succeeds every read returns the default; retry with backoff.
	local wait = RETRY_FIRST
	while snapshot == nil do
		local ok, result = pcall(function()
			return ConfigService:GetConfigAsync()
		end)
		if ok then
			snapshot = result
			result.UpdateAvailable:Connect(function()
				local refreshed, err = pcall(function()
					result:Refresh()
				end)
				if not refreshed then
					warn("LiveConfig: refresh failed:", err)
				end
			end)
		else
			warn(`LiveConfig: configs not loaded, using defaults (retry in {wait}s): {result}`)
			task.wait(wait)
			wait = math.min(wait * 2, RETRY_MAX)
		end
	end
end

return LiveConfig
