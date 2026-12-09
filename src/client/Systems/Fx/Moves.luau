--!strict
--[[
	Full-body anime moves, driven in code (no uploaded animations). A move is a timeline of key poses: a crouched
	anticipation, a snap into the strike, a held strike pose and a settle. Poses are written as targets, not joint
	angles: where the hands go (from each shoulder, in the chest's frame), where the feet go (offset from where they
	stand, so they stay planted when the hips sink), plus hip sink, body lean and twist. A two-bone IK turns each
	pose into joint Transforms for that body (any R15 proportions), cached per body.

	Each frame, after the Animator has run (Stepped), the pose is blended over the playing animation for every
	joint. Transform is local and never replicated: every client plays the same move from the same Combat.Fx event.
	Moves.freeze holds a body still (hitstop). Local and cosmetic only.
]]

local RunService = game:GetService("RunService")

local Moves = {}

export type Angles = { number } -- pitch, yaw, roll in degrees
export type Pose = {
	drop: number?, -- studs the hips sink (feet stay planted)
	root: Angles?, -- the whole body: lean (pitch, - = forward), twist (yaw, + = to its left), roll
	shift: { number }?, -- hips moved {right, up, back} in studs (a lunge shifts them forward: back < 0)
	waist: Angles?,
	neck: Angles?,
	rHand: { number }?, -- right hand from the right shoulder, studs in the chest's frame {right, up, back}
	lHand: { number }?,
	rFoot: { number }?, -- right foot moved from where it stands, studs in the body's frame {right, up, back}
	lFoot: { number }?,
	rElbow: { number }?, -- where the elbow points (pole), chest frame; default down and back
	lElbow: { number }?,
	rWrist: Angles?,
	lWrist: Angles?,
	rToe: number?, -- foot pitch in degrees (+ = toe up)
	lToe: number?,
}
export type Ease = "snap" | "out" | "inOut" | "linear" | "hold" | "pop" | "whip"
-- A key: `w` = a share of the windup (0 = cast, 1 = release), or `s` = seconds after the release.
export type Key = { w: number?, s: number?, pose: Pose, ease: Ease? }
export type Move = { keys: { Key }, legs: number? } -- legs: how much the legs follow (1 = fully; 0 = keep walking)

type Chain = { joint: any, a0: Attachment, a1: Attachment }
type Body = {
	model: Model,
	joints: { [string]: any },
	rest: { [string]: CFrame }, -- each joint's frame in its parent part (C0 / Attachment0)
	restChild: { [string]: CFrame }, -- and in its child part (C1 / Attachment1)
	lengths: { [string]: number },
	solved: { [Pose]: { [string]: CFrame } },
}
type Playing = {
	body: Body,
	move: Move,
	windup: number,
	age: number,
	ends: number,
	frozenUntil: number,
	times: { number },
}

local BLEND_IN = 0.06
local BLEND_OUT = 0.18
local LIMB_EASE = 1e-3

local JOINTS: { [string]: { string } } = {
	root = { "LowerTorso", "Root" },
	waist = { "UpperTorso", "Waist" },
	neck = { "Head", "Neck" },
	rShoulder = { "RightUpperArm", "RightShoulder" },
	rElbow = { "RightLowerArm", "RightElbow" },
	rWrist = { "RightHand", "RightWrist" },
	lShoulder = { "LeftUpperArm", "LeftShoulder" },
	lElbow = { "LeftLowerArm", "LeftElbow" },
	lWrist = { "LeftHand", "LeftWrist" },
	rHip = { "RightUpperLeg", "RightHip" },
	rKnee = { "RightLowerLeg", "RightKnee" },
	rAnkle = { "RightFoot", "RightAnkle" },
	lHip = { "LeftUpperLeg", "LeftHip" },
	lKnee = { "LeftLowerLeg", "LeftKnee" },
	lAnkle = { "LeftFoot", "LeftAnkle" },
}
local LEG_JOINTS = { rHip = true, rKnee = true, rAnkle = true, lHip = true, lKnee = true, lAnkle = true }

local bodies: { [Model]: Body } = setmetatable({}, { __mode = "k" }) :: any
local playing: { [Model]: Playing } = {}

local function angles(a: Angles?): CFrame
	if a == nil then
		return CFrame.identity
	end
	return CFrame.Angles(math.rad(a[1]), math.rad(a[2] or 0), math.rad(a[3] or 0))
end

local function vec(v: { number }?): Vector3
	return if v then Vector3.new(v[1], v[2], v[3]) else Vector3.zero
end

-- The attachments a joint connects: Motor6D (C0/C1) or AnimationConstraint (Attachment0/1).
local function frames(joint: any): (CFrame, CFrame)
	if joint:IsA("Motor6D") then
		return joint.C0, joint.C1
	end
	local a0: Attachment? = joint.Attachment0
	local a1: Attachment? = joint.Attachment1
	return if a0 then a0.CFrame else CFrame.identity, if a1 then a1.CFrame else CFrame.identity
end

local function bodyOf(model: Model): Body?
	local body = bodies[model]
	if body then
		return body
	end
	local joints = {}
	for key, path in JOINTS do
		local part = model:FindFirstChild(path[1])
		local joint = if part then part:FindFirstChild(path[2]) else nil
		if joint == nil or not (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			return nil -- not an R15 body: it keeps its own animation
		end
		joints[key] = joint
	end
	local rest, restChild, lengths = {}, {}, {}
	for key, joint in joints do
		rest[key], restChild[key] = frames(joint)
	end
	-- limb lengths: from a joint to the next joint down the same part
	local function length(upper: string, lower: string): number
		local _, c1 = frames(joints[upper])
		local c0, _ = frames(joints[lower])
		return math.max((c0.Position - c1.Position).Magnitude, 0.2)
	end
	lengths.rUpperArm = length("rShoulder", "rElbow")
	lengths.rLowerArm = length("rElbow", "rWrist")
	lengths.lUpperArm = length("lShoulder", "lElbow")
	lengths.lLowerArm = length("lElbow", "lWrist")
	lengths.rUpperLeg = length("rHip", "rKnee")
	lengths.rLowerLeg = length("rKnee", "rAnkle")
	lengths.lUpperLeg = length("lHip", "lKnee")
	lengths.lLowerLeg = length("lKnee", "lAnkle")
	body = { model = model, joints = joints, rest = rest, restChild = restChild, lengths = lengths, solved = {} }
	bodies[model] = body
	return body
end

--[[
	Two-bone IK in the first joint's frame (the limb hangs along -Y at rest). Returns the upper joint's rotation
	and the middle joint's bend. `bendSign` is +1 for elbows (the forearm folds toward -Z at a + bend) and -1 for
	knees (the shin folds toward +Z).
]]
local function solveLimb(target: Vector3, a: number, b: number, pole: Vector3, bendSign: number): (CFrame, CFrame)
	local distance = math.clamp(target.Magnitude, math.abs(a - b) + LIMB_EASE, a + b - LIMB_EASE)
	local toward = if target.Magnitude > LIMB_EASE then target.Unit else Vector3.new(0, -1, 0)
	local side = pole - toward * pole:Dot(toward)
	if side.Magnitude < LIMB_EASE then
		side = Vector3.new(0, 0, bendSign) - toward * toward.Z * bendSign
	end
	side = if side.Magnitude > LIMB_EASE then side.Unit else Vector3.zAxis
	local cosA = math.clamp((a * a + distance * distance - b * b) / (2 * a * distance), -1, 1)
	local upperDir = toward * cosA + side * math.sqrt(1 - cosA * cosA)
	local elbow = upperDir * a
	local forearm = toward * distance - elbow
	-- the upper bone's frame: Y back up the bone, the bend side along -Z (elbow) or +Z (knee)
	local y = -upperDir
	local bendDir = forearm - upperDir * forearm:Dot(upperDir)
	bendDir = if bendDir.Magnitude > LIMB_EASE then bendDir.Unit else -side
	local z = if bendSign > 0 then -bendDir else bendDir
	local x = y:Cross(z)
	local upper = CFrame.fromMatrix(Vector3.zero, x, y, z)
	local bend = math.acos(math.clamp(upperDir:Dot(forearm.Unit), -1, 1))
	return upper, CFrame.Angles(bend * bendSign, 0, 0)
end

-- Joint Transforms for one pose on one body (cached).
local function solve(body: Body, pose: Pose): { [string]: CFrame }
	local cached = body.solved[pose]
	if cached then
		return cached
	end
	local out: { [string]: CFrame } = {}
	for key in JOINTS do
		out[key] = CFrame.identity -- a joint the pose does not set stays at rest
	end
	local lengths, rest = body.lengths, body.rest
	local root = CFrame.new(vec(pose.shift) + Vector3.new(0, -(pose.drop or 0), 0)) * angles(pose.root)
	out.root = root
	out.waist = angles(pose.waist)
	out.neck = angles(pose.neck)

	-- arms: targets are already in the chest's frame, from the shoulder
	for _, side in { "r", "l" } do
		local hand = (pose :: any)[side .. "Hand"]
		if hand then
			local poleSpec = (pose :: any)[side .. "Elbow"]
			local pole = if poleSpec then vec(poleSpec) else Vector3.new(if side == "r" then 0.3 else -0.3, -1, 0.6)
			local upper, bend = solveLimb(vec(hand), lengths[side .. "UpperArm"], lengths[side .. "LowerArm"], pole, 1)
			out[side .. "Shoulder"] = upper
			out[side .. "Elbow"] = bend
		end
		out[side .. "Wrist"] = angles((pose :: any)[side .. "Wrist"])
	end

	-- legs: feet stay where they stand (plus any offset) while the hips sink, lean and twist
	-- the lower torso in the root part's frame, at rest and posed
	local torsoRest = rest.root * body.restChild.root:Inverse()
	local torsoNow = rest.root * root * body.restChild.root:Inverse()
	for _, side in { "r", "l" } do
		local hipKey, kneeKey, ankleKey = side .. "Hip", side .. "Knee", side .. "Ankle"
		local hipRest = torsoRest * rest[hipKey]
		local footRest = hipRest.Position
			+ Vector3.new(0, -(lengths[side .. "UpperLeg"] + lengths[side .. "LowerLeg"]), 0)
		local foot = footRest + vec((pose :: any)[side .. "Foot"])
		local hipNow = torsoNow * rest[hipKey]
		local localTarget = hipNow:PointToObjectSpace(foot)
		local pole = Vector3.new(if side == "r" then 0.25 else -0.25, 0, -1) -- knees point forward and a bit out
		local upper, bend = solveLimb(localTarget, lengths[side .. "UpperLeg"], lengths[side .. "LowerLeg"], pole, -1)
		out[hipKey] = upper
		out[kneeKey] = bend
		-- the foot stays level with the body's frame, plus its own pitch
		local shin = (hipNow * upper * bend).Rotation
		out[ankleKey] = shin:Inverse() * CFrame.Angles(math.rad((pose :: any)[side .. "Toe"] or 0), 0, 0)
	end
	body.solved[pose] = out
	return out
end

local function eased(ease: Ease?, t: number): number
	if ease == "snap" then
		return 1 - (1 - t) ^ 5 -- arrives in the first few frames: the strike
	elseif ease == "out" then
		return 1 - (1 - t) ^ 2
	elseif ease == "inOut" then
		return t * t * (3 - 2 * t)
	elseif ease == "hold" then
		return 0
	elseif ease == "pop" then
		-- overshoots about 8% past the pose and settles back: a strike that lands with weight
		local c1, c3 = 1.9, 2.9
		return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
	elseif ease == "whip" then
		-- a hard exponential snap, nearly all the motion in the first fifth: anime "smear" timing
		return if t >= 1 then 1 else 1 - 2 ^ (-12 * t)
	end
	return t
end

local function keyTime(key: Key, windup: number): number
	if key.s then
		return windup + key.s
	end
	return windup * (key.w or 0)
end

-- Plays `move` on a body. `windup` is the technique's windup in seconds (the release lands at that time).
function Moves.play(model: Model, move: Move, windup: number)
	local body = bodyOf(model)
	if body == nil or #move.keys == 0 then
		return
	end
	local times = table.create(#move.keys)
	for index, key in move.keys do
		times[index] = keyTime(key, windup)
	end
	playing[model] = {
		body = body,
		move = move,
		windup = windup,
		age = 0,
		ends = times[#times] + BLEND_OUT,
		frozenUntil = 0,
		times = times,
	}
end

function Moves.stop(model: Model)
	local current = playing[model]
	if current then
		current.ends = math.min(current.ends, current.age + BLEND_OUT)
	end
end

-- Hitstop: the body holds its pose for `seconds` (a move in progress pauses too).
function Moves.freeze(model: Model, seconds: number)
	local current = playing[model]
	if current then
		current.frozenUntil = os.clock() + seconds
	end
end

function Moves.isPlaying(model: Model): boolean
	return playing[model] ~= nil
end

local function write(joint: any, target: CFrame, weight: number)
	if joint.Parent then
		joint.Transform = joint.Transform:Lerp(target, weight)
	end
end

local function step(_time: number, dt: number)
	local now = os.clock()
	for model, current in playing do
		if now >= current.frozenUntil then
			current.age += dt
		end
		local age = current.age
		if age >= current.ends or not model:IsDescendantOf(workspace) then
			playing[model] = nil
			continue
		end
		local keys, times = current.move.keys, current.times
		-- the two keys round this moment
		local index = #keys
		for i = 1, #keys do
			if times[i] > age then
				index = i
				break
			end
		end
		local nextKey = keys[index]
		local prevKey = keys[math.max(index - 1, 1)]
		local span = times[index] - times[math.max(index - 1, 1)]
		local t = if span > 0 then math.clamp((age - times[math.max(index - 1, 1)]) / span, 0, 1) else 1
		local mix = eased(nextKey.ease, t)
		local a = solve(current.body, prevKey.pose)
		local b = solve(current.body, nextKey.pose)
		local last = times[#times]
		local weight = math.min(age / BLEND_IN, 1, math.max(current.ends - age, 0) / BLEND_OUT)
		if age > last then
			weight = math.min(weight, 1 - (age - last) / BLEND_OUT)
		end
		local legs = current.move.legs or 1
		for key, joint in current.body.joints do
			local target = a[key]:Lerp(b[key], mix)
			write(joint, target, if LEG_JOINTS[key] or key == "root" then weight * legs else weight)
		end
	end
end

function Moves.start()
	-- Stepped runs after the Animator has written Transform and before the joints are used
	RunService.Stepped:Connect(step)
end

return Moves
