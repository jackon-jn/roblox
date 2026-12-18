--!strict
-- Basic sword (StarterPack "Sword", hotbar slot 2). A click swings: the server checks the cooldown, plays the
-- default tool slash (placeholder until real animations), and hits every Humanoid in a box in front of the swinger.
-- No RemoteEvent: Tool.Activated already reaches the server, and the server picks the targets itself.

local Players = game:GetService("Players")

local TOOL_NAME = "Sword"
local DAMAGE = 20
local COOLDOWN = 0.6 -- seconds between swings
local REACH = Vector3.new(6, 6, 6) -- hit box size (studs)
local REACH_OFFSET = CFrame.new(0, 0, -3.5) -- box centre, in front of the root part
local HIT_PLAYERS = false -- PvP off, same as Ember Bolt

local hooked: { [Tool]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function swing(tool: Tool, lastSwing: { at: number })
	local character = tool.Parent
	if character == nil or not character:IsA("Model") then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if player == nil or humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return
	end
	local now = os.clock()
	if now - lastSwing.at < COOLDOWN then
		return
	end
	lastSwing.at = now

	-- the default Animate script plays its tool slash when it sees this value
	local anim = Instance.new("StringValue")
	anim.Name = "toolanim"
	anim.Value = "Slash"
	anim.Parent = tool

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit: { [Humanoid]: boolean } = {}
	for _, part in workspace:GetPartBoundsInBox(root.CFrame * REACH_OFFSET, REACH, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		local victim = if model then model:FindFirstChildOfClass("Humanoid") else nil
		if victim and not hit[victim] and victim.Health > 0 then
			if HIT_PLAYERS or Players:GetPlayerFromCharacter(model) == nil then
				hit[victim] = true
				victim:TakeDamage(DAMAGE)
			end
		end
	end
end

-- Hook each Sword once (the Tool moves between Backpack and character; each respawn gives a new one).
local function hook(child: Instance)
	if not child:IsA("Tool") or child.Name ~= TOOL_NAME or hooked[child] then
		return
	end
	hooked[child] = true
	local lastSwing = { at = 0 }
	child.Activated:Connect(function()
		swing(child, lastSwing)
	end)
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		character.ChildAdded:Connect(hook)
	end)
	if player.Character then
		player.Character.ChildAdded:Connect(hook)
	end
end

Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
