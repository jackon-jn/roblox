--!strict
-- Headless test runner: `lune run test`. Runs src/shared/**/*.spec.luau without Studio.
-- A spec returns a function that errors on failure (same contract as the Studio command bar).
-- Shims `script` / `require(script.Parent.X)` onto files, and Vector3/Color3/CFrame from @lune/roblox.
-- ponytail: shared modules are pure by architecture; other specs need services (Players, DataStore
-- mocks) and are listed as SKIP for a Studio run. Add a `game` shim when a server spec must run in CI.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox") :: any

-- Index the tree up front: fs calls yield, and yielding inside __index is not allowed.
local sources: { [string]: string } = {}
local dirs: { [string]: boolean } = {}
local specs: { string } = {}

local function walk(dir: string)
	dirs[dir] = true
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			walk(path)
		elseif string.match(name, "%.luau$") then
			sources[path] = fs.readFile(path)
			if string.match(name, "%.spec%.luau$") then
				table.insert(specs, path)
			end
		end
	end
end
walk("src")
table.sort(specs)

local PATHS: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
local cache: { [string]: any } = {}

local function dirname(path: string): string
	return string.match(path, "^(.*)/[^/]+$") or "."
end

local function node(path: string): any
	local n = setmetatable({}, {
		__index = function(_self, key: string)
			if key == "Parent" then
				return node(dirname(path))
			elseif key == "Name" then
				return (string.gsub(string.match(path, "[^/]+$") or path, "%.luau$", ""))
			end
			local dir = if dirs[path] then path else dirname(path)
			if sources[`{dir}/{key}.luau`] then
				return node(`{dir}/{key}.luau`)
			elseif dirs[`{dir}/{key}`] then
				return node(`{dir}/{key}`)
			end
			error(`{key} is not a valid member of {path}`, 2)
		end,
	})
	PATHS[n] = path
	return n
end

local load: (string) -> any

local function shimRequire(target: any): any
	local path = PATHS[target]
	if not path then
		error("require: only script-relative module paths are supported headless", 2)
	end
	return load(if dirs[path] then `{path}/init.luau` else path)
end

function load(file: string): any
	if cache[file] == nil then
		local env = {
			script = node(file),
			require = shimRequire,
			Vector3 = roblox.Vector3,
			Color3 = roblox.Color3,
			CFrame = roblox.CFrame,
		}
		cache[file] = luau.load(assert(sources[file], `no source: {file}`), { debugName = file, environment = env })()
	end
	return cache[file]
end

local ran, failed = 0, 0
for _, spec in specs do
	if not string.match(spec, "^src/shared/") then
		print(`SKIP  {spec} (needs Studio services; run it in a Studio playtest)`)
		continue
	end
	ran += 1
	local ok, err = pcall(function()
		local run = load(spec)
		if type(run) == "function" then
			run()
		end
	end)
	print(`{if ok then "PASS" else "FAIL"}  {spec}{if ok then "" else `\n      {err}`}`)
	failed += if ok then 0 else 1
end
assert(ran > 0 or #specs == 0, "no src/shared/**/*.spec.luau ran - the runner is broken, not green")
print(`{ran - failed}/{ran} headless specs passed`)
process.exit(if failed > 0 then 1 else 0)
