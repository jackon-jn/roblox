--!strict
--[[
	Sky Strike's aim from the sky, on the caster's own screen only. While the caster hangs in the air the camera
	eases up into a straight-down view over them; the strike zone (how far the dive reaches) lies on the ground as
	a pale disc, and the circle follows the mouse (on touch: the last finger, else the screen centre), held inside
	the zone. Pressing the technique again, or clicking, dives at
	the circle (Hud sends the recast through SkyAim.fire); at the end of the hover it dives by itself.
	The camera is taken over (Scriptable) for the aim: the default camera reads its own last angle each frame, so
	leaving it running would keep the view pointing down afterwards. The player's view (relative to their body) is
	saved at the start and handed back exactly when the view has eased back.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Pool = require(script.Parent.Pool)
local Space = require(script.Parent.Space)

local SkyAim = {}

local BLEND = 0.3 -- seconds to ease into the view, and back out after the dive (also with Reduced Motion: the
-- view is how the ability is aimed)
local HEIGHT = 35 -- studs above the caster, looking straight down: the whole strike zone fits on screen
local FOV = 70

type Aim = {
	technique: string,
	root: BasePart,
	look: Vector3,
	reach: number,
	radius: number,
	started: number,
	ends: number,
	fired: number?, -- when the dive was sent (the view then eases back)
	point: Vector3,
	floor: number, -- the ground height under the caster when they took off
	zone: Part,
	home: CFrame, -- the player's camera at the start, relative to the caster's position (rotation kept)
	fov: number,
	parts: { Part },
}

local aim: Aim? = nil
local touchAt: Vector2? = nil
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

-- Sends the recast for `technique` (set by Hud, which knows the slot).
SkyAim.fire = nil :: ((technique: string) -> ())?

--[[
	Starts the aim for the local caster: after `rise` seconds of launch, `seconds` of hover. `reach`: how far (flat)
	the dive can land; `radius`: the slam's size (the circle's).
]]
function SkyAim.aim(technique: string, root: BasePart, rise: number, seconds: number, reach: number, radius: number)
	local running = aim
	if running and running.technique == technique and running.fired == nil and os.clock() - running.started < 1 then
		return -- this client already started it on the key press (prediction); the server's echo changes nothing
	end
	SkyAim.stop()
	local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local camera = workspace.CurrentCamera
	if camera then
		local cameraFlat = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if cameraFlat.Magnitude > 0.1 then
			flat = cameraFlat -- keep the player's own heading: up on the screen stays forward
		end
	end
	local parts = {}
	for index, size in { 1, 0.18 } do
		local disc = Pool.part(if index == 1 then "SkyAimRing" else "SkyAimDot")
		disc.Shape = Enum.PartType.Cylinder
		disc.Material = Enum.Material.Neon
		disc.Color = if index == 1 then Color3.fromRGB(235, 250, 255) else Color3.fromRGB(255, 255, 255)
		disc.Transparency = if index == 1 then 0.55 else 0.1
		disc:SetAttribute("Share", size)
		table.insert(parts, disc)
	end
	local line = Pool.part("SkyAimLine")
	line.Material = Enum.Material.Neon
	line.Color = Color3.fromRGB(235, 250, 255)
	line.Transparency = 0.6
	table.insert(parts, line)
	local home = if camera then camera.CFrame - root.Position else CFrame.new(0, 8, 14)
	local fov = if camera then camera.FieldOfView else FOV
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local ground = Space.ground(root.Position)
	local zone = Pool.part("SkyAimZone")
	zone.Shape = Enum.PartType.Cylinder
	zone.Material = Enum.Material.Neon
	zone.Color = Color3.fromRGB(150, 220, 255)
	zone.Transparency = 0.86
	zone.Size = Vector3.new(0.1, reach * 2, reach * 2)
	zone.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	table.insert(parts, zone)
	local now = os.clock()
	aim = {
		technique = technique,
		root = root,
		look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis,
		reach = reach,
		radius = radius,
		started = now,
		ends = now + rise + seconds - 0.1,
		fired = nil,
		point = ground,
		floor = ground.Y,
		zone = zone,
		home = home,
		fov = fov,
		parts = parts,
	}
end

-- The technique being aimed, while the circle is up.
function SkyAim.technique(): string?
	local current = aim
	return if current and current.fired == nil then current.technique else nil
end

-- Where the circle is, while it is up (Hud sends this as the recast's aim).
function SkyAim.point(): Vector3?
	local current = aim
	return if current and current.fired == nil then current.point else nil
end

-- The dive was sent: the circle goes, the view eases back.
function SkyAim.dived()
	local current = aim
	if current and current.fired == nil then
		current.fired = os.clock()
		for _, part in current.parts do
			part:Destroy()
		end
		current.parts = {}
	end
end

function SkyAim.stop()
	local current = aim
	aim = nil
	if current then
		for _, part in current.parts do
			part:Destroy()
		end
		local camera = workspace.CurrentCamera
		if camera and camera.CameraType == Enum.CameraType.Scriptable then
			-- hand the player's own view back exactly as it was
			camera.CFrame = current.home + current.root.Position
			camera.FieldOfView = current.fov
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

-- Where the pointer points on the ground, held inside the strike zone. The pointer's ray is met with the ground's
-- height first (so a pointer off the zone, at the sky or past the edge, still gives a point on its edge), then
-- the real ground is found straight below that point from the caster's height.
local function pointer(current: Aim, camera: Camera): Vector3
	local screen = if UserInputService.MouseEnabled
		then UserInputService:GetMouseLocation()
		else touchAt or camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local root = current.root.Position
	local flat = Vector3.new(root.X, current.floor, root.Z)
	local at = flat
	if ray.Direction.Y < -0.05 then
		at = ray.Origin + ray.Direction * ((current.floor - ray.Origin.Y) / ray.Direction.Y)
	end
	local offset = (at - flat) * Vector3.new(1, 0, 1)
	if offset.Magnitude > current.reach then
		offset = offset.Unit * current.reach
	end
	params.FilterDescendantsInstances = { Players.LocalPlayer.Character :: Instance, camera, Pool.folder() }
	local column = Vector3.new(root.X + offset.X, root.Y, root.Z + offset.Z)
	local hit = workspace:Raycast(column, Vector3.new(0, -(root.Y - current.floor + 60), 0), params)
	return if hit then hit.Position else Vector3.new(column.X, current.floor, column.Z)
end

local function step()
	local current = aim
	local camera = workspace.CurrentCamera
	if current == nil or camera == nil then
		return
	end
	local now = os.clock()
	local root = current.root
	if root.Parent == nil then
		SkyAim.stop()
		return
	end
	if current.fired == nil and now >= current.ends then
		-- the hover is over: dive at the circle as it is
		local fire = SkyAim.fire
		if fire then
			fire(current.technique)
		end
		SkyAim.dived()
	end
	-- the view: in over BLEND, held while aiming, out over BLEND after the dive
	local weight = math.min((now - current.started) / BLEND, 1)
	if current.fired then
		weight = math.min(weight, 1 - (now - current.fired) / BLEND)
		if weight <= 0 then
			SkyAim.stop()
			return
		end
	end
	weight = weight * weight * (3 - 2 * weight)
	-- straight down, the caster's forward at the top of the screen, eased from and back to the player's own view
	local eye = root.Position + Vector3.new(0, HEIGHT, 0)
	local home = current.home + root.Position
	camera.CFrame = home:Lerp(CFrame.lookAt(eye, eye - Vector3.new(0, 10, 0), current.look), weight)
	camera.FieldOfView = current.fov + (FOV - current.fov) * weight
	if current.fired then
		return
	end
	-- the mouse is free while aiming (Shift Lock would pin it to the centre)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	current.point = pointer(current, camera)
	local throb = 1 + 0.06 * math.sin(now * 10)
	current.zone.CFrame = CFrame.new(Vector3.new(root.Position.X, current.floor + 0.1, root.Position.Z))
		* CFrame.Angles(0, 0, math.pi / 2)
	for _, part in current.parts do
		local share = part:GetAttribute("Share")
		if part == current.zone then
			continue
		elseif type(share) == "number" then
			local size = current.radius * 2 * share * throb
			part.Size = Vector3.new(0.12, size, size)
			part.CFrame = CFrame.new(current.point + Vector3.new(0, 0.15 + share * 0.05, 0))
				* CFrame.Angles(0, 0, math.pi / 2)
		else
			-- a faint line from the caster down to the circle: where the dive will go
			local from = root.Position
			local length = (current.point - from).Magnitude
			part.Size = Vector3.new(0.15, 0.15, length)
			part.CFrame = CFrame.lookAt(from:Lerp(current.point, 0.5), current.point)
		end
	end
end

function SkyAim.start()
	-- after the default camera and Feel's shake (Camera + 2), so the aim view is what the player sees
	RunService:BindToRenderStep("FxSkyAim", Enum.RenderPriority.Camera.Value + 3, step)
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed then
			return -- a tap on a button (the technique's own) is not an aim
		end
		touchAt = Vector2.new(input.Position.X, input.Position.Y)
	end)
	UserInputService.TouchMoved:Connect(function(input, processed)
		if processed then
			return
		end
		touchAt = Vector2.new(input.Position.X, input.Position.Y)
	end)
end

return SkyAim
