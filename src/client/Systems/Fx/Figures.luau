--!strict
-- Bodies for summons, built from a few plain local parts: the server's summon is a bare block or ball, hidden
-- on this client (EntityFx), and one of these stands in its place and follows it. Sizes are in studs for the
-- usual 2.4-stud summon, whose centre is 1.7 studs above the ground. Decoration only: nothing collides.

local Figures = {}

export type Figure = { pieces: { { part: Part, offset: CFrame } }, hover: boolean }

type Maker = (shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?) -> ()

local BONE = Color3.fromRGB(226, 220, 200)
local IRON = Color3.fromRGB(88, 92, 104)
local DARK = Color3.fromRGB(45, 45, 52)
local LEAF = Color3.fromRGB(70, 140, 60)
local NEON = Enum.Material.Neon
local BALL, BLOCK, ROD = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder -- a rod lies along X
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- stands a rod up

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- `glow` is the summon's domain colour: eyes, lenses and buds are lit with it.
local BUILDERS: { [string]: (add: Maker, glow: Color3) -> boolean } = {}

-- Raise Skeleton: a skull over ribs, thin limbs, and two crossed bones at its feet.
function BUILDERS.Skeleton(add, glow)
	add(BALL, Vector3.one * 1.3, at(0, 1.5, 0), BONE)
	add(BLOCK, Vector3.new(0.8, 0.35, 0.7), at(0, 0.85, -0.1), BONE)
	for _, side in { -1, 1 } do
		add(BALL, Vector3.one * 0.32, at(0.28 * side, 1.6, -0.52), glow, NEON)
		add(BLOCK, Vector3.new(0.22, 1.3, 0.22), at(0.95 * side, 0, 0) * CFrame.Angles(0, 0, 0.18 * side), BONE)
		add(BLOCK, Vector3.new(0.25, 1.3, 0.25), at(0.35 * side, -1.05, 0), BONE)
		add(ROD, Vector3.new(1.5, 0.22, 0.22), at(0, -1.58, 0.7) * CFrame.Angles(0, 0.7 * side, 0), BONE)
	end
	add(BLOCK, Vector3.new(0.25, 1.4, 0.25), at(0, 0, 0.1), BONE)
	for rib = 0, 2 do
		add(BLOCK, Vector3.new(1.5 - rib * 0.2, 0.18, 0.7), at(0, 0.5 - rib * 0.38, 0), BONE)
	end
	return false
end

-- Any other melee summon: a squat fighter in its domain's colour.
function BUILDERS.Golem(add, glow)
	local body = glow:Lerp(DARK, 0.45)
	add(BLOCK, Vector3.new(1.7, 1.5, 1), at(0, 0.1, 0), body)
	add(BALL, Vector3.one * 0.95, at(0, 1.3, 0), body)
	for _, side in { -1, 1 } do
		add(BALL, Vector3.one * 0.25, at(0.22 * side, 1.38, -0.4), glow, NEON)
		add(BLOCK, Vector3.new(0.55, 1.6, 0.55), at(1.15 * side, -0.05, 0), body)
		add(BLOCK, Vector3.new(0.6, 1.05, 0.6), at(0.45 * side, -1.17, 0), body)
	end
	return false
end

-- Sentry: a gun on a tripod with a lit lens.
function BUILDERS.Turret(add, glow)
	for leg = 0, 2 do
		local turn = CFrame.Angles(0, leg * 2 * math.pi / 3, 0)
		add(ROD, Vector3.new(2, 0.2, 0.2), turn * at(0.62, -0.9, 0) * CFrame.Angles(0, 0, math.rad(-52)), IRON)
	end
	add(BLOCK, Vector3.new(1.1, 0.8, 1.4), at(0, 0.3, 0), IRON, Enum.Material.Metal)
	add(
		ROD,
		Vector3.new(1.5, 0.34, 0.34),
		at(0, 0.35, -1.2) * CFrame.Angles(0, math.pi / 2, 0),
		DARK,
		Enum.Material.Metal
	)
	add(BALL, Vector3.one * 0.5, at(0, 0.85, -0.25), glow, NEON)
	add(BALL, Vector3.one * 0.3, at(0, 0.35, -1.95), glow, NEON)
	return false
end

-- Grove Guardian: a bulb on a stalk over four leaves, with a lit bud.
function BUILDERS.Plant(add, glow)
	add(ROD, Vector3.new(1.5, 0.35, 0.35), at(0, -0.95, 0) * UPRIGHT, LEAF)
	add(BALL, Vector3.new(1.5, 1.7, 1.5), at(0, 0.35, 0), LEAF:Lerp(glow, 0.25))
	add(BALL, Vector3.one * 0.6, at(0, 1.25, 0), glow, NEON)
	for leaf = 0, 3 do
		local turn = CFrame.Angles(0, leaf * math.pi / 2 + 0.4, 0)
		add(BLOCK, Vector3.new(1.5, 0.1, 0.75), turn * at(0.85, -1.4, 0) * CFrame.Angles(0, 0, math.rad(22)), LEAF)
	end
	return false
end

-- Ranged, shield and repair summons: a floating eye inside a lit ring.
function BUILDERS.Drone(add, glow)
	add(BALL, Vector3.one * 1.25, at(0, 0, 0), IRON, Enum.Material.Metal)
	add(BALL, Vector3.one * 0.55, at(0, 0, -0.5), glow, NEON)
	add(ROD, Vector3.new(0.14, 2.3, 2.3), at(0, 0, 0) * UPRIGHT, glow, NEON)
	for _, side in { -1, 1 } do
		add(BLOCK, Vector3.new(0.9, 0.1, 0.6), at(1.05 * side, 0.35, 0.1) * CFrame.Angles(0, 0, 0.5 * side), DARK)
	end
	return true -- it bobs
end

-- Builds the figure under `parent`. `scale` is the summon's size over the usual 2.4 studs.
function Figures.build(kind: string, glow: Color3, scale: number, parent: Instance): Figure
	local pieces = {}
	local function add(shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?)
		local part = Instance.new("Part")
		part.Shape = shape
		part.Size = size * scale
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = parent
		table.insert(pieces, { part = part, offset = offset.Rotation + offset.Position * scale })
	end
	local hover = (BUILDERS[kind] or BUILDERS.Drone)(add, glow)
	return { pieces = pieces, hover = hover }
end

-- Moves the figure to where its summon is; call once per frame.
function Figures.place(figure: Figure, cframe: CFrame)
	if figure.hover then
		cframe += Vector3.new(0, math.sin(os.clock() * 3) * 0.25, 0)
	end
	for _, piece in figure.pieces do
		piece.part.CFrame = cframe * piece.offset
	end
end

return Figures
