--!nocheck
-- Installs the character kit (docs/MVP-SPEC.md "Character looks") into the open place, in Edit mode, from a recipe
-- pasted between the [==[ ]==] markers by install_kit.py. Builds ReplicatedStorage.CharacterKit (Owner omivie):
--   Body/<Part>          15 untextured MeshParts with the blocky body's attachments (and their OriginalPosition)
--   Outfits/<id>/<Part>  SurfaceAppearance, AlphaMode Overlay, ColorMap = the outfit layer (skin transparent)
--   Pieces/<Name>        untextured MeshParts with Attach / Offset attributes (hair styles, signature pieces)
-- Replaces an existing kit. The recipe must carry mesh ids (resolve them in a local place: resolve_meshes.py).

local HttpService = game:GetService("HttpService")
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local R = HttpService:JSONDecode([==[RECIPE]==])

local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end

local function mesh(id, name)
	local part = AssetService:CreateMeshPartAsync(Content.fromUri(id))
	part.Name = name
	part.Anchored = true
	part.TextureID = ""
	part.Color = Color3.fromRGB(235, 235, 235)
	return part
end

local kit = Instance.new("Folder")
kit.Name = "CharacterKit"
kit:SetAttribute("Owner", "omivie")

local base = Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
local body = Instance.new("Folder")
body.Name = "Body"
for name, p in R.body do
	local part = mesh(p.mesh, name)
	local blocky = base:FindFirstChild(name)
	part.CanCollide, part.CanQuery, part.CanTouch = blocky.CanCollide, blocky.CanQuery, blocky.CanTouch
	local delta = v3(p.base_centre) - v3(p.centre)
	for _, child in blocky:GetChildren() do
		if child:IsA("Attachment") then
			local a = child:Clone()
			a.Position += delta
			local original = a:FindFirstChild("OriginalPosition")
			if original and original:IsA("Vector3Value") then
				original.Value += delta -- Humanoid scaling resets attachments to this
			end
			a.Parent = part
		end
	end
	part.CFrame = CFrame.new(v3(p.centre))
	part.Parent = body
end
base:Destroy()
body.Parent = kit

local outfits = Instance.new("Folder")
outfits.Name = "Outfits"
for id, layers in R.outfits do
	local folder = Instance.new("Folder")
	folder.Name = id
	for part, image in layers do
		local sa = Instance.new("SurfaceAppearance")
		sa.Name = part
		sa.AlphaMode = Enum.AlphaMode.Overlay
		sa.ColorMap = image
		sa.Parent = folder
	end
	folder.Parent = outfits
end
outfits.Parent = kit

local pieces = Instance.new("Folder")
pieces.Name = "Pieces"
for name, p in R.pieces do
	local part = mesh(p.mesh, name)
	part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, true
	part:SetAttribute("Attach", p.attach)
	part:SetAttribute("Offset", CFrame.new(v3(p.offset)))
	part.Parent = pieces
end
pieces.Parent = kit

local old = ReplicatedStorage:FindFirstChild("CharacterKit")
if old then
	old:Destroy()
end
kit.Parent = ReplicatedStorage
return `installed CharacterKit: {#body:GetChildren()} body parts, {#outfits:GetChildren()} outfits, {#pieces:GetChildren()} pieces`
