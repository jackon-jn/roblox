-- Castle spur greybox (G1). Run in Test Edit via execute_luau. Idempotent: clears its own terrain box and Map.Mortalis.Castle.
-- Spur plateau y=75 north (-z) of the plaza, S-road from the plaza north exit, castle massing, east terraced shoulder.
local BASE, TOP = 28, 75
local ROAD_W = 18
local map = workspace.Map.Mortalis
local old = map:FindFirstChild("Castle")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "Castle"
root.Parent = map
local terrain = workspace.Terrain

-- road centreline (x, z), smoothed with Catmull-Rom, y rises evenly with arc length
local pts = {
	Vector2.new(-35, 650),
	Vector2.new(-35, 636),
	Vector2.new(-35, 622),
	Vector2.new(10, 606),
	Vector2.new(42, 592),
	Vector2.new(10, 582),
	Vector2.new(-60, 576),
	Vector2.new(-95, 566),
	Vector2.new(-70, 553),
	Vector2.new(-40, 544),
	Vector2.new(-40, 530),
}
local function cr(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end
local samples = {}
for i = 2, #pts - 2 do
	for k = 0, 7 do
		table.insert(samples, cr(pts[i - 1], pts[i], pts[i + 1], pts[i + 2], k / 8))
	end
end
table.insert(samples, pts[#pts - 1])
local arc = { 0 }
for i = 2, #samples do
	arc[i] = arc[i - 1] + (samples[i] - samples[i - 1]).Magnitude
end
local total = arc[#arc]
local function roadY(i)
	local u = arc[i] / total
	u = math.clamp((u - 0.03) / 0.94, 0, 1)
	return 30 + (TOP - 30) * u
end

-- height field
local function plateauD(x, z)
	local qx = math.abs(x + 40) - (80 - 18)
	local qz = math.abs(z - 517) - (47.5 - 18)
	return Vector2.new(math.max(qx, 0), math.max(qz, 0)).Magnitude + math.min(math.max(qx, qz), 0) - 18
end
local function height(x, z)
	local n = (math.sin(x * 0.21 + z * 0.13) + math.sin(x * 0.11 - z * 0.27)) * 1.6
	local d = plateauD(x, z) + n
	local h = if d <= 0 then TOP else TOP - d * 2.3
	if x >= 38 then
		local dx = math.max(38 - x, x - 125, 0)
		local dz = math.max(500 - z, z - 585, 0)
		local ds = Vector2.new(dx, dz).Magnitude + n * 0.5
		local tier = 66 - 6 * math.floor((x - 38) / 16)
		h = math.max(h, tier - math.max(ds, 0) * 2.0)
	end
	return math.max(h, BASE)
end

terrain:FillBlock(CFrame.new(-20, 100, 548), Vector3.new(300, 144, 168), Enum.Material.Air)
local cols = 0
for x = -170, 130, 4 do
	for z = 464, 628, 4 do
		local h = height(x, z)
		local mat = if h > TOP - 1 then Enum.Material.Grass else Enum.Material.Rock
		local best, by = math.huge, 0
		for i, s in samples do
			local d = (s - Vector2.new(x, z)).Magnitude
			if d < best then
				best, by = d, roadY(i)
			end
		end
		if best <= ROAD_W / 2 + 2 then
			h, mat = by - 1.5, Enum.Material.Ground
		elseif best <= ROAD_W / 2 + 2 + 14 then
			local emb = by - 1.5 - (best - ROAD_W / 2 - 2) * 1.2
			if emb > h then
				h, mat = emb, Enum.Material.Ground
			end
		end
		if h > BASE + 0.3 then
			terrain:FillBlock(CFrame.new(x, (24 + h) / 2, z), Vector3.new(4, h - 24, 4), mat)
			cols += 1
		end
	end
end

-- parts
local STONE, DARK = Color3.fromRGB(168, 163, 148), Color3.fromRGB(120, 116, 106)
local function part(name, pos, size, color, mat, shape)
	local p = Instance.new("Part")
	p.Name, p.Anchored, p.Size, p.Color, p.Material = name, true, size, color or STONE, mat or Enum.Material.Concrete
	p.CFrame = if typeof(pos) == "CFrame" then pos else CFrame.new(pos :: Vector3)
	if shape then
		p.Shape = shape
	end
	p.Parent = root
	return p
end

local roadF = Instance.new("Folder")
roadF.Name = "Road"
roadF.Parent = root
for i = 1, #samples - 1 do
	local a = Vector3.new(samples[i].X, roadY(i), samples[i].Y)
	local b = Vector3.new(samples[i + 1].X, roadY(i + 1), samples[i + 1].Y)
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -1.5, 0)
	local p =
		part("Road", cf, Vector3.new(ROAD_W, 3, len + 1), Color3.fromRGB(150, 145, 132), Enum.Material.Cobblestone)
	p.Parent = roadF
end

local function wall(name, x0, z0, x1, z1, h, th)
	local len = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2)
	local mid = Vector3.new((x0 + x1) / 2, TOP + h / 2 - 1, (z0 + z1) / 2)
	return part(name, CFrame.lookAt(mid, mid + Vector3.new(x1 - x0, 0, z1 - z0)), Vector3.new(th, h, len))
end
wall("WallFrontW", -116, 520, -70, 520, 18, 6)
wall("WallFrontE", -12, 520, 36, 520, 18, 6)
wall("WallWest", -116, 470, -116, 520, 18, 6)
wall("WallEast", 36, 470, 36, 520, 18, 6)
wall("WallBack", -116, 472, 36, 472, 18, 6)
wall("ParapetW", -116, 520, -116, 552, 4, 3)
wall("ParapetE", 36, 520, 36, 552, 4, 3)
-- gatehouse: two towers, lintel, shut gate
part("GateTowerW", Vector3.new(-61, TOP + 19, 520), Vector3.new(18, 40, 18))
part("GateTowerE", Vector3.new(-21, TOP + 19, 520), Vector3.new(18, 40, 18))
part("GateLintel", Vector3.new(-41, TOP + 28, 520), Vector3.new(22, 10, 14))
part(
	"GateShut",
	Vector3.new(-41, TOP + 11, 520),
	Vector3.new(22, 22, 2),
	Color3.fromRGB(70, 55, 40),
	Enum.Material.Wood
)
-- keep and annex
part("Keep", Vector3.new(-45, TOP + 29, 497), Vector3.new(36, 60, 36))
part("KeepCrown", Vector3.new(-45, TOP + 64, 497), Vector3.new(26, 8, 26), DARK)
part("Annex", Vector3.new(-8, TOP + 16, 498), Vector3.new(22, 34, 22))
-- intact east tower, collapsed west tower
part(
	"TowerE",
	CFrame.new(28, TOP + 25, 480) * CFrame.Angles(0, 0, math.pi / 2),
	Vector3.new(52, 20, 20),
	STONE,
	nil,
	Enum.PartType.Cylinder
)
part(
	"TowerWStump",
	CFrame.new(-106, TOP + 14, 482) * CFrame.Angles(0, 0, math.pi / 2),
	Vector3.new(30, 24, 24),
	STONE,
	nil,
	Enum.PartType.Cylinder
)
for k, hh in { 8, 14, 5, 11 } do
	local a = k * 1.6
	part(
		"TowerWBreak",
		CFrame.new(-106 + math.cos(a) * 10, TOP + 28 + hh / 2, 482 + math.sin(a) * 10) * CFrame.Angles(0, a, 0),
		Vector3.new(6, hh, 4),
		DARK
	)
end
-- rubble down the west cliff
local rng = Random.new(7)
for _ = 1, 14 do
	local x, z = -118 - rng:NextNumber(0, 22), 470 + rng:NextNumber(0, 50)
	local r = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -300, 0))
	if r then
		local s = rng:NextNumber(4, 9)
		part(
			"Rubble",
			CFrame.new(r.Position + Vector3.new(0, s / 3, 0))
				* CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0),
			Vector3.new(s, s * 0.7, s * 1.2),
			DARK
		)
	end
end
-- terraced village massing on the east shoulder
local village = 0
for tx = 0, 4 do
	local x = 38 + tx * 16 + 8
	for z = 512, 580, 17 do
		local r = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -300, 0))
		if r and r.Position.Y > 38 then
			part("House", Vector3.new(x, r.Position.Y + 4.5, z), Vector3.new(12, 9, 11), Color3.fromRGB(176, 166, 146))
			part("HouseRoof", CFrame.new(x, r.Position.Y + 10, z), Vector3.new(13, 3, 12), Color3.fromRGB(110, 70, 55))
			village += 2
		end
	end
end

return string.format(
	"terrain columns=%d, road samples=%d, road length=%.0f, parts=%d (village %d)",
	cols,
	#samples,
	total,
	#root:GetDescendants(),
	village
)
