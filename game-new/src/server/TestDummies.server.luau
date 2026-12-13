--!strict
-- Studio only: three R15 dummies 25 studs in front of the spawn point (the way the spawn faces) to throw the fireball at, plus a SpawnLocation
-- and a baseplate when the place has none. A dummy that dies comes back after a few seconds.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local DUMMY_TAG = "FireballTarget"
local DISTANCE = 25 -- studs in front of the spawn
local SPACING = 8
local HEALTH = 500
local RESPAWN_SECONDS = 3

local function findSpawn(): SpawnLocation
	for _, item in workspace:GetDescendants() do
		if item:IsA("SpawnLocation") then
			return item
		end
	end
	local spawnPoint = Instance.new("SpawnLocation")
	spawnPoint.Anchored = true
	spawnPoint.Size = Vector3.new(6, 1, 6)
	spawnPoint.Position = Vector3.new(0, 0.5, 0)
	spawnPoint.Parent = workspace
	return spawnPoint
end

local function ensureBaseplate()
	if workspace:FindFirstChild("Baseplate") then
		return
	end
	local baseplate = Instance.new("Part")
	baseplate.Name = "Baseplate"
	baseplate.Anchored = true
	baseplate.Size = Vector3.new(512, 4, 512)
	baseplate.Position = Vector3.new(0, -2, 0)
	baseplate.Color = Color3.fromRGB(99, 95, 98)
	baseplate.Material = Enum.Material.Slate
	baseplate.TopSurface = Enum.SurfaceType.Smooth
	baseplate.Parent = workspace
end

local function spawnDummy(frame: CFrame, name: string)
	local rig =
		Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	rig.Name = name
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = HEALTH
	humanoid.Health = HEALTH
	humanoid.WalkSpeed = 0
	rig:PivotTo(frame)
	rig.Parent = workspace
	-- server-owned, so the server's Physics-state shove moves it (a nearby client would otherwise own it)
	if rig.PrimaryPart then
		rig.PrimaryPart:SetNetworkOwner(nil)
	end
	CollectionService:AddTag(rig, DUMMY_TAG)
	humanoid.Died:Connect(function()
		task.wait(RESPAWN_SECONDS)
		rig:Destroy()
		spawnDummy(frame, name)
	end)
end

ensureBaseplate()
local spawnPoint = findSpawn()
local forward = (spawnPoint.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
local sideways = forward:Cross(Vector3.yAxis)
local centre = spawnPoint.Position + Vector3.new(0, spawnPoint.Size.Y / 2 + 3, 0) + forward * DISTANCE
for index = -1, 1 do
	local at = centre + sideways * (index * SPACING)
	task.spawn(
		spawnDummy,
		CFrame.lookAt(at, Vector3.new(spawnPoint.Position.X, at.Y, spawnPoint.Position.Z)),
		`Dummy{index + 2}`
	)
end
