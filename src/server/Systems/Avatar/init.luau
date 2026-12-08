--!strict
-- Avatar system (docs/MVP-SPEC.md "Character looks", decisions.md 2026-12-08). Players never use their own Roblox
-- avatar: everyone wears the blocky base from ReplicatedStorage.CharacterKit, dressed in the look they made in the
-- character creator (skin, face, hair, outfit) plus their active affinity's signature (shared/Avatar/Builder).
-- New players spawn in the default look and get the creator; later changes are free at a part tagged Mirror (or
-- anywhere in the test build). Changing look or affinity re-dresses the living character in place (no respawn,
-- no free heal).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Builder = require(ReplicatedStorage.Shared.Avatar.Builder)
local Net = require(ReplicatedStorage.Shared.Net)
local Options = require(ReplicatedStorage.Shared.Avatar.Options)
local PlayerData = require(script.Parent.PlayerData)

type Look = Options.Look

local Avatar = {}

local RESPAWN_DELAY = 3
local SPAWN_ATTEMPTS = 4
local MIRROR_RANGE = 12
-- Test build: the creator may be reopened anywhere (Test panel). Turn off for release: changes only at a Mirror.
local TEST_MODE = true
-- joints and collision helpers inside the kit's body parts; the character keeps its own
local JOINT_CLASSES = { "Motor6D", "AnimationConstraint", "BallSocketConstraint", "NoCollisionConstraint" }

local spawning: { [Player]: boolean } = {}
local warnedNoKit = false

local function kit(): Instance?
	local found = ReplicatedStorage:FindFirstChild("CharacterKit")
	if found == nil and not warnedNoKit then
		warnedNoKit = true
		warn("[Avatar] ReplicatedStorage.CharacterKit is missing: install it with tools/looks/install_kit.luau")
	end
	return found
end

local function lookOf(player: Player): Look
	local data = PlayerData.get(player)
	if data and type(data.Avatar.Look) == "table" and Options.valid(data.Avatar.Look, data.Avatar.Outfits) then
		return data.Avatar.Look
	end
	local look = table.clone(Options.DEFAULT)
	if data and (data.Avatar.Body == "Boy" or data.Avatar.Body == "Girl") then
		look.Body = data.Avatar.Body
	end
	return look
end

-- A humanoid's own RequiresNeck, read once before the first swap: swapping the Head briefly breaks the neck joint.
local neckOriginal: { [Humanoid]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Replaces the character's 15 body parts with the kit's (once per character).
local function swapBody(character: Model, source: Instance)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or character:GetAttribute("KitBody") then
		return
	end
	if neckOriginal[humanoid] == nil then
		neckOriginal[humanoid] = humanoid.RequiresNeck
	end
	humanoid.RequiresNeck = false
	for _, name in Builder.BODY_PARTS do
		local part = source:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local copy = part:Clone()
			copy.Anchored = false
			for _, child in copy:GetDescendants() do
				if table.find(JOINT_CLASSES, child.ClassName) then
					child:Destroy()
				end
			end
			humanoid:ReplaceBodyPartR15((Enum.BodyPartR15 :: any)[name], copy)
		end
	end
	for _, child in character:GetChildren() do -- nothing from a Roblox avatar survives on the kit body
		if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	character:SetAttribute("KitBody", true)
	task.delay(0.5, function()
		if humanoid.Parent then
			humanoid.RequiresNeck = neckOriginal[humanoid]
		end
	end)
end

local function dress(player: Player, character: Model)
	local source = kit()
	if source == nil then
		return
	end
	local body = source:FindFirstChild("Body")
	if body then
		swapBody(character, body)
	end
	local affinity = player:GetAttribute("Affinity")
	Builder.apply(character, lookOf(player), if type(affinity) == "string" then affinity else nil, source)
end

local function spawnCharacter(player: Player, keepPivot: CFrame?)
	if spawning[player] or player.Parent ~= Players then
		return
	end
	spawning[player] = true
	local loaded = false
	for attempt = 1, SPAWN_ATTEMPTS do
		local ok, err = pcall(function()
			player:LoadCharacterWithHumanoidDescriptionAsync(Instance.new("HumanoidDescription"))
		end)
		if ok or player.Parent ~= Players then
			loaded = ok
			break
		end
		warn(`[Avatar] spawn failed for {player.Name} (attempt {attempt}): {err}`)
		task.wait(attempt * 2)
	end
	spawning[player] = nil
	local character = player.Character
	if not loaded or character == nil then
		return
	end
	dress(player, character)
	if keepPivot then
		character:PivotTo(keepPivot)
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			task.wait(RESPAWN_DELAY)
			if player.Parent == Players and player.Character == character then
				spawnCharacter(player, nil)
			end
		end)
	end
end

local function nearMirror(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, mirror in CollectionService:GetTagged("Mirror") do
		if mirror:IsA("BasePart") and (mirror.Position - root.Position).Magnitude <= MIRROR_RANGE then
			return true
		end
	end
	return false
end

local function onSaveLook(player: Player, raw: any)
	local data = PlayerData.get(player)
	if data == nil then
		return
	end
	local first = data.Avatar.Look == nil
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local allowed = Options.valid(raw, data.Avatar.Outfits)
		and (first or TEST_MODE or nearMirror(player))
		and player:GetAttribute("InCombat") ~= true
		and humanoid ~= nil
		and humanoid.Health > 0
	if not allowed then
		if first then -- a new player must end up with a look: show the creator again
			Net.fire("Avatar.OpenCreator", player, nil)
		end
		return
	end
	-- copy field by field: never store a client table as it came
	data.Avatar.Look = {
		Body = raw.Body,
		Skin = raw.Skin,
		Face = raw.Face,
		Hair = raw.Hair,
		HairColor = raw.HairColor,
		Outfit = raw.Outfit,
	}
	data.Avatar.Body = raw.Body
	player:SetAttribute("Body", raw.Body)
	if character then
		dress(player, character)
	end
end

local function addMirror(mirror: Instance)
	if not mirror:IsA("BasePart") or mirror:FindFirstChildOfClass("ProximityPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Change look"
	prompt.ObjectText = "Mirror"
	prompt.MaxActivationDistance = MIRROR_RANGE - 2
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player)
		if player:GetAttribute("InCombat") ~= true then
			Net.fire("Avatar.OpenCreator", player, lookOf(player))
		end
	end)
	prompt.Parent = mirror
end

local function onPlayerAdded(player: Player)
	local data = PlayerData.whenLoaded(player)
	if data == nil then
		return
	end
	player:SetAttribute("Body", lookOf(player).Body)
	spawnCharacter(player, nil)
	if data.Avatar.Look == nil then
		Net.fire("Avatar.OpenCreator", player, nil)
	end
	player:GetAttributeChangedSignal("Affinity"):Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 then
			dress(player, character)
		end
	end)
end

--[[
	Opens the creator for a player with their current look (Test panel; test build only).
]]
function Avatar.openCreator(player: Player)
	if TEST_MODE then
		Net.fire("Avatar.OpenCreator", player, lookOf(player))
	end
end

function Avatar.start()
	Players.CharacterAutoLoads = false
	Net.declare("Avatar.OpenCreator")
	Net.on("Avatar.SaveLook", {
		check = function(_player, look)
			return type(look) == "table"
		end,
		perSecond = 1,
	}, onSaveLook)
	Net.on("Avatar.RequestCreator", {
		check = function()
			return true
		end,
		perSecond = 1,
	}, Avatar.openCreator)
	for _, mirror in CollectionService:GetTagged("Mirror") do
		addMirror(mirror)
	end
	CollectionService:GetInstanceAddedSignal("Mirror"):Connect(addMirror)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		spawning[player] = nil
	end)
end

return Avatar
