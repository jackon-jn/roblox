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

-- icon = "quest" | "forge" | "dungeon"; iconLeft puts the icon at the left end of the board (else the right end)
local function sign(parent, cf, text, icon, iconLeft)
	local b = part(parent, "SignBoard", Vector3.new(12.6, 2.9, 0.5), cf, "oak", OAK)
	local ix = iconLeft and -5.2 or 5.2
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.CanvasSize, gui.LightInfluence = face, Vector2.new(504, 116), 0.15
		gui.Parent = b
		local t = Instance.new("TextLabel")
		t.Size, t.BackgroundTransparency, t.Text = UDim2.fromScale(0.78, 1), 1, text
		t.Position = UDim2.fromScale(iconLeft and 0.22 or 0, 0)
		t.Font, t.TextColor3, t.TextScaled = Enum.Font.Fondamento, Color3.fromRGB(246, 240, 218), true
		t.TextStrokeColor3, t.TextStrokeTransparency = Color3.fromRGB(30, 20, 12), 0.35
		t.Parent = gui
	end
	for _, s in { 1, -1 } do
		local function at(x, y, z)
			return b.CFrame * CFrame.new(ix + x, y, s * (0.3 + z))
		end
		if icon == "quest" then
			part(
				parent,
				"IconScroll",
				Vector3.new(1.9, 2.1, 0.12),
				at(0, 0, 0),
				Enum.Material.Fabric,
				Color3.fromRGB(232, 216, 172)
			)
			part(parent, "IconSeal", Vector3.new(0.55, 0.55, 0.1), at(0, -0.5, 0.1), Enum.Material.Fabric, RED)
		elseif icon == "forge" then
			part(
				parent,
				"IconAnvil",
				Vector3.new(2.2, 0.7, 0.2),
				at(0, 0.45, 0),
				Enum.Material.Metal,
				Color3.fromRGB(150, 150, 156)
			)
			part(
				parent,
				"IconAnvilBase",
				Vector3.new(1.1, 0.9, 0.2),
				at(0, -0.35, 0),
				Enum.Material.Metal,
				Color3.fromRGB(110, 110, 116)
			)
			part(
				parent,
				"IconSpark",
				Vector3.new(0.45, 0.45, 0.1),
				at(0.5, 1.0, 0.05),
				Enum.Material.Neon,
				Color3.fromRGB(255, 150, 60)
			)
		else
			part(parent, "IconFrame", Vector3.new(2.0, 2.3, 0.12), at(0, 0, 0), "stone", LIME)
			part(
				parent,
				"IconDoor",
				Vector3.new(1.1, 1.8, 0.12),
				at(0, -0.15, 0.08),
				Enum.Material.Slate,
				Color3.fromRGB(28, 24, 28)
			)
		end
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
	part(m, "Post", Vector3.new(1.3, 21, 1.3), CFrame.new(x, y + 10.5, z), "oak", OAK)
	part(m, "Finial", Vector3.new(2.4, 0.8, 2.4), CFrame.new(x, y + 21.2, z), "stone", LIME)
	lantern(m, Vector3.new(x, y + 22.8, z)) -- the sign is lit from above
	-- arrows point from the spawn square: quests east, forge west, dungeon south-west through the gate
	sign(m, CFrame.new(x + 6.6, y + 18, z + 1.2), "Quests  >", "quest", true)
	sign(m, CFrame.new(x - 6.6, y + 14.4, z + 1.2), "<  Forge", "forge", false)
	sign(m, CFrame.new(x, y + 10.8, z + 1.2) * CFrame.Angles(0, math.rad(8), 0), "Dungeon  v", "dungeon", true)
	part(m, "Footing", Vector3.new(4.4, 0.9, 4.4), CFrame.new(x, y + 0.45, z), "cobble", DARKSTONE)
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
-- the old window panes get dark warm glass + shutters, the side faces get the same windows, one cornice course on top.
-- Changed old parts keep their colour in attribute OrigColor so it can be reverted.
function M.breakup(parent)
	local STONE, WOOD = Enum.Material.Limestone, Enum.Material.WoodPlanks
	local LIGHT, GLASS = Color3.fromRGB(206, 194, 170), Color3.fromRGB(40, 32, 26)
	local out = Instance.new("Folder")
	out.Name = "Breakup"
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
	local function shutters(face, h)
		for _, sx in { -1, 1 } do
			bp(
				"Shutter",
				Vector3.new(1.1, h, 0.25),
				face * CFrame.new(sx * 1.85, 0, 0.15),
				WOOD,
				Color3.fromRGB(70, 52, 38),
				"DarkOakPlank"
			)
		end
	end
	local function manor(pos, rotDeg, w, h, d)
		local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(rotDeg), 0)
		local model
		for _, p in root:GetDescendants() do
			if p:IsA("BasePart") and (p.Position - pos).Magnitude < 1 and p.Size.Y == 20 then
				model = p.Parent
			end
		end
		for _, p in model:GetChildren() do
			if p:IsA("BasePart") and p.Material == Enum.Material.SmoothPlastic and math.abs(p.Size.Y - 4.4) < 0.1 then
				if not p:GetAttribute("OrigColor") then
					p:SetAttribute("OrigColor", p.Color)
				end
				p.Color, p.Reflectance = GLASS, 0.12
				shutters(p.CFrame, 4.4)
			end
		end
		for _, sx in { 1, -1 } do
			for _, ry in { -5, 5 } do
				for _, z in { -3.6, 3.6 } do
					local face = cf * CFrame.new(sx * (w / 2 + 0.05), ry, z) * CFrame.Angles(0, sx * math.pi / 2, 0)
					bp("WinPane", Vector3.new(2.4, 4.4, 0.3), face, Enum.Material.SmoothPlastic, GLASS).Reflectance =
						0.12
					bp(
						"Sill",
						Vector3.new(3.2, 0.4, 0.7),
						face * CFrame.new(0, -2.6, 0.2),
						STONE,
						LIGHT,
						"LimestoneBrick"
					)
					shutters(face, 4.4)
				end
			end
		end
		bp(
			"Cornice",
			Vector3.new(w + 2.4, 1.2, d + 2.4),
			cf * CFrame.new(0, h / 2 - 0.1, 0),
			STONE,
			LIGHT,
			"LimestoneBrick"
		)
	end
	manor(Vector3.new(-28, 39, 496), 105, 22, 20, 15)
	manor(Vector3.new(-91, 39, 497), -15, 20, 20, 15)
	out.Parent = parent
end

-- Look pass, steps 2 and 3: warm spot-lit lantern posts between the plaza and the south gate (inside the SafeZone,
-- radius 240 around -60,380; none beyond it), a cold glow at the cave mouth, two threshold pillars at the zone line.
function M.road(parent)
	local WOODC = Color3.fromRGB(60, 44, 32)
	local lanterns = Instance.new("Model")
	lanterns.Name = "RoadLanterns"
	lanterns.Parent = parent
	for _, z in { 600, 626 } do -- none in front of the spawn camera (#82 item 2)
		for _, x in { -66, -54 } do
			local y, side = gy(x, z), x < -60 and 1 or -1
			part(lanterns, "Post", Vector3.new(0.5, 9, 0.5), CFrame.new(x, y + 4.5, z), "oak", WOODC)
			part(lanterns, "Arm", Vector3.new(0.4, 0.4, 1.6), CFrame.new(x, y + 8.6, z + 0.8 * side), "oak", WOODC)
			local g = part(
				lanterns,
				"LanternGlow",
				Vector3.new(0.8, 1.2, 0.8),
				CFrame.new(x, y + 8, z + 1.6 * side),
				Enum.Material.Neon,
				Color3.fromRGB(255, 190, 110)
			)
			g.Transparency = 0.15
			for _, c in { { "LanternCap", 0.8 }, { "LanternBase", -0.8 } } do
				part(
					lanterns,
					c[1],
					Vector3.new(1.3, 0.25, 1.3),
					g.CFrame * CFrame.new(0, c[2], 0),
					Enum.Material.Metal,
					IRON
				)
			end
			local s = Instance.new("SpotLight")
			s.Face, s.Angle, s.Range, s.Brightness, s.Color, s.Shadows = Enum.NormalId.Bottom, 120, 26, 2.5, WARM, false
			s.Parent = g
		end
	end
	local cave = Instance.new("Model")
	cave.Name = "CaveGlow"
	cave.Parent = parent
	local pane = part(
		cave,
		"ColdPane",
		Vector3.new(4, 3.5, 0.3),
		CFrame.new(-130, 33.4, 673.4),
		Enum.Material.Neon,
		Color3.fromRGB(30, 110, 95)
	)
	pane.Transparency = 0.3
	local sl = Instance.new("SurfaceLight")
	sl.Face, sl.Angle, sl.Range, sl.Brightness, sl.Color, sl.Shadows =
		Enum.NormalId.Front, 140, 30, 3, Color3.fromRGB(80, 220, 190), false
	sl.Parent = pane
	local thr = Instance.new("Model")
	thr.Name = "Threshold"
	thr.Parent = parent
	for _, x in { -75, -45 } do
		local y = gy(x, 622)
		local p = part(thr, "Pillar", Vector3.new(3, 10, 3), CFrame.new(x, y + 5, 622), "stone", DARKSTONE)
		part(
			thr,
			"PillarCap",
			Vector3.new(4, 1, 4),
			CFrame.new(x, y + 10.5, 622),
			"stone",
			Color3.fromRGB(110, 102, 92)
		)
		for _, f in { { Enum.NormalId.Back, "Havenrest" }, { Enum.NormalId.Front, "The Wild" } } do
			local gui = Instance.new("SurfaceGui")
			gui.Face, gui.CanvasSize, gui.LightInfluence = f[1], Vector2.new(120, 200), 0.4
			gui.Parent = p
			local t = Instance.new("TextLabel")
			t.Size, t.BackgroundTransparency, t.Text = UDim2.fromScale(1, 1), 1, f[2]
			t.Font, t.TextColor3, t.TextScaled = Enum.Font.Fondamento, Color3.fromRGB(240, 220, 170), true
			t.Parent = gui
		end
	end
end

-- Look pass, step 5: LimestoneBrick on every Limestone part of Town.Walls and Town.Castle (555 parts on 2026-12-10).
-- Originals are kept in attributes OrigMaterial, OrigVariant, OrigColor; revert with M.revertWalls().
-- Value varies by up to 5% per wall segment (8 degrees around the town centre) or per castle block, never one colour per wall.
-- No MaterialService override: only these parts get the variant.
function M.walls()
	local centre = Vector3.new(-60, 0, 380)
	local mult = {}
	local function factor(key)
		if not mult[key] then
			mult[key] = 1
				+ Random.new(#key * 131 + string.byte(key, #key) * 7 + string.byte(key, 2)):NextNumber(-0.05, 0.05)
		end
		return mult[key]
	end
	local n = 0
	for _, g in { "Walls", "Castle" } do
		for _, d in root.Town[g]:GetDescendants() do
			if d:IsA("BasePart") and d.Material == Enum.Material.Limestone and d.MaterialVariant == "" then
				if d:GetAttribute("OrigMaterial") == nil then
					d:SetAttribute("OrigMaterial", d.Material.Name)
					d:SetAttribute("OrigVariant", d.MaterialVariant)
					d:SetAttribute("OrigColor", d.Color)
				end
				local key
				if g == "Walls" then
					local v = d.Position - centre
					key = "W" .. math.floor((math.deg(math.atan2(v.Z, v.X)) + 360) % 360 / 8)
				else
					local m = d:FindFirstAncestorOfClass("Model")
					key = "C" .. (m and m.Name or "x") .. math.floor(d.Position.X / 20) .. math.floor(d.Position.Z / 20)
				end
				local h, s, v = d.Color:ToHSV()
				d.Color = Color3.fromHSV(h, s, math.clamp(v * factor(key), 0, 1))
				d.MaterialVariant = "LimestoneBrick"
				n += 1
			end
		end
	end
	return n
end

-- Issue #82 item 2: rebuilds every Town "Lamp" with a lantern frame (cage, cap, base, glass, light), post heights
-- 8.4 to 9.6 and a bracket arm on alternate lamps. The lamp 6 studs in front of the spawn camera moves to (-30, 596),
-- behind the spawn. Props placed by mortalis_props.luau lamp(); its commons position is updated to match.
function M.lamps()
	local old = {}
	for _, m in root.Town:GetDescendants() do
		if m:IsA("Model") and m.Name == "Lamp" then
			table.insert(old, m)
		end
	end
	for i, m in old do
		local c = m:GetPivot().Position
		local pos = Vector3.new(c.X, gy(c.X, c.Z), c.Z)
		if (c - Vector3.new(-46, c.Y, 586)).Magnitude < 3 then
			pos = Vector3.new(-30, gy(-30, 596), 596)
		end
		local nm = Instance.new("Model")
		nm.Name = "Lamp"
		local h = 8.4 + (i * 7 % 5) * 0.3
		part(nm, "Plinth", Vector3.new(1.4, 0.6, 1.4), CFrame.new(pos + Vector3.new(0, 0.3, 0)), "stone", DARKSTONE)
		part(
			nm,
			"Post",
			Vector3.new(0.5, h, 0.5),
			CFrame.new(pos + Vector3.new(0, h / 2, 0)),
			Enum.Material.Metal,
			IRON,
			true
		)
		local lx = 0
		if i % 2 == 0 then
			lx = 1.3
			part(
				nm,
				"Arm",
				Vector3.new(1.4, 0.3, 0.3),
				CFrame.new(pos + Vector3.new(0.65, h - 0.2, 0)),
				Enum.Material.Metal,
				IRON
			)
		end
		lantern(nm, pos + Vector3.new(lx, h + 0.9, 0))
		nm.Parent = m.Parent
		m:Destroy()
	end
	return #old
end

-- Look pass, step 6: stepped dark-slate roofs (plain boxes, no collision) on the two south gate towers (4 layers)
-- and the two wall towers at z 529 (3 layers), so tower silhouettes differ.
function M.roofs()
	local rf = Instance.new("Model")
	rf.Name = "TowerRoofs"
	rf.Parent = root.Slice
	for _, t in root.Town.Walls:GetChildren() do
		local b
		for _, d in t:GetChildren() do
			if t.Name == "Tower" and d:IsA("BasePart") and d.Size.Y > 25 then
				b = d
			end
		end
		if b and (math.abs(b.Position.Z - 611) < 2 or math.abs(b.Position.Z - 529) < 2) then
			local gate = math.abs(b.Position.Z - 611) < 2
			local top = b.Position.Y + b.Size.Y / 2 + 2.6
			for i = 1, gate and 4 or 3 do
				local w = 13 - (i - 1) * (gate and 3.2 or 4)
				local p = Instance.new("Part")
				p.Name = "Roof" .. i
				p.Anchored, p.Material, p.Color = true, Enum.Material.Slate, Color3.fromRGB(52, 56, 66)
				p.Size = Vector3.new(w, 2.4, w)
				p.CFrame = CFrame.new(b.Position.X, top + (i - 0.5) * 2.4, b.Position.Z)
				p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
				p.Parent = rf
			end
		end
	end
end

function M.revertWalls()
	for _, d in root.Town:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("OrigMaterial") ~= nil then
			d.Material = Enum.Material[d:GetAttribute("OrigMaterial")]
			d.MaterialVariant = d:GetAttribute("OrigVariant")
			d.Color = d:GetAttribute("OrigColor")
			d:SetAttribute("OrigMaterial", nil)
		end
	end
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
	-- #82 item 3: the paving fades out: a dirt ring under the rim and mud/grass patches over it, so no hard circle
	local ring = part(
		folder,
		"PlazaDirt",
		Vector3.new(0.2, 68, 68),
		CFrame.new(-60, gy(-60, 570) + 0.12, 570) * CFrame.Angles(0, 0, math.rad(90)),
		Enum.Material.Ground,
		Color3.fromRGB(122, 98, 70)
	)
	ring.Shape = Enum.PartType.Cylinder
	local rng = Random.new(82)
	for _ = 1, 26 do
		local a, r, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(25, 33), rng:NextNumber(4, 11)
		local px, pz = -60 + r * math.cos(a), 570 + r * math.sin(a)
		local grass = rng:NextNumber() < 0.45
		local patch = part(
			folder,
			"PlazaPatch",
			Vector3.new(0.2, d, d * rng:NextNumber(0.6, 1)),
			CFrame.new(px, gy(px, pz) + 0.4, pz) * CFrame.Angles(0, a, math.rad(90)),
			if grass then Enum.Material.Grass else Enum.Material.Mud,
			if grass then Color3.fromRGB(146, 124, 62) else Color3.fromRGB(96, 74, 52)
		)
		patch.Shape = Enum.PartType.Cylinder
	end
	questBoard(folder, -38.8, 562.8, sq)
	forge(folder, -86.1, 564.5, sq)
	signpost(folder, -60, 546)
	castleFront(folder)
	M.breakup(folder)
	M.road(folder)
	M.walls()
	M.roofs()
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

-- Entrance polish (#82 item 5): doorway about twice as wide and tall, carved stone frame, braziers with real light,
-- a worn path from the road and a marker. Keeps the tagged Entrance part (only resized). Run after M.cave().
function M.cavePolish()
	local cx, cz = -130, 700
	local y = gy(cx, cz)
	local mz = cz - 28.5
	local mouth = root.Slice.DungeonMouth
	for _, d in mouth:GetChildren() do
		if d.Name ~= "Entrance" then
			d:Destroy()
		end
	end
	workspace.Terrain:FillBlock(CFrame.new(cx, y + 9, cz - 18), Vector3.new(21, 18, 24), Enum.Material.Air)
	local STONE, DARK = Color3.fromRGB(104, 100, 94), Color3.fromRGB(72, 70, 68)
	for _, dx in { -11.5, 11.5 } do
		part(mouth, "FramePost", Vector3.new(3.4, 21, 3.4), CFrame.new(cx + dx, y + 10.5, mz), "limestone", STONE)
		part(mouth, "FrameBase", Vector3.new(4.6, 2, 4.6), CFrame.new(cx + dx, y + 1, mz), "limestone", DARK)
		part(mouth, "FrameCap", Vector3.new(4.6, 1.4, 4.6), CFrame.new(cx + dx, y + 21.2, mz), "limestone", DARK)
		-- brazier: bowl on a post, flame and a real PointLight
		local bx = cx + dx * 1.45
		part(mouth, "BrazierPost", Vector3.new(0.9, 6, 0.9), CFrame.new(bx, y + 3, mz - 3), "oak", OAK)
		part(mouth, "BrazierBowl", Vector3.new(3, 1, 3), CFrame.new(bx, y + 6.4, mz - 3), Enum.Material.Metal, IRON)
		local fl = part(
			mouth,
			"Flame",
			Vector3.new(1.6, 2.2, 1.6),
			CFrame.new(bx, y + 7.8, mz - 3),
			Enum.Material.Neon,
			Color3.fromRGB(255, 160, 70)
		)
		light(fl, Color3.fromRGB(255, 150, 70), 34, 2.2)
	end
	part(mouth, "Lintel", Vector3.new(28, 3.2, 3.6), CFrame.new(cx, y + 22.4, mz), "limestone", STONE)
	part(mouth, "Keystone", Vector3.new(4, 4.4, 4), CFrame.new(cx, y + 22.4, mz - 0.3), "limestone", DARK)
	for k = -2, 2 do -- carved teeth under the lintel
		part(
			mouth,
			"Tooth",
			Vector3.new(1.6, 2.2, 1.6),
			CFrame.new(cx + k * 4.4, y + 19.8, mz - 0.4),
			"limestone",
			DARK
		)
	end
	local glow = part(
		mouth,
		"DepthGlow",
		Vector3.new(12, 12, 0.2),
		CFrame.new(cx, y + 8, mz + 14),
		Enum.Material.Neon,
		Color3.fromRGB(110, 90, 255)
	)
	glow.Transparency = 0.6
	light(glow, Color3.fromRGB(120, 100, 255), 36, 2)
	local trig = mouth.Entrance
	trig.Size, trig.CFrame = Vector3.new(20, 16, 3), CFrame.new(cx, y + 8, mz - 2)
	-- worn path from the gate road, with a skull-pole marker beside the doorway
	local from, to = Vector3.new(-60, 0, 618), Vector3.new(cx, 0, mz - 10)
	local rng = Random.new(5)
	for i = 0, 40 do
		local t = i / 40
		local x = from.X + (to.X - from.X) * t + rng:NextNumber(-3, 3)
		local z = from.Z + (to.Z - from.Z) * t + rng:NextNumber(-3, 3)
		local p = part(
			mouth,
			"PathPatch",
			Vector3.new(0.3, rng:NextNumber(7, 11), rng:NextNumber(7, 11)),
			CFrame.new(x, gy(x, z) + 0.15, z) * CFrame.Angles(0, rng:NextNumber(0, 3), math.rad(90)),
			Enum.Material.Mud,
			Color3.fromRGB(100, 80, 58)
		)
		p.Shape = Enum.PartType.Cylinder
	end
	local px, pz = cx + 22, mz - 14
	part(mouth, "MarkerPole", Vector3.new(0.8, 16, 0.8), CFrame.new(px, gy(px, pz) + 8, pz), "oak", OAK)
	banner(mouth, Vector3.new(px, gy(px, pz) + 13, pz), 4, 8)
	return "entrance polished"
end

return M
