--!strict
-- Short cinematic camera shots for the local player's own big moves (caster's camera only; nobody else's view is
-- taken). A shot blends from the player's camera into an angle built around the subject, holds, and blends back.
-- The default camera keeps running underneath, so the view lands back exactly where the player left it.
-- Off with Reduced Motion.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Cine = {}

local BLEND_IN = 0.08
local BLEND_OUT = 0.2

export type Shot = "slam" | "side" | "push" | "orbit"

type Running = {
	shot: Shot,
	subject: BasePart,
	look: Vector3, -- the subject's facing when the shot started (flat)
	started: number,
	seconds: number,
	fov: number,
	floor: number, -- the ground height under the subject when the shot began: the eye never goes below it
}

local running: Running? = nil
local baseFov: number? = nil

--[[
	Plays `shot` around `subject` for `seconds`. A new shot replaces the one playing.
]]
function Cine.play(shot: Shot, subject: BasePart, seconds: number)
	local camera = workspace.CurrentCamera
	if camera == nil or GuiService.ReducedMotionEnabled or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local flat = subject.CFrame.LookVector * Vector3.new(1, 0, 1)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { subject.Parent :: Instance, camera }
	local below = workspace:Raycast(subject.Position, Vector3.new(0, -200, 0), params)
	running = {
		shot = shot,
		subject = subject,
		look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis,
		started = os.clock(),
		seconds = seconds,
		fov = baseFov or camera.FieldOfView,
		floor = if below then below.Position.Y else subject.Position.Y - 3,
	}
	baseFov = baseFov or camera.FieldOfView
end

function Cine.isPlaying(): boolean
	return running ~= nil
end

-- The shot's camera at progress t (0..1).
local function framing(shot: Running, t: number): (CFrame, number)
	local at = shot.subject.Position
	local look = shot.look
	local right = look:Cross(Vector3.yAxis)
	if shot.shot == "slam" then
		-- low side angle looking up at the dive, then down at the crater, lens tightening
		local eye = at + right * 13 - look * 3 + Vector3.new(0, 1.5 - 3 * t, 0)
		return CFrame.lookAt(eye, at + Vector3.new(0, -2 * t, 0)), 78 - 18 * t
	elseif shot.shot == "side" then
		-- a hard cut to the side of the line the move travels along
		local eye = at + right * 16 + look * 4 + Vector3.new(0, 4, 0)
		return CFrame.lookAt(eye, at + look * 6), 70
	elseif shot.shot == "push" then
		-- in front of the face, pushing in (a transformation)
		local eye = at + look * (9 - 4 * t) + Vector3.new(0, 1.2, 0)
		return CFrame.lookAt(eye, at + Vector3.new(0, 1, 0)), 60
	end
	-- orbit: a half turn around the subject
	local angle = math.pi * (0.25 + 0.5 * t)
	local offset = (look * math.cos(angle) + right * math.sin(angle)) * 14 + Vector3.new(0, 5, 0)
	return CFrame.lookAt(at + offset, at + Vector3.new(0, 1, 0)), 70
end

local function step()
	local shot = running
	local camera = workspace.CurrentCamera
	if shot == nil or camera == nil then
		return
	end
	local age = os.clock() - shot.started
	if age >= shot.seconds or shot.subject.Parent == nil then
		running = nil
		camera.FieldOfView = shot.fov
		baseFov = nil
		return
	end
	local weight = math.min(age / BLEND_IN, 1, (shot.seconds - age) / BLEND_OUT)
	weight = weight * weight * (3 - 2 * weight)
	local cframe, fov = framing(shot, age / shot.seconds)
	local lowest = shot.floor + 2.5
	if cframe.Position.Y < lowest then
		cframe = cframe + Vector3.new(0, lowest - cframe.Position.Y, 0)
	end
	camera.CFrame = camera.CFrame:Lerp(cframe, weight)
	camera.FieldOfView = shot.fov + (fov - shot.fov) * weight
end

function Cine.start()
	-- after the default camera, before Feel's shake (Camera + 2), so shake still plays on top of a shot
	RunService:BindToRenderStep("FxCine", Enum.RenderPriority.Camera.Value + 1, step)
end

return Cine
