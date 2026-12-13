--!strict
-- Screen feel for the fireball, trimmed from the old game's Fx/Feel and Choreo: camera shake, a zoom kick, a dutch
-- tilt, a shake along a direction, speed lines, a vignette, a soft impact frame, and the caster's camera shot (which
-- saves the player's view and hands it back exactly). Everything works on the player's own camera. Local only; Reduced
-- Motion turns the screen effects off.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Feel = {}

local TRAUMA_DECAY = 4 -- per second
local TRAUMA_MAX = 1.6 -- above 1 is a heavy quake (the shake grows with trauma squared)
local MAX_ANGLE = math.rad(1.6)
local MAX_OFFSET = 0.35 -- studs
local LINE_COUNT = 30
local IMPACT_GAP = 0.4 -- seconds before the next impact frame may show
local EYE_FADE = 4 -- the caster's own body fades out within this many studs of a shot's eye
local CLEAR_EYE_MARGIN = 0.5 -- studs a shot's eye keeps from a wall

local trauma = 0
local baseFov = 70
local kickDegrees, kickFrom, kickSeconds = 0, 0, 0 -- zoom kick: narrower by kickDegrees, easing back
local kicking = false
local tiltDegrees, tiltFrom, tiltSeconds = 0, 0, 0 -- dutch roll, easing back
local along = Vector2.zero -- directional shake in screen axes (studs), a damped spring
local alongFrom = -1
local lines: { Frame } = {}
local linesGui: ScreenGui? = nil
local linesUntil, linesStrength, linesColor = 0, 0, Color3.new(1, 1, 1)
local vignetteGui: ScreenGui? = nil
local impactEffect: ColorCorrectionEffect? = nil
local impactAt = 0
local shooting = false

local function reduced(): boolean
	return GuiService.ReducedMotionEnabled
end

-- Adds shake: 0.3-0.55 is a light hit, 1 a strong one, up to 1.6 a heavy quake.
function Feel.shake(amount: number)
	trauma = math.min(TRAUMA_MAX, trauma + amount)
end

-- Zoom kick: the view narrows by `degrees` almost at once, then eases back over `seconds`.
function Feel.zoomKick(degrees: number, seconds: number)
	local camera = workspace.CurrentCamera
	if camera == nil or reduced() or shooting then
		return
	end
	if not kicking then
		baseFov = camera.FieldOfView
	end
	kicking = true
	kickDegrees, kickFrom, kickSeconds = degrees, os.clock(), math.max(seconds, 0.05)
end

-- Dutch tilt: the view rolls `degrees` (sign = side), easing level over `seconds`.
function Feel.tilt(degrees: number, seconds: number)
	if reduced() then
		return
	end
	tiltDegrees, tiltFrom, tiltSeconds = degrees, os.clock(), math.max(seconds, 0.05)
end

-- A shake that throws the view along `direction` (world) and springs back.
function Feel.shakeAlong(direction: Vector3, amount: number)
	local camera = workspace.CurrentCamera
	if camera == nil or reduced() or direction.Magnitude < 1e-3 then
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
	made.Name = "FireballSpeedLines"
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

-- Speed lines: thin streaks rushing out from the screen centre for `seconds`; `strength` 0..1.
function Feel.speedLines(seconds: number, strength: number, color: Color3?)
	if reduced() then
		return
	end
	linesLayer()
	linesUntil = math.max(linesUntil, os.clock() + seconds)
	linesStrength = math.clamp(strength, 0, 1)
	linesColor = color or Color3.new(1, 1, 1)
end

-- Vignette: the screen's edges darken toward `color` and clear over `seconds`.
function Feel.vignette(color: Color3, seconds: number, strength: number)
	if reduced() then
		return
	end
	local gui = vignetteGui
	if gui == nil or gui.Parent == nil then
		local made = Instance.new("ScreenGui")
		made.Name = "FireballVignette"
		made.IgnoreGuiInset = true
		made.ResetOnSpawn = false
		made.DisplayOrder = 39
		for _, side in { 0, 90, 180, 270 } do
			local edge = Instance.new("Frame")
			edge.BorderSizePixel = 0
			edge.AnchorPoint = Vector2.new(0.5, 0.5)
			edge.Position = UDim2.fromScale(0.5, 0.5)
			edge.Size = UDim2.fromScale(1, 1)
			edge.BackgroundTransparency = 1
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = side
			gradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.28, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			gradient.Parent = edge
			edge.Parent = made
		end
		made.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		vignetteGui = made
		gui = made
	end
	for _, edge in (gui :: ScreenGui):GetChildren() do
		if edge:IsA("Frame") then
			edge.BackgroundColor3 = color
			edge.BackgroundTransparency = 1 - math.clamp(strength, 0, 1)
			TweenService:Create(edge, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
			}):Play()
		end
	end
end

-- A soft impact frame: a little contrast for about three frames.
function Feel.impactFrame()
	local camera = workspace.CurrentCamera
	local now = os.clock()
	if camera == nil or reduced() or now - impactAt < IMPACT_GAP then
		return
	end
	impactAt = now
	local existing = impactEffect
	local effect = if existing and existing.Parent == camera then existing else Instance.new("ColorCorrectionEffect")
	effect.Name = "FireballImpactFrame"
	effect.Parent = camera
	impactEffect = effect
	effect.Contrast, effect.Saturation, effect.Brightness = 0.3, -0.4, 0.03
	TweenService:Create(effect, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.05), {
		Contrast = 0,
		Saturation = 0,
		Brightness = 0,
	}):Play()
end

-- The caster's camera shot --------------------------------------------------------------------------------------------------

export type ShotKey = { t: number, eye: Vector3, focus: Vector3, fov: number }

-- Characters and dummies never count as walls for a shot.
local function bodiesToIgnore(): { Instance }
	local list: { Instance } = CollectionService:GetTagged("FireballTarget")
	table.insert(list, workspace.CurrentCamera)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Pulls the eye in front of a wall between the focus and the eye.
local function clearEye(eye: Vector3, focus: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = bodiesToIgnore()
	local result = workspace:Raycast(focus, eye - focus, params)
	if result == nil then
		return eye
	end
	local back = (focus - eye).Unit * CLEAR_EYE_MARGIN
	return result.Position + back
end

local function sample(keys: { ShotKey }, age: number): (Vector3, Vector3, number)
	local last = keys[#keys]
	if age >= last.t then
		return last.eye, last.focus, last.fov
	end
	for index = 2, #keys do
		local b = keys[index]
		if age < b.t then
			local a = keys[index - 1]
			local u = math.clamp((age - a.t) / math.max(b.t - a.t, 1e-3), 0, 1)
			u = u * u * (3 - 2 * u)
			return a.eye:Lerp(b.eye, u), a.focus:Lerp(b.focus, u), a.fov + (b.fov - a.fov) * u
		end
	end
	return last.eye, last.focus, last.fov
end

--[[
	Takes the caster's camera for `seconds`, flying through `keys` (times from 0). The view the player had (the
	camera type, the field of view and the camera's place relative to the caster's root) is handed back at the end, or
	at once if the caster goes away. The eye keeps clear of walls and the caster's body fades out near it.
]]
function Feel.shot(character: Model, keys: { ShotKey }, seconds: number)
	local camera = workspace.CurrentCamera
	local root = character.PrimaryPart
	if camera == nil or root == nil or shooting or reduced() then
		return
	end
	shooting = true
	local savedType, savedFov = camera.CameraType, camera.FieldOfView
	local home = root.CFrame:ToObjectSpace(camera.CFrame)
	local startedAt = os.clock()
	local name = "FireballShot"
	camera.CameraType = Enum.CameraType.Scriptable
	local function fadeBody(amount: number)
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = amount
			end
		end
	end
	local function finish()
		RunService:UnbindFromRenderStep(name)
		shooting = false
		fadeBody(0)
		camera.FieldOfView = savedFov
		if root.Parent then
			camera.CFrame = root.CFrame * home
		end
		camera.CameraType = savedType
	end
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local age = os.clock() - startedAt
		if age >= seconds or root.Parent == nil then
			finish()
			return
		end
		local eye, focus, fov = sample(keys, age)
		eye = clearEye(eye, focus)
		camera.CFrame = CFrame.lookAt(eye, focus)
		camera.FieldOfView = fov
		fadeBody(1 - math.clamp((eye - root.Position).Magnitude / EYE_FADE, 0, 1))
	end)
end

-- The frame loop -----------------------------------------------------------------------------------------------------------------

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
		-- each streak rushes outward and starts again, a different speed each
		local t = (now * (2.2 + phase) + phase) % 1
		local distance = reach * (0.42 + 0.55 * t)
		local length = reach * (0.12 + 0.18 * phase) * (0.6 + linesStrength)
		local at = centre + Vector2.new(math.cos(angle), math.sin(angle)) * distance
		line.Visible = index <= math.ceil(LINE_COUNT * (0.35 + 0.65 * linesStrength))
		line.BackgroundColor3 = linesColor
		line.BackgroundTransparency = 1 - (0.25 + 0.5 * linesStrength) * fade * (1 - t * 0.6)
		line.Size = UDim2.fromOffset(length, 1 + math.floor(2 * phase + linesStrength))
		line.Position = UDim2.fromOffset(at.X, at.Y)
		line.Rotation = math.deg(angle)
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local now = os.clock()
	drawLines(now)
	if reduced() then
		return
	end
	if trauma > 0 then
		trauma = math.max(0, trauma - TRAUMA_DECAY * dt)
		-- the default camera rebuilds its CFrame every frame, so this offset never piles up
		if camera.CameraType == Enum.CameraType.Custom then
			local power = trauma * trauma
			local t = now * 28
			camera.CFrame *= CFrame.new(math.noise(t, 1) * MAX_OFFSET * power, math.noise(t, 2) * MAX_OFFSET * power, 0) * CFrame.Angles(
				math.noise(t, 3) * MAX_ANGLE * power,
				math.noise(t, 4) * MAX_ANGLE * power,
				math.noise(t, 5) * MAX_ANGLE * power
			)
		end
	end
	local age = now - alongFrom
	if age < 0.35 then
		local spring = math.exp(-age * 11) * math.cos(age * 38)
		camera.CFrame *= CFrame.new(along.X * spring, along.Y * spring, 0)
	end
	local tiltAge = now - tiltFrom
	if tiltAge < tiltSeconds then
		local ease = 1 - tiltAge / tiltSeconds
		camera.CFrame *= CFrame.Angles(0, 0, math.rad(tiltDegrees) * ease * ease)
	end
	if kicking and not shooting then
		local kickAge = now - kickFrom
		if kickAge < kickSeconds then
			local kick = math.min(kickAge / 0.04, 1) * (1 - kickAge / kickSeconds) ^ 2
			camera.FieldOfView = baseFov - kickDegrees * kick
		else
			camera.FieldOfView = baseFov -- land exactly on the player's own view
			kicking = false
		end
	end
end

function Feel.start()
	RunService:BindToRenderStep("FireballFeel", Enum.RenderPriority.Camera.Value + 2, step) -- after the default camera
end

return Feel
