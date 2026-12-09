--!nonstrict
-- Mortalis regions (issue #90): the 2048..4096 stud ring around the heartland. A build tool, not game code.
-- Run in Studio through MCP execute_luau, after mortalis_terrain.luau is in ServerStorage.MortalisWorldgen:
--   put this in ServerStorage.MortalisRegions (ModuleScript); R = require(it); R.paint();
--   R.build(first, last) over chunk numbers from R.chunks() (one chunk = 256 x 256 studs; call a few per execute_luau).
-- The heartland (|x|,|z| < 768) is never rewritten. Layout and plan: docs/worlds/MORTALIS-REGIONS.md.

local T = _G.MortalisT or require(game:GetService("ServerStorage").MortalisWorldgen) -- _G.MortalisT: headless dry run
local smooth, fbm = T.smooth, T.fbm
local E = Enum.Material

local R = {}

R.HALF = 2048
R.CH = 64 -- columns per chunk side; 16 x 16 chunks cover the whole map
R.SKIP_FROM, R.SKIP_TO = 5, 10 -- chunks fully inside the untouched heartland (|x|,|z| <= 768)

-- Region roads: one constant table. The first point of each main road is the end of an existing heartland road.
-- They bend on purpose (hide and reveal, docs/worlds/MORTALIS-REGIONS.md); the Spur roads branch off a main road.
R.ROADS = {
	East = {
		Vector2.new(620, -260),
		Vector2.new(1024, -210),
		Vector2.new(1160, -170),
		Vector2.new(1290, -90),
		Vector2.new(1400, -40),
		Vector2.new(1470, 40),
		Vector2.new(1500, 100),
	},
	EastSpur = { Vector2.new(1500, 100), Vector2.new(1400, 420), Vector2.new(1330, 640), Vector2.new(1290, 760) },
	StatueSpur = { Vector2.new(1500, 100), Vector2.new(1700, -100), Vector2.new(1830, -210) },
	South = {
		Vector2.new(-20, 760),
		Vector2.new(40, 950),
		Vector2.new(110, 1100),
		Vector2.new(210, 1250),
		Vector2.new(190, 1400),
		Vector2.new(160, 1450),
	},
	TempleSpur = { Vector2.new(160, 1450), Vector2.new(150, 1560) },
	West = {
		Vector2.new(-390, 340),
		Vector2.new(-1024, 220),
		Vector2.new(-1200, 260),
		Vector2.new(-1330, 200),
		Vector2.new(-1500, 120),
	},
	CoastSpur = { Vector2.new(-1500, 120), Vector2.new(-1580, 350), Vector2.new(-1620, 520), Vector2.new(-1640, 600) },
	North = {
		Vector2.new(320, -690),
		Vector2.new(260, -1024),
		Vector2.new(210, -1250),
		Vector2.new(260, -1450),
		Vector2.new(260, -1650),
	},
}
-- Natural landmarks: { name, x, z, radius, height added }. The Crown pulls toward the Peaks, the Sunspire toward the Desert.
R.LANDMARKS = {
	{ "Crown", 360, -1800, 420, 330 },
	{ "Sunspire", 1280, 880, 120, 150 },
}
R.ROAD_W = 8
R.OASIS = Vector2.new(1500, 100)
R.SETTLEMENT = Vector2.new(160, 1450)
R.HARBOUR = Vector2.new(-1500, 120)
R.TEMPLE = Vector2.new(150, 1650)
R.CAMP = Vector2.new(35, 890) -- flat pad r30, y36, for the first Scrapper camp beside the S road
R.LIGHTHOUSE = Vector2.new(-1800, 640) -- on the plaza's west sightline
R.ISLANDS = { Vector2.new(-1900, -200), Vector2.new(-1950, -650), Vector2.new(-1850, 1100) }
R.JUNGLE_RIVER = { Vector2.new(420, 1024), Vector2.new(330, 1300), Vector2.new(260, 1650), Vector2.new(300, 2048) }

-- Biome marker boxes (non-overlapping, they tile the whole 4096 square; the corners join a neighbour).
-- { name, centre x, centre z, size x, size z }
R.BIOMES = {
	{ "Heartland", 0, 0, 2048, 2048 },
	{ "Desert", 1536, -512, 1024, 3072 },
	{ "Jungle", 512, 1536, 3072, 1024 },
	{ "Coast", -1536, 512, 1024, 3072 },
	{ "Peaks", -512, -1536, 3072, 1024 },
}

local function distSeg(p, a, b)
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function distLine(p, pts)
	local d = math.huge
	for i = 1, #pts - 1 do
		d = math.min(d, distSeg(p, pts[i], pts[i + 1]))
	end
	return d
end

function R.roadDist(x, z)
	local p = Vector2.new(x, z)
	local d = math.huge
	for _, r in R.ROADS do
		d = math.min(d, distLine(p, r))
	end
	return d
end

-- weights of the four regions: a power of the distance along each axis, so they blend across the corners
local function weights(x, z)
	x, z = x + 120 * fbm(x + 900, z - 300, 350, 2), z + 120 * fbm(x - 400, z + 700, 350, 2) -- organic region borders
	local d = math.max(x, 0) ^ 4
	local j = math.max(z, 0) ^ 4
	local c = math.max(-x, 0) ^ 4
	local p = math.max(-z, 0) ^ 4
	local sum = d + j + c + p
	if sum == 0 then
		return 0, 0, 0, 0
	end
	return d / sum, j / sum, c / sum, p / sum
end

local function dist(x, z, p)
	return math.sqrt((x - p.X) ^ 2 + (z - p.Y) ^ 2)
end

local function desert(x, z)
	local h = 30 + 16 * fbm(x, z, 170, 3) + 40 * smooth(0.3, 0.45, fbm(x + 500, z, 380, 2))
	local o = dist(x, z, R.OASIS)
	h += (28 - h) * (1 - smooth(80, 150, o))
	if o < 34 then
		h = math.min(h, 12 + 16 * smooth(14, 34, o)) -- oasis pond
	end
	-- the half-buried statue stands on a low rise
	h += 12 * (1 - smooth(20, 90, dist(x, z, Vector2.new(1900, -250))))
	return h
end

local function jungleBase(x, z)
	local h = 26 + 12 * fbm(x, z, 130, 3) + 16 * fbm(x, z, 300, 2)
	return h + (28 - h) * (1 - smooth(70, 140, dist(x, z, R.SETTLEMENT)))
end

local function jungle(x, z)
	local h = jungleBase(x, z)
	-- temple hill: hero pieces need a flat pad, so the top (r40) is levelled to the centre height, then raised 26
	local w = 1 - smooth(40, 95, dist(x, z, R.TEMPLE))
	h += (jungleBase(R.TEMPLE.X, R.TEMPLE.Y) - h) * w + 26 * w
	local d = distLine(Vector2.new(x, z), R.JUNGLE_RIVER)
	if d < 60 then
		h = math.min(h, 10 + (h - 10) * smooth(8, 60, d))
	end
	return h
end

-- Coast: land in the east, beach, then the sea. A headland carries the lighthouse; three islands.
local function coast(x, z)
	local land = 26 + 8 * fbm(x, z, 160, 3)
	local head = 1 - smooth(0, 260, math.abs(z - R.LIGHTHOUSE.Y))
	local shore = -1620 + 130 * fbm(z, 0, 300, 2) - 330 * head
	local sea = smooth(shore, shore - 130, x)
	local seabed = -4 - 12 * smooth(shore - 120, shore - 500, x)
	local h = land + (seabed - land) * sea
	h = math.max(h, 26 + 40 * (1 - smooth(25, 170, dist(x, z, R.LIGHTHOUSE))) * head) -- cliff under the lighthouse
	for _, isl in R.ISLANDS do
		h = math.max(h, -6 + 44 * (1 - smooth(15, 90, dist(x, z, isl))))
	end
	local hb = dist(x, z, R.HARBOUR)
	h += (27 - h) * (1 - smooth(60, 130, hb)) * (1 - sea)
	return h
end

local function roadHeight(z)
	local north = 0.12 * math.max(0, -z - 1024) -- the Silverrun pass climbs to its cirque
	return 36 + north
end

-- The heartland's edge hill (T.rawHeight: 120..170 studs over |x|,|z| 800..1000) is a straight square wall that hides every
-- landmark. Outside e 760 it is swapped for a rounded, wobbling rim with a saddle (about 300 wide) on each vista line.
R.PLAZA = Vector2.new(-35, 716)
R.VISTAS = { Vector2.new(1280, 880), Vector2.new(150, 1650), Vector2.new(-1800, 640) } -- Sunspire, Temple, Lighthouse
local function edgeRim(x, z, e)
	local s8 = (math.abs(x) ^ 8 + math.abs(z) ^ 8) ^ 0.125
	local er = e + (s8 - e) * smooth(760, 880, e) + 160 * fbm(x, z, 450, 2)
	local old = smooth(800, 1000, e) * (120 + 50 * fbm(x, z, 120, 2)) -- what T.height added
	local p, gap = Vector2.new(x, z), 0
	for _, v in R.VISTAS do
		gap = math.max(gap, 1 - smooth(60, 180, distSeg(p, R.PLAZA, v)))
	end
	-- a rolling ridge (peak about e 930, gone by 1160), taller in some stretches than others
	local ridge = smooth(800, 930, er) * (1 - smooth(960, 1160, er))
	local rim = ridge * math.clamp(130 + 150 * fbm(x, z, 500, 2) + 40 * fbm(x, z, 120, 2), 40, 220) * (1 - 0.8 * gap)
	return (rim - old) * smooth(760, 820, e)
end

function R.height(x, z)
	local e = math.max(math.abs(x), math.abs(z))
	local h = T.height(x, z)
	if e <= 760 then
		return h
	end
	h += edgeRim(x, z, e)
	local w = smooth(1000, 1160, e)
	if w > 0 then
		local wd, wj, wc, wp = weights(x, z)
		local target = wp * h -- the north keeps the Greyspine
		if wd > 0.01 then
			target += wd * desert(x, z)
		else
			target += wd * h
		end
		if wj > 0.01 then
			target += wj * jungle(x, z)
		else
			target += wj * h
		end
		if wc > 0.01 then
			target += wc * coast(x, z)
		else
			target += wc * h
		end
		h += (target - h) * w
	end
	-- the Greyspine falls away from the Crown (up to half its height over base 60) so the Crown is the tallest, clearest peak
	local _, _, _, wn = weights(x, z)
	local dc, wr = dist(x, z, Vector2.new(360, -1800)), smooth(1000, 1160, e)
	if h > 60 then
		h = 60 + (h - 60) * (1 - 0.5 * wn * wr * smooth(450, 1000, dc))
	end
	h += (300 - h) * wn * wr * (1 - smooth(60, 300, dc)) -- the ridge noise stops at the foot of the summit: one clean spire
	for _, l in R.LANDMARKS do
		h += l[5] * (1 - smooth(l[4] * 0.2, l[4], dist(x, z, Vector2.new(l[2], l[3])))) ^ 1.5
	end
	-- passes: the roads are cut through the edge hill and run level
	local rd = R.roadDist(x, z)
	if rd < 50 then
		h += (math.min(h, roadHeight(z)) - h) * (1 - smooth(10, 50, rd)) * smooth(760, 860, e)
	end
	local cd = dist(x, z, R.CAMP) -- first Scrapper camp (progression's), flat pad at road level
	if cd < 70 then
		h += (36 - h) * (1 - smooth(30, 70, cd))
	end
	return h
end

-- dominant region for materials: "D" desert, "J" jungle, "C" coast, "P" peaks
local function dominant(x, z)
	local wd, wj, wc, wp = weights(x, z)
	local best, name = wd, "D"
	if wj > best then
		best, name = wj, "J"
	end
	if wc > best then
		best, name = wc, "C"
	end
	if wp > best then
		best, name = wp, "P"
	end
	return name
end

local function material(x, z, h, s)
	local n = fbm(x, z, 60, 2)
	local e = math.max(math.abs(x), math.abs(z))
	if e < 1000 then
		return nil -- heartland edge: the old look (caller keeps T's material by returning nil -> rock/grass rules below)
	end
	if R.roadDist(x, z) < R.ROAD_W + n * 2 then
		return E.Ground
	end
	local r = dominant(x, z)
	if r == "D" then
		if h < 20 then
			return E.Mud
		end
		if dist(x, z, R.OASIS) < 110 then
			return if h < 24 then E.Sand else E.LeafyGrass
		end
		if s > 0.8 or h > 52 then
			return E.Sandstone
		end
		return if n > 0.2 then E.Sandstone else E.Sand
	elseif r == "J" then
		if h < 20 then
			return E.Mud
		end
		if s > 1.0 then
			return E.Rock
		end
		return if n > 0.3 then E.Ground else E.LeafyGrass
	elseif r == "C" then
		if h < 8 then
			return E.Sand
		end
		if s > 0.9 then
			return E.Rock
		end
		if h < 24 then
			return E.Sand
		end
		return if n > 0.2 then E.Ground else E.Grass
	end
	if s > 1.0 then
		return if h > 200 then E.Slate else E.Rock
	end
	if h > 230 and s < 0.8 then
		return E.Snow
	end
	return if h > 120 then E.Rock else E.LeafyGrass
end

function R.chunks()
	local list = {}
	for ci = 0, 15 do
		for cj = 0, 15 do
			if not (ci >= R.SKIP_FROM and ci <= R.SKIP_TO and cj >= R.SKIP_FROM and cj <= R.SKIP_TO) then
				table.insert(list, ci * 16 + cj)
			end
		end
	end
	return list
end

-- Builds one chunk. Returns the number of non-air voxels written. `dry` skips the write (counts only).
function R.buildChunk(c, dry)
	local CH, RES = R.CH, T.RES
	local ci, cj = c // 16, c % 16
	local x0, z0 = -R.HALF + ci * CH * RES, -R.HALF + cj * CH * RES
	local W = CH + 2
	local H = table.create(W * W)
	for a = -1, CH do
		for b = -1, CH do
			H[(a + 1) * W + b + 2] = R.height(x0 + a * RES + RES / 2, z0 + b * RES + RES / 2)
		end
	end
	local function at(a, b)
		return H[(a + 1) * W + b + 2]
	end
	local lo, hi = math.huge, -math.huge
	local bottoms = {}
	for a = 0, CH - 1 do
		for b = 0, CH - 1 do
			local h = at(a, b)
			local bottom = math.min(h, at(a + 1, b), at(a - 1, b), at(a, b + 1), at(a, b - 1)) - T.SHELL
			bottoms[a * CH + b + 1] = bottom
			lo = math.min(lo, bottom)
			hi = math.max(hi, h, T.WATER)
		end
	end
	local y0 = math.floor(lo / RES) * RES
	local ny = (math.ceil((hi + 2) / RES) * RES - y0) // RES
	local mats, occs = {}, {}
	local count = 0
	for a = 1, CH do
		local mx, ox = table.create(ny), table.create(ny)
		for y = 1, ny do
			mx[y] = table.create(CH, E.Air)
			ox[y] = table.create(CH, 0)
		end
		mats[a], occs[a] = mx, ox
	end
	for a = 0, CH - 1 do
		for b = 0, CH - 1 do
			local x, z = x0 + a * RES + RES / 2, z0 + b * RES + RES / 2
			local h = at(a, b)
			local gx = (at(a + 1, b) - at(a - 1, b)) / (2 * RES)
			local gz = (at(a, b + 1) - at(a, b - 1)) / (2 * RES)
			local s = math.sqrt(gx * gx + gz * gz)
			local mat = material(x, z, h, s)
			if mat == nil then
				mat = if s > 1.1 then E.Rock elseif h > 100 then E.Rock else E.Grass
			end
			local bottom = bottoms[a * CH + b + 1]
			for y = 1, ny do
				local yb = y0 + (y - 1) * RES
				local yt = yb + RES
				if yt > bottom and yb < h then
					local occ = math.clamp((h - yb) / RES, 0, 1)
					if occ >= 0.5 or yb >= T.WATER then
						mats[a + 1][y][b + 1] = if yt <= h - 6 and mat ~= E.Snow then E.Rock else mat
						occs[a + 1][y][b + 1] = occ
						count += 1
					else
						mats[a + 1][y][b + 1] = E.Water
						occs[a + 1][y][b + 1] = math.clamp((T.WATER - yb) / RES, 0, 1)
						count += 1
					end
				elseif yb >= h and yb < T.WATER then
					mats[a + 1][y][b + 1] = E.Water
					occs[a + 1][y][b + 1] = math.clamp((T.WATER - yb) / RES, 0, 1)
					count += 1
				end
			end
		end
	end
	if not dry then
		local minV = Vector3.new(x0, y0, z0)
		workspace.Terrain:WriteVoxels(
			Region3.new(minV, minV + Vector3.new(CH * RES, ny * RES, CH * RES)),
			RES,
			mats,
			occs
		)
	end
	return count
end

-- Builds chunks list[first..last]; returns the voxel count. One execute_luau call can take several chunks.
function R.build(first, last, dry)
	local list = R.chunks()
	local total = 0
	for k = first, math.min(last, #list) do
		total += R.buildChunk(list[k], dry)
		task.wait()
	end
	return total
end

function R.paint()
	local t = workspace.Terrain
	t:SetMaterialColor(E.Sandstone, Color3.fromRGB(206, 160, 104))
	t:SetMaterialColor(E.Sand, Color3.fromRGB(222, 190, 132))
end

-- Biome marker boxes: one Persistent model so the client always has them (CollectionService only sees streamed-in parts).
function R.makeBiomes(parent)
	local CS = game:GetService("CollectionService")
	local model = Instance.new("Model")
	model.Name = "Biomes"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, b in R.BIOMES do
		local p = Instance.new("Part")
		p.Name = b[1]
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.new(b[4], 2000, b[5])
		p.Position = Vector3.new(b[2], 0, b[3])
		p:SetAttribute("Biome", b[1])
		CS:AddTag(p, "Biome")
		p.Parent = model
	end
	model.Parent = parent
	return model
end

return R
