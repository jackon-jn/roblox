--!strict
-- Grabs, carries and throws. A held NPC is pinned to a grip point in front of its holder by constraints; the
-- holder's client simulates it (network owner), so the victim moves in step with the holder's body on their
-- screen. The server always frees the victim when the hold ends, times out, or either side dies.
-- ponytail: NPC victims only. Players are never targets of player techniques yet (PvE); PvP worlds need the
-- victim-client path from the plan (Combat.Hold message, victim aligns itself) before grabbing players.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local Core = require(script.Parent.Core)

local Hold = {}

local MAX_HOLD = 1.5 -- hard cap, seconds
local OWNER_BACK = 0.4 -- after a throw the holder keeps simulating briefly, so the throw is smooth on their screen

export type Handle = {
	holder: Model?,
	victim: Model,
	grip: Attachment,
	pin: Attachment,
	align: AlignPosition,
	turn: AlignOrientation,
	ended: boolean,
}

local active: { [Model]: Handle } = {}

-- A held body touches nothing: colliding with its holder (or the ground on the way down) flings both of them.
local HELD = "Held"
PhysicsService:RegisterCollisionGroup(HELD)
for _, group in PhysicsService:GetRegisteredCollisionGroups() do
	PhysicsService:CollisionGroupSetCollidable(HELD, group.name, false)
end

local function setGroup(model: Model, from: string, to: string)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.CollisionGroup == from then
			part.CollisionGroup = to
		end
	end
end

local function setOwner(root: BasePart, player: Player?)
	if not root.Anchored and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(player)
	end
end

function Hold.isHeld(model: Model): boolean
	return active[model] ~= nil
end

--[[
	Frees a held victim. `velocity` (studs/s) throws it; nil just drops it.
]]
function Hold.release(handle: Handle, velocity: Vector3?)
	if handle.ended then
		return
	end
	handle.ended = true
	if active[handle.victim] == handle then
		active[handle.victim] = nil
	end
	handle.align:Destroy()
	handle.turn:Destroy()
	handle.pin:Destroy()
	handle.grip:Destroy()
	Core.state(handle.victim).heldUntil = 0
	setGroup(handle.victim, HELD, "Default")
	local root = Core.root(handle.victim)
	local humanoid = Core.humanoid(handle.victim)
	if root == nil or humanoid == nil then
		return
	end
	if velocity then
		root.AssemblyLinearVelocity = velocity
	end
	if humanoid.Health > 0 and not velocity then
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
	task.delay(OWNER_BACK, function()
		if root.Parent and active[handle.victim] == nil then
			setOwner(root, nil)
		end
	end)
end

--[[
	Pins `victim` to a point `offset` in front of `holder` (holder's root space) for up to `seconds`.
	`holderPart` replaces the holder's root for a holder without one (a summon is a single part).
	Returns nil if the victim cannot be held (a boss, a player, armored, already held, or dead).
]]
function Hold.grab(holder: Model?, victim: Model, seconds: number, offset: Vector3?, holderPart: BasePart?): Handle?
	local holderRoot, victimRoot = holderPart or Core.root(holder), Core.root(victim)
	local humanoid = Core.humanoid(victim)
	if
		holderRoot == nil
		or victimRoot == nil
		or humanoid == nil
		or not Core.alive(victim)
		or Core.isBoss(victim)
		or Core.armored(victim)
		or Players:GetPlayerFromCharacter(victim)
		or active[victim]
		or victimRoot.Anchored
	then
		return nil
	end
	local duration = math.min(seconds, MAX_HOLD)
	local grip = Instance.new("Attachment")
	grip.Name = "HoldGrip"
	grip.Position = offset or Vector3.new(0, 0.5, -3)
	grip.Parent = holderRoot
	local pin = Instance.new("Attachment")
	pin.Name = "HoldPin"
	pin.Parent = victimRoot
	local align = Instance.new("AlignPosition")
	align.Attachment0 = pin
	align.Attachment1 = grip
	align.Responsiveness = 200
	align.MaxForce = 1e6
	align.Parent = victimRoot
	local turn = Instance.new("AlignOrientation")
	turn.Attachment0 = pin
	turn.Attachment1 = grip
	turn.Responsiveness = 60
	turn.MaxTorque = 1e6
	turn.Parent = victimRoot
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	setGroup(victim, "Default", HELD)
	Core.state(victim).heldUntil = os.clock() + duration
	local player = if holder then Players:GetPlayerFromCharacter(holder) else nil
	if player then
		setOwner(victimRoot, player)
	end
	local handle: Handle =
		{ holder = holder, victim = victim, grip = grip, pin = pin, align = align, turn = turn, ended = false }
	active[victim] = handle
	task.delay(duration, Hold.release, handle, nil)
	humanoid.Died:Once(function()
		Hold.release(handle, nil)
	end)
	local holderHumanoid = if holder then Core.humanoid(holder) else nil
	if holderHumanoid then
		holderHumanoid.Died:Once(function()
			Hold.release(handle, nil)
		end)
	end
	return handle
end

--[[
	Moves the grip (holder root space) over `seconds`, e.g. lifting a victim overhead before a slam.
]]
function Hold.moveGrip(handle: Handle, offset: Vector3)
	if not handle.ended then
		handle.grip.Position = offset
	end
end

return Hold
