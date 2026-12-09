--!strict
-- Ambience (client only): slow golden-afternoon <-> warm-dusk cycle, and fireflies around the player at dusk.
-- Every client computes the same phase from workspace:GetServerTimeNow(), so there are no remotes and no
-- server code. Runs only in places whose Lighting has the attribute AmbienceProfile = "Mortalis".

local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Palette = require(ReplicatedStorage.Shared.Ambience.Palette)
local Weather = require(ReplicatedStorage.Shared.Weather)

local Ambience = {}

local UPDATE_SECONDS = 0.25
local BIOME_FADE_SECONDS = 6 -- out then in = about 12 s, about 190 studs at WalkSpeed 16 (150-250 stud blends, #90)
local SAFE_RADIUS = 240
local FIREFLY_RATE = 26 -- particles per second at full dusk
local FIREFLY_BOX = Vector3.new(110, 12, 110)

local function makeFireflies(): (Part, ParticleEmitter)
	local box = Instance.new("Part")
	box.Name = "Fireflies"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.CastShadow = false
	box.Transparency = 1
	box.Size = FIREFLY_BOX

	local e = Instance.new("ParticleEmitter")
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Rate = 0
	e.Lifetime = NumberRange.new(4, 8)
	e.Speed = NumberRange.new(0.2, 0.9)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 0.15, 0)
	e.Drag = 0.6
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = 4
	e.Color = ColorSequence.new(Color3.fromRGB(255, 226, 110))
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.3, 0.32),
		NumberSequenceKeypoint.new(0.7, 0.26),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.1),
		NumberSequenceKeypoint.new(0.5, 0.5),
		NumberSequenceKeypoint.new(0.75, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Parent = box
	-- parented to the camera: local only, never replicated
	box.Parent = workspace.CurrentCamera
	return box, e
end

local function apply(v: Palette.Values)
	Lighting.ClockTime = v.clockTime
	Lighting.Brightness = v.brightness
	Lighting.ExposureCompensation = v.exposure
	Lighting.Ambient = v.ambient
	Lighting.OutdoorAmbient = v.outdoorAmbient

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Density = v.atmoDensity
		atmo.Offset = v.atmoOffset
		atmo.Color = v.atmoColor
		atmo.Decay = v.atmoDecay
		atmo.Glare = v.atmoGlare
		atmo.Haze = v.atmoHaze
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		cc.TintColor = v.tint
		cc.Saturation = v.saturation
		cc.Contrast = v.contrast
		cc.Brightness = v.ccBrightness
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = v.bloom
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = v.sunRays
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds.Cover = v.cloudCover
		clouds.Density = v.cloudDensity
		clouds.Color = v.cloudColor
	end
end

-- The biome whose marker box holds `pos`. Markers sit in one Persistent model, so they are always streamed in.
local function biomeAt(pos: Vector3): string
	for _, part in CollectionService:GetTagged("Biome") do
		local name = part:GetAttribute("Biome")
		if part:IsA("BasePart") and typeof(name) == "string" then
			local rel = part.CFrame:PointToObjectSpace(pos)
			local half = part.Size / 2
			if math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z then
				return name
			end
		end
	end
	return "Heartland"
end

-- 1 inside a SafeZone part's radius (default 240 studs, as Audio and WorldDirector use), else 0.
local function safeAt(pos: Vector3): number
	for _, zone in CollectionService:GetTagged("SafeZone") do
		if zone:IsA("BasePart") then
			local radius = zone:GetAttribute("Radius")
			if (zone.Position - pos).Magnitude <= (if type(radius) == "number" then radius else SAFE_RADIUS) then
				return 1
			end
		end
	end
	return 0
end

function Ambience.start()
	if Lighting:GetAttribute("AmbienceProfile") ~= "Mortalis" then
		return
	end
	local box, emitter = makeFireflies()
	local player = Players.LocalPlayer
	local shown, alpha = "Heartland", 0 -- the biome being faded in or out
	local safe = 1 -- eased toward 1 inside a safe area and 0 outside it
	while true do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local target = shown
		if root and root:IsA("BasePart") then
			box.CFrame = CFrame.new(root.Position + Vector3.new(0, 4, 0))
			target = biomeAt(root.Position)
			local goal = safeAt(root.Position)
			safe += math.clamp(goal - safe, -UPDATE_SECONDS / BIOME_FADE_SECONDS, UPDATE_SECONDS / BIOME_FADE_SECONDS)
			player:SetAttribute("Biome", target) -- client-only; lets a playtest read what was resolved
		end
		-- fade the old biome out, then the new one in, so the day cycle never jumps
		local step = UPDATE_SECONDS / BIOME_FADE_SECONDS
		if target == shown then
			alpha = math.min(1, alpha + step)
		else
			alpha = math.max(0, alpha - step)
			if alpha == 0 then
				shown = target
			end
		end
		local now = workspace:GetServerTimeNow()
		local v = Palette.zone(Palette.blend(Palette.at(Palette.phase(now)), shown, alpha), safe)
		-- weather rides on top of the day and the biome; the server only publishes its type, phase and end time
		local endsAt = workspace:GetAttribute("WeatherEndsAt")
		local strength = Weather.strength(
			tostring(workspace:GetAttribute("WeatherPhase")),
			if type(endsAt) == "number" then endsAt - now else 0
		)
		v = Palette.blend(v, tostring(workspace:GetAttribute("Weather")), strength)
		apply(v)
		emitter.Rate = FIREFLY_RATE * v.fireflies
		task.wait(UPDATE_SECONDS)
	end
end

return Ambience
