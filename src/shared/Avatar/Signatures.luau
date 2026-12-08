--!strict
-- Affinity signatures (decisions.md 2026-12-08): what the active affinity adds on top of the player's own look.
-- Grows with tier: Tier 1 subtle (eyes, small pieces, skin tint for strong types), Tier 2 one bigger piece, Tier 3
-- wings / crowns / big pieces. Hair, face and outfit always stay the player's. Pieces name kit meshes in
-- ReplicatedStorage.CharacterKit (built by art/characters/kit.py). An affinity without an entry uses its family's
-- Tier 1 entry, so every node has a signature from day one.

local Affinities = require(script.Parent.Parent.Affinity.Affinities)

local rgb = Color3.fromRGB

export type Tint = { hue: number, sat: number, amount: number } -- moves the player's skin toward hue/sat by amount
export type Signature = {
	tint: Tint?,
	eyes: string?, -- eye overlay key in Signatures.EYES
	pieces: { { string | Color3 } }, -- { kit piece name, colour }
}

local BLACK = rgb(24, 20, 22)

local Signatures = {}

-- Eye overlay decal textures, filled in by tools/looks after uploading.
Signatures.EYES = {
	yellow = "rbxassetid://129116834309391",
	red = "rbxassetid://83004030680196",
	cyan = "rbxassetid://129564178368166",
	violet = "rbxassetid://99667265695145",
	gold = "rbxassetid://124172155015576",
}

local LIST: { [string]: Signature } = {
	Unbound = { pieces = {} },
	Angel = { eyes = "gold", pieces = { { "Halo", rgb(255, 214, 90) }, { "WingsFeather", rgb(244, 241, 234) } } },
	Demon = {
		tint = { hue = 0.0, sat = 0.75, amount = 0.8 },
		eyes = "yellow",
		pieces = { { "HornsSmall", BLACK }, { "TailSpade", rgb(150, 30, 30) } },
	},
	Archdemon = {
		tint = { hue = 0.0, sat = 0.8, amount = 0.85 },
		eyes = "yellow",
		pieces = { { "HornsBig", BLACK }, { "ShoulderSpike", rgb(40, 30, 34) }, { "TailSpade", rgb(140, 25, 25) } },
	},
	Abyssal = {
		tint = { hue = 0.98, sat = 0.85, amount = 0.9 },
		eyes = "yellow",
		pieces = { { "HornCrown", BLACK }, { "WingsBat", rgb(60, 12, 24) }, { "TailSpade", rgb(90, 14, 24) } },
	},
	Elf = { pieces = { { "EarsElf", rgb(240, 200, 168) } } },
	Druid = { pieces = { { "Antlers", rgb(122, 90, 58) } } },
	Vampire = { tint = { hue = 0.0, sat = 0.04, amount = 0.7 }, eyes = "red", pieces = {} },
	Dragonkin = {
		tint = { hue = 0.47, sat = 0.35, amount = 0.25 },
		eyes = "gold",
		pieces = { { "HornsDragon", rgb(47, 111, 106) }, { "TailDragon", rgb(47, 138, 126) } },
	},
	Wraith = {
		tint = { hue = 0.58, sat = 0.15, amount = 0.6 },
		eyes = "cyan",
		pieces = { { "Hood", rgb(44, 46, 54) } },
	},
	Voidborn = { tint = { hue = 0.72, sat = 0.55, amount = 0.75 }, eyes = "violet", pieces = {} },
}

-- Tier 1 node of each family: the fallback for nodes without their own entry yet.
local FAMILY_BASE: { [string]: string } = {
	Celestial = "Angel",
	Infernal = "Demon",
	Sylvan = "Elf",
	Verdant = "Druid",
	Crimson = "Vampire",
	Draconic = "Dragonkin",
	Spectral = "Wraith",
	Cosmic = "Voidborn",
}

Signatures.list = LIST
Signatures.familyBase = FAMILY_BASE

--[[
	The signature for an affinity id: its own entry, else its family's Tier 1 entry, else nothing.
]]
function Signatures.forAffinity(id: string): Signature
	if LIST[id] then
		return LIST[id]
	end
	local affinity = Affinities.byId[id]
	local base = affinity and FAMILY_BASE[affinity.family]
	return (base and LIST[base]) or { pieces = {} }
end

--[[
	The player's skin colour after the affinity's tint: hue and saturation move toward the tint, brightness keeps the
	player's own tone (so a darker player becomes a darker red demon).
]]
function Signatures.tinted(skin: Color3, tint: Tint?): Color3
	if tint == nil then
		return skin
	end
	local h, s, v = skin:ToHSV()
	local hue = h + (tint.hue - h) * tint.amount
	return Color3.fromHSV(hue % 1, s + (tint.sat - s) * tint.amount, v * (1 - 0.25 * tint.amount))
end

return Signatures
