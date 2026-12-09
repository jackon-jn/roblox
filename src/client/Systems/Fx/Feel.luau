--!strict
-- Hit feel: camera shake (trauma model), a short field-of-view punch, hitstop (the animations of the bodies in a
-- strong hit freeze for a few frames; the client cannot freeze server physics), the white impact flash on a
-- target, anime impact frames and a release blur. The anime screen language on top: speed lines, a zoom kick, a
-- dutch tilt, a vignette pulse and a shake along the hit's direction. All of it modifies the player's own camera
-- (never takes it over). Local and cosmetic only; Reduced Motion turns the screen effects off.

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
local kickDegrees, kickFrom, kickSeconds = 0, 0, 0 -- zoom kick: narrower by kickDegrees, easing back
local tiltDegrees, tiltFrom, tiltSeconds = 0, 0, 0 -- dutch roll, easing back
local along = Vector2.zero -- directional shake, in screen axes (studs), a damped spring
local alongFrom = 0
local lines: { Frame } = {}
local linesGui: ScreenGui? = nil
local linesUntil, linesStrength, linesColor = 0, 0, Color3.new(1, 1, 1)
local vignetteGui: ScreenGui? = nil
local LINE_COUNT = 30

-- Adds shake: 0.3-0.55 is a light hit, 1 a strong one, up to 1.6 a heavy quake.
function Feel.shake(amount: number)
	trauma = math.min(TRAUMA_MAX, trauma + amount)
end

local function fovIdle(now: number): boolean
	return punchAge > PUNCH_HOLD + PUNCH_EASE and now > chargeUntil + CHARGE_SNAP and now > kickFrom + kickSeconds
end

--[[
	Zoom kick: the view narrows by `degrees` almost at once (a punch-in on the impact), then eases back over
	`seconds`. Stronger kicks replace weaker ones still running.
]]
function Feel.zoomKick(degrees: number, seconds: number)
	local camera = workspace.CurrentCamera
	local now = os.clock()
	if camera == nil or GuiService.ReducedMotionEnabled then
		return
	end
	local left = if now < kickFrom + kickSeconds then kickDegrees * (1 - (now - kickFrom) / kickSeconds) else 0
	if degrees < left then
		return
	end
	if fovIdle(now) then
		baseFov = camera.FieldOfView
	end
	kickDegrees, kickFrom, kickSeconds = degrees, now, math.max(seconds, 0.05)
end

-- Dutch tilt: the view rolls `degrees` (sign = side) on a big hit, easing level over `seconds`.
function Feel.tilt(degrees: number, seconds: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	tiltDegrees, tiltFrom, tiltSeconds = degrees, os.clock(), math.max(seconds, 0.05)
end

-- A shake that throws the view along `direction` (world) and springs back: the hit's force reads on screen.
function Feel.shakeAlong(direction: Vector3, amount: number)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled or direction.Magnitude < 1e-3 then
		return
	end
	local local_ = camera.CFrame:VectorToObjectSpace(direction.Unit)
	local flat = Vector2.new(local_.X, local_.Y)
	if flat.Magnitude < 0.2 then
		flat = Vector2.new(0, -1) -- straight into or out of the screen: a downward thump
	end
	along = flat.Unit * amount
	alongFrom = os.clock()
end

local function linesLayer(): ScreenGui
	local gui = linesGui
	if gui and gui.Parent then
		return gui
	end
	local made = Instance.new("ScreenGui")
	made.Name = "FxSpeedLines"
	made.IgnoreGuiInset = true
	made.ResetOnSpawn = false
	made.DisplayOrder = 40
	table.clear(lines)
	for index = 1, LINE_COUNT do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundTransparency = 1
		line:SetAttribute("Angle", (index + math.random() * 0.6) / LINE_COUNT * math.pi * 2)
		line:SetAttribute("Phase", math.random())
		line.Parent = made
		table.insert(lines, line)
	end
	made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	linesGui = made
	return made
end

--[[
	Speed lines: thin streaks rushing out from the screen centre for `seconds` (a dash, a dive, a charge at full).
	`strength` 0..1 sets how many and how bright.
]]
function Feel.speedLines(seconds: number, strength: number, color: Color3?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	linesLayer()
	linesUntil = math.max(linesUntil, os.clock() + seconds)
	linesStrength = math.clamp(strength, 0, 1)
	linesColor = color or Color3.new(1, 1, 1)
end

--[[
	Vignette: the screen's edges darken toward `color` and clear over `seconds` (a heavy blow, a dark power).
	Four gradient frames, one per edge.
]]
function Feel.vignette(color: Color3, seconds: number, strength: number?)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local gui = vignetteGui
	if gui == nil or gui.Parent == nil then
		local made = Instance.new("ScreenGui")
		made.Name = "FxVignette"
		made.IgnoreGuiInset = true
		made.ResetOnSpawn = false
		made.DisplayOrder = 39
		for _, side in { 0, 90, 180, 270 } do
			local edge = Instance.new("Frame")
			edge.BorderSizePixel = 0
			edge.AnchorPoint = Vector2.new(0.5, 0.5)
			edge.Position = UDim2.fromScale(0.5, 0.5)
			local vertical = side == 90 or side == 270
			edge.Size = if vertical then UDim2.fromScale(1, 1) else UDim2.fromScale(1, 1)
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = side
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.28, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			gradient.Parent = edge
			edge.BackgroundTransparency = 1
			edge.Parent = made
		end
		made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		vignetteGui = made
		gui = made
	end
	local strongest = 1 - math.clamp(strength or 0.55, 0, 1)
	for _, edge in (gui :: ScreenGui):GetChildren() do
		if edge:IsA("Frame") then
			edge.BackgroundColor3 = color
			edge.BackgroundTransparency = strongest
			TweenService:Create(edge, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			}):Play()
		end
	end
end

local function drawLines(now: number)
	local gui = linesGui
	if gui == nil then
		return
	end
	local on = now < linesUntil
	gui.Enabled = on
	if not on then
		return
	end
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local centre = size / 2
	local reach = size.Magnitude / 2
	local fade = math.clamp((linesUntil - now) / 0.15, 0, 1)
	for index, line in lines do
		local angle = line:GetAttribute("Angle") :: number
		local phase = line:GetAttribute("Phase") :: number
		local shown = index <= math.ceil(LINE_COUNT * (0.35 + 0.65 * linesStrength))
		-- each streak rushes outward and starts again, a different speed each
		local t = (now * (2.2 + phase) + phase) % 1
		local distance = reach * (0.42 + 0.55 * t)
		local length = reach * (0.12 + 0.18 * phase) * (0.6 + linesStrength)
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		local at = centre + direction * distance
		line.Visible = shown
		line.BackgroundColor3 = linesColor
		line.BackgroundTransparency = 1 - (0.25 + 0.5 * linesStrength) * fade * (1 - t * 0.6)
		line.Size = UDim2.fromOffset(length, 1 + math.floor(2 * phase + linesStrength))
		line.Position = UDim2.fromOffset(at.X, at.Y)
		line.Rotation = math.deg(angle)
	end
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
	drawLines(now)
	if not GuiService.ReducedMotionEnabled then
		-- the directional shake: thrown along the hit, springing back over about 0.3 s
		local age = now - alongFrom
		if age < 0.35 then
			local spring = math.exp(-age * 11) * math.cos(age * 38)
			camera.CFrame *= CFrame.new(along.X * spring, along.Y * spring, 0)
		end
		-- the dutch tilt: a roll about the view axis, easing level
		local tiltAge = now - tiltFrom
		if tiltAge < tiltSeconds then
			local ease = 1 - tiltAge / tiltSeconds
			camera.CFrame *= CFrame.Angles(0, 0, math.rad(tiltDegrees) * ease * ease)
		end
	end
	if not fovIdle(now) then
		punchAge += dt
		local punch = 1 - math.clamp((punchAge - PUNCH_HOLD) / PUNCH_EASE, 0, 1)
		local charge = if now <= chargeUntil
			then ((now - chargeFrom) / (chargeUntil - chargeFrom)) ^ 2
			else 1 - math.clamp((now - chargeUntil) / CHARGE_SNAP, 0, 1)
		local kickAge = now - kickFrom
		local kick = if kickAge < kickSeconds then math.min(kickAge / 0.04, 1) * (1 - kickAge / kickSeconds) ^ 2 else 0
		camera.FieldOfView = baseFov - PUNCH_FOV * punch + chargeWiden * charge - kickDegrees * kick
		fovTouched = true
	elseif fovTouched then
		camera.FieldOfView = baseFov -- both just ended: land exactly on the player's own view
		fovTouched = false
	end
end

function Feel.start()
	RunService:BindToRenderStep("FxFeel", Enum.RenderPriority.Camera.Value + 2, step) -- after the default camera
end

return Feel
