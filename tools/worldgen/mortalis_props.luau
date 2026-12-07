--!nonstrict
-- Mortalis (World 1) props and placement. A build tool, not game code: never synced by Rojo.
-- Needs ServerStorage.MortalisKit with the two Creator Store tree packs (see docs/worlds/MORTALIS.md).
-- local P = require(it)(T); P.town(); P.camps(); P.bridges(); for b = 0, 7 do P.nature(b) end; P.markers()

return function(T)
	local P = {}
	local E = Enum.Material
	local map = workspace:FindFirstChild("Map")
	local area = map and map:FindFirstChild("Mortalis")
	assert(area, "Workspace.Map.Mortalis is missing")
	local kit = game:GetService("ServerStorage"):FindFirstChild("MortalisKit")
	assert(kit, "ServerStorage.MortalisKit (tree packs) is missing")
	local rng = Random.new(1)
	local function seed(n)
		rng = Random.new(n)
	end

	local function rgb(r, g, b)
		return Color3.fromRGB(r, g, b)
	end

	-- one Part; decor = no collision, no queries, no touch, no shadow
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
		p.CanTouch = false
		if decor then
			p.CanCollide = false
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
		w.CanTouch = false
		w.Parent = parent
		return w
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

	local function folder(name)
		local f = area:FindFirstChild(name)
		if not f then
			f = Instance.new("Folder")
			f.Name = name
			f.Parent = area
		end
		return f
	end

	local function sub(parent, name)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

	local function angDist(a, b)
		return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
	end

	----------------------------------------------------------------- tree kit (Creator Store packs by Letaij, no scripts)
	-- lowest world Y of all parts' boxes
	local function minY(m)
		local lo = math.huge
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				local h = p.Size / 2
				for _, sx in { -1, 1 } do
					for _, sy in { -1, 1 } do
						for _, sz in { -1, 1 } do
							lo = math.min(lo, (p.CFrame * CFrame.new(sx * h.X, sy * h.Y, sz * h.Z)).Y)
						end
					end
				end
			end
		end
		return lo
	end

	local function prep(m)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanTouch = false
				p.CastShadow = false -- tree shadows cost more triangles than the trees (measured 2026-12-07)
				if p.CanCollide then
					pcall(function()
						p.CollisionFidelity = Enum.CollisionFidelity.Box
					end)
				else
					p.CanQuery = false
				end
			end
		end
		local piv = m:GetPivot()
		return { model = m, lift = piv.Y - minY(m), rot = piv - piv.Position }
	end

	local OAKS, PINES = {}, {}
	for _, m in kit.OakPack:GetDescendants() do
		if m:IsA("Model") and m.Parent.Name == "Oak Trees Pack" then
			table.insert(OAKS, prep(m))
		end
	end
	for _, m in kit.PinePack:GetDescendants() do
		if m:IsA("Model") and string.find(m.Name, "Ponderosa %d") then
			table.insert(PINES, prep(m))
		end
	end
	assert(#OAKS > 0 and #PINES > 0, "tree templates not found")
	-- bush = one oak leaf cluster mesh, scaled down (same mesh as the oaks = batched)
	local LEAF
	for _, p in OAKS[1].model:GetDescendants() do
		if p:IsA("MeshPart") and not p.CanCollide and (not LEAF or p.Size.Magnitude > LEAF.Size.Magnitude) then
			LEAF = p
		end
	end

	local function tree(list, parent, x, y, z, s)
		local t = list[rng:NextInteger(1, #list)]
		local c = t.model:Clone()
		c:ScaleTo(s)
		c:PivotTo(
			CFrame.new(x, y + (t.lift - 0.8) * s, z) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0) * t.rot
		)
		c.Parent = parent
		return c
	end
	P.oak = function(parent, cf, s)
		return tree(OAKS, parent, cf.X, cf.Y, cf.Z, s)
	end

	local function bush(parent, x, y, z, s)
		local b = LEAF:Clone()
		b.Name = "Bush"
		b.CanCollide = false
		b.CanQuery = false
		b.CastShadow = false
		b.Size = b.Size * (6.5 * s / math.max(b.Size.X, b.Size.Y, b.Size.Z))
		b.CFrame = CFrame.new(x, y + 1.6 * s, z)
			* CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0)
			* (LEAF.CFrame - LEAF.Position)
		b.Parent = parent
	end

	-- Scatter one 256-stud band (0..7, north to south). Jittered grid; boulders written after the band
	-- so they never change the ground under trees placed in the same pass.
	function P.nature(band)
		seed(3000 + band)
		local forest = folder("Forest")
		local nat = folder("Nature")
		if band == 0 then
			forest:ClearAllChildren()
			nat:ClearAllChildren()
		end
		local CELL = 17
		local z0 = -T.HALF + band * 256
		local boulders = {}
		for gz = z0, z0 + 256 - CELL, CELL do
			for gx = -T.HALF, T.HALF - CELL, CELL do
				local x = gx + rng:NextNumber(2, CELL - 2)
				local z = gz + rng:NextNumber(2, CELL - 2)
				local roll = rng:NextNumber()
				local s = rng:NextNumber(0.8, 1.25)
				local blocked = math.max(math.abs(x), math.abs(z)) > 990
					or T.roadDist(x, z) < T.ROAD_W + 9
					or T.riverDist(x, z) < 28
					or T.lakeDist(x, z) < 1.3
					or (Vector2.new(x, z) - T.TOWN).Magnitude < T.TOWN_R + 80
				for _, c in T.CAMPS do
					if (Vector2.new(x, z) - c).Magnitude < T.CAMP_R + 14 then
						blocked = true
					end
				end
				if not blocked then
					local y, n = ground(x, z)
					if n.Y > 0.82 and y > T.WATER + 2 then
						local f = T.forest(x, z)
						local mtn = T.mountain(z)
						if mtn > 0.15 then
							if y < 200 then
								if roll < 0.12 * (1 - mtn * 0.6) then
									tree(PINES, forest, x, y, z, s)
								elseif roll < 0.19 then
									table.insert(boulders, { x, z, rng:NextNumber(3, 7) })
								end
							end
						elseif f > 0.35 then
							if roll < f * 0.21 then
								tree(if rng:NextNumber() < 0.5 then PINES else OAKS, forest, x, y, z, s)
							elseif roll < f * 0.21 + 0.08 then
								bush(nat, x, y, z, s)
							elseif roll < f * 0.21 + 0.1 then
								table.insert(boulders, { x, z, rng:NextNumber(2.5, 5) })
							end
						else
							if roll < 0.01 then
								tree(OAKS, forest, x, y, z, s * 1.15)
							elseif roll < 0.022 then
								bush(nat, x, y, z, s)
							elseif roll < 0.028 then
								table.insert(boulders, { x, z, rng:NextNumber(2, 4.5) })
							end
						end
					end
				end
			end
			task.wait()
		end
		for _, b in boulders do
			local y = ground(b[1], b[2])
			workspace.Terrain:FillBall(
				Vector3.new(b[1], y + b[3] * 0.25, b[2]),
				b[3],
				if rng:NextNumber() < 0.5 then E.Rock else E.Slate
			)
		end
	end

	----------------------------------------------------------------- buildings
	local BARK = rgb(96, 70, 50)
	local TIMBER = rgb(88, 62, 44)
	local STONE = rgb(140, 134, 126)
	local PLASTERS = { rgb(238, 228, 205), rgb(226, 212, 182), rgb(232, 222, 214), rgb(222, 206, 170) }
	local ROOFS = { rgb(160, 70, 52), rgb(76, 88, 118), rgb(122, 84, 60), rgb(150, 92, 56) }
	local WALL = rgb(146, 140, 130)
	local NOBLE_STONE = { rgb(214, 206, 188), rgb(222, 214, 198), rgb(204, 194, 176) }
	local INNER = rgb(196, 188, 172)
	local ROYAL = rgb(40, 70, 160)
	local GOLD = rgb(226, 184, 70)
	local SLATE = { rgb(70, 82, 110), rgb(84, 88, 104), rgb(58, 68, 96), rgb(96, 70, 60) }
	local THATCH = { rgb(186, 156, 92), rgb(172, 142, 84), rgb(158, 128, 78) }
	local PLANKS = { rgb(128, 100, 72), rgb(112, 92, 72), rgb(140, 112, 80), rgb(100, 84, 66) }
	local CYL = Enum.PartType.Cylinder
	local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

	-- gable roof over a w x d footprint, ridge along local X; the solid wedges also close the gable ends
	local function roof(m, cf, w, d, wallTop, rh, color, roofMat)
		local oh = 1.5
		local half = d / 2 + oh
		wedge(
			m,
			Vector3.new(w + 2 * oh, rh, half),
			cf * CFrame.new(0, wallTop + rh / 2, -half / 2),
			color,
			roofMat or E.RoofShingles
		)
		wedge(
			m,
			Vector3.new(w + 2 * oh, rh, half),
			cf * CFrame.new(0, wallTop + rh / 2, half / 2) * CFrame.Angles(0, math.pi, 0),
			color,
			roofMat or E.RoofShingles
		)
	end

	-- timber-frame house (tavern, blacksmith); door on local -Z; cf = ground centre
	local function house(parent, name, cf, w, d, floors)
		local m = model(name, parent, cf)
		local plaster = PLASTERS[rng:NextInteger(1, #PLASTERS)]
		local wh = 9 * floors
		part(m, Vector3.new(w + 1, 4, d + 1), cf, STONE, E.Cobblestone)
		part(m, Vector3.new(w, wh, d), cf * CFrame.new(0, 2 + wh / 2, 0), plaster, E.Plaster)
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
			part(m, Vector3.new(w + 0.6, 0.8, d + 0.6), cf * CFrame.new(0, y, 0), TIMBER, E.Wood, true)
		end
		part(m, Vector3.new(4, 7, 0.4), cf * CFrame.new(0, 5.5, -d / 2 - 0.2), rgb(96, 60, 38), E.WoodPlanks, true)
		for f = 1, floors do
			for _, wx in { -w / 2 + 3.5, w / 2 - 3.5 } do
				for _, sz in { -1, 1 } do
					part(
						m,
						Vector3.new(2.6, 2.8, 0.3),
						cf * CFrame.new(wx, 9 * f - 2, sz * (d / 2 + 0.15)),
						rgb(70, 96, 120),
						E.SmoothPlastic,
						true
					)
				end
			end
		end
		roof(m, cf, w, d, 2 + wh, math.min(d * 0.55, 9), ROOFS[rng:NextInteger(1, #ROOFS)])
		part(m, Vector3.new(2.2, 7, 2.2), cf * CFrame.new(w / 2 - 3, 2 + wh + 4, d / 5), rgb(120, 92, 80), E.Brick)
		return m
	end

	-- lantern on a post
	local function lamp(parent, cf)
		local m = model("Lamp", parent, cf)
		local iron = rgb(40, 38, 36)
		part(m, Vector3.new(0.5, 9, 0.5), cf * CFrame.new(0, 4.5, 0), iron, E.Metal)
		part(m, Vector3.new(1.8, 0.3, 1.8), cf * CFrame.new(0, 9.1, 0), iron, E.Metal, true)
		local l = part(m, Vector3.new(1.1, 1.5, 1.1), cf * CFrame.new(0, 10, 0), rgb(255, 190, 100), E.Neon, true)
		part(m, Vector3.new(1.9, 0.4, 1.9), cf * CFrame.new(0, 10.9, 0), iron, E.Metal, true)
		local light = Instance.new("PointLight")
		light.Range = 20
		light.Brightness = 1.4
		light.Color = rgb(255, 180, 110)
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
		part(m, Vector3.new(1.6, 1.2, 1.4), cf * CFrame.new(-2, 3.6, -1.5), rgb(200, 120, 64), E.SmoothPlastic, true)
		part(m, Vector3.new(1.6, 1.2, 1.4), cf * CFrame.new(1.8, 3.6, -1.4), rgb(190, 170, 96), E.SmoothPlastic, true)
	end

	local function well(parent, cf)
		local m = model("Well", parent, cf)
		part(m, Vector3.new(3, 8, 8), cf * CFrame.new(0, 1, 0) * UPRIGHT, STONE, E.Cobblestone, false, CYL)
		part(
			m,
			Vector3.new(0.2, 6.4, 6.4),
			cf * CFrame.new(0, 2.7, 0) * UPRIGHT,
			rgb(48, 96, 104),
			E.SmoothPlastic,
			true,
			CYL
		)
		part(m, Vector3.new(0.6, 7, 0.6), cf * CFrame.new(-3.4, 5, 0), TIMBER, E.Wood, true)
		part(m, Vector3.new(0.6, 7, 0.6), cf * CFrame.new(3.4, 5, 0), TIMBER, E.Wood, true)
		part(m, Vector3.new(7.4, 0.5, 0.5), cf * CFrame.new(0, 7, 0), TIMBER, E.Wood, true)
		wedge(m, Vector3.new(8.6, 2, 3), cf * CFrame.new(0, 9, -1.5), ROOFS[1], E.RoofShingles).CanCollide = false
		wedge(
			m,
			Vector3.new(8.6, 2, 3),
			cf * CFrame.new(0, 9, 1.5) * CFrame.Angles(0, math.pi, 0),
			ROOFS[1],
			E.RoofShingles
		).CanCollide =
			false
	end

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
		for _, q in { { -o, -o }, { o, -o }, { -o, o }, { o, o }, { 0, -o }, { 0, o }, { -o, 0 }, { o, 0 } } do
			part(m, Vector3.new(2.4, 2.6, 2.4), cf * CFrame.new(q[1], h + 1.3, q[2]), color, mat, true)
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

	-- ring wall with gates on the 4 streets (E, S, W, N)
	local function ringWall(parent, R, h, thick, color, mat, segs, outer)
		local c = T.TOWN
		local gate = 12 / R
		for i = 0, segs - 1 do
			local a = (i + 0.5) / segs * 2 * math.pi
			local near = false
			for k = 0, 3 do
				if angDist(a, k * math.pi / 2) < gate then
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
				local tcf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
				local t = sqTower(parent, tcf, 11, h + 9, color, mat)
				banner(t, tcf * CFrame.new(0, h - 2, 5.7) * CFrame.Angles(0, math.pi, 0), 9, ROYAL, GOLD)
			end
			-- lintel over the gate, flush with the wall (same depth), between the two towers
			local x, z = c.X + R * math.cos(gate + 0) * math.cos(ga) / math.cos(gate + 0), c.Y + R * math.sin(ga)
			x = c.X + R * math.cos(ga) * math.cos(gate)
			z = c.Y + R * math.sin(ga) * math.cos(gate)
			local gy = ground(c.X + R * math.cos(ga), c.Y + R * math.sin(ga))
			local cf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
			local m = model("Gate", parent, cf)
			local w = 2 * R * math.sin(gate + 6 / R)
			part(m, Vector3.new(w, 5, thick), cf * CFrame.new(0, h - 2.5, 0), color, mat)
			crenels(m, cf, w, h, thick, color, mat)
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

	-- royal castle on the hill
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
		part(gh, Vector3.new(16, 6, 5), base * CFrame.new(0, H - 3, S / 2), stone, E.Limestone)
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
		local kcf = base * CFrame.new(-6, 0, -12)
		local keep = model("Keep", parent, kcf)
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
		for _, wy in { 14, 25, 36 } do
			for _, wx in { -10, 10 } do
				part(
					keep,
					Vector3.new(1.8, 5, 0.3),
					kcf * CFrame.new(wx, wy, 13.15),
					rgb(40, 44, 56),
					E.SmoothPlastic,
					true
				)
			end
		end
		part(keep, Vector3.new(6, 10, 0.4), kcf * CFrame.new(0, 5, 13.2), rgb(80, 52, 34), E.WoodPlanks, true)
		for _, bx in { -4, 4 } do
			banner(keep, kcf * CFrame.new(bx, 30, 13.4) * CFrame.Angles(0, math.pi, 0), 16, ROYAL, GOLD)
		end
		flag(keep, kcf * CFrame.new(0, KH, 0), ROYAL)
		for _, sx in { -1, 1 } do
			rTower(parent, kcf * CFrame.new(sx * 15, 0, -13), 9, KH + 10, stone, E.Limestone, true)
		end
		local hcf = base * CFrame.new(21, 0, 8) * CFrame.Angles(0, math.pi / 2, 0)
		local hall = model("GreatHall", parent, hcf)
		part(hall, Vector3.new(30, 16, 14), hcf * CFrame.new(0, 7.5, 0), rgb(214, 206, 188), E.Limestone)
		roof(hall, hcf, 30, 14, 15.5, 8, SLATE[1], E.Slate)
		part(hall, Vector3.new(4, 7, 0.4), hcf * CFrame.new(0, 3.5, -7.2), rgb(80, 52, 34), E.WoodPlanks, true)
	end

	local function manor(parent, cf, w, d, floors)
		local m = model("Manor", parent, cf)
		local wallC = NOBLE_STONE[rng:NextInteger(1, #NOBLE_STONE)]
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
			part(m, Vector3.new(w + 0.8, 0.8, d + 0.8), cf * CFrame.new(0, 2 + 10 * f - 0.4, 0), q, E.Limestone, true)
			for wx = -w / 2 + 3.5, w / 2 - 3.4, (w - 7) / 2 do
				if f > 1 or math.abs(wx) > 2 then
					for _, sz in { -1, 1 } do
						part(
							m,
							Vector3.new(2.4, 4.4, 0.3),
							cf * CFrame.new(wx, 10 * f - 3, sz * (d / 2 + 0.15)),
							rgb(60, 80, 110),
							E.SmoothPlastic,
							true
						)
						part(
							m,
							Vector3.new(3.2, 0.4, 0.7),
							cf * CFrame.new(wx, 10 * f - 5.4, sz * (d / 2 + 0.3)),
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
		roof(m, cf, w, d, 2 + wh, math.min(d * 0.6, 10), SLATE[rng:NextInteger(1, #SLATE)], E.Slate)
		for _, sx in { -1, 1 } do
			part(
				m,
				Vector3.new(2.4, 8, 2.4),
				cf * CFrame.new(sx * (w / 2 - 3), 2 + wh + 4, d / 6),
				rgb(150, 140, 128),
				E.Limestone
			)
		end
		return m
	end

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
		roof(m, cf, w, d, wh, d * 0.55, THATCH[rng:NextInteger(1, #THATCH)], E.Grass)
		if rng:NextNumber() < 0.4 then
			part(
				m,
				Vector3.new(1.4, 4, 1.4),
				cf * CFrame.new(w / 2 - 2, wh + d * 0.4, d / 5),
				rgb(110, 100, 92),
				E.Cobblestone
			)
		end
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

	local function shack(parent, cf)
		local m = model("Shack", parent, cf)
		local w, d = rng:NextNumber(7, 10), rng:NextNumber(6, 8)
		local function pc()
			return PLANKS[rng:NextInteger(1, #PLANKS)]:Lerp(rgb(70, 66, 60), rng:NextNumber(0, 0.4))
		end
		local lean = CFrame.Angles(0, 0, rng:NextNumber(-0.05, 0.05))
		part(m, Vector3.new(w, 7, 0.6), cf * lean * CFrame.new(0, 3, d / 2), pc(), E.WoodPlanks)
		part(m, Vector3.new(0.6, 6, d), cf * lean * CFrame.new(-w / 2, 2.6, 0), pc(), E.WoodPlanks)
		part(m, Vector3.new(0.6, 6, d), cf * lean * CFrame.new(w / 2, 2.6, 0), pc(), E.WoodPlanks)
		part(m, Vector3.new(w * 0.4, 3, 0.6), cf * CFrame.new(w * 0.3, 1.5, -d / 2), pc(), E.WoodPlanks)
		part(
			m,
			Vector3.new(w + 1.2, 0.4, d + 1.6),
			cf * CFrame.new(0, 6.4, -0.3) * CFrame.Angles(-0.12, 0, rng:NextNumber(-0.06, 0.06)),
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
		if rng:NextNumber() < 0.4 then
			part(
				m,
				Vector3.new(2.2, 2.6, 2.2),
				cf * CFrame.new(w / 2 + 1.5, 1.3, -d / 2),
				rgb(110, 80, 56),
				E.Wood,
				false,
				CYL
			).CFrame = cf
				* CFrame.new(w / 2 + 1.5, 1.3, -d / 2)
				* UPRIGHT
		end
		return m
	end

	-- Havenrest: royal castle on a hill, nobles inside the inner wall, commoners in the outer ring,
	-- a slum outside the west gate. Streets run E, S, W, N (angles 0, pi/2, pi, 3pi/2).
	function P.town()
		seed(1001)
		local town = folder("Town")
		town:ClearAllChildren()
		local c = T.TOWN
		castle(sub(town, "Castle"))
		local wf = sub(town, "Walls")
		ringWall(wf, 150, 16, 4, INNER, E.Limestone, 64, false)
		ringWall(wf, 232, 20, 5, WALL, E.Cobblestone, 104, true)
		task.wait()
		local nobles = sub(town, "Nobles")
		for k = 0, 11 do
			local a = math.rad(15 + k * 30)
			local x, z = c.X + 121 * math.cos(a), c.Y + 121 * math.sin(a)
			local gy = ground(x, z) - 1
			local cf = CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(c.X, gy, c.Y))
			manor(nobles, cf, rng:NextInteger(20, 26), 15, if rng:NextNumber() < 0.6 then 2 else 3)
			local g = model("Garden", nobles, cf)
			local hedge = rgb(58, 104, 46)
			part(g, Vector3.new(30, 3, 1.6), cf * CFrame.new(0, 1.5, 21), hedge, E.LeafyGrass)
			part(g, Vector3.new(1.6, 3, 12), cf * CFrame.new(-15, 1.5, 15), hedge, E.LeafyGrass)
			part(g, Vector3.new(1.6, 3, 12), cf * CFrame.new(15, 1.5, 15), hedge, E.LeafyGrass)
			local tp = cf * CFrame.new(rng:NextNumber(-8, 8), 1, 15.5)
			tree(OAKS, g, tp.X, tp.Y, tp.Z, rng:NextNumber(0.4, 0.5))
			if k % 3 == 2 then
				task.wait()
			end
		end
		for k = 0, 11 do
			local a = math.rad(k * 30 + 15)
			lamp(nobles, at(c.X + 92 * math.cos(a), c.Y + 92 * math.sin(a), 0))
		end
		local commons = sub(town, "Commons")
		local tavernA, smithA = math.rad(14), math.rad(180 + 12)
		for _, row in { { r = 175, out = true }, { r = 210, out = false } } do
			local a = rng:NextNumber(0, 0.1)
			while a < 2 * math.pi do
				local function arc(b)
					return angDist(a, b) * row.r
				end
				local skip = arc(0) < 24 or arc(math.pi / 2) < 40 or arc(math.pi) < 24 or arc(3 * math.pi / 2) < 24
				skip = skip or arc(0) < 46 or arc(tavernA) < 24 or arc(smithA) < 22
				local r = row.r + rng:NextNumber(-2, 2)
				local x, z = c.X + r * math.cos(a), c.Y + r * math.sin(a)
				if not skip and rng:NextNumber() < 0.82 then
					local gy = ground(x, z) - 0.5
					local p = Vector3.new(x, gy, z)
					local dir = Vector3.new(math.cos(a), 0, math.sin(a))
					local cf = (if row.out then CFrame.lookAt(p, p + dir) else CFrame.lookAt(p, p - dir))
						* CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), 0)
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
			local forge = part(h, Vector3.new(4, 3, 3), cf * CFrame.new(4, 2.5, -8), rgb(255, 120, 40), E.Neon, true)
			local fl = Instance.new("PointLight")
			fl.Color = rgb(255, 140, 60)
			fl.Range = 14
			fl.Shadows = false
			fl.Parent = forge
			part(h, Vector3.new(2.4, 1.6, 1.2), cf * CFrame.new(-2, 2.2, -8.5), rgb(60, 60, 66), E.Metal)
		end
		local cloths = {
			rgb(170, 70, 56),
			rgb(70, 96, 140),
			rgb(196, 156, 70),
			rgb(96, 124, 76),
			rgb(128, 84, 120),
			rgb(190, 116, 64),
		}
		local mx, mz = c.X + 192, c.Y
		for k, o in { { -16, -16 }, { 0, -18 }, { 16, -16 }, { -16, 16 }, { 0, 18 }, { 16, 16 } } do
			local x, z = mx + o[1], mz + o[2]
			local gy = ground(x, z)
			stall(commons, CFrame.lookAt(Vector3.new(x, gy, z), Vector3.new(mx, gy, mz)), cloths[k])
		end
		well(commons, at(c.X + 16, c.Y + 186, 0, 0.5))
		for _, o in { { -14, 178 }, { 14, 206 }, { 160, -26 }, { -178, 14 }, { 14, -178 } } do
			lamp(commons, at(c.X + o[1], c.Y + o[2], 0))
		end
		task.wait()
		-- slum: shacks packed outside the west gate, never on the road or on each other
		local slum = sub(town, "Slum")
		local placed = {}
		local tries = 0
		local q = T.ROADS[3]
		local tgt = q[1]:Lerp(q[2], 0.5)
		while #placed < 28 and tries < 600 do
			tries += 1
			local a = math.pi + rng:NextNumber(-0.45, 0.45)
			local r = rng:NextNumber(246, 300)
			local p2 = Vector2.new(c.X + r * math.cos(a), c.Y + r * math.sin(a))
			local ok = T.roadDist(p2.X, p2.Y) > 16
			for _, o in placed do
				if (o - p2).Magnitude < 11 then
					ok = false
				end
			end
			if ok then
				local gy = ground(p2.X, p2.Y) - 0.3
				local p = Vector3.new(p2.X, gy, p2.Y)
				shack(
					slum,
					CFrame.lookAt(p, Vector3.new(tgt.X, gy, tgt.Y)) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0)
				)
				table.insert(placed, p2)
			end
		end
	end

	----------------------------------------------------------------- bandit camps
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
			CYL
		)
		part(
			m,
			Vector3.new(3.4, 0.7, 0.7),
			cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, -0.6, 0),
			BARK,
			E.Wood,
			true,
			CYL
		)
		local fire = Instance.new("Fire")
		fire.Size = 4
		fire.Heat = 6
		fire.Parent = logs
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 150, 70)
		light.Range = 22
		light.Brightness = 1.6
		light.Shadows = false
		light.Parent = logs
	end
	P.campfire = campfire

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

	-- nearest point on any road (for aiming a camp gate)
	local function nearestRoadPoint(p)
		local best, bestD = p, math.huge
		for _, r in T.ROADS do
			for i = 1, #r - 1 do
				for t = 0, 1, 0.01 do
					local q = r[i]:Lerp(r[i + 1], t)
					local d = (q - p).Magnitude
					if d < bestD then
						best, bestD = q, d
					end
				end
			end
		end
		return best
	end

	function P.camps()
		seed(2001)
		local camps = folder("BanditCamps")
		camps:ClearAllChildren()
		local TENTS = { rgb(120, 52, 44), rgb(96, 80, 60), rgb(70, 66, 58) }
		for id, c in T.CAMPS do
			local campF = sub(camps, "Camp" .. id)
			local R = T.CAMP_R - 8
			local rp = nearestRoadPoint(c)
			local gateA = math.atan2(rp.Y - c.Y, rp.X - c.X)
			-- palisade: tight sharpened logs, a gate towards the road and a narrow back gap
			local n = 84
			for i = 0, n - 1 do
				local a = i / n * 2 * math.pi
				if angDist(a, gateA) > 0.15 and angDist(a, gateA + math.pi) > 0.07 then
					local x, z = c.X + R * math.cos(a), c.Y + R * math.sin(a)
					local y = ground(x, z)
					local h = rng:NextNumber(9, 11.5)
					local p = part(
						campF,
						Vector3.new(h, 3.3, 3.3),
						CFrame.new(x, y + h / 2 - 1.5, z) * UPRIGHT,
						BARK,
						E.Wood,
						false,
						CYL
					)
					p.Name = "Palisade"
					p.CastShadow = false
				end
			end
			local used = { { c, 6 } }
			local function free(p2, r)
				for _, u in used do
					if (u[1] - p2).Magnitude < u[2] + r then
						return false
					end
				end
				return true
			end
			campfire(campF, at(c.X, c.Y, 0, 0.2))
			for k = 0, 2 do
				local a = gateA + math.pi * 0.55 + k * 0.8
				local p2 = Vector2.new(c.X + 22 * math.cos(a), c.Y + 22 * math.sin(a))
				local gy = ground(p2.X, p2.Y)
				tent(
					campF,
					CFrame.lookAt(Vector3.new(p2.X, gy, p2.Y), Vector3.new(c.X, gy, c.Y))
						* CFrame.Angles(0, math.pi / 2, 0),
					TENTS[k + 1]
				)
				table.insert(used, { p2, 6 })
			end
			local ta = gateA - math.pi * 0.62
			local tp = Vector2.new(c.X + 30 * math.cos(ta), c.Y + 30 * math.sin(ta))
			watchtower(campF, at(tp.X, tp.Y, rng:NextNumber(0, 6)))
			table.insert(used, { tp, 6 })
			local placedCrates, tries = 0, 0
			while placedCrates < 6 and tries < 60 do
				tries += 1
				local b = rng:NextNumber(0, 2 * math.pi)
				local r = rng:NextNumber(10, 34)
				local p2 = Vector2.new(c.X + r * math.cos(b), c.Y + r * math.sin(b))
				if angDist(b, gateA) > 0.4 and free(p2, 2.5) then
					local s = rng:NextNumber(0.8, 1.2)
					local cr = part(
						campF,
						Vector3.new(3, 3, 3) * s,
						at(p2.X, p2.Y, rng:NextNumber(0, 6)) * CFrame.new(0, 1.5 * s, 0),
						rgb(150, 112, 70),
						E.WoodPlanks
					)
					cr.Name = "Crate"
					table.insert(used, { p2, 2.5 })
					placedCrates += 1
				end
			end
			local ex, ez = c.X + (R + 4) * math.cos(gateA + 0.26), c.Y + (R + 4) * math.sin(gateA + 0.26)
			local bcf = at(ex, ez, -gateA)
			local bm = model("Banner", campF, bcf)
			part(bm, Vector3.new(0.5, 14, 0.5), bcf * CFrame.new(0, 7, 0), BARK, E.Wood)
			part(bm, Vector3.new(0.2, 6, 3.6), bcf * CFrame.new(0, 10.5, 1.9), rgb(140, 34, 34), E.Fabric, true)
			task.wait()
		end
	end

	----------------------------------------------------------------- bridges
	-- one bridge per river crossing; the deck spans bank to bank
	function P.bridges()
		local roads = folder("Roads")
		roads:ClearAllChildren()
		local built = {}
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
				local p = a:Lerp(b, bestT)
				local dup = false
				for _, q in built do
					if (q - p).Magnitude < 40 then
						dup = true
					end
				end
				if best < 6 and not dup then
					table.insert(built, p)
					local dir = (b - a).Unit
					local function bank(sgn)
						for s = 4, 160, 2 do
							local q = p + dir * sgn * s
							local gy = ground(q.X, q.Y)
							if gy > T.WATER + 2.5 then
								return s, gy
							end
						end
						return 60, T.WATER + 3
					end
					local dL, yL = bank(-1)
					local dR, yR = bank(1)
					local deck = math.max(T.WATER + 7, math.max(yL, yR) + 0.6)
					local mid = p + dir * (dR - dL) / 2
					local len = dL + dR + 10
					local cf =
						CFrame.lookAt(Vector3.new(mid.X, deck, mid.Y), Vector3.new(mid.X + dir.X, deck, mid.Y + dir.Y))
					local m = model("Bridge", roads, cf)
					part(m, Vector3.new(12, 1.2, len), cf, rgb(140, 102, 66), E.WoodPlanks)
					local posts = math.max(4, math.floor(len / 10))
					for _, sx in { -5.6, 5.6 } do
						part(m, Vector3.new(0.8, 1.2, len), cf * CFrame.new(sx, 3.2, 0), BARK, E.Wood)
						for k = 0, posts do
							part(
								m,
								Vector3.new(0.9, 4, 0.9),
								cf * CFrame.new(sx, 1.6, -len / 2 + k * len / posts),
								BARK,
								E.Wood,
								true
							)
						end
					end
					local pierH = deck - 6
					for k = -1, 1 do
						part(
							m,
							Vector3.new(1.6, pierH, 1.6),
							cf * CFrame.new(0, -pierH / 2, k * len / 4),
							BARK,
							E.Wood,
							true
						)
					end
					for _, sgn in { -1, 1 } do
						local endP = mid + dir * sgn * len / 2
						local farP = mid + dir * sgn * (len / 2 + 10)
						local gy = ground(farP.X, farP.Y)
						local s = Vector3.new(endP.X, deck, endP.Y)
						local e = Vector3.new(farP.X, gy, farP.Y)
						part(
							m,
							Vector3.new(12, 1.2, (e - s).Magnitude + 1),
							CFrame.lookAt((s + e) / 2, e),
							rgb(140, 102, 66),
							E.WoodPlanks
						)
					end
				end
			end
		end
	end

	----------------------------------------------------------------- markers and bounds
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
		-- round zone: gameplay should test distance to the centre against the Radius attribute
		local z = marker(
			"Havenrest",
			Vector3.new(2 * T.TOWN_R, 120, 2 * T.TOWN_R),
			CFrame.new(T.TOWN.X, T.TOWN_H + 40, T.TOWN.Y),
			"SafeZone"
		)
		z:SetAttribute("ZoneName", "Havenrest")
		z:SetAttribute("Radius", T.TOWN_R)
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
			sp.Duration = 0
			CS:AddTag(sp, "PlayerSpawn")
		else
			warn("[Mortalis] no SpawnLocation directly in workspace; spawn not moved")
		end
		area:SetAttribute("WorldName", "Mortalis")
	end

	return P
end
