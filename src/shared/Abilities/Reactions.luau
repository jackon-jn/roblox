--!strict
-- The 36 reactions (Ability GDD section 13). Server-only rules; coefficients scale with the trigger owner's Power.
-- kind Hit: a status already on the target + an incoming direct hit of a domain ("*" = any domain except `except`).
-- kind Field: two field volumes of the given domains overlap. kind Construct: a construct of domain `a` is hit or
-- touched by domain `b`. kind Ally: an allied buff + an incoming heal of a domain. kind Gate: Paired Gates transit.
-- Results (all optional): damage on the target, splash, arc, freeze, stagger, applyStatus, spread, cloud,
-- heal (capped at healCap of max HP), shieldAlly, delayed, healCut, stamina, pull, disrupt, reveal, removeDecoys.
-- lock = seconds before the same reaction can fire on the same target again. Checked in R-number order.

export type Pair = { status: string, domain: string }

export type Reaction = {
	id: string,
	name: string,
	kind: "Hit" | "Field" | "Construct" | "Ally" | "Gate",
	pairs: { Pair }?,
	except: string?,
	a: string?,
	b: string?,
	consume: boolean,
	lock: number,
	damage: number?,
	splash: { radius: number, coef: number, max: number }?,
	arc: { count: number, radius: number, coef: number }?,
	freeze: number?,
	stagger: number?,
	applyStatus: string?,
	spread: { status: string, count: number, radius: number }?,
	cloud: { radius: number, duration: number }?,
	heal: number?,
	healCap: number?,
	shieldAlly: number?,
	delayed: { coef: number, delay: number }?,
	healCut: { frac: number, duration: number }?,
	stamina: number?,
	pull: { radius: number, strength: number }?,
	disrupt: number?,
	reveal: boolean?,
	removeDecoys: boolean?,
	text: string,
}

local function hit(id: string, name: string, pairs: { Pair }, rule: { [string]: any }): Reaction
	local entry: any = { id = id, name = name, kind = "Hit", pairs = pairs, consume = true, lock = 2 }
	for key, value in rule do
		entry[key] = value
	end
	return entry
end

local function other(id: string, name: string, kind: string, rule: { [string]: any }): Reaction
	local entry: any = { id = id, name = name, kind = kind, consume = false, lock = 2 }
	for key, value in rule do
		entry[key] = value
	end
	return entry
end

local function pair(status: string, domain: string): Pair
	return { status = status, domain = domain }
end

local LIST: { Reaction } = {
	hit("R01", "Steam Veil", { pair("Wet", "Fire") }, {
		splash = { radius = 8, coef = 0.2, max = 4 },
		cloud = { radius = 8, duration = 4 },
		lock = 4,
		text = "Wet + Fire: steam burst and a cloud that hides you from enemies.",
	}),
	hit("R02", "Conductive Surge", { pair("Wet", "Lightning") }, {
		arc = { count = 2, radius = 10, coef = 0.35 },
		stagger = 5,
		text = "Wet + Lightning: arcs to 2 nearby enemies.",
	}),
	hit("R03", "Freeze", { pair("Wet", "Frost") }, {
		freeze = 1.5,
		stagger = 30,
		lock = 5,
		text = "Wet + Frost: frozen solid (bosses take stagger instead).",
	}),
	hit("R04", "Flashover", { pair("Oilcoat", "Fire") }, {
		splash = { radius = 6, coef = 0.6, max = 4 },
		text = "Oilcoat + Fire: explosion.",
	}),
	hit("R05", "Wildfire", { pair("Scorch", "Wind") }, {
		spread = { status = "Scorch", count = 3, radius = 8 },
		text = "Scorch + Wind: fire spreads to 3 nearby enemies.",
	}),
	hit("R06", "Ignited Growth", { pair("Entangled", "Fire") }, {
		damage = 0.3,
		applyStatus = "Scorch",
		text = "Entangled + Fire: the roots burn.",
	}),
	hit("R07", "Shatter", { pair("Frozen", "Earth"), pair("Frozen", "Force") }, {
		damage = 0.55,
		stagger = 30,
		lock = 6,
		text = "Frozen + Earth or Force: shatter for big damage and stagger.",
	}),
	other("R08", "Shard Burst", "Construct", {
		a = "Frost",
		b = "Force",
		splash = { radius = 6, coef = 0.35, max = 4 },
		text = "Ice or bone construct + Force: it breaks into a shard burst.",
	}),
	other("R09", "Ice Lane", "Field", {
		a = "Water",
		b = "Frost",
		text = "Water field + Frost field: a fast, slippery ice lane.",
	}),
	other("R10", "Melt", "Construct", {
		a = "Frost",
		b = "Fire",
		cloud = { radius = 5, duration = 3 },
		text = "Ice construct + Fire: melts into a puddle that wets enemies.",
	}),
	hit("R11", "Conductor", { pair("Conductive", "Lightning") }, {
		arc = { count = 2, radius = 10, coef = 0.3 },
		text = "Conductive + Lightning: arcs to 2 nearby enemies.",
	}),
	hit("R12", "Fault Break", { pair("Fractured", "Force") }, {
		damage = 0.25,
		stagger = 20,
		lock = 4,
		text = "Fractured + Force: guard break and stagger.",
	}),
	other("R13", "Reinforce", "Construct", {
		a = "*",
		b = "Rune",
		text = "Rune Ward Glyph + allied construct or shield: +20% durability (max 120%).",
	}),
	other("R14", "Mud", "Field", {
		a = "Earth",
		b = "Water",
		text = "Earth field + Water field: a slowing mud patch.",
	}),
	other("R15", "Alloy Fortification", "Construct", {
		a = "*",
		b = "Metal",
		text = "Metal + allied Earth or Construct barrier: repair 10%, max 120%.",
	}),
	hit("R16", "Air Crash", { pair("Lifted", "Force"), pair("Lifted", "Lightning") }, {
		damage = 0.25,
		stagger = 20,
		text = "Lifted + Force or Lightning: slammed down.",
	}),
	other("R17", "Toxic Drift", "Field", {
		a = "Poison",
		b = "Wind",
		text = "Poison cloud + Wind: the cloud drifts 6 studs.",
	}),
	other("R18", "Disperse", "Field", {
		a = "Cloud",
		b = "Wind",
		text = "Steam or Smoke + Wind burst: the cloud is cleared.",
	}),
	hit("R19", "Venom Bloom", { pair("Entangled", "Poison"), pair("Toxin", "Nature") }, {
		splash = { radius = 6, coef = 0.25, max = 3 },
		spread = { status = "Toxin", count = 3, radius = 6 },
		text = "Entangled + Poison or Toxin + Nature: a toxic bloom.",
	}),
	other("R20", "Overgrowth", "Field", {
		a = "Nature",
		b = "Water",
		text = "Living field + Water field: the field grows 20%.",
	}),
	hit("R21", "Eclipse", { pair("Radiant", "Shadow"), pair("Umbral", "Light") }, {
		splash = { radius = 6, coef = 0.35, max = 3 },
		reveal = true,
		text = "Radiant + Shadow or Umbral + Light: an eclipse burst.",
	}),
	hit("R22", "Expose", { pair("Glamoured", "Light") }, {
		reveal = true,
		removeDecoys = true,
		lock = 4,
		text = "Glamoured + Light: illusions are exposed and decoys vanish.",
	}),
	other("R23", "Renewed Grace", "Ally", {
		a = "Blessing",
		b = "Light",
		consume = true,
		text = "Blessing + Light heal: +15% healing.",
	}),
	hit("R24", "Dread", { pair("Umbral", "Mind"), pair("Disoriented", "Shadow") }, {
		damage = 0.2,
		disrupt = 2,
		lock = 4,
		text = "Umbral + Mind or Disoriented + Shadow: enemies lose their target.",
	}),
	hit("R25", "Soul Siphon", { pair("Sanguine", "Spirit"), pair("Soulmarked", "Blood") }, {
		heal = 0.2,
		healCap = 0.04,
		lock = 4,
		text = "Sanguine + Spirit or Soulmarked + Blood: you recover health.",
	}),
	hit("R26", "Sepsis", { pair("Sanguine", "Poison"), pair("Toxin", "Blood") }, {
		damage = 0.3,
		healCut = { frac = 0.2, duration = 6 },
		text = "Sanguine + Poison or Toxin + Blood: damage and less healing.",
	}),
	hit("R27", "Wisp Release", { pair("Gravebound", "Spirit"), pair("Soulmarked", "Undead") }, {
		shieldAlly = 0.25,
		lock = 6,
		text = "Gravebound + Spirit or Soulmarked + Undead: a wisp shields your nearest ally.",
	}),
	other("R28", "Gate Transit", "Gate", {
		a = "Space",
		b = "*",
		text = "Paired Gates carry you, allies who step in, and your summons.",
	}),
	hit("R29", "Exposed Quarry", { pair("Hunted", "Mind") }, {
		damage = 0.2,
		reveal = true,
		lock = 4,
		text = "Hunted + Mind: revealed and guard weakened.",
	}),
	hit("R30", "Pack Signal", { pair("Hunted", "Sound") }, {
		stamina = 10,
		lock = 5,
		text = "Hunted + Sound: you and the marker owner get stamina.",
	}),
	hit("R31", "Collapse", { pair("Weighted", "Space"), pair("Riftmarked", "Gravity") }, {
		pull = { radius = 8, strength = 6 },
		splash = { radius = 8, coef = 0.35, max = 4 },
		text = "Weighted + Space or Riftmarked + Gravity: enemies are pulled in and crushed.",
	}),
	hit("R32", "Fractured Moment", { pair("Stasis", "Space"), pair("Riftmarked", "Time") }, {
		delayed = { coef = 0.35, delay = 0.5 },
		text = "Stasis + Space or Riftmarked + Time: a second hit lands 0.5 s later.",
	}),
	hit("R33", "Feedback", { pair("Resonant", "Mind"), pair("Disoriented", "Sound") }, {
		damage = 0.25,
		stagger = 25,
		lock = 5,
		text = "Resonant + Mind or Disoriented + Sound: interrupt and stagger.",
	}),
	hit("R34", "False Opening", { pair("Glamoured", "Shadow") }, {
		damage = 0.2,
		text = "Glamoured + Shadow: a flank hit from any side.",
	}),
	hit("R35", "Sigil Detonation", { pair("Inscribed", "*") }, {
		except = "Rune",
		damage = 0.25,
		text = "Inscribed + any non-Rune hit: the sigil detonates.",
	}),
	hit("R36", "Anchor Break", { pair("Anchored", "Force") }, {
		damage = 0.25,
		stagger = 20,
		text = "Anchored + Force: the anchor breaks with a stagger.",
	}),
}

local byId: { [string]: Reaction } = {}
local byName: { [string]: Reaction } = {}
for _, entry in LIST do
	byId[entry.id] = entry
	byName[entry.name] = entry
end

return {
	list = LIST,
	byId = byId,
	byName = byName,
	MAX_PER_CAST = 3,
	DAMAGE_CAP = 0.6,
	DAMAGE_CAP_WINDOW = 2,
}
