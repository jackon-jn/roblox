--!strict
-- Grabs, carries and throws. A held NPC is pinned to a grip point on its holder by constraints, simulated by the
-- server (handing it to the holder's client let that client's copy of the humanoid fight the pin: the body flew
-- off it). Holders stand still while they hold (the chase hovers), so the server's view lags nothing visible. The
-- server always frees the victim when the hold ends, times out, or either side dies, and puts it back where it
-- was grabbed if it ended up somewhere impossible.
-- ponytail: NPC victims only. Players are never targets of player techniques yet (PvE); PvP worlds need the
-- victim-client path from the plan (Combat.Hold message, victim aligns itself) before grabbing players.

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local Core = require(script.Parent.Core)

local Hold = {}

local MAX_HOLD = 1.5 -- hard cap, seconds
local IMMUNE = 3 -- seconds after a release before the same body can be grabbed again
local GET_UP = 0.5 -- seconds after a throw before a thrown body stands up again
local MAX_DRIFT = 15 -- studs a held body may end up from its holder (server view) before it is put back
local FALLEN = -200 -- below this height a held body is put back
local CLEAR = 0.3 -- at most this long a thrown body passes through everything before it collides again
local SEPARATE = 6 -- studs from the thrower at which it collides again

export type Handle = {
	holder: Model?,
	victim: Model,
	grip: Attachment,
	pin: Attachment,
	align: AlignPosition,
	turn: AlignOrientation,
	ended: boolean,
	groups: { [BasePart]: string }, -- each part's collision group before the grab
	start: CFrame, -- where the victim was grabbed
	holderRoot: BasePart,
	links: { RBXScriptConnection },
}

local active: { [Model]: Handle } = {}
local immuneUntil: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

-- A held body touches nothing: colliding with its holder (or the ground on the way down) flings both of them.
local HELD = "Held"
PhysicsService:RegisterCollisionGroup(HELD)

local function isolate()
	-- groups registered after this module loaded (Movement's phasing groups) are covered too
	for _, group in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(HELD, group.name, false)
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
	immuneUntil[handle.victim] = os.clock() + IMMUNE
	for _, link in handle.links do
		link:Disconnect()
	end
	handle.align:Destroy()
	handle.turn:Destroy()
	handle.pin:Destroy()
	handle.grip:Destroy()
	Core.state(handle.victim).heldUntil = 0
	-- a thrown body still overlaps its thrower: it collides again only once clear of them (else the physics
	-- pushes the two apart and the throw goes up instead of down)
	local thrown = velocity ~= nil
	task.spawn(function()
		local started = os.clock()
		local root = Core.root(handle.victim)
		while thrown and root and os.clock() - started < CLEAR do
			if (root.Position - handle.holderRoot.Position).Magnitude > SEPARATE then
				break -- clear of the thrower: it may hit the ground now
			end
			task.wait()
		end
		for part, group in handle.groups do
			if part.Parent and part.CollisionGroup == HELD then
				part.CollisionGroup = group
			end
		end
	end)
	local root = Core.root(handle.victim)
	local humanoid = Core.humanoid(handle.victim)
	if root == nil or humanoid == nil then
		return
	end
	-- a holder's client that moved the body somewhere impossible: back to where it was grabbed
	local drift = (root.Position - handle.holderRoot.Position).Magnitude
	if root.Position.Y < FALLEN or (handle.holderRoot.Parent and drift > MAX_DRIFT) then
		handle.victim:PivotTo(handle.start)
		velocity = nil
	end
	if velocity then
		root.AssemblyLinearVelocity = velocity
	end
	task.delay(if velocity then GET_UP else 0, function()
		if humanoid.Health > 0 and active[handle.victim] == nil then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

--[[
	Pins `victim` to a point `offset` in front of `holder` (holder's root space) for up to `seconds`.
	`holderPart` replaces the holder's root for a holder without one (a summon is a single part).
	Returns nil if the victim cannot be held (a boss, a player, armored, already held, just released, or dead).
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
		or os.clock() < (immuneUntil[victim] or 0)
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
	isolate()
	local groups = {}
	for _, part in victim:GetDescendants() do
		if part:IsA("BasePart") then
			groups[part] = part.CollisionGroup
			part.CollisionGroup = HELD
		end
	end
	humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	Core.state(victim).heldUntil = os.clock() + duration
	local handle: Handle = {
		holder = holder,
		victim = victim,
		grip = grip,
		pin = pin,
		align = align,
		turn = turn,
		ended = false,
		groups = groups,
		start = victim:GetPivot(),
		holderRoot = holderRoot,
		links = {},
	}
	active[victim] = handle
	setOwner(victimRoot, nil)
	task.delay(duration, Hold.release, handle, nil)
	table.insert(
		handle.links,
		humanoid.Died:Once(function()
			Hold.release(handle, nil)
		end)
	)
	local holderHumanoid = if holder then Core.humanoid(holder) else nil
	if holderHumanoid then
		table.insert(
			handle.links,
			holderHumanoid.Died:Once(function()
				Hold.release(handle, nil)
			end)
		)
	end
	return handle
end

return Hold
