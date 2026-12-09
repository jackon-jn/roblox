--!strict
--[[
	Choreography: the timed paths of a one-press cinematic move (docs/SHOWPIECES.md). The server picks the
	geometry (where the caster, the target and the conjured props stand) and sends it once; every side rebuilds
	the same paths from it with the functions here, so the caster's client moves its own body, the server (or a
	player victim's client) moves the victim, and every client places the props and the camera, all on one clock
	(server time `t0`).

	A path is a list of keys { t = seconds, p = position, look = facing (flat or not) }. Positions between keys
	follow a Catmull-Rom curve (smooth, passes through every key); facings turn smoothly.
]]

local Choreo = {}

export type Key = { t: number, p: Vector3, look: Vector3?, up: Vector3? }
export type Path = { Key }

local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
end

-- Where the path stands at time `t` (clamped to its ends), and its facing.
function Choreo.sample(path: Path, t: number): CFrame
	local count = #path
	if count == 0 then
		return CFrame.identity
	end
	if t <= path[1].t or count == 1 then
		local key = path[1]
		return CFrame.lookAlong(key.p, key.look or Vector3.zAxis, key.up or Vector3.yAxis)
	end
	if t >= path[count].t then
		local key = path[count]
		return CFrame.lookAlong(key.p, key.look or Vector3.zAxis, key.up or Vector3.yAxis)
	end
	local index = 1
	for i = 1, count - 1 do
		if t < path[i + 1].t then
			index = i
			break
		end
	end
	local a, b = path[index], path[index + 1]
	local before = path[math.max(index - 1, 1)]
	local after = path[math.min(index + 2, count)]
	local span = b.t - a.t
	local u = if span > 0 then (t - a.t) / span else 1
	local position = catmull(before.p, a.p, b.p, after.p, u)
	local lookA, lookB = a.look or Vector3.zAxis, b.look or a.look or Vector3.zAxis
	local look = lookA:Lerp(lookB, u * u * (3 - 2 * u))
	if look.Magnitude < 1e-3 then
		look = lookB
	end
	local up = (a.up or Vector3.yAxis):Lerp(b.up or Vector3.yAxis, u)
	return CFrame.lookAlong(position, look.Unit, if up.Magnitude > 1e-3 then up.Unit else Vector3.yAxis)
end

local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis

--[[
	Wire Reaper (Metal). Geometry from the server:
	  caster: where the caster stood (root position), target: the target's root, forward: flat unit from caster to
	  target, ground: the ground height, wallFar: the second wall's middle (the drag ends against it).
	Beats (seconds): 0-0.28 an iron wall erupts behind the caster; 0.28 the caster plants their feet on it;
	0.42 kicks off; 0.5 the cable snaps onto the target; 0.58-0.78 a spinning slash pass round the target;
	0.82 the hook; 0.86-1.86 the drag through a spark trench; 1.58 the second wall erupts; 1.86 the target is
	smashed into it; 1.9-2.5 the end pose.
]]
export type Geometry = {
	caster: Vector3,
	target: Vector3,
	forward: Vector3,
	ground: number,
	wallFar: Vector3,
}

Choreo.REAPER = {
	wallUp = 0.0, -- the first wall starts rising
	plant = 0.28,
	kick = 0.42,
	cable = 0.5,
	spinFrom = 0.58,
	spinTo = 0.78,
	hook = 0.82,
	dragFrom = 0.86,
	farWall = 1.98, -- the drag is 32 studs: 1.4 s at about 25 studs/s
	slam = 2.26,
	ends = 2.9,
	standY = 3, -- root height above the ground
	wallBack = 3.2, -- studs behind the caster the first wall stands
}

function Choreo.reaperWalls(geo: Geometry): (CFrame, CFrame)
	local R = Choreo.REAPER
	local forward = geo.forward
	local back = Vector3.new(geo.caster.X, geo.ground, geo.caster.Z) - forward * R.wallBack
	local near = CFrame.lookAlong(back, forward)
	local far = CFrame.lookAlong(Vector3.new(geo.wallFar.X, geo.ground, geo.wallFar.Z), -forward)
	return near, far
end

function Choreo.reaperCaster(geo: Geometry): Path
	local R = Choreo.REAPER
	local f = geo.forward
	local right = f:Cross(UP)
	local stand = Vector3.new(0, geo.ground + R.standY, 0)
	local function at(flat: Vector3, lift: number?): Vector3
		return Vector3.new(flat.X, stand.Y + (lift or 0), flat.Z)
	end
	local start = geo.caster * FLAT
	local target = geo.target * FLAT
	local wall = start - f * R.wallBack
	local farFlat = geo.wallFar * FLAT
	local path: Path = {
		{ t = 0, p = at(start), look = f },
		{ t = 0.14, p = at(start - f * 0.6, -0.8), look = f }, -- crouch
		{ t = R.plant, p = at(wall + f * 1.1, 3.2), look = f }, -- feet planted on the wall, high
		{ t = R.kick, p = at(wall + f * 1.3, 3.0), look = f },
		{ t = R.spinFrom, p = at(target - f * 3.2, 1.2), look = f }, -- the kick-off flight
	}
	-- the spinning slash pass: one full turn round the target
	local steps = 6
	for i = 1, steps do
		local angle = math.pi + (i / steps) * 2 * math.pi
		local around = (f * math.cos(angle) + right * math.sin(angle)) * 3.2
		table.insert(path, {
			t = R.spinFrom + (R.spinTo - R.spinFrom) * i / steps,
			p = at(target + around, 1.0 - 0.15 * i),
			look = (-around).Unit,
		})
	end
	-- the hook, then the drag: the caster runs ahead, the target dragged behind
	local dragLength = math.max((farFlat - target).Magnitude - 2.5, 4)
	table.insert(path, { t = R.hook, p = at(target + f * 1.5), look = f })
	table.insert(path, { t = R.dragFrom + 0.3, p = at(target + f * (1.5 + dragLength * 0.3)), look = f })
	table.insert(path, { t = R.slam - 0.05, p = at(target + f * (1.5 + dragLength - 0.6)), look = f })
	-- the throw into the wall: the caster plants and swings the body past them into it
	table.insert(path, { t = R.slam + 0.12, p = at(target + f * (dragLength - 0.8)), look = -f })
	table.insert(path, { t = R.ends, p = at(target + f * (dragLength - 1.4)), look = -f })
	return path
end

-- The target: still until the hook, then dragged face-down behind the caster, then smashed into the far wall.
function Choreo.reaperVictim(geo: Geometry): Path
	local R = Choreo.REAPER
	local f = geo.forward
	local target = geo.target * FLAT
	local farFlat = geo.wallFar * FLAT
	local y = geo.ground + R.standY
	local low = geo.ground + 1 -- dragged along the ground
	local dragLength = math.max((farFlat - target).Magnitude - 2.5, 4)
	local down = -f -- face-down: the body's up points back along the drag
	return {
		{ t = 0, p = Vector3.new(target.X, y, target.Z), look = -f },
		{ t = R.spinTo, p = Vector3.new(target.X, y + 0.6, target.Z), look = -f }, -- lifted a little by the slashes
		{ t = R.hook + 0.06, p = Vector3.new(target.X, low + 0.5, target.Z) - f * 0.2, look = -UP, up = down },
		{
			t = R.dragFrom + 0.3,
			p = Vector3.new(target.X, low, target.Z) + f * (dragLength * 0.3 - 1.2),
			look = -UP,
			up = down,
		},
		{
			t = R.slam - 0.05,
			p = Vector3.new(target.X, low, target.Z) + f * (dragLength - 1.6),
			look = -UP,
			up = down,
		},
		-- swung up and into the far wall
		{ t = R.slam + 0.08, p = Vector3.new(farFlat.X, y + 1.5, farFlat.Z) - f * 1.3, look = -f },
		{ t = R.ends, p = Vector3.new(farFlat.X, y, farFlat.Z) - f * 2.2, look = -f },
	}
end

return Choreo
