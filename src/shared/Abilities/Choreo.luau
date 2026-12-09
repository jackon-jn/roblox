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
	Beats (seconds), from research (references/drag-throw-research-2026-12-09.md):
	  0-0.28 an iron wall erupts behind the caster; 0.28 feet planted on it; 0.42 the kick-off; 0.5 the cable
	  snaps onto the target; 0.58-0.78 a spinning slash pass; 0.82 the hook (hitstop); 0.92 the yank: the target
	  is jerked onto its back; 1.12-1.80 the drag: the caster sprints, the target trails TRAIL studs behind on the
	  ground, bouncing; 1.70 the second wall erupts; 1.80-2.18 the brake and a hammer swing (the body goes round
	  the caster); 2.18 the release; 2.30 the body is buried in the wall (hitstop, held); 2.62 the wall breaks
	  and the body slides down; 2.9 the end.
]]
export type Geometry = {
	caster: Vector3,
	target: Vector3,
	forward: Vector3,
	ground: number,
	wallFar: Vector3,
}

-- The whole move plays at PACE x its first timing (user, 2026-12-09: slower, so everyone can follow each beat),
-- and the wall-kick gets LOAD seconds more: the legs coil against the wall like a rubber band (a close-up), then
-- fire the caster at the target. `beat(t)` maps a time on the first timing to the move's clock.
local PACE = 1.3
local LOAD = 0.45
local LOAD_FROM = 0.3 -- first-timing seconds: everything after the feet plant waits for the load
local function beat(base: number): number
	return base * PACE + (if base > LOAD_FROM then LOAD else 0)
end
Choreo.reaperTime = beat
Choreo.REAPER = {
	pace = PACE,
	load = LOAD,
	wallUp = 0.0, -- the first wall starts rising
	plant = beat(0.28),
	kick = beat(0.42),
	cable = beat(0.5), -- the dive reaches the target
	spinFrom = beat(0.58),
	spinTo = beat(0.78),
	hook = beat(0.82), -- the grab: a hand on the collar
	dragFrom = beat(0.92), -- the yank onto its back
	brake = beat(1.80), -- the drag ends, the hammer swing begins
	farWall = beat(1.70),
	release = beat(2.18),
	slam = beat(2.30), -- the body hits the wall
	shatter = beat(2.62),
	ends = beat(2.9),
	standY = 3, -- root height above the ground
	wallBack = 3.2, -- studs behind the caster the first wall stands
	trail = 3.0, -- studs the dragged body's root trails behind the caster's (its head in the caster's right hand)
	side = -0.6, -- off to the caster's right, the hand side (negative = right)
	gap = 2.5, -- the dragged body never comes closer than this
	swing = 3.6, -- held at arm's length through the hammer swing
}

function Choreo.reaperWalls(geo: Geometry): (CFrame, CFrame)
	local R = Choreo.REAPER
	local forward = geo.forward
	local back = Vector3.new(geo.caster.X, geo.ground, geo.caster.Z) - forward * R.wallBack
	local near = CFrame.lookAlong(back, forward)
	local far = CFrame.lookAlong(Vector3.new(geo.wallFar.X, geo.ground, geo.wallFar.Z), -forward)
	return near, far
end

-- Distances along the drag line (studs past the target, flat) and the swing, shared by both paths.
type Plan = { f: Vector3, right: Vector3, target: Vector3, wall: Vector3, brake: number, run: { { number } } }
local function plan(geo: Geometry): Plan
	local f = geo.forward
	local target = geo.target * FLAT
	local wall = geo.wallFar * FLAT
	local total = math.max((wall - target):Dot(f), 6)
	-- the caster brakes this far short of the wall, so the throw flies the rest of the way
	local brake = math.max(total - math.clamp(total * 0.38, 5, 12), 3)
	return {
		f = f,
		right = f:Cross(UP),
		target = target,
		wall = wall,
		brake = brake,
		-- the caster's distance past the target over time: eases in (the yank), then a flat-out sprint
		run = {
			{ beat(0.92), 2.2 },
			{ beat(1.12), 2.2 + (brake - 2.2) * 0.18 },
			{ beat(1.46), 2.2 + (brake - 2.2) * 0.6 },
			{ beat(1.80), brake },
		},
	}
end

local function runAt(pl: Plan, t: number): number
	local run = pl.run
	if t <= run[1][1] then
		return run[1][2]
	end
	for i = 1, #run - 1 do
		local a, b = run[i], run[i + 1]
		if t <= b[1] then
			return a[2] + (b[2] - a[2]) * (t - a[1]) / (b[1] - a[1])
		end
	end
	return run[#run][2]
end

-- The dragged body's offset from the caster at time `t`, flat: R.trail behind and R.side off to the hand side.
local function trailAt(pl: Plan, t: number): (number, Vector3)
	local R = Choreo.REAPER
	local along = math.max(math.min(runAt(pl, t) - R.trail, runAt(pl, t) - R.gap), 0)
	local into = math.clamp((t - R.dragFrom) / (0.4 * PACE), 0, 1) -- it swings out to the hand side
	return along, -pl.right * R.side * into
end

-- The hammer swing: the body's angle round the caster (radians, measured from forward toward right) and radius.
local SWING_END = math.rad(-20)
local function swingAt(pl: Plan, u: number): (number, number)
	local R = Choreo.REAPER
	local along, sideways = trailAt(pl, R.brake)
	local offset = pl.target + pl.f * along + sideways - (pl.target + pl.f * pl.brake)
	local start = math.atan2(offset:Dot(pl.right), offset:Dot(pl.f))
	local sweep = (start - SWING_END) % (2 * math.pi) -- round through the right side and the front
	local progress = u ^ 1.6 -- it speeds up
	local radius = offset.Magnitude + (R.swing - offset.Magnitude) * progress
	return start - sweep * progress, radius
end

-- A body dragged by the collar lies on its back, head toward the caster, tilted up about 30 degrees.
local function heldUp(f: Vector3): Vector3
	return (f + UP * 0.6).Unit
end
local function heldLook(f: Vector3): Vector3
	return (UP - f * 0.6).Unit
end

local function around(pl: Plan, angle: number): Vector3
	return pl.f * math.cos(angle) + pl.right * math.sin(angle)
end

function Choreo.reaperCaster(geo: Geometry): Path
	local R = Choreo.REAPER
	local pl = plan(geo)
	local f, right = pl.f, pl.right
	local stand = Vector3.new(0, geo.ground + R.standY, 0)
	local function at(flat: Vector3, lift: number?): Vector3
		return Vector3.new(flat.X, stand.Y + (lift or 0), flat.Z)
	end
	local start = geo.caster * FLAT
	local target = pl.target
	local wall = start - f * R.wallBack
	local path: Path = {
		{ t = 0, p = at(start), look = f },
		{ t = 0.14 * PACE, p = at(start - f * 0.6, -0.8), look = f }, -- crouch
		-- perched sideways on the wall: feet flat on it, body square to it (its "up" points away from the wall,
		-- facing down it; look and up turn between keys without ever lining up)
		-- (the root stands a leg's length off the wall's face, so the feet land flat on it, not inside it)
		{ t = R.plant, p = at(wall + f * 3.8, 3.2), look = -UP, up = f },
		{ t = R.kick - 0.06, p = at(wall + f * 3.6, 3.1), look = -UP, up = f }, -- the load: coiling into the wall
		{ t = R.kick, p = at(wall + f * 4.0, 3.0), look = f }, -- and fired off it
		{ t = R.spinFrom, p = at(target - f * 3.2, 1.2), look = f }, -- the kick-off flight
	}
	-- the spinning slash pass: one full turn round the target
	local steps = 6
	for i = 1, steps do
		local angle = math.pi + (i / steps) * 2 * math.pi
		local ring = (f * math.cos(angle) + right * math.sin(angle)) * 3.2
		table.insert(path, {
			t = R.spinFrom + (R.spinTo - R.spinFrom) * i / steps,
			p = at(target + ring, 1.0 - 0.15 * i),
			look = (-ring).Unit,
		})
	end
	-- the grab, then the sprint (eases in, then flat out), the body dragged behind by the collar
	table.insert(path, { t = R.hook, p = at(target + f * 1.5), look = f })
	for _, key in pl.run do
		table.insert(path, { t = key[1], p = at(target + f * key[2]), look = f })
	end
	-- the brake (a heel skid), then the hammer swing: the caster turns with the body going round
	local hub = target + f * pl.brake
	for i = 1, 3 do
		local u = i / 3
		local angle = swingAt(pl, u)
		table.insert(path, {
			t = R.brake + (R.release - R.brake) * u,
			p = at(hub, -0.3),
			look = if i < 3 then around(pl, angle) else f,
		})
	end
	-- the follow-through, held
	table.insert(path, { t = R.slam, p = at(hub + f * 0.4), look = f })
	table.insert(path, { t = R.ends, p = at(hub + f * 0.4), look = f })
	return path
end

-- The target: still through the slashes, jerked onto its back, dragged behind the caster bouncing on the ground,
-- swung round the caster, thrown into the far wall, buried in it, then sliding down onto its face.
function Choreo.reaperVictim(geo: Geometry): Path
	local R = Choreo.REAPER
	local pl = plan(geo)
	local f = pl.f
	local target = pl.target
	local y = geo.ground + R.standY
	local low = geo.ground + 0.9 -- lying on the ground
	local held = geo.ground + 1.6 -- dragged: the shoulders lifted by the hand at the collar
	local function flat(p: Vector3, height: number): Vector3
		return Vector3.new(p.X, height, p.Z)
	end
	local path: Path = {
		{ t = 0, p = flat(target, y), look = -f },
		{ t = R.spinTo, p = flat(target, y + 0.6), look = -f }, -- lifted a little by the slashes
		{ t = R.hook, p = flat(target, y + 0.3), look = -f },
		-- yanked off its feet onto its back, head toward the caster
		{ t = R.dragFrom + 0.08 * PACE, p = flat(target + f * 0.4, low + 0.4), look = heldLook(f), up = heldUp(f) },
	}
	-- dragged by the collar: its head up in the caster's hand, its back and legs sliding on the ground, two bounces
	local drag = { beat(1.12), beat(1.29), beat(1.46), beat(1.63), R.brake }
	for index, t in drag do
		local along, sideways = trailAt(pl, t)
		local hop = if index == 2 or index == 4 then 0.5 else 0
		table.insert(
			path,
			{ t = t, p = flat(target + f * along + sideways, held + hop), look = heldLook(f), up = heldUp(f) }
		)
	end
	-- the hammer swing: lifted off the ground, flung round the caster, limbs streaming outward
	local hub = target + f * pl.brake
	for i = 1, 4 do
		local u = i / 4
		local angle, radius = swingAt(pl, u)
		local outward = around(pl, angle)
		table.insert(path, {
			t = R.brake + (R.release - R.brake) * u,
			p = flat(hub + outward * radius, low + (y + 1 - low) * math.min(u * 2, 1)),
			look = UP,
			up = -outward, -- head toward the caster holding the cable, feet streaming out
		})
	end
	-- the throw: flat into the wall, head over heels
	local face = pl.wall - f * 1.0 -- buried in the wall's front face
	local from = path[#path].p
	table.insert(path, {
		t = (R.release + R.slam) / 2,
		p = from:Lerp(flat(face, y + 1.2), 0.5) + UP * 0.8,
		look = UP,
		up = pl.right, -- rolling over in the air (facings must never flip straight through each other)
	})
	-- buried: back to the wall, limbs spread, held through the hitstop
	table.insert(path, { t = R.slam, p = flat(face, y + 1.2), look = -f })
	table.insert(path, { t = R.shatter, p = flat(face, y + 1.1), look = -f })
	-- the wall gives: it slides down, knees buckle, and it falls onto its face
	table.insert(path, { t = R.shatter + 0.12 * PACE, p = flat(face - f * 0.5, y - 0.4), look = -f })
	table.insert(path, { t = R.ends, p = flat(face - f * 2.4, low), look = -UP, up = -f })
	return path
end

return Choreo
