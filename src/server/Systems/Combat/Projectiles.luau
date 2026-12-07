--!strict
-- Server-simulated projectiles: one Heartbeat loop moves every bolt with a stepped Spherecast. Clients draw the
-- bolt from a single spawn message and remove it on the end message; positions are never streamed.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Core = require(script.Parent.Core)

export type Bolt = {
	id: number,
	position: Vector3,
	velocity: Vector3,
	radius: number,
	remaining: number,
	pierce: number,
	hit: { [Model]: boolean },
	onHit: (target: Model, position: Vector3, index: number) -> (),
	onEnd: ((position: Vector3) -> ())?,
	hits: number,
}

local Projectiles = {}

local MAX_LIVE = 200
local live: { Bolt } = {}
local nextId = 0
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

local function refreshFilter()
	local exclude: { Instance } = { Core.entityFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
end

local function finish(bolt: Bolt, index: number, position: Vector3)
	Core.fx({ kind = "BoltEnd", id = bolt.id, position = position })
	if bolt.onEnd then
		bolt.onEnd(position)
	end
	local last = #live
	live[index] = live[last]
	live[last] = nil
end

local function step(dt: number)
	for index = #live, 1, -1 do
		local bolt = live[index]
		if bolt.remaining <= 0 then
			finish(bolt, index, bolt.position)
			continue
		end
		local travel = math.min(bolt.velocity.Magnitude * dt, bolt.remaining)
		local direction = bolt.velocity.Unit * travel
		local result = workspace:Spherecast(bolt.position, bolt.radius, direction, params)
		if result == nil then
			bolt.position += direction
			bolt.remaining -= travel
			if bolt.remaining <= 0 then
				finish(bolt, index, bolt.position)
			end
			continue
		end
		local model = Core.modelFromPart(result.Instance)
		if model and Core.isEnemy(model) and not bolt.hit[model] then
			bolt.hit[model] = true
			bolt.hits += 1
			bolt.onHit(model, result.Position, bolt.hits)
			if bolt.hits <= bolt.pierce then
				bolt.remaining -= (result.Position - bolt.position).Magnitude + 0.5
				bolt.position = result.Position + direction.Unit * 0.5
				continue
			end
		elseif model and bolt.hit[model] then
			bolt.remaining -= (result.Position - bolt.position).Magnitude + 0.5
			bolt.position = result.Position + direction.Unit * 0.5
			continue
		end
		finish(bolt, index, result.Position)
	end
end

--[[
	Launches a bolt. onHit runs once per enemy hit; the bolt stops at the first hit past its pierce count or at
	world geometry.
]]
function Projectiles.fire(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	range: number,
	radius: number,
	pierce: number,
	color: Color3,
	style: { [string]: any }, -- domain / technique tags the client uses to pick the effect
	onHit: (target: Model, position: Vector3, index: number) -> (),
	onEnd: ((position: Vector3) -> ())?
)
	if #live >= MAX_LIVE or direction.Magnitude < 0.01 then
		return
	end
	nextId += 1
	local unit = direction.Unit
	table.insert(live, {
		id = nextId,
		position = origin,
		velocity = unit * speed,
		radius = radius,
		remaining = range,
		pierce = pierce,
		hit = {},
		onHit = onHit,
		onEnd = onEnd,
		hits = 0,
	})
	Core.fx({
		kind = "Bolt",
		id = nextId,
		origin = origin,
		direction = unit,
		speed = speed,
		range = range,
		size = radius * 1.6,
		color = color,
		domain = style.domain,
		technique = style.technique,
	})
end

function Projectiles.start()
	refreshFilter()
	local function watch(player: Player)
		player.CharacterAdded:Connect(refreshFilter)
		player.CharacterRemoving:Connect(function()
			task.defer(refreshFilter)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshFilter)
	end)
	RunService.Heartbeat:Connect(step)
end

return Projectiles
