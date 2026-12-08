--!strict
-- Headless spec for the character creator options and affinity signatures.
local Options = require(script.Parent.Options)
local Signatures = require(script.Parent.Signatures)
local Affinities = require(script.Parent.Parent.Affinity.Affinities)

assert(#Options.SKIN == 8, "8 skin tones")
assert(#Options.HAIR_STYLES == 7, "7 hair styles")
assert(#Options.HAIR_COLORS == 10, "10 hair colours")
assert(#Options.FACES.Boy == 6 and #Options.FACES.Girl == 6, "6 faces per body")
assert(#Options.STARTER_OUTFITS == 3, "3 starter outfits")

assert(Options.valid(Options.DEFAULT, nil), "default look is valid")
local look = table.clone(Options.DEFAULT)
look.Skin = 9
assert(not Options.valid(look, nil), "skin out of range")
look = table.clone(Options.DEFAULT)
look.Hair = 1.5
assert(not Options.valid(look, nil), "fractional index")
look = table.clone(Options.DEFAULT)
look.Body = "Dragon"
assert(not Options.valid(look, nil), "unknown body")
look = table.clone(Options.DEFAULT)
look.Outfit = "AngelRobe"
assert(not Options.valid(look, nil), "unowned outfit")
assert(Options.valid(look, { AngelRobe = true }), "owned earned outfit")
assert(not Options.valid("look", nil), "not a table")

-- every affinity resolves to a signature, and every piece names a colour
for _, affinity in Affinities.list do
	local signature = Signatures.forAffinity(affinity.id)
	for _, piece in signature.pieces do
		assert(
			type(piece[1]) == "string" and typeof(piece[2]) == "Color3",
			`{affinity.id}: piece needs a name and colour`
		)
	end
	if signature.eyes then
		assert(Signatures.EYES[signature.eyes] ~= nil, `{affinity.id}: unknown eye overlay {signature.eyes}`)
	end
end
-- the tint keeps the player's brightness order (darker stays darker)
local light = Signatures.tinted(Options.SKIN[1], Signatures.forAffinity("Demon").tint)
local dark = Signatures.tinted(Options.SKIN[8], Signatures.forAffinity("Demon").tint)
local _, _, vl = light:ToHSV()
local _, _, vd = dark:ToHSV()
assert(vl > vd, "tint keeps dark skin darker")

return nil
