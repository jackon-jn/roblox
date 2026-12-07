--!strict
-- Complete toon looks for affinities, on Roblox's own blocky body: a classic block head with a face decal, classic
-- Shirt and Pants templates, body colours, and mesh accessories. Pure data; the server Avatar system applies it.
-- Keyed by affinity id, then body ("Boy" / "Girl"). A missing entry keeps the older looks.
--
-- Art sources: shirt, pants and face are drawn by tools/looks/demon.py; meshes are Studio generate_mesh output.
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
			shirt = "rbxassetid://140460447144183",
			pants = "rbxassetid://99036726145183",
			face = "rbxassetid://115777664087857",
			accessories = {
				{
					name = "Horns",
					mesh = "rbxassetid://81244205929098",
					texture = "rbxassetid://99164491513089",
					scale = V(1.882, 1.045, 1.517),
					attachment = "HatAttachment",
					offset = CFrame.new(0, 0.85, 0.1),
				},
				{
					name = "Hair",
					mesh = "rbxassetid://79407710979187",
					texture = "rbxassetid://130550174443534",
					scale = V(1.18, 0.975, 1.296),
					attachment = "HairAttachment",
					offset = CFrame.new(0, -0.3, 0.12),
				},
				{
					name = "Cape",
					mesh = "rbxassetid://101514400943786",
					texture = "rbxassetid://96442538572791",
					scale = V(4.754, 4.803, 1.25),
					attachment = "BodyBackAttachment",
					offset = CFrame.new(0, -0.95, 0.2) * CFrame.Angles(0, math.pi, 0),
					tint = V(0.72, 0.42, 0.5),
				},
				{
					name = "Tail",
					mesh = "rbxassetid://134740968483170",
					texture = "rbxassetid://74450603045994",
					scale = V(1.375, 1.401, 1.385),
					attachment = "WaistBackAttachment",
					offset = CFrame.new(0, -0.35, 0.75) * CFrame.Angles(0, math.pi / 2, 0),
				},
			},
		},
	},
}

return looks
