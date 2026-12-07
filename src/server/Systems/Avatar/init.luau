--!strict
-- Avatar system: players never use their own avatar. On first ever join they pick a boy or girl default human
-- (saved). Every affinity has a full generated model per body in ServerStorage.AffinityModels ("<Id>_<Body>",
-- built in the place, not in git: see tools/models/README.md); its 15 body parts replace the character's, plus
-- the family's extra meshes (wings, halos...) from ServerStorage.AffinityExtras. An affinity without a model falls
-- back to the default body plus the welded-part look from Looks.luau. An affinity with a toon look (ToonLooks.luau)
-- wears that instead: the blocky Roblox body, classic head and face, classic clothing and mesh accessories.
-- Changing affinity re-dresses the living character in place (no respawn, no free heal).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Affinities = require(ReplicatedStorage.Shared.Affinity.Affinities)
local Looks = require(ReplicatedStorage.Shared.Affinity.Looks)
local ToonLooks = require(ReplicatedStorage.Shared.Affinity.ToonLooks)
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
local STASHED = { Accessory = true, Shirt = true, Pants = true, ShirtGraphic = true } -- hidden under a toon look
local TOON_HEAD_SIZE = Vector3.new(1.45, 1.2, 1.2) -- classic block head, with its mesh scaled 1.25

local BODY_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
-- joints and collision helpers inside a generated model; the character keeps its own
local JOINT_CLASSES = { "Motor6D", "AnimationConstraint", "BallSocketConstraint", "NoCollisionConstraint" }

local baseDescriptions: { [string]: HumanoidDescription } = {}
local baseBodies: { [string]: Model } = {} -- the default body per Body, to put back when a model is missing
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

local function modelFor(id: string, body: string): Instance?
	local folder = ServerStorage:FindFirstChild("AffinityModels")
	return folder and folder:FindFirstChild(`{id}_{body}`)
end

local function baseBody(body: string): Model?
	local cached = baseBodies[body]
	if cached then
		return cached
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(descriptionFor(body), Enum.HumanoidRigType.R15)
	end)
	if ok and model then
		baseBodies[body] = model
		return model
	end
	warn(`[Avatar] default {body} body failed: {model}`)
	return nil
end

-- A humanoid's own RequiresNeck, read once before the first swap, and the latest swap on it. A second swap inside
-- the 0.5 s below would otherwise read the `false` the first one set and "restore" that for good.
local neckOriginal: { [Humanoid]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local neckSwap: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Replaces the character's 15 body parts with the ones in `source`. The neck check is off meanwhile, because
-- swapping the Head briefly breaks the neck joint and would kill the character.
local function swapBody(character: Model, source: Instance): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return false
	end
	if neckOriginal[humanoid] == nil then
		neckOriginal[humanoid] = humanoid.RequiresNeck
	end
	local swap = (neckSwap[humanoid] or 0) + 1
	neckSwap[humanoid] = swap
	humanoid.RequiresNeck = false
	local swapped = 0
	for _, name in BODY_PARTS do
		local part = source:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local copy = part:Clone()
			copy.Anchored = false -- stored models (tools/models/build.luau) are anchored; an anchored limb pins the character
			for _, child in copy:GetDescendants() do
				if table.find(JOINT_CLASSES, child.ClassName) then
					child:Destroy()
				end
			end
			if humanoid:ReplaceBodyPartR15((Enum.BodyPartR15 :: any)[name], copy) then
				swapped += 1
			end
		end
	end
	task.delay(0.5, function()
		if humanoid.Parent and neckSwap[humanoid] == swap then -- only the latest swap turns the check back on
			humanoid.RequiresNeck = neckOriginal[humanoid]
		end
	end)
	return swapped == #BODY_PARTS
end

-- The blocky Roblox body for toon looks: 15 parts from a default (all ids 0) description, with the head swapped for
-- the classic block head (Part + head mesh), so a face decal shows as on old Roblox avatars. Built once.
local toonBody: Folder? = nil
local function toonBase(): Folder?
	if toonBody then
		return toonBody
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok or model == nil then
		warn(`[Avatar] blocky body failed: {model}`)
		return nil
	end
	local folder = Instance.new("Folder")
	for _, name in BODY_PARTS do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part:Clone().Parent = folder
		end
	end
	local oldHead = folder:FindFirstChild("Head")
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = TOON_HEAD_SIZE
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	if oldHead then
		for _, child in oldHead:GetChildren() do
			if child:IsA("Attachment") then
				child:Clone().Parent = head
			end
		end
		oldHead:Destroy()
	end
	head.Parent = folder
	model:Destroy()
	toonBody = folder
	return folder
end

local function toonAccessory(spec: ToonLooks.Accessory): Accessory
	local accessory = Instance.new("Accessory")
	accessory.Name = `Toon{spec.name}`
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Massless = true
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = spec.mesh
	mesh.TextureId = spec.texture
	mesh.Scale = spec.scale
	if spec.tint then
		mesh.VertexColor = spec.tint
	end
	mesh.Parent = handle
	local attachment = Instance.new("Attachment")
	attachment.Name = spec.attachment
	attachment.CFrame = spec.offset:Inverse() -- the handle attachment meets the body attachment
	attachment.Parent = handle
	handle.Parent = accessory
	return accessory
end

-- A toon look replaces the character's own clothes and accessories. Leaving it puts the default body's back
-- (copied from baseBody, so nothing has to be kept on the character meanwhile).
local function clearOutfit(character: Model)
	for _, child: Instance in character:GetChildren() do
		if STASHED[child.ClassName] then
			child:Destroy()
		end
	end
end

local function restoreOutfit(character: Model, body: string)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local base = baseBody(body)
	if humanoid == nil or base == nil then
		return
	end
	for _, child: Instance in base:GetChildren() do
		if child:IsA("Accessory") then
			local copy = child:Clone()
			for _, joint in copy:GetDescendants() do
				if joint:IsA("JointInstance") or joint:IsA("RigidConstraint") then
					joint:Destroy() -- still points at the base model; AddAccessory makes a new one
				end
			end
			humanoid:AddAccessory(copy)
		elseif STASHED[child.ClassName] then
			child:Clone().Parent = character
		end
	end
end

local function clearToon(character: Model)
	for _, child in character:GetDescendants() do
		if child:GetAttribute("Toon") then
			child:Destroy()
		end
	end
end

local function removeToon(character: Model, body: string)
	clearToon(character)
	restoreOutfit(character, body)
	character:SetAttribute("ToonLook", nil)
end

-- Dresses the character in a complete toon look. Returns false if the blocky body could not be built.
local function wearToon(character: Model, look: ToonLooks.ToonLook, name: string): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local base = toonBase()
	if humanoid == nil or base == nil then
		return false
	end
	clearToon(character)
	clearOutfit(character)
	swapBody(character, base)
	paint(character, { "Head" }, look.head)
	paint(character, SHIRT_PARTS, look.arms)
	paint(character, { "UpperTorso", "LowerTorso" }, look.torso)
	paint(character, { "LeftHand", "RightHand" }, look.arms)
	paint(
		character,
		{ "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot" },
		look.legs
	)
	local head = character:FindFirstChild("Head")
	if head then
		local face = Instance.new("Decal")
		face.Name = "face"
		face.Face = Enum.NormalId.Front
		face.Texture = look.face
		face:SetAttribute("Toon", true)
		face.Parent = head
	end
	local shirt = Instance.new("Shirt")
	shirt.ShirtTemplate = look.shirt
	shirt:SetAttribute("Toon", true)
	shirt.Parent = character
	local pants = Instance.new("Pants")
	pants.PantsTemplate = look.pants
	pants:SetAttribute("Toon", true)
	pants.Parent = character
	for _, spec in look.accessories do
		local accessory = toonAccessory(spec)
		accessory:SetAttribute("Toon", true)
		humanoid:AddAccessory(accessory)
	end
	character:SetAttribute("ToonLook", name)
	return true
end

-- Extra meshes from ServerStorage.AffinityExtras: the model's "Extras" attribute ("Family.Piece,...") when set,
-- otherwise every piece of the family marked Default.
local function extrasFor(model: Instance, family: string): { BasePart }
	local root = ServerStorage:FindFirstChild("AffinityExtras")
	local pieces: { BasePart } = {}
	if root == nil then
		return pieces
	end
	local listed = model:GetAttribute("Extras")
	if type(listed) == "string" then
		for _, path in string.split(listed, ",") do
			local familyName, pieceName = string.match(path, "^%s*([%w_]+)%.([%w_]+)%s*$")
			local folder = familyName and root:FindFirstChild(familyName)
			local piece = folder and pieceName and folder:FindFirstChild(pieceName)
			if piece and piece:IsA("BasePart") then
				table.insert(pieces, piece)
			end
		end
		return pieces
	end
	local folder = root:FindFirstChild(family)
	if folder then
		for _, piece in folder:GetChildren() do
			if piece:IsA("BasePart") and piece:GetAttribute("Default") == true then
				table.insert(pieces, piece)
			end
		end
	end
	return pieces
end

local function attachExtra(character: Model, folder: Model, piece: BasePart)
	local attach = piece:GetAttribute("Attach")
	local offset = piece:GetAttribute("Offset")
	local bodyPart = if type(attach) == "string" then character:FindFirstChild(attach) else nil
	if bodyPart == nil or not bodyPart:IsA("BasePart") or typeof(offset) ~= "CFrame" then
		return
	end
	local copy = piece:Clone()
	copy.Anchored = false
	copy.Massless = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.CFrame = bodyPart.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = bodyPart
	weld.Part1 = copy
	weld.Parent = copy
	copy.Parent = folder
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

	local old = character:FindFirstChild("AffinityLook")
	if old then
		old:Destroy()
	end
	local toon = if affinity and type(body) == "string" then (ToonLooks[affinity.id] or {})[body] else nil
	if affinity and toon and wearToon(character, toon, `{affinity.id}_{body}`) then
		character:SetAttribute("AffinityModel", `toon:{affinity.id}_{body}`)
		return
	end
	if character:GetAttribute("ToonLook") ~= nil and type(body) == "string" then
		removeToon(character, body)
	end
	local model = if affinity and type(body) == "string" then modelFor(affinity.id, body) else nil
	if affinity and model and swapBody(character, model) then
		character:SetAttribute("AffinityModel", model.Name)
		local folder = Instance.new("Model")
		folder.Name = "AffinityLook"
		for _, piece in extrasFor(model, affinity.family) do
			attachExtra(character, folder, piece)
		end
		folder.Parent = character
		return
	end
	if character:GetAttribute("AffinityModel") ~= nil and type(body) == "string" then
		-- the last affinity had a model and this one has none: put the default body back first
		local base = baseBody(body)
		if base then
			swapBody(character, base)
		end
	end
	character:SetAttribute("AffinityModel", nil)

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
