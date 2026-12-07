--!strict
-- Headless spec for ComboLookup: recipes, status setters, hit lookups and the loadout filter.
local ComboLookup = require(script.Parent.ComboLookup)
local Reactions = require(script.Parent.Reactions)

local function count(map: { [string]: boolean }): number
	local total = 0
	for _ in map do
		total += 1
	end
	return total
end

return function()
	-- every reaction has a recipe of one or two named terms
	for _, reaction in Reactions.list do
		local recipes = ComboLookup.recipes(reaction)
		assert(#recipes >= 1, `{reaction.id} has no recipe`)
		for _, terms in recipes do
			assert(#terms >= 1 and #terms <= 2, `{reaction.id} recipe needs 1 or 2 terms`)
			for _, term in terms do
				assert(term.text ~= "" and term.color, `{reaction.id} has an empty term`)
			end
		end
		assert(ComboLookup.color(reaction), `{reaction.id} has no colour`)
	end
	assert(
		ComboLookup.summary(Reactions.byName["Steam Veil"]) == "Steam burst and a cloud that hides you from enemies.",
		"summary drops the recipe"
	)
	local steam = ComboLookup.recipes(Reactions.byName["Steam Veil"])
	assert(steam[1][1].text == "Wet" and steam[1][2].text == "Fire", "Steam Veil is Wet + Fire")
	assert(#ComboLookup.recipes(Reactions.byName["Shatter"]) == 2, "Shatter has two recipes")
	assert(ComboLookup.recipes(Reactions.byName["Sigil Detonation"])[1][2].text == "any non-Rune hit", "R35 trigger")

	-- hit lookups follow the server's rules
	local function hitName(statuses: { string }, domain: string): string?
		local reaction = ComboLookup.hitReaction(statuses, domain)
		return reaction and reaction.name
	end
	assert(hitName({ "Wet" }, "Fire") == "Steam Veil", "Wet + Fire")
	assert(hitName({ "Scorch", "Wet" }, "Frost") == "Freeze", "Wet + Frost with another status present")
	assert(hitName({ "Wet" }, "Earth") == nil, "Wet + Earth is no reaction")
	assert(hitName({}, "Fire") == nil, "no status, no reaction")
	assert(hitName({ "Inscribed" }, "Fire") == "Sigil Detonation", "Inscribed + any")
	assert(hitName({ "Inscribed" }, "Rune") == nil, "Inscribed + Rune is excepted")
	assert(hitName({ "~Wet" }, "Fire") == nil, "affinity marks are not statuses")

	-- setters: the primary domain first, then technique overrides
	local wet = ComboLookup.setters("Wet")
	assert(wet[1].domain == "Water" and wet[1].technique == nil, "Water applies Wet")
	local oil = ComboLookup.setters("Oilcoat")
	assert(#oil == 1 and oil[1].technique ~= nil, "Oilcoat comes from one technique override")
	assert(#ComboLookup.setters("Frozen") == 0, "Frozen is only made by a reaction")

	-- loadout filter: needs two different techniques
	assert(count(ComboLookup.loadoutCombos({})) == 0, "empty loadout does nothing")
	assert(count(ComboLookup.loadoutCombos({ "Water.TidalShot", "", "", "" })) == 0, "one technique cannot combo")
	local combos = ComboLookup.loadoutCombos({ "Water.TidalShot", "Fire.EmberBolt", "", "" })
	assert(combos.R01 and not combos.R02 and not combos.R03, "Water + Fire does Steam Veil only among the Wet combos")
	-- a non-damaging technique sets up but never triggers
	assert(not ComboLookup.loadoutCombos({ "Rune.GlyphBolt", "Water.RainCircle" }).R35, "non-damaging trigger")
	assert(ComboLookup.loadoutCombos({ "Rune.GlyphBolt", "Water.TidalShot" }).R35, "damaging trigger")
	-- field combos need techniques that really place fields
	local Techniques = require(script.Parent.Techniques)
	local function fieldOf(domain: string): string
		for _, technique in Techniques.list do
			if technique.domain == domain and technique.frame == "Field" then
				return technique.id
			end
		end
		error(`no Field technique in {domain}`)
	end
	assert(not ComboLookup.loadoutCombos({ "Water.TidalShot", "Frost.IceNeedle" }).R09, "bolts make no Ice Lane")
	assert(ComboLookup.loadoutCombos({ fieldOf("Water"), fieldOf("Frost") }).R09, "two fields make Ice Lane")
	assert(not ComboLookup.loadoutCombos({ "Frost.IceNeedle", "Fire.EmberBolt" }).R10, "a bolt is no construct")
	assert(ComboLookup.loadoutCombos({ "Frost.GlacierWall", "Fire.EmberBolt" }).R10, "wall + Fire melts")
	local rune = ComboLookup.loadoutCombos({ "Rune.GlyphBolt", "Rune.GlyphBolt" })
	assert(not rune.R35, "the same technique twice is not a combo")
end
