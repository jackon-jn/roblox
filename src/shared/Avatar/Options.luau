--!strict
-- Character creator options (docs/MVP-SPEC.md "Character looks"): what a player may pick for their base look, and
-- the check the server runs on every saved look. Asset ids for faces and outfits are filled in by tools/looks after
-- uploading; the 3D templates they point at live in ServerStorage.CharacterKit.

local rgb = Color3.fromRGB

export type Look = {
	Body: string, -- "Boy" | "Girl"
	Skin: number, -- index into SKIN
	Face: number, -- index into FACES[Body]
	Hair: number, -- index into HAIR_STYLES
	HairColor: number, -- index into HAIR_COLORS
	Outfit: string, -- an outfit id: a starter outfit or one the player earned
}

local Options = {}

Options.BODIES = { "Boy", "Girl" }

Options.SKIN = {
	rgb(255, 224, 196),
	rgb(245, 205, 170),
	rgb(234, 184, 146),
	rgb(214, 160, 118),
	rgb(189, 133, 92),
	rgb(156, 104, 70),
	rgb(118, 78, 52),
	rgb(86, 56, 38),
}

Options.HAIR_STYLES = { "short", "spiky", "long", "ponytail", "bun", "swept", "slick" }

Options.HAIR_COLORS = {
	rgb(28, 24, 26), -- black
	rgb(70, 46, 30), -- dark brown
	rgb(110, 72, 44), -- brown
	rgb(160, 110, 62), -- light brown
	rgb(232, 200, 112), -- blond
	rgb(150, 58, 30), -- auburn
	rgb(200, 90, 40), -- ginger
	rgb(220, 220, 228), -- white
	rgb(130, 130, 140), -- grey
	rgb(120, 40, 60), -- wine
}

-- Face stickers per body (Decal textures for the head's front), 6 each.
-- Face stickers (art/characters/faces.py -> tools/looks/custom_layers.py face -> upload.py), in creator order:
-- friendly, determined, confident, calm, happy grin, stern.
Options.FACES = {
	Boy = {
		"rbxassetid://100995097561276",
		"rbxassetid://103473807195558",
		"rbxassetid://92049347635228",
		"rbxassetid://114328211527661",
		"rbxassetid://133497178471171",
		"rbxassetid://97852778588246",
	},
	Girl = {
		"rbxassetid://122246635353931",
		"rbxassetid://83864779927847",
		"rbxassetid://78701167276241",
		"rbxassetid://91103933965250",
		"rbxassetid://130068979356291",
		"rbxassetid://126872248758348",
	},
}

-- Starter outfits everyone owns. Earned outfits (from affinities) are added to PlayerData Avatar.Outfits.
Options.STARTER_OUTFITS = { "linen", "leather", "wool" }

Options.DEFAULT = { Body = "Boy", Skin = 2, Face = 1, Hair = 1, HairColor = 2, Outfit = "linen" } :: Look

local function index(value: any, count: number): boolean
	return type(value) == "number" and value == math.floor(value) and value >= 1 and value <= count
end

--[[
	True when `look` is a complete, in-range look whose outfit the player owns (`owned` = earned outfit ids).
	Used by the server on Avatar.SaveLook; never trusts the client.
]]
function Options.valid(look: any, owned: { [string]: boolean }?): boolean
	if type(look) ~= "table" then
		return false
	end
	if look.Body ~= "Boy" and look.Body ~= "Girl" then
		return false
	end
	if not (index(look.Skin, #Options.SKIN) and index(look.Face, #Options.FACES[look.Body])) then
		return false
	end
	if not (index(look.Hair, #Options.HAIR_STYLES) and index(look.HairColor, #Options.HAIR_COLORS)) then
		return false
	end
	if type(look.Outfit) ~= "string" then
		return false
	end
	return table.find(Options.STARTER_OUTFITS, look.Outfit) ~= nil or (owned ~= nil and owned[look.Outfit] == true)
end

return Options
