--!nocheck
-- World Gate plaza (2026-12-10, builder map, issue #89): round spawn plaza south of the town gate.
-- Run in Studio through MCP execute_luau (Edit mode, Test). M.run() clears Workspace.Map.Mortalis.Plaza first, so it does
-- NOT rebuild the whole plaza: it only makes the layout (paving, exits, spawns, markers, tags). Done by hand/MCP, not here:
-- terrain carve, hero meshes (Blender GLBs from art/plaza/build_plaza.py, uploaded and inserted by hand) with their PBR
-- textures, MarketStalls, PlazaDamage, Slice.GateTowerRoofs, signpost text. Layout numbers live in MORTALIS.md.
local M = {}

local CS = game:GetService("CollectionService")
local root = workspace.Map.Mortalis
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { workspace.Terrain }

M.C = Vector3.new(-35, 0, 716) -- plaza centre (xz)
M.R = 78 -- plaza radius
M.GATE_R = 36 -- Gate Surge fight ring
M.TOP = 29.8 -- paving top (above the highest ground under the disc)
local C, R, TOP = M.C, M.R, M.TOP

local KIND = {
	cobble = { Enum.Material.Cobblestone, "WeatheredCobble" },
	stone = { Enum.Material.Limestone, "LimestoneBrick" },
	slate = { Enum.Material.Slate, "SlateRoof" },
	oak = { Enum.Material.WoodPlanks, "DarkOakPlank" },
}

local folder
local function part(parent, name, size, cf, kind, color, solid)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Anchored = name, size, cf, true
	local k = KIND[kind]
	if k then
		p.Material, p.MaterialVariant = k[1], k[2]
	else
		p.Material = kind
	end
	p.Color = color
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = solid == true, false, solid == true, solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function pol(th, r)
	local t = math.rad(th)
	return Vector3.new(C.X + math.cos(t) * r, 0, C.Z + math.sin(t) * r)
end
-- frame at polar (th, r), height y, front (-Z) facing the plaza centre
local function at(th, r, y)
	local p = pol(th, r)
	return CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(C.X, y, C.Z))
end
local function disc(parent, name, r, top, thick, kind, color, solid)
	local p = part(
		parent,
		name,
		Vector3.new(thick, r * 2, r * 2),
		CFrame.new(C.X, top - thick / 2, C.Z) * CFrame.Angles(0, 0, math.pi / 2),
		kind,
		color,
		solid
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function marker(parent, name, pos, tag, attrs)
	local p = Instance.new("Part")
	p.Name, p.Size, p.Position = name, Vector3.new(2, 2, 2), pos
	p.Anchored, p.Transparency, p.CanCollide, p.CanTouch, p.CanQuery = true, 1, false, false, false
	p.Parent = parent
	if tag then
		CS:AddTag(p, tag)
	end
	for k, v in attrs or {} do
		p:SetAttribute(k, v)
	end
	return p
end
local function light(parent, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, brightness, false
	l.Parent = parent
end

local WARM = Color3.fromRGB(255, 190, 110)

function M.run()
	local old = root:FindFirstChild("Plaza")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Plaza"
	folder.Parent = root
	local rnd = Random.new(89)

	-- paving: wide cobble disc, limestone inner floor, dark fight-ring band, kerb blocks
	disc(folder, "Paving", R, TOP, 3, "cobble", Color3.fromRGB(150, 138, 120), true)
	-- inner floors sit 0.45 higher than first built so the dais and the inner kerb stand clear of them
	disc(folder, "InnerFloor", 44, TOP + 0.6, 3, "stone", Color3.fromRGB(186, 174, 150), true)
	disc(folder, "FightRingBand", M.GATE_R + 0.7, TOP + 0.75, 3, "stone", Color3.fromRGB(128, 118, 104), true)
	disc(folder, "FightRingInner", M.GATE_R - 0.7, TOP + 0.9, 3, "stone", Color3.fromRGB(176, 164, 140), true)
	disc(folder, "GateDais", 27, TOP + 1.35, 3, "stone", Color3.fromRGB(150, 140, 124), true)
	-- inner kerb: 56 thin limestone blocks round the inner floor edge, 1.0 high, 1.5 wide
	local innerKerb = Instance.new("Folder")
	innerKerb.Name, innerKerb.Parent = "InnerKerb", folder
	for i = 0, 55 do
		local th = i / 56 * 360
		local p = at(th, 44.4, TOP + 0.45)
		local blk = part(
			innerKerb,
			"InnerKerbBlock",
			Vector3.new(1.5, 1, 2 * math.pi * 44.4 / 56 * 1.02),
			p * CFrame.Angles(0, math.pi / 2, 0),
			"stone",
			Color3.fromRGB(130, 120, 108),
			true
		)
		blk.MaterialVariant = "LimestoneBrick"
	end
	-- outer kerb: same stone, size and variant as the inner kerb (160 blocks, 1.0 high, 1.5 wide)
	for i = 0, 159 do
		local th = i / 160 * 360
		local p = at(th, R + 0.8, TOP + 0.45)
		local v = rnd:NextInteger(-4, 4)
		local blk = part(
			folder,
			"Kerb",
			Vector3.new(1.5, 1, 2 * math.pi * (R + 0.8) / 160 * 1.02),
			p * CFrame.Angles(0, math.pi / 2, 0),
			"stone",
			Color3.fromRGB(130 + v, 120 + v, 108 + v),
			true
		)
		blk.MaterialVariant = "LimestoneBrick"
	end
	-- paving seams: a few darker slabs and scuffs so the disc does not read as one texture
	for _ = 1, 36 do
		local th, r = rnd:NextNumber(0, 360), rnd:NextNumber(40, R - 6)
		part(
			folder,
			"Patch",
			Vector3.new(rnd:NextNumber(5, 12), 0.1, rnd:NextNumber(4, 9)),
			at(th, r, TOP + 0.05) * CFrame.Angles(0, rnd:NextNumber(0, 6.28), 0),
			"cobble",
			Color3.fromRGB(120 + rnd:NextInteger(0, 30), 108 + rnd:NextInteger(0, 24), 92 + rnd:NextInteger(0, 20))
		)
	end

	-- amphitheatre wings facing the gate: three limestone tiers with a back rail
	for _, wing in { { 195, 270 }, { 296, 316 } } do
		for tier = 0, 2 do
			local r0, h = 49 + tier * 4.5, 1.6 * (tier + 1)
			local n = math.floor((wing[2] - wing[1]) * math.pi * r0 / 180 / 4.2)
			for i = 0, n do
				local th = wing[1] + (wing[2] - wing[1]) * i / math.max(n, 1)
				part(
					folder,
					"Step",
					Vector3.new(4.6, h, 4.5),
					at(th, r0, TOP + h / 2 - 0.3),
					"stone",
					Color3.fromRGB(180 - tier * 6, 168 - tier * 6, 146 - tier * 6),
					true
				)
			end
		end
	end

	-- exits (forest NE, desert E, jungle S, coast W): two pylons, a lintel, a sign and a lamp each
	local exits = {
		{ "Forest", 318, Enum.Material.Wood, Color3.fromRGB(78, 56, 34), "North-east: Whispering Forest" },
		{ "Desert", 8, Enum.Material.Sandstone, Color3.fromRGB(205, 170, 110), "East: Ashen Dunes" },
		{ "Jungle", 90, Enum.Material.Wood, Color3.fromRGB(70, 82, 44), "South: Verdant Deep" },
		{ "Coast", 175, Enum.Material.WoodPlanks, Color3.fromRGB(120, 108, 92), "West: Saltmarsh Coast" },
	}
	for _, e in exits do
		local name, th, mat, col, label = e[1], e[2], e[3], e[4], e[5]
		local m = Instance.new("Model")
		m.Name = "Exit" .. name
		m.Parent = folder
		for _, side in { -1, 1 } do
			local base = at(th, R - 2, TOP) * CFrame.new(side * 8, 0, 0)
			part(m, "Pylon", Vector3.new(3.2, 15, 3.2), base * CFrame.new(0, 7.5, 0), mat, col, true)
			part(
				m,
				"PylonCap",
				Vector3.new(4.4, 1.4, 4.4),
				base * CFrame.new(0, 15.6, 0),
				"stone",
				Color3.fromRGB(176, 164, 142)
			)
			local lamp =
				part(m, "LampFlame", Vector3.new(1, 1.4, 1), base * CFrame.new(0, 17, 0), Enum.Material.Neon, WARM)
			light(lamp, WARM, 24, 1.6)
		end
		part(m, "Lintel", Vector3.new(21, 2, 2.6), at(th, R - 2, TOP + 14), mat, col)
		local sign = part(
			m,
			"Sign",
			Vector3.new(15, 3.6, 0.5),
			at(th, R - 2.2, TOP + 11.6),
			Enum.Material.WoodPlanks,
			Color3.fromRGB(58, 38, 24)
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local g = Instance.new("SurfaceGui")
			g.Face, g.PixelsPerStud, g.Parent = face, 40, sign
			local t = Instance.new("TextLabel")
			t.Size, t.BackgroundTransparency, t.Text, t.TextColor3 =
				UDim2.fromScale(1, 1), 1, label, Color3.fromRGB(240, 220, 170)
			t.Font, t.TextScaled, t.Parent = Enum.Font.Fantasy, true, g
		end
		-- road stub outside the rim, in the region's ground colour
		for i = 1, 6 do
			local p = pol(th, R + 3 + i * 6)
			local path = part(
				folder,
				"ExitPath" .. name,
				Vector3.new(0.2, 11, 11),
				CFrame.new(p.X, TOP - 0.55, p.Z) * CFrame.Angles(0, 0, math.pi / 2),
				Enum.Material.Ground,
				col:Lerp(Color3.fromRGB(120, 96, 66), 0.5)
			)
			path.Shape = Enum.PartType.Cylinder
		end
	end

	-- lamp posts on the rim between the features
	for i = 0, 15 do
		local th = i / 16 * 360 + 11
		local near = false
		for _, e in exits do
			near = near or math.abs(((th - e[2] + 540) % 360) - 180) < 14
		end
		if not near then
			local b = at(th, R - 6, TOP)
			part(
				folder,
				"LampPost",
				Vector3.new(0.9, 9, 0.9),
				b * CFrame.new(0, 4.5, 0),
				Enum.Material.Wood,
				Color3.fromRGB(50, 36, 24),
				true
			)
			local f = part(
				folder,
				"LampFlame",
				Vector3.new(1.2, 1.6, 1.2),
				b * CFrame.new(0, 9.4, 0),
				Enum.Material.Neon,
				WARM
			)
			light(f, WARM, 30, 1.6)
		end
	end

	-- tags and markers
	local gate = marker(
		folder,
		"WorldGate",
		Vector3.new(C.X, TOP + 3.45, C.Z),
		"WorldGate",
		{ Radius = M.GATE_R, PlazaRadius = R, Damaged = false }
	)
	gate.Size = Vector3.new(4, 4, 4)
	local rifts = Instance.new("Folder")
	rifts.Name, rifts.Parent = "RiftSpawns", folder
	for i = 0, 7 do
		marker(rifts, "RiftSpawn" .. (i + 1), pol(i * 45 + 22.5, 24) + Vector3.new(0, TOP + 1.45, 0), "RiftSpawn")
	end
	local repairs = Instance.new("Folder")
	repairs.Name, repairs.Parent = "RepairPoints", folder
	for i, th in { 60, 150, 250 } do
		marker(repairs, "RepairPoint" .. i, pol(th, 52) + Vector3.new(0, TOP + 1, 0), "RepairPoint")
	end

	-- second SafeZone (Havenrest stays): the plaza
	local zones = root.Markers
	local z = zones:FindFirstChild("GatePlaza") or Instance.new("Part")
	z.Name, z.Anchored, z.Transparency, z.CanCollide, z.CanTouch, z.CanQuery = "GatePlaza", true, 1, false, false, false
	z.Size, z.Position, z.Parent = Vector3.new(170, 120, 170), Vector3.new(C.X, 66, C.Z), zones
	CS:AddTag(z, "SafeZone")
	z:SetAttribute("ZoneName", "Gate Plaza")
	z:SetAttribute("Radius", 85)

	-- eight spawns on the south arc, facing the gate
	local old2 = workspace:FindFirstChild("SpawnLocation")
	if old2 then
		old2:Destroy()
	end
	local sp = Instance.new("Folder")
	sp.Name, sp.Parent = "Spawns", folder
	for i = 0, 7 do
		local s = Instance.new("SpawnLocation")
		s.Name, s.Size, s.Anchored, s.Neutral, s.Duration = "PlazaSpawn" .. (i + 1), Vector3.new(5, 1, 5), true, true, 0
		s.Transparency, s.CanCollide, s.CanQuery, s.CanTouch = 1, true, false, true
		local cf = at(108 + i * 8, 64, TOP + 0.5)
		s.CFrame = cf
		s.Parent = sp
		for _, d in s:GetChildren() do
			d:Destroy()
		end
	end
end

return M
