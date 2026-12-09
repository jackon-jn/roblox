--!nonstrict
-- Renders the Mortalis layout plan headless: hillshaded top-down map of R.height with the plan markers on it.
-- Run: cd tools/worldgen && lune run layout_render <out.png> [pixels, default 1024]
-- Prints the terrain-only sightline table from the plaza (no haze; real raycasts under the Ambience haze come in the blockout).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local V = {}
V.__index = V
local function v2(x, y)
	return setmetatable({ X = x, Y = y, Magnitude = math.sqrt(x * x + y * y) }, V)
end
V.__add = function(a, b)
	return v2(a.X + b.X, a.Y + b.Y)
end
V.__sub = function(a, b)
	return v2(a.X - b.X, a.Y - b.Y)
end
V.__mul = function(a, k)
	return v2(a.X * k, a.Y * k)
end
V.Dot = function(a, b)
	return a.X * b.X + a.Y * b.Y
end
local env = {
	Vector2 = { new = v2 },
	Enum = setmetatable({}, {
		__index = function()
			return setmetatable({}, {
				__index = function(_, k)
					return k
				end,
			})
		end,
	}),
	workspace = {},
	task = { wait = function() end },
	game = {},
}
env._G = env
setmetatable(env, { __index = _G })
local function load(name)
	return luau.load(fs.readFile(name), { environment = env, debugName = name })()
end
env.MortalisT = load("mortalis_terrain.luau")
env.MortalisEdge = load("edge_heights.luau")
local R = load("mortalis_regions.luau")

-- ---------------------------------------------------------------- plan data (docs/worlds/MORTALIS-REGIONS.md)
local PLAZA = { x = -35, z = 716, eye = 35 }
-- kind: L landmark (numbered 1-4 = the exit landmarks), W waystone, M major POI, m medium POI, s minor POI
local MARKS = {
	{ 1, "L", 396, -1716, "Crown" },
	{ 2, "L", 1280, 880, "Sunspire" },
	{ 3, "L", 150, 1650, "Temple" },
	{ 4, "L", -1800, 640, "Lighthouse" },
}
for _, w in R.WAYSTONES do
	table.insert(MARKS, { 0, "W", w[2], w[3], w[1] })
end
for _, m in R.MAJOR do
	table.insert(MARKS, { 0, "M", m[2], m[3], m[1] })
end
local POIS = R.pois()
for _, p in POIS do
	table.insert(MARKS, { 0, if p[1] == "medium" then "m" else "s", p[2], p[3], p[4] })
end
local KEEP = { -- keep-out circles: x, z, r
	{ -60, 380, 260 }, -- SafeZone + 20
	{ -130, 670, 40 }, -- dungeon mouth
	{ -600, -170, 50 },
	{ -440, 330, 50 },
	{ -320, -560, 50 },
	{ 150, 1650, 95 }, -- temple pad
}
local TOPS = { -- structure height above ground for the sightline table
	Crown = 30,
	Sunspire = 0,
	Temple = 60,
	Lighthouse = 75,
}

-- ---------------------------------------------------------------- render
local SIZE = tonumber(process.args[2]) or 1024
local OUT = process.args[1] or "layout.png"
local HALF, STEP = 2048, 4096 / SIZE
local hm = table.create(SIZE * SIZE)
local lo, hi = math.huge, -math.huge
local hiAt, loAt = "", ""
local function wx(i)
	return -HALF + (i - 0.5) * STEP
end
for j = 1, SIZE do
	for i = 1, SIZE do
		local h = R.height(wx(i), wx(j))
		hm[(j - 1) * SIZE + i] = h
		if h > hi then
			hi, hiAt = h, wx(i) .. "," .. wx(j)
		end
		if h < lo then
			lo, loAt = h, wx(i) .. "," .. wx(j)
		end
	end
end
print(`height range {lo} .. {hi} (highest at {hiAt}, lowest at {loAt})`)

local px = table.create(SIZE * SIZE * 3, 0)
local function put(i, j, r, g, b)
	if i < 1 or j < 1 or i > SIZE or j > SIZE then
		return
	end
	local o = ((j - 1) * SIZE + i - 1) * 3
	px[o + 1], px[o + 2], px[o + 3] = r, g, b
end
local function lerp(a, b, t)
	return a + (b - a) * t
end
local TINT = { -- base colour per region; height lightens it, snow above 300
	H = { 120, 160, 85 },
	D = { 215, 170, 100 },
	J = { 40, 120, 60 },
	C = { 200, 190, 130 },
	P = { 125, 120, 130 },
}
local function ramp(h, region)
	if h < 18 then -- water
		local t = math.clamp((h + 20) / 38, 0, 1)
		return lerp(12, 60, t), lerp(40, 120, t), lerp(90, 170, t)
	end
	local c = TINT[region]
	local k = 0.85 + math.clamp((h - 18) / 300, 0, 0.5)
	local r, g, b = c[1] * k, c[2] * k, c[3] * k
	if h > 320 then
		local t = math.clamp((h - 320) / 120, 0, 1)
		return lerp(r, 245, t), lerp(g, 245, t), lerp(b, 250, t)
	end
	return r, g, b
end
local function H(i, j)
	return hm[(math.clamp(j, 1, SIZE) - 1) * SIZE + math.clamp(i, 1, SIZE)]
end
for j = 1, SIZE do
	for i = 1, SIZE do
		local h = H(i, j)
		local r, g, b = ramp(h, R.region(wx(i), wx(j)))
		-- hillshade, light from the north-west
		local dx, dz = (H(i + 1, j) - H(i - 1, j)) / (2 * STEP), (H(i, j + 1) - H(i, j - 1)) / (2 * STEP)
		local shade = math.clamp(1 + (-dx - dz) * 1.4, 0.55, 1.45)
		put(i, j, math.clamp(r * shade, 0, 255), math.clamp(g * shade, 0, 255), math.clamp(b * shade, 0, 255))
	end
end

local function toPx(x, z)
	return math.floor((x + HALF) / STEP) + 1, math.floor((z + HALF) / STEP) + 1
end
local function disc(x, z, rad, r, g, b)
	local ci, cj = toPx(x, z)
	for dj = -rad, rad do
		for di = -rad, rad do
			if di * di + dj * dj <= rad * rad then
				put(ci + di, cj + dj, r, g, b)
			end
		end
	end
end
local function ring(x, z, rStuds, r, g, b)
	local n = math.max(60, math.floor(rStuds / STEP * 8))
	for k = 0, n - 1 do
		local a = k / n * math.pi * 2
		local i, j = toPx(x + math.cos(a) * rStuds, z + math.sin(a) * rStuds)
		put(i, j, r, g, b)
	end
end
local function line(x1, z1, x2, z2, r, g, b)
	local n = math.max(2, math.floor(math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) / STEP * 1.5))
	for k = 0, n do
		local t = k / n
		local i, j = toPx(lerp(x1, x2, t), lerp(z1, z2, t))
		put(i, j, r, g, b)
	end
end

-- 3x5 digit font
local FONT = {
	["0"] = "111101101101111",
	["1"] = "010110010010111",
	["2"] = "111001111100111",
	["3"] = "111001111001111",
	["4"] = "101101111001001",
	["5"] = "111100111001111",
	["6"] = "111100111101111",
	["7"] = "111001001001001",
	["8"] = "111101111101111",
	["9"] = "111101111001111",
}
local function text(str, i0, j0, scale, r, g, b)
	for c = 1, #str do
		local glyph = FONT[str:sub(c, c)]
		for k = 0, 14 do
			if glyph:sub(k + 1, k + 1) == "1" then
				for sy = 0, scale - 1 do
					for sx = 0, scale - 1 do
						put(i0 + (c - 1) * 4 * scale + (k % 3) * scale + sx, j0 + (k // 3) * scale + sy, r, g, b)
					end
				end
			end
		end
	end
end

-- grid every 512 studs
for g = -1536, 1536, 512 do
	line(g, -HALF, g, HALF, 255, 255, 255)
	line(-HALF, g, HALF, g, 255, 255, 255)
end
for _, k in KEEP do
	ring(k[1], k[2], k[3], 255, 60, 220)
end
for _, pts in R.ROADS do
	for k = 1, #pts - 1 do
		line(pts[k].X, pts[k].Y, pts[k + 1].X, pts[k + 1].Y, 120, 70, 20)
		line(pts[k].X + STEP, pts[k].Y, pts[k + 1].X + STEP, pts[k + 1].Y, 120, 70, 20)
	end
end
-- plaza and its four exit sightlines (dashed)
local eyeY = R.height(PLAZA.x, PLAZA.z) + 5.2 -- plaza paving top 29.8 plus eye height
local function blockedAt(x, z, extra)
	local topY = R.height(x, z) + extra
	local dx, dz = x - PLAZA.x, z - PLAZA.z
	local d = math.sqrt(dx * dx + dz * dz)
	for t = 20, d - 30, 8 do
		local f = t / d
		if R.height(PLAZA.x + dx * f, PLAZA.z + dz * f) > lerp(eyeY, topY, f) then
			return t, d, topY
		end
	end
	return nil, d, topY
end
disc(PLAZA.x, PLAZA.z, 4, 255, 255, 0)
for _, m in MARKS do
	if m[2] == "L" then
		local blocked = blockedAt(m[3], m[4], TOPS[m[5]])
		local n = math.floor(math.sqrt((m[3] - PLAZA.x) ^ 2 + (m[4] - PLAZA.z) ^ 2) / 40)
		for k = 0, n, 2 do -- dashed, green = clear, red = blocked
			local t = k / n
			local i, j = toPx(lerp(PLAZA.x, m[3], t), lerp(PLAZA.z, m[4], t))
			for d = 0, 1 do
				if blocked then
					put(i + d, j, 255, 40, 40)
					put(i, j + d, 255, 40, 40)
				else
					put(i + d, j, 60, 255, 60)
					put(i, j + d, 60, 255, 60)
				end
			end
		end
	end
end
local COL = {
	L = { 255, 40, 40 },
	W = { 40, 220, 255 },
	M = { 255, 150, 0 },
	m = { 255, 255, 255 },
	s = { 230, 60, 230 },
}
local RAD = { L = 7, W = 4, M = 5, m = 3, s = 2 }
for _, m in MARKS do
	local c = COL[m[2]]
	disc(m[3], m[4], RAD[m[2]], c[1], c[2], c[3])
	if m[1] > 0 then
		local ci, cj = toPx(m[3], m[4])
		text(tostring(m[1]), ci + 9, cj - 5, 2, 255, 255, 255)
	end
end

-- ---------------------------------------------------------------- PNG (stored deflate through lune serde)
local function crc32(data)
	local crc = 0xFFFFFFFF
	for k = 1, #data do
		crc = bit32.bxor(crc, data:byte(k))
		for _ = 1, 8 do
			crc = if bit32.band(crc, 1) == 1 then bit32.bxor(bit32.rshift(crc, 1), 0xEDB88320) else bit32.rshift(crc, 1)
		end
	end
	return bit32.bxor(crc, 0xFFFFFFFF)
end
local function be32(n)
	return string.pack(">I4", n)
end
local function chunk(kind, data)
	return be32(#data) .. kind .. data .. be32(crc32(kind .. data))
end
local rows = table.create(SIZE)
for j = 1, SIZE do
	local row = table.create(SIZE * 3 + 1)
	row[1] = "\0"
	local o = (j - 1) * SIZE * 3
	local parts = {}
	for k = 1, SIZE * 3 do
		parts[k] = string.char(math.floor(px[o + k]))
	end
	rows[j] = "\0" .. table.concat(parts)
end
local raw = table.concat(rows)
local zdata = serde.compress("zlib", raw)
local png = "\137PNG\r\n\26\n"
	.. chunk("IHDR", be32(SIZE) .. be32(SIZE) .. "\8\2\0\0\0")
	.. chunk("IDAT", zdata)
	.. chunk("IEND", "")
fs.writeFile(OUT, png)
print(`wrote {OUT} {SIZE}x{SIZE}, {STEP} studs/px, {#png} bytes`)

-- ---------------------------------------------------------------- terrain-only sightlines from the plaza eye
print("sightlines from the plaza (terrain only, no haze):")
local function sight(name, x, z, extra)
	local blocked, d, topY = blockedAt(x, z, extra)
	local ang = math.deg(math.atan2(topY - eyeY, d))
	print(
		`{name}: dist {math.floor(d)} top y {math.floor(topY)} elev {math.floor(ang * 10) / 10} deg {if blocked
			then "BLOCKED at " .. math.floor(blocked)
			else "clear"}`
	)
end
sight("Crown", 396, -1716, TOPS.Crown)
sight("Sunspire", 1280, 880, 0)
sight("Temple", 150, 1650, TOPS.Temple)
sight("Lighthouse", -1800, 640, TOPS.Lighthouse)

-- reveal layers per road: walking each road, how often does the view 250 studs ahead go from blocked to open
print("reveal layers per road (blocked -> open transitions of the view 140 studs ahead, eye +5):")
local names = {}
for name in R.ROADS do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	local pts = R.ROADS[name]
	local pos, total = {}, 0
	for k = 1, #pts - 1 do
		local seg = (pts[k + 1] - pts[k]).Magnitude
		for s = 0, seg - 1, 10 do
			local f = s / seg
			table.insert(pos, { lerp(pts[k].X, pts[k + 1].X, f), lerp(pts[k].Y, pts[k + 1].Y, f) })
		end
		total += seg
	end
	local layers, was = 0, false
	for idx = 1, #pos - 14 do
		local a, b = pos[idx], pos[idx + 14]
		local ay = R.height(a[1], a[2]) + 5
		local by = R.height(b[1], b[2]) + 5
		local blocked = false
		for q = 1, 12 do
			local f = q / 13
			if R.height(lerp(a[1], b[1], f), lerp(a[2], b[2], f)) > lerp(ay, by, f) then
				blocked = true
				break
			end
		end
		if was and not blocked then
			layers += 1
		end
		was = blocked
	end
	print(`{name}: length {math.floor(total)}, reveal layers {layers}`)
end

-- POI density per region (generated POIs plus majors and waystones)
local dens = {}
local function bump(region, tier)
	dens[region] = dens[region] or {}
	dens[region][tier] = (dens[region][tier] or 0) + 1
end
for _, m in MARKS do
	if m[2] ~= "L" then
		bump(R.region(m[3], m[4]), m[2])
	end
end
print("POIs per region (W waystone, M major, m medium, s minor):")
for region, t in dens do
	print(`{region}: W {t.W or 0} M {t.M or 0} m {t.m or 0} s {t.s or 0}`)
end
