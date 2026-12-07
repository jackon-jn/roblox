--!strict
-- Domain statuses (Ability GDD section 10). Shared world state on a target: any ally can use a mark another applied.
-- kind: Dot = damage over time, Mark = no effect except reactions, Slow, Root = mark plus a short root,
-- Stagger = adds stagger, Lift = short lift, Buff = allied buff, Control = reaction-only hard control.

export type Status = {
	id: string,
	kind: "Dot" | "Mark" | "Slow" | "Root" | "Stagger" | "Lift" | "Buff" | "Control",
	duration: number,
	maxStacks: number,
	dot: number?,
	slow: number?,
	root: number?,
	stagger: number?,
	guardBreak: number?,
	accuracy: number?,
	color: Color3,
}

local function status(id: string, kind: any, duration: number, color: Color3, extra: { [string]: any }?): Status
	local entry: any = { id = id, kind = kind, duration = duration, maxStacks = 1, color = color }
	for key, value in (extra or {}) :: { [string]: any } do
		entry[key] = value
	end
	return entry
end

local LIST: { Status } = {
	status("Scorch", "Dot", 4, Color3.fromRGB(255, 110, 40), { dot = 0.1, maxStacks = 2 }),
	status("Toxin", "Dot", 4, Color3.fromRGB(150, 230, 50), { dot = 0.1, maxStacks = 3 }), -- Venom Needle stacks to 3
	status("Wet", "Mark", 6, Color3.fromRGB(60, 150, 255)),
	status("Conductive", "Mark", 6, Color3.fromRGB(170, 180, 195)),
	status("Radiant", "Mark", 6, Color3.fromRGB(255, 245, 190)),
	status("Umbral", "Mark", 6, Color3.fromRGB(90, 60, 140)),
	status("Sanguine", "Mark", 6, Color3.fromRGB(200, 20, 50)),
	status("Soulmarked", "Mark", 6, Color3.fromRGB(120, 255, 240)),
	status("Gravebound", "Mark", 6, Color3.fromRGB(180, 200, 150)),
	status("Hunted", "Mark", 6, Color3.fromRGB(210, 140, 60)),
	status("Riftmarked", "Mark", 6, Color3.fromRGB(80, 40, 160)),
	status("Resonant", "Mark", 6, Color3.fromRGB(100, 220, 255)),
	status("Glamoured", "Mark", 6, Color3.fromRGB(255, 160, 255)),
	status("Inscribed", "Mark", 6, Color3.fromRGB(80, 200, 255)),
	status("Oilcoat", "Mark", 6, Color3.fromRGB(110, 90, 40)),
	status("Chill", "Slow", 4, Color3.fromRGB(160, 230, 255), { slow = 0.15 }),
	status("Weighted", "Slow", 4, Color3.fromRGB(120, 80, 200), { slow = 0.15 }),
	status("Stasis", "Slow", 4, Color3.fromRGB(230, 200, 120), { slow = 0.15 }),
	status("Entangled", "Root", 4, Color3.fromRGB(90, 200, 80), { root = 0.6 }),
	status("Anchored", "Root", 4, Color3.fromRGB(200, 160, 90), { root = 0.6 }),
	status("Charged", "Stagger", 4, Color3.fromRGB(255, 235, 80), { stagger = 10 }),
	status("Impact", "Stagger", 4, Color3.fromRGB(240, 240, 255), { stagger = 10 }),
	status("Fractured", "Mark", 4, Color3.fromRGB(150, 110, 70), { guardBreak = 0.1 }),
	status("Disoriented", "Mark", 4, Color3.fromRGB(240, 120, 220), { accuracy = 0.1 }),
	status("Lifted", "Lift", 4, Color3.fromRGB(190, 255, 220)),
	status("Blessing", "Buff", 6, Color3.fromRGB(255, 230, 150)),
	status("Harmony", "Buff", 6, Color3.fromRGB(150, 255, 230)),
	status("Frozen", "Control", 1.5, Color3.fromRGB(200, 240, 255)),
	-- redesign controls (docs/ABILITY-REDESIGN.md): not domain primaries, applied by mechanics
	status("Silenced", "Control", 1, Color3.fromRGB(190, 190, 210)), -- cannot cast (PvP 0.6 s)
	status("Sealed", "Control", 2, Color3.fromRGB(120, 200, 255)), -- cannot use movement techniques
	status("Blinded", "Control", 0.4, Color3.fromRGB(255, 255, 235)), -- victim's screen flashes white
}

local byId: { [string]: Status } = {}
for _, entry in LIST do
	byId[entry.id] = entry
end

return {
	list = LIST,
	byId = byId,
	MAX_DURATION = 8,
	STAGGER_THRESHOLD = 100,
	STAGGER_TIME = 1,
	STAGGER_IMMUNITY = 5,
}
