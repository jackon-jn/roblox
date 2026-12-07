--!strict
-- Character looks as data: boy/girl base bodies plus a look per affinity family and node, built from simple welded Parts.
--
-- Final look = bodies[Body] + families[family] (skipped when the node sets replaceFamily) + nodes[id].
-- Hybrids (family "Convergent") have no family look: their node look is complete on its own.
-- Later layers win for skin / shirt / pants / eyes / bodyTransparency (node over family over body).
--
-- Conventions the welding code must follow:
--   * `offset` is relative to the body part's CFrame. The character's FRONT is -Z, BACK is +Z, its RIGHT is +X.
--   * Wedge: thin edge at -Z, tall face at +Z, flat bottom. Cylinder: axis along X.
--   * `mirror = true` adds a second copy reflected left/right. With x, y, z, r00..r22 = offset:GetComponents():
--       CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
--     Exact for Block, Ball, Cylinder and Wedge (all symmetric in their own X); never used on CornerWedge.
--   * Budget: pieces (mirror = 2) + eyes (2) of body + family + node must stay <= PART_BUDGET.
-- The helpers below only build Piece tables; the returned module is plain data.

export type PartName =
	"Head"
	| "UpperTorso"
	| "LowerTorso"
	| "LeftUpperArm"
	| "RightUpperArm"
	| "LeftLowerArm"
	| "RightLowerArm"
	| "LeftHand"
	| "RightHand"
	| "LeftUpperLeg"
	| "RightUpperLeg"
	| "LeftLowerLeg"
	| "RightLowerLeg"
	| "LeftFoot"
	| "RightFoot"
export type Shape = "Block" | "Ball" | "Cylinder" | "Wedge" | "CornerWedge"
export type Material =
	"SmoothPlastic"
	| "Neon"
	| "Glass"
	| "ForceField"
	| "Metal"
	| "Fabric"
	| "Slate"
	| "Wood"
	| "Foil"

export type Piece = {
	part: PartName,
	shape: Shape,
	size: Vector3,
	offset: CFrame, -- relative to the body part's CFrame
	color: Color3,
	material: Material,
	transparency: number?,
	mirror: boolean?, -- also add a left/right mirrored copy; counts as 2 parts
}

export type Look = {
	pieces: { Piece },
	skin: Color3?, -- overrides skin colour
	shirt: Color3?, -- UpperTorso + arms colour (base bodies)
	pants: Color3?, -- LowerTorso + legs colour (base bodies)
	eyes: Color3?, -- glowing eye colour (two small Neon parts on the face)
	bodyTransparency: number?,
	replaceFamily: boolean?, -- node look replaces the family look instead of adding to it
}

local rgb = Color3.fromRGB
local V = Vector3.new
local at = CFrame.new

local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function P(
	part: PartName,
	shape: Shape,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Material,
	mirror: boolean?,
	transparency: number?
): Piece
	return {
		part = part,
		shape = shape,
		size = size,
		offset = offset,
		color = color,
		material = material,
		mirror = mirror,
		transparency = transparency,
	}
end

-- A flat triangular wing on the back. `kind` "Feather": flat lower edge, tip at the outer top.
-- "Bat": tall edge at the spine, tapering to an outer point. `roll` (degrees) raises the tip.
-- `side` nil = mirrored pair, 1 = right wing only, -1 = left wing only.
local function wing(
	kind: "Feather" | "Bat",
	span: number,
	height: number,
	y: number,
	roll: number,
	color: Color3,
	material: Material,
	transparency: number?,
	side: number?
): Piece
	local s = side or 1
	local yaw = if kind == "Feather" then 90 else -90
	local offset = at(s * (0.15 + span / 2), y, 0.58) * rot(0, 0, s * roll) * rot(0, s * yaw, 0)
	return P("UpperTorso", "Wedge", V(0.12, height, span), offset, color, material, side == nil, transparency)
end

-- A flat disc above the head.
local function halo(y: number, diameter: number, color: Color3, transparency: number?): Piece
	return P(
		"Head",
		"Cylinder",
		V(0.08, diameter, diameter),
		at(0, y, 0) * rot(0, 0, 90),
		color,
		"Neon",
		nil,
		transparency
	)
end

-- A tail off the lower back, drooping.
local function tail(length: number, thickness: number, color: Color3, material: Material): Piece
	return P(
		"LowerTorso",
		"Block",
		V(thickness, thickness, length),
		at(0, -0.3, 0.3 + length / 2) * rot(25, 0, 0),
		color,
		material
	)
end

-- Palette (one hue set per family).
local WHITE = rgb(245, 244, 238)
local BLACK = rgb(24, 22, 28)
local GOLD = rgb(232, 184, 72)
local GOLD_GLOW = rgb(255, 214, 96)
local STEEL = rgb(170, 176, 188)
local CHARCOAL = rgb(52, 44, 48)
local HELL_RED = rgb(150, 38, 34)
local EMBER = rgb(255, 120, 40)
local CURSE_GREEN = rgb(140, 255, 90)
local MAGENTA = rgb(230, 70, 190)
local LEAF = rgb(96, 168, 92)
local LEAF_GLOW = rgb(150, 255, 170)
local SILVER_GLOW = rgb(200, 225, 255)
local AETHER = rgb(110, 230, 255)
local DUSK = rgb(96, 84, 120)
local BARK = rgb(110, 78, 52)
local MOSS = rgb(86, 132, 62)
local PETAL = rgb(240, 130, 170)
local BONE = rgb(226, 218, 196)
local BLOOD = rgb(140, 18, 30)
local BLOOD_GLOW = rgb(255, 40, 60)
local PALE = rgb(222, 214, 214)
local SCALE = rgb(70, 128, 96)
local TEAL = rgb(40, 160, 160)
local AQUA = rgb(110, 240, 230)
local FIRE = rgb(255, 130, 30)
local FLAME_GLOW = rgb(255, 220, 80)
local STORM = rgb(84, 100, 140)
local BOLT = rgb(255, 240, 90)
local GHOST = rgb(190, 235, 240)
local SOUL = rgb(120, 255, 230)
local LICH_GREEN = rgb(110, 255, 140)
local VOID = rgb(30, 22, 58)
local NEBULA = rgb(110, 70, 200)
local STAR = rgb(235, 225, 255)
local RIFT = rgb(255, 80, 220)

local bodies: { [string]: Look } = {
	-- Hair comes from the default Roblox outfit; these only dress it.
	Boy = {
		skin = rgb(224, 172, 132),
		shirt = rgb(86, 112, 70), -- earthy green tunic
		pants = rgb(92, 68, 48), -- brown trousers
		pieces = {
			P("LowerTorso", "Block", V(2.08, 0.22, 1.08), at(0, 0.12, 0), rgb(60, 42, 30), "Fabric"), -- belt
			P("LowerTorso", "Block", V(0.26, 0.26, 0.06), at(0, 0.12, -0.56), STEEL, "Metal"), -- buckle
		},
	},
	Girl = {
		skin = rgb(230, 180, 142),
		shirt = rgb(122, 40, 58), -- burgundy tunic
		pants = rgb(54, 48, 62), -- dark trousers
		pieces = {
			P("LowerTorso", "Block", V(2.08, 0.18, 1.08), at(0, 0.14, 0), rgb(196, 160, 96), "Fabric"), -- sash
			P("UpperTorso", "Ball", V(0.2, 0.2, 0.2), at(0, 0.62, -0.52), GOLD, "Metal"), -- collar clasp
		},
	},
}

local families: { [string]: Look } = {
	-- White wings + gold halo.
	Celestial = {
		pieces = {
			wing("Feather", 1.3, 1.0, 0.35, 20, WHITE, "SmoothPlastic"),
			halo(1.15, 1.1, GOLD_GLOW, 0.2),
		},
	},
	-- Outward horns + ember eyes.
	Infernal = {
		eyes = EMBER,
		pieces = {
			P("Head", "Wedge", V(0.2, 0.5, 0.35), at(0.4, 0.82, 0) * rot(0, 90, 0), CHARCOAL, "Slate", true),
		},
	},
	-- Long pointed ears + a glowing chest rune.
	Sylvan = {
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.1, 0.32, 0.55),
				at(0.85, 0.08, 0.05) * rot(0, 0, 18) * rot(0, 90, 0),
				LEAF,
				"SmoothPlastic",
				true
			),
			P("UpperTorso", "Block", V(0.28, 0.28, 0.05), at(0, 0.3, -0.52) * rot(0, 0, 45), LEAF_GLOW, "Neon"),
		},
	},
	-- Antlers + a shoulder leaf.
	Verdant = {
		pieces = {
			P("Head", "Block", V(0.12, 0.7, 0.12), at(0.45, 0.9, 0) * rot(0, 0, -25), BARK, "Wood", true),
			P("Head", "Block", V(0.1, 0.36, 0.1), at(0.74, 0.98, 0) * rot(0, 0, -65), BARK, "Wood", true),
			P("UpperTorso", "Wedge", V(0.5, 0.25, 0.55), at(-0.9, 0.92, 0), MOSS, "Fabric"),
		},
	},
	-- Pale skin, red eyes, fangs, high flared collar.
	Crimson = {
		skin = PALE,
		eyes = BLOOD_GLOW,
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.07, 0.14, 0.07),
				at(0.13, -0.4, -0.6) * rot(180, 0, 0),
				WHITE,
				"SmoothPlastic",
				true
			),
			P("UpperTorso", "Wedge", V(0.1, 0.75, 0.6), at(0.5, 1.05, 0.45) * rot(0, 90, 0), BLOOD, "Fabric", true),
		},
	},
	-- Swept-back horns, tail, spine fin.
	Draconic = {
		pieces = {
			P("Head", "Wedge", V(0.2, 0.45, 0.6), at(0.4, 0.8, 0.15), SCALE, "Slate", true),
			tail(1.3, 0.35, SCALE, "Slate"),
			P("UpperTorso", "Wedge", V(0.12, 1.1, 0.35), at(0, 0.1, 0.66), SCALE, "Slate"),
		},
	},
	-- See-through body, glowing eyes, shoulder wisps, trailing shroud.
	Spectral = {
		bodyTransparency = 0.35,
		eyes = SOUL,
		pieces = {
			P("UpperTorso", "Wedge", V(0.3, 0.6, 0.5), at(0.85, 1.1, 0.1), GHOST, "Glass", true, 0.5),
			P("LowerTorso", "Wedge", V(1.3, 1.0, 1.0), at(0, -0.3, 1.0) * rot(0, 180, 0), GHOST, "Glass", nil, 0.5),
		},
	},
	-- Dark starfield disc behind the back, floating fragments, chest star.
	Cosmic = {
		eyes = STAR,
		pieces = {
			P("UpperTorso", "Cylinder", V(0.05, 2.6, 2.6), at(0, 0.3, 0.75) * rot(0, 90, 0), VOID, "Glass", nil, 0.45),
			P("UpperTorso", "Block", V(0.28, 0.28, 0.28), at(1.4, 1.2, 0.2) * rot(35, 20, 45), STAR, "Neon", true),
			P("UpperTorso", "Ball", V(0.3, 0.3, 0.3), at(0, 0.3, -0.5), NEBULA, "Neon"),
		},
	},
}

local nodes: { [string]: Look } = {
	Unbound = { pieces = {} },

	-- Celestial -------------------------------------------------------------
	Angel = { pieces = {} },
	-- Second, lower wing pair + gold pauldrons.
	Archangel = {
		pieces = {
			wing("Feather", 1.0, 0.8, -0.35, -10, WHITE, "SmoothPlastic"),
			P("UpperTorso", "Block", V(0.6, 0.25, 0.9), at(0.85, 0.85, 0), GOLD, "Metal", true),
		},
	},
	-- Little head wings, soft gold eyes.
	Cherubim = {
		eyes = GOLD_GLOW,
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.08, 0.4, 0.5),
				at(0.85, 0.35, 0.1) * rot(0, 0, 30) * rot(0, 90, 0),
				WHITE,
				"SmoothPlastic",
				true
			),
			P("UpperTorso", "Ball", V(0.25, 0.25, 0.25), at(0, 0.3, -0.5), PETAL, "Neon"),
		},
	},
	-- Three glowing gold wing pairs.
	Seraphim = {
		replaceFamily = true,
		eyes = GOLD_GLOW,
		pieces = {
			wing("Feather", 1.6, 1.1, 0.75, 35, GOLD_GLOW, "Neon", 0.15),
			wing("Feather", 1.4, 0.9, 0.2, 5, GOLD_GLOW, "Neon", 0.15),
			wing("Feather", 1.1, 0.8, -0.4, -25, GOLD_GLOW, "Neon", 0.15),
			halo(1.2, 1.3, GOLD_GLOW),
		},
	},
	-- Winged steel helm + pauldrons.
	Valkyrie = {
		pieces = {
			P("Head", "Block", V(1.3, 0.3, 1.3), at(0, 0.55, 0), STEEL, "Metal"),
			P(
				"Head",
				"Wedge",
				V(0.08, 0.7, 0.45),
				at(0.75, 0.75, 0.1) * rot(0, 0, 10) * rot(0, 90, 0),
				WHITE,
				"SmoothPlastic",
				true
			),
			P("UpperTorso", "Block", V(0.6, 0.25, 0.9), at(0.85, 0.85, 0), STEEL, "Metal", true),
		},
	},
	-- Sun disc behind the head with rays.
	Divine = {
		eyes = GOLD_GLOW,
		pieces = {
			P("Head", "Cylinder", V(0.06, 2.0, 2.0), at(0, 0.3, 0.75) * rot(0, 90, 0), GOLD, "Foil"),
			P("Head", "Block", V(0.12, 0.7, 0.06), at(0.95, 1.05, 0.75) * rot(0, 0, -45), GOLD_GLOW, "Neon", true),
			P("Head", "Block", V(0.12, 0.7, 0.06), at(0, 1.55, 0.75), GOLD_GLOW, "Neon"),
		},
	},
	-- Floating all-seeing eye above the halo.
	Oracle = {
		eyes = AETHER,
		pieces = {
			P("Head", "Ball", V(0.6, 0.6, 0.6), at(0, 1.75, 0), WHITE, "SmoothPlastic"),
			P("Head", "Ball", V(0.28, 0.28, 0.28), at(0, 1.75, -0.2), AETHER, "Neon"),
			P("Head", "Block", V(0.08, 0.45, 0.08), at(0.6, 1.4, 0) * rot(0, 0, -30), GOLD, "Metal", true),
		},
	},

	-- Infernal --------------------------------------------------------------
	-- Pointed tail.
	Demon = {
		pieces = {
			tail(1.1, 0.18, HELL_RED, "SmoothPlastic"),
		},
	},
	-- Red skin, great outer horns, small wings.
	Archdemon = {
		skin = HELL_RED,
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.25, 0.9, 0.5),
				at(0.75, 0.75, 0) * rot(0, 0, 10) * rot(0, 90, 0),
				CHARCOAL,
				"Slate",
				true
			),
			wing("Bat", 1.3, 1.0, 0.4, 30, CHARCOAL, "Fabric"),
		},
	},
	-- Slim wings, spade tail, magenta eyes.
	Incubus = {
		eyes = MAGENTA,
		pieces = {
			wing("Bat", 1.1, 0.7, 0.5, 40, rgb(96, 30, 70), "Fabric"),
			tail(1.3, 0.14, rgb(96, 30, 70), "SmoothPlastic"),
			P("LowerTorso", "Wedge", V(0.4, 0.1, 0.4), at(0, -0.92, 1.7) * rot(25, 180, 0), MAGENTA, "SmoothPlastic"),
		},
	},
	-- Abyss-black skin, glowing core, back tendrils.
	Abyssal = {
		skin = rgb(26, 24, 44),
		eyes = NEBULA,
		pieces = {
			P("UpperTorso", "Ball", V(0.45, 0.45, 0.2), at(0, 0.2, -0.5), NEBULA, "Neon"),
			P(
				"UpperTorso",
				"Block",
				V(0.18, 1.5, 0.18),
				at(0.6, 0.5, 0.9) * rot(40, 0, -30),
				rgb(26, 24, 44),
				"Slate",
				true
			),
			P("UpperTorso", "Wedge", V(0.3, 0.5, 0.4), at(1.0, 1.0, 0) * rot(0, 90, 0), rgb(26, 24, 44), "Slate", true),
		},
	},
	-- Charcoal skin, lava crack, flame crest, ember wings.
	Hellborn = {
		skin = CHARCOAL,
		pieces = {
			P("UpperTorso", "Block", V(0.12, 0.9, 0.05), at(0.1, 0.2, -0.52) * rot(0, 0, 20), EMBER, "Neon"),
			P("Head", "Wedge", V(0.2, 0.6, 0.6), at(0, 0.9, 0.1), EMBER, "Neon"),
			wing("Bat", 1.3, 1.0, 0.4, 30, rgb(120, 50, 30), "Fabric"),
		},
	},
	-- Extra eyes, a third horn, tattered shadow wings.
	Nightmare = {
		skin = rgb(64, 54, 84),
		eyes = rgb(200, 120, 255),
		pieces = {
			P("Head", "Ball", V(0.1, 0.1, 0.06), at(0.3, 0.38, -0.6), rgb(200, 120, 255), "Neon", true),
			P("Head", "Wedge", V(0.2, 0.7, 0.4), at(0, 0.95, -0.1), CHARCOAL, "Slate"),
			wing("Bat", 1.5, 1.2, 0.3, 20, BLACK, "Fabric", 0.4),
		},
	},
	-- Floating curse sigils, tall collar, sickly green eyes.
	Maleficar = {
		eyes = CURSE_GREEN,
		pieces = {
			P(
				"UpperTorso",
				"Cylinder",
				V(0.05, 0.5, 0.5),
				at(1.4, 1.1, 0.2) * rot(0, 90, 0),
				CURSE_GREEN,
				"Neon",
				true,
				0.2
			),
			P(
				"UpperTorso",
				"Wedge",
				V(0.1, 0.8, 0.6),
				at(0.5, 1.1, 0.45) * rot(0, 90, 0),
				rgb(60, 30, 70),
				"Fabric",
				true
			),
		},
	},

	-- Sylvan ----------------------------------------------------------------
	Elf = { pieces = {} },
	-- Silver circlet with a gem, leaf pauldrons.
	HighElf = {
		pieces = {
			P("Head", "Block", V(1.26, 0.08, 1.26), at(0, 0.42, 0), STEEL, "Metal"),
			P("Head", "Ball", V(0.14, 0.14, 0.14), at(0, 0.42, -0.64), LEAF_GLOW, "Neon"),
			P("UpperTorso", "Wedge", V(0.5, 0.25, 0.9), at(0.9, 0.9, 0) * rot(0, 90, 0), GOLD, "Metal", true),
		},
	},
	-- Dusky skin, violet eyes, shoulder blades.
	DarkElf = {
		skin = DUSK,
		eyes = rgb(190, 120, 255),
		pieces = {
			P("UpperTorso", "Wedge", V(0.15, 0.7, 0.5), at(0.95, 1.05, 0.1) * rot(0, 90, 0), BLACK, "Metal", true),
			P("UpperTorso", "Block", V(1.6, 1.8, 0.08), at(0, -0.2, 0.56), rgb(50, 40, 70), "Fabric"),
		},
	},
	-- A fan of floating rune shards behind the back.
	AetherElf = {
		eyes = AETHER,
		pieces = {
			P("UpperTorso", "Block", V(0.14, 0.9, 0.06), at(0.8, 0.9, 0.9) * rot(0, 0, -35), AETHER, "Neon", true),
			P("UpperTorso", "Block", V(0.14, 0.7, 0.06), at(1.2, 0.2, 0.9) * rot(0, 0, -75), AETHER, "Neon", true),
			P("Head", "Ball", V(0.14, 0.14, 0.14), at(0, 0.42, -0.64), AETHER, "Neon"),
		},
	},
	-- Glassy butterfly wings + antennae.
	Fae = {
		eyes = PETAL,
		pieces = {
			wing("Feather", 1.3, 1.2, 0.6, 30, rgb(190, 240, 220), "Glass", 0.4),
			wing("Feather", 0.9, 0.8, -0.3, -30, PETAL, "Glass", 0.4),
			P("Head", "Block", V(0.05, 0.5, 0.05), at(0.2, 0.85, -0.3) * rot(-20, 0, -15), LEAF, "SmoothPlastic", true),
		},
	},
	-- Obsidian skin, red eyes, spider legs from the back, silk veil.
	Drow = {
		skin = rgb(44, 40, 58),
		eyes = BLOOD_GLOW,
		pieces = {
			P("UpperTorso", "Block", V(0.1, 1.4, 0.1), at(0.9, 0.9, 0.7) * rot(30, 0, -40), BLACK, "Metal", true),
			P("UpperTorso", "Block", V(0.1, 1.2, 0.1), at(1.0, 0.0, 0.7) * rot(30, 0, -80), BLACK, "Metal", true),
			P("UpperTorso", "Block", V(1.4, 1.6, 0.06), at(0, -0.2, 0.56), WHITE, "Fabric", nil, 0.5),
		},
	},
	-- Moon-pale skin, crescent above the head, floating moon orb.
	Moonborn = {
		skin = rgb(196, 208, 232),
		eyes = SILVER_GLOW,
		pieces = {
			P("Head", "Wedge", V(0.1, 0.55, 0.5), at(0.42, 1.2, 0) * rot(0, 90, 0), SILVER_GLOW, "Neon", true),
			P("UpperTorso", "Ball", V(0.45, 0.45, 0.45), at(-1.3, 1.3, 0.3), SILVER_GLOW, "Neon"),
		},
	},

	-- Verdant ---------------------------------------------------------------
	Druid = { pieces = {} },
	-- Taller antler tines, moss mantle, head flower.
	Archdruid = {
		pieces = {
			P("Head", "Block", V(0.1, 0.45, 0.1), at(0.5, 1.4, 0) * rot(0, 0, 10), BARK, "Wood", true),
			P("UpperTorso", "Block", V(2.3, 0.3, 1.15), at(0, 0.75, 0.05), MOSS, "Fabric"),
			P("Head", "Ball", V(0.25, 0.25, 0.25), at(0.35, 0.6, -0.35), PETAL, "SmoothPlastic"),
		},
	},
	-- Feather headdress + bone totem.
	Shaman = {
		pieces = {
			P("Head", "Block", V(0.16, 0.8, 0.05), at(0, 1.0, 0.3), rgb(210, 70, 50), "Fabric"),
			P(
				"Head",
				"Block",
				V(0.14, 0.65, 0.05),
				at(0.25, 0.9, 0.3) * rot(0, 0, -20),
				rgb(60, 150, 170),
				"Fabric",
				true
			),
			P("UpperTorso", "Block", V(0.25, 0.4, 0.08), at(0, 0.25, -0.54), BONE, "SmoothPlastic"),
		},
	},
	-- Bark-green skin, flower crown, vine wraps, leaf skirt.
	Dryad = {
		skin = rgb(150, 176, 120),
		eyes = LEAF_GLOW,
		pieces = {
			P("Head", "Ball", V(0.3, 0.3, 0.3), at(0, 0.7, -0.3), PETAL, "SmoothPlastic"),
			P("Head", "Wedge", V(0.35, 0.12, 0.45), at(0.35, 0.68, -0.1) * rot(0, 90, 0), LEAF, "Fabric", true),
			P("LeftUpperArm", "Block", V(1.06, 0.12, 1.06), at(0, 0.1, 0) * rot(0, 0, 20), MOSS, "Fabric"),
			P("RightLowerArm", "Block", V(1.06, 0.12, 1.06), at(0, 0, 0) * rot(0, 0, -20), MOSS, "Fabric"),
			P("LowerTorso", "Wedge", V(0.9, 0.7, 0.3), at(0.55, -0.4, -0.55) * rot(180, 0, 0), LEAF, "Fabric", true),
		},
	},
	-- Bark skin, great branch antlers, root shoulders, glowing heart knot.
	Worldroot = {
		skin = BARK,
		eyes = LEAF_GLOW,
		pieces = {
			P("Head", "Block", V(0.16, 1.0, 0.16), at(0.85, 1.45, 0) * rot(0, 0, -15), BARK, "Wood", true),
			P("Head", "Block", V(0.12, 0.5, 0.12), at(1.2, 1.5, 0) * rot(0, 0, -60), BARK, "Wood", true),
			P("UpperTorso", "Block", V(0.4, 0.7, 0.4), at(1.0, 1.0, 0.1) * rot(0, 0, -30), BARK, "Wood", true),
			P("UpperTorso", "Ball", V(0.4, 0.4, 0.2), at(0, 0.2, -0.5), LEAF_GLOW, "Neon"),
		},
	},
	-- Beast: wolf ears, bushy tail, claws, fur mantle (no antlers).
	Therian = {
		replaceFamily = true,
		eyes = rgb(255, 190, 60),
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.12, 0.45, 0.35),
				at(0.38, 0.8, 0.05) * rot(0, 90, 0),
				rgb(120, 96, 76),
				"Fabric",
				true
			),
			tail(1.2, 0.4, rgb(120, 96, 76), "Fabric"),
			P("LowerTorso", "Ball", V(0.5, 0.5, 0.6), at(0, -0.85, 1.55), BONE, "Fabric"),
			P("UpperTorso", "Block", V(2.3, 0.4, 1.2), at(0, 0.75, 0.05), rgb(120, 96, 76), "Fabric"),
			P("LeftHand", "Wedge", V(0.5, 0.1, 0.35), at(0, -0.2, -0.3) * rot(0, 180, 0), BONE, "SmoothPlastic"),
			P("RightHand", "Wedge", V(0.5, 0.1, 0.35), at(0, -0.2, -0.3) * rot(0, 180, 0), BONE, "SmoothPlastic"),
		},
	},
	-- Mushroom folk: big spotted cap, shoulder mushrooms (no antlers).
	Myconid = {
		replaceFamily = true,
		skin = rgb(232, 222, 200),
		eyes = AQUA,
		pieces = {
			P("Head", "Ball", V(2.4, 1.0, 2.4), at(0, 0.8, 0), rgb(190, 60, 50), "SmoothPlastic"),
			P("Head", "Ball", V(0.4, 0.2, 0.4), at(0.6, 1.15, -0.3), BONE, "SmoothPlastic", true),
			P("Head", "Ball", V(0.4, 0.2, 0.4), at(0, 1.25, 0.5), BONE, "SmoothPlastic"),
			P("UpperTorso", "Block", V(0.15, 0.4, 0.15), at(1.0, 1.0, 0.1), BONE, "SmoothPlastic", true),
			P("UpperTorso", "Ball", V(0.55, 0.3, 0.55), at(1.0, 1.25, 0.1), rgb(190, 60, 50), "SmoothPlastic", true),
		},
	},

	-- Crimson ---------------------------------------------------------------
	Vampire = { pieces = {} },
	-- Long cape, spiked crown, pauldrons.
	Bloodlord = {
		pieces = {
			P("UpperTorso", "Block", V(1.9, 3.2, 0.08), at(0, -0.9, 0.58), BLOOD, "Fabric"),
			P("Head", "Wedge", V(0.12, 0.5, 0.3), at(0, 0.85, -0.3), GOLD, "Metal"),
			P("Head", "Wedge", V(0.12, 0.4, 0.3), at(0.4, 0.8, -0.2), GOLD, "Metal", true),
			P("UpperTorso", "Block", V(0.6, 0.25, 0.9), at(0.85, 0.85, 0), BLACK, "Metal", true),
		},
	},
	-- Grey skin, huge bat ears, long claws.
	Nosferatu = {
		skin = rgb(170, 176, 160),
		pieces = {
			P(
				"Head",
				"Wedge",
				V(0.1, 0.8, 0.5),
				at(0.8, 0.5, 0.05) * rot(0, 0, 10) * rot(0, 90, 0),
				rgb(170, 176, 160),
				"SmoothPlastic",
				true
			),
			P("LeftHand", "Wedge", V(0.5, 0.1, 0.6), at(0, -0.25, -0.35) * rot(0, 180, 0), BONE, "SmoothPlastic"),
			P("RightHand", "Wedge", V(0.5, 0.1, 0.6), at(0, -0.25, -0.35) * rot(0, 180, 0), BONE, "SmoothPlastic"),
		},
	},
	-- Blood crystals on the back, floating blood orbs, chest gem.
	Sanguinar = {
		pieces = {
			P("UpperTorso", "Ball", V(0.35, 0.35, 0.35), at(1.4, 1.2, 0.2), BLOOD_GLOW, "Neon", true),
			P(
				"UpperTorso",
				"Block",
				V(0.25, 1.0, 0.25),
				at(0.5, 0.7, 0.7) * rot(35, 0, -25),
				BLOOD,
				"Glass",
				true,
				0.25
			),
			P("UpperTorso", "Block", V(0.3, 1.2, 0.3), at(0, 0.8, 0.75) * rot(35, 0, 0), BLOOD, "Glass", nil, 0.25),
			P("UpperTorso", "Ball", V(0.3, 0.3, 0.15), at(0, 0.3, -0.5), BLOOD_GLOW, "Neon"),
		},
	},
	-- Marble skin, old gold crown, cape, golden heart.
	Immortal = {
		skin = rgb(238, 234, 228),
		eyes = GOLD_GLOW,
		pieces = {
			P("UpperTorso", "Block", V(1.9, 3.0, 0.08), at(0, -0.8, 0.58), rgb(48, 30, 44), "Fabric"),
			P("Head", "Block", V(1.26, 0.14, 1.26), at(0, 0.55, 0), GOLD, "Metal"),
			P("Head", "Wedge", V(0.12, 0.35, 0.25), at(0.4, 0.78, -0.4), GOLD, "Metal", true),
			P("UpperTorso", "Ball", V(0.3, 0.3, 0.15), at(-0.3, 0.3, -0.5), GOLD_GLOW, "Neon"),
		},
	},
	-- Black bat wings, hood, arm blades, shadow trail.
	Nightstalker = {
		pieces = {
			wing("Bat", 1.5, 1.1, 0.4, 30, BLACK, "Fabric"),
			P("Head", "Block", V(1.3, 0.9, 0.7), at(0, 0.3, 0.38), BLACK, "Fabric"),
			P("LeftLowerArm", "Wedge", V(0.08, 0.3, 0.9), at(-0.5, 0, 0.2), STEEL, "Metal"),
			P("RightLowerArm", "Wedge", V(0.08, 0.3, 0.9), at(0.5, 0, 0.2), STEEL, "Metal"),
			P("LowerTorso", "Wedge", V(1.2, 0.9, 1.1), at(0, -0.4, 1.0) * rot(0, 180, 0), BLACK, "Glass", nil, 0.6),
		},
	},
	-- Sickly skin, swollen blood sacs, leech tendrils.
	Hemophage = {
		skin = rgb(206, 196, 180),
		pieces = {
			P("UpperTorso", "Ball", V(0.7, 0.7, 0.6), at(0, 0.5, 0.7), BLOOD, "Glass", nil, 0.2),
			P("UpperTorso", "Ball", V(0.45, 0.45, 0.4), at(0.6, 0.1, 0.65), BLOOD, "Glass", true, 0.2),
			P(
				"UpperTorso",
				"Block",
				V(0.12, 1.3, 0.12),
				at(0.9, 0.9, 0.6) * rot(30, 0, -50),
				rgb(110, 30, 50),
				"SmoothPlastic",
				true
			),
			P("UpperTorso", "Block", V(0.08, 0.8, 0.05), at(-0.2, 0.2, -0.52) * rot(0, 0, 25), BLOOD_GLOW, "Neon"),
		},
	},

	-- Draconic --------------------------------------------------------------
	Dragonkin = { pieces = {} },
	-- Wingless and heavy: shoulder plates, cheek spikes, tail club.
	Drake = {
		pieces = {
			P(
				"UpperTorso",
				"Wedge",
				V(0.9, 0.4, 0.7),
				at(0.85, 0.95, 0) * rot(0, 90, 0),
				rgb(120, 96, 60),
				"Slate",
				true
			),
			P("Head", "Wedge", V(0.12, 0.25, 0.4), at(0.72, -0.3, 0.1), rgb(120, 96, 60), "Slate", true),
			P("LowerTorso", "Ball", V(0.6, 0.6, 0.6), at(0, -0.9, 1.75), rgb(120, 96, 60), "Slate"),
		},
	},
	-- Big wings with claws, tail barb.
	Wyvern = {
		pieces = {
			wing("Bat", 1.9, 1.3, 0.4, 30, rgb(60, 110, 100), "Fabric"),
			P("UpperTorso", "Wedge", V(0.1, 0.35, 0.25), at(0.35, 1.25, 0.6), BONE, "SmoothPlastic", true),
			P("LowerTorso", "Wedge", V(0.5, 0.12, 0.5), at(0, -0.92, 1.8) * rot(25, 180, 0), BONE, "SmoothPlastic"),
		},
	},
	-- Great wings, crown horns, gold pauldrons and chest plate.
	Dragonlord = {
		eyes = GOLD_GLOW,
		pieces = {
			wing("Bat", 2.1, 1.5, 0.45, 30, rgb(120, 40, 40), "Fabric"),
			P("Head", "Wedge", V(0.16, 0.7, 0.45), at(0.15, 0.95, 0.2), GOLD, "Metal", true),
			P("UpperTorso", "Block", V(0.65, 0.3, 0.95), at(0.85, 0.85, 0), GOLD, "Metal", true),
			P("UpperTorso", "Block", V(1.2, 0.8, 0.08), at(0, 0.2, -0.54), GOLD, "Metal"),
		},
	},
	-- Sea dragon: teal skin, head crest, ear fins, dorsal and arm fins, fluked tail.
	Leviathan = {
		replaceFamily = true,
		skin = rgb(70, 150, 150),
		eyes = AQUA,
		pieces = {
			P("Head", "Wedge", V(0.1, 0.7, 1.1), at(0, 0.9, 0.1), TEAL, "SmoothPlastic"),
			P("Head", "Wedge", V(0.08, 0.6, 0.5), at(0.8, 0.1, 0.1) * rot(0, 90, 0), AQUA, "Glass", true, 0.3),
			P("UpperTorso", "Wedge", V(0.1, 1.4, 0.7), at(0, 0.2, 0.8), TEAL, "SmoothPlastic"),
			P("LeftLowerArm", "Wedge", V(0.08, 0.9, 0.5), at(0, 0, 0.7), AQUA, "Glass", nil, 0.3),
			P("RightLowerArm", "Wedge", V(0.08, 0.9, 0.5), at(0, 0, 0.7), AQUA, "Glass", nil, 0.3),
			tail(1.5, 0.35, TEAL, "SmoothPlastic"),
			P(
				"LowerTorso",
				"Wedge",
				V(0.1, 0.5, 0.7),
				at(0.3, -1.0, 2.0) * rot(25, 0, 0) * rot(0, 0, -90),
				AQUA,
				"Glass",
				true,
				0.3
			),
		},
	},
	-- Fire bird: orange wings with glowing tips, flame crest, tail feathers.
	Phoenix = {
		replaceFamily = true,
		eyes = FLAME_GLOW,
		pieces = {
			wing("Feather", 2.0, 1.3, 0.5, 30, FIRE, "Foil"),
			wing("Feather", 0.9, 0.5, 1.45, 55, FLAME_GLOW, "Neon"),
			P("Head", "Wedge", V(0.14, 0.7, 0.9), at(0, 0.95, 0.1), FLAME_GLOW, "Neon"),
			P("LowerTorso", "Block", V(0.25, 0.08, 1.8), at(0, -0.6, 1.2) * rot(30, 0, 0), FIRE, "Foil"),
			P(
				"LowerTorso",
				"Block",
				V(0.2, 0.08, 1.4),
				at(0.4, -0.5, 1.0) * rot(30, 20, 0),
				rgb(220, 60, 30),
				"Foil",
				true
			),
		},
	},
	-- Storm dragon: zigzag lightning horns, slate-blue wings, sparking tail.
	Stormwyrm = {
		replaceFamily = true,
		eyes = BOLT,
		pieces = {
			P("Head", "Block", V(0.14, 0.5, 0.14), at(0.45, 0.8, 0.1) * rot(0, 0, -35), BOLT, "Neon", true),
			P("Head", "Block", V(0.12, 0.5, 0.12), at(0.5, 1.2, 0.1) * rot(0, 0, 30), BOLT, "Neon", true),
			wing("Bat", 1.8, 1.2, 0.4, 30, STORM, "Fabric"),
			tail(1.3, 0.3, STORM, "Slate"),
			P("LowerTorso", "Ball", V(0.35, 0.35, 0.35), at(0, -0.9, 1.7), BOLT, "Neon"),
			P("UpperTorso", "Wedge", V(0.1, 1.1, 0.3), at(0, 0.1, 0.64), BOLT, "Neon"),
		},
	},

	-- Spectral --------------------------------------------------------------
	Wraith = { pieces = {} },
	-- Fallen knight: rusted crest, blade through the chest, one pauldron, soul flame.
	Revenant = {
		eyes = LICH_GREEN,
		pieces = {
			P("Head", "Wedge", V(0.14, 0.5, 1.1), at(0, 0.85, 0.05), rgb(120, 96, 84), "Metal"),
			P("UpperTorso", "Block", V(0.2, 0.06, 2.2), at(0.3, 0.2, 0.2) * rot(-20, 15, 0), STEEL, "Metal"),
			P("UpperTorso", "Block", V(0.7, 0.3, 1.0), at(-0.9, 0.85, 0), rgb(120, 96, 84), "Metal"),
			P("UpperTorso", "Ball", V(0.3, 0.3, 0.2), at(-0.2, 0.3, -0.5), LICH_GREEN, "Neon"),
		},
	},
	-- Nearly invisible ideal form: glass arcs behind, crown of shards.
	Eidolon = {
		bodyTransparency = 0.55,
		eyes = WHITE,
		pieces = {
			P("UpperTorso", "Block", V(0.12, 1.8, 0.06), at(1.1, 0.6, 0.8) * rot(0, 0, -20), GHOST, "Glass", true, 0.3),
			P("Head", "Block", V(0.1, 0.5, 0.1), at(0.4, 1.2, 0) * rot(0, 0, -20), WHITE, "Neon", true),
			P("Head", "Block", V(0.1, 0.6, 0.1), at(0, 1.35, 0), WHITE, "Neon"),
		},
	},
	-- Bone skin, bone crown, rib collar, floating phylactery.
	Lich = {
		skin = BONE,
		eyes = LICH_GREEN,
		pieces = {
			P("Head", "Wedge", V(0.12, 0.55, 0.3), at(0, 0.88, -0.3), BONE, "SmoothPlastic"),
			P("Head", "Wedge", V(0.12, 0.45, 0.3), at(0.4, 0.82, -0.2), BONE, "SmoothPlastic", true),
			P("UpperTorso", "Wedge", V(0.1, 0.6, 0.7), at(0.55, 1.0, 0.3) * rot(0, 90, 0), BONE, "SmoothPlastic", true),
			P("UpperTorso", "Block", V(0.3, 0.45, 0.3), at(1.4, 1.3, 0.1) * rot(0, 45, 0), LICH_GREEN, "Neon"),
		},
	},
	-- Hood, tattered cloak, scythe on the back.
	Reaper = {
		pieces = {
			P("Head", "Block", V(1.36, 1.0, 0.8), at(0, 0.3, 0.35), BLACK, "Fabric"),
			P("Head", "Wedge", V(1.36, 0.4, 0.7), at(0, 0.82, -0.3) * rot(0, 180, 0), BLACK, "Fabric"),
			P("UpperTorso", "Block", V(1.9, 3.0, 0.08), at(0, -0.8, 0.58), BLACK, "Fabric", nil, 0.2),
			P("UpperTorso", "Block", V(0.12, 4.2, 0.12), at(0.2, 0.6, 0.75) * rot(0, 0, -30), BARK, "Wood"),
			P(
				"UpperTorso",
				"Wedge",
				V(0.06, 0.4, 1.5),
				at(-0.2, 2.3, 0.75) * rot(0, 0, -30) * rot(0, 90, 0),
				STEEL,
				"Metal"
			),
		},
	},
	-- Barely there, with household debris orbiting.
	Poltergeist = {
		bodyTransparency = 0.6,
		eyes = BOLT,
		pieces = {
			P("UpperTorso", "Block", V(0.5, 0.5, 0.5), at(1.6, 1.0, -0.3) * rot(20, 30, 40), BARK, "Wood"),
			P(
				"UpperTorso",
				"Block",
				V(0.4, 0.3, 0.6),
				at(-1.5, 0.2, 0.6) * rot(50, 10, 20),
				rgb(120, 120, 126),
				"Slate"
			),
			P("Head", "Cylinder", V(0.5, 0.3, 0.3), at(-0.9, 1.3, 0.2) * rot(0, 30, 60), STEEL, "Metal"),
			P("LowerTorso", "Ball", V(0.4, 0.4, 0.4), at(1.3, -0.6, 0.7), BONE, "SmoothPlastic"),
		},
	},
	-- Soul orbs in the hands, three behind the head, glowing threads.
	Soulweaver = {
		pieces = {
			P("LeftHand", "Ball", V(0.4, 0.4, 0.4), at(0, -0.4, 0), SOUL, "Neon", nil, 0.2),
			P("RightHand", "Ball", V(0.4, 0.4, 0.4), at(0, -0.4, 0), SOUL, "Neon", nil, 0.2),
			P("Head", "Ball", V(0.3, 0.3, 0.3), at(0, 1.3, 0.6), SOUL, "Neon"),
			P("Head", "Ball", V(0.3, 0.3, 0.3), at(0.8, 0.9, 0.6), SOUL, "Neon", true),
			P("UpperTorso", "Block", V(0.05, 2.2, 0.05), at(0.7, 0.2, 0.8) * rot(0, 0, -25), SOUL, "Neon", true, 0.3),
		},
	},

	-- Cosmic ----------------------------------------------------------------
	-- Void-dark skin.
	Voidborn = { skin = VOID, pieces = {} },
	-- Crown of three stars, nebula cape.
	Astral = {
		pieces = {
			P("Head", "Ball", V(0.22, 0.22, 0.22), at(0, 1.25, 0), STAR, "Neon"),
			P("Head", "Ball", V(0.18, 0.18, 0.18), at(0.5, 1.05, 0), STAR, "Neon", true),
			P("UpperTorso", "Block", V(1.9, 2.8, 0.08), at(0, -0.7, 0.6), NEBULA, "Glass", nil, 0.4),
		},
	},
	-- A glowing tear in space behind the back, framed by shards; one rift-marked arm.
	Riftborn = {
		eyes = RIFT,
		pieces = {
			P("UpperTorso", "Block", V(0.14, 3.2, 0.06), at(0, 0.4, 0.85) * rot(0, 0, 8), RIFT, "Neon"),
			P("UpperTorso", "Wedge", V(0.1, 1.2, 0.5), at(0.5, 0.8, 0.85) * rot(0, 90, 0), VOID, "Slate", true),
			P("LeftLowerArm", "Block", V(1.06, 0.12, 1.06), at(0, 0, 0), RIFT, "Neon"),
		},
	},
	-- Rings of time: one behind the head, one around the waist, hour shards.
	Aeon = {
		eyes = GOLD_GLOW,
		pieces = {
			P("Head", "Cylinder", V(0.05, 2.2, 2.2), at(0, 0.3, 0.8) * rot(0, 90, 0), GOLD, "Glass", nil, 0.5),
			P("LowerTorso", "Cylinder", V(0.06, 3.4, 3.4), at(0, 0.1, 0) * rot(0, 0, 90), STAR, "Glass", nil, 0.6),
			P("Head", "Block", V(0.1, 0.5, 0.06), at(0.8, 0.95, 0.8) * rot(0, 0, -50), GOLD_GLOW, "Neon", true),
			P("Head", "Block", V(0.1, 0.5, 0.06), at(0, 1.3, 0.8), GOLD_GLOW, "Neon"),
		},
	},
	-- A living star: pale-gold skin, bright core, star spikes behind the back.
	CelestialStar = {
		skin = rgb(250, 236, 196),
		eyes = FLAME_GLOW,
		pieces = {
			P("UpperTorso", "Block", V(0.16, 4.0, 0.06), at(0, 0.3, 0.82), FLAME_GLOW, "Neon"),
			P(
				"UpperTorso",
				"Block",
				V(0.14, 2.8, 0.06),
				at(0.85, 0.3, 0.82) * rot(0, 0, -60),
				FLAME_GLOW,
				"Neon",
				true
			),
			P("UpperTorso", "Ball", V(0.5, 0.5, 0.25), at(0, 0.3, -0.52), WHITE, "Neon"),
		},
	},
	-- Deep-sea-dark skin, third eye, back tentacles, head tendrils.
	Eldritch = {
		skin = rgb(40, 60, 76),
		eyes = CURSE_GREEN,
		pieces = {
			P("Head", "Ball", V(0.16, 0.2, 0.08), at(0, 0.4, -0.6), CURSE_GREEN, "Neon"),
			P(
				"UpperTorso",
				"Block",
				V(0.22, 1.8, 0.22),
				at(0.8, 0.9, 0.9) * rot(40, 0, -35),
				rgb(70, 50, 110),
				"SmoothPlastic",
				true
			),
			P(
				"UpperTorso",
				"Block",
				V(0.18, 1.5, 0.18),
				at(0.9, -0.2, 0.9) * rot(40, 0, -100),
				rgb(70, 50, 110),
				"SmoothPlastic",
				true
			),
			P(
				"Head",
				"Block",
				V(0.14, 0.7, 0.14),
				at(0.45, 0.2, 0.75) * rot(35, 0, -15),
				rgb(70, 50, 110),
				"SmoothPlastic",
				true
			),
		},
	},
	-- Lopsided on purpose: one white wing, black cubes on the other side, a tilted cube overhead.
	Paradox = {
		eyes = WHITE,
		pieces = {
			wing("Feather", 1.6, 1.2, 0.5, 25, WHITE, "SmoothPlastic", nil, -1),
			P("UpperTorso", "Block", V(0.6, 0.6, 0.6), at(1.4, 0.9, 0.6) * rot(30, 40, 20), BLACK, "SmoothPlastic"),
			P("UpperTorso", "Block", V(0.4, 0.4, 0.4), at(2.0, 0.3, 0.7) * rot(60, 10, 45), BLACK, "SmoothPlastic"),
			P("UpperTorso", "Block", V(0.25, 0.25, 0.25), at(1.7, 1.6, 0.5) * rot(15, 60, 30), WHITE, "Neon"),
			P("Head", "Block", V(0.5, 0.5, 0.5), at(0, 1.5, 0) * rot(45, 0, 35), BLACK, "Glass", nil, 0.2),
		},
	},

	-- Hybrids (complete looks; no family layer) --------------------------------
	-- Seraphim + Abyssal: dark halo, white wings on one side and black on the other, horns, abyss core.
	FallenSeraphim = {
		eyes = NEBULA,
		pieces = {
			halo(1.2, 1.3, rgb(120, 60, 200)),
			wing("Feather", 1.6, 1.1, 0.7, 30, WHITE, "SmoothPlastic", nil, 1),
			wing("Feather", 1.2, 0.8, -0.1, -10, WHITE, "SmoothPlastic", nil, 1),
			wing("Feather", 1.6, 1.1, 0.7, 30, BLACK, "Fabric", nil, -1),
			wing("Feather", 1.2, 0.8, -0.1, -10, BLACK, "Fabric", nil, -1),
			P("Head", "Wedge", V(0.2, 0.5, 0.35), at(0.4, 0.82, 0) * rot(0, 90, 0), CHARCOAL, "Slate", true),
			P("UpperTorso", "Ball", V(0.4, 0.4, 0.2), at(0, 0.2, -0.5), NEBULA, "Neon"),
		},
	},
	-- Dryad + Maleficar: withered flower crown, thorn collar, vine wraps, curse sigils.
	Blightweaver = {
		skin = rgb(136, 146, 116),
		eyes = CURSE_GREEN,
		pieces = {
			P("Head", "Ball", V(0.3, 0.3, 0.3), at(0, 0.7, -0.3), rgb(120, 50, 140), "SmoothPlastic"),
			P(
				"Head",
				"Wedge",
				V(0.35, 0.12, 0.45),
				at(0.35, 0.68, -0.1) * rot(0, 90, 0),
				rgb(70, 60, 50),
				"Fabric",
				true
			),
			P(
				"UpperTorso",
				"Wedge",
				V(0.1, 0.8, 0.6),
				at(0.5, 1.1, 0.45) * rot(0, 90, 0),
				rgb(60, 70, 40),
				"Wood",
				true
			),
			P("LeftUpperArm", "Block", V(1.06, 0.12, 1.06), at(0, 0.1, 0) * rot(0, 0, 20), rgb(60, 70, 40), "Wood"),
			P("RightLowerArm", "Block", V(1.06, 0.12, 1.06), at(0, 0, 0) * rot(0, 0, -20), rgb(60, 70, 40), "Wood"),
			P(
				"UpperTorso",
				"Cylinder",
				V(0.05, 0.5, 0.5),
				at(1.4, 1.1, 0.2) * rot(0, 90, 0),
				CURSE_GREEN,
				"Neon",
				true,
				0.2
			),
		},
	},
	-- Sanguinar + Reaper: hood and cloak, blood-crystal scythe, floating blood orbs.
	CrimsonReaper = {
		skin = PALE,
		eyes = BLOOD_GLOW,
		pieces = {
			P("Head", "Block", V(1.36, 1.0, 0.8), at(0, 0.3, 0.35), rgb(60, 12, 20), "Fabric"),
			P("Head", "Wedge", V(1.36, 0.4, 0.7), at(0, 0.82, -0.3) * rot(0, 180, 0), rgb(60, 12, 20), "Fabric"),
			P("UpperTorso", "Block", V(1.9, 3.0, 0.08), at(0, -0.8, 0.58), rgb(60, 12, 20), "Fabric"),
			P("UpperTorso", "Block", V(0.12, 4.2, 0.12), at(0.2, 0.6, 0.75) * rot(0, 0, -30), BLACK, "Metal"),
			P(
				"UpperTorso",
				"Wedge",
				V(0.08, 0.45, 1.6),
				at(-0.2, 2.3, 0.75) * rot(0, 0, -30) * rot(0, 90, 0),
				BLOOD_GLOW,
				"Glass",
				nil,
				0.2
			),
			P("UpperTorso", "Ball", V(0.35, 0.35, 0.35), at(1.4, 1.2, 0.2), BLOOD_GLOW, "Neon", true),
		},
	},
	-- Phoenix + Celestial: white-gold fire wings, halo, flame crest, tail feathers.
	AstralPhoenix = {
		eyes = GOLD_GLOW,
		pieces = {
			wing("Feather", 2.0, 1.3, 0.5, 30, WHITE, "SmoothPlastic"),
			wing("Feather", 0.9, 0.5, 1.45, 55, FIRE, "Neon"),
			halo(1.75, 1.2, GOLD_GLOW, 0.2),
			P("Head", "Wedge", V(0.14, 0.7, 0.9), at(0, 0.95, 0.1), GOLD_GLOW, "Neon"),
			P("LowerTorso", "Block", V(0.25, 0.08, 1.8), at(0, -0.6, 1.2) * rot(30, 0, 0), GOLD, "Foil"),
			P("LowerTorso", "Block", V(0.2, 0.08, 1.4), at(0.4, -0.5, 1.0) * rot(30, 20, 0), WHITE, "Foil", true),
		},
	},
	-- Immortal + Lich: bone skin, gold crown, cape, rib collar, pauldrons, phylactery.
	EternalMonarch = {
		skin = BONE,
		eyes = LICH_GREEN,
		pieces = {
			P("Head", "Block", V(1.26, 0.14, 1.26), at(0, 0.55, 0), GOLD, "Metal"),
			P("Head", "Wedge", V(0.12, 0.55, 0.3), at(0, 0.88, -0.4), GOLD, "Metal"),
			P("Head", "Wedge", V(0.12, 0.4, 0.25), at(0.4, 0.8, -0.4), GOLD, "Metal", true),
			P("UpperTorso", "Block", V(1.9, 3.2, 0.08), at(0, -0.9, 0.58), rgb(48, 30, 44), "Fabric"),
			P("UpperTorso", "Wedge", V(0.1, 0.6, 0.7), at(0.55, 1.0, 0.3) * rot(0, 90, 0), BONE, "SmoothPlastic", true),
			P("UpperTorso", "Block", V(0.65, 0.3, 0.95), at(0.85, 0.85, 0), GOLD, "Metal", true),
			P("UpperTorso", "Block", V(0.3, 0.45, 0.15), at(0, 0.25, -0.54) * rot(0, 0, 45), LICH_GREEN, "Neon"),
		},
	},
	-- Dragonlord + Eldritch: void skin, violet wings, horns, tail, back tentacles, third eye.
	VoidDragon = {
		skin = VOID,
		eyes = RIFT,
		pieces = {
			wing("Bat", 2.1, 1.5, 0.45, 30, NEBULA, "Fabric"),
			P("Head", "Wedge", V(0.2, 0.55, 0.7), at(0.4, 0.85, 0.15), BLACK, "Slate", true),
			tail(1.5, 0.35, VOID, "Slate"),
			P(
				"UpperTorso",
				"Block",
				V(0.2, 1.6, 0.2),
				at(0.9, -0.2, 0.9) * rot(40, 0, -100),
				rgb(70, 50, 110),
				"SmoothPlastic",
				true
			),
			P("Head", "Ball", V(0.16, 0.2, 0.08), at(0, 0.4, -0.6), RIFT, "Neon"),
		},
	},
	-- Moonborn + Nightmare: black disc with a glowing rim behind the head, crescent, shadow wings, extra eyes.
	Eclipse = {
		skin = rgb(84, 80, 110),
		eyes = SILVER_GLOW,
		pieces = {
			P("Head", "Cylinder", V(0.05, 2.2, 2.2), at(0, 0.4, 0.8) * rot(0, 90, 0), SILVER_GLOW, "Neon"),
			P("Head", "Cylinder", V(0.07, 1.95, 1.95), at(0, 0.4, 0.76) * rot(0, 90, 0), BLACK, "SmoothPlastic"),
			P("Head", "Wedge", V(0.1, 0.5, 0.45), at(0.4, 1.0, 0) * rot(0, 90, 0), BLACK, "Slate", true),
			wing("Bat", 1.5, 1.2, 0.3, 20, BLACK, "Fabric", 0.4),
			P("Head", "Ball", V(0.1, 0.1, 0.06), at(0.3, 0.38, -0.6), SILVER_GLOW, "Neon", true),
		},
	},
	-- Aeon + Worldroot: bark skin, branch antlers, clock ring with hands, waist ring, heart knot.
	Chronowarden = {
		skin = BARK,
		eyes = GOLD_GLOW,
		pieces = {
			P("Head", "Block", V(0.16, 1.0, 0.16), at(0.85, 1.45, 0) * rot(0, 0, -15), BARK, "Wood", true),
			P("Head", "Block", V(0.12, 0.5, 0.12), at(1.2, 1.5, 0) * rot(0, 0, -60), BARK, "Wood", true),
			P("UpperTorso", "Cylinder", V(0.05, 2.6, 2.6), at(0, 0.3, 0.75) * rot(0, 90, 0), GOLD, "Glass", nil, 0.5),
			P("UpperTorso", "Block", V(0.1, 1.1, 0.06), at(0, 0.85, 0.8), GOLD_GLOW, "Neon"),
			P("UpperTorso", "Block", V(0.1, 0.8, 0.06), at(0.33, 0.5, 0.8) * rot(0, 0, -60), GOLD_GLOW, "Neon"),
			P("LowerTorso", "Cylinder", V(0.06, 3.4, 3.4), at(0, 0.1, 0) * rot(0, 0, 90), STAR, "Glass", nil, 0.6),
			P("UpperTorso", "Ball", V(0.4, 0.4, 0.2), at(0, 0.2, -0.5), LEAF_GLOW, "Neon"),
		},
	},
}

return {
	bodies = bodies,
	families = families,
	nodes = nodes,
	PART_BUDGET = 22,
}
