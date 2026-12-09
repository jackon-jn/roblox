--!nocheck
-- Mortalis vertical slice (2026-12-10, builder map, issue #64): the spawn square and the castle front.
-- Run in Studio through MCP execute_luau (Edit mode, Test). Re-runnable: it clears Workspace.Map.Mortalis.Slice first.
-- Not synced by Rojo. Needs the MaterialVariants LimestoneBrick, WeatheredCobble, SlateRoof, DarkOakPlank in MaterialService
-- (made with generate_material; move the chosen variant out of MaterialService.AssistantMaterials, see MORTALIS.md).
-- The dungeon cave mound is terrain and is built by M.cave(), which is not re-runnable: it only adds terrain.
local M = {}

local root = workspace.Map.Mortalis
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { workspace.Terrain }

local function gy(x, z)
	local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), ground)
	return r and r.Position.Y or 28
end

local VARIANT = { -- material, variant name
	stone = { Enum.Material.Limestone, "LimestoneBrick" },
	cobble = { Enum.Material.Cobblestone, "WeatheredCobble" },
	slate = { Enum.Material.Slate, "SlateRoof" },
	oak = { Enum.Material.WoodPlanks, "DarkOakPlank" },
}

local folder
local function part(parent, name, size, cf, kind, color, solid)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Anchored = name, size, cf, true
	local v = VARIANT[kind]
	if v then
		p.Material = v[1]
		p.MaterialVariant = v[2]
	else
		p.Material = kind
	end
	p.Color = color
	-- decoration is walk-through and not queryable (MORTALIS.md); stations pass solid = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = solid == true, false, solid == true, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function light(p, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, brightness, false
	l.Parent = p
end

local LIME = Color3.fromRGB(214, 202, 178)
local DARKSTONE = Color3.fromRGB(150, 140, 128)
local OAK = Color3.fromRGB(86, 62, 44)
local IRON = Color3.fromRGB(40, 38, 40)
local RED = Color3.fromRGB(128, 32, 36)
local WARM = Color3.fromRGB(255, 176, 96)

local function lantern(parent, pos)
	-- iron cage with a small warm glow (replaces the neon yellow blocks)
	local c = CFrame.new(pos)
	part(parent, "LanternCap", Vector3.new(1.4, 0.3, 1.4), c * CFrame.new(0, 0.9, 0), Enum.Material.Metal, IRON)
	part(parent, "LanternBase", Vector3.new(1.2, 0.3, 1.2), c * CFrame.new(0, -0.9, 0), Enum.Material.Metal, IRON)
	local g =
		part(parent, "LanternGlow", Vector3.new(0.8, 1.4, 0.8), c, Enum.Material.Neon, Color3.fromRGB(255, 190, 110))
	g.Transparency = 0.15
	light(g, WARM, 26, 1.4)
	for _, o in { { 0.6, 0.6 }, { -0.6, 0.6 }, { 0.6, -0.6 }, { -0.6, -0.6 } } do
		part(
			parent,
			"LanternBar",
			Vector3.new(0.12, 1.5, 0.12),
			c * CFrame.new(o[1], 0, o[2]),
			Enum.Material.Metal,
			IRON
		)
	end
end

local function banner(parent, pos, w, h)
	part(
		parent,
		"BannerRod",
		Vector3.new(w + 1, 0.3, 0.3),
		CFrame.new(pos + Vector3.new(0, h / 2 + 0.2, 0)),
		Enum.Material.Metal,
		IRON
	)
	part(parent, "Banner", Vector3.new(w, h, 0.15), CFrame.new(pos), Enum.Material.Fabric, RED)
	part(
		parent,
		"BannerTrim",
		Vector3.new(w, 0.5, 0.2),
		CFrame.new(pos - Vector3.new(0, h / 2 - 0.25, 0)),
		Enum.Material.Fabric,
		Color3.fromRGB(200, 160, 60)
	)
end

local function sign(parent, cf, text)
	local b = part(parent, "SignBoard", Vector3.new(7, 1.6, 0.4), cf, "oak", OAK)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.CanvasSize, gui.LightInfluence = face, Vector2.new(280, 64), 0.4
		gui.Parent = b
		local t = Instance.new("TextLabel")
		t.Size, t.BackgroundTransparency, t.Text = UDim2.fromScale(1, 1), 1, text
		t.Font, t.TextColor3, t.TextScaled = Enum.Font.Fondamento, Color3.fromRGB(240, 220, 170), true
		t.Parent = gui
	end
end

local function questBoard(parent, x, z, faceTo)
	local y = gy(x, z)
	local cf = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(faceTo.X, y, faceTo.Z))
	local m = Instance.new("Model")
	m.Name = "QuestBoard"
	m.Parent = parent
	part(m, "PostL", Vector3.new(0.9, 10, 0.9), cf * CFrame.new(-4.4, 5, 0), "oak", OAK)
	part(m, "PostR", Vector3.new(0.9, 10, 0.9), cf * CFrame.new(4.4, 5, 0), "oak", OAK)
	local board = part(
		m,
		"Board",
		Vector3.new(8.6, 5.4, 0.7),
		cf * CFrame.new(0, 5.2, 0),
		"oak",
		Color3.fromRGB(112, 82, 58),
		true
	)
	board:AddTag("QuestBoard")
	part(
		m,
		"Roof",
		Vector3.new(10.4, 0.5, 4),
		cf * CFrame.new(0, 10.4, 0.5) * CFrame.Angles(math.rad(-14), 0, 0),
		"slate",
		Color3.fromRGB(110, 120, 132)
	)
	part(m, "Step", Vector3.new(9, 0.6, 3), cf * CFrame.new(0, 0.3, 1.8), "cobble", DARKSTONE)
	for i = 1, 6 do
		local px, py = -3.2 + ((i - 1) % 3) * 3.2, 6.6 - math.floor((i - 1) / 3) * 2.4
		part(
			m,
			"Note",
			Vector3.new(1.8, 1.9, 0.08),
			cf * CFrame.new(px, py, 0.4) * CFrame.Angles(0, 0, math.rad(i * 7 - 20)),
			Enum.Material.Fabric,
			Color3.fromRGB(226, 208, 168)
		)
	end
	banner(m, (cf * CFrame.new(5.8, 7.4, 0.1)).Position, 1.6, 6)
	lantern(m, (cf * CFrame.new(-4.4, 9.6, 1.4)).Position)
	return m
end

local function forge(parent, x, z, faceTo)
	local y = gy(x, z)
	local cf = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(faceTo.X, y, faceTo.Z))
	local m = Instance.new("Model")
	m.Name = "Forge"
	m.Parent = parent
	local base = part(
		m,
		"ForgeBase",
		Vector3.new(9, 4, 6.4),
		cf * CFrame.new(0, 2, -1),
		"stone",
		Color3.fromRGB(176, 166, 150),
		true
	)
	base:AddTag("Forge")
	part(m, "Hood", Vector3.new(7, 2, 4.4), cf * CFrame.new(0, 5, -1.8), "stone", DARKSTONE)
	part(m, "Chimney", Vector3.new(2.6, 12, 2.6), cf * CFrame.new(0, 10, -2.6), "stone", DARKSTONE)
	part(m, "ChimneyCap", Vector3.new(3.4, 0.7, 3.4), cf * CFrame.new(0, 16.3, -2.6), "stone", LIME)
	local mouth = part(
		m,
		"FurnaceMouth",
		Vector3.new(4.2, 1.8, 0.4),
		cf * CFrame.new(0, 3.3, 2.25),
		Enum.Material.Neon,
		Color3.fromRGB(255, 110, 30)
	)
	light(mouth, Color3.fromRGB(255, 120, 50), 34, 2.4)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Rate, smoke.Lifetime, smoke.Speed = 6, NumberRange.new(5, 8), NumberRange.new(3, 5)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 86, 84))
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Parent =
		part(m, "SmokeAnchor", Vector3.new(1, 1, 1), cf * CFrame.new(0, 16.8, -2.6), Enum.Material.SmoothPlastic, IRON)
	smoke.Parent.Transparency = 1
	part(m, "AnvilBase", Vector3.new(1.6, 2, 1.6), cf * CFrame.new(5.5, 1, 4), "oak", OAK)
	part(
		m,
		"AnvilTop",
		Vector3.new(2.8, 1, 1.3),
		cf * CFrame.new(5.5, 2.4, 4),
		Enum.Material.Metal,
		Color3.fromRGB(60, 60, 66)
	)
	part(m, "Trough", Vector3.new(4, 2, 2), cf * CFrame.new(-6, 1, 3.5), "oak", OAK)
	local w = part(
		m,
		"Water",
		Vector3.new(3.4, 0.2, 1.4),
		cf * CFrame.new(-6, 1.95, 3.5),
		Enum.Material.Glass,
		Color3.fromRGB(70, 110, 130)
	)
	w.Transparency = 0.3
	for _, o in { { -4.6, -3 }, { 4.6, -3 }, { -4.6, 4.4 }, { 4.6, 4.4 } } do
		part(m, "AwningPost", Vector3.new(0.7, 8.2, 0.7), cf * CFrame.new(o[1], 4.1, o[2]), "oak", OAK)
	end
	part(
		m,
		"Awning",
		Vector3.new(11, 0.5, 8.6),
		cf * CFrame.new(0, 8.5, 0.7) * CFrame.Angles(math.rad(-6), 0, 0),
		"slate",
		Color3.fromRGB(110, 120, 132)
	)
	lantern(m, (cf * CFrame.new(-4.6, 7.2, 4.4)).Position + Vector3.new(0, 0, 0))
	return m
end

local function signpost(parent, x, z)
	local y = gy(x, z)
	local m = Instance.new("Model")
	m.Name = "Signpost"
	m.Parent = parent
	part(m, "Post", Vector3.new(0.9, 13, 0.9), CFrame.new(x, y + 6.5, z), "oak", OAK)
	part(m, "Finial", Vector3.new(1.6, 0.6, 1.6), CFrame.new(x, y + 13.2, z), "stone", LIME)
	-- arrows point from the spawn square: quests east, forge west, dungeon south-west through the gate
	sign(m, CFrame.new(x + 3, y + 11.4, z) * CFrame.Angles(0, 0, 0), "Quests  >")
	sign(m, CFrame.new(x - 3, y + 9.2, z) * CFrame.Angles(0, 0, 0), "<  Forge")
	sign(m, CFrame.new(x, y + 7, z) * CFrame.Angles(0, math.rad(8), 0), "Dungeon  v")
	part(m, "Footing", Vector3.new(3, 0.7, 3), CFrame.new(x, y + 0.35, z), "cobble", DARKSTONE)
	return m
end

local function castleFront(parent)
	local m = Instance.new("Model")
	m.Name = "CastleFront"
	m.Parent = parent
	local zf = 422.6 -- front face of the gatehouse towers
	for _, tx in { -72, -48 } do
		local y0 = gy(tx, zf + 2)
		part(m, "Plinth", Vector3.new(13.4, 5, 13.4), CFrame.new(tx, y0 + 1.5, 417), "stone", DARKSTONE)
		part(m, "PlinthCap", Vector3.new(12.4, 0.8, 12.4), CFrame.new(tx, y0 + 4.4, 417), "stone", LIME)
		for _, y in { 12, 24 } do
			part(m, "StringCourse", Vector3.new(12.2, 0.9, 12.2), CFrame.new(tx, y0 + y, 417), "stone", LIME)
		end
		for i = -2, 2 do -- corbels under the battlements
			part(
				m,
				"Corbel",
				Vector3.new(1.2, 1.4, 1.6),
				CFrame.new(tx + i * 2.2, y0 + 33.4, zf + 0.6),
				"stone",
				DARKSTONE
			)
		end
		part(m, "Cornice", Vector3.new(12.6, 0.9, 12.6), CFrame.new(tx, y0 + 34.6, 417), "stone", LIME)
		part(
			m,
			"ArrowSlit",
			Vector3.new(0.9, 5, 0.4),
			CFrame.new(tx, y0 + 18, zf + 0.1),
			Enum.Material.Slate,
			Color3.fromRGB(34, 32, 34)
		)
		local pole = part(m, "Pole", Vector3.new(0.3, 9, 0.3), CFrame.new(tx, y0 + 40, 417), Enum.Material.Metal, IRON)
		part(m, "Pennant", Vector3.new(0.1, 2.4, 5), pole.CFrame * CFrame.new(0, 2.4, 2.8), Enum.Material.Fabric, RED)
	end
	local yg = gy(-60, zf + 3)
	-- gate frame: jambs, a stepped arch head in dark stone, a timber lintel
	for _, jx in { -67.6, -52.4 } do
		part(m, "Jamb", Vector3.new(1.8, 14, 2.2), CFrame.new(jx, yg + 7, zf + 0.8), "stone", LIME)
	end
	part(m, "ArchHead", Vector3.new(18, 1.6, 2.4), CFrame.new(-60, yg + 14.6, zf + 0.9), "stone", LIME)
	part(m, "ArchKey", Vector3.new(2.4, 2.4, 2.6), CFrame.new(-60, yg + 15.8, zf + 0.9), "stone", DARKSTONE)
	part(m, "TimberLintel", Vector3.new(15, 1.2, 1.4), CFrame.new(-60, yg + 13.6, zf + 1.2), "oak", OAK)
	banner(m, Vector3.new(-69.8, yg + 21, zf + 1), 2.6, 11)
	banner(m, Vector3.new(-50.2, yg + 21, zf + 1), 2.6, 11)
	lantern(m, Vector3.new(-69.4, yg + 11, zf + 2.2))
	lantern(m, Vector3.new(-50.6, yg + 11, zf + 2.2))
	-- braziers lining the approach, so the road reads as a way up to the gate
	for i = 0, 3 do
		for _, bx in { -68, -52 } do
			local z = zf + 14 + i * 14
			local y = gy(bx, z)
			part(m, "BrazierLeg", Vector3.new(0.6, 4, 0.6), CFrame.new(bx, y + 2, z), Enum.Material.Metal, IRON)
			part(m, "BrazierBowl", Vector3.new(2.8, 0.8, 2.8), CFrame.new(bx, y + 4.2, z), Enum.Material.Metal, IRON)
			local f = part(
				m,
				"Flame",
				Vector3.new(1.4, 1.6, 1.4),
				CFrame.new(bx, y + 5.2, z),
				Enum.Material.Neon,
				Color3.fromRGB(255, 150, 60)
			)
			f.Transparency = 0.2
			light(f, WARM, 30, 1.6)
		end
	end
	return m
end

-- Breakup overlay on the two manors flanking the approach (the existing Limestone boxes stay untouched):
-- darker plinth + cap, cornice with a shadow line (roof-edge overhang), recessed windows with sill, head, reveals and shutters.
function M.breakup(parent)
	local STONE, WOOD = Enum.Material.Limestone, Enum.Material.WoodPlanks
	local out = Instance.new("Folder")
	out.Name = "Breakup"
	local DARK, LIGHT = Color3.fromRGB(120, 110, 100), Color3.fromRGB(206, 194, 170)
	local function bp(name, size, cf, mat, col, var)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Anchored, p.Material, p.Color = name, size, cf, true, mat, col
		if var then
			p.MaterialVariant = var
		end
		p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = out
		return p
	end
	local doors = {} -- skip windows next to a door
	for _, p in root:GetDescendants() do
		if p:IsA("BasePart") and p.Material == WOOD and math.abs(p.Size.Y - 8) < 0.1 and p.Size.Z < 0.5 then
			if not p:IsDescendantOf(parent) then
				table.insert(doors, p.Position)
			end
		end
	end
	local rng = Random.new(11)
	local function window(face, lit)
		local w, h = 2.6, 4
		local pane = bp(
			"WinPane",
			Vector3.new(w, h, 0.3),
			face * CFrame.new(0, 0, 0.05),
			Enum.Material.Slate,
			Color3.fromRGB(26, 24, 28)
		)
		if lit then
			pane.Material, pane.Color, pane.Transparency = Enum.Material.Neon, Color3.fromRGB(150, 96, 50), 0.55
		end
		bp(
			"Sill",
			Vector3.new(w + 1, 0.5, 1.1),
			face * CFrame.new(0, -h / 2 - 0.2, 0.45),
			STONE,
			LIGHT,
			"LimestoneBrick"
		)
		bp(
			"Head",
			Vector3.new(w + 1, 0.7, 0.9),
			face * CFrame.new(0, h / 2 + 0.3, 0.35),
			STONE,
			LIGHT,
			"LimestoneBrick"
		)
		for _, sx in { -1, 1 } do
			bp(
				"Reveal",
				Vector3.new(0.5, h, 0.8),
				face * CFrame.new(sx * (w / 2 + 0.1), 0, 0.3),
				STONE,
				DARK,
				"LimestoneBrick"
			)
			bp(
				"Shutter",
				Vector3.new(1.2, h, 0.25),
				face * CFrame.new(sx * (w / 2 + 1), 0, 0.15),
				WOOD,
				Color3.fromRGB(70, 52, 38),
				"DarkOakPlank"
			)
		end
	end
	local function box(cf, w, h, d, rows)
		bp(
			"Plinth",
			Vector3.new(w + 1.4, 3.6, d + 1.4),
			cf * CFrame.new(0, -h / 2 + 1.8, 0),
			STONE,
			DARK,
			"LimestoneBrick"
		)
		bp(
			"PlinthCap",
			Vector3.new(w + 2, 0.6, d + 2),
			cf * CFrame.new(0, -h / 2 + 3.8, 0),
			STONE,
			LIGHT,
			"LimestoneBrick"
		)
		bp(
			"Cornice",
			Vector3.new(w + 2.6, 1.4, d + 2.6),
			cf * CFrame.new(0, h / 2 - 0.2, 0),
			STONE,
			LIGHT,
			"LimestoneBrick"
		)
		bp(
			"CorniceShadow",
			Vector3.new(w + 0.4, 0.8, d + 0.4),
			cf * CFrame.new(0, h / 2 - 1.2, 0),
			STONE,
			Color3.fromRGB(90, 82, 74),
			"LimestoneBrick"
		)
		local faces = {
			{ w, Vector3.new(0, 0, d / 2), 0 },
			{ w, Vector3.new(0, 0, -d / 2), math.pi },
			{ d, Vector3.new(w / 2, 0, 0), math.pi / 2 },
			{ d, Vector3.new(-w / 2, 0, 0), -math.pi / 2 },
		}
		for _, f in faces do
			local len = f[1]
			local n = math.max(1, math.floor(len / 7))
			local alongX = f[3] == 0 or f[3] == math.pi
			for _, ry in rows do
				for i = 1, n do
					local off = (i - (n + 1) / 2) * (len / n)
					local lateral = alongX and Vector3.new(off, ry, 0) or Vector3.new(0, ry, off)
					local face = cf * CFrame.new(f[2] + lateral) * CFrame.Angles(0, f[3], 0)
					local near = false
					for _, dpos in doors do
						near = near or (dpos - face.Position).Magnitude < 6
					end
					if not near then
						window(face, rng:NextNumber() < 0.3)
					end
				end
			end
		end
	end
	box(CFrame.new(-28, 39, 496) * CFrame.Angles(0, math.rad(105), 0), 22, 20, 15, { -2.5, 5 })
	box(CFrame.new(-91, 39, 497) * CFrame.Angles(0, math.rad(-15), 0), 20, 20, 15, { -2.5, 5 })
	out.Parent = parent
end

function M.run()
	assert(game.PlaceId == 119765752663302, "run this in Test")
	assert(root:GetAttribute("Owner") == "jackon-jn", "Mortalis Owner is not jackon-jn")
	local old = root:FindFirstChild("Slice")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Slice"
	folder.Parent = root
	local sq = Vector3.new(-60, 28, 570)
	-- plaza under the spawn square (cobble disc, 0.25 above the ground)
	local disc = part(
		folder,
		"Plaza",
		Vector3.new(0.3, 56, 56),
		CFrame.new(-60, gy(-60, 570) + 0.2, 570) * CFrame.Angles(0, 0, math.rad(90)),
		"cobble",
		Color3.fromRGB(172, 160, 146)
	)
	disc.Shape = Enum.PartType.Cylinder
	disc.CanQuery = false
	questBoard(folder, -20, 556, sq)
	forge(folder, -100, 556, sq)
	signpost(folder, -60, 546)
	castleFront(folder)
	M.breakup(folder)
	return "slice built"
end

-- Dungeon entrance: a rocky mound with a cave mouth (terrain), a timber frame, torches and the DungeonEntrance part.
function M.cave()
	local cx, cz = -130, 700
	local y = gy(cx, cz)
	local T = workspace.Terrain
	T:FillBall(Vector3.new(cx, y + 2, cz), 30, Enum.Material.Rock)
	T:FillBall(Vector3.new(cx + 18, y, cz + 10), 22, Enum.Material.Rock)
	T:FillBall(Vector3.new(cx - 20, y, cz + 6), 20, Enum.Material.Slate)
	T:FillBall(Vector3.new(cx, y + 20, cz + 6), 16, Enum.Material.Rock)
	-- cave mouth facing north (-Z) towards the town: tunnel into the mound
	T:FillBlock(CFrame.new(cx, y + 5, cz - 18), Vector3.new(11, 10, 22), Enum.Material.Air)
	local f = root:FindFirstChild("Slice")
	assert(f, "run M.run() first")
	local m = Instance.new("Model")
	m.Name = "DungeonMouth"
	m.Parent = f
	local mz = cz - 28.5
	for _, dx in { -6.4, 6.4 } do
		part(m, "FramePost", Vector3.new(1.4, 11, 1.4), CFrame.new(cx + dx, y + 5.5, mz), "oak", OAK)
		lantern(m, Vector3.new(cx + dx * 1.7, y + 8, mz - 1.5))
	end
	part(m, "FrameBeam", Vector3.new(15, 1.6, 1.6), CFrame.new(cx, y + 11.2, mz), "oak", OAK)
	local glow = part(
		m,
		"DepthGlow",
		Vector3.new(6, 6, 0.2),
		CFrame.new(cx, y + 4, mz + 14),
		Enum.Material.Neon,
		Color3.fromRGB(110, 90, 255)
	)
	glow.Transparency = 0.6
	light(glow, Color3.fromRGB(120, 100, 255), 30, 1.8)
	local trig =
		part(m, "Entrance", Vector3.new(10, 8, 3), CFrame.new(cx, y + 4, mz - 2), Enum.Material.SmoothPlastic, IRON)
	trig.Transparency = 1
	trig.CanQuery = true
	trig:AddTag("DungeonEntrance")
	return "cave built at " .. cx .. "," .. y .. "," .. cz
end

return M
