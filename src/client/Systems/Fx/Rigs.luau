--!strict
-- Jointed bodies for summons, built in code from local parts: an R15 joint layout (the names Moves looks for), so
-- summons act with the same IK poses as players. The root is anchored and placed each frame; the limbs hang off
-- Motor6Ds. Decoration only: nothing collides or can be hit.

local Rigs = {}

local BONE = Color3.fromRGB(226, 220, 200)
local DARK_BONE = Color3.fromRGB(150, 140, 120)
Rigs.HIP_HEIGHT = 3.1 -- studs from the ground to the root's centre, at scale 1

-- part name -> size, and the joint that hangs it: parent part, joint name, C0 (in the parent), C1 (in this part)
type Piece = { size: Vector3, parent: string?, joint: string?, c0: Vector3?, c1: Vector3? }
local LAYOUT: { [string]: Piece } = {
	HumanoidRootPart = { size = Vector3.new(2, 2, 1) },
	LowerTorso = {
		size = Vector3.new(1.1, 0.35, 0.5),
		parent = "HumanoidRootPart",
		joint = "Root",
		c0 = Vector3.new(0, -0.6, 0),
		c1 = Vector3.zero,
	},
	UpperTorso = {
		size = Vector3.new(1.4, 1.2, 0.7),
		parent = "LowerTorso",
		joint = "Waist",
		c0 = Vector3.new(0, 0.2, 0),
		c1 = Vector3.new(0, -0.75, 0),
	},
	Head = {
		size = Vector3.new(1.15, 1.15, 1.15),
		parent = "UpperTorso",
		joint = "Neck",
		c0 = Vector3.new(0, 0.7, 0),
		c1 = Vector3.new(0, -0.55, 0),
	},
	RightUpperArm = {
		size = Vector3.new(0.3, 1.15, 0.3),
		parent = "UpperTorso",
		joint = "RightShoulder",
		c0 = Vector3.new(0.95, 0.45, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	RightLowerArm = {
		size = Vector3.new(0.25, 1.1, 0.25),
		parent = "RightUpperArm",
		joint = "RightElbow",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	RightHand = {
		size = Vector3.new(0.45, 0.45, 0.3),
		parent = "RightLowerArm",
		joint = "RightWrist",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.15, 0),
	},
	LeftUpperArm = {
		size = Vector3.new(0.3, 1.15, 0.3),
		parent = "UpperTorso",
		joint = "LeftShoulder",
		c0 = Vector3.new(-0.95, 0.45, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	LeftLowerArm = {
		size = Vector3.new(0.25, 1.1, 0.25),
		parent = "LeftUpperArm",
		joint = "LeftElbow",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	LeftHand = {
		size = Vector3.new(0.45, 0.45, 0.3),
		parent = "LeftLowerArm",
		joint = "LeftWrist",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.15, 0),
	},
	RightUpperLeg = {
		size = Vector3.new(0.32, 1.15, 0.32),
		parent = "LowerTorso",
		joint = "RightHip",
		c0 = Vector3.new(0.4, -0.15, 0),
		c1 = Vector3.new(0, 0.55, 0),
	},
	RightLowerLeg = {
		size = Vector3.new(0.28, 1.1, 0.28),
		parent = "RightUpperLeg",
		joint = "RightKnee",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	RightFoot = {
		size = Vector3.new(0.4, 0.2, 0.7),
		parent = "RightLowerLeg",
		joint = "RightAnkle",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.05, -0.15),
	},
	LeftUpperLeg = {
		size = Vector3.new(0.32, 1.15, 0.32),
		parent = "LowerTorso",
		joint = "LeftHip",
		c0 = Vector3.new(-0.4, -0.15, 0),
		c1 = Vector3.new(0, 0.55, 0),
	},
	LeftLowerLeg = {
		size = Vector3.new(0.28, 1.1, 0.28),
		parent = "LeftUpperLeg",
		joint = "LeftKnee",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.5, 0),
	},
	LeftFoot = {
		size = Vector3.new(0.4, 0.2, 0.7),
		parent = "LeftLowerLeg",
		joint = "LeftAnkle",
		c0 = Vector3.new(0, -0.55, 0),
		c1 = Vector3.new(0, 0.05, -0.15),
	},
}
-- build order: every parent before its children
local ORDER = {
	"HumanoidRootPart",
	"LowerTorso",
	"UpperTorso",
	"Head",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
}

local function part(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local made = Instance.new("Part")
	made.Name = name
	made.Size = size
	made.Color = color
	made.Material = Enum.Material.SmoothPlastic
	made.CanCollide = false
	made.CanQuery = false
	made.CanTouch = false
	made.CastShadow = true
	made.Massless = true
	made.Parent = parent
	return made
end

-- A piece of decoration welded onto a body part (ribs, eye glow, jaw).
local function stick(
	onto: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	neon: boolean?
)
	local grown = onto:GetAttribute("Scale")
	local grow = if type(grown) == "number" then grown else 1
	size *= grow
	offset = offset.Rotation + offset.Position * grow
	local piece = part("Bit", size, color, onto)
	piece.Shape = shape or Enum.PartType.Block
	piece.CastShadow = false
	if neon then
		piece.Material = Enum.Material.Neon
	end
	piece.CFrame = onto.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.C0 = onto, piece, offset
	weld.Parent = piece
end

--[[
	A skeleton warrior: skull with lit eye sockets, ribcage, bone limbs. `glow` is its domain colour.
	`scale` grows every part and joint (1 = player-sized). Returns the model (parented to `parent`) and its
	anchored root.
]]
function Rigs.skeleton(glow: Color3, parent: Instance, scale: number): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "SkeletonRig"
	local parts: { [string]: Part } = {}
	for _, name in ORDER do
		local piece = LAYOUT[name]
		local made = part(name, piece.size * scale, BONE, model)
		made:SetAttribute("Scale", scale)
		parts[name] = made
		if name == "HumanoidRootPart" then
			made.Transparency = 1
			made.Anchored = true
			model.PrimaryPart = made
		elseif name == "UpperTorso" or name == "LowerTorso" then
			made.Transparency = 1 -- drawn as ribs and pelvis below
		end
		if piece.parent and piece.joint then
			local joint = Instance.new("Motor6D")
			joint.Name = piece.joint
			joint.Part0 = parts[piece.parent]
			joint.Part1 = made
			joint.C0 = CFrame.new((piece.c0 :: Vector3) * scale)
			joint.C1 = CFrame.new((piece.c1 :: Vector3) * scale)
			joint.Parent = made
		end
	end
	-- the skull: a ball with two lit sockets and a jaw
	local head = parts.Head
	head.Shape = Enum.PartType.Ball
	for _, side in { -1, 1 } do
		stick(head, Vector3.one * 0.3, CFrame.new(0.24 * side, 0.08, -0.45), glow, Enum.PartType.Ball, true)
	end
	stick(head, Vector3.new(0.7, 0.25, 0.5), CFrame.new(0, -0.5, -0.2), DARK_BONE)
	-- ribs round a spine, and a pelvis
	local chest = parts.UpperTorso
	stick(chest, Vector3.new(0.25, 1.3, 0.25), CFrame.new(0, -0.05, 0.2), DARK_BONE)
	for rib = 0, 3 do
		stick(chest, Vector3.new(1.35 - rib * 0.15, 0.16, 0.65), CFrame.new(0, 0.4 - rib * 0.28, 0), BONE)
	end
	stick(chest, Vector3.new(1.5, 0.22, 0.4), CFrame.new(0, 0.55, 0), BONE) -- collarbones
	stick(parts.LowerTorso, Vector3.new(1.1, 0.35, 0.5), CFrame.new(), BONE)
	-- a faint glow in the chest: the soul that animates it
	stick(chest, Vector3.one * 0.35, CFrame.new(0, 0.1, 0), glow, Enum.PartType.Ball, true)
	model.Parent = parent
	return model, parts.HumanoidRootPart
end

return Rigs
