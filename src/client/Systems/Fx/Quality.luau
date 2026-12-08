--!strict
-- How much effect this device can afford: 3 = full (PC on high graphics), 2 = medium, 1 = low (phones, low
-- graphics, or frames dropping under 40 fps). Effects mark each layer essential or extra: the telegraph, the
-- signature shape and the hit read always draw; extras (debris, secondary emitters, screen effects, lights)
-- scale down or drop. Local and cosmetic only.

local UserInputService = game:GetService("UserInputService")

local Quality = {}

local SLOW_FPS = 40 -- under this, smoothed, the tier drops by one until it recovers
local SMOOTH = 0.05 -- weight of the newest frame in the running fps
local LOW_GRAPHICS = 4 -- SavedQualityLevel 1-3 (of 10) counts as low graphics; 0 = Automatic

local settings = UserSettings():GetService("UserGameSettings")
local fps = 60

local function baseTier(): number
	local level = settings.SavedQualityLevel.Value
	if level > 0 and level < LOW_GRAPHICS then
		return 1
	end
	return if UserInputService.TouchEnabled then 2 else 3
end

function Quality.tier(): number
	local tier = baseTier()
	return if fps < SLOW_FPS then math.max(tier - 1, 1) else tier
end

-- How many of `full` pieces to draw on this device (at least 1 when full > 0).
function Quality.count(full: number): number
	local share = ({ 0.35, 0.65, 1 })[Quality.tier()]
	return if full <= 0 then 0 else math.max(1, math.floor(full * share + 0.5))
end

-- True if extra layers (debris, screen effects, dynamic lights, secondary emitters) draw on this device.
function Quality.extras(): boolean
	return Quality.tier() >= 2
end

-- Call once per frame with the frame time.
function Quality.step(dt: number)
	if dt > 0 then
		fps += (math.min(1 / dt, 240) - fps) * SMOOTH
	end
end

return Quality
