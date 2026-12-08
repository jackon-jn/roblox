--!strict
-- Class bonuses from the 4 equipped techniques (docs/ABILITY-REDESIGN.md section 7).
-- Domain: 2 from one domain = Attuned, 3-4 = Devoted (Attuned plus a perk). Group (Elemental / Mystic / Arcane):
-- 3 = Harmonised, 4 = Pure. Four different domains = Convergence. Pure data plus one pure function; the Combat
-- engine reads the returned modifiers. All bonuses stay under the engine clamps.

local Domains = require(script.Parent.Domains)
local Techniques = require(script.Parent.Techniques)

-- Modifier keys the engine reads (all optional):
--   statusSeconds = { [status] = extra seconds }   statusSlow = { [status] = extra slow fraction }
--   dot = { [status] = extra tick fraction }       stagger = fraction   displacement = fraction (push / pull)
--   lifesteal = fraction   hpCost = fraction less   reactionDamage = fraction   healing = fraction (heals,
--   shields, drains)   entityLife = fraction   entityHealth = fraction   moveCooldown = fraction less
--   constructCooldown = fraction less   rearBonus = fraction   airborne = fraction   boltSpeed = fraction
--   moveRange = fraction   recastSeconds = extra   decoySeconds = extra   delayedDamage = fraction
--   minionHealth = fraction   summonSlots = extra   turretRate = fraction   parryWindow = extra seconds
--   detonation = fraction   firstReaction = fraction (Convergence)   rootSeconds / phaseSeconds / revealSeconds = extra
--   allStatusSeconds / markSeconds = extra seconds on every status / every Mark-kind status
--   perk = a named special rule (collected in modifiers.perks)
export type Modifiers = { [string]: any }

export type Bonus = { name: string, text: string, modifiers: Modifiers }

export type DomainBonus = { attuned: Bonus, devoted: Bonus }

local function b(name: string, text: string, modifiers: Modifiers): Bonus
	return { name = name, text = text, modifiers = modifiers }
end

local DOMAIN: { [string]: DomainBonus } = {
	Fire = {
		attuned = b("Attuned", "Scorch lasts 2 s longer", { statusSeconds = { Scorch = 2 } }),
		devoted = b("Devoted", "Takedowns on Scorched enemies spread Scorch to 2 nearby", { perk = "ScorchSpread" }),
	},
	Water = {
		attuned = b("Attuned", "Pushes and pulls 25% stronger", { displacement = 0.25 }),
		devoted = b("Devoted", "Wet allies regenerate 1% HP/s", { perk = "WetRegen" }),
	},
	Frost = {
		attuned = b("Attuned", "Chill slows 5% more", { statusSlow = { Chill = 0.05 } }),
		devoted = b("Devoted", "Freeze lasts 0.3 s longer (not on players)", { perk = "LongFreeze" }),
	},
	Lightning = {
		attuned = b("Attuned", "Projectiles fly 20% faster", { boltSpeed = 0.2 }),
		devoted = b("Devoted", "Charged enemies take 10% more from chains", { perk = "ChargedChains" }),
	},
	Earth = {
		attuned = b("Attuned", "20% more stagger", { stagger = 0.2 }),
		devoted = b("Devoted", "Armor and walls have 20% more HP", { entityHealth = 0.2 }),
	},
	Wind = {
		attuned = b("Attuned", "Movement techniques recharge 10% faster", { moveCooldown = 0.1 }),
		devoted = b("Devoted", "10% more damage while airborne", { airborne = 0.1 }),
	},
	Nature = {
		attuned = b("Attuned", "Roots hold 0.1 s longer", { rootSeconds = 0.1 }),
		devoted = b("Devoted", "Your heals leave a small regrowth patch", { perk = "Regrowth" }),
	},
	Metal = {
		attuned = b("Attuned", "Conductive lasts 2 s longer", { statusSeconds = { Conductive = 2 } }),
		devoted = b("Devoted", "Guard breaks (Fractured) last 0.5 s longer", { statusSeconds = { Fractured = 0.5 } }),
	},
	Light = {
		attuned = b("Attuned", "Reveals last 1 s longer", { revealSeconds = 1 }),
		devoted = b("Devoted", "Your heals also give a small shield", { perk = "HealShield" }),
	},
	Shadow = {
		attuned = b("Attuned", "10% more damage from behind", { rearBonus = 0.1 }),
		devoted = b("Devoted", "Hidden for 0.5 s after a takedown", { perk = "TakedownStealth" }),
	},
	Blood = {
		attuned = b("Attuned", "Lifesteal 20% stronger (cap kept)", { lifesteal = 0.2 }),
		devoted = b("Devoted", "HP costs 25% lower", { hpCost = 0.25 }),
	},
	Poison = {
		attuned = b("Attuned", "Toxin ticks 15% harder", { dot = { Toxin = 0.15 } }),
		devoted = b("Devoted", "Takedowns on Toxined enemies spread Toxin", { perk = "ToxinSpread" }),
	},
	Spirit = {
		attuned = b("Attuned", "Soulmarked lasts 1 s longer", { statusSeconds = { Soulmarked = 1 } }),
		devoted = b("Devoted", "Phase effects last 0.2 s longer", { phaseSeconds = 0.2 }),
	},
	Undead = {
		attuned = b("Attuned", "Minions have 15% more HP", { minionHealth = 0.15 }),
		devoted = b("Devoted", "One more summon slot", { summonSlots = 1 }),
	},
	Beast = {
		attuned = b("Attuned", "Hunted lasts 2 s longer", { statusSeconds = { Hunted = 2 } }),
		devoted = b("Devoted", "10% faster while moving toward a Hunted enemy", { perk = "HuntSpeed" }),
	},
	Mind = {
		attuned = b("Attuned", "Interrupt silences last 0.2 s longer", { statusSeconds = { Silenced = 0.2 } }),
		devoted = b("Devoted", "Parry window 0.1 s longer", { parryWindow = 0.1 }),
	},
	Force = {
		attuned = b("Attuned", "Knockback 20% stronger", { displacement = 0.2 }),
		devoted = b("Devoted", "Slamming an enemy into a wall staggers it more", { perk = "WallSlam" }),
	},
	Gravity = {
		attuned = b("Attuned", "Pulls 20% stronger", { displacement = 0.2 }),
		devoted = b("Devoted", "Weighted also slows 10%", { statusSlow = { Weighted = 0.1 } }),
	},
	Space = {
		attuned = b("Attuned", "Teleport range 15% longer", { moveRange = 0.15 }),
		devoted = b("Devoted", "Recast windows 1 s longer", { recastSeconds = 1 }),
	},
	Time = {
		attuned = b("Attuned", "Delayed hits deal 10% more", { delayedDamage = 0.1 }),
		devoted = b("Devoted", "Recall also restores 10% energy", { perk = "RecallEnergy" }),
	},
	Sound = {
		attuned = b("Attuned", "10% more stagger", { stagger = 0.1 }),
		devoted = b("Devoted", "Silences last 0.2 s longer", { statusSeconds = { Silenced = 0.2 } }),
	},
	Illusion = {
		attuned = b("Attuned", "Decoys last 2 s longer", { decoySeconds = 2 }),
		devoted = b("Devoted", "First hit from stealth or a decoy swap deals 15% more", { perk = "AmbushHit" }),
	},
	Rune = {
		attuned = b("Attuned", "Inscribed lasts 2 s longer", { statusSeconds = { Inscribed = 2 } }),
		devoted = b("Devoted", "Detonations deal 15% more", { detonation = 0.15 }),
	},
	Construct = {
		attuned = b("Attuned", "Constructs have 20% more HP", { entityHealth = 0.2 }),
		devoted = b("Devoted", "Turrets fire 15% faster", { turretRate = 0.15 }),
	},
}

local GROUP: { [string]: { harmonised: Bonus, pure: Bonus } } = {
	Elemental = {
		harmonised = b("Harmonised", "Reactions you trigger deal 10% more", { reactionDamage = 0.1 }),
		pure = b(
			"Pure",
			"Reactions deal 15% more; statuses last 1 s longer",
			{ reactionDamage = 0.15, allStatusSeconds = 1 }
		),
	},
	Mystic = {
		harmonised = b("Harmonised", "Heals, shields and drains 10% stronger", { healing = 0.1 }),
		pure = b(
			"Pure",
			"Heals, shields and drains 15% stronger; marks last 1 s longer",
			{ healing = 0.15, markSeconds = 1 }
		),
	},
	Arcane = {
		harmonised = b("Harmonised", "Fields, walls, traps and summons last 20% longer", { entityLife = 0.2 }),
		pure = b("Pure", "They last 30% longer and recharge 10% faster", { entityLife = 0.3, constructCooldown = 0.1 }),
	},
}

local CONVERGENCE =
	b("Convergence", "4+ techniques, each from a different domain: the first reaction of each cast deals 10% more", {
		firstReaction = 0.1,
	})

export type Active = {
	bonuses: { { source: string, bonus: Bonus } }, -- e.g. { source = "Fire", bonus = Attuned }
	modifiers: Modifiers, -- all active modifiers merged (numbers add, tables merge by key)
}

local function merge(into: Modifiers, from: Modifiers)
	for key, value in from do
		if type(value) == "table" then
			local target = into[key] or {}
			for inner, amount in value do
				target[inner] = (target[inner] or 0) + amount
			end
			into[key] = target
		elseif type(value) == "number" then
			into[key] = (into[key] or 0) + value
		else
			local perks = into.perks or {}
			perks[value] = true
			into.perks = perks
		end
	end
end

--[[
	The bonuses a loadout earns. `ids` are technique ids (empty strings and unknown ids are ignored).
]]
local function active(ids: { string }): Active
	local domainCount: { [string]: number } = {}
	local groupCount: { [string]: number } = {}
	local distinct, total = 0, 0
	for _, id in ids do
		local technique = Techniques.byId[id]
		if technique then
			total += 1
			if domainCount[technique.domain] == nil then
				distinct += 1
			end
			domainCount[technique.domain] = (domainCount[technique.domain] or 0) + 1
			local group = Domains.byId[technique.domain].group
			groupCount[group] = (groupCount[group] or 0) + 1
		end
	end
	local result: Active = { bonuses = {}, modifiers = {} }
	local function add(source: string, bonus: Bonus)
		table.insert(result.bonuses, { source = source, bonus = bonus })
		merge(result.modifiers, bonus.modifiers)
	end
	for _, domain in Domains.list do
		local count = domainCount[domain.id] or 0
		if count >= 2 then
			add(domain.id, DOMAIN[domain.id].attuned)
		end
		if count >= 3 then
			add(domain.id, DOMAIN[domain.id].devoted)
		end
	end
	for _, group in { "Elemental", "Mystic", "Arcane" } do
		local count = groupCount[group] or 0
		if count >= 4 then
			add(group, GROUP[group].pure)
		elseif count >= 3 then
			add(group, GROUP[group].harmonised)
		end
	end
	-- every equipped technique from a different domain (at least 4 of them)
	if total >= 4 and distinct == total then
		add("Mixed", CONVERGENCE)
	end
	return result
end

return {
	domains = DOMAIN,
	groups = GROUP,
	convergence = CONVERGENCE,
	active = active,
}
