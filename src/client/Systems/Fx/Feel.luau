--!strict
-- Hit feel: camera shake (trauma model), a short field-of-view punch, hitstop (the animations of the bodies in a
-- strong hit freeze for a few frames; the client cannot freeze server physics), the white impact flash on a
-- target, anime impact frames and a release blur. Local and cosmetic only; Reduced Motion turns the screen
-- effects off.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Moves = require(script.Parent.Moves)
local Pool = require(script.Parent.Pool)

local Feel = {}

local TRAUMA_DECAY = 4 -- per second
local MAX_ANGLE = math.rad(1.6)
local MAX_OFFSET = 0.35 -- studs
local PUNCH_HOLD = 0.07 -- seconds at full punch: the "hitstop"
local PUNCH_EASE = 0.1
local PUNCH_FOV = 4 -- degrees narrower
local MAX_FLASHES = 4
local FLASH_SECONDS = 0.12
local IMPACT_GAP = 0.4 -- seconds before the next impact frame may show
local TRAUMA_MAX = 1.6 -- above 1 is a heavy quake (the shake grows with trauma squared)
local FRAME = 1 / 30 -- one beat of an impact frame
local MAX_HITSTOP = 0.15 -- seconds

local trauma = 0
local punchAge = math.huge
local baseFov = 70
local chargeFrom, chargeUntil, chargeWiden = 0, 0, 0 -- a wind-up's slow widening, released with a snap
local CHARGE_SNAP = 0.12 -- seconds the widened view takes to snap back at the release
local fovTouched = false -- this module moved the field of view and has not put it back yet
local freeFlashes: { Highlight } = {}
local liveFlashes = 0
local impact: ColorCorrectionEffect? = nil
local impactAt = 0
local white: Frame? = nil
local blur: BlurEffect? = nil
local frozen: { [AnimationTrack]: number } = {} -- tracks held by hitstop, with the speed to give back

-- Adds shake: 0.3-0.55 is a light hit, 1 a strong one, up to 1.6 a heavy quake.
function Feel.shake(amount: number)
	trauma = math.min(TRAUMA_MAX, trauma + amount)
end

local function fovIdle(now: number): boolean
	return punchAge > PUNCH_HOLD + PUNCH_EASE and now > chargeUntil + CHARGE_SNAP
end

function Feel.punch()
	local camera = workspace.CurrentCamera
	if camera and fovIdle(os.clock()) then
		baseFov = camera.FieldOfView
	end
	punchAge = 0
end

--[[
	A big move's wind-up on the caster's own screen: the view slowly widens by `degrees` over `seconds`, then
	snaps back at the release (pair it with a shake). Off with Reduced Motion.
]]
function Feel.charge(degrees: number, seconds: number)
	local camera = workspace.CurrentCamera
	local now = os.clock()
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	if fovIdle(now) then
		baseFov = camera.FieldOfView
	end
	chargeFrom, chargeUntil, chargeWiden = now, now + math.max(seconds, 0.1), degrees
end

-- White flash over a model, fading in 0.12 s. At most 4 at once; more are skipped.
function Feel.flash(target: Model)
	if liveFlashes >= MAX_FLASHES then
		return
	end
	local parent = Pool.folder()
	local pooled = table.remove(freeFlashes)
	local highlight: Highlight
	if pooled and pooled.Parent == parent then
		highlight = pooled
	else
		highlight = Instance.new("Highlight")
		highlight.Name = "HitFlash"
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = parent
	end
	liveFlashes += 1
	highlight.Adornee = target
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 0
	highlight.Enabled = true
	TweenService:Create(highlight, TweenInfo.new(FLASH_SECONDS), { FillTransparency = 1, OutlineTransparency = 1 })
		:Play()
	task.delay(FLASH_SECONDS, function()
		liveFlashes -= 1
		highlight.Enabled = false
		highlight.Adornee = nil
		table.insert(freeFlashes, highlight)
	end)
end

-- White silhouettes drawn over everything for a hard impact frame's black beats (pooled, at most MAX_FLASHES).
local function silhouettes(bodies: { Model }, seconds: number)
	for index, body in bodies do
		if index > MAX_FLASHES then
			break
		end
		local highlight = Instance.new("Highlight")
		highlight.FillColor, highlight.OutlineColor = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
		highlight.FillTransparency, highlight.OutlineTransparency = 0, 0
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Adornee = body
		highlight.Parent = Pool.folder()
		task.delay(seconds, highlight.Destroy, highlight)
	end
end

--[[
	An impact frame. Soft (reactions, critical hits): a little contrast for about three frames. Hard (a big
	move's release): the anime cut, two beats of black-and-white with the bodies in it as white silhouettes, one
	beat of white, then the colour comes back. One post effect under the camera; off with Reduced Motion.
]]
function Feel.impactFrame(hard: boolean?, bodies: { Model }?)
	local camera = workspace.CurrentCamera
	local now = os.clock()
	if camera == nil or GuiService.ReducedMotionEnabled or now - impactAt < IMPACT_GAP then
		return
	end
	impactAt = now
	local effect = if impact and impact.Parent == camera then impact else Instance.new("ColorCorrectionEffect")
	effect.Name = "ImpactFrame"
	effect.Parent = camera
	impact = effect
	effect.TintColor = Color3.new(1, 1, 1)
	effect.Enabled = true
	local ease = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if not hard then
		effect.Contrast, effect.Saturation, effect.Brightness = 0.3, -0.4, 0.03
		TweenService
			:Create(effect, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.05), {
				Contrast = 0,
				Saturation = 0,
				Brightness = 0,
			})
			:Play()
		return
	end
	-- the anime cut: two beats of hard black-and-white, one beat of white, then the colour comes back
	effect.Contrast, effect.Saturation, effect.Brightness = 2.5, -1, -0.15
	if bodies then
		silhouettes(bodies, FRAME * 2)
	end
	task.delay(FRAME * 2, function()
		effect.Contrast, effect.Saturation, effect.Brightness = 0.6, -1, 0.55
		task.delay(FRAME, function()
			effect.Contrast, effect.Saturation, effect.Brightness = 0.2, -0.3, 0.1
			TweenService:Create(effect, ease, { Contrast = 0, Saturation = 0, Brightness = 0 }):Play()
		end)
	end)
end

--[[
	The world reacts to a big move: the colour sinks toward `color` and darkens, holds, and comes back over
	`seconds`. One post effect under the camera, separate from the impact frame; off with Reduced Motion.
]]
local tint: ColorCorrectionEffect? = nil
function Feel.tint(color: Color3, seconds: number, darken: number?)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	local effect = if tint and tint.Parent == camera then tint else Instance.new("ColorCorrectionEffect")
	effect.Name = "WorldTint"
	effect.Parent = camera
	tint = effect
	effect.TintColor = Color3.new(1, 1, 1):Lerp(color, 0.45)
	effect.Brightness = -(darken or 0.12)
	effect.Saturation = 0.15
	TweenService:Create(
		effect,
		TweenInfo.new(seconds * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, seconds * 0.4),
		{ TintColor = Color3.new(1, 1, 1), Brightness = 0, Saturation = 0 }
	):Play()
end

-- Hitstop: the bodies in a strong hit hold still for `seconds` (their animations pause), then carry on.
function Feel.hitstop(models: { Model }, seconds: number)
	local hold = math.min(seconds, MAX_HITSTOP)
	local held: { AnimationTrack } = {}
	for _, model in models do
		Moves.freeze(model, hold) -- a move in progress (the strike pose, the victim's reel) holds too
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator then
			for _, track in animator:GetPlayingAnimationTracks() do
				if frozen[track] == nil then
					frozen[track] = track.Speed
					track:AdjustSpeed(0)
					table.insert(held, track)
				end
			end
		end
	end
	task.delay(hold, function()
		for _, track in held do
			local speed = frozen[track]
			frozen[track] = nil
			if speed then
				track:AdjustSpeed(speed) -- also when it stopped meanwhile, so a reused track is never left frozen
			end
		end
	end)
end

-- A screen blur that clears over `seconds` (a release or a heavy landing). Off with Reduced Motion.
function Feel.blur(size: number, seconds: number)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	local effect = if blur and blur.Parent == camera then blur else Instance.new("BlurEffect")
	effect.Name = "ReleaseBlur"
	effect.Parent = camera
	blur = effect
	effect.Size = size
	effect.Enabled = true
	TweenService:Create(effect, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = 0,
	}):Play()
end

-- Blinded: the local player's screen goes white and clears over `seconds` (softer with Reduced Motion).
function Feel.whiteout(seconds: number)
	local frame = if white and white:IsDescendantOf(game) then white else Instance.new("Frame")
	if frame ~= white then
		local gui = Instance.new("ScreenGui")
		gui.Name = "FxWhiteout"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 50
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.fromRGB(255, 255, 240)
		frame.BorderSizePixel = 0
		frame.Parent = gui
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		white = frame
	end
	frame.BackgroundTransparency = if GuiService.ReducedMotionEnabled then 0.5 else 0.05
	TweenService:Create(frame, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
	}):Play()
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	if trauma > 0 then
		trauma = math.max(0, trauma - TRAUMA_DECAY * dt)
		-- the default camera rebuilds its CFrame every frame, so this offset never piles up
		if camera.CameraType == Enum.CameraType.Custom and not GuiService.ReducedMotionEnabled then
			local power = trauma * trauma
			local t = os.clock() * 28
			camera.CFrame *= CFrame.new(math.noise(t, 1) * MAX_OFFSET * power, math.noise(t, 2) * MAX_OFFSET * power, 0) * CFrame.Angles(
				math.noise(t, 3) * MAX_ANGLE * power,
				math.noise(t, 4) * MAX_ANGLE * power,
				math.noise(t, 5) * MAX_ANGLE * power
			)
		end
	end
	local now = os.clock()
	if not fovIdle(now) then
		punchAge += dt
		local punch = 1 - math.clamp((punchAge - PUNCH_HOLD) / PUNCH_EASE, 0, 1)
		local charge = if now <= chargeUntil
			then ((now - chargeFrom) / (chargeUntil - chargeFrom)) ^ 2
			else 1 - math.clamp((now - chargeUntil) / CHARGE_SNAP, 0, 1)
		camera.FieldOfView = baseFov - PUNCH_FOV * punch + chargeWiden * charge
		fovTouched = true
	elseif fovTouched then
		camera.FieldOfView = baseFov -- both just ended: land exactly on the player's own view
		fovTouched = false
	end
end

function Feel.start()
	RunService:BindToRenderStep("FxFeel", Enum.RenderPriority.Camera.Value + 2, step) -- after Cine
end

return Feel
