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

-- every modifier key and perk the Combat engine reads; a bonus using any other key would silently do nothing
local WIRED = "statusSeconds statusSlow dot stagger displacement lifesteal hpCost reactionDamage healing entityLife "
	.. "entityHealth moveCooldown constructCooldown rearBonus airborne boltSpeed moveRange recastSeconds decoySeconds "
	.. "delayedDamage minionHealth summonSlots turretRate parryWindow detonation firstReaction rootSeconds phaseSeconds "
	.. "revealSeconds allStatusSeconds markSeconds "
local PERKS = "ScorchSpread WetRegen LongFreeze ChargedChains Regrowth HealShield TakedownStealth ToxinSpread HuntSpeed "
	.. "WallSlam RecallEnergy AmbushHit "

local function checkWired(bonus: Resonance.Bonus)
	for key, value in bonus.modifiers do
		if key == "perk" then
			assert(string.find(PERKS, `{value} `, 1, true), `perk {value} is not wired in Combat`)
		else
			assert(string.find(WIRED, `{key} `, 1, true), `modifier {key} is not wired in Combat`)
		end
	end
end

return function()
	for _, domain in Domains.list do
		assert(Resonance.domains[domain.id], `{domain.id} has no domain bonus`)
		checkWired(Resonance.domains[domain.id].attuned)
		checkWired(Resonance.domains[domain.id].devoted)
	end
	for _, group in Resonance.groups do
		checkWired(group.harmonised)
		checkWired(group.pure)
	end
	checkWired(Resonance.convergence)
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
