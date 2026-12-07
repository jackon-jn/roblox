-- Rebuilds affinity models from recipes in any place. Run with Studio MCP execute_luau in Edit mode;
-- build.py fills in RECIPES_JSON (a JSON array of recipes/<Name>.json contents) and TARGET.
-- Makes ServerStorage.<TARGET>.<Name> (a Folder of the 15 MeshParts, laid out in T-pose around the origin)
-- and any missing ServerStorage.AffinityExtras.<Family>.<Piece>.
local RECIPES_JSON = [==[[]]==]
local TARGET = "AffinityModels"

local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local function folder(parent: Instance, name: string): Instance
	local f = parent:FindFirstChild(name) or Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function meshPart(entry): MeshPart
	local part = AssetService:CreateMeshPartAsync(Content.fromUri(entry.MeshId))
	part.Name = entry.Name
	part.Size = Vector3.new(table.unpack(entry.Size))
	part.TextureID = entry.TextureID
	part.CanCollide = false
	local sa = entry.SurfaceAppearance
	if sa then
		local surface = Instance.new("SurfaceAppearance")
		surface.ColorMap = sa.ColorMap
		surface.NormalMap = sa.NormalMap
		surface.MetalnessMap = sa.MetalnessMap
		surface.RoughnessMap = sa.RoughnessMap
		surface.AlphaMode = Enum.AlphaMode[sa.AlphaMode]
		surface.Parent = part
	end
	return part
end

local built = {}
for _, recipe in HttpService:JSONDecode(RECIPES_JSON) do
	local old = folder(ServerStorage, TARGET):FindFirstChild(recipe.Name)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Folder")
	model.Name = recipe.Name
	if recipe.ExtrasAttribute then
		model:SetAttribute("Extras", recipe.ExtrasAttribute)
	end
	for _, entry in recipe.Parts do
		local part = meshPart(entry)
		part.Anchored = true
		part.CFrame = CFrame.new(table.unpack(entry.CFrame))
		for _, a in entry.Attachments do
			local attachment = Instance.new("Attachment")
			attachment.Name = a.Name
			attachment.CFrame = CFrame.new(table.unpack(a.CFrame))
			attachment.Parent = part
		end
		part.Parent = model
	end
	model.Parent = folder(ServerStorage, TARGET)

	for _, entry in recipe.Extras do
		local family = folder(folder(ServerStorage, "AffinityExtras"), entry.Family)
		if not family:FindFirstChild(entry.Name) then
			local part = meshPart(entry)
			part.Anchored = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part:SetAttribute("Attach", entry.Attach)
			part:SetAttribute("Offset", CFrame.new(table.unpack(entry.Offset)))
			part:SetAttribute("Default", entry.Default)
			part.Parent = family
		end
	end
	table.insert(built, recipe.Name)
	task.wait() -- one model per frame keeps Studio responsive
end
return "built " .. #built .. ": " .. table.concat(built, ", ")
