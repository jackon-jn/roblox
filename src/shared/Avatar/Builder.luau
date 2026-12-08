--!strict
-- Dresses a character (or a preview copy of one) in a player's look plus their affinity signature, from the kit in
-- ReplicatedStorage.CharacterKit (installed by tools/looks/install_kit.luau):
--   Body/<Part>            15 untextured blocky MeshParts (the server swaps these in once; see Avatar)
--   Outfits/<id>/<Part>    SurfaceAppearance layers (Overlay: the part's Color, i.e. the skin, shows through)
--   Pieces/<Name>          untextured MeshParts with Attach (body part name) and Offset (CFrame) attributes
-- Skin is the body parts' Color, tinted by the signature; the face and eye overlays are Decals on the head front.
-- Works the same on the server and on a client-side preview clone. Never touches health, energy or position.

local Options = require(script.Parent.Options)
local Signatures = require(script.Parent.Signatures)

local Builder = {}

local SKIN_ONLY = { Head = true, LeftHand = true, RightHand = true }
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
Builder.BODY_PARTS = BODY_PARTS

local function decal(head: BasePart, name: string, texture: string)
	local existing = head:FindFirstChild(name)
	if texture == "" then
		if existing then
			existing:Destroy()
		end
		return
	end
	local d: Decal
	if existing and existing:IsA("Decal") then
		d = existing
	else
		d = Instance.new("Decal")
		d.Name = name
		d.Face = Enum.NormalId.Front
		d.Parent = head
	end
	d.Texture = texture
	d.ZIndex = if name == "Eyes" then 2 else 1
end

local function attach(character: Model, folder: Model, template: BasePart, colour: Color3)
	local partName = template:GetAttribute("Attach")
	local offset = template:GetAttribute("Offset")
	local bodyPart = if type(partName) == "string" then character:FindFirstChild(partName) else nil
	if bodyPart == nil or not bodyPart:IsA("BasePart") or typeof(offset) ~= "CFrame" then
		return
	end
	local piece = template:Clone()
	piece.Anchored = false
	piece.Massless = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.Color = colour
	piece.CFrame = bodyPart.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = bodyPart
	weld.Part1 = piece
	weld.Parent = piece
	piece.Parent = folder
end

--[[
	Applies `look` and the signature of `affinityId` to `character`, whose body parts are already the kit's.
	Re-applying replaces the previous layers, so it can run on every change.
]]
function Builder.apply(character: Model, look: Options.Look, affinityId: string?, kit: Instance)
	local signature = Signatures.forAffinity(affinityId or "Unbound")
	local skin = Signatures.tinted(Options.SKIN[look.Skin] or Options.SKIN[1], signature.tint)
	local outfits = kit:FindFirstChild("Outfits")
	local outfit = outfits and outfits:FindFirstChild(look.Outfit)
	for _, name in BODY_PARTS do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = skin
			local old = part:FindFirstChild("OutfitLayer")
			if old then
				old:Destroy()
			end
			local layer = if outfit and not SKIN_ONLY[name] then outfit:FindFirstChild(name) else nil
			if layer then
				local copy = layer:Clone()
				copy.Name = "OutfitLayer"
				copy.Parent = part
			end
		end
	end
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local default = head:FindFirstChild("face") -- the Roblox default face, if the body still has one
		if default then
			default:Destroy()
		end
		decal(head, "Face", Options.FACES[look.Body] and Options.FACES[look.Body][look.Face] or "")
		decal(head, "Eyes", if signature.eyes then Signatures.EYES[signature.eyes] or "" else "")
	end
	local old = character:FindFirstChild("Look")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Model")
	folder.Name = "Look"
	local pieces = kit:FindFirstChild("Pieces")
	if pieces then
		local hair = pieces:FindFirstChild("Hair_" .. (Options.HAIR_STYLES[look.Hair] or ""))
		if hair and hair:IsA("BasePart") then
			attach(character, folder, hair, Options.HAIR_COLORS[look.HairColor] or Options.HAIR_COLORS[1])
		end
		for _, entry in signature.pieces do
			local template = pieces:FindFirstChild(entry[1] :: string)
			if template and template:IsA("BasePart") then
				attach(character, folder, template, entry[2] :: Color3)
			end
		end
	end
	folder.Parent = character
end

return Builder
