--!nocheck
-- Studio command-bar / execute_luau script (not synced by Rojo): puts the Blender dais meshes into Map.Mortalis.Plaza.
-- Edit datamodel only. MODE "dry" lists what would go; "apply" does it. Re-runnable: it first removes a previous DaisMesh model.
local MODE = "dry"
local CENTER = Vector3.new(-35, 29.8, 716) -- Blender origin = plaza centre on the paving top
local RADIUS = 46 -- dais outer radius 44 plus margin
local REMOVE_NAMES = {} -- exact Plaza child names to delete once the dry list is checked, e.g. {"FightRingBand"}
local MESHES = { -- uploaded 2026-12-10, see DAIS_ASSETS.md
	DaisTop_Slabs = 124759442935647,
	DaisTop_Joints = 112217625667104,
	DaisFloor_Slabs = 90559795390681,
	DaisFloor_Joints = 91519609108405,
	DaisOuter_Slabs = 115598334750438,
	DaisOuter_Joints = 102554618216545,
}
local TEX = { Color = 140357221139708, Normal = 87402642826232, Rough = 112670219649854 }

local plaza = workspace.Map.Mortalis.Plaza
local out = {}

-- 1. candidates for removal: anything under Plaza that lies on the dais footprint
for _, d in plaza:GetDescendants() do
	if d:IsA("BasePart") and not d:IsA("SpawnLocation") and d.Name ~= "Paving" then
		local flat = Vector3.new(d.Position.X - CENTER.X, 0, d.Position.Z - CENTER.Z).Magnitude
		if
			flat < RADIUS
			and d.Position.Y > CENTER.Y - 1
			and d.Position.Y < CENTER.Y + 4
			and not d:FindFirstAncestor("WorldGateModel")
		then
			table.insert(out, `{d:GetFullName():sub(30)} pos={d.Position} size={d.Size} tags={#d:GetTags()}`)
		end
	end
end
local owner = plaza.Parent:GetAttribute("Owner") or plaza:GetAttribute("Owner") or workspace.Map:GetAttribute("Owner")
if MODE == "dry" then
	return `Owner={owner}\n{#out} footprint parts:\n` .. table.concat(out, "\n")
end
assert(owner == "jackon-jn", "Owner is not jackon-jn: " .. tostring(owner))

-- 2. apply: nothing is destroyed; old parts are re-parented untouched into a backup folder
local ServerStorage = game:GetService("ServerStorage")
local backup = ServerStorage:FindFirstChild("DaisBackup_20261210") or Instance.new("Folder")
backup.Name = "DaisBackup_20261210"
backup.Parent = ServerStorage
local old = plaza:FindFirstChild("DaisMesh")
if old then
	old.Parent = nil -- a previous run of this script; its meshes are regenerated below
	old:Destroy()
end
local seams = plaza:FindFirstChild("DaisSeams")
if seams then
	seams.Parent = backup
end
for _, c in plaza:GetChildren() do
	if table.find(REMOVE_NAMES, c.Name) and c:IsA("BasePart") then
		c.Parent = backup -- note: backup loses the original parent; every one came from Plaza
	end
end

local InsertService = game:GetService("InsertService")
local model = Instance.new("Model")
model.Name = "DaisMesh"
for name, id in MESHES do
	local loaded = InsertService:LoadAsset(id)
	local mp = loaded:FindFirstChildWhichIsA("MeshPart", true)
	assert(mp, name .. " has no MeshPart")
	mp.Name = name
	mp.Anchored = true
	mp.CanCollide = false -- invisible collision cylinders keep the floor height
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = true
	mp.CFrame = CFrame.new(CENTER)
	local sa = Instance.new("SurfaceAppearance")
	sa.ColorMap = "rbxassetid://" .. TEX.Color
	sa.NormalMap = "rbxassetid://" .. TEX.Normal
	sa.RoughnessMap = "rbxassetid://" .. TEX.Rough
	sa.AlphaMode = Enum.AlphaMode.Overlay
	sa.Parent = mp
	mp.Parent = model
	loaded:Destroy()
end
model.Parent = plaza
return `placed {#model:GetChildren()} meshes; check Size/orientation against the old dais before removing parts`
