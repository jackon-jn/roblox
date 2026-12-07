--!strict
-- Every RemoteEvent in the game goes through this module. Never create RemoteEvents by hand.
--
-- Names are "Feature.Action", e.g. "Pets.Equip", so it is clear which system owns each remote.
--
-- Server:
--   Net.on("Pets.Equip", {
--       check = function(player, petId) return type(petId) == "string" and #petId <= 40 end,
--       perSecond = 5,
--   }, function(player, petId) ... end)
--   Net.fire("Pets.Equipped", player, petId)
--   Net.fireAll("Match.Started", mapName)
--
-- Client:
--   Net.fireServer("Pets.Equip", petId)
--   Net.onClient("Pets.Equipped", function(petId) ... end)
--
-- Clients are hostile. `check` is required: it gets the raw arguments and must return true for the
-- call to reach the handler. It should check types, ranges and that the player owns what they name.
-- `perSecond` caps calls per player (default 10). Calls that fail either are dropped silently.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RateLimiter = require(script.Parent.RateLimiter)

local IS_SERVER = RunService:IsServer()
local FOLDER_NAME = "Remotes"
local NAME_PATTERN = "^%u%w*%.%u%w*$"
local DEFAULT_PER_SECOND = 10

local Net = {}

export type Options = {
	check: (player: Player, ...any) -> boolean,
	perSecond: number?,
}

local function folder(): Instance
	if IS_SERVER then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing then
			return existing
		end
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		created.Parent = ReplicatedStorage
		return created
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local function remote(name: string): RemoteEvent
	assert(string.match(name, NAME_PATTERN), `[Net] remote name "{name}" must look like "Feature.Action"`)
	local parent = folder()
	if IS_SERVER then
		local existing = parent:FindFirstChild(name)
		if existing then
			return existing :: RemoteEvent
		end
		local created = Instance.new("RemoteEvent")
		created.Name = name
		created.Parent = parent
		return created
	end
	return parent:WaitForChild(name) :: RemoteEvent
end

-- Server only. Listens for a client event. Only one listener per name, so ownership stays clear.
local listening: { [string]: boolean } = {}

function Net.on(name: string, options: Options, handler: (player: Player, ...any) -> ())
	assert(IS_SERVER, "[Net] Net.on is server only")
	assert(type(options) == "table" and type(options.check) == "function", `[Net] {name} needs a check function`)
	assert(not listening[name], `[Net] {name} already has a listener`)
	listening[name] = true

	local limiter = RateLimiter.new(options.perSecond or DEFAULT_PER_SECOND)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)

	remote(name).OnServerEvent:Connect(function(player, ...)
		if not limiter:allow(player, os.clock()) then
			return
		end
		local ok, valid = pcall(options.check, player, ...)
		if ok and valid == true then
			handler(player, ...)
		end
	end)
end

function Net.fire(name: string, player: Player, ...: any)
	assert(IS_SERVER, "[Net] Net.fire is server only")
	remote(name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	assert(IS_SERVER, "[Net] Net.fireAll is server only")
	remote(name):FireAllClients(...)
end

function Net.fireServer(name: string, ...: any)
	assert(not IS_SERVER, "[Net] Net.fireServer is client only")
	remote(name):FireServer(...)
end

function Net.onClient(name: string, handler: (...any) -> ()): RBXScriptConnection
	assert(not IS_SERVER, "[Net] Net.onClient is client only")
	return remote(name).OnClientEvent:Connect(handler)
end

-- Server only. Creates a remote up front so clients that wait for it do not hang.
function Net.declare(name: string)
	assert(IS_SERVER, "[Net] Net.declare is server only")
	remote(name)
end

return Net
