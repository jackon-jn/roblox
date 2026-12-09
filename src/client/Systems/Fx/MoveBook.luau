--!strict
--[[
	The moves bodies play (data for Moves). Poses are targets: hands from the shoulders in the chest's frame
	{right, up, back}, feet as offsets from where they stand {right, up, back}, hip sink, lean and twist in degrees.
	Forward is -back. Each move: anticipation (sink and coil), a snap into the strike at the release, a held strike
	pose (the "anime hold"), then a settle. Timings follow the technique's real windup.

	`byFrame` is the default for every technique of a frame; `byTechnique` overrides it for a technique with its
	own body language; `reactions` are played on the body that is hit.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Choreo = require(ReplicatedStorage.Shared.Abilities.Choreo)
local Moves = require(script.Parent.Moves)

type Pose = Moves.Pose
type Move = Moves.Move

local P: { [string]: Pose } = {}

-- shared stances ---------------------------------------------------------------------------------------------------
P.ready = {
	drop = 0.35,
	root = { 0, -20, 0 },
	waist = { -8, 12, 0 },
	rHand = { 0.2, -0.8, -1.2 },
	lHand = { -0.1, -0.4, -1.5 },
	lFoot = { -0.1, 0, -0.9 },
	rFoot = { 0.2, 0, 0.8 },
}

-- one-arm throw (bolts): coil with the hand cocked behind the head, then a lunging palm push
P.throwCoil = {
	drop = 0.6,
	root = { 0, -55, 0 },
	waist = { -5, -20, 0 },
	neck = { 0, 50, 0 },
	rHand = { 0.7, 0.8, 1.3 },
	rWrist = { 40, 0, 0 },
	lHand = { -1.6, 0.1, -1.3 },
	lFoot = { -0.2, 0, -1.3 },
	rFoot = { 0.3, 0, 1.1 },
}
P.throwStrike = {
	drop = 0.55,
	root = { -8, 30, 0 },
	shift = { 0, 0, -0.5 },
	waist = { -20, 25, 0 },
	neck = { 10, -40, 0 },
	rHand = { -0.7, 0.15, -2.1 },
	rWrist = { -65, 0, 0 },
	lHand = { -0.4, -0.7, 1.5 },
	lFoot = { -0.2, 0, -1.7 },
	rFoot = { 0.3, 0.25, 1.4 },
	rToe = -30,
}

-- horizontal swipe (strikes and sweeps): arm wound across the chest, then flung wide
P.swipeCoil = {
	drop = 0.55,
	root = { 0, 40, 0 },
	waist = { -15, 30, 0 },
	neck = { 0, -50, 0 },
	rHand = { -1.6, 0.3, -0.8 },
	rElbow = { 0, -1, 0.6 },
	lHand = { -0.3, -0.6, -1.2 },
	lFoot = { -0.2, 0, -1.2 },
	rFoot = { 0.3, 0, 1.0 },
}
P.swipeStrike = {
	drop = 0.6,
	root = { -5, -45, 0 },
	shift = { 0, 0, -0.4 },
	waist = { -18, -35, 0 },
	neck = { 0, 55, 0 },
	rHand = { 2.0, 0.4, -0.2 },
	rWrist = { 0, 0, -25 },
	lHand = { -1.0, -0.4, -1.0 },
	lFoot = { -0.2, 0, -1.6 },
	rFoot = { 0.4, 0.2, 1.3 },
	rToe = -25,
}

-- two-hand slam to the ground (bursts, ground lines)
P.slamRise = {
	drop = -0.15,
	root = { 12, 0, 0 },
	waist = { 15, 0, 0 },
	neck = { 25, 0, 0 },
	rHand = { 0.3, 2.1, 0.2 },
	lHand = { -0.3, 2.1, 0.2 },
	rToe = -20,
	lToe = -20,
}
P.slamStrike = {
	drop = 1.15,
	root = { -30, 0, 0 },
	shift = { 0, 0, -0.4 },
	waist = { -35, 0, 0 },
	neck = { 30, 0, 0 },
	rHand = { 0.3, -1.6, -1.1 },
	rWrist = { -70, 0, 0 },
	lHand = { -0.9, -0.6, 0.8 },
	lFoot = { -0.3, 0, -1.3 },
	rFoot = { 0.3, 0, 1.2 },
}

-- both arms thrust to the sky (eruptions)
P.gather = {
	drop = 0.8,
	root = { -15, 0, 0 },
	waist = { -20, 0, 0 },
	neck = { -15, 0, 0 },
	rHand = { -0.6, -1.0, -1.0 },
	lHand = { 0.6, -1.0, -1.0 },
	lFoot = { -0.5, 0, -0.4 },
	rFoot = { 0.5, 0, 0.4 },
}
P.skyThrust = {
	drop = 0.25,
	root = { 8, 0, 0 },
	waist = { 20, 0, 0 },
	neck = { 30, 0, 0 },
	rHand = { 0.5, 2.1, -0.3 },
	rWrist = { -20, 0, 0 },
	lHand = { -0.5, 2.1, -0.3 },
	lWrist = { -20, 0, 0 },
	lFoot = { -0.6, 0, -0.5 },
	rFoot = { 0.6, 0, 0.5 },
}

-- power-up (auras): fists at the hips, then a roar with the arms flung out
P.powerCrouch = {
	drop = 0.7,
	root = { -10, 0, 0 },
	waist = { -25, 0, 0 },
	neck = { -20, 0, 0 },
	rHand = { 0.3, -0.9, 0.5 },
	lHand = { -0.3, -0.9, 0.5 },
	lFoot = { -0.6, 0, -0.2 },
	rFoot = { 0.6, 0, 0.2 },
}
P.powerRoar = {
	drop = 0.45,
	root = { 5, 0, 0 },
	waist = { 22, 0, 0 },
	neck = { 30, 0, 0 },
	rHand = { 1.7, -0.6, 0.5 },
	lHand = { -1.7, -0.6, 0.5 },
	lFoot = { -0.7, 0, -0.2 },
	rFoot = { 0.7, 0, 0.2 },
}

-- dash: launch crouch, then a low forward lean with the arms swept back
P.dashCrouch = {
	drop = 0.7,
	root = { -25, 0, 0 },
	waist = { -15, 0, 0 },
	neck = { 25, 0, 0 },
	rHand = { 0.4, -1.4, 0.9 },
	lHand = { -0.4, -1.4, 0.9 },
	lFoot = { 0, 0, -0.6 },
	rFoot = { 0, 0, 0.7 },
}
P.dashLean = {
	drop = 0.5,
	root = { -40, 0, 0 },
	waist = { -10, 0, 0 },
	neck = { 40, 0, 0 },
	rHand = { 0.5, -0.6, 1.8 },
	lHand = { -0.5, -0.6, 1.8 },
	lFoot = { 0, 0.3, -1.0 },
	rFoot = { 0, 0.4, 1.4 },
	rToe = -40,
}

-- a finger snap (detonations): arm raised forward, hand up
P.snap = {
	drop = 0.3,
	root = { 0, 25, 0 },
	waist = { -5, 15, 0 },
	neck = { 0, -30, 0 },
	rHand = { -0.4, 0.6, -1.9 },
	rWrist = { 40, 0, 0 },
	lHand = { 0, -0.9, 0.6 },
	lFoot = { -0.2, 0, -0.8 },
	rFoot = { 0.2, 0, 0.8 },
}

-- guard: forearms crossed in front of the face
P.guard = {
	drop = 0.5,
	root = { -5, 0, 0 },
	waist = { -10, 0, 0 },
	neck = { -10, 0, 0 },
	rHand = { -0.9, 0.6, -1.0 },
	rElbow = { 1, -1, -0.3 },
	lHand = { 0.9, 0.6, -1.0 },
	lElbow = { -1, -1, -0.3 },
	lFoot = { -0.3, 0, -0.7 },
	rFoot = { 0.3, 0, 0.7 },
}

-- the basic string: jab, cross, rising elbow, spinning kick (the finisher)
P.jab = {
	drop = 0.45,
	root = { 0, 25, 0 },
	shift = { 0, 0, -0.3 },
	waist = { -10, 15, 0 },
	neck = { 0, -25, 0 },
	lHand = { 0.1, 0.45, -2.2 },
	rHand = { 0.3, 0.5, -0.8 },
	lFoot = { -0.1, 0, -1.3 },
	rFoot = { 0.2, 0, 0.9 },
}
P.cross = {
	drop = 0.5,
	root = { -5, -30, 0 },
	shift = { 0, 0, -0.5 },
	waist = { -15, -25, 0 },
	neck = { 0, 35, 0 },
	rHand = { -0.25, 0.4, -2.3 },
	lHand = { -0.3, 0.4, -0.7 },
	lFoot = { -0.1, 0, -1.5 },
	rFoot = { 0.3, 0.15, 1.1 },
	rToe = -25,
}
P.elbow = {
	drop = 0.25,
	root = { 10, 35, 0 },
	shift = { 0, 0, -0.3 },
	waist = { 15, 30, 0 },
	neck = { 10, -30, 0 },
	lHand = { 0.3, 1.5, -1.0 },
	lElbow = { 0, 0, -1 },
	rHand = { 0.4, -0.6, 0.6 },
	lFoot = { -0.1, 0, -1.0 },
	rFoot = { 0.2, 0.2, 1.0 },
}
P.kick = {
	drop = 0.2,
	root = { 15, -70, -10 },
	waist = { 10, -20, 0 },
	neck = { -10, 60, 0 },
	rFoot = { -0.4, 1.9, -1.4 },
	lFoot = { 0.1, 0, 0.2 },
	rHand = { 1.2, -0.3, 0.8 },
	lHand = { -0.9, 0.3, -0.9 },
	lToe = -15,
}

-- the chase: a flying reach up at the launched target, the carry (target held below), the dive
P.chaseReach = {
	drop = -0.2,
	root = { -45, 0, 0 },
	waist = { -10, 0, 0 },
	neck = { 40, 0, 0 },
	rHand = { 0.2, 0.9, -2.0 },
	lHand = { -0.5, -0.4, 1.4 },
	lFoot = { 0, 0.6, 0.9 },
	rFoot = { 0, 1.0, 1.3 },
}
P.carry = {
	drop = 0.2,
	root = { 25, 0, 0 },
	waist = { 15, 0, 0 },
	neck = { -20, 0, 0 },
	rHand = { 0.3, -0.6, -1.9 },
	lHand = { -0.3, -0.6, -1.9 },
	lFoot = { -0.3, 0.9, -0.6 },
	rFoot = { 0.3, 0.4, 0.5 },
}
P.dive = {
	drop = 0.6,
	root = { -70, 0, 0 },
	waist = { -25, 0, 0 },
	neck = { 50, 0, 0 },
	rHand = { 0.4, -2.0, -0.9 },
	lHand = { -0.4, -2.0, -0.9 },
	lFoot = { -0.4, 0.4, 0.9 },
	rFoot = { 0.4, 0.2, 1.1 },
}
P.landing = {
	drop = 1.3,
	root = { -20, 0, 0 },
	waist = { -30, 0, 0 },
	neck = { 25, 0, 0 },
	rHand = { 0.5, -1.9, -0.6 },
	lHand = { -1.6, -0.2, 0.3 },
	lFoot = { -0.7, 0, -0.6 },
	rFoot = { 0.6, 0, 0.9 },
}

-- Sky Strike: hanging in the sky, arms spread, looking down at the ground it will dive on
P.skyHover = {
	drop = 0.1,
	root = { -12, 0, 0 },
	waist = { -10, 0, 0 },
	neck = { -40, 0, 0 },
	rHand = { 1.6, 0.5, 0.3 },
	lHand = { -1.6, 0.5, 0.3 },
	rWrist = { 0, 0, -20 },
	lWrist = { 0, 0, 20 },
	lFoot = { -0.2, 0.6, 0.4 },
	rFoot = { 0.3, 0.2, 0.6 },
}

-- both hands cupped in front: holding a growing fireball
P.cup = {
	drop = 0.5,
	root = { 0, -25, 0 },
	waist = { -8, -10, 0 },
	neck = { 0, 15, 0 },
	rHand = { -0.3, 0.1, -1.6 },
	lHand = { 0.6, 0.15, -1.5 },
	lFoot = { -0.2, 0, -1.2 },
	rFoot = { 0.3, 0, 1.0 },
}

-- Flame Sweep's spinning kick: the body turns a full circle with the leg out (three thirds of a turn)
local function turned(pose: { [string]: any }, yaw: number): { [string]: any }
	local copy = table.clone(pose)
	local root = pose.root or { 0, 0, 0 }
	copy.root = { root[1], yaw, root[3] }
	return copy
end
P.spinKick = {
	drop = 0.35,
	root = { 10, 0, -8 },
	waist = { 5, 0, 0 },
	neck = { -5, 0, 0 },
	rFoot = { 1.7, 1.3, -0.2 },
	lFoot = { 0, 0, 0 },
	rHand = { 1.2, 0.3, 0.6 },
	lHand = { -1.6, 0.4, 0.2 },
	lToe = -15,
}
P.spin1 = turned(P.spinKick, -120)
P.spin2 = turned(P.spinKick, -240)
P.spin3 = turned(P.spinKick, -355)

-- reactions ----------------------------------------------------------------------------------------------------------
P.flinch = {
	drop = 0.2,
	root = { 12, 0, 0 },
	waist = { 15, 0, 6 },
	neck = { 25, 0, 0 },
	rHand = { 0.5, -1.4, 0.7 },
	lHand = { -0.5, -1.4, 0.7 },
	lFoot = { 0, 0, 0.3 },
}
P.reel = {
	drop = 0.45,
	root = { -30, 0, 0 },
	shift = { 0, 0, 0.4 },
	waist = { -30, 0, 8 },
	neck = { -20, 0, 0 },
	rHand = { 0.9, -1.0, -0.6 },
	lHand = { -0.9, -1.2, -0.3 },
	lFoot = { -0.2, 0, 0.6 },
	rFoot = { 0.3, 0, 1.2 },
}
P.launched = {
	drop = -0.3,
	root = { 35, 0, 0 },
	waist = { 30, 0, 0 },
	neck = { 35, 0, 0 },
	rHand = { 1.4, 1.2, 0.8 },
	lHand = { -1.4, 1.4, 0.6 },
	lFoot = { -0.2, 0.9, 0.6 },
	rFoot = { 0.3, 0.3, -0.4 },
}

local function move(keys: { any }, legs: number?): Move
	return { keys = keys :: { Moves.Key }, legs = legs }
end

-- coil through the windup, snap at the release, hold, settle
local function strike(coil: Pose, hit: Pose, hold: number, legs: number?): Move
	return move({
		{ w = 0, pose = P.ready },
		{ w = 0.55, pose = coil, ease = "out" },
		{ w = 1, pose = coil, ease = "linear" }, -- tension held to the release
		{ s = 0.05, pose = hit, ease = "snap" },
		{ s = 0.05 + hold, pose = hit, ease = "linear" },
		{ s = 0.25 + hold, pose = P.ready, ease = "inOut" },
	}, legs)
end

local MoveBook = {}

MoveBook.poses = P

MoveBook.byFrame = {
	Bolt = strike(P.throwCoil, P.throwStrike, 0.18),
	Strike = strike(P.swipeCoil, P.swipeStrike, 0.15),
	Burst = strike(P.slamRise, P.slamStrike, 0.25),
	Field = strike(P.slamRise, P.slamStrike, 0.2),
	Dash = move({
		{ w = 0, pose = P.dashCrouch },
		{ w = 1, pose = P.dashCrouch, ease = "out" },
		{ s = 0.04, pose = P.dashLean, ease = "snap" },
		{ s = 0.32, pose = P.dashLean, ease = "linear" },
		{ s = 0.5, pose = P.ready, ease = "inOut" },
	}, 0.6),
	Guard = strike(P.ready, P.guard, 0.4),
	Aid = strike(P.gather, P.skyThrust, 0.3),
	Wall = strike(P.slamRise, P.slamStrike, 0.2),
	Summon = strike(P.gather, P.skyThrust, 0.3),
	Trap = strike(P.slamRise, P.slamStrike, 0.15),
}

MoveBook.byTechnique = {
	["Fire.InfernoPillar"] = move({
		{ w = 0, pose = P.ready },
		{ w = 0.35, pose = P.gather, ease = "out" },
		{ w = 1, pose = P.gather, ease = "linear" },
		{ s = 0.06, pose = P.skyThrust, ease = "snap" },
		{ s = 0.5, pose = P.skyThrust, ease = "linear" },
		{ s = 0.8, pose = P.ready, ease = "inOut" },
	}),
	["Fire.EmberMantle"] = move({
		{ w = 0, pose = P.ready },
		{ w = 0.5, pose = P.powerCrouch, ease = "out" },
		{ w = 1, pose = P.powerCrouch, ease = "linear" },
		{ s = 0.05, pose = P.powerRoar, ease = "snap" },
		{ s = 0.45, pose = P.powerRoar, ease = "linear" },
		{ s = 0.75, pose = P.ready, ease = "inOut" },
	}),
	-- the hold techniques keep their hold pose for the whole charge; the throw is MoveBook.release
	["Fire.CinderRain"] = strike(P.gather, P.skyThrust, 0.45), -- both hands to the sky: call the rain down
	["Fire.FlameSweep"] = strike(P.swipeCoil, P.swipeCoil, 0),
	-- showpieces: a crushing open palm at the hole, a low pounce, a roar that stops time
	["Gravity.EventHorizon"] = strike(P.throwCoil, P.throwStrike, 0.6),
	["Time.ZeroHour"] = move({
		{ w = 0, pose = P.ready },
		{ w = 0.6, pose = P.powerCrouch, ease = "out" },
		{ w = 1, pose = P.powerCrouch, ease = "linear" },
		{ s = 0.05, pose = P.powerRoar, ease = "snap" },
		{ s = 0.6, pose = P.powerRoar, ease = "linear" },
		{ s = 0.9, pose = P.ready, ease = "inOut" },
	}),
	["Fire.EmberBolt"] = move({
		{ w = 0, pose = P.ready },
		{ w = 0.04, pose = P.cup, ease = "out" },
		{ w = 1, pose = P.cup, ease = "linear" },
	}),
}

-- the release of a held charge: a one-arm throw (a fireball) or a two-handed hurl from overhead (a meteor)
MoveBook.release = {
	throw = move({
		{ w = 0, pose = P.throwCoil },
		{ s = 0.04, pose = P.throwStrike, ease = "snap" },
		{ s = 0.3, pose = P.throwStrike, ease = "linear" },
		{ s = 0.55, pose = P.ready, ease = "inOut" },
	}),
	hurl = move({
		{ w = 0, pose = P.slamRise },
		{ s = 0.05, pose = P.slamStrike, ease = "snap" },
		{ s = 0.35, pose = P.slamStrike, ease = "linear" },
		{ s = 0.65, pose = P.ready, ease = "inOut" },
	}),
}

-- Flame Sweep's spinning kick (played at the release, with the ring of fire)
MoveBook.spinKick = move({
	{ w = 0, pose = P.swipeCoil },
	{ s = 0.05, pose = P.spin1, ease = "linear" },
	{ s = 0.1, pose = P.spin2, ease = "linear" },
	{ s = 0.15, pose = P.spin3, ease = "linear" },
	{ s = 0.32, pose = P.spin3, ease = "linear" },
	{ s = 0.55, pose = P.ready, ease = "inOut" },
}, 0.8)

-- the recast of a Recast technique (Fuse Run's detonation): a quick snap
MoveBook.recast = move({
	{ w = 0, pose = P.ready },
	{ w = 1, pose = P.ready, ease = "out" },
	{ s = 0.04, pose = P.snap, ease = "snap" },
	{ s = 0.3, pose = P.snap, ease = "linear" },
	{ s = 0.5, pose = P.ready, ease = "inOut" },
}, 0.3)

MoveBook.reactions = {
	light = move({
		{ w = 0, pose = P.flinch },
		{ s = 0.12, pose = P.flinch, ease = "linear" },
		{ s = 0.3, pose = P.ready, ease = "inOut" },
	}, 0.5),
	heavy = move({
		{ w = 0, pose = P.reel },
		{ s = 0.3, pose = P.reel, ease = "linear" },
		{ s = 0.6, pose = P.ready, ease = "inOut" },
	}),
	launch = move({
		{ w = 0, pose = P.launched },
		{ s = 0.7, pose = P.launched, ease = "linear" },
		{ s = 1.0, pose = P.ready, ease = "inOut" },
	}),
}

-- the 4-hit basic string: each hit snaps from where the last one left the body
local function hit(pose: Pose, hold: number): Move
	return move({
		{ w = 0, pose = P.ready },
		{ s = 0.04, pose = pose, ease = "snap" },
		{ s = 0.04 + hold, pose = pose, ease = "linear" },
		{ s = 0.3 + hold, pose = P.ready, ease = "inOut" },
	}, 0.7)
end

MoveBook.string = { hit(P.jab, 0.08), hit(P.cross, 0.08), hit(P.elbow, 0.1), hit(P.kick, 0.22) }

-- the chase after a launch: fly up (the windup = the flight), grab, hoist the body overhead (0.3 s), throw it down,
-- then drop after it and land in a crouch (server timeline in Combat/init chase)
MoveBook.chase = move({
	{ w = 0, pose = P.dashCrouch },
	{ w = 0.25, pose = P.chaseReach, ease = "snap" },
	{ w = 1, pose = P.chaseReach, ease = "linear" },
	{ s = 0.04, pose = P.carry, ease = "snap" },
	{ s = 0.14, pose = P.slamRise, ease = "inOut" },
	{ s = 0.3, pose = P.slamRise, ease = "linear" },
	{ s = 0.34, pose = P.slamStrike, ease = "snap" },
	{ s = 0.48, pose = P.slamStrike, ease = "linear" },
	{ s = 0.55, pose = P.dive, ease = "snap" },
	{ s = 0.8, pose = P.dive, ease = "linear" },
	{ s = 0.84, pose = P.landing, ease = "snap" },
	{ s = 1.15, pose = P.landing, ease = "linear" },
	{ s = 1.45, pose = P.ready, ease = "inOut" },
})

-- Sky Strike: a crouch, the rocket straight up (the windup = the rise), then hanging in the sky looking down
MoveBook.skyLaunch = move({
	{ w = 0, pose = P.dashCrouch },
	{ w = 0.15, pose = P.skyThrust, ease = "snap" },
	{ w = 1, pose = P.skyThrust, ease = "linear" },
	{ s = 0.3, pose = P.skyHover, ease = "inOut" },
	{ s = 3.2, pose = P.skyHover, ease = "linear" },
	{ s = 3.5, pose = P.ready, ease = "inOut" },
})

-- a recast with its own body language (else MoveBook.recast): Sky Strike's dive-bomb into the slam
MoveBook.recastBy = {
	["Wind.SkyStrike"] = move({
		{ w = 0, pose = P.skyHover },
		{ w = 1, pose = P.chaseReach, ease = "out" },
		{ s = 0.05, pose = P.dive, ease = "snap" },
		{ s = 0.4, pose = P.dive, ease = "linear" },
		{ s = 0.45, pose = P.landing, ease = "snap" },
		{ s = 0.85, pose = P.landing, ease = "linear" },
		{ s = 1.15, pose = P.ready, ease = "inOut" },
	}),
}

-- Wire Reaper (Shared.Abilities.Choreo.REAPER beats): crouch, feet planted on the wall, kick-off dive with the
-- reaching arm out, the spinning slash pass, the collar grab, a low sprint dragging, the throw, the held end pose
P.wallPlant = { -- perched on the wall (the path turns the body square to it): a squat, feet flat on the wall
	drop = 0.9,
	root = { -15, 0, 0 },
	waist = { -15, 0, 0 },
	neck = { 20, 0, 0 },
	rHand = { 0.5, -1.1, -0.6 }, -- hands down by the knees, tucked in (never toward the close-up camera)
	lHand = { -0.5, -1.1, -0.6 },
	lFoot = { -0.5, 0, 0.1 },
	rFoot = { 0.5, 0, -0.1 },
}
P.wallLoad = { -- the spring compressed: a deep squat on the wall, knees to the chest, arms swept back, chin down
	drop = 1.7,
	root = { -35, 0, 0 },
	waist = { -25, 0, 0 },
	neck = { 30, 0, 0 },
	rHand = { 0.4, -1.3, -0.3 }, -- gripping the shins, tucked tight
	lHand = { -0.4, -1.3, -0.3 },
	lFoot = { -0.5, 0, 0.2 },
	rFoot = { 0.5, 0, 0 },
	lToe = 20,
	rToe = 20,
}
P.kickDive = {
	drop = 0.1,
	root = { -75, 0, 0 },
	waist = { -10, 0, 0 },
	neck = { 50, 0, 0 },
	rHand = { 0.2, 0.3, -2.3 },
	rWrist = { -60, 0, 0 },
	lHand = { -1.4, -0.3, 0.9 },
	lFoot = { -0.3, 0.5, 1.6 },
	rFoot = { 0.3, 0.1, 1.9 },
}
P.hookYank = {
	drop = 0.7,
	root = { 10, 50, 0 },
	waist = { 5, 25, 0 },
	neck = { 0, -40, 0 },
	rHand = { 0.6, 0.1, 1.6 },
	rElbow = { 1, 0, 1 },
	lHand = { -1.2, 0, -1.2 },
	lFoot = { -0.4, 0, -1.4 },
	rFoot = { 0.5, 0, 1.2 },
}
P.dragRun = {
	drop = 0.55,
	root = { -38, 0, 0 },
	waist = { -12, -15, 0 },
	neck = { 25, 15, 0 },
	rHand = { 0.5, -0.2, 1.8 },
	lHand = { -0.8, -0.2, -1.4 },
	lFoot = { -0.2, 0.2, -1.4 },
	rFoot = { 0.3, 0.6, 1.2 },
}
P.wireThrow = {
	drop = 0.8,
	root = { 5, -70, -8 },
	waist = { -10, -35, 0 },
	neck = { 0, 60, 0 },
	rHand = { 2.0, 0.6, -0.6 },
	rWrist = { 0, 0, -30 },
	lHand = { -1.2, -0.3, 0.8 },
	lFoot = { -0.6, 0, -1.3 },
	rFoot = { 0.6, 0, 1.3 },
}
P.reaperEnd = {
	drop = 1.0,
	root = { -8, -30, 0 },
	waist = { -10, -20, 0 },
	neck = { 5, 50, 0 },
	rHand = { 1.9, -0.2, -0.4 },
	lHand = { -0.6, -1.1, -0.6 },
	lFoot = { -0.7, 0, -1.0 },
	rFoot = { 0.8, 0, 1.4 },
}
local function spinAt(yaw: number): Pose
	local copy = table.clone(P.swipeStrike) :: any
	local root = P.swipeStrike.root or { 0, 0, 0 }
	copy.root = { root[1], yaw, root[3] }
	return copy
end
-- the drag and the hammer throw (research: references/drag-throw-research-2026-12-09.md)
P.dragLoad = { -- turned away from the body, the right hand gripping its collar low behind, leaning into the stride
	drop = 0.7,
	root = { -32, 25, 0 },
	waist = { -10, 20, 0 },
	neck = { 20, -25, 0 },
	rHand = { 0.6, -1.3, 1.1 },
	lHand = { -0.9, -0.3, -1.4 },
	lFoot = { -0.3, 0, -1.5 },
	rFoot = { 0.3, 0.4, 1.3 },
}
P.strideA = { -- flat-out sprint, the right hand dragging the body by the collar, the free arm pumping
	drop = 0.45,
	root = { -34, 8, 0 },
	waist = { -8, 10, 0 },
	neck = { 22, -8, 0 },
	rHand = { 0.6, -1.3, 1.1 },
	lHand = { -0.7, -0.2, -1.6 },
	lFoot = { -0.2, 0.6, -1.6 },
	rFoot = { 0.3, 0.9, 1.5 },
}
P.strideB = {
	drop = 0.45,
	root = { -34, -6, 0 },
	waist = { -8, -6, 0 },
	neck = { 22, 6, 0 },
	rHand = { 0.6, -1.3, 1.1 },
	lHand = { -0.8, -0.6, 1.2 },
	lFoot = { -0.2, 0.9, 1.5 },
	rFoot = { 0.3, 0.6, -1.6 },
}
P.skid = { -- the brake: hips back over a planted heel, chest still over the knees, both hands on the collar
	drop = 0.8,
	root = { 6, 40, 0 },
	waist = { -14, 25, 0 },
	neck = { -10, -30, 0 },
	rHand = { 0.6, 0.4, 1.6 },
	lHand = { 0.2, 0.3, 1.5 },
	lFoot = { -0.3, 0, -1.8 },
	lToe = 30,
	rFoot = { 0.4, 0, 1.2 },
}
P.hammerWind = { -- hips turned ahead of the shoulders, arms long, the body held at arm's length going round
	drop = 0.7,
	root = { 0, -80, -6 },
	waist = { -5, -40, 0 },
	neck = { 0, 50, 0 },
	rHand = { 1.8, 0.2, 0.4 },
	lHand = { 1.4, 0.1, 0.6 },
	lFoot = { -0.6, 0, -1.0 },
	rFoot = { 0.6, 0, 1.0 },
}
P.throwFollow = { -- the follow-through, held: the throwing arm across the body, the chest open
	drop = 0.6,
	root = { -15, 60, 5 },
	waist = { -15, 35, 0 },
	neck = { 5, -45, 0 },
	rHand = { -1.3, 0.2, -1.2 },
	lHand = { -1.0, -0.4, 1.2 },
	lFoot = { -0.4, 0, -1.4 },
	rFoot = { 0.5, 0.6, 1.5 },
	rToe = -30,
}
-- the victim (lying on its back, its "up" is toward the head, its "back" toward the ground)
P.yanked = { -- jerked off its feet: arms fly up over the head
	root = { -10, 0, 0 },
	waist = { -15, 0, 0 },
	neck = { -30, 0, 0 },
	rHand = { 0.4, 2.0, 0.4 },
	lHand = { -0.4, 2.0, 0.4 },
	lFoot = { -0.3, 0.6, -0.6 },
	rFoot = { 0.3, 0.4, -0.8 },
}
P.dragLimp = { -- dragged limp: arms trailing over the head, legs apart and loose
	waist = { -8, 0, 6 },
	neck = { -25, 10, 0 },
	rHand = { 0.6, 1.9, 0.5 },
	lHand = { -0.3, 2.0, 0.2 },
	lFoot = { -0.6, 0, 0.2 },
	rFoot = { 0.5, 0.2, 0 },
}
P.dragBounce = { -- a bounce: the limbs fly off the ground
	waist = { -15, 0, -6 },
	neck = { -35, -10, 0 },
	rHand = { 0.9, 1.6, -0.6 },
	lHand = { -0.8, 1.7, -0.5 },
	lFoot = { -0.7, 0.3, -0.8 },
	rFoot = { 0.6, 0.5, -0.6 },
}
P.streaming = { -- swung round by the collar: stretched out, feet streaming outward
	neck = { -20, 0, 0 },
	rHand = { 0.4, 2.1, 0.2 },
	lHand = { -0.4, 2.1, 0.2 },
	lFoot = { -0.5, -0.4, 0.2 },
	rFoot = { 0.5, -0.4, 0.2 },
}
P.wallStar = { -- buried in the wall: back flat to it, limbs splayed
	drop = -0.2,
	root = { 8, 0, 0 },
	waist = { 10, 0, 0 },
	neck = { 15, 0, 0 },
	rHand = { 1.5, 0.9, 0.3 },
	lHand = { -1.5, 0.9, 0.3 },
	lFoot = { -0.8, 0.1, 0.2 },
	rFoot = { 0.8, 0.1, 0.2 },
}
P.slump = { -- sliding down: knees buckle, head drops
	drop = 1.2,
	root = { 30, 0, 0 },
	waist = { 30, 0, 0 },
	neck = { 40, 0, 0 },
	rHand = { 0.6, -1.3, -0.4 },
	lHand = { -0.6, -1.3, -0.4 },
	lFoot = { -0.3, 0, 0.4 },
	rFoot = { 0.3, 0, 0.4 },
}
P.faceDown = { -- fallen on its face at the foot of the wall
	waist = { -5, 0, 0 },
	neck = { -30, 15, 0 },
	rHand = { 0.9, 0.6, -0.3 },
	lHand = { -0.9, 0.7, -0.3 },
	lFoot = { -0.5, 0, 0 },
	rFoot = { 0.4, 0, 0.1 },
}
-- Wire Reaper's keys are written at its first timing and mapped to its clock (Choreo.reaperTime: the pace and
-- the wall-kick load). Its hitstops (0.1 s on the grab, 0.17 s on the wall) pause a body's move clock while its
-- path runs on: keys after each are pulled earlier by the pause, so poses stay on the path's beats.
local function afterStops(keys: { any }): { any }
	for _, key in keys do
		local at = key.s :: number
		key.s = Choreo.reaperTime(at) - (if at > 0.9 then 0.1 else 0) - (if at > 2.31 then 0.17 else 0)
	end
	return keys
end
MoveBook.wireReaper = move(afterStops({
	{ s = 0, pose = P.ready },
	{ s = 0.12, pose = P.dashCrouch, ease = "out" },
	{ s = 0.28, pose = P.wallPlant, ease = "pop" },
	{ s = 0.4, pose = P.wallLoad, ease = "inOut" }, -- the rubber band: coiling deeper into the wall
	{ s = 0.425, pose = P.kickDive, ease = "whip" }, -- and fired off it
	{ s = 0.57, pose = P.kickDive, ease = "linear" },
	{ s = 0.62, pose = spinAt(-120), ease = "linear" },
	{ s = 0.69, pose = spinAt(-240), ease = "linear" },
	{ s = 0.76, pose = spinAt(-355), ease = "linear" },
	{ s = 0.84, pose = P.hookYank, ease = "whip" },
	{ s = 0.92, pose = P.hookYank, ease = "linear" },
	{ s = 1.02, pose = P.dragLoad, ease = "whip" },
	{ s = 1.14, pose = P.strideA, ease = "out" },
	{ s = 1.28, pose = P.strideB, ease = "inOut" },
	{ s = 1.42, pose = P.strideA, ease = "inOut" },
	{ s = 1.56, pose = P.strideB, ease = "inOut" },
	{ s = 1.7, pose = P.strideA, ease = "inOut" },
	{ s = 1.84, pose = P.skid, ease = "snap" },
	{ s = 1.98, pose = P.skid, ease = "linear" },
	{ s = 2.1, pose = P.hammerWind, ease = "out" },
	{ s = 2.18, pose = P.wireThrow, ease = "whip" },
	{ s = 2.26, pose = P.throwFollow, ease = "pop" },
	{ s = 2.62, pose = P.throwFollow, ease = "linear" },
	{ s = 2.78, pose = P.reaperEnd, ease = "inOut" },
	{ s = 3.0, pose = P.ready, ease = "inOut" },
}))
-- the target: stunned through the slashes, yanked onto its back, dragged limp and bouncing, swung round, buried in
-- the wall, then slumping down onto its face
MoveBook.reaperVictim = move(afterStops({
	{ s = 0, pose = P.flinch },
	{ s = 0.6, pose = P.reel, ease = "whip" },
	{ s = 0.92, pose = P.reel, ease = "linear" },
	{ s = 1.0, pose = P.yanked, ease = "whip" },
	{ s = 1.12, pose = P.dragLimp, ease = "out" },
	{ s = 1.29, pose = P.dragBounce, ease = "out" },
	{ s = 1.4, pose = P.dragLimp, ease = "inOut" },
	{ s = 1.63, pose = P.dragBounce, ease = "out" },
	{ s = 1.76, pose = P.dragLimp, ease = "inOut" },
	{ s = 1.95, pose = P.streaming, ease = "out" },
	{ s = 2.18, pose = P.streaming, ease = "linear" },
	{ s = 2.24, pose = P.launched, ease = "whip" },
	{ s = 2.3, pose = P.wallStar, ease = "snap" },
	{ s = 2.62, pose = P.wallStar, ease = "linear" },
	{ s = 2.74, pose = P.slump, ease = "out" },
	{ s = 2.9, pose = P.faceDown, ease = "inOut" },
}))

-- summons -----------------------------------------------------------------------------------------------------------
-- climbing out of the ground: one hand claws up, the other heaves, then it straightens and roars
MoveBook.emerge = move({
	{ w = 0, pose = P.skyThrust },
	{ s = 0.35, pose = P.chaseReach, ease = "inOut" },
	{ s = 0.7, pose = P.powerCrouch, ease = "out" },
	{ s = 0.85, pose = P.powerCrouch, ease = "linear" },
	{ s = 0.92, pose = P.powerRoar, ease = "snap" },
	{ s = 1.4, pose = P.powerRoar, ease = "linear" },
	{ s = 1.7, pose = P.ready, ease = "inOut" },
})
-- a hunched stalk (played again while it keeps moving)
MoveBook.stalk = move({
	{ w = 0, pose = P.ready },
	{ s = 0.18, pose = P.jab, ease = "inOut" },
	{ s = 0.36, pose = P.cross, ease = "inOut" },
	{ s = 0.5, pose = P.ready, ease = "inOut" },
}, 1)
-- its strike: a wide raking swipe
MoveBook.summonStrike = strike(P.swipeCoil, P.swipeStrike, 0.12)
-- the commanded strike ends in a two-handed grab that holds the target up
MoveBook.summonGrab = move({
	{ w = 0, pose = P.swipeCoil },
	{ s = 0.05, pose = P.swipeStrike, ease = "snap" },
	{ s = 0.2, pose = P.carry, ease = "snap" },
	{ s = 1.3, pose = P.carry, ease = "linear" },
	{ s = 1.6, pose = P.ready, ease = "inOut" },
})
-- the owner pointed: it snaps its head round and charges
MoveBook.summonCommand = move({
	{ w = 0, pose = P.ready },
	{ s = 0.05, pose = P.dashCrouch, ease = "snap" },
	{ s = 0.15, pose = P.dashLean, ease = "snap" },
	{ s = 0.7, pose = P.dashLean, ease = "linear" },
	{ s = 0.9, pose = P.ready, ease = "inOut" },
}, 0.6)

-- a dodge that cancels a cast: a quick duck out of the pose
MoveBook.cancel = move({
	{ w = 0, pose = P.dashCrouch },
	{ s = 0.2, pose = P.dashCrouch, ease = "linear" },
	{ s = 0.35, pose = P.ready, ease = "inOut" },
}, 0.5)

return MoveBook
