--!strict
-- Complete toon looks for affinities, on Roblox's own blocky body: a classic block head with a face decal, classic
-- Shirt and Pants templates, body colours, and mesh accessories. Pure data; the server Avatar system applies it.
-- Keyed by affinity id, then body ("Boy" / "Girl"). A missing entry keeps the older looks.
--
-- Art sources: shirt, pants and face are drawn by tools/looks/demon.py; meshes are built in Blender by art/demon/build.py.
-- All assets are on omivie's account for now (re-upload to the group later).
-- Accessory `offset` places the mesh relative to the body attachment named in `attachment` (character front is -Z).

export type Accessory = {
	name: string,
	mesh: string,
	texture: string,
	scale: Vector3, -- SpecialMesh scale (mesh native size times this)
	attachment: string, -- a standard body attachment: HatAttachment, HairAttachment, BodyBackAttachment, ...
	offset: CFrame,
	tint: Vector3?, -- SpecialMesh VertexColor (multiplies the texture)
}

export type ToonLook = {
	head: Color3,
	torso: Color3,
	arms: Color3,
	legs: Color3,
	shirt: string,
	pants: string,
	face: string,
	accessories: { Accessory },
}

local rgb = Color3.fromRGB
local V = Vector3.new

local BLACK = rgb(27, 22, 30)

local looks: { [string]: { [string]: ToonLook } } = {
	-- Style reference: image 10 "Cartoony / Toon" in references/ideas/characters-and-outfits/character designs.png
	Demon = {
		Boy = {
			head = BLACK,
			torso = BLACK,
			arms = BLACK,
			legs = BLACK,
			shirt = "rbxassetid://135424894574302",
			pants = "rbxassetid://106069904029558",
			face = "rbxassetid://88437032087491",
			-- 3D pieces built in Blender by art/demon/build.py (offsets from its pieces.json), uploaded with tools/looks/upload.py
			accessories = {
				{
					name = "Horns",
					mesh = "rbxassetid://118269133716739",
					texture = "rbxassetid://78785045185826",
					scale = V(1, 1, 1),
					attachment = "HatAttachment",
					offset = CFrame.new(-0, 0.3284, 0.0646),
				},
				{
					name = "Hair",
					mesh = "rbxassetid://87798407061558",
					texture = "rbxassetid://72757112600222",
					scale = V(1, 1, 1),
					attachment = "HairAttachment",
					offset = CFrame.new(0.0547, -0.4133, 0.3281),
				},
				{
					name = "PauldronRight",
					mesh = "rbxassetid://104938233195665",
					texture = "rbxassetid://118188465113303",
					scale = V(1, 1, 1),
					attachment = "RightShoulderAttachment",
					offset = CFrame.new(0.038, 0.4702, 0),
				},
				{
					name = "PauldronLeft",
					mesh = "rbxassetid://136438735056835",
					texture = "rbxassetid://120060768766946",
					scale = V(1, 1, 1),
					attachment = "LeftShoulderAttachment",
					offset = CFrame.new(-0.038, -0.126, 0),
				},
				{
					name = "Cape",
					mesh = "rbxassetid://105782668161739",
					texture = "rbxassetid://98377617740370",
					scale = V(1, 1, 1),
					attachment = "BodyBackAttachment",
					offset = CFrame.new(-0.0117, -0.9031, 0.4592),
				},
				{
					name = "Belt",
					mesh = "rbxassetid://117876303730816",
					texture = "rbxassetid://77537029883497",
					scale = V(1, 1, 1),
					attachment = "WaistCenterAttachment",
					offset = CFrame.new(-0, -0.3395, -0.045),
				},
				{
					name = "CuffRight",
					mesh = "rbxassetid://131892820337737",
					texture = "rbxassetid://106074066213778",
					scale = V(1, 1, 1),
					attachment = "RightFootAttachment",
					offset = CFrame.new(0.019, 0.524, 0.05),
				},
				{
					name = "CuffLeft",
					mesh = "rbxassetid://136341445693582",
					texture = "rbxassetid://72365879208478",
					scale = V(1, 1, 1),
					attachment = "LeftFootAttachment",
					offset = CFrame.new(-0.019, 0.524, 0.05),
				},
			},
		},
	},
}

return looks
