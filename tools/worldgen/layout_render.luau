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
local R = load("mortalis_regions.luau")

-- ---------------------------------------------------------------- plan data (docs/worlds/MORTALIS-REGIONS.md)
local PLAZA = { x = -35, z = 716, eye = 35 }
-- N: number on the map. kind: L landmark, W waystone, M major POI, m medium POI, R reveal point
local MARKS = {
	{ 1, "L", 360, -1800, "Crown" },
	{ 2, "L", 1280, 880, "Sunspire" },
	{ 3, "L", 150, 1650, "Temple" },
	{ 4, "L", -1800, 640, "Lighthouse" },
	{ 5, "R", 1400, -40, "Desert ridge reveal" },
	{ 6, "R", 210, 1250, "Jungle dog-leg reveal" },
	{ 7, "R", -1330, 200, "Coast bluff reveal" },
	{ 8, "R", 260, -1450, "Peaks shoulder reveal" },
	{ 9, "W", 1400, -40, "Ridge waystone" },
	{ 10, "W", 1500, 100, "Oasis waystone" },
	{ 11, "W", 160, 1450, "Settlement waystone" },
	{ 12, "W", -1500, 120, "Harbour waystone" },
	{ 13, "W", 260, -1650, "Cirque waystone" },
	{ 14, "W", -1640, 600, "Lighthouse waystone" },
	{ 15, "W", 1830, -210, "Statue waystone" },
	{ 16, "M", 1900, -250, "Half-buried statue" },
	{ 17, "M", -1650, -100, "Shipwreck" },
	{ 18, "M", 1050, -1500, "NE badlands arch" },
	{ 19, "M", 1000, 1500, "SE savanna baobab grove" },
	{ 20, "M", -1000, 1500, "SW mangrove stilt village" },
	{ 21, "M", -900, -1500, "NW fjord ice cave" },
}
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
local hiAt = ""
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
		lo = math.min(lo, h)
	end
end
print(`height range {lo} .. {hi} (highest at {hiAt})`)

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
local function ramp(h)
	if h < 18 then -- water
		local t = math.clamp((h + 20) / 38, 0, 1)
		return lerp(12, 60, t), lerp(40, 120, t), lerp(90, 170, t)
	elseif h < 60 then
		local t = (h - 18) / 42
		return lerp(110, 150, t), lerp(150, 160, t), lerp(80, 90, t)
	elseif h < 160 then
		local t = (h - 60) / 100
		return lerp(150, 140, t), lerp(160, 120, t), lerp(90, 100, t)
	end
	local t = math.clamp((h - 160) / 280, 0, 1)
	return lerp(140, 245, t), lerp(120, 245, t), lerp(100, 250, t)
end
local function H(i, j)
	return hm[(math.clamp(j, 1, SIZE) - 1) * SIZE + math.clamp(i, 1, SIZE)]
end
for j = 1, SIZE do
	for i = 1, SIZE do
		local h = H(i, j)
		local r, g, b = ramp(h)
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
-- heartland square and biome borders (thin white-ish dashes are the grid; red = heartland edge |e| 1024)
line(-1024, -1024, 1024, -1024, 200, 60, 60)
line(1024, -1024, 1024, 1024, 200, 60, 60)
line(1024, 1024, -1024, 1024, 200, 60, 60)
line(-1024, 1024, -1024, -1024, 200, 60, 60)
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
disc(PLAZA.x, PLAZA.z, 4, 255, 255, 0)
for _, a in { 318, 8, 90, 175 } do
	local rad = math.rad(a)
	for t = 80, 2600, 60 do
		local i, j = toPx(PLAZA.x + math.cos(rad) * t, PLAZA.z + math.sin(rad) * t)
		put(i, j, 255, 255, 0)
	end
end
local COL = { L = { 255, 40, 40 }, W = { 40, 220, 255 }, M = { 255, 150, 0 }, R = { 255, 0, 255 } }
for _, m in MARKS do
	local c = COL[m[2]]
	local rad = if m[2] == "L" then 7 else 5
	disc(m[3], m[4], rad, c[1], c[2], c[3])
	local ci, cj = toPx(m[3], m[4])
	text(tostring(m[1]), ci + rad + 2, cj - 5, 2, 255, 255, 255)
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
local eyeY = R.height(PLAZA.x, PLAZA.z) + 5.2 -- plaza paving top 29.8 plus eye height
local function sight(name, x, z, extra)
	local ground = R.height(x, z)
	local topY = ground + extra
	local dx, dz = x - PLAZA.x, z - PLAZA.z
	local d = math.sqrt(dx * dx + dz * dz)
	local blocked
	for t = 20, d - 30, 8 do
		local f = t / d
		if R.height(PLAZA.x + dx * f, PLAZA.z + dz * f) > lerp(eyeY, topY, f) then
			blocked = t
			break
		end
	end
	local ang = math.deg(math.atan2(topY - eyeY, d))
	print(
		`{name}: dist {math.floor(d)} top y {math.floor(topY)} elev {math.floor(ang * 10) / 10} deg {if blocked
			then "BLOCKED at " .. math.floor(blocked)
			else "clear"}`
	)
end
sight("Crown", 360, -1800, TOPS.Crown)
sight("Sunspire", 1280, 880, 0)
sight("Temple", 150, 1650, TOPS.Temple)
sight("Lighthouse", -1800, 640, TOPS.Lighthouse)
