--!nonstrict
-- Mortalis regions (issue #90): the 2048..4096 stud ring around the heartland. A build tool, not game code.
-- Run in Studio through MCP execute_luau, after mortalis_terrain.luau is in ServerStorage.MortalisWorldgen:
--   put this in ServerStorage.MortalisRegions (ModuleScript); R = require(it); R.paint();
--   R.build(first, last) over chunk numbers from R.chunks() (one chunk = 256 x 256 studs; call a few per execute_luau).
-- The heartland (|x|,|z| <= 760) is never rewritten. Layout and plan: docs/worlds/MORTALIS-REGIONS.md.
-- Shape: the old square edge hill is gone; the borders are real landforms (a spine range in the north, an escarpment line
-- in the east, a river and karst in the south, a shoreline in the west), each with medium occluders and reveal crests.

local T = _G.MortalisT or require(game:GetService("ServerStorage").MortalisWorldgen) -- _G.MortalisT: headless dry run
local smooth, fbm = T.smooth, T.fbm
local E = Enum.Material

local R = {}

R.HALF = 2048
R.CH = 64 -- columns per chunk side; 16 x 16 chunks cover the whole map
R.SKIP_FROM, R.SKIP_TO = 5, 10 -- chunks fully inside the untouched heartland (|x|,|z| <= 768)
R.SHELL = 16 -- solid skin under the lowest neighbouring surface (air below it); the heartland uses T.SHELL = 24
R.SEABED = -14 -- deepest seabed: 32 studs under the water level (the cap is 40)

-- Region roads: one constant table. The first point of each main road is the end of an existing heartland road.
-- They follow valleys (the barrier landforms are cut open along them) and bend around the occluders.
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
-- Natural landmarks: { name, x, z, radius, height added }. Peaks of the Greyspine and the Sunspire.
R.LANDMARKS = {
	{ "Crown", 396, -1716, 420, 430 },
	{ "Greyfang", -950, -1310, 300, 170 },
	{ "Hollowhorn", 1250, -1540, 320, 170 },
	{ "Stormtooth", -1650, -1312, 280, 200 },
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
R.PLAZA = Vector2.new(-35, 716)
-- The four landmarks the plaza exits look at: Crown (Forest exit), Sunspire (Desert), Temple (Jungle), Lighthouse (Coast).
R.VISTAS = { Vector2.new(396, -1716), Vector2.new(1280, 880), Vector2.new(150, 1650), Vector2.new(-1800, 640) }
-- Difficulty ring (PROPOSAL) by straight distance from the plaza, not from the map centre: 1 under 700, 2 to 1300, 3 to 1900, 4 beyond.
-- Applies outside the heartland (|x| or |z| over 760); the heartland keeps its own tiers.
function R.ring(x: number, z: number): number
	local d = (Vector2.new(x, z) - R.PLAZA).Magnitude
	return if d < 700 then 1 elseif d < 1300 then 2 elseif d < 1900 then 3 else 4
end

-- Biome marker boxes (non-overlapping, they tile the whole 4096 square; the corners join a neighbour).
-- { name, centre x, centre z, size x, size z }
R.BIOMES = {
	{ "Heartland", 0, 0, 2048, 2048 },
	{ "Desert", 1536, -512, 1024, 3072 },
	{ "Jungle", 512, 1536, 3072, 1024 },
	{ "Coast", -1536, 512, 1024, 3072 },
	{ "Peaks", -512, -1536, 3072, 1024 },
}

-- Major points of interest that are not on a road (the road POIs are generated, R.pois). { name, x, z, region }
R.MAJOR = {
	{ "Half-buried statue", 1900, -250, "D" },
	{ "Shipwreck", -1610, -100, "C" }, -- was (-1650,-100): 20 studs under water; the beach edge is walkable
	{ "NE badlands arch", 1150, -1100, "D" }, -- was (1050,-1500): that is 367 studs up the Hollowhorn flank, h about 110 here
	{ "SE savanna baobab grove", 1000, 1500, "J" },
	{ "SW mangrove stilt village", -1000, 1500, "C" },
	{ "NW fjord ice cave", -900, -1620, "P" },
}
-- Waystones (Havenrest has its own). { name, x, z }
R.WAYSTONES = {
	{ "Ridge", 1400, -40 },
	{ "Oasis", 1500, 100 },
	{ "Settlement", 160, 1450 },
	{ "Harbour", -1500, 120 },
	{ "Cirque", 260, -1650 },
	{ "Lighthouse", -1640, 600 },
	{ "Statue", 1830, -210 },
	{ "Spine foot", -300, -1100 },
	{ "Jungle ford", -600, 1500 },
}
-- Off-road medium and minor points the road generator does not reach (Peaks and Jungle were thin). { tier, x, z, road }
R.EXTRA_POIS = {
	{ "medium", -1200, -1000, "PeaksExtra" },
	{ "medium", 700, -1150, "PeaksExtra" },
	{ "minor", -1500, -1000, "PeaksExtra" },
	{ "minor", 1000, -1100, "PeaksExtra" },
	{ "minor", -600, -1150, "PeaksExtra" },
	{ "minor", 300, -1250, "PeaksExtra" },
	{ "medium", 900, 1800, "JungleExtra" },
	{ "minor", 800, 1650, "JungleExtra" },
	{ "medium", 700, 1900, "JungleExtra" },
	{ "medium", -300, 1800, "JungleExtra" },
	{ "minor", 500, 1400, "JungleExtra" },
	{ "minor", 300, 1950, "JungleExtra" },
	{ "minor", -100, 1550, "JungleExtra" },
}

-- ---------------------------------------------------------------- polylines on plain numbers (fast)
local function poly(pts)
	local xs, zs, cum, total = {}, {}, { 0 }, 0
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for i, p in pts do
		xs[i], zs[i] = p.X, p.Y
		x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Y), math.max(z1, p.Y)
		if i > 1 then
			total += math.sqrt((xs[i] - xs[i - 1]) ^ 2 + (zs[i] - zs[i - 1]) ^ 2)
			cum[i] = total
		end
	end
	return { xs = xs, zs = zs, cum = cum, total = total, n = #pts, x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end

-- distance to the line, arc length at the nearest point, side (cross product sign of the nearest segment)
local function nearest(x, z, L)
	local best, bs, bside = math.huge, 0, 0
	local xs, zs = L.xs, L.zs
	for i = 1, L.n - 1 do
		local ax, az = xs[i], zs[i]
		local dx, dz = xs[i + 1] - ax, zs[i + 1] - az
		local len2 = dx * dx + dz * dz
		local t = math.clamp(((x - ax) * dx + (z - az) * dz) / len2, 0, 1)
		local qx, qz = ax + dx * t - x, az + dz * t - z
		local d = qx * qx + qz * qz
		if d < best then
			best, bs, bside = d, L.cum[i] + math.sqrt(len2) * t, dx * (z - az) - dz * (x - ax)
		end
	end
	return math.sqrt(best), bs, bside
end

local function near(x, z, L, r) -- bounding-box early out
	return x > L.x0 - r and x < L.x1 + r and z > L.z0 - r and z < L.z1 + r
end

local ROADP = {}
for name, pts in R.ROADS do
	ROADP[name] = poly(pts)
end

function R.roadDist(x, z)
	local d = math.huge
	for _, L in ROADP do
		if near(x, z, L, 140) then
			d = math.min(d, (nearest(x, z, L)))
		end
	end
	return d
end

-- Landform lines (north is -Z). The signed side of SHORE and ESC is read from the cross product (see use below).
local SPINE = poly({
	Vector2.new(-2048, -1250),
	Vector2.new(-1400, -1350),
	Vector2.new(-800, -1300),
	Vector2.new(-300, -1550),
	Vector2.new(360, -1800),
	Vector2.new(900, -1600),
	Vector2.new(1400, -1500),
	Vector2.new(2048, -1350),
})
-- spurs run from the spine toward the heartland; the roads use the valleys between them
local SPURS = {
	poly({ Vector2.new(-950, -1300), Vector2.new(-1050, -1050), Vector2.new(-950, -800), Vector2.new(-1100, -700) }),
	poly({ Vector2.new(-300, -1550), Vector2.new(-380, -1250), Vector2.new(-330, -1000), Vector2.new(-450, -790) }),
	poly({ Vector2.new(-100, -1620), Vector2.new(-60, -1300), Vector2.new(-90, -1050), Vector2.new(-140, -800) }),
	poly({ Vector2.new(640, -1700), Vector2.new(660, -1350), Vector2.new(650, -1080), Vector2.new(560, -800) }),
	poly({ Vector2.new(900, -1600), Vector2.new(950, -1300), Vector2.new(1030, -1050), Vector2.new(900, -800) }),
	poly({ Vector2.new(1400, -1500), Vector2.new(1500, -1150), Vector2.new(1420, -880) }),
}
local STREAM =
	poly({ Vector2.new(170, -990), Vector2.new(200, -1250), Vector2.new(250, -1480), Vector2.new(300, -1620) })
-- the escarpment: green plain to the west, desert plateau (+58) to the east; runs NNW to SSE, never along an axis
local ESC = poly({
	Vector2.new(760, -1500),
	Vector2.new(830, -1050),
	Vector2.new(960, -600),
	Vector2.new(1130, -180),
	Vector2.new(1350, 300),
	Vector2.new(1560, 640),
	Vector2.new(1760, 880),
})
R.BUTTES = { -- detached buttes on the green side: x, z, radius, height
	{ 830, -1000, 80, 60 },
	{ 900, -400, 60, 48 },
	{ 1060, 160, 85, 56 },
	{ 1190, 640, 60, 40 },
	{ 770, -1350, 95, 72 },
}
-- the west shoreline (north to south): bays, a headland at the lighthouse. The sea is on the west side.
local SHORE = poly({
	Vector2.new(-1500, -2048),
	Vector2.new(-1750, -1700),
	Vector2.new(-1600, -1300),
	Vector2.new(-1820, -900),
	Vector2.new(-1700, -450),
	Vector2.new(-1560, -100),
	Vector2.new(-1640, 150),
	Vector2.new(-1900, 520),
	Vector2.new(-1960, 720),
	Vector2.new(-1800, 950),
	Vector2.new(-1650, 1250),
	Vector2.new(-1850, 1600),
	Vector2.new(-1600, 2048),
})
local FJORD = poly({
	Vector2.new(-1900, -1650),
	Vector2.new(-1700, -1730),
	Vector2.new(-1500, -1640),
	Vector2.new(-1280, -1750),
	Vector2.new(-1080, -1660),
})
R.JUNGLE_RIVER = { -- the heartland's Mirrormere outflow continues south to the sea
	Vector2.new(430, 790),
	Vector2.new(390, 980),
	Vector2.new(330, 1160),
	Vector2.new(300, 1330),
	Vector2.new(300, 1530),
	Vector2.new(330, 1700),
	Vector2.new(310, 1880),
	Vector2.new(330, 2048),
}
local RIVER = poly(R.JUNGLE_RIVER)
R.BAY = Vector2.new(350, 2110) -- the southern sea inlet at the river mouth
local VISTAP = {}
for i, v in R.VISTAS do
	VISTAP[i] = poly({ R.PLAZA, v })
end

-- reveal crests: low rises beside the road valley every 200-270 studs; the road dips behind each one.
-- Each is a spur, not a full-width bank: narrower, shifted to one side so the road bends round it, and cut to a third of
-- its height when it faces a landmark within 60 degrees, so the landmark tip shows over it (fix round 1, 2026-12-10).
R.CRESTS = {}
for _, pts in R.ROADS do
	local L = poly(pts)
	local s = 130
	while s < L.total - 110 do
		for i = 1, L.n - 1 do
			if s >= L.cum[i] and s <= L.cum[i + 1] then
				local f = (s - L.cum[i]) / (L.cum[i + 1] - L.cum[i])
				local dx, dz = L.xs[i + 1] - L.xs[i], L.zs[i + 1] - L.zs[i]
				local len = math.sqrt(dx * dx + dz * dz)
				local k = #R.CRESTS
				local ux, uz = dx / len, dz / len
				local cx, cz = L.xs[i] + dx * f, L.zs[i] + dz * f
				local amp = 15 + (k % 3) * 4
				for _, v in R.VISTAS do
					local vx, vz = v.X - cx, v.Y - cz
					local vd = math.sqrt(vx * vx + vz * vz)
					if vd < 2600 and (vx * ux + vz * uz) / vd > 0.5 then
						amp = amp / 3
					end
				end
				local side = if k % 2 == 0 then 1 else -1
				local shift = side * (50 + (k * 37) % 70)
				table.insert(R.CRESTS, {
					cx - uz * shift,
					cz + ux * shift,
					ux,
					uz,
					amp,
					55 + (k * 29) % 45, -- along half-length
					130 + (k * 53) % 110, -- across half-width
				})
			end
		end
		s += 200 + (#R.CRESTS * 31) % 70
	end
end

-- ---------------------------------------------------------------- shape helpers
local function dist(x, z, p)
	return math.sqrt((x - p.X) ^ 2 + (z - p.Y) ^ 2)
end

local function ridged(x, z, s)
	return math.clamp(1 - math.abs(math.noise(x / s, z / s, T.SEED + 50)) * 2, 0, 1)
end

local function hash2(i, j)
	local s = math.sin(i * 127.1 + j * 311.7) * 43758.5453
	return s - math.floor(s)
end

-- jungle karst: steep limestone towers on a jittered 240 stud grid
local function karst(x, z)
	local C = 240
	local ci, cj = math.floor(x / C), math.floor(z / C)
	local best = 0
	for di = -1, 1 do
		for dj = -1, 1 do
			local i, j = ci + di, cj + dj
			if hash2(i, j) < 0.6 then
				local cx = (i + 0.2 + 0.6 * hash2(i + 7, j + 3)) * C
				local cz = (j + 0.2 + 0.6 * hash2(i + 2, j + 9)) * C
				local r = 45 + 45 * hash2(i + 4, j + 1)
				local d = math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2)
				if d < r * 1.4 then
					best = math.max(best, (45 + 65 * hash2(i + 8, j + 5)) * (1 - smooth(r * 0.25, r * 1.4, d)) ^ 0.9)
				end
			end
		end
	end
	return best
end

-- the old heartland mountain term (T.rawHeight), removed outside the heartland so the spine is the only mountain
local function mountTerm(x, z)
	local front = -500 + 150 * fbm(x, 0, 350, 2)
	local m = smooth(front, front - 400, z)
	if m <= 0 then
		return 0
	end
	local ridge = 1 - math.abs(math.noise(x / 260, z / 260, T.SEED + 50)) * 2
	local peaks = 170 * math.clamp(0.25 + 0.75 * ridge + 0.35 * fbm(x, z, 140, 3), 0, 1.2)
	return m ^ 1.5 * (50 + peaks)
end

-- old jungle level used for the temple pad (kept so the pad height does not change)
local function jungleBase(x, z)
	local h = 26 + 12 * fbm(x, z, 130, 3) + 16 * fbm(x, z, 300, 2)
	return h + (28 - h) * (1 - smooth(70, 140, dist(x, z, R.SETTLEMENT)))
end
local TEMPLE_PAD = jungleBase(R.TEMPLE.X, R.TEMPLE.Y) + 26

-- region masks 0..1 on warped coordinates (150-250 stud blends). Returns D desert, J jungle, C coast, P peaks.
local function masks(x, z)
	local wx, wz = x + 140 * fbm(x + 11, z - 7, 380, 2), z + 140 * fbm(x - 5, z + 13, 380, 2)
	local mD, mC, mP = 0, 0, 0
	if wx > 500 then
		local d, _, side = nearest(wx, wz, ESC)
		mD = smooth(-120, 120, if side < 0 then d else -d)
		mD = math.max(mD, 0.8 * smooth(1000, 1300, wx) * smooth(300, 700, wz))
	end
	if wx < -600 then
		local d, _, side = nearest(wx, wz, SHORE)
		mC = 1 - smooth(450, 750, if side > 0 then -d else d) -- inland distance
	end
	if wz < -600 then
		mP = 1 - smooth(450, 800, (nearest(wx, wz, SPINE)))
	end
	return mD, smooth(850, 1150, wz), mC, mP
end

function R.region(x, z)
	local e = math.max(math.abs(x), math.abs(z))
	if e <= 760 then
		return "H"
	end
	local mD, mJ, mC, mP = masks(x, z)
	local best, name = 0.4, "H"
	for _, c in { { mD, "D" }, { mJ, "J" }, { mC, "C" }, { mP, "P" } } do
		if c[1] > best then
			best, name = c[1], c[2]
		end
	end
	return name
end

-- ---------------------------------------------------------------- the height
local function rawHeight(x, z)
	local e = math.max(math.abs(x), math.abs(z))
	local g = T.height(x, z)
	if e <= 760 then
		return g
	end
	-- the old square edge hill and the old noise mountains are replaced by the landforms below
	local floor0 = math.min(g, 20) -- the old Silverrun carve already lowered g; the removals below must not dig under it
	g -= smooth(800, 1000, e) * (120 + 50 * fbm(x, z, 120, 2))
	local wm = math.max(
		smooth(-740, -900, z + 90 * fbm(x + 300, z, 300, 2)),
		smooth(740, 900, math.abs(x) + 90 * fbm(x, z + 300, 300, 2))
	)
	if wm > 0 then
		g -= wm * smooth(760, 860, e) * mountTerm(x, z) -- zero at the heartland edge, no seam
	end
	g = math.max(g, floor0) -- was -253 at (180,-908)
	local ew = smooth(760, 860, e)
	local wx, wz = x + 140 * fbm(x + 11, z - 7, 380, 2), z + 140 * fbm(x - 5, z + 13, 380, 2)
	local rd = R.roadDist(x, z)
	-- barrier features are cut open along the roads (valleys, passes) and along the four plaza sightlines (saddles)
	local cm = 0.35 + 0.65 * smooth(35, 110, rd)
	local gap = 0
	for i, L in VISTAP do
		if z < 900 or i > 2 then
			-- the saddle fades out near the landmark so the Crown keeps its full spine under it
			gap = math.max(gap, (1 - smooth(70, 200, (nearest(x, z, L)))) * smooth(250, 600, dist(x, z, R.VISTAS[i])))
		end
	end
	local vm = 1 - 0.85 * gap
	local bar = 0

	-- north: the Greyspine, spurs between the valleys, a stream in the Silverrun valley
	if wz < -700 then
		local dSp = nearest(wx, wz, SPINE)
		if dSp < 420 then
			bar += 250 * (1 - smooth(50, 380, dSp)) ^ 1.4 * (0.55 + 0.45 * ridged(wx, wz, 200))
			bar += 60 * (1 - smooth(0, 110, dSp)) ^ 2 * ridged(wx, wz, 90)
		end
		for _, L in SPURS do
			if near(wx, wz, L, 200) then
				local d, s = nearest(wx, wz, L)
				if d < 200 then
					bar += 130 * (1 - 0.7 * s / L.total) * (1 - smooth(25, 200, d)) ^ 1.2 * (0.6 + 0.4 * ridged(
						wx,
						wz,
						130
					))
				end
			end
		end
	end

	-- east: plateau behind the escarpment, dunes and mesas on it, buttes on the green side, the oasis basin
	if wx > 500 then
		local d, s, side = nearest(wx, wz, ESC)
		local sdE = if side < 0 then d else -d
		local u = s / ESC.total
		local taper = smooth(0, 0.1, u) * (1 - smooth(0.78, 1, u)) -- the sign of sdE flips past either end of the line
		local ob = smooth(70, 190, dist(x, z, R.OASIS))
		local pl = smooth(100, 300, sdE) * taper * ob
		bar += 58 * smooth(-70, 70, sdE) * taper * ob
		if pl > 0 then
			bar += pl * 9 * math.max(
				0,
				1 - math.abs(math.noise((wx * 0.5 + wz * 0.87) / 220, (-wx * 0.87 + wz * 0.5) / 70, T.SEED + 90)) * 2.2
			)
			bar += pl * 55 * smooth(0.22, 0.3, fbm(wx + 500, wz - 200, 300, 2))
		end
		for _, b in R.BUTTES do
			local bd = math.sqrt((x - b[1]) ^ 2 + (z - b[2]) ^ 2)
			if bd < b[3] then
				bar += b[4] * (1 - smooth(b[3] * 0.55, b[3], bd))
			end
		end
		-- savanna kopjes in the south-east
		bar += 38 * smooth(0.3, 0.38, fbm(x - 300, z + 400, 200, 2)) * smooth(500, 900, x) * smooth(1000, 1300, z) * smooth(
			160,
			260,
			dist(x, z, Vector2.new(1000, 1500))
		)
	end

	-- south: karst towers (kept off the temple, the settlement and the river mouth), wet flats in the south-west
	local mJ = smooth(850, 1150, wz)
	if mJ > 0.05 then
		local dt, ds = dist(x, z, R.TEMPLE), dist(x, z, R.SETTLEMENT)
		bar += karst(x, z) * smooth(0.3, 0.7, mJ) * smooth(200, 320, dt) * smooth(110, 200, ds) * smooth(
			60,
			200,
			nearest(x, z, RIVER)
		)
	end

	-- west: rolling downs inland, a bluff parallel to the shore, a beach strip
	local dIn, sdW = 0, -9999
	if wx < -900 then
		-- a second, tighter warp breaks the long straight segments into coves and points
		local d, _, side = nearest(wx + 80 * fbm(x + 3, z + 5, 150, 3), wz + 80 * fbm(x - 8, z + 2, 150, 3), SHORE)
		sdW = if side > 0 then d else -d
		dIn = -sdW
		if dIn > 0 then
			local wf = smooth(-880, -1080, wx) -- fade in, so the downs and the bluff do not start on a straight line at x = -900
			bar += wf * 42 * smooth(-0.05, 0.45, fbm(wx + 200, wz - 900, 260, 3)) * smooth(0, 200, dIn) * (1 - smooth(
				700,
				1000,
				dIn
			))
			bar += wf * 48 * (1 - smooth(25, 110, math.abs(dIn - 330))) * (0.6 + 0.4 * fbm(wx, wz, 200, 2) + 0.2)
		end
	end

	local h = g + bar * cm * vm * ew

	-- named peaks and the Sunspire
	for _, l in R.LANDMARKS do
		local d = math.sqrt((x - l[2]) ^ 2 + (z - l[3]) ^ 2)
		if d < l[4] then
			h += l[5] * (1 - smooth(l[4] * 0.2, l[4], d)) ^ 1.5 * (0.35 + 0.65 * smooth(25, 110, rd))
		end
	end
	-- reveal crests: the ground rises across the valley and falls behind, so the next view opens as the road tops it
	if rd < 380 then
		for _, c in R.CRESTS do
			local ax, az = x - c[1], z - c[2]
			if math.abs(ax) < 380 and math.abs(az) < 380 then
				local along = (ax * c[3] + az * c[4]) / c[6]
				local across = (-ax * c[4] + az * c[3]) / c[7]
				h += ew * c[5] * (1 - smooth(0.3, 1, math.sqrt(along * along + across * across)))
			end
		end
	end

	-- rivers and streams
	if z < -990 then
		local d = nearest(x, z, STREAM)
		if d < 45 then
			h = math.min(h, 14 + (h - 14) * smooth(6, 45, d))
		end
	end
	if mJ > 0.05 then
		local d = nearest(x, z, RIVER)
		if d < 90 then
			h = math.min(h, 10 + (h - 10) * smooth(8, 90, d))
		end
		local wet = 1 - smooth(150, 520, dist(x, z, Vector2.new(-1000, 1500)) + 80 * fbm(x, z, 200, 2)) -- mangrove flats
		h += (14 + 5 * fbm(x, z, 90, 2) - h) * 0.85 * wet * ew
	end

	-- west: beach, the lighthouse cliff, the sea, islands; the fjord in the north-west
	if wx < -900 then
		local beach = 1 - smooth(30, 200, dIn)
		if dIn > 0 then
			h += (22 + 2 * fbm(x, z, 90, 2) - h) * 0.9 * beach
		end
		h += 42 * (1 - smooth(60, 230, dist(x, z, R.LIGHTHOUSE)))
		local t = smooth(-30, 60, sdW)
		h += (-4 + (R.SEABED + 4) * smooth(40, 420, sdW) - h) * t
		for _, isl in R.ISLANDS do
			h = math.max(h, -6 + 44 * (1 - smooth(15, 90, dist(x, z, isl))))
		end
		local hb = dist(x, z, R.HARBOUR)
		if sdW < 0 then
			h += (27 - h) * (1 - smooth(60, 130, hb))
		end
		if z < -1400 then
			-- the noise bends the banks so the inlet is not a straight channel
			local d = nearest(x, z, FJORD) + 55 * fbm(x + 40, z - 90, 170, 3) + 25 * fbm(x, z, 60, 2)
			if d < 170 then
				h += (R.SEABED + 8 - h) * (1 - smooth(35, 110, d))
			end
		end
	end
	-- the southern sea inlet at the river mouth
	if z > 1800 then
		local q = math.sqrt(((x - R.BAY.X) / 560) ^ 2 + ((z - R.BAY.Y) / 260) ^ 2) + 0.12 * fbm(x, z, 200, 2)
		local t = 1 - smooth(0.85, 1.1, q)
		h += (-4 - 8 * t * t - h) * t
	end

	-- fixed pads and rises
	if rd < 6 then
		h = math.max(h, 19) -- roads never dip under the waterline
	end
	local o = dist(x, z, R.OASIS)
	if o < 34 then
		h = math.min(h, 12 + 16 * smooth(14, 34, o)) -- oasis pond
	end
	h += 12 * (1 - smooth(20, 90, dist(x, z, Vector2.new(1900, -250)))) -- the half-buried statue stands on a low rise
	local dtp = dist(x, z, R.TEMPLE) -- temple hill: hero pieces need a flat pad, so the top (r40) is levelled and the hill rises
	if dtp < 95 then
		local w = 1 - smooth(40, 95, dtp)
		h += (TEMPLE_PAD - h) * w
	end
	local ds = dist(x, z, R.SETTLEMENT)
	if ds < 140 then
		h += (28 - h) * (1 - smooth(70, 140, ds))
	end
	local cd = dist(x, z, R.CAMP) -- first Scrapper camp (progression's), flat pad at road level
	if cd < 70 then
		h += (36 - h) * (1 - smooth(30, 70, cd))
	end
	return h
end

-- the old square edge hill climbs 12 studs per 8 at the heartland edge (N side): outside the edge the ground may
-- rise at most 5 per 8 from the edge height (the cap limits height above the edge, not slope: a few outward steps
-- reach 8.9, see MORTALIS-REGIONS.md "Known items")
local SEAM_RISE, SEAM_REACH, EDGE_BLEND = 5 / 8, 60, 40
-- Built heartland edge heights (edge_heights.luau, sampled by ray): the heartland never matches T.height exactly at |768|.
local EDGE = _G.MortalisEdge or require(game:GetService("ServerStorage").MortalisEdge)
local function edgeHeight(x, z)
	local side, s
	if math.abs(z) >= math.abs(x) then
		side, s = if z < 0 then EDGE.N else EDGE.S, x
	else
		side, s = if x < 0 then EDGE.W else EDGE.E, z
	end
	local f = (math.clamp(s, -768, 768) + 768) / EDGE.STEP
	local i = math.floor(f)
	local a, b = side[i + 1], side[math.min(i + 2, #side)]
	return a + (b - a) * (f - i)
end
function R.height(x, z)
	local h = rawHeight(x, z)
	local e = math.max(math.abs(x), math.abs(z))
	if e > 768 and e < 768 + SEAM_REACH + 120 then
		local edge = edgeHeight(x, z)
		if e < 768 + EDGE_BLEND then
			h = edge + (h - edge) * smooth(768, 768 + EDGE_BLEND, e)
		end
		local cap = edge + SEAM_RISE * (e - 768)
		if h > cap then
			-- release the cap over 120 studs past its reach so it does not leave a new cliff
			h = cap + (h - cap) * smooth(768 + SEAM_REACH, 768 + SEAM_REACH + 120, e)
		end
	end
	return h
end

local function material(x, z, h, s)
	local n = fbm(x, z, 60, 2)
	local e = math.max(math.abs(x), math.abs(z))
	if e < 1000 then
		return nil -- heartland edge: the old look (caller falls back to rock/grass rules)
	end
	local rdist = R.roadDist(x, z)
	if rdist < R.ROAD_W + n * 2 then
		return if rdist < R.ROAD_W * 0.5 + n * 2 then E.Cobblestone else E.Ground -- cobbled core, dirt shoulders
	end
	local r = R.region(x, z)
	if r == "D" then
		if h < 20 then
			return E.Mud
		end
		if dist(x, z, R.OASIS) < 110 then
			return if h < 24 then E.Sand else E.LeafyGrass
		end
		if s > 0.8 or h > 100 then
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
		if x > 500 then
			return if n > 0.1 then E.Ground else E.Grass -- savanna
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
	elseif r == "P" then
		if s > 1.0 then
			return if h > 200 then E.Slate else E.Rock
		end
		if h > 230 and s < 0.8 then
			return E.Snow
		end
		return if h > 120 then E.Rock else E.LeafyGrass
	end
	return nil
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
			local bottom = math.min(h, at(a + 1, b), at(a - 1, b), at(a, b + 1), at(a, b - 1)) - R.SHELL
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
		-- clear older terrain of this column first (y -64..448), else old floors stay as slabs under the new skin
		workspace.Terrain:FillBlock(
			CFrame.new(x0 + CH * RES / 2, 192, z0 + CH * RES / 2),
			Vector3.new(CH * RES, 512, CH * RES),
			E.Air
		)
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
	-- A Part is at most 2048 studs on a side, so a longer box is two halves with the same Biome attribute.
	local function add(name, suffix, x, z, sx, sz)
		local p = Instance.new("Part")
		p.Name = name .. suffix
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.new(sx, 2000, sz)
		p.Position = Vector3.new(x, 0, z)
		p:SetAttribute("Biome", name)
		CS:AddTag(p, "Biome")
		p.Parent = model
	end
	for _, b in R.BIOMES do
		local name, x, z, sx, sz = table.unpack(b)
		if sx > 2048 then
			add(name, "1", x - sx / 4, z, sx / 2, sz)
			add(name, "2", x + sx / 4, z, sx / 2, sz)
		elseif sz > 2048 then
			add(name, "1", x, z - sz / 4, sx, sz / 2)
			add(name, "2", x, z + sz / 4, sx, sz / 2)
		else
			add(name, "", x, z, sx, sz)
		end
	end
	model.Parent = parent
	return model
end

-- Road points of interest, generated so the renderer and the doc count the same ones. Medium (something to do): about
-- every 400 studs, 60-150 off the road; minor (something to see): about every 160, 30-80 off. Returns { {tier, x, z, road} }.
function R.pois()
	local out = {}
	local keep = { { -60, 380, 280 }, { -130, 670, 60 }, { -600, -170, 70 }, { -440, 330, 70 }, { -320, -560, 70 } }
	local function free(x, z)
		if R.height(x, z) < 22 then
			return false
		end
		for _, k in keep do
			if math.sqrt((x - k[1]) ^ 2 + (z - k[2]) ^ 2) < k[3] then
				return false
			end
		end
		return true
	end
	local names = {}
	for name in R.ROADS do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local L = poly(R.ROADS[name])
		for tier, spacing in { medium = 400, minor = 160 } do
			local k, s = 0, if tier == "medium" then 220 else 90
			while s < L.total - 60 do
				k += 1
				for i = 1, L.n - 1 do
					if s >= L.cum[i] and s <= L.cum[i + 1] then
						local f = (s - L.cum[i]) / (L.cum[i + 1] - L.cum[i])
						local dx, dz = L.xs[i + 1] - L.xs[i], L.zs[i + 1] - L.zs[i]
						local len = math.sqrt(dx * dx + dz * dz)
						local off = (
							if tier == "medium" then 60 + 90 * hash2(k, #name) else 30 + 50 * hash2(k, #name + 3)
						) * (if k % 2 == 0 then 1 else -1)
						local px = L.xs[i] + dx * f - dz / len * off
						local pz = L.zs[i] + dz * f + dx / len * off
						if not free(px, pz) then
							px, pz = L.xs[i] + dx * f + dz / len * off, L.zs[i] + dz * f - dx / len * off
						end
						if free(px, pz) then
							table.insert(out, { tier, px, pz, name })
						end
					end
				end
				s += spacing
			end
		end
	end
	for _, p in R.EXTRA_POIS do
		if free(p[2], p[3]) then
			table.insert(out, p)
		end
	end
	return out
end

return R
