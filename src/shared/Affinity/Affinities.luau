--!strict
-- The affinity registry from the Affinity System GDD: Unbound, 8 families x 7 nodes and 8 Convergent hybrids.
-- Data only. A normal node also gets its ancestors' attributes and effects (the engine sums the lineage,
-- siblings never); a hybrid (tier 4) gets only its own lists. All numbers are starting proposals.

export type Effect = { p: string, [string]: any }

export type Affinity = {
	id: string,
	name: string,
	family: string,
	tier: number,
	parents: { string },
	level: number,
	text: string,
	objective: string,
	attributes: { [string]: number },
	effects: { Effect },
}

local LEVELS = { [0] = 1, [1] = 10, [2] = 30, [3] = 60, [4] = 100 }
local HYBRID_OBJECTIVE = "Master both parents and clear the convergence trial"

local function node(
	id: string,
	name: string,
	family: string,
	tier: number,
	parents: { string },
	text: string,
	objective: string,
	attributes: { [string]: number },
	effects: { Effect }
): Affinity
	return {
		id = id,
		name = name,
		family = family,
		tier = tier,
		parents = parents,
		level = LEVELS[tier],
		text = text,
		objective = objective,
		attributes = attributes,
		effects = effects,
	}
end

local function hybrid(
	id: string,
	name: string,
	parents: { string },
	text: string,
	attributes: { [string]: number },
	effects: { Effect }
): Affinity
	return node(id, name, "Convergent", 4, parents, text, HYBRID_OBJECTIVE, attributes, effects)
end

local LIST: { Affinity } = {
	node("Unbound", "Unbound", "None", 0, {}, "The starting state: no affinity bonuses.", "None.", {}, {}),

	-- Celestial: divinity, protection, purification, justice
	node(
		"Angel",
		"Angel",
		"Celestial",
		1,
		{},
		"Healing received, periodic shielding and holy effects on ability hits.",
		"Rescue endangered NPCs.",
		{ healing = 0.06, defense = 0.03 },
		{ { p = "ShieldOnHit", coef = 0.08, icd = 4 } }
	),
	node(
		"Archangel",
		"Archangel",
		"Celestial",
		2,
		{ "Angel" },
		"Defence, low-health protection and shields from ability damage.",
		"Protect a sanctuary from enemy waves.",
		{ defense = 0.06, maxHealth = 0.04 },
		{ { p = "LastStand", below = 0.3, reduction = 0.15 } }
	),
	node(
		"Cherubim",
		"Cherubim",
		"Celestial",
		2,
		{ "Angel" },
		"Regeneration, status resistance and supportive ability effects.",
		"Purify corrupted monuments.",
		{ regen = 0.003, healing = 0.05, staggerResist = 0.04 },
		{ { p = "Cleanse", interval = 20 } }
	),
	node(
		"Seraphim",
		"Seraphim",
		"Celestial",
		3,
		{ "Archangel" },
		"Divine marks, enhanced shields and periodic cleansing.",
		"Defeat a celestial guardian.",
		{ power = 0.04, defense = 0.04, healing = 0.03 },
		{
			{ p = "MarkOnHit", mark = "DivineMark", hits = 3, heal = 0.02, damage = 0.1 },
			{ p = "Cleanse", interval = 15 },
		}
	),
	node(
		"Valkyrie",
		"Valkyrie",
		"Celestial",
		3,
		{ "Archangel" },
		"Mobility, defence after takedowns and empowered finishing hits.",
		"Complete an aerial combat trial.",
		{ speed = 0.06, defense = 0.04 },
		{ { p = "Finisher", below = 0.3, bonus = 0.1 }, { p = "HealOnTakedown", frac = 0.04 } }
	),
	node(
		"Divine",
		"Divine",
		"Celestial",
		3,
		{ "Cherubim" },
		"Recovery, crowd-control resistance and protection for nearby allies.",
		"Defend the Sacred Temple.",
		{ regen = 0.003, staggerResist = 0.06, healing = 0.04 },
		{ { p = "AllyAura", radius = 20, heal = 0.005, mitigation = 0.08 } }
	),
	node(
		"Oracle",
		"Oracle",
		"Celestial",
		3,
		{ "Cherubim" },
		"Occasional attack evasion, cooldown recovery and predictive indicators.",
		"Complete a foresight and reaction trial.",
		{ cooldown = 0.06, energyRegen = 0.05 },
		{ { p = "Evasion", chance = 0.08 }, { p = "CooldownRefund", chance = 0.1, frac = 0.2 } }
	),

	-- Infernal: aggression, destruction, sacrifice, fear
	node(
		"Demon",
		"Demon",
		"Infernal",
		1,
		{},
		"Damage at reduced health, aggression stacks and finishing damage.",
		"Defeat enemies in the Infernal Arena.",
		{ power = 0.05, crit = 0.03 },
		{ { p = "Finisher", below = 0.25, bonus = 0.1 }, { p = "Berserk", below = 0.4, bonus = 0.08 } }
	),
	node(
		"Archdemon",
		"Archdemon",
		"Infernal",
		2,
		{ "Demon" },
		"Stagger power, stacking combat damage and empowered heavy hits.",
		"Defeat a stronger enemy.",
		{ power = 0.05, staggerResist = 0.05 },
		{ { p = "Stacks", on = "Hit", max = 5, bonus = 0.02, decay = 4 } }
	),
	node(
		"Incubus",
		"Incubus",
		"Infernal",
		2,
		{ "Demon" },
		"Resource recovery, weakening marks and restoration on marked hits.",
		"Overcome an illusion trial.",
		{ energyRegen = 0.08, healing = 0.03 },
		{ { p = "MarkOnHit", mark = "Weaken", hits = 3, heal = 0.02, damage = 0 } }
	),
	node(
		"Abyssal",
		"Abyssal",
		"Infernal",
		3,
		{ "Archdemon" },
		"Absorption meter, partial mitigation and charged attacks.",
		"Survive the Abyssal Depths.",
		{ defense = 0.05, maxHealth = 0.05 },
		{ { p = "AbsorbShield", frac = 0.1, icd = 6 }, { p = "Mitigation", frac = 0.05 } }
	),
	node(
		"Hellborn",
		"Hellborn",
		"Infernal",
		3,
		{ "Archdemon" },
		"Burn resistance, scorch stacks and occasional impact explosions.",
		"Defeat the Infernal Warden.",
		{ power = 0.05, defense = 0.04 },
		{
			{ p = "MarkOnHit", mark = "Scorchbrand", hits = 3, heal = 0, damage = 0.12 },
			{ p = "ExplodeOnHit", chance = 0.1, coef = 0.25, radius = 8 },
		}
	),
	node(
		"Nightmare",
		"Nightmare",
		"Infernal",
		3,
		{ "Incubus" },
		"Evasion, fear buildup and accuracy disruption.",
		"Complete a dungeon with limited vision.",
		{ speed = 0.05, crit = 0.04 },
		{ { p = "Evasion", chance = 0.08 }, { p = "SlowOnHit", slow = 0.1, duration = 2, icd = 6 } }
	),
	node(
		"Maleficar",
		"Maleficar",
		"Infernal",
		3,
		{ "Incubus" },
		"Debuff duration, curse stacking and damage against weakened targets.",
		"Defeat three cursed guardians.",
		{ power = 0.05, energyRegen = 0.05 },
		{
			{ p = "DebuffDuration", bonus = 0.2 },
			{ p = "MarkOnHit", mark = "Curse", hits = 2, heal = 0, damage = 0.12 },
		}
	),

	-- Sylvan: precision, agility, enchantment, adaptability
	node(
		"Elf",
		"Elf",
		"Sylvan",
		1,
		{},
		"Critical chance, stamina and accurate-hit bonuses.",
		"Complete the forest hunter trial.",
		{ crit = 0.04, stamina = 0.06 },
		{ { p = "Precision", hits = 2, bonus = 0.05 } }
	),
	node(
		"HighElf",
		"High Elf",
		"Sylvan",
		2,
		{ "Elf" },
		"Resource efficiency, critical effects and consecutive-hit bonuses.",
		"Complete an accuracy challenge.",
		{ energyRegen = 0.06, crit = 0.04 },
		{ { p = "Stacks", on = "Hit", max = 4, bonus = 0.02, decay = 4 } }
	),
	node(
		"DarkElf",
		"Dark Elf",
		"Sylvan",
		2,
		{ "Elf" },
		"Evasion, flanking and opening-hit damage.",
		"Complete a stealth mission.",
		{ speed = 0.05, crit = 0.04 },
		{ { p = "Evasion", chance = 0.06 } }
	),
	node(
		"AetherElf",
		"Aether Elf",
		"Sylvan",
		3,
		{ "HighElf" },
		"Cooldown efficiency, regeneration and empowered casts after dodges.",
		"Recover ancient magical relics.",
		{ cooldown = 0.06, regen = 0.003, energyRegen = 0.03 },
		{ { p = "EmpowerAfterDodge", bonus = 0.12, window = 3 }, { p = "CooldownRefund", chance = 0.08, frac = 0.15 } }
	),
	node(
		"Fae",
		"Fae",
		"Sylvan",
		3,
		{ "HighElf" },
		"Agility, enemy disruption and chance-based ability echoes.",
		"Complete the Fae labyrinth.",
		{ speed = 0.06, stamina = 0.05 },
		{ { p = "Echo", chance = 0.1, coef = 0.2 }, { p = "SlowOnHit", slow = 0.1, duration = 1.5, icd = 6 } }
	),
	node(
		"Drow",
		"Drow",
		"Sylvan",
		3,
		{ "DarkElf" },
		"Critical damage, back-hit bonuses and concealment after takedowns.",
		"Defeat the Underground Assassin.",
		{ crit = 0.06, power = 0.04 },
		{ { p = "Flank", bonus = 0.12 }, { p = "ConcealOnTakedown", duration = 3 } }
	),
	node(
		"Moonborn",
		"Moonborn",
		"Sylvan",
		3,
		{ "DarkElf" },
		"Evasion recovery, alternating offence/defence and lunar marks.",
		"Complete the Moonlight Sanctuary trial.",
		{ stamina = 0.05, defense = 0.03, power = 0.03 },
		{
			{ p = "MarkOnHit", mark = "LunarMark", hits = 3, heal = 0.015, damage = 0.08 },
			{ p = "EnergyOnDodge", amount = 10 },
		}
	),

	-- Verdant: nature, regeneration, adaptation, endurance
	node(
		"Druid",
		"Druid",
		"Verdant",
		1,
		{},
		"Regeneration, environmental resistance and slowing marks.",
		"Restore damaged natural shrines.",
		{ regen = 0.003, defense = 0.03, maxHealth = 0.04 },
		{ { p = "SlowOnHit", slow = 0.08, duration = 2, icd = 5 } }
	),
	node(
		"Archdruid",
		"Archdruid",
		"Verdant",
		2,
		{ "Druid" },
		"Max health, healing and stacking combat regeneration.",
		"Restore the Ancient Grove.",
		{ maxHealth = 0.07, healing = 0.04 },
		{ { p = "Regen", perSec = 0.004 } }
	),
	node(
		"Shaman",
		"Shaman",
		"Verdant",
		2,
		{ "Druid" },
		"Status resistance, stamina recovery and rotating blessings.",
		"Discover four spirit monuments.",
		{ stamina = 0.08, staggerResist = 0.04 },
		{ { p = "Cleanse", interval = 18 } }
	),
	node(
		"Dryad",
		"Dryad",
		"Verdant",
		3,
		{ "Archdruid" },
		"Regeneration, root buildup and damage against immobilised targets.",
		"Protect an ancient tree.",
		{ regen = 0.003, healing = 0.04, power = 0.03 },
		{
			{ p = "MarkOnHit", mark = "Rootbind", hits = 3, heal = 0, damage = 0.12 },
			{ p = "VsDebuffed", bonus = 0.08 },
		}
	),
	node(
		"Worldroot",
		"Worldroot",
		"Verdant",
		3,
		{ "Archdruid" },
		"Durability, stagger resistance and defence after casting.",
		"Survive a prolonged guardian encounter.",
		{ maxHealth = 0.05, staggerResist = 0.06 },
		{ { p = "Mitigation", frac = 0.06 }, { p = "LastStand", below = 0.35, reduction = 0.12 } }
	),
	node(
		"Therian",
		"Therian",
		"Verdant",
		3,
		{ "Shaman" },
		"Sprint speed, stamina recovery and empowered hits after movement.",
		"Track and defeat mythical beasts.",
		{ speed = 0.06, stamina = 0.06 },
		{ { p = "MoveEmpower", bonus = 0.12, after = 2 } }
	),
	node(
		"Myconid",
		"Myconid",
		"Verdant",
		3,
		{ "Shaman" },
		"Poison resistance, spore stacks and debuff propagation.",
		"Explore the fungal caverns.",
		{ defense = 0.04, maxHealth = 0.03, energyRegen = 0.04 },
		{
			{ p = "MarkOnHit", mark = "SporeMark", hits = 3, heal = 0, damage = 0.1 },
			{ p = "ExplodeOnHit", chance = 0.08, coef = 0.2, radius = 8 },
		}
	),

	-- Crimson: blood, sustain, predation, immortality
	node(
		"Vampire",
		"Vampire",
		"Crimson",
		1,
		{},
		"Lifesteal, increased health and Blood Marks.",
		"Complete the Crimson Initiation.",
		{ maxHealth = 0.05, crit = 0.02, regen = 0.002 },
		{
			{ p = "Lifesteal", frac = 0.02, cap = 0.04 },
			{ p = "MarkOnHit", mark = "BloodMark", hits = 3, heal = 0.02, damage = 0 },
		}
	),
	node(
		"Bloodlord",
		"Bloodlord",
		"Crimson",
		2,
		{ "Vampire" },
		"Lifesteal, overheal shields and stronger mark consumption.",
		"Sustain yourself through a combat gauntlet.",
		{ power = 0.05, healing = 0.05 },
		{ { p = "EmpowerAfterRecovery", bonus = 0.1, window = 4 } }
	),
	node(
		"Nosferatu",
		"Nosferatu",
		"Crimson",
		2,
		{ "Vampire" },
		"Movement speed, opening-hit damage and healing after dodges.",
		"Hunt marked enemies during the night.",
		{ speed = 0.07, stamina = 0.04 },
		{ { p = "OpeningHit", bonus = 0.12 } }
	),
	node(
		"Sanguinar",
		"Sanguinar",
		"Crimson",
		3,
		{ "Bloodlord" },
		"Critical effects, bleeding and damage against bleeding targets.",
		"Defeat the Crimson Monarch.",
		{ crit = 0.06, power = 0.04 },
		{ { p = "MarkOnHit", mark = "Bleed", hits = 2, heal = 0, damage = 0.1 }, { p = "VsDebuffed", bonus = 0.08 } }
	),
	node(
		"Immortal",
		"Immortal",
		"Crimson",
		3,
		{ "Bloodlord" },
		"Cheat death on a long cooldown, recovery and emergency healing on hits.",
		"Complete the Trial of Mortality.",
		{ maxHealth = 0.05, regen = 0.003, healing = 0.03 },
		{
			{ p = "CheatDeath", cooldown = 180, heal = 0.25 },
			{ p = "EmergencyHeal", below = 0.3, frac = 0.12, cooldown = 60 },
		}
	),
	node(
		"Nightstalker",
		"Nightstalker",
		"Crimson",
		3,
		{ "Nosferatu" },
		"Stealth, evasion and concealment after takedowns.",
		"Complete a pursuit without detection.",
		{ speed = 0.05, crit = 0.05 },
		{ { p = "Evasion", chance = 0.08 }, { p = "ConcealOnTakedown", duration = 4 } }
	),
	node(
		"Hemophage",
		"Hemophage",
		"Crimson",
		3,
		{ "Nosferatu" },
		"Healing against marked targets, healing suppression and mark propagation.",
		"Defeat regenerating enemies.",
		{ healing = 0.06, maxHealth = 0.04 },
		{ { p = "HealOnTakedown", frac = 0.04 }, { p = "DebuffDuration", bonus = 0.15 } }
	),

	-- Draconic: destruction, pride, resilience, dominance
	node(
		"Dragonkin",
		"Dragonkin",
		"Draconic",
		1,
		{},
		"Defence, stagger power and enhanced impacts.",
		"Recover a dragon relic.",
		{ defense = 0.05, staggerResist = 0.05 },
		{ { p = "StaggerPower", bonus = 0.1 } }
	),
	node(
		"Drake",
		"Drake",
		"Draconic",
		2,
		{ "Dragonkin" },
		"Armour, knockback resistance and charged-attack bonuses.",
		"Survive a dragon assault.",
		{ defense = 0.06, staggerResist = 0.05 },
		{ { p = "Mitigation", frac = 0.05 } }
	),
	node(
		"Wyvern",
		"Wyvern",
		"Draconic",
		2,
		{ "Dragonkin" },
		"Aerial mobility, fall resistance and airborne-hit bonuses.",
		"Complete a vertical obstacle trial.",
		{ speed = 0.07, stamina = 0.04 },
		{ { p = "AirborneBonus", bonus = 0.1 } }
	),
	node(
		"Dragonlord",
		"Dragonlord",
		"Draconic",
		3,
		{ "Drake" },
		"Stagger damage, enhanced area attacks and dominance stacks.",
		"Defeat an ancient dragon.",
		{ power = 0.06, maxHealth = 0.04 },
		{
			{ p = "Stacks", on = "Takedown", max = 3, bonus = 0.04, decay = 10 },
			{ p = "ExplodeOnHit", chance = 0.1, coef = 0.25, radius = 10 },
		}
	),
	node(
		"Leviathan",
		"Leviathan",
		"Draconic",
		3,
		{ "Drake" },
		"Max health, knockback resistance and slowing impact waves.",
		"Defeat a deep-sea guardian.",
		{ maxHealth = 0.08, staggerResist = 0.04 },
		{ { p = "SlowOnHit", slow = 0.12, duration = 2, icd = 5 } }
	),
	node(
		"Phoenix",
		"Phoenix",
		"Draconic",
		3,
		{ "Wyvern" },
		"Emergency recovery, regeneration and empowered post-recovery abilities.",
		"Complete the Trial of Rebirth.",
		{ regen = 0.004, healing = 0.04, power = 0.03 },
		{
			{ p = "EmergencyHeal", below = 0.3, frac = 0.15, cooldown = 90 },
			{ p = "EmpowerAfterRecovery", bonus = 0.15, window = 5 },
		}
	),
	node(
		"Stormwyrm",
		"Stormwyrm",
		"Draconic",
		3,
		{ "Wyvern" },
		"Movement speed, chaining impacts and consecutive-cast bonuses.",
		"Complete the Stormpeak Trial.",
		{ speed = 0.06, cooldown = 0.04 },
		{ { p = "Echo", chance = 0.1, coef = 0.2 }, { p = "Stacks", on = "Cast", max = 4, bonus = 0.02, decay = 4 } }
	),

	-- Spectral: souls, death, intangibility, persistence
	node(
		"Wraith",
		"Wraith",
		"Spectral",
		1,
		{},
		"Evasion, spectral marks and reduced damage after dodges.",
		"Free trapped spirits.",
		{ speed = 0.04, stamina = 0.05 },
		{ { p = "Evasion", chance = 0.05 }, { p = "MarkOnHit", mark = "SoulMark", hits = 3, heal = 0, damage = 0.08 } }
	),
	node(
		"Revenant",
		"Revenant",
		"Spectral",
		2,
		{ "Wraith" },
		"Endurance, soul collection and low-health defence.",
		"Complete a survival gauntlet.",
		{ maxHealth = 0.06, stamina = 0.04 },
		{ { p = "LastStand", below = 0.3, reduction = 0.15 } }
	),
	node(
		"Eidolon",
		"Eidolon",
		"Spectral",
		2,
		{ "Wraith" },
		"Resource recovery, spectral echoes and utility effectiveness.",
		"Recover fragmented memories.",
		{ energyRegen = 0.08, cooldown = 0.03 },
		{ { p = "Echo", chance = 0.08, coef = 0.2 } }
	),
	node(
		"Lich",
		"Lich",
		"Spectral",
		3,
		{ "Revenant" },
		"Resource capacity, soul-powered augmentations and debuff duration.",
		"Recover a lost phylactery.",
		{ energyRegen = 0.06, power = 0.04 },
		{ { p = "DebuffDuration", bonus = 0.2 }, { p = "Stacks", on = "Takedown", max = 5, bonus = 0.02, decay = 12 } }
	),
	node(
		"Reaper",
		"Reaper",
		"Spectral",
		3,
		{ "Revenant" },
		"Finishing damage, marked soul collection and recovery after takedowns.",
		"Complete a soul-hunting challenge.",
		{ power = 0.05, crit = 0.05 },
		{ { p = "Finisher", below = 0.25, bonus = 0.12 }, { p = "HealOnTakedown", frac = 0.05 } }
	),
	node(
		"Poltergeist",
		"Poltergeist",
		"Spectral",
		3,
		{ "Eidolon" },
		"Disruption, evasion and delayed secondary impacts.",
		"Complete the Haunted Manor.",
		{ speed = 0.05, crit = 0.04 },
		{
			{ p = "SlowOnHit", slow = 0.1, duration = 1.5, icd = 6 },
			{ p = "ExplodeOnHit", chance = 0.08, coef = 0.2, radius = 8 },
		}
	),
	node(
		"Soulweaver",
		"Soulweaver",
		"Spectral",
		3,
		{ "Eidolon" },
		"Support effectiveness, soul shields and transferable ally recovery.",
		"Reunite ancestral souls.",
		{ healing = 0.06, power = 0.04 },
		{
			{ p = "AllyAura", radius = 18, heal = 0.004, mitigation = 0.05 },
			{ p = "ShieldOnHit", coef = 0.06, icd = 5 },
		}
	),

	-- Cosmic: space, time, reality, entropy
	node(
		"Voidborn",
		"Voidborn",
		"Cosmic",
		1,
		{},
		"Resource efficiency, spatial slows and displacement resistance.",
		"Discover an unstable rift.",
		{ energyRegen = 0.06, staggerResist = 0.04 },
		{ { p = "SlowOnHit", slow = 0.1, duration = 2, icd = 4 } }
	),
	node(
		"Astral",
		"Astral",
		"Cosmic",
		2,
		{ "Voidborn" },
		"Cooldown recovery, mobility and energy after dodges.",
		"Complete a constellation puzzle.",
		{ cooldown = 0.05, speed = 0.05 },
		{ { p = "EnergyOnDodge", amount = 12 } }
	),
	node(
		"Riftborn",
		"Riftborn",
		"Cosmic",
		2,
		{ "Voidborn" },
		"Area effectiveness, displacement resistance and distortion marks.",
		"Navigate a shifting dungeon.",
		{ staggerResist = 0.06, power = 0.04 },
		{ { p = "MarkOnHit", mark = "Distortion", hits = 3, heal = 0, damage = 0.1 } }
	),
	node(
		"Aeon",
		"Aeon",
		"Cosmic",
		3,
		{ "Astral" },
		"Limited cooldown refunds, reaction windows and temporal slows.",
		"Complete a timed trial.",
		{ cooldown = 0.06, energyRegen = 0.04 },
		{ { p = "CooldownRefund", chance = 0.1, frac = 0.2 }, { p = "EmpowerAfterDodge", bonus = 0.1, window = 3 } }
	),
	node(
		"CelestialStar",
		"Celestial",
		"Cosmic",
		3,
		{ "Astral" },
		"Resource capacity, starlight stacks and periodic bonus impacts.",
		"Recover fragments from fallen stars.",
		{ energyRegen = 0.07, power = 0.03 },
		{
			{ p = "MarkOnHit", mark = "Starlight", hits = 4, heal = 0, damage = 0.15 },
			{ p = "Stacks", on = "Cast", max = 5, bonus = 0.02, decay = 6 },
		}
	),
	node(
		"Eldritch",
		"Eldritch",
		"Cosmic",
		3,
		{ "Riftborn" },
		"Debuff effectiveness, corruption buildup and spreading disruption.",
		"Defeat the Eldritch Entity.",
		{ power = 0.05, energyRegen = 0.05 },
		{
			{ p = "MarkOnHit", mark = "Corruption", hits = 3, heal = 0, damage = 0.12 },
			{ p = "DebuffDuration", bonus = 0.15 },
		}
	),
	node(
		"Paradox",
		"Paradox",
		"Cosmic",
		3,
		{ "Riftborn" },
		"Occasional resource refunds, delayed echoes and defence after near misses.",
		"Complete a reality-distortion puzzle.",
		{ energyRegen = 0.05, defense = 0.04 },
		{ { p = "Echo", chance = 0.12, coef = 0.25 }, { p = "ShieldOnDodge", coef = 0.08, icd = 6 } }
	),

	-- Convergent hybrids: curated effects and their own full attribute set, nothing inherited
	hybrid(
		"FallenSeraphim",
		"Fallen Seraphim",
		{ "Seraphim", "Abyssal" },
		"Damage absorbed charges shields; shield breaks empower attacks.",
		{ defense = 0.08, maxHealth = 0.08, power = 0.06, healing = 0.05 },
		{
			{ p = "AbsorbShield", frac = 0.12, icd = 6 },
			{ p = "ShieldBreakEmpower", bonus = 0.15 },
			{ p = "ShieldOnHit", coef = 0.08, icd = 4 },
		}
	),
	hybrid(
		"Blightweaver",
		"Blightweaver",
		{ "Dryad", "Maleficar" },
		"Hitting cursed enemies generates recovery.",
		{ power = 0.08, healing = 0.08, energyRegen = 0.08, maxHealth = 0.04, regen = 0.005 },
		{
			{ p = "MarkOnHit", mark = "Curse", hits = 2, heal = 0.025, damage = 0.08 },
			{ p = "VsDebuffed", bonus = 0.1 },
			{ p = "DebuffDuration", bonus = 0.2 },
		}
	),
	hybrid(
		"CrimsonReaper",
		"Crimson Reaper",
		{ "Sanguinar", "Reaper" },
		"Blood-mark consumption generates souls for finishing damage and recovery.",
		{ power = 0.08, crit = 0.08, maxHealth = 0.06, healing = 0.05 },
		{
			{ p = "MarkOnHit", mark = "BloodMark", hits = 3, heal = 0.02, damage = 0.1 },
			{ p = "Finisher", below = 0.25, bonus = 0.12 },
			{ p = "Stacks", on = "Takedown", max = 5, bonus = 0.02, decay = 12 },
		}
	),
	hybrid(
		"AstralPhoenix",
		"Astral Phoenix",
		{ "Phoenix", "CelestialStar" },
		"Emergency recovery restores limited resources and starlight charges.",
		{ energyRegen = 0.1, healing = 0.06, power = 0.06, maxHealth = 0.05, regen = 0.005 },
		{
			{ p = "EmergencyHeal", below = 0.3, frac = 0.15, cooldown = 90 },
			{ p = "EmpowerAfterRecovery", bonus = 0.15, window = 5 },
			{ p = "MarkOnHit", mark = "Starlight", hits = 4, heal = 0, damage = 0.15 },
		}
	),
	hybrid(
		"EternalMonarch",
		"Eternal Monarch",
		{ "Immortal", "Lich" },
		"Souls strengthen emergency defence and resource efficiency.",
		{ maxHealth = 0.08, energyRegen = 0.1, defense = 0.05, cooldown = 0.05 },
		{
			{ p = "CheatDeath", cooldown = 180, heal = 0.25 },
			{ p = "LastStand", below = 0.3, reduction = 0.15 },
			{ p = "Stacks", on = "Takedown", max = 5, bonus = 0.02, decay = 12 },
		}
	),
	hybrid(
		"VoidDragon",
		"Void Dragon",
		{ "Dragonlord", "Eldritch" },
		"Heavy impacts corrupt and briefly distort their surroundings.",
		{ power = 0.08, defense = 0.07, maxHealth = 0.06, staggerResist = 0.07 },
		{
			{ p = "StaggerPower", bonus = 0.12 },
			{ p = "MarkOnHit", mark = "Corruption", hits = 3, heal = 0, damage = 0.12 },
			{ p = "ExplodeOnHit", chance = 0.1, coef = 0.25, radius = 10 },
		}
	),
	hybrid(
		"Eclipse",
		"Eclipse",
		{ "Moonborn", "Nightmare" },
		"Alternates evasion and enemy-disruption states.",
		{ speed = 0.08, crit = 0.07, stamina = 0.07, power = 0.05 },
		{
			{ p = "Evasion", chance = 0.1 },
			{ p = "EmpowerAfterDodge", bonus = 0.12, window = 3 },
			{ p = "SlowOnHit", slow = 0.1, duration = 2, icd = 5 },
		}
	),
	hybrid(
		"Chronowarden",
		"Chronowarden",
		{ "Aeon", "Worldroot" },
		"Mitigation charges improve cooldown recovery.",
		{ cooldown = 0.1, defense = 0.08, maxHealth = 0.06, staggerResist = 0.05 },
		{
			{ p = "Mitigation", frac = 0.08 },
			{ p = "AbsorbShield", frac = 0.08, icd = 8 },
			{ p = "CooldownRefund", chance = 0.12, frac = 0.2 },
		}
	),
}

local byId: { [string]: Affinity } = {}
local children: { [string]: { string } } = {}
for _, entry in LIST do
	byId[entry.id] = entry
	children[entry.id] = {}
end
for _, entry in LIST do
	for _, parent in entry.parents do
		table.insert(children[parent], entry.id)
	end
end

return {
	list = LIST,
	byId = byId,
	families = { "Celestial", "Infernal", "Sylvan", "Verdant", "Crimson", "Draconic", "Spectral", "Cosmic" },
	children = children,
}
