-- Exports one affinity model as a JSON recipe. Run with Studio MCP execute_luau (Edit) in the place that
-- holds ServerStorage.AffinityModels; export.py fills in the two lines below and saves recipes/<Name>.json.
local NAME = "Demon_Girl"
local EXTRAS = {} -- "<Family>.<Piece>" names this model wears, e.g. { "Infernal.Horns" }

local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local function cf(c: CFrame)
	return { c:GetComponents() }
end

local function surface(part: MeshPart)
	local sa = part:FindFirstChildOfClass("SurfaceAppearance")
	return sa
		and {
			ColorMap = sa.ColorMap,
			NormalMap = sa.NormalMap,
			MetalnessMap = sa.MetalnessMap,
			RoughnessMap = sa.RoughnessMap,
			AlphaMode = sa.AlphaMode.Name,
		}
end

local function mesh(part: MeshPart)
	return {
		Name = part.Name,
		MeshId = part.MeshId,
		Size = { part.Size.X, part.Size.Y, part.Size.Z },
		TextureID = part.TextureID,
		SurfaceAppearance = surface(part),
	}
end

local model = ServerStorage.AffinityModels[NAME]
local pivot = model:GetPivot()
local recipe = { Name = NAME, ExtrasAttribute = model:GetAttribute("Extras"), Parts = {}, Extras = {} }

for _, part in model:GetChildren() do
	if part:IsA("MeshPart") then
		local entry = mesh(part)
		entry.CFrame = cf(pivot:ToObjectSpace(part.CFrame)) -- relative to the model pivot (T-pose)
		entry.Attachments = {}
		for _, d in part:GetDescendants() do
			if d.ClassName == "Attachment" then -- Bones are Attachments too; skip them
				table.insert(
					entry.Attachments,
					{ Name = d.Name, CFrame = cf(part.CFrame:ToObjectSpace(d.WorldCFrame)) }
				)
			end
		end
		table.insert(recipe.Parts, entry)
	end
end
table.sort(recipe.Parts, function(a, b)
	return a.Name < b.Name
end)

for _, path in EXTRAS do
	local family, piece = table.unpack(string.split(path, "."))
	local part = ServerStorage.AffinityExtras[family][piece]
	local entry = mesh(part)
	entry.Family = family
	entry.Default = part:GetAttribute("Default") == true
	entry.Attach = part:GetAttribute("Attach")
	entry.Offset = cf(part:GetAttribute("Offset"))
	table.insert(recipe.Extras, entry)
end

return HttpService:JSONEncode(recipe)
