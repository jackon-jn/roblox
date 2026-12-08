--!strict
-- Where effects go: the floor under a point (bodies and effects ignored) and what it is made of, a caster's
-- hands, and CFrames that point an emitter along a direction. Shared by the generic effects (init) and the
-- per-technique signatures.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Space = {}

local ENEMY_TAG = "Enemy"
local GROUND_LIFT = 0.15 -- flat ground effects sit just above the floor
local DEFAULT_ROCK = Color3.fromRGB(120, 108, 96)

export type Floor = { position: Vector3, normal: Vector3, color: Color3, material: Enum.Material }

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
local filterAt = 0

local function cast(position: Vector3, depth: number): RaycastResult?
	local now = os.clock()
	if now - filterAt > 0.5 then
		filterAt = now
		local ignore: { Instance } = CollectionService:GetTagged(ENEMY_TAG)
		table.insert(ignore, workspace.CurrentCamera)
		table.insert(ignore, workspace:FindFirstChild("CombatEntities"))
		for _, player in Players:GetPlayers() do
			table.insert(ignore, player.Character)
		end
		params.FilterDescendantsInstances = ignore
	end
	return workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -depth, 0), params)
end

-- A CFrame at `position` whose up axis is `direction` (emitters send their particles along up).
function Space.facing(position: Vector3, direction: Vector3): CFrame
	local hint = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAlong(position, direction, hint) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- The floor under a point, just lifted, so rings lie on the ground and not on a head or a field disc.
function Space.ground(position: Vector3): Vector3
	local result = cast(position, 14)
	return (if result then result.Position else position) + Vector3.new(0, GROUND_LIFT, 0)
end

-- The floor under a point and what it is made of (rocks thrown from it take its colour), or nil over a void.
function Space.floor(position: Vector3): Floor?
	local hit = cast(position + Vector3.new(0, 2, 0), 18)
	if hit == nil then
		return nil
	end
	local color = DEFAULT_ROCK
	local instance = hit.Instance
	if instance:IsA("Terrain") then
		local ok, terrainColor = pcall(instance.GetMaterialColor, instance, hit.Material)
		color = if ok then terrainColor else DEFAULT_ROCK
	elseif instance:IsA("BasePart") then
		color = instance.Color
	end
	local material = if hit.Material == Enum.Material.Air or hit.Material == Enum.Material.Water
		then Enum.Material.Slate
		else hit.Material
	return { position = hit.Position, normal = hit.Normal, color = color, material = material }
end

function Space.hand(caster: Model, twoHanded: boolean): Vector3?
	local right = caster:FindFirstChild("RightHand")
	local left = caster:FindFirstChild("LeftHand")
	if right and right:IsA("BasePart") then
		if twoHanded and left and left:IsA("BasePart") then
			return (right.Position + left.Position) / 2
		end
		return right.Position
	end
	local root = caster.PrimaryPart
	return if root then root.Position else nil
end

-- Characters and enemies whose root is within `range` studs of `position` (for silhouettes and reactions).
function Space.bodiesNear(position: Vector3, range: number): { Model }
	local found: { Model } = {}
	local candidates: { Instance } = CollectionService:GetTagged(ENEMY_TAG)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(candidates, player.Character)
		end
	end
	for _, model in candidates do
		local root = if model:IsA("Model") then model.PrimaryPart else nil
		if root and (root.Position - position).Magnitude <= range then
			table.insert(found, model :: Model)
		end
	end
	return found
end

-- True if the local player's character is within `range` studs of `position`.
function Space.nearMe(position: Vector3, range: number): boolean
	local character = Players.LocalPlayer.Character
	local root = if character then character.PrimaryPart else nil
	return root ~= nil and (root.Position - position).Magnitude <= range
end

return Space
