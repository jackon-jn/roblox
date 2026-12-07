--!strict
-- Headless spec for Looks: every affinity and family has a look, every piece is valid, every final look fits the part budget.
local Looks = require(script.Parent.Looks)

local FAMILIES: { [string]: { string } } = {
	Celestial = { "Angel", "Archangel", "Cherubim", "Seraphim", "Valkyrie", "Divine", "Oracle" },
	Infernal = { "Demon", "Archdemon", "Incubus", "Abyssal", "Hellborn", "Nightmare", "Maleficar" },
	Sylvan = { "Elf", "HighElf", "DarkElf", "AetherElf", "Fae", "Drow", "Moonborn" },
	Verdant = { "Druid", "Archdruid", "Shaman", "Dryad", "Worldroot", "Therian", "Myconid" },
	Crimson = { "Vampire", "Bloodlord", "Nosferatu", "Sanguinar", "Immortal", "Nightstalker", "Hemophage" },
	Draconic = { "Dragonkin", "Drake", "Wyvern", "Dragonlord", "Leviathan", "Phoenix", "Stormwyrm" },
	Spectral = { "Wraith", "Revenant", "Eidolon", "Lich", "Reaper", "Poltergeist", "Soulweaver" },
	Cosmic = { "Voidborn", "Astral", "Riftborn", "Aeon", "CelestialStar", "Eldritch", "Paradox" },
	-- No families entry: hybrids carry a complete look in nodes.
	Convergent = {
		"FallenSeraphim",
		"Blightweaver",
		"CrimsonReaper",
		"AstralPhoenix",
		"EternalMonarch",
		"VoidDragon",
		"Eclipse",
		"Chronowarden",
	},
}

local PARTS = {
	Head = true,
	UpperTorso = true,
	LowerTorso = true,
	LeftUpperArm = true,
	RightUpperArm = true,
	LeftLowerArm = true,
	RightLowerArm = true,
	LeftHand = true,
	RightHand = true,
	LeftUpperLeg = true,
	RightUpperLeg = true,
	LeftLowerLeg = true,
	RightLowerLeg = true,
	LeftFoot = true,
	RightFoot = true,
}
local SHAPES = { Block = true, Ball = true, Cylinder = true, Wedge = true, CornerWedge = true }
local MATERIALS = {
	SmoothPlastic = true,
	Neon = true,
	Glass = true,
	ForceField = true,
	Metal = true,
	Fabric = true,
	Slate = true,
	Wood = true,
	Foil = true,
}

local function unit(value: number?, what: string)
	assert(value == nil or (value >= 0 and value <= 1), `{what} must be in [0, 1]`)
end

-- Validates one look and returns its part count (mirror = 2), eyes not included.
local function check(name: string, look: Looks.Look?): number
	assert(look, `{name}: missing look`)
	assert(type(look.pieces) == "table", `{name}: missing pieces`)
	unit(look.bodyTransparency, `{name}: bodyTransparency`)
	local count = 0
	for index, piece in look.pieces do
		local where = `{name} piece {index}`
		assert((PARTS :: { [string]: boolean })[piece.part], `{where}: bad part {piece.part}`)
		assert((SHAPES :: { [string]: boolean })[piece.shape], `{where}: bad shape {piece.shape}`)
		assert((MATERIALS :: { [string]: boolean })[piece.material], `{where}: bad material {piece.material}`)
		assert(piece.size.X > 0 and piece.size.Y > 0 and piece.size.Z > 0, `{where}: size must be positive`)
		assert((piece.offset :: any) ~= nil and (piece.color :: any) ~= nil, `{where}: needs offset and color`)
		unit(piece.transparency, `{where}: transparency`)
		assert(not (piece.mirror and piece.shape == "CornerWedge"), `{where}: CornerWedge cannot be mirrored`)
		count += if piece.mirror then 2 else 1
	end
	return count
end

return function()
	local budget = Looks.PART_BUDGET
	local bodyCounts: { [string]: number } = {}
	local bodyEyes: { [string]: boolean } = {}
	for _, body in { "Boy", "Girl" } do
		bodyCounts[body] = check(`body {body}`, Looks.bodies[body])
		bodyEyes[body] = Looks.bodies[body].eyes ~= nil
		assert(bodyCounts[body] <= 6, `body {body} has {bodyCounts[body]} parts, max 6`)
	end

	local known: { [string]: boolean } = { Unbound = true }
	local affinities, worst = 0, 0
	for family, ids in FAMILIES do
		local familyLook: Looks.Look? = nil
		if family ~= "Convergent" then
			familyLook = Looks.families[family]
			check(`family {family}`, familyLook)
		end
		for _, id in ids do
			known[id] = true
			affinities += 1
			local node = Looks.nodes[id]
			local count = check(`node {id}`, node)
			local eyes = node.eyes ~= nil
			if familyLook and not node.replaceFamily then
				count += check(`family {family}`, familyLook)
				eyes = eyes or familyLook.eyes ~= nil
			end
			for body, bodyCount in bodyCounts do
				local total = bodyCount + count + if eyes or bodyEyes[body] then 2 else 0
				worst = math.max(worst, total)
				assert(total <= budget, `{id} on {body}: {total} parts, budget {budget}`)
			end
		end
	end
	assert(affinities == 64, `expected 64 affinities in the spec list, got {affinities}`)

	-- Unbound is a plain human: absent or empty.
	local unbound = Looks.nodes.Unbound
	assert(unbound == nil or #unbound.pieces == 0, "Unbound must have no pieces")

	-- No stray entries (a typo in an id would otherwise go unnoticed).
	for id in Looks.nodes do
		assert(known[id], `nodes has unknown affinity id {id}`)
	end
	for family in Looks.families do
		assert(FAMILIES[family] and family ~= "Convergent", `families has unknown family {family}`)
	end
end
