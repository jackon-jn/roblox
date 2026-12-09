--!strict
-- Server weather rotation: clear gap, 30 s warning, 5 min of one weather (Storm, Mist or Spirit Tide), never the same
-- twice in a row. Publishes Weather, WeatherPhase and WeatherEndsAt on workspace; the clients only read them. The
-- timer pauses on an empty server. Drops live in Inventory, the look in the client Ambience. See docs/MVP-SPEC.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Weather = require(ReplicatedStorage.Shared.Weather)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)

local TICK = 1
local isDev = WorldEvents.DEV_PLACE_IDS[game.PlaceId] == true

local WeatherSystem = {}

local phase = "clear"
local current: string? = nil -- the type while warning or active
local last: string? = nil -- the previous weather, so it is not picked again
local left = Weather.gap(math.random, true) -- seconds of game time to the next phase
local paused = true

local function publish()
	workspace:SetAttribute("Weather", if phase == "clear" then "clear" else current)
	workspace:SetAttribute("WeatherPhase", phase)
	workspace:SetAttribute("WeatherEndsAt", if phase == "clear" then 0 else workspace:GetServerTimeNow() + left)
end

local function setPhase(newPhase: string, seconds: number)
	phase = newPhase
	left = seconds
	publish()
end

local function advance()
	if phase == "clear" then
		current = Weather.pickNext(last, math.random)
		setPhase("warning", Weather.timing.warning)
	elseif phase == "warning" then
		setPhase("active", Weather.timing.active)
	else
		last = current
		current = nil
		setPhase("clear", Weather.gap(math.random, false))
	end
end

-- Dev places only: WeatherTrigger (a type id, or "clear") jumps straight to it; WeatherGap (seconds) shortens a clear gap.
local function devControls()
	local id = workspace:GetAttribute("WeatherTrigger")
	if id ~= nil then
		workspace:SetAttribute("WeatherTrigger", nil) -- the server clears it
		if id == "clear" then
			last = current or last
			current = nil
			setPhase("clear", Weather.gap(math.random, false))
		elseif type(id) == "string" and Weather.types[id] then
			current = id
			setPhase("active", Weather.timing.active)
		end
	end
	local gap = workspace:GetAttribute("WeatherGap")
	if phase == "clear" and type(gap) == "number" and gap >= 0 and left > gap then
		left = gap
		publish()
	end
end

function WeatherSystem.start()
	publish()
	task.spawn(function()
		local before = os.clock()
		while true do
			task.wait(TICK)
			local now = os.clock()
			local dt = now - before
			before = now
			if isDev then
				devControls()
			end
			if #Players:GetPlayers() == 0 then
				if phase ~= "clear" then -- an empty server ends an active weather at once
					last = current or last
					current = nil
					setPhase("clear", Weather.gap(math.random, false))
				end
				paused = true
			else
				if paused then
					paused = false
					publish() -- the deadline moved while nobody was here
				end
				left -= dt
				if left <= 0 then
					advance()
				end
			end
		end
	end)
end

return WeatherSystem
