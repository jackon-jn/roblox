--!strict
-- Headless spec for class bonuses: thresholds and merging.
local Domains = require(script.Parent.Domains)
local Resonance = require(script.Parent.Resonance)

local function names(active: Resonance.Active): string
	local list = {}
	for _, entry in active.bonuses do
		table.insert(list, `{entry.source}:{entry.bonus.name}`)
	end
	table.sort(list)
	return table.concat(list, ",")
end

return function()
	for _, domain in Domains.list do
		assert(Resonance.domains[domain.id], `{domain.id} has no domain bonus`)
	end
	-- 2 Fire + 2 Water: both Attuned, Elemental Pure (4 of the group)
	local twoTwo = Resonance.active({ "Fire.EmberBolt", "Fire.FlameSweep", "Water.TidalShot", "Water.Wavebreak" })
	assert(names(twoTwo) == "Elemental:Pure,Fire:Attuned,Water:Attuned", names(twoTwo))
	assert(twoTwo.modifiers.statusSeconds.Scorch == 2 and twoTwo.modifiers.displacement == 0.25, "attuned modifiers")
	assert(twoTwo.modifiers.reactionDamage == 0.15, "Elemental Pure reaction bonus")
	-- 3 Fire + 1 Light: Fire Attuned + Devoted, Elemental Harmonised
	local devoted = Resonance.active({ "Fire.EmberBolt", "Fire.FlameSweep", "Fire.CinderField", "Light.Sunray" })
	assert(names(devoted) == "Elemental:Harmonised,Fire:Attuned,Fire:Devoted", names(devoted))
	assert(devoted.modifiers.perks.ScorchSpread == true, "Fire Devoted perk")
	-- 4 different domains from 3 groups: Convergence only
	local mixed = Resonance.active({ "Fire.EmberBolt", "Light.Sunray", "Space.Blink", "Water.TidalShot" })
	assert(names(mixed) == "Mixed:Convergence", names(mixed))
	-- empty and partial loadouts earn nothing
	assert(#Resonance.active({ "", "", "", "" }).bonuses == 0, "empty loadout")
	assert(#Resonance.active({ "Fire.EmberBolt", "", "Nope.Nothing", "" }).bonuses == 0, "partial loadout")
end
