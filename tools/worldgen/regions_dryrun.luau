--!nonstrict
-- Headless dry run of mortalis_regions: counts voxels per chunk without Studio.
-- Run: lune run regions_dryrun [first] [last] [shell]   (from tools/worldgen)
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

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

local list = R.chunks()
local first, last = tonumber(process.args[1]) or 1, tonumber(process.args[2]) or #list
R.SHELL = tonumber(process.args[3]) or R.SHELL -- skin thickness under the surface, studs
local total, t0 = 0, os.clock()
for k = first, math.min(last, #list) do
	local n = R.buildChunk(list[k], true)
	total += n
	print(`chunk {list[k]} ({k}/{#list}): {n} voxels`)
end
print(`chunks {first}..{last} of {#list}: {total} voxels in {os.clock() - t0}s`)
