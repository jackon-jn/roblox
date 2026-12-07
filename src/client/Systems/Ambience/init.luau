--!strict
-- Ambience (client only): slow golden-afternoon <-> warm-dusk cycle, and fireflies around the player at dusk.
-- Every client computes the same phase from workspace:GetServerTimeNow(), so there are no remotes and no
-- server code. Runs only in places whose Lighting has the attribute AmbienceProfile = "Mortalis".

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Palette = require(ReplicatedStorage.Shared.Ambience.Palette)

local Ambience = {}

local UPDATE_SECONDS = 0.25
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

function Ambience.start()
	if Lighting:GetAttribute("AmbienceProfile") ~= "Mortalis" then
		return
	end
	local box, emitter = makeFireflies()
	local player = Players.LocalPlayer
	while true do
		local v = Palette.at(Palette.phase(workspace:GetServerTimeNow()))
		apply(v)
		emitter.Rate = FIREFLY_RATE * v.fireflies
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			box.CFrame = CFrame.new(root.Position + Vector3.new(0, 4, 0))
		end
		task.wait(UPDATE_SECONDS)
	end
end

return Ambience
