--!strict
-- Hit feel: camera shake (trauma model), a short field-of-view punch that stands in for hitstop (the client
-- cannot freeze server physics), and the white impact flash on a target. Local and cosmetic only.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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

local trauma = 0
local punchAge = math.huge
local baseFov = 70
local freeFlashes: { Highlight } = {}
local liveFlashes = 0
local impact: ColorCorrectionEffect? = nil
local impactAt = 0
local white: Frame? = nil

function Feel.shake(amount: number)
	trauma = math.min(1, trauma + amount)
end

function Feel.punch()
	local camera = workspace.CurrentCamera
	if camera and punchAge > PUNCH_HOLD + PUNCH_EASE then
		baseFov = camera.FieldOfView
	end
	punchAge = 0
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

--[[
	An impact frame for a reaction or a critical hit: the picture gains a little contrast and loses some colour
	for about three frames, then eases back. One post effect under the camera; off with Reduced Motion.
]]
function Feel.impactFrame()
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
	effect.Contrast, effect.Saturation, effect.Brightness = 0.3, -0.4, 0.03
	effect.Enabled = true
	local ease = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.05)
	TweenService:Create(effect, ease, { Contrast = 0, Saturation = 0, Brightness = 0 }):Play()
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
	if punchAge <= PUNCH_HOLD + PUNCH_EASE then
		punchAge += dt
		local left = 1 - math.clamp((punchAge - PUNCH_HOLD) / PUNCH_EASE, 0, 1)
		camera.FieldOfView = baseFov - PUNCH_FOV * left
	end
end

function Feel.start()
	RunService:BindToRenderStep("FxFeel", Enum.RenderPriority.Camera.Value + 1, step)
end

return Feel
