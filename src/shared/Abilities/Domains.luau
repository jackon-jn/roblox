--!strict
-- The 24 power domains from the Ability System GDD (section 12): group, primary status and colour.

export type Domain = {
	id: string,
	group: "Elemental" | "Mystic" | "Arcane",
	status: string,
	color: Color3,
	tagline: string,
}

local function domain(id: string, group: any, status: string, color: Color3, tagline: string): Domain
	return { id = id, group = group, status = status, color = color, tagline = tagline }
end

local LIST: { Domain } = {
	domain("Fire", "Elemental", "Scorch", Color3.fromRGB(255, 110, 40), "Ignition, heat and area pressure"),
	domain("Water", "Elemental", "Wet", Color3.fromRGB(60, 150, 255), "Conductivity, mobility and recovery"),
	domain("Frost", "Elemental", "Chill", Color3.fromRGB(160, 230, 255), "Control, precision and defensive structures"),
	domain(
		"Lightning",
		"Elemental",
		"Charged",
		Color3.fromRGB(255, 235, 80),
		"Speed, chain attacks and resource disruption"
	),
	domain(
		"Earth",
		"Elemental",
		"Fractured",
		Color3.fromRGB(150, 110, 70),
		"Stagger, fortification and terrain control"
	),
	domain(
		"Wind",
		"Elemental",
		"Lifted",
		Color3.fromRGB(190, 255, 220),
		"Movement, displacement and field manipulation"
	),
	domain("Nature", "Elemental", "Entangled", Color3.fromRGB(90, 200, 80), "Roots, healing and living constructs"),
	domain("Metal", "Elemental", "Conductive", Color3.fromRGB(170, 180, 195), "Armour, weapon shaping and circuits"),
	domain("Light", "Mystic", "Radiant", Color3.fromRGB(255, 245, 190), "Healing, revelation and precision"),
	domain("Shadow", "Mystic", "Umbral", Color3.fromRGB(90, 60, 140), "Concealment, flanking and enemy disruption"),
	domain("Blood", "Mystic", "Sanguine", Color3.fromRGB(200, 20, 50), "Sustain, marked targets and recovery"),
	domain("Poison", "Mystic", "Toxin", Color3.fromRGB(150, 230, 50), "Attrition, area denial and weakened recovery"),
	domain("Spirit", "Mystic", "Soulmarked", Color3.fromRGB(120, 255, 240), "Support, spectral marks and recovery"),
	domain("Undead", "Mystic", "Gravebound", Color3.fromRGB(180, 200, 150), "Minions, persistence and pressure"),
	domain("Beast", "Mystic", "Hunted", Color3.fromRGB(210, 140, 60), "Tracking, mobility and pursuit"),
	domain("Force", "Arcane", "Impact", Color3.fromRGB(240, 240, 255), "Knockback, stagger and physical control"),
	domain("Gravity", "Arcane", "Weighted", Color3.fromRGB(120, 80, 200), "Grouping, compression and area setup"),
	domain(
		"Space",
		"Arcane",
		"Riftmarked",
		Color3.fromRGB(80, 40, 160),
		"Positioning, portals and dimensional strikes"
	),
	domain(
		"Time",
		"Arcane",
		"Stasis",
		Color3.fromRGB(230, 200, 120),
		"Timing, delayed attacks and resource management"
	),
	domain("Mind", "Arcane", "Disoriented", Color3.fromRGB(240, 120, 220), "Debuffs, prediction and enemy behaviour"),
	domain("Sound", "Arcane", "Resonant", Color3.fromRGB(100, 220, 255), "Rhythm, stagger and team coordination"),
	domain("Illusion", "Arcane", "Glamoured", Color3.fromRGB(255, 160, 255), "Decoys, misdirection and ambushes"),
	domain(
		"Rune",
		"Arcane",
		"Inscribed",
		Color3.fromRGB(80, 200, 255),
		"Prepared traps, enchantments and fortification"
	),
	domain("Construct", "Arcane", "Anchored", Color3.fromRGB(200, 160, 90), "Turrets, tools, barriers and deployables"),
}

local byId: { [string]: Domain } = {}
for _, entry in LIST do
	byId[entry.id] = entry
end

return {
	list = LIST,
	byId = byId,
}
