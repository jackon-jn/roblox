--!nonstrict
-- Mortalis (World 1) terrain generator. A build tool, not game code: never synced by Rojo.
-- Run in Studio through MCP execute_luau: put this in ServerStorage.MortalisWorldgen (ModuleScript),
-- then T = require(it); workspace.Terrain:Clear(); T.build(0, 63); T.paint().
-- Map: X and Z from -1024 to 1024 studs. North = -Z. Layout: docs/worlds/MORTALIS.md.

local M = {}

M.HALF = 1024
M.RES = 4
M.N = 512
M.WATER = 18
M.SEED = 7.31
M.SHELL = 24 -- solid depth under the lowest neighbouring surface

M.TOWN = Vector2.new(-60, 380) -- Havenrest
M.TOWN_R = 240
M.TOWN_H = 26
M.LAKE = Vector2.new(520, 190) -- Mirrormere
M.LAKE_RX = 250
M.LAKE_RZ = 190
M.RIVER = { -- Silverrun
	Vector2.new(170, -1000),
	Vector2.new(210, -700),
	Vector2.new(150, -480),
	Vector2.new(250, -260),
	Vector2.new(330, -60),
	Vector2.new(450, 60),
}
M.CAMPS = { Vector2.new(-600, -170), Vector2.new(-440, 330), Vector2.new(-320, -560) }
M.CAMP_R = 50
M.ROADS = {
	{ Vector2.new(-60, 148), Vector2.new(0, -100), Vector2.new(-150, -300), Vector2.new(-300, -500) },
	{ Vector2.new(0, -100), Vector2.new(-280, -140), Vector2.new(-540, -170) },
	{ Vector2.new(-292, 380), Vector2.new(-390, 340) },
	{ Vector2.new(172, 380), Vector2.new(300, 320) },
	{ Vector2.new(0, -100), Vector2.new(290, -150), Vector2.new(620, -260) },
	{ Vector2.new(0, -100), Vector2.new(60, -400), Vector2.new(320, -690) },
	{ Vector2.new(-60, 612), Vector2.new(-60, 148) },
	{ Vector2.new(-292, 380), Vector2.new(172, 380) },
	{ Vector2.new(-60, 612), Vector2.new(-20, 760) },
}
M.ROAD_W = 8

local function smooth(a, b, x)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
M.smooth = smooth

local function fbm(x, z, scale, octaves)
	local sum, amp, freq, norm = 0, 1, 1 / scale, 0
	for i = 1, octaves do
		sum += amp * math.noise(x * freq, z * freq, M.SEED + i * 13.7)
		norm += amp
		amp *= 0.5
		freq *= 2
	end
	return sum / norm
end
M.fbm = fbm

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

function M.riverDist(x, z)
	return distLine(Vector2.new(x + 45 * fbm(x, z, 220, 2), z), M.RIVER)
end

function M.roadDist(x, z)
	local p = Vector2.new(x, z)
	local d = math.huge
	for _, r in M.ROADS do
		d = math.min(d, distLine(p, r))
	end
	return d
end

function M.lakeDist(x, z)
	return math.sqrt(((x - M.LAKE.X) / M.LAKE_RX) ^ 2 + ((z - M.LAKE.Y) / M.LAKE_RZ) ^ 2)
end

function M.mountain(z)
	return smooth(-560, -900, z)
end

-- slum ground: outside the west gate
function M.slum(x, z)
	local d = Vector2.new(x, z) - M.TOWN
	local r = d.Magnitude
	local a = math.abs(math.atan2(d.Y, d.X))
	return r > M.TOWN_R - 4 and r < M.TOWN_R + 70 and a > math.pi - 0.5
end

local function rawHeight(x, z)
	local h = 27 + 7 * fbm(x, z, 400, 3) + 2.5 * fbm(x, z, 90, 2)
	h += smooth(-150, -500, x) * 14 * (0.5 + fbm(x, z, 180, 2))
	local front = -500 + 150 * fbm(x, 0, 350, 2)
	local m = smooth(front, front - 400, z)
	if m > 0 then
		local ridge = 1 - math.abs(math.noise(x / 260, z / 260, M.SEED + 50)) * 2
		local peaks = 170 * math.clamp(0.25 + 0.75 * ridge + 0.35 * fbm(x, z, 140, 3), 0, 1.2)
		h += m ^ 1.5 * (50 + peaks)
	end
	local e = smooth(800, 1000, math.max(math.abs(x), math.abs(z)))
	h += e * (120 + 50 * fbm(x, z, 120, 2))
	return h
end

local campHeights = {}
for i, c in M.CAMPS do
	campHeights[i] = rawHeight(c.X, c.Y)
end

function M.height(x, z)
	local h = rawHeight(x, z)
	local p = Vector2.new(x, z)
	local dt = (p - M.TOWN).Magnitude
	h += (M.TOWN_H - h) * (1 - smooth(M.TOWN_R, M.TOWN_R + 80, dt))
	for i, c in M.CAMPS do
		h += (campHeights[i] - h) * (1 - smooth(M.CAMP_R, M.CAMP_R + 40, (p - c).Magnitude))
	end
	local rd = M.roadDist(x, z)
	if rd < 30 then
		local flat = 27 + 7 * fbm(x, z, 400, 3)
		h += (flat - h) * (1 - smooth(M.ROAD_W, 30, rd)) * 0.6 * (1 - M.mountain(z)) * smooth(
			M.TOWN_R,
			M.TOWN_R + 80,
			dt
		)
	end
	h += 22 * (1 - smooth(52, 96, dt)) -- castle hill
	-- Mirrormere basin, fading out so there is no step at its rim
	local dl = M.lakeDist(x, z)
	if dl < 1.6 then
		h = math.min(h, 4 + 21 * smooth(0.3, 1.25, dl) + 60 * smooth(1.25, 1.6, dl))
	end
	-- Silverrun channel; widens in the mountains, fades out before the north edge (no notch in the wall)
	local dr = M.riverDist(x, z)
	if dr < 130 then
		local carved = 10 + (h - 10) * smooth(10, 36 + 90 * M.mountain(z), dr)
		h += (math.min(h, carved) - h) * (1 - smooth(-900, -985, z))
	end
	return h
end

function M.forest(x, z)
	local west = smooth(-120, -380, x + 160 * fbm(x, z, 320, 2))
	local north = smooth(-300, -520, z) * 0.6
	local f = math.clamp(math.max(west, north) + 0.35 * fbm(x, z, 200, 2), 0, 1)
	return f * (1 - 0.85 * smooth(-700, -880, z))
end

local H = {}
M.H = H
local function colX(i)
	return -M.HALF + i * M.RES + M.RES / 2
end
local function idx(i, j)
	return math.clamp(i, 0, M.N - 1) * M.N + math.clamp(j, 0, M.N - 1) + 1
end

function M.computeHeights()
	for i = 0, M.N - 1 do
		for j = 0, M.N - 1 do
			H[i * M.N + j + 1] = M.height(colX(i), colX(j))
		end
	end
end

function M.slope(i, j)
	local gx = (H[idx(i + 1, j)] - H[idx(i - 1, j)]) / (2 * M.RES)
	local gz = (H[idx(i, j + 1)] - H[idx(i, j - 1)]) / (2 * M.RES)
	return math.sqrt(gx * gx + gz * gz)
end

-- Golden fields (Grass), green forest and gardens (LeafyGrass), rock and snow up high.
local E = Enum.Material
local function material(i, j, h)
	local x, z = colX(i), colX(j)
	local s = M.slope(i, j)
	local n = fbm(x, z, 60, 2)
	if h < M.WATER + 2 then
		if M.lakeDist(x, z) < 1.3 then
			return E.Sand
		end
		return if n > 0 then E.Ground else E.Mud
	end
	if s > 1.1 then
		return if M.mountain(z) > 0.3 then E.Slate else E.Rock
	end
	local m = M.mountain(z)
	if m > 0.2 and h > 70 then
		if h > 230 and s < 0.8 then
			return E.Snow
		end
		if s > 0.6 then
			return E.Rock
		end
		return if n > 0.1 then E.Slate elseif h < 110 then E.LeafyGrass else E.Rock
	end
	local dt = (Vector2.new(x, z) - M.TOWN).Magnitude
	if dt < M.TOWN_R then
		if dt < 56 then
			return E.Cobblestone
		end
		if M.roadDist(x, z) < M.ROAD_W then
			return if dt < 152 then E.Cobblestone else E.Ground
		end
		if math.abs(dt - 100) < 5 then
			return E.Cobblestone
		end
		if math.abs(dt - 192) < 5 + n * 2 then
			return E.Ground
		end
		if dt > 154 then
			return if n > 0.2 then E.Mud elseif n > -0.15 then E.Ground else E.Grass
		end
		return E.LeafyGrass -- nobles' lawns and gardens
	end
	if M.roadDist(x, z) < M.ROAD_W + n * 2 then
		return E.Ground
	end
	if M.slum(x, z) then
		return if n > -0.1 then E.Mud else E.Ground
	end
	if h < M.WATER + 4 and M.lakeDist(x, z) < 1.35 then
		return E.Sand
	end
	local f = M.forest(x, z)
	if f > 0.45 then
		return if n > 0.25 then E.Ground else E.LeafyGrass
	end
	if s > 0.75 then
		return E.Ground
	end
	return E.Grass
end

function M.buildChunk(c)
	local CH = 64
	local ci, cj = c // 8, c % 8
	local i0, j0 = ci * CH, cj * CH
	local lo, hi = math.huge, -math.huge
	local shellBottom = {}
	for a = 0, CH - 1 do
		for b = 0, CH - 1 do
			local i, j = i0 + a, j0 + b
			local h = H[idx(i, j)]
			local mn = math.min(h, H[idx(i + 1, j)], H[idx(i - 1, j)], H[idx(i, j + 1)], H[idx(i, j - 1)])
			local bottom = mn - M.SHELL
			shellBottom[a * CH + b + 1] = bottom
			lo = math.min(lo, bottom)
			hi = math.max(hi, h, M.WATER)
		end
	end
	local y0 = math.floor(lo / M.RES) * M.RES
	local y1 = math.ceil((hi + 2) / M.RES) * M.RES
	local ny = (y1 - y0) // M.RES
	local mats, occs = {}, {}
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
			local i, j = i0 + a, j0 + b
			local h = H[idx(i, j)]
			local mat = material(i, j, h)
			local bottom = shellBottom[a * CH + b + 1]
			for y = 1, ny do
				local yb = y0 + (y - 1) * M.RES
				local yt = yb + M.RES
				if yt > bottom and yb < h then
					local occ = math.clamp((h - yb) / M.RES, 0, 1)
					if occ >= 0.5 or yb >= M.WATER then
						mats[a + 1][y][b + 1] = if yt <= h - 6 and mat ~= E.Snow then E.Rock else mat
						occs[a + 1][y][b + 1] = occ
					else
						-- shoreline cell: water only up to the water line (no raised lip)
						mats[a + 1][y][b + 1] = E.Water
						occs[a + 1][y][b + 1] = math.clamp((M.WATER - yb) / M.RES, 0, 1)
					end
				elseif yb >= h and yb < M.WATER then
					mats[a + 1][y][b + 1] = E.Water
					occs[a + 1][y][b + 1] = math.clamp((M.WATER - yb) / M.RES, 0, 1)
				end
			end
		end
	end
	local minV = Vector3.new(colX(i0) - M.RES / 2, y0, colX(j0) - M.RES / 2)
	local region = Region3.new(minV, minV + Vector3.new(CH * M.RES, ny * M.RES, CH * M.RES))
	workspace.Terrain:WriteVoxels(region, M.RES, mats, occs)
end

function M.build(first, last)
	if #H == 0 then
		M.computeHeights()
	end
	for c = first, last do
		M.buildChunk(c)
		task.wait()
	end
end

function M.paint()
	local t = workspace.Terrain
	local colors = {
		[E.Grass] = Color3.fromRGB(180, 152, 70),
		[E.LeafyGrass] = Color3.fromRGB(76, 110, 52),
		[E.Ground] = Color3.fromRGB(128, 100, 70),
		[E.Mud] = Color3.fromRGB(96, 76, 56),
		[E.Rock] = Color3.fromRGB(128, 122, 116),
		[E.Slate] = Color3.fromRGB(100, 98, 104),
		[E.Sand] = Color3.fromRGB(214, 196, 148),
		[E.Snow] = Color3.fromRGB(240, 236, 228),
		[E.Cobblestone] = Color3.fromRGB(150, 140, 126),
	}
	for mat, col in colors do
		t:SetMaterialColor(mat, col)
	end
	t.WaterColor = Color3.fromRGB(48, 96, 104)
	t.WaterTransparency = 0.5
	t.WaterReflectance = 0.7
	t.WaterWaveSize = 0.08
	t.WaterWaveSpeed = 6
	t.Decoration = true
	pcall(function()
		t.GrassLength = 1
	end)
end

return M
