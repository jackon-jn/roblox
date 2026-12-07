--!strict
-- Procedural cast poses: while a technique winds up, the caster's arms move to a pose for its frame.
-- No uploaded animations: each frame after the Animator has run, the two shoulder joints' Transform values
-- are blended toward the pose (a Motor6D on older rigs, an AnimationConstraint on current avatars).
-- Transform is never saved or replicated, so nothing needs restoring.

local RunService = game:GetService("RunService")

local Pose = {}

local BLEND_IN = 0.08
local BLEND_OUT = 0.2
local HOLD_AFTER = 0.12 -- the pose stays through the release

-- Degrees per arm: { raise (forward and up), out (away from the body) }. 90 raise = arm straight ahead.
local POSES: { [string]: { right: { number }, left: { number } } } = {
	Bolt = { right = { 95, 0 }, left = { -25, 10 } },
	Strike = { right = { 165, 20 }, left = { 35, 0 } },
	Burst = { right = { 170, 15 }, left = { 170, 15 } },
	Field = { right = { 70, 35 }, left = { 70, 35 } },
	Dash = { right = { -55, 15 }, left = { -55, 15 } },
	Guard = { right = { 100, -45 }, left = { 100, -45 } },
	Aid = { right = { 20, 110 }, left = { 20, 110 } },
	Wall = { right = { 90, 10 }, left = { 90, 10 } },
	Summon = { right = { 60, 0 }, left = { 150, 20 } },
	Trap = { right = { 45, 0 }, left = { 0, 15 } },
}

type Joint = Motor6D | AnimationConstraint
type Active = { right: Joint?, left: Joint?, rightGoal: CFrame, leftGoal: CFrame, age: number, hold: number }

local active: { [Model]: Active } = {}

-- ponytail: R15 only (every body in this game is R15); an R6 rig just keeps its animation.
local function shoulder(character: Model, side: string): Joint?
	local arm = character:FindFirstChild(side .. "UpperArm")
	local joint = if arm then arm:FindFirstChild(side .. "Shoulder") else nil
	return if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then joint :: any else nil
end

local function goal(angles: { number }, sign: number): CFrame
	return CFrame.Angles(math.rad(angles[1]), 0, 0) * CFrame.Angles(0, 0, math.rad(angles[2]) * sign)
end

-- True when the frame's pose uses both hands the same way (the charge sits between the hands).
function Pose.twoHanded(frame: string): boolean
	local pose = POSES[frame]
	return pose ~= nil and pose.right[1] == pose.left[1]
end

function Pose.play(character: Model, frame: string, windup: number)
	local pose = POSES[frame]
	if pose == nil then
		return
	end
	active[character] = {
		right = shoulder(character, "Right"),
		left = shoulder(character, "Left"),
		rightGoal = goal(pose.right, 1),
		leftGoal = goal(pose.left, -1),
		age = 0,
		hold = math.max(windup, BLEND_IN) + HOLD_AFTER,
	}
end

local function apply(joint: Joint?, target: CFrame, weight: number)
	if joint and joint.Parent then
		local either: any = joint -- both classes have Transform; the union cannot be written through
		either.Transform = either.Transform:Lerp(target, weight)
	end
end

local function step(_time: number, dt: number)
	for character, pose in active do
		pose.age += dt
		local total = pose.hold + BLEND_OUT
		if pose.age >= total or not character:IsDescendantOf(workspace) then
			active[character] = nil
			-- a rig with no running animation keeps the last Transform, so put it back
			apply(pose.right, CFrame.identity, 1)
			apply(pose.left, CFrame.identity, 1)
			continue
		end
		local weight = math.min(pose.age / BLEND_IN, 1, (total - pose.age) / BLEND_OUT)
		apply(pose.right, pose.rightGoal, weight)
		apply(pose.left, pose.leftGoal, weight)
	end
end

function Pose.start()
	-- Stepped runs after the Animator has written Transform and before the joints are used
	RunService.Stepped:Connect(step)
end

return Pose
