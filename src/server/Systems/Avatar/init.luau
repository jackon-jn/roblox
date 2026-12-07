--!strict
-- Avatar system: players never use their own avatar. On first ever join they pick a boy or girl default human
-- (saved); every spawn uses that body plus the look of their active affinity, built from welded parts.
-- Changing affinity re-dresses the living character in place (no respawn, no free heal).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Affinities = require(ReplicatedStorage.Shared.Affinity.Affinities)
local Looks = require(ReplicatedStorage.Shared.Affinity.Looks)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(script.Parent.PlayerData)

type Look = Looks.Look
type Piece = Looks.Piece

local Avatar = {}

local OUTFITS = { Boy = 131929496, Girl = 131929497 }
local RESPAWN_DELAY = 3
local SPAWN_ATTEMPTS = 4
-- Test build: players may switch body later from the Test panel. Turn off for release (first choice is final).
local TEST_MODE = true
local FETCH_ATTEMPTS = 3
local SHIRT_PARTS = { "UpperTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" }
local PANTS_PARTS =
	{ "LowerTorso", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot" }
local SKIN_PARTS = { "Head", "LeftHand", "RightHand" }

local baseDescriptions: { [string]: HumanoidDescription } = {}
local spawning: { [Player]: boolean } = {}

local function fetchDescription(body: string): HumanoidDescription?
	for attempt = 1, FETCH_ATTEMPTS do
		local ok, result = pcall(function()
			return Players:GetHumanoidDescriptionFromOutfitIdAsync(OUTFITS[body])
		end)
		if ok and result then
			return result
		end
		warn(`[Avatar] outfit for {body} failed (attempt {attempt}): {result}`)
		task.wait(attempt)
	end
	return nil
end

local function descriptionFor(body: string): HumanoidDescription
	local fetched: HumanoidDescription? = baseDescriptions[body] or fetchDescription(body)
	if fetched then
		baseDescriptions[body] = fetched
	end
	local description = if fetched then fetched:Clone() else Instance.new("HumanoidDescription")
	local look = Looks.bodies[body]
	if look and look.skin then
		description.HeadColor = look.skin
		description.LeftArmColor = look.shirt or look.skin
		description.RightArmColor = look.shirt or look.skin
		description.TorsoColor = look.shirt or look.skin
		description.LeftLegColor = look.pants or look.skin
		description.RightLegColor = look.pants or look.skin
	end
	return description
end

local function mirrored(offset: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = offset:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function weldPiece(character: Model, folder: Model, piece: Piece, offset: CFrame)
	local bodyPart = character:FindFirstChild(piece.part)
	if bodyPart == nil or not bodyPart:IsA("BasePart") then
		return
	end
	local part = Instance.new("Part")
	part.Shape = (Enum.PartType :: any)[piece.shape]
	part.Size = piece.size
	part.Color = piece.color
	part.Material = (Enum.Material :: any)[piece.material]
	part.Transparency = piece.transparency or 0
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Anchored = false
	part.CFrame = bodyPart.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = bodyPart
	weld.Part1 = part
	weld.Parent = part
	part.Parent = folder
end

local function paint(character: Model, names: { string }, color: Color3)
	for _, name in names do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = color
		end
	end
end

--[[
	Builds the look of the body and the active affinity on a freshly spawned character. Later layers win for
	colours, eyes and transparency (node over family over body); pieces from every layer are added.
]]
local function dress(player: Player, character: Model)
	local layers: { Look } = {}
	local body = player:GetAttribute("Body")
	local bodyLook = if type(body) == "string" then Looks.bodies[body] else nil
	if bodyLook then
		table.insert(layers, bodyLook)
	end
	local id = player:GetAttribute("Affinity")
	local affinity = if type(id) == "string" then Affinities.byId[id] else nil
	if affinity then
		local nodeLook = Looks.nodes[affinity.id]
		local familyLook = Looks.families[affinity.family]
		if familyLook and not (nodeLook and nodeLook.replaceFamily) then
			table.insert(layers, familyLook)
		end
		if nodeLook then
			table.insert(layers, nodeLook)
		end
	end

	local old = character:FindFirstChild("AffinityLook")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Model")
	folder.Name = "AffinityLook"
	local skin, shirt, pants, eyes, transparency = nil, nil, nil, nil, 0
	for _, look in layers do
		for _, piece in look.pieces do
			weldPiece(character, folder, piece, piece.offset)
			if piece.mirror then
				weldPiece(character, folder, piece, mirrored(piece.offset))
			end
		end
		skin = look.skin or skin
		shirt = look.shirt or shirt
		pants = look.pants or pants
		eyes = look.eyes or eyes
		transparency = look.bodyTransparency or transparency
	end
	if skin then
		paint(character, SKIN_PARTS, skin)
	end
	if shirt then
		paint(character, SHIRT_PARTS, shirt)
	end
	if pants then
		paint(character, PANTS_PARTS, pants)
	end
	do
		for _, part in character:GetChildren() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				part.Transparency = transparency
			end
		end
	end
	if eyes then
		local eye: Piece = {
			part = "Head",
			shape = "Ball",
			size = Vector3.new(0.16, 0.16, 0.16),
			offset = CFrame.new(0.17, 0.12, -0.55),
			color = eyes,
			material = "Neon",
		}
		weldPiece(character, folder, eye, eye.offset)
		weldPiece(character, folder, eye, mirrored(eye.offset))
	end
	folder.Parent = character
end

local function spawnCharacter(player: Player, keepPivot: CFrame?)
	local body = player:GetAttribute("Body")
	if type(body) ~= "string" or OUTFITS[body] == nil or spawning[player] or player.Parent ~= Players then
		return
	end
	spawning[player] = true
	local loaded = false
	for attempt = 1, SPAWN_ATTEMPTS do
		local ok, err = pcall(function()
			player:LoadCharacterWithHumanoidDescriptionAsync(descriptionFor(body))
		end)
		if ok or player.Parent ~= Players then
			loaded = ok
			break
		end
		warn(`[Avatar] spawn failed for {player.Name} (attempt {attempt}): {err}`)
		task.wait(attempt * 2)
	end
	spawning[player] = nil
	if not loaded then
		return
	end
	local character = player.Character
	if character == nil then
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

local function onPlayerAdded(player: Player)
	local data = PlayerData.whenLoaded(player)
	if data == nil then
		return
	end
	if data.Avatar.Body == "Boy" or data.Avatar.Body == "Girl" then
		player:SetAttribute("Body", data.Avatar.Body)
		spawnCharacter(player, nil)
	else
		Net.fire("Avatar.PickBody", player)
	end
	player:GetAttributeChangedSignal("Affinity"):Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 then
			dress(player, character)
		end
	end)
end

local function onChooseBody(player: Player, body: string)
	local data = PlayerData.get(player)
	if data == nil or data.Avatar.Body == body then
		return
	end
	local character = player.Character
	if data.Avatar.Body ~= "" then
		if not TEST_MODE or player:GetAttribute("InCombat") == true then
			return
		end
	end
	data.Avatar.Body = body
	player:SetAttribute("Body", body)
	spawnCharacter(player, if character then character:GetPivot() else nil)
end

function Avatar.start()
	Players.CharacterAutoLoads = false
	Net.declare("Avatar.PickBody")
	Net.on("Avatar.ChooseBody", {
		check = function(_player, body)
			return body == "Boy" or body == "Girl"
		end,
		perSecond = 1,
	}, onChooseBody)
	task.spawn(descriptionFor, "Boy")
	task.spawn(descriptionFor, "Girl")
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		spawning[player] = nil
	end)
end

return Avatar
