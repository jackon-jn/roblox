--!strict
-- Solid effect shapes: shockwave rings, slash crescents, fire twisters, spikes, domes and glowing balls. Each is
-- a pooled local Part under the camera with a SpecialMesh whose Scale, transparency, spin and drift are driven
-- here every frame over its life (no TweenService objects). These carry an effect's silhouette, which
-- particles alone cannot hold from every angle. Local and cosmetic only.

local Pool = require(script.Parent.Pool)

local Shapes = {}

local MAX_SHAPES = 60

-- Uploaded VFX meshes (art/vfx/meshes, built by art/vfx/meshes.py; sizes in its README), largest side about
-- 1 stud at Scale 1. A mesh kind without an id is not drawn (Shapes.play returns nil): primitives still are.
-- Mesh kinds and their files: ring = shock_ring, halo = shock_ring_tilted, crescent, twister, spike,
-- cone = cone_blast, dome. NATIVE is each mesh's size in studs at Scale 1, measured in Studio after upload, so
-- `from` / `to` below are always in studs.
local MESH: { [string]: string } = {
	ring = "rbxassetid://79451983848268",
	halo = "rbxassetid://98712043393029",
	crescent = "rbxassetid://87646519889797",
	twister = "rbxassetid://70942929794001",
	spike = "rbxassetid://81025387822044",
	cone = "rbxassetid://91834167737060",
	dome = "rbxassetid://73025858241142",
}
local NATIVE: { [string]: Vector3 } = {
	ring = Vector3.new(1.01, 0.254, 1.01),
	halo = Vector3.new(1, 0.044, 1),
	crescent = Vector3.new(0.966, 0.096, 0.371),
	twister = Vector3.new(0.319, 1.001, 0.305),
	spike = Vector3.new(0.413, 1, 0.358),
	cone = Vector3.new(0.918, 0.874, 1.012),
	dome = Vector3.new(1.063, 0.597, 0.978),
}

export type Kind = "ring" | "halo" | "crescent" | "twister" | "spike" | "cone" | "dome" | "ball" | "column" | "block"

local PRIMITIVE: { [string]: Enum.MeshType } = {
	ball = Enum.MeshType.Sphere,
	column = Enum.MeshType.Cylinder, -- upright: a SpecialMesh cylinder lies along X, so it is turned (TURN)
	block = Enum.MeshType.Brick,
}

export type Options = {
	cframe: CFrame,
	from: Vector3, -- size in studs at the start
	to: Vector3, -- size at the end of its life
	color: Color3,
	life: number,
	alpha: { number }?, -- transparency at start, (middle,) end; default 0, 1
	material: Enum.Material?, -- default Neon
	spin: number?, -- degrees per second about the shape's own up axis
	drift: Vector3?, -- studs per second
	ease: number?, -- how fast the size settles: 1 = linear, 3 (default) = fast start, slow finish
	base: boolean?, -- grows up from `cframe` (a column on the ground) instead of round it
}

type Live = {
	part: Part,
	mesh: SpecialMesh,
	kind: string,
	options: Options,
	age: number,
	base: CFrame,
}

-- a SpecialMesh cylinder runs along its X axis (its width is the smaller of Y and Z): turned to stand up
local TURN = CFrame.Angles(0, 0, math.pi / 2)

local free: { [string]: { Live } } = {}
local live: { Live } = {}

local function build(kind: string): Live
	local part = Pool.part("Shape")
	part.Size = Vector3.one
	part.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	local id = MESH[kind]
	if id then
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = id
	else
		mesh.MeshType = PRIMITIVE[kind]
	end
	mesh.Parent = part
	return { part = part, mesh = mesh, kind = kind, options = (nil :: any) :: Options, age = 0, base = CFrame.identity }
end

local NEAR_FADE = 3

local function alphaAt(points: { number }, t: number): number
	if #points == 1 then
		return points[1]
	end
	local span = t * (#points - 1)
	local index = math.clamp(math.floor(span) + 1, 1, #points - 1)
	return points[index] + (points[index + 1] - points[index]) * (span - (index - 1))
end

local function apply(shape: Live)
	local options = shape.options
	local t = math.clamp(shape.age / options.life, 0, 1)
	local settle = 1 - (1 - t) ^ (options.ease or 3)
	local scale = options.from:Lerp(options.to, settle)
	local column = shape.kind == "column"
	shape.mesh.Scale = if column
		then Vector3.new(scale.Y, scale.X, scale.Z)
		else scale / (NATIVE[shape.kind] or Vector3.one)
	local cframe = if options.base then shape.base * CFrame.new(0, scale.Y / 2, 0) else shape.base
	if options.drift then
		cframe = cframe + options.drift * shape.age
	end
	if options.spin then
		cframe *= CFrame.Angles(0, math.rad(options.spin) * shape.age, 0)
	end
	shape.part.CFrame = if column then cframe * TURN else cframe
	-- a shape the camera is inside (a move's shot passing through a pillar) would fill the screen with one flat
	-- colour: it fades out within NEAR_FADE studs of the eye
	local alpha = alphaAt(options.alpha or { 0, 1 }, t)
	local camera = workspace.CurrentCamera
	if camera then
		local eye = cframe:PointToObjectSpace(camera.CFrame.Position)
		local outside = Vector3.new(
			math.max(math.abs(eye.X) - scale.X / 2, 0),
			math.max(math.abs(eye.Y) - scale.Y / 2, 0),
			math.max(math.abs(eye.Z) - scale.Z / 2, 0)
		)
		local fade = 1 - math.clamp(outside.Magnitude / NEAR_FADE, 0, 1)
		alpha += (1 - alpha) * fade
	end
	shape.part.Transparency = alpha
end

-- True if this kind can draw (a primitive, or a mesh that has been uploaded).
function Shapes.has(kind: Kind): boolean
	return PRIMITIVE[kind] ~= nil or MESH[kind] ~= nil
end

-- Shows one shape for `options.life` seconds. Returns nil (and draws nothing) when the cap is reached or the
-- kind's mesh is not uploaded yet.
function Shapes.play(kind: Kind, options: Options): Part?
	if #live >= MAX_SHAPES or not Shapes.has(kind) then
		return nil
	end
	local folder = Pool.folder()
	local pooled = free[kind] and table.remove(free[kind])
	local shape = if pooled and pooled.part.Parent == folder then pooled else build(kind)
	shape.options = options
	shape.age = 0
	shape.base = options.cframe
	shape.part.Color = options.color
	shape.part.Material = options.material or Enum.Material.Neon
	apply(shape)
	table.insert(live, shape)
	return shape.part
end

function Shapes.step(dt: number)
	for index = #live, 1, -1 do
		local shape = live[index]
		shape.age += dt
		if shape.age >= shape.options.life or shape.part.Parent == nil then
			table.remove(live, index)
			shape.part.Transparency = 1
			local list = free[shape.kind] or {}
			free[shape.kind] = list
			table.insert(list, shape)
		else
			apply(shape)
		end
	end
end

return Shapes
