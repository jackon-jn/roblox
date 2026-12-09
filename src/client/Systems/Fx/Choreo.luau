--!strict
--[[
	Plays a choreographed move (fx kind "Choreo", Shared.Abilities.Choreo) on this client. On one clock (the
	server's `t0`):
	- this player's own body, if it is the caster or the victim, flies the path for its role (PlatformStand,
	  CFrame set every frame, handed back standing at the end);
	- the caster's own camera follows the move's shot keys (a takeover that is part of the move, never a
	  detached cutscene), eased in from the player's view and handed back exactly as it was;
	- the move's script (Fx/Showpieces/<Move>) places its props, effects, poses and sounds on its beats.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Path = require(ReplicatedStorage.Shared.Abilities.Choreo)

local Choreo = {}

export type ShotKey = { t: number, eye: Vector3, focus: Vector3, fov: number? }
export type Context = {
	fx: any,
	t0: number,
	age: () -> number,
	at: (seconds: number, callback: () -> ()) -> (),
	mine: (model: any) -> boolean,
	drive: (model: Model, path: Path.Path, seconds: number) -> (),
	shot: (keys: { ShotKey }, seconds: number) -> (),
}
export type Script = (context: Context) -> ()

local scripts: { [string]: Script } = {}

-- A move's script registers itself here (Fx/Showpieces/*.luau).
function Choreo.register(move: string, script: Script)
	scripts[move] = script
end

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

-- This player's own body flies `path` until `seconds` after t0, then stands where it ended.
local function driveOwn(model: Model, path: Path.Path, t0: number, seconds: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil then
		return
	end
	humanoid.PlatformStand = true
	humanoid.AutoRotate = false
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function()
		local age = serverNow() - t0
		if age >= seconds or root.Parent == nil or humanoid.Health <= 0 then
			connection:Disconnect()
			humanoid.PlatformStand = false
			humanoid.AutoRotate = true
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			local finish = Path.sample(path, seconds)
			-- stand up straight where the path ended, facing along it
			local look = finish.LookVector * Vector3.new(1, 0, 1)
			root.CFrame = CFrame.lookAlong(finish.Position, if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis)
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			return
		end
		root.CFrame = Path.sample(path, math.max(age, 0))
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
end

local blockParams = RaycastParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Exclude
blockParams.RespectCanCollide = true

-- Where the eye can sit on the line from `focus` to `eye` without being inside the world: a wall between them pulls
-- it in front of the wall. Bodies (anything with a Humanoid: the victim, dummies) never block the camera; pulling
-- in front of one put the eye inside it.
function Choreo.clearEye(focus: Vector3, eye: Vector3, ignore: { Instance }): Vector3
	local skip = table.clone(ignore)
	for _ = 1, 4 do
		blockParams.FilterDescendantsInstances = skip
		local blocked = workspace:Raycast(focus, eye - focus, blockParams)
		if blocked == nil then
			return eye
		end
		local model = blocked.Instance:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			table.insert(skip, model)
		else
			return blocked.Position + blocked.Normal * 0.8
		end
	end
	return eye
end

-- Other bodies the shot's eye passes close to would fill the screen: they turn see-through for the caster while
-- the eye is within NEAR studs of them. Returns the set now faded; pass it back each frame, and {} at the end.
local NEAR = 4
local nearParams = OverlapParams.new()
nearParams.FilterType = Enum.RaycastFilterType.Exclude
function Choreo.fadeNearBodies(eye: Vector3, caster: Instance?, faded: { [BasePart]: boolean }): { [BasePart]: boolean }
	local now: { [BasePart]: boolean } = {}
	nearParams.FilterDescendantsInstances = if caster then { caster } else {}
	for _, part in workspace:GetPartBoundsInRadius(eye, NEAR, nearParams) do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			now[part] = true
			part.LocalTransparencyModifier = 0.85
		end
	end
	for part in faded do
		if not now[part] then
			part.LocalTransparencyModifier = 0
		end
	end
	return now
end

-- The caster's camera follows `keys` (eye and focus, Catmull-Rom between keys) and hands the view back.
local BLEND_IN, BLEND_OUT = 0.15, 0.3
local function playShot(keys: { ShotKey }, t0: number, seconds: number)
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if camera == nil or root == nil or not root:IsA("BasePart") or #keys == 0 then
		return
	end
	local home = camera.CFrame - root.Position -- the player's own view, relative to their body
	local fov = camera.FieldOfView
	local eyes: Path.Path, focuses: Path.Path = {}, {}
	for _, key in keys do
		table.insert(eyes, { t = key.t, p = key.eye })
		table.insert(focuses, { t = key.t, p = key.focus })
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local function fovAt(age: number): number
		local before, after = keys[1], keys[#keys]
		for index = 1, #keys - 1 do
			if age < keys[index + 1].t then
				before, after = keys[index], keys[index + 1]
				break
			end
		end
		local a, b = before.fov or 70, after.fov or before.fov or 70
		local span = after.t - before.t
		local u = if span > 0 then math.clamp((age - before.t) / span, 0, 1) else 1
		return a + (b - a) * u
	end
	local name = `FxChoreoShot{t0}`
	local faded: { [BasePart]: boolean } = {}
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local age = serverNow() - t0
		local body = root.Position
		if age >= seconds or root.Parent == nil then
			RunService:UnbindFromRenderStep(name)
			for part in faded do
				part.LocalTransparencyModifier = 0
			end
			camera.CFrame = home + body
			camera.FieldOfView = fov
			camera.CameraType = Enum.CameraType.Custom
			return
		end
		local weight = math.min(math.max(age, 0) / BLEND_IN, 1, (seconds - age) / BLEND_OUT)
		weight = weight * weight * (3 - 2 * weight)
		local eye = Path.sample(eyes, age).Position
		local focus = Path.sample(focuses, age).Position
		-- never inside the world (Choreo.clearEye)
		local free = Choreo.clearEye(focus, eye, { character :: Instance, camera })
		if free ~= eye and (free - body).Magnitude < 4 then
			weight = 0 -- pulled in so far the eye would sit inside the caster: hold the player's own view
		end
		eye = free
		local shot = CFrame.lookAt(eye, focus)
		camera.CFrame = (home + body):Lerp(shot, weight)
		faded = Choreo.fadeNearBodies(camera.CFrame.Position, character, faded)
		camera.FieldOfView = fov + (fovAt(age) - fov) * weight
	end)
end

-- A camera shot that is part of a move, outside a full choreography (a Signature's big beat): the caster's
-- own screen only, from `t0` (server time) for `seconds`.
function Choreo.shot(keys: { ShotKey }, t0: number, seconds: number)
	playShot(keys, t0, seconds)
end

function Choreo.play(fx: any)
	local script = if type(fx.move) == "string" then scripts[fx.move] else nil
	if script == nil or type(fx.t0) ~= "number" then
		return
	end
	local t0: number = fx.t0
	local me = Players.LocalPlayer.Character
	local context: Context = {
		fx = fx,
		t0 = t0,
		age = function()
			return serverNow() - t0
		end,
		at = function(seconds: number, callback: () -> ())
			local wait = seconds - (serverNow() - t0)
			if wait <= 0 then
				task.spawn(callback)
			else
				task.delay(wait, callback)
			end
		end,
		mine = function(model: any): boolean
			return model ~= nil and model == me
		end,
		drive = function(model: Model, path: Path.Path, seconds: number)
			if model == me then
				driveOwn(model, path, t0, seconds)
			end
		end,
		shot = function(keys: { ShotKey }, seconds: number)
			if fx.caster == me then
				playShot(keys, t0, seconds)
			end
		end,
	}
	script(context)
end

return Choreo
