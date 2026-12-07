--!nonstrict
-- Mortalis (World 1) props and placement. A build tool, not game code: never synced by Rojo.
-- Everything is plain Parts (no uploaded meshes). Put this in ServerStorage.MortalisProps, then:
-- local P = require(it)(T); P.town(); P.camps(); P.bridges(); for b = 0, 7 do P.nature(b) end; P.markers()

return function(T)
	local P = {}
	local E = Enum.Material
	local area = workspace:FindFirstChild("Map"):FindFirstChild("Mortalis")
	local rng = Random.new(1337)

	local function rgb(r, g, b)
		return Color3.fromRGB(r, g, b)
	end

	local function part(parent, size, cf, color, mat, decor, shape)
		local p = Instance.new("Part")
		if shape then
			p.Shape = shape
		end
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat or E.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if decor then
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
		end
		p.Parent = parent
		return p
	end
	P.part = part

	local function wedge(parent, size, cf, color, mat)
		local w = Instance.new("WedgePart")
		w.Anchored = true
		w.Size = size
		w.CFrame = cf
		w.Color = color
		w.Material = mat or E.SmoothPlastic
		w.Parent = parent
		return w
	end

	local function blob(parent, size, cf, color, shadow)
		local p = part(parent, size, cf, color, E.SmoothPlastic, true)
		p.CastShadow = shadow
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		return p
	end

	local function model(name, parent, pivot)
		local m = Instance.new("Model")
		m.Name = name
		m.WorldPivot = pivot
		m.Parent = parent
		return m
	end

	local RAY = RaycastParams.new()
	RAY.FilterType = Enum.RaycastFilterType.Include
	RAY.FilterDescendantsInstances = { workspace.Terrain }
	RAY.IgnoreWater = true

	local function ground(x, z)
		local r = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -800, 0), RAY)
		if r then
			return r.Position.Y, r.Normal
		end
		return T.height(x, z), Vector3.yAxis
	end
	P.ground = ground

	local function at(x, z, yaw, sink)
		local y = ground(x, z)
		return CFrame.new(x, y - (sink or 0), z) * CFrame.Angles(0, yaw, 0)
	end
	P.at = at

	local function folder(name)
		return area:FindFirstChild(name)
	end

	local BARK = rgb(104, 74, 52)
	local function oak(parent, cf, s)
		local m = model("Oak", parent, cf)
		local th = 9 * s
		part(
			m,
			Vector3.new(th + 2, 1.8 * s, 1.8 * s),
			cf * CFrame.new(0, th / 2 - 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
			BARK,
			E.Wood,
			false,
			Enum.PartType.Cylinder
		)
		local g = rng:NextNumber(-12, 12)
		local base = rgb(78 + g, 148 + g, 58 + g // 2)
		blob(m, Vector3.new(13, 10, 13) * s, cf * CFrame.new(0, th + 3 * s, 0), base, true)
		blob(
			m,
			Vector3.new(9, 7, 9) * s,
			cf * CFrame.new(3.5 * s, th + 6 * s, 1.5 * s),
			base:Lerp(rgb(150, 200, 90), 0.25),
			false
		)
		blob(
			m,
			Vector3.new(8, 6, 8) * s,
			cf * CFrame.new(-3 * s, th + 1.5 * s, -2.5 * s),
			base:Lerp(rgb(40, 90, 40), 0.25),
			false
		)
	end
	P.oak = oak

	local function pine(parent, cf, s)
		local m = model("Pine", parent, cf)
		local th = 5 * s
		part(
			m,
			Vector3.new(th + 2, 1.3 * s, 1.3 * s),
			cf * CFrame.new(0, th / 2 - 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
			BARK,
			E.Wood,
			false,
			Enum.PartType.Cylinder
		)
		local g = rng:NextNumber(-10, 10)
		local c = rgb(44 + g, 104 + g, 70 + g)
		blob(m, Vector3.new(10, 8, 10) * s, cf * CFrame.new(0, th + 3 * s, 0), c, true)
		blob(m, Vector3.new(7.5, 7, 7.5) * s, cf * CFrame.new(0, th + 8 * s, 0), c:Lerp(rgb(90, 150, 90), 0.15), false)
		blob(
			m,
			Vector3.new(4.5, 6, 4.5) * s,
			cf * CFrame.new(0, th + 12.5 * s, 0),
			c:Lerp(rgb(110, 170, 100), 0.25),
			false
		)
	end
	P.pine = pine

	local function bush(parent, cf, s)
		local g = rng:NextNumber(-12, 12)
		local b =
			blob(parent, Vector3.new(6, 3.6, 6) * s, cf * CFrame.new(0, 1.2 * s, 0), rgb(70 + g, 132 + g, 52), false)
		b.Name = "Bush"
	end

	local function boulder(x, z, r)
		local y = ground(x, z)
		workspace.Terrain:FillBall(
			Vector3.new(x, y + r * 0.25, z),
			r,
			if rng:NextNumber() < 0.5 then E.Rock else E.Slate
		)
	end

	function P.nature(band)
		local forest = folder("Forest")
		local nat = folder("Nature")
		local CELL = 17
		local z0 = -T.HALF + band * 256
		for gz = z0, z0 + 256 - CELL, CELL do
			for gx = -T.HALF, T.HALF - CELL, CELL do
				local x = gx + rng:NextNumber(2, CELL - 2)
				local z = gz + rng:NextNumber(2, CELL - 2)
				local edge = math.max(math.abs(x), math.abs(z))
				local blocked = edge > 990
					or T.roadDist(x, z) < T.ROAD_W + 7
					or T.riverDist(x, z) < 26
					or T.lakeDist(x, z) < 1.3
					or (Vector2.new(x, z) - T.TOWN).Magnitude < T.TOWN_R + 70
				if not blocked then
					for _, c in T.CAMPS do
						if (Vector2.new(x, z) - c).Magnitude < T.CAMP_R + 12 then
							blocked = true
						end
					end
				end
				if not blocked then
					local y, n = ground(x, z)
					if n.Y > 0.82 and y > T.WATER + 2 then
						local f = T.forest(x, z)
						local mtn = T.mountain(z)
						local roll = rng:NextNumber()
						local yaw = rng:NextNumber(0, 2 * math.pi)
						local cf = CFrame.new(x, y - 0.3, z) * CFrame.Angles(0, yaw, 0)
						local s = rng:NextNumber(0.8, 1.35)
						if mtn > 0.15 and y < 200 then
							if roll < 0.22 * (1 - mtn * 0.6) then
								pine(forest, cf, s)
							elseif roll < 0.25 then
								boulder(x, z, rng:NextNumber(3, 7))
							end
						elseif f > 0.35 then
							if roll < f * 0.62 then
								if rng:NextNumber() < 0.35 then
									pine(forest, cf, s)
								else
									oak(forest, cf, s)
								end
							elseif roll < f * 0.62 + 0.12 then
								bush(nat, cf, s)
							elseif roll < f * 0.62 + 0.14 then
								boulder(x, z, rng:NextNumber(2.5, 5))
							end
						else
							if roll < 0.018 then
								oak(forest, cf, s * 1.15)
							elseif roll < 0.05 then
								bush(nat, cf, s)
							elseif roll < 0.058 then
								boulder(x, z, rng:NextNumber(2, 4.5))
							end
						end
					end
				end
			end
			task.wait()
		end
	end

	local TIMBER = rgb(88, 62, 44)
	local STONE = rgb(140, 134, 126)
	local PLASTERS = { rgb(238, 228, 205), rgb(226, 212, 182), rgb(232, 222, 214), rgb(222, 206, 170) }
	local ROOFS = { rgb(160, 70, 52), rgb(76, 88, 118), rgb(122, 84, 60), rgb(150, 92, 56) }

	local function roof(m, cf, w, d, wallTop, rh, color, fill, roofMat, fillMat)
		roofMat = roofMat or E.RoofShingles
		fillMat = fillMat or E.Plaster
		local oh = 1.5
		local half = d / 2 + oh
		wedge(m, Vector3.new(w + 2 * oh, rh, half), cf * CFrame.new(0, wallTop + rh / 2, -half / 2), color, roofMat)
		wedge(
			m,
			Vector3.new(w + 2 * oh, rh, half),
			cf * CFrame.new(0, wallTop + rh / 2, half / 2) * CFrame.Angles(0, math.pi, 0),
			color,
			roofMat
		)
		local gh = rh - 0.6
		wedge(m, Vector3.new(w + 0.2, gh, d / 2), cf * CFrame.new(0, wallTop + gh / 2, -d / 4), fill, fillMat)
		wedge(
			m,
			Vector3.new(w + 0.2, gh, d / 2),
			cf * CFrame.new(0, wallTop + gh / 2, d / 4) * CFrame.Angles(0, math.pi, 0),
			fill,
			fillMat
		)
	end

	local function house(parent, name, cf, w, d, floors)
		local m = model(name, parent, cf)
		local plaster = PLASTERS[rng:NextInteger(1, #PLASTERS)]
		local roofC = ROOFS[rng:NextInteger(1, #ROOFS)]
		local wh = 9 * floors
		part(m, Vector3.new(w + 1, 4, d + 1), cf * CFrame.new(0, 0, 0), STONE, E.Cobblestone)
		part(m, Vector3.new(w, wh, d), cf * CFrame.new(0, 2 + wh / 2, 0), plaster, E.Plaster)
		local top = 2 + wh
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				part(
					m,
					Vector3.new(1.1, wh, 1.1),
					cf * CFrame.new(sx * w / 2, 2 + wh / 2, sz * d / 2),
					TIMBER,
					E.Wood,
					true
				)
			end
		end
		for f = 1, floors do
			local y = 2 + 9 * f - 0.4
			part(m, Vector3.new(w + 0.6, 0.8, 0.6), cf * CFrame.new(0, y, -d / 2), TIMBER, E.Wood, true)
			part(m, Vector3.new(w + 0.6, 0.8, 0.6), cf * CFrame.new(0, y, d / 2), TIMBER, E.Wood, true)
			part(m, Vector3.new(0.6, 0.8, d + 0.6), cf * CFrame.new(-w / 2, y, 0), TIMBER, E.Wood, true)
			part(m, Vector3.new(0.6, 0.8, d + 0.6), cf * CFrame.new(w / 2, y, 0), TIMBER, E.Wood, true)
		end
		part(m, Vector3.new(4, 7, 0.4), cf * CFrame.new(0, 2 + 3.5, -d / 2 - 0.2), rgb(96, 60, 38), E.WoodPlanks, true)
		part(m, Vector3.new(5, 0.6, 0.6), cf * CFrame.new(0, 2 + 7.2, -d / 2 - 0.3), TIMBER, E.Wood, true)
		local glass = rgb(70, 96, 120)
		for f = 1, floors do
			local y = 2 + 9 * (f - 1) + 5
			for _, wx in { -w / 2 + 3.5, w / 2 - 3.5 } do
				part(m, Vector3.new(2.6, 2.8, 0.3), cf * CFrame.new(wx, y, -d / 2 - 0.15), glass, E.SmoothPlastic, true)
				part(m, Vector3.new(2.6, 2.8, 0.3), cf * CFrame.new(wx, y, d / 2 + 0.15), glass, E.SmoothPlastic, true)
			end
		end
		roof(m, cf, w, d, top, math.min(d * 0.55, 9), roofC, plaster)
		part(m, Vector3.new(2.2, 7, 2.2), cf * CFrame.new(w / 2 - 3, top + 4, d / 5), rgb(120, 92, 80), E.Brick)
		return m
	end
	P.house = house

	local function lamp(parent, cf)
		local m = model("Lamp", parent, cf)
		part(m, Vector3.new(0.6, 9, 0.6), cf * CFrame.new(0, 4.5, 0), rgb(50, 46, 44), E.Metal)
		local l = part(m, Vector3.new(1.4, 1.6, 1.4), cf * CFrame.new(0, 9.6, 0), rgb(255, 196, 110), E.Neon, true)
		local light = Instance.new("PointLight")
		light.Range = 18
		light.Brightness = 1.2
		light.Color = rgb(255, 190, 120)
		light.Shadows = false
		light.Parent = l
	end

	local function stall(parent, cf, cloth)
		local m = model("Stall", parent, cf)
		for _, sx in { -3.5, 3.5 } do
			for _, sz in { -2.5, 2.5 } do
				part(m, Vector3.new(0.5, 8, 0.5), cf * CFrame.new(sx, 4, sz), TIMBER, E.Wood, true)
			end
		end
		part(m, Vector3.new(7.6, 3, 2), cf * CFrame.new(0, 1.5, -1.5), rgb(150, 110, 74), E.WoodPlanks)
		local top = wedge(
			m,
			Vector3.new(8.4, 1.6, 6.4),
			cf * CFrame.new(0, 8.8, 0) * CFrame.Angles(0, math.pi, 0),
			cloth,
			E.Fabric
		)
		top.CanCollide = false
		part(m, Vector3.new(1.6, 1.2, 1.4), cf * CFrame.new(-2, 3.6, -1.5), rgb(220, 120, 60), E.SmoothPlastic, true)
		part(m, Vector3.new(1.6, 1.2, 1.4), cf * CFrame.new(1.8, 3.6, -1.4), rgb(200, 180, 90), E.SmoothPlastic, true)
	end

	local function well(parent, cf)
		local m = model("Well", parent, cf)
		part(
			m,
			Vector3.new(3, 8, 8),
			cf * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
			STONE,
			E.Cobblestone,
			false,
			Enum.PartType.Cylinder
		)
		part(
			m,
			Vector3.new(0.2, 6.4, 6.4),
			cf * CFrame.new(0, 2.4, 0) * CFrame.Angles(0, 0, math.pi / 2),
			rgb(60, 120, 150),
			E.SmoothPlastic,
			true,
			Enum.PartType.Cylinder
		)
		part(m, Vector3.new(0.6, 7, 0.6), cf * CFrame.new(-3.4, 5, 0), TIMBER, E.Wood, true)
		part(m, Vector3.new(0.6, 7, 0.6), cf * CFrame.new(3.4, 5, 0), TIMBER, E.Wood, true)
		part(m, Vector3.new(7.4, 0.5, 0.5), cf * CFrame.new(0, 7, 0), TIMBER, E.Wood, true)
		local rC = ROOFS[1]
		wedge(m, Vector3.new(8.6, 2, 3), cf * CFrame.new(0, 9, -1.5), rC, E.RoofShingles).CanCollide = false
		wedge(m, Vector3.new(8.6, 2, 3), cf * CFrame.new(0, 9, 1.5) * CFrame.Angles(0, math.pi, 0), rC, E.RoofShingles).CanCollide =
			false
	end

	local WALL = rgb(146, 140, 130)
	local NOBLE_STONE = { rgb(214, 206, 188), rgb(222, 214, 198), rgb(204, 194, 176) }
	local INNER = rgb(196, 188, 172)
	local ROYAL = rgb(40, 70, 160)
	local GOLD = rgb(226, 184, 70)
	local SLATE = { rgb(70, 82, 110), rgb(84, 88, 104), rgb(58, 68, 96) }
	local THATCH = { rgb(186, 156, 92), rgb(172, 142, 84), rgb(158, 128, 78) }
	local PLANKS = { rgb(128, 100, 72), rgb(112, 92, 72), rgb(140, 112, 80), rgb(100, 84, 66) }
	local CYL = Enum.PartType.Cylinder
	local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

	-- hanging banner on a face whose normal is local -Z
	local function banner(parent, cf, h, color, trim)
		part(parent, Vector3.new(3.6, h, 0.3), cf, color, E.Fabric, true)
		part(parent, Vector3.new(3.7, 0.8, 0.35), cf * CFrame.new(0, -h / 2 + 0.6, 0), trim, E.Fabric, true)
	end

	local function flag(parent, cf, color)
		part(parent, Vector3.new(0.4, 12, 0.4), cf * CFrame.new(0, 6, 0), rgb(60, 58, 56), E.Metal, true)
		part(parent, Vector3.new(6, 3.6, 0.2), cf * CFrame.new(3.2, 10, 0), color, E.Fabric, true)
	end

	local function sqTower(parent, cf, size, h, color, mat)
		local m = model("Tower", parent, cf)
		part(m, Vector3.new(size, h + 4, size), cf * CFrame.new(0, h / 2 - 2, 0), color, mat)
		part(
			m,
			Vector3.new(size + 2, 1.6, size + 2),
			cf * CFrame.new(0, h - 0.8, 0),
			color:Lerp(rgb(0, 0, 0), 0.1),
			mat
		)
		local o = size / 2
		for _, p in { { -o, -o }, { o, -o }, { -o, o }, { o, o }, { 0, -o }, { 0, o }, { -o, 0 }, { o, 0 } } do
			part(m, Vector3.new(2.4, 2.6, 2.4), cf * CFrame.new(p[1], h + 1.3, p[2]), color, mat, true)
		end
		return m
	end

	local function rTower(parent, cf, d, h, color, mat, withFlag)
		local m = model("Tower", parent, cf)
		part(m, Vector3.new(h + 4, d, d), cf * CFrame.new(0, h / 2 - 2, 0) * UPRIGHT, color, mat, false, CYL)
		part(
			m,
			Vector3.new(1.6, d + 2, d + 2),
			cf * CFrame.new(0, h - 0.8, 0) * UPRIGHT,
			color:Lerp(rgb(0, 0, 0), 0.1),
			mat,
			false,
			CYL
		)
		for i = 0, 7 do
			local a = i / 8 * 2 * math.pi
			part(
				m,
				Vector3.new(2.2, 2.6, 2.2),
				cf * CFrame.new((d / 2) * math.cos(a), h + 1.3, (d / 2) * math.sin(a)),
				color,
				mat,
				true
			)
		end
		if withFlag then
			flag(m, cf * CFrame.new(0, h, 0), ROYAL)
		end
		return m
	end

	-- merlons along the top of a wall of length len (local X), top at y
	local function crenels(m, cf, len, y, thick, color, mat)
		local count = math.max(2, math.floor(len / 5))
		for k = 1, count do
			part(
				m,
				Vector3.new(2.4, 2.6, thick + 0.4),
				cf * CFrame.new(-len / 2 + (k - 0.5) * len / count, y + 1.3, 0),
				color,
				mat,
				true
			)
		end
	end

	-- ring wall around the town centre with gates on the 4 streets (E, S, W, N)
	local function ringWall(parent, R, h, thick, color, mat, segs, outer)
		local c = T.TOWN
		local gate = 12 / R
		for i = 0, segs - 1 do
			local a = (i + 0.5) / segs * 2 * math.pi
			local near = false
			for k = 0, 3 do
				if math.abs((a - k * math.pi / 2 + math.pi) % (2 * math.pi) - math.pi) < gate then
					near = true
				end
			end
			if not near then
				local x, z = c.X + R * math.cos(a), c.Y + R * math.sin(a)
				local y = ground(x, z)
				local len = 2 * math.pi * R / segs + 0.8
				local cf = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(c.X, y, c.Y))
				local m = model("Wall", parent, cf)
				part(m, Vector3.new(len, h + 4, thick), cf * CFrame.new(0, h / 2 - 2, 0), color, mat)
				part(
					m,
					Vector3.new(len, 1, thick + 2),
					cf * CFrame.new(0, h - 0.5, 0),
					color:Lerp(rgb(0, 0, 0), 0.08),
					mat,
					true
				)
				crenels(m, cf, len, h, thick, color, mat)
			end
			if i % 16 == 15 then
				task.wait()
			end
		end
		for k = 0, 3 do
			local ga = k * math.pi / 2
			for _, side in { -1, 1 } do
				local a = ga + side * (gate + 6 / R)
				local x, z = c.X + R * math.cos(a), c.Y + R * math.sin(a)
				local gy = ground(x, z)
				local t = sqTower(
					parent,
					CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y)),
					11,
					h + 9,
					color,
					mat
				)
				banner(
					t,
					CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
						* CFrame.new(0, h - 2, 5.7)
						* CFrame.Angles(0, math.pi, 0),
					9,
					ROYAL,
					GOLD
				)
			end
			local x, z = c.X + R * math.cos(ga), c.Y + R * math.sin(ga)
			local gy = ground(x, z)
			local cf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
			local m = model("Gate", parent, cf)
			part(m, Vector3.new(2 * R * math.sin(gate) + 4, 5, thick + 1), cf * CFrame.new(0, h - 2.5, 0), color, mat)
			crenels(m, cf, 2 * R * math.sin(gate) + 4, h, thick, color, mat)
			for bx = -9, 9, 3 do
				part(m, Vector3.new(0.5, 4, 0.5), cf * CFrame.new(bx, h - 7, 0), rgb(50, 48, 46), E.Metal, true)
			end
		end
		if outer then
			for k = 0, 3 do
				local a = math.pi / 4 + k * math.pi / 2
				local x, z = c.X + R * math.cos(a), c.Y + R * math.sin(a)
				local gy = ground(x, z)
				rTower(
					parent,
					CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y)),
					14,
					h + 10,
					color,
					mat,
					true
				)
			end
		end
	end

	-- royal castle on the hill: curtain wall, corner towers, gatehouse, keep, great hall
	local function castle(parent)
		local c = T.TOWN
		local y = ground(c.X, c.Y)
		local base = CFrame.new(c.X, y, c.Y) -- gate faces south (+Z), towards the main street
		local S, H = 72, 22
		local stone = rgb(198, 190, 174)
		local walls = model("CurtainWall", parent, base)
		local function wallSeg(len, cf)
			part(walls, Vector3.new(len, H + 4, 5), cf * CFrame.new(0, H / 2 - 2, 0), stone, E.Limestone)
			crenels(walls, cf, len, H, 5, stone, E.Limestone)
		end
		wallSeg(S, base * CFrame.new(0, 0, -S / 2))
		wallSeg(S, base * CFrame.new(S / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0))
		wallSeg(S, base * CFrame.new(-S / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0))
		wallSeg(S / 2 - 8, base * CFrame.new(S / 4 + 4, 0, S / 2))
		wallSeg(S / 2 - 8, base * CFrame.new(-S / 4 - 4, 0, S / 2))
		local gh = model("Gatehouse", parent, base * CFrame.new(0, 0, S / 2))
		part(gh, Vector3.new(16, 6, 6), base * CFrame.new(0, H - 3, S / 2), stone, E.Limestone)
		for bx = -6, 6, 2 do
			part(gh, Vector3.new(0.5, 5, 0.5), base * CFrame.new(bx, H - 8, S / 2), rgb(50, 48, 46), E.Metal, true)
		end
		for _, sx in { -1, 1 } do
			sqTower(parent, base * CFrame.new(sx * 12, 0, S / 2 + 1), 9, H + 8, stone, E.Limestone)
			banner(gh, base * CFrame.new(sx * 12, H - 2, S / 2 + 5.7) * CFrame.Angles(0, math.pi, 0), 10, ROYAL, GOLD)
		end
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				rTower(parent, base * CFrame.new(sx * S / 2, 0, sz * S / 2), 14, H + 12, stone, E.Limestone, true)
			end
		end
		task.wait()
		-- keep
		local keep = model("Keep", parent, base * CFrame.new(-6, 0, -12))
		local kcf = base * CFrame.new(-6, 0, -12)
		local KH = 46
		part(keep, Vector3.new(30, KH + 4, 26), kcf * CFrame.new(0, KH / 2 - 2, 0), rgb(206, 198, 182), E.Limestone)
		part(
			keep,
			Vector3.new(32, 1.6, 28),
			kcf * CFrame.new(0, KH - 0.8, 0),
			stone:Lerp(rgb(0, 0, 0), 0.1),
			E.Limestone
		)
		crenels(keep, kcf * CFrame.new(0, 0, -13), 30, KH, 2, stone, E.Limestone)
		crenels(keep, kcf * CFrame.new(0, 0, 13), 30, KH, 2, stone, E.Limestone)
		crenels(keep, kcf * CFrame.new(-15, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), 26, KH, 2, stone, E.Limestone)
		crenels(keep, kcf * CFrame.new(15, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), 26, KH, 2, stone, E.Limestone)
		local dark = rgb(40, 44, 56)
		for _, wy in { 14, 25, 36 } do
			for _, wx in { -9, 0, 9 } do
				part(keep, Vector3.new(1.8, 5, 0.3), kcf * CFrame.new(wx, wy, 13.15), dark, E.SmoothPlastic, true)
			end
		end
		part(keep, Vector3.new(6, 10, 0.4), kcf * CFrame.new(0, 5, 13.2), rgb(80, 52, 34), E.WoodPlanks, true)
		for _, bx in { -6, 6 } do
			banner(keep, kcf * CFrame.new(bx, 32, 13.4) * CFrame.Angles(0, math.pi, 0), 16, ROYAL, GOLD)
		end
		flag(keep, kcf * CFrame.new(0, KH, 0), ROYAL)
		for _, sx in { -1, 1 } do
			rTower(parent, kcf * CFrame.new(sx * 15, 0, -13), 9, KH + 10, stone, E.Limestone, true)
		end
		-- great hall along the east wall (ridge along Z)
		local hcf = base * CFrame.new(21, 0, 8) * CFrame.Angles(0, math.pi / 2, 0)
		local hall = model("GreatHall", parent, hcf)
		part(hall, Vector3.new(30, 16, 14), hcf * CFrame.new(0, 8 - 0.5, 0), rgb(214, 206, 188), E.Limestone)
		roof(hall, hcf, 30, 14, 15.5, 8, SLATE[1], rgb(214, 206, 188), E.Slate, E.Limestone)
		part(hall, Vector3.new(4, 7, 0.4), hcf * CFrame.new(0, 3.5, -7.2), rgb(80, 52, 34), E.WoodPlanks, true)
	end

	-- noble manor: stone walls, slate roof, quoins, tall windows, steps; door on local -Z
	local function manor(parent, cf, w, d, floors)
		local m = model("Manor", parent, cf)
		local wallC = NOBLE_STONE[rng:NextInteger(1, #NOBLE_STONE)]
		local roofC = SLATE[rng:NextInteger(1, #SLATE)]
		local wh = 10 * floors
		part(m, Vector3.new(w + 2, 4, d + 2), cf, rgb(150, 144, 136), E.Cobblestone)
		part(m, Vector3.new(w, wh, d), cf * CFrame.new(0, 2 + wh / 2, 0), wallC, E.Limestone)
		local q = wallC:Lerp(rgb(90, 86, 80), 0.35)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				part(
					m,
					Vector3.new(1.6, wh, 1.6),
					cf * CFrame.new(sx * w / 2, 2 + wh / 2, sz * d / 2),
					q,
					E.Limestone,
					true
				)
			end
		end
		for f = 1, floors do
			local y = 2 + 10 * f - 0.4
			part(m, Vector3.new(w + 0.8, 0.8, d + 0.8), cf * CFrame.new(0, y, 0), q, E.Limestone, true)
			for wx = -w / 2 + 3.5, w / 2 - 3.4, (w - 7) / 2 do
				if f > 1 or math.abs(wx) > 2 then
					for _, sz in { -1, 1 } do
						part(
							m,
							Vector3.new(2.4, 4.4, 0.3),
							cf * CFrame.new(wx, 2 + 10 * (f - 1) + 5, sz * (d / 2 + 0.15)),
							rgb(60, 80, 110),
							E.SmoothPlastic,
							true
						)
						part(
							m,
							Vector3.new(3.2, 0.4, 0.7),
							cf * CFrame.new(wx, 2 + 10 * (f - 1) + 2.6, sz * (d / 2 + 0.3)),
							q,
							E.Limestone,
							true
						)
					end
				end
			end
		end
		part(m, Vector3.new(5, 8, 0.4), cf * CFrame.new(0, 6, -d / 2 - 0.2), rgb(70, 44, 30), E.WoodPlanks, true)
		part(m, Vector3.new(8, 1, 3), cf * CFrame.new(0, 1.5, -d / 2 - 1.5), rgb(160, 154, 144), E.Limestone)
		banner(
			m,
			cf * CFrame.new(0, 2 + wh - 3, -d / 2 - 0.4),
			5,
			if rng:NextNumber() < 0.5 then rgb(120, 30, 40) else rgb(30, 90, 60),
			GOLD
		)
		local top = 2 + wh
		roof(m, cf, w, d, top, math.min(d * 0.6, 10), roofC, wallC, E.Slate, E.Limestone)
		for _, sx in { -1, 1 } do
			part(
				m,
				Vector3.new(2.4, 8, 2.4),
				cf * CFrame.new(sx * (w / 2 - 3), top + 4, d / 6),
				rgb(150, 140, 128),
				E.Limestone
			)
		end
		return m
	end

	-- poor hut: plank walls, thatch roof; door on local -Z
	local function hut(parent, cf, w, d)
		local m = model("Hut", parent, cf)
		local wallC = PLANKS[rng:NextInteger(1, #PLANKS)]
		local wh = rng:NextNumber(6.5, 8)
		part(m, Vector3.new(w, wh + 1, d), cf * CFrame.new(0, wh / 2 - 0.5, 0), wallC, E.WoodPlanks)
		for _, sx in { -1, 1 } do
			part(m, Vector3.new(0.8, wh, 0.8), cf * CFrame.new(sx * w / 2, wh / 2, -d / 2), BARK, E.Wood, true)
		end
		part(
			m,
			Vector3.new(3, 5.5, 0.3),
			cf * CFrame.new(-w / 5, 2.75, -d / 2 - 0.15),
			rgb(58, 42, 30),
			E.WoodPlanks,
			true
		)
		part(
			m,
			Vector3.new(1.8, 1.6, 0.3),
			cf * CFrame.new(w / 4, wh * 0.6, -d / 2 - 0.15),
			rgb(86, 66, 46),
			E.WoodPlanks,
			true
		)
		local th = THATCH[rng:NextInteger(1, #THATCH)]
		roof(m, cf, w, d, wh, d * 0.55, th, wallC, E.Grass, E.WoodPlanks)
		if rng:NextNumber() < 0.35 then
			part(
				m,
				Vector3.new(2.4, 2.4, 2.4),
				cf * CFrame.new(w / 2 + 1.6, 1.2, -d / 2 + 1),
				rgb(150, 112, 70),
				E.WoodPlanks
			)
		end
		return m
	end

	-- slum shack: patched walls, rusty lean-to roof; open side on local -Z
	local function shack(parent, cf)
		local m = model("Shack", parent, cf)
		local w, d = rng:NextNumber(7, 10), rng:NextNumber(6, 8)
		local function pc()
			return PLANKS[rng:NextInteger(1, #PLANKS)]:Lerp(rgb(70, 66, 60), rng:NextNumber(0, 0.4))
		end
		part(m, Vector3.new(w, 7, 0.6), cf * CFrame.new(0, 3, d / 2), pc(), E.WoodPlanks)
		part(m, Vector3.new(0.6, 6, d), cf * CFrame.new(-w / 2, 2.6, 0), pc(), E.WoodPlanks)
		part(m, Vector3.new(0.6, 6, d), cf * CFrame.new(w / 2, 2.6, 0), pc(), E.WoodPlanks)
		part(m, Vector3.new(w * 0.4, 3, 0.6), cf * CFrame.new(w * 0.3, 1.5, -d / 2), pc(), E.WoodPlanks)
		part(
			m,
			Vector3.new(w + 1.2, 0.4, d + 1.6),
			cf * CFrame.new(0, 6.4, -0.3) * CFrame.Angles(-0.12, 0, 0),
			rgb(122, 92, 74),
			E.CorrodedMetal
		)
		part(m, Vector3.new(0.4, 5.8, 0.4), cf * CFrame.new(-w / 2 + 0.3, 2.9, -d / 2), BARK, E.Wood, true)
		part(m, Vector3.new(0.4, 5.8, 0.4), cf * CFrame.new(w / 2 - 0.3, 2.9, -d / 2), BARK, E.Wood, true)
		if rng:NextNumber() < 0.5 then
			part(
				m,
				Vector3.new(4, 0.25, 0.1),
				cf * CFrame.new(-w / 2 - 2, 5, -d / 2),
				rgb(200, 190, 170),
				E.Fabric,
				true
			)
		end
		return m
	end

	local function angDist(a, b)
		return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
	end

	local function sub(parent, name)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	-- Havenrest: royal castle on a hill, nobles inside the inner wall, commoners in the outer ring,
	-- a slum outside the west gate. Streets run E, S, W, N (angles 0, pi/2, pi, 3pi/2).
	function P.town()
		local town = folder("Town")
		town:ClearAllChildren()
		local c = T.TOWN
		castle(sub(town, "Castle"))
		local wf = sub(town, "Walls")
		ringWall(wf, 150, 16, 4, INNER, E.Limestone, 64, false)
		ringWall(wf, 232, 20, 5, WALL, E.Cobblestone, 104, true)
		task.wait()
		-- nobles: 12 manors around the ring road (r = 100), gardens behind
		local nobles = sub(town, "Nobles")
		for k = 0, 11 do
			local a = math.rad(15 + k * 30)
			local x, z = c.X + 121 * math.cos(a), c.Y + 121 * math.sin(a)
			local gy = ground(x, z) - 1
			local cf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
			manor(nobles, cf, rng:NextInteger(20, 26), 15, if rng:NextNumber() < 0.6 then 2 else 3)
			local g = model("Garden", nobles, cf)
			local hedge = rgb(58, 118, 50)
			part(g, Vector3.new(30, 3, 1.6), cf * CFrame.new(0, 1.5, 21), hedge, E.LeafyGrass)
			part(g, Vector3.new(1.6, 3, 12), cf * CFrame.new(-15, 1.5, 15), hedge, E.LeafyGrass)
			part(g, Vector3.new(1.6, 3, 12), cf * CFrame.new(15, 1.5, 15), hedge, E.LeafyGrass)
			oak(g, cf * CFrame.new(rng:NextNumber(-8, 8), 0, 15.5), rng:NextNumber(0.55, 0.7))
			if k % 3 == 2 then
				task.wait()
			end
		end
		for k = 0, 11 do
			local a = math.rad(k * 30 + 15)
			lamp(nobles, at(c.X + 92 * math.cos(a), c.Y + 92 * math.sin(a), 0))
		end
		-- commoners: two rows of huts along the ring path (r = 192), market by the east street
		local commons = sub(town, "Commons")
		local market = math.rad(0)
		local tavernA, smithA = math.rad(14), math.rad(180 + 12)
		for _, row in { { r = 175, out = true }, { r = 210, out = false } } do
			local a = rng:NextNumber(0, 0.1)
			while a < 2 * math.pi do
				local arc = function(b)
					return angDist(a, b) * row.r
				end
				local skip = arc(0) < 18 or arc(math.pi / 2) < 18 or arc(math.pi) < 18 or arc(3 * math.pi / 2) < 18
				skip = skip or arc(market) < 46 or arc(tavernA) < 24 or arc(smithA) < 22 or arc(math.pi / 2) < 40
				local x, z = c.X + row.r * math.cos(a), c.Y + row.r * math.sin(a)
				if not skip and rng:NextNumber() < 0.82 then
					local gy = ground(x, z) - 0.5
					local p = Vector3.new(x, gy, z)
					local dir = Vector3.new(math.cos(a), 0, math.sin(a))
					local cf = if row.out then CFrame.lookAt(p, p + dir) else CFrame.lookAt(p, p - dir)
					hut(commons, cf, rng:NextNumber(9, 12), rng:NextNumber(8, 10))
				end
				a += (17 / row.r) * rng:NextNumber(0.95, 1.2)
			end
			task.wait()
		end
		do
			local x, z = c.X + 210 * math.cos(tavernA), c.Y + 210 * math.sin(tavernA)
			local gy = ground(x, z) - 1
			local cf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
			local h = house(commons, "Tavern", cf, 24, 16, 2)
			part(h, Vector3.new(5, 3, 0.4), cf * CFrame.new(-8, 9, -8.6), rgb(140, 96, 52), E.WoodPlanks, true)
			x, z = c.X + 175 * math.cos(smithA), c.Y + 175 * math.sin(smithA)
			gy = ground(x, z) - 1
			local p = Vector3.new(x, gy, z)
			cf = CFrame.lookAt(p, p + Vector3.new(math.cos(smithA), 0, math.sin(smithA)))
			h = house(commons, "Blacksmith", cf, 16, 12, 1)
			local forge = part(h, Vector3.new(4, 3, 3), cf * CFrame.new(4, 3.5, -8), rgb(255, 120, 40), E.Neon, true)
			local fl = Instance.new("PointLight")
			fl.Color = rgb(255, 140, 60)
			fl.Range = 14
			fl.Shadows = false
			fl.Parent = forge
			part(h, Vector3.new(2.4, 1.6, 1.2), cf * CFrame.new(-2, 3.2, -8.5), rgb(60, 60, 66), E.Metal)
		end
		local cloths = {
			rgb(196, 64, 52),
			rgb(60, 110, 170),
			rgb(220, 170, 60),
			rgb(90, 150, 80),
			rgb(150, 80, 150),
			rgb(220, 120, 60),
		}
		local mx, mz = c.X + 192, c.Y
		for k, o in { { -16, -16 }, { 0, -18 }, { 16, -16 }, { -16, 16 }, { 0, 18 }, { 16, 16 } } do
			local x, z = mx + o[1], mz + o[2]
			local gy = ground(x, z)
			stall(commons, CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(mx, gy, mz)), cloths[k])
		end
		well(commons, at(c.X + 16, c.Y + 186, 0, 0.5))
		for _, o in { { -14, 178 }, { 14, 206 }, { 178, -14 }, { -178, 14 }, { 14, -178 } } do
			lamp(commons, at(c.X + o[1], c.Y + o[2], 0))
		end
		task.wait()
		-- slum outside the west gate
		local slum = sub(town, "Slum")
		local placed = 0
		local tries = 0
		while placed < 16 and tries < 200 do
			tries += 1
			local a = math.pi + rng:NextNumber(-0.42, 0.42)
			local r = rng:NextNumber(248, 296)
			local x, z = c.X + r * math.cos(a), c.Y + r * math.sin(a)
			if T.roadDist(x, z) > 13 then
				local gy = ground(x, z) - 0.3
				local p = Vector3.new(x, gy, z)
				local q = T.ROADS[3]
				local tgt = q[1]:Lerp(q[2], 0.5)
				shack(
					slum,
					CFrame.lookAt(p, Vector3.new(tgt.X, gy, tgt.Y)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
				)
				placed += 1
			end
		end
	end

	local function tent(parent, cf, color)
		local m = model("Tent", parent, cf)
		wedge(m, Vector3.new(9, 6, 4), cf * CFrame.new(0, 3, -2), color, E.Fabric)
		wedge(m, Vector3.new(9, 6, 4), cf * CFrame.new(0, 3, 2) * CFrame.Angles(0, math.pi, 0), color, E.Fabric)
		part(m, Vector3.new(0.4, 7, 0.4), cf * CFrame.new(-4.6, 3.5, 0), TIMBER, E.Wood, true)
		part(m, Vector3.new(0.4, 7, 0.4), cf * CFrame.new(4.6, 3.5, 0), TIMBER, E.Wood, true)
	end

	local function campfire(parent, cf)
		local m = model("Campfire", parent, cf)
		for i = 0, 7 do
			local a = i / 8 * 2 * math.pi
			part(
				m,
				Vector3.new(1.4, 1, 1.2),
				cf * CFrame.new(2.4 * math.cos(a), 0.4, 2.4 * math.sin(a)) * CFrame.Angles(0, -a, 0),
				rgb(110, 108, 104),
				E.Slate,
				true
			)
		end
		local logs = part(
			m,
			Vector3.new(3.4, 0.7, 0.7),
			cf * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0.6, 0),
			BARK,
			E.Wood,
			true,
			Enum.PartType.Cylinder
		)
		part(
			m,
			Vector3.new(3.4, 0.7, 0.7),
			cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, -0.6, 0),
			BARK,
			E.Wood,
			true,
			Enum.PartType.Cylinder
		)
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Heat = 6
		fire.Parent = logs
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 150, 70)
		light.Range = 20
		light.Brightness = 1.5
		light.Shadows = false
		light.Parent = logs
	end

	local function crate(parent, cf, s)
		local p =
			part(parent, Vector3.new(3, 3, 3) * s, cf * CFrame.new(0, 1.5 * s, 0), rgb(150, 112, 70), E.WoodPlanks)
		p.Name = "Crate"
	end

	local function watchtower(parent, cf)
		local m = model("Watchtower", parent, cf)
		for _, sx in { -3, 3 } do
			for _, sz in { -3, 3 } do
				part(m, Vector3.new(1, 18, 1), cf * CFrame.new(sx, 9, sz), BARK, E.Wood)
			end
		end
		part(m, Vector3.new(8.5, 0.8, 8.5), cf * CFrame.new(0, 14, 0), rgb(130, 96, 64), E.WoodPlanks)
		for _, r in
			{
				CFrame.new(0, 15.5, -4),
				CFrame.new(0, 15.5, 4),
				CFrame.new(-4, 15.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
				CFrame.new(4, 15.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
			}
		do
			part(m, Vector3.new(8.5, 0.5, 0.4), cf * r, BARK, E.Wood, true)
		end
		wedge(m, Vector3.new(10, 3, 5), cf * CFrame.new(0, 19.5, -2.5), rgb(110, 60, 46), E.Fabric).CanCollide = false
		wedge(
			m,
			Vector3.new(10, 3, 5),
			cf * CFrame.new(0, 19.5, 2.5) * CFrame.Angles(0, math.pi, 0),
			rgb(110, 60, 46),
			E.Fabric
		).CanCollide =
			false
	end

	function P.camps()
		local camps = folder("BanditCamps")
		local TENTS = { rgb(120, 52, 44), rgb(96, 80, 60), rgb(70, 66, 58) }
		for id, c in T.CAMPS do
			local campF = Instance.new("Folder")
			campF.Name = "Camp" .. id
			campF.Parent = camps
			local R = T.CAMP_R - 6
			local toTown = math.atan2(T.TOWN.Y - c.Y, T.TOWN.X - c.X)
			local n = 56
			for i = 0, n - 1 do
				local a = i / n * 2 * math.pi
				local d1 = math.abs((a - toTown + math.pi) % (2 * math.pi) - math.pi)
				local d2 = math.abs((a - toTown) % (2 * math.pi) - math.pi)
				if d1 > 0.16 and d2 > 0.12 then
					local x, z = c.X + R * math.cos(a), c.Y + R * math.sin(a)
					local y = ground(x, z)
					local h = rng:NextNumber(9, 11.5)
					local cf = CFrame.new(x, y + h / 2 - 1.5, z) * CFrame.Angles(0, 0, math.pi / 2)
					local p = part(campF, Vector3.new(h, 2.6, 2.6), cf, BARK, E.Wood, false, Enum.PartType.Cylinder)
					p.Name = "Palisade"
					p.CastShadow = false
				end
			end
			campfire(campF, at(c.X, c.Y, 0, 0.2))
			for k = 0, 2 do
				local a = toTown + math.pi * 0.55 + k * 0.85
				local x, z = c.X + 22 * math.cos(a), c.Y + 22 * math.sin(a)
				tent(
					campF,
					CFrame.lookAt(Vector3.new(x, ground(x, z), z), Vector3.new(c.X, ground(x, z), c.Y))
						* CFrame.Angles(0, math.pi / 2, 0),
					TENTS[k + 1]
				)
			end
			local a = toTown + math.pi + 0.4
			watchtower(campF, at(c.X + 30 * math.cos(a), c.Y + 30 * math.sin(a), rng:NextNumber(0, 6)))
			for _ = 1, 6 do
				local b = toTown + rng:NextNumber(-1.2, 1.2) + math.pi
				local r = rng:NextNumber(10, 32)
				crate(
					campF,
					at(c.X + r * math.cos(b), c.Y + r * math.sin(b), rng:NextNumber(0, 6)),
					rng:NextNumber(0.8, 1.2)
				)
			end
			local ex, ez = c.X + (R + 3) * math.cos(toTown + 0.3), c.Y + (R + 3) * math.sin(toTown + 0.3)
			local bm = model("Banner", campF, at(ex, ez, 0))
			local bcf = at(ex, ez, -toTown)
			part(bm, Vector3.new(0.5, 14, 0.5), bcf * CFrame.new(0, 7, 0), BARK, E.Wood)
			part(bm, Vector3.new(0.2, 6, 3.6), bcf * CFrame.new(0, 10.5, 1.9), rgb(140, 34, 34), E.Fabric, true)
			task.wait()
		end
	end

	function P.bridges()
		local roads = folder("Roads")
		for _, r in T.ROADS do
			for i = 1, #r - 1 do
				local a, b = r[i], r[i + 1]
				local best, bestT = math.huge, 0
				for t = 0, 1, 0.002 do
					local p = a:Lerp(b, t)
					local d = T.riverDist(p.X, p.Y)
					if d < best then
						best, bestT = d, t
					end
				end
				if best < 6 then
					local p = a:Lerp(b, bestT)
					local dir = (b - a).Unit
					local len = 76
					local deck = T.WATER + 9
					local cf = CFrame.lookAt(Vector3.new(p.X, deck, p.Y), Vector3.new(p.X + dir.X, deck, p.Y + dir.Y))
					local m = model("Bridge", roads, cf)
					part(m, Vector3.new(12, 1.2, len), cf, rgb(140, 102, 66), E.WoodPlanks)
					for _, sx in { -5.6, 5.6 } do
						part(m, Vector3.new(0.8, 1.2, len), cf * CFrame.new(sx, 3.2, 0), BARK, E.Wood)
						for k = -3, 3 do
							part(m, Vector3.new(0.9, 4, 0.9), cf * CFrame.new(sx, 1.6, k * len / 7), BARK, E.Wood, true)
						end
					end
					for k = -1, 1 do
						part(m, Vector3.new(1.6, 14, 1.6), cf * CFrame.new(0, -7, k * 16), BARK, E.Wood, true)
					end
					for _, sgn in { -1, 1 } do
						local ex, ez = p.X + dir.X * sgn * (len / 2 + 10), p.Y + dir.Y * sgn * (len / 2 + 10)
						local gy = ground(ex, ez)
						local s = Vector3.new(p.X + dir.X * sgn * len / 2, deck, p.Y + dir.Y * sgn * len / 2)
						local e = Vector3.new(ex, gy, ez)
						local mid = (s + e) / 2
						part(
							m,
							Vector3.new(12, 1.2, (e - s).Magnitude + 1),
							CFrame.lookAt(mid, e),
							rgb(140, 102, 66),
							E.WoodPlanks
						)
					end
				end
			end
		end
	end

	function P.markers()
		local CS = game:GetService("CollectionService")
		local mk = folder("Markers")
		mk:ClearAllChildren()
		local function marker(name, size, cf, tag)
			local p = part(mk, size, cf, rgb(255, 255, 255), E.SmoothPlastic, true)
			p.Name = name
			p.Transparency = 1
			CS:AddTag(p, tag)
			return p
		end
		local z = marker(
			"Havenrest",
			Vector3.new(2 * T.TOWN_R, 120, 2 * T.TOWN_R),
			CFrame.new(T.TOWN.X, T.TOWN_H + 40, T.TOWN.Y),
			"SafeZone"
		)
		z:SetAttribute("ZoneName", "Havenrest")
		for id, c in T.CAMPS do
			local m = marker(
				"BanditCamp" .. id,
				Vector3.new(4, 4, 4),
				CFrame.new(c.X, ground(c.X, c.Y) + 2, c.Y),
				"BanditCamp"
			)
			m:SetAttribute("CampId", id)
			m:SetAttribute("Radius", T.CAMP_R)
		end
		for _, w in
			{
				{ Vector3.new(2048, 900, 8), Vector3.new(0, 300, -1028) },
				{ Vector3.new(2048, 900, 8), Vector3.new(0, 300, 1028) },
				{ Vector3.new(8, 900, 2048), Vector3.new(-1028, 300, 0) },
				{ Vector3.new(8, 900, 2048), Vector3.new(1028, 300, 0) },
			}
		do
			local p = part(mk, w[1], CFrame.new(w[2]), rgb(255, 255, 255), E.SmoothPlastic, true)
			p.Name = "WorldBound"
			p.Transparency = 1
			p.CanCollide = true
		end
		local sp = workspace:FindFirstChildOfClass("SpawnLocation")
		if sp then
			sp.Size = Vector3.new(8, 1, 8)
			sp.CFrame = CFrame.new(T.TOWN.X + 12, ground(T.TOWN.X + 12, T.TOWN.Y + 200) + 0.6, T.TOWN.Y + 200)
			sp.Material = E.Cobblestone
			sp.Color = rgb(170, 160, 146)
			sp.Transparency = 0
			sp.Duration = 0
			CS:AddTag(sp, "PlayerSpawn")
			local decal = sp:FindFirstChildOfClass("Decal")
			if decal then
				decal:Destroy()
			end
		end
		area:SetAttribute("WorldName", "Mortalis")
	end

	return P
end
