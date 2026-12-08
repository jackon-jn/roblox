--!nocheck
-- Installs a Blender-built affinity look from a recipe (tools/looks/<name>.json) into the open place, in Edit mode.
-- Run through tools/looks/install.py, which pastes the recipe between the [==[ ]==] markers below.
-- Makes ServerStorage.AffinityModels.<name>: 15 MeshParts (a painted TextureID per part, or shared SurfaceAppearance
-- maps) with the blocky body's
-- attachments (moved by the difference between the blocky part's centre and the mesh's centre), plus
-- ServerStorage.AffinityExtras.<extrasFolder>: the extra meshes with Attach / Offset attributes (Avatar welds them).
-- Replaces an existing model of the same name. Needs Studio's plugin rights (SurfaceAppearance maps, CreateMeshPartAsync).

local HttpService = game:GetService("HttpService")
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local R = HttpService:JSONDecode([==[RECIPE]==])

local function folderIn(parent, name)
	local f = parent:FindFirstChild(name)
	if f == nil then
		f = Instance.new("Folder")
		f.Name = name
		f:SetAttribute("Owner", "omivie")
		f.Parent = parent
	end
	return f
end

local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end

local function maps(part, m)
	local sa = Instance.new("SurfaceAppearance")
	sa.ColorMap = m.color
	sa.NormalMap = m.normal
	sa.RoughnessMap = m.roughness
	sa.MetalnessMap = m.metalness
	sa.Parent = part
end

-- Mesh ids by MeshPart name, read from uploaded Model assets (a recipe may name models instead of meshes).
local meshIds = {}
for _, modelId in { R.bodyModel, R.extrasModel } do
	if modelId then
		local model = game:GetService("InsertService"):LoadAsset(tonumber(string.match(modelId, "%d+")))
		for _, d in model:GetDescendants() do
			if d:IsA("MeshPart") then
				meshIds[d.Name] = d.MeshId
			end
		end
		model:Destroy()
	end
end

local function mesh(id, name)
	local part = AssetService:CreateMeshPartAsync(Content.fromUri(id))
	part.Name = name
	part.Anchored = true
	return part
end

local models = folderIn(ServerStorage, "AffinityModels")
local extrasRoot = folderIn(ServerStorage, "AffinityExtras")
local base = Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)

local model = Instance.new("Folder")
model.Name = R.name
for name, p in R.body do
	local part = mesh(p.mesh or meshIds[name], name)
	local blocky = base:FindFirstChild(name)
	part.CanCollide = blocky.CanCollide
	part.CanQuery = blocky.CanQuery
	part.CanTouch = blocky.CanTouch
	local delta = v3(p.base_centre) - v3(p.centre) -- the joints stay where the blocky body has them
	for _, child in blocky:GetChildren() do
		if child:IsA("Attachment") then
			local a = child:Clone()
			a.Position += delta
			-- Humanoid body scaling resets attachments to this stored value: move it too, or the joints snap back
			local original = a:FindFirstChild("OriginalPosition")
			if original and original:IsA("Vector3Value") then
				original.Value += delta
			end
			a.Parent = part
		end
	end
	if p.texture then
		part.TextureID = p.texture -- painted per-part texture (tools/looks/paint_parts.py)
	else
		maps(part, R.maps.body)
	end
	part.CFrame = CFrame.new(v3(p.centre))
	part.Parent = model
end
local listed = {}
local extras = Instance.new("Folder")
extras.Name = R.extrasFolder
for name, e in R.extras do
	local part = mesh(e.mesh or meshIds[name], name)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part:SetAttribute("Attach", e.attach)
	part:SetAttribute("Offset", CFrame.new(v3(e.offset)))
	if e.neon then
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(255, 40, 55)
	elseif R.extrasTexture then
		part.TextureID = R.extrasTexture
	else
		maps(part, R.maps.extras)
	end
	part.Parent = extras
	table.insert(listed, `{R.extrasFolder}.{name}`)
end
table.sort(listed)
model:SetAttribute("Extras", table.concat(listed, ","))
model:SetAttribute("CatalogHair", R.catalogHair) -- Marketplace hair the Avatar system puts on (nil = none)
base:Destroy()

local old = models:FindFirstChild(R.name)
if old then
	old:Destroy()
end
model.Parent = models
local oldExtras = extrasRoot:FindFirstChild(R.extrasFolder)
if oldExtras then
	oldExtras:Destroy()
end
extras.Parent = extrasRoot
return `installed {R.name}: {#model:GetChildren()} body parts, extras {model:GetAttribute("Extras")}`
