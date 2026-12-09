--!strict
-- Weather (client only, no remotes): the warning/active banner with a countdown, rain / mist / wisp particles around the
-- player, the sound beds, and the lightning flash. Reads the workspace attributes Weather, WeatherPhase and
-- WeatherEndsAt that the server sets. Lighting, fog and grade belong to Ambience; this system never writes them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Settings = require(script.Parent.Audio.Settings)
local Sounds = require(script.Sounds)
local Theme = require(script.Parent.Parent.Theme)
local Weather = require(ReplicatedStorage.Shared.Weather)

local WeatherClient = {}

local STEP = 0.25
local RAIN_RATE = 260 -- particles per second at full strength; phones get a third
local MIST_RATE = 7
local WISP_RATE = 16
local BOX = Vector3.new(80, 2, 80)

type Bed = { id: string, player: AudioPlayer, fader: AudioFader, entry: Sounds.Entry }

local isPhone = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local quality = if isPhone then 1 / 3 else 1

local audioRoot = Instance.new("Folder")
audioRoot.Name = "WeatherAudio"
local master = Instance.new("AudioFader")
master.Parent = audioRoot
local bed: Bed? = nil

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = source -- dies with its source, so one-shots and stopped beds leave nothing behind
end

local function applyVolume()
	local values = Settings.get()
	master.Volume = values.master * values.sfx
end

local function newPlayer(entry: Sounds.Entry, looped: boolean): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Asset = `rbxassetid://{entry.id}`
	p.Looping = looped
	p.Volume = entry.volume
	p.Parent = audioRoot
	return p
end

-- A one-shot (thunder, a chime); it cleans itself up and can never raise.
local function playOnce(list: { Sounds.Entry })
	pcall(function()
		local entry = list[math.random(#list)]
		local p = newPlayer(entry, false)
		wire(p, master)
		p.Ended:Once(function()
			p:Destroy()
		end)
		task.delay(entry.length + 1, function()
			p:Destroy()
		end)
		p:Play()
	end)
end

local function stopBed()
	local old = bed
	bed = nil
	if old then
		old.player:Destroy()
		old.fader:Destroy()
	end
end

local function ensureBed(id: string)
	if bed and bed.id == id then
		return
	end
	stopBed()
	local entry = Sounds.beds[id]
	if entry == nil then
		return
	end
	pcall(function()
		local fader = Instance.new("AudioFader")
		fader.Volume = 0
		fader.Parent = audioRoot
		local p = newPlayer(entry, true)
		if id == "Mist" then -- the wind heard through the mist: highs cut
			local eq = Instance.new("AudioEqualizer")
			eq.HighGain = -18
			eq.Parent = p
			wire(p, eq)
			wire(eq, fader)
		else
			wire(p, fader)
		end
		wire(fader, master)
		p:Play()
		bed = { id = id, player = p, fader = fader, entry = entry }
	end)
end

local function makeEmitters(): (Part, { [string]: ParticleEmitter })
	local box = Instance.new("Part")
	box.Name = "WeatherParticles"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.CastShadow = false
	box.Transparency = 1
	box.Size = BOX

	local rain = Instance.new("ParticleEmitter")
	rain.Name = "Storm"
	rain.Shape = Enum.ParticleEmitterShape.Box
	rain.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	rain.Rate = 0
	rain.Lifetime = NumberRange.new(0.6, 0.9)
	rain.Speed = NumberRange.new(110, 130)
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Orientation = Enum.ParticleOrientation.VelocityParallel
	rain.Size = NumberSequence.new(0.12)
	rain.Squash = NumberSequence.new(-6)
	rain.Transparency = NumberSequence.new(0.55)
	rain.Color = ColorSequence.new(Color3.fromRGB(190, 205, 225))
	rain.LightInfluence = 0.4
	rain.Parent = box

	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.Rate = 0
	mist.Lifetime = NumberRange.new(9, 14)
	mist.Speed = NumberRange.new(0.5, 1.5)
	mist.SpreadAngle = Vector2.new(180, 180)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 12), NumberSequenceKeypoint.new(1, 22) })
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.88),
		NumberSequenceKeypoint.new(0.7, 0.88),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Color = ColorSequence.new(Color3.fromRGB(190, 202, 214))
	mist.LightInfluence = 1
	mist.Parent = box

	local wisps = Instance.new("ParticleEmitter")
	wisps.Name = "SpiritTide"
	wisps.Shape = Enum.ParticleEmitterShape.Box
	wisps.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	wisps.Rate = 0
	wisps.Lifetime = NumberRange.new(5, 9)
	wisps.Speed = NumberRange.new(0.4, 1.4)
	wisps.SpreadAngle = Vector2.new(180, 180)
	wisps.Acceleration = Vector3.new(0, 0.5, 0)
	wisps.Drag = 0.5
	wisps.LightEmission = 1
	wisps.LightInfluence = 0
	wisps.Brightness = 4
	wisps.Color = ColorSequence.new(Color3.fromRGB(120, 235, 220), Color3.fromRGB(170, 140, 255))
	wisps.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	wisps.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(0.75, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	wisps.Parent = box

	box.Parent = workspace.CurrentCamera -- local only, never replicated
	return box, { Storm = rain, Mist = mist, SpiritTide = wisps }
end

function WeatherClient.start()
	applyVolume()
	Settings.changed:Connect(applyVolume)
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = audioRoot
	wire(master, output)
	audioRoot.Parent = SoundService

	local gui = Theme.screen("Weather", 4)
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 144),
		Size = UDim2.fromOffset(340, 52),
		Visible = false,
	})
	Theme.pad(panel, 8)
	local label = Theme.label(panel, "", { Size = UDim2.fromScale(1, 1), TextSize = Theme.size.body })
	Theme.fitText(label, Theme.size.body)

	local flashGui = Theme.screen("WeatherFlash", 9)
	flashGui.IgnoreGuiInset = true
	local flash = Theme.box(flashGui, { Size = UDim2.fromScale(1, 1) })
	flash.BackgroundColor3 = Color3.fromRGB(235, 240, 255)
	flash.BackgroundTransparency = 1

	local box, emitters = makeEmitters()
	local player = Players.LocalPlayer
	local nextFlash, nextChime = 0, 0

	while true do
		local id = tostring(workspace:GetAttribute("Weather"))
		local phase = tostring(workspace:GetAttribute("WeatherPhase"))
		local endsAt = workspace:GetAttribute("WeatherEndsAt")
		local now = workspace:GetServerTimeNow()
		local left = if type(endsAt) == "number" then math.max(0, endsAt - now) else 0
		local strength = Weather.strength(phase, left)
		local def = Weather.types[id]

		if def and phase == "warning" then
			panel.Visible = true
			label.Text = `{def.banner} ({math.ceil(left)}s)`
		elseif def and phase == "active" then
			panel.Visible = true
			label.Text = `{def.name}: {math.ceil(left)}s left`
		else
			panel.Visible = false
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			box.CFrame = CFrame.new(root.Position + Vector3.new(0, if id == "Storm" then 40 else 4, 0))
		end
		for emitterId, emitter in emitters do
			local rate = if emitterId == "Storm" then RAIN_RATE elseif emitterId == "Mist" then MIST_RATE else WISP_RATE
			emitter.Rate = if emitterId == id then rate * strength * quality else 0
		end

		if def and strength > 0 then
			ensureBed(id)
			if bed then
				bed.fader.Volume = strength
			end
			local clock = os.clock()
			if id == "Storm" and strength >= 0.5 and clock >= nextFlash then
				nextFlash = clock + 8 + math.random() * 12
				flash.BackgroundTransparency = 0.8 -- 0.15 s spike, then back
				TweenService:Create(flash, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
				task.delay(0.5 + math.random() * 2, playOnce, Sounds.thunder)
			elseif id == "SpiritTide" and strength >= 0.5 and clock >= nextChime then
				nextChime = clock + 12 + math.random() * 13
				playOnce(Sounds.chimes)
			end
		else
			stopBed()
		end
		task.wait(STEP)
	end
end

return WeatherClient
