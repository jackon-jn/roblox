--!strict
-- World director: the server picks living-world events (Raid, Growing camp, Storm, Breach) on a timer. Server only,
-- the same for every player. Spawns through Enemies.spawn, counts hits through Enemies.onKilled, pays through
-- Progression.grant. Clients read workspace attributes DirectorEvent and DirectorEndsAt. The Weather system owns Weather. No remotes.
-- See docs/MVP-SPEC.md, "World director".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local WorldEvents = require(game:GetService("ReplicatedStorage").Shared.WorldEvents)
local Enemies = require(script.Parent.Enemies)
local Progression = require(script.Parent.Progression)

type Def = WorldEvents.Def
type Run = {
	def: Def,
	id: number,
	site: BasePart,
	endsAt: number,
	nextGrow: number,
	alive: { [Model]: CFrame }, -- living event enemies and where each spawned
	contribution: { [Player]: number },
}

local WorldDirector = {}

local TICK = 1
local PICK_EVERY = 10 -- seconds between picker checks
local SAFE_ZONE_RADIUS = 240 -- used when a SafeZone part has no Radius attribute (Mortalis: 240)

local runs: { Run } = {}
local nextRunId = 0
local state: WorldEvents.PickState = {
	bootAt = os.clock(),
	nextStart = os.clock() + WorldEvents.WARMUP,
	lastId = nil,
	cooldownUntil = {},
	bigBusy = false,
	smallBusy = false,
}
local isDev = WorldEvents.DEV_PLACE_IDS[game.PlaceId] == true

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function inSafeZone(position: Vector3): boolean
	for _, zone in CollectionService:GetTagged("SafeZone") do
		if zone:IsA("BasePart") then
			local radius = zone:GetAttribute("Radius")
			if
				flatDistance(zone.Position, position) <= (if type(radius) == "number" then radius else SAFE_ZONE_RADIUS)
			then
				return true
			end
		end
	end
	return false
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function playersWithin(position: Vector3, radius: number): { Player }
	local found = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and (root.Position - position).Magnitude <= radius then
			table.insert(found, player)
		end
	end
	return found
end

-- Quiet while Gate Surge (#91) is warning or active; it reads nothing else of ours.
function WorldDirector.isBusy(): boolean
	return #runs > 0
end

local function surgeOn(): boolean
	local gate = CollectionService:GetTagged("WorldGate")[1]
	local surge = if gate then gate:GetAttribute("SurgeState") else nil
	return surge == "warning" or surge == "active"
end

local function publish()
	state.bigBusy, state.smallBusy = false, false
	local shown: Run? = nil
	for _, run in runs do
		if run.def.size == "big" then
			state.bigBusy = true
			shown = run
		else
			state.smallBusy = true
			shown = shown or run
		end
	end
	workspace:SetAttribute("DirectorEvent", if shown then shown.def.id else "")
	workspace:SetAttribute("DirectorEndsAt", if shown then shown.endsAt else 0)
end

local function spawnOne(run: Run, index: number, total: number): Model?
	local spread = math.min(
		(if type(run.site:GetAttribute("Radius")) == "number" then run.site:GetAttribute("Radius") :: number else 30)
			* 0.4,
		20
	)
	local angle = index / math.max(total, 1) * math.pi * 2
	local at = run.site.CFrame + Vector3.new(math.cos(angle) * spread, 0, math.sin(angle) * spread)
	-- EventId: co-op scaling (#112) skips these, because event counts already scale with players.
	local model = Enemies.spawn(
		run.def.kind,
		at,
		{ respawn = false, level = run.def.level, attributes = { EventId = run.def.id, EventRun = run.id } }
	)
	if model == nil then
		return nil
	end
	run.alive[model] = at
	return model
end

local function finish(run: Run, won: boolean)
	local index = table.find(runs, run)
	if index == nil then
		return
	end
	table.remove(runs, index)
	for model in run.alive do
		model:Destroy()
	end
	run.alive = {}
	if won then
		for player, share in WorldEvents.split(run.contribution) do
			if player.Parent == Players then
				Progression.grant(
					player,
					math.floor(run.def.reward.xp * share),
					math.floor(run.def.reward.gold * share),
					`WorldEvent:{run.def.id}`
				)
			end
		end
	end
	publish()
end

local function start(def: Def, now: number): boolean
	local sites: { { part: BasePart, near: number } } = {}
	for _, part in CollectionService:GetTagged(def.tag) do
		if part:IsA("BasePart") and not inSafeZone(part.Position) then
			local near = #playersWithin(part.Position, WorldEvents.NEAR)
			if near > 0 then
				table.insert(sites, { part = part, near = near })
			end
		end
	end
	if #sites == 0 then
		return false
	end
	local site = sites[math.random(#sites)]
	-- A weather event only runs in its weather and ends with it.
	local duration = def.duration
	if def.needsWeather then
		local weather, phase = workspace:GetAttribute("Weather"), workspace:GetAttribute("WeatherPhase")
		local endsAt = workspace:GetAttribute("WeatherEndsAt")
		local left = if type(endsAt) == "number" then endsAt - workspace:GetServerTimeNow() else 0
		if not WorldEvents.allowed(def, tostring(weather), tostring(phase), left) then
			return false
		end
		duration = math.min(duration, left)
	end
	nextRunId += 1
	local run: Run = {
		def = def,
		id = nextRunId,
		site = site.part,
		endsAt = workspace:GetServerTimeNow() + duration,
		nextGrow = now + (def.growEvery or math.huge),
		alive = {},
		contribution = {},
	}
	local total = WorldEvents.count(def, site.near)
	for index = 1, total do
		spawnOne(run, index, total)
	end
	if next(run.alive) == nil then
		return false -- nothing spawned (enemy cap): skip it and keep its cooldown unused
	end
	table.insert(runs, run)
	state.lastId = def.id
	state.cooldownUntil[def.id] = now + def.cooldown
	state.nextStart = now + WorldEvents.nextGap(math.random)
	publish()
	task.delay(duration, finish, run, false)
	return true
end

local function onKilled(_kind: string, model: Model, credit: { [Player]: number })
	local runId = model:GetAttribute("EventRun")
	for _, run in runs do
		if run.id == runId and run.alive[model] then
			run.alive[model] = nil
			for player, share in credit do
				local root = rootOf(player)
				if
					root
					and share > 0
					and (root.Position - run.site.Position).Magnitude
						<= run.def.radius + WorldEvents.CONTRIBUTION_SLACK
				then
					run.contribution[player] = (run.contribution[player] or 0) + share
				end
			end
			if next(run.alive) == nil then
				finish(run, true)
			end
			return
		end
	end
end

local function trigger(now: number)
	local id = workspace:GetAttribute("DirectorTrigger")
	if id == nil then
		return
	end
	workspace:SetAttribute("DirectorTrigger", nil) -- the server clears it
	local def = if type(id) == "string" then WorldEvents.defs[id] else nil
	if def and isDev then
		start(def, now)
	end
end

local warned: { [string]: boolean } = {} -- event ids already reported as having no site parts

local function step(now: number, pick: boolean)
	if #Players:GetPlayers() == 0 then
		for _, run in table.clone(runs) do
			finish(run, false) -- empty server: nothing is paid
		end
		return
	end
	for _, run in table.clone(runs) do
		if now >= run.nextGrow and run.def.growEvery then
			run.nextGrow = now + run.def.growEvery
			local alive = 0
			for _ in run.alive do
				alive += 1
			end
			if alive < WorldEvents.MAX_PER_EVENT then -- a camp left alone grows, up to the hard limit
				spawnOne(run, math.random(8), 8)
			end
		end
		for model, home in run.alive do
			if inSafeZone(model:GetPivot().Position) then
				model:PivotTo(home) -- no leash in Enemies yet
			end
		end
	end
	if isDev then
		trigger(now)
	end
	if pick and not surgeOn() then
		local available: { [string]: boolean } = {}
		for id, def in WorldEvents.defs do
			available[id] = #CollectionService:GetTagged(def.tag) > 0
			if not available[id] and not warned[id] then
				warned[id] = true
				warn(`[WorldDirector] no {def.tag} parts: {id} disabled`)
			end
		end
		local id = WorldEvents.pick(now, state, available, math.random)
		if id then
			start(WorldEvents.defs[id], now)
		end
	end
end

function WorldDirector.start()
	workspace:SetAttribute("DirectorEvent", "")
	workspace:SetAttribute("DirectorEndsAt", 0)
	Enemies.onKilled(onKilled)
	task.spawn(function()
		local ticks = 0
		while true do
			task.wait(TICK)
			ticks += 1
			-- Dev places only: DirectorGap (seconds) shortens warmup and gap so a test need not wait minutes.
			local gap = workspace:GetAttribute("DirectorGap")
			if isDev and type(gap) == "number" then
				state.bootAt = -math.huge
				state.nextStart = math.min(state.nextStart, os.clock() + gap)
			end
			local ok, err = (pcall :: any)(step, os.clock(), ticks % PICK_EVERY == 0)
			if not ok then
				warn(`[WorldDirector] step failed: {err}`)
			end
		end
	end)
end

return WorldDirector
