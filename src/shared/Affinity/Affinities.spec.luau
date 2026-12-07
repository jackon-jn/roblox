--!strict
-- Headless spec for the affinity registry: tree shape, attribute caps, effect params and GDD prototype values.
local Affinities = require(script.Parent.Affinities)
local Attributes = require(script.Parent.Attributes)
local Primitives = require(script.Parent.Primitives)

type Affinity = Affinities.Affinity

local CAPS = Attributes :: { [string]: number }
local PARAMS = Primitives :: { [string]: { string } }
local TIERS = { 1, 2, 2, 3, 3, 3, 3 }
local STRING_PARAMS = { mark = true, on = true }
local ON = { Hit = true, Takedown = true, Dodge = true, Cast = true }
local EPSILON = 1e-9

-- True when the node has an effect with this primitive and exactly these values.
local function has(id: string, p: string, values: { [string]: any }): boolean
	for _, effect in Affinities.byId[id].effects do
		local match = effect.p == p
		for key, value in values do
			match = match and effect[key] == value
		end
		if match then
			return true
		end
	end
	return false
end

return function()
	local list = Affinities.list
	assert(#list == 65, `expected 65 affinities, got {#list}`)
	assert(#Affinities.families == 8, "expected 8 families")

	local seen: { [string]: boolean } = {}
	for _, a in list do
		assert(not seen[a.id], `duplicate id {a.id}`)
		assert(string.match(a.id, "^%u%a+$"), `{a.id} must be PascalCase letters only`)
		assert(Affinities.byId[a.id] == a, `byId is missing {a.id}`)
		assert(a.name ~= "" and a.text ~= "" and a.objective ~= "", `{a.id} needs name, text and objective`)
		seen[a.id] = true
	end

	local unbound = list[1]
	assert(unbound.id == "Unbound" and unbound.tier == 0 and unbound.family == "None", "first entry must be Unbound")
	assert(unbound.level == 1 and #unbound.parents == 0, "Unbound is level 1 without parents")
	assert(next(unbound.attributes) == nil and #unbound.effects == 0, "Unbound grants nothing")

	-- 8 families x 7 nodes, in order, then 8 hybrids
	local levels = { 10, 30, 60, 100 }
	for f, family in Affinities.families do
		for n, tier in TIERS do
			local a = list[1 + (f - 1) * 7 + n]
			assert(a.family == family and a.tier == tier, `{a.id} should be {family} tier {tier}`)
		end
	end
	for index = 58, 65 do
		local a = list[index]
		assert(a.tier == 4 and a.family == "Convergent", `{a.id} should be a Convergent hybrid`)
		assert(#a.parents == 2, `{a.id} needs 2 parents`)
		local first, second = Affinities.byId[a.parents[1]], Affinities.byId[a.parents[2]]
		assert(first and second, `{a.id} has an unknown parent`)
		assert(first.tier == 3 and second.tier == 3, `{a.id} parents must be tier 3`)
		assert(first.family ~= second.family, `{a.id} parents must be from different families`)
	end

	-- Sums own + ancestor attributes; errors on a cycle.
	local function lineage(a: Affinity, total: { [string]: number }, depth: number)
		assert(depth <= 4, `cycle in the parents of {a.id}`)
		for key, value in a.attributes do
			total[key] = (total[key] or 0) + value
		end
		for _, parent in a.parents do
			lineage(Affinities.byId[parent], total, depth + 1)
		end
	end

	for index = 2, #list do
		local a = list[index]
		assert(a.level == levels[a.tier], `{a.id} has level {a.level}`)

		if a.tier < 4 then
			assert(#a.parents == (if a.tier == 1 then 0 else 1), `{a.id} has the wrong number of parents`)
		end
		for _, id in a.parents do
			local parent = Affinities.byId[id]
			assert(parent, `{a.id} has unknown parent {id}`)
			assert(parent.tier == a.tier - 1, `{a.id} parent {id} has tier {parent.tier}`)
			assert(a.tier == 4 or parent.family == a.family, `{a.id} parent {id} is from another family`)
			assert(table.find(Affinities.children[id], a.id), `children[{id}] is missing {a.id}`)
		end

		local kids = Affinities.children[a.id]
		assert(kids, `children is missing {a.id}`)
		for _, id in kids do
			assert(table.find(Affinities.byId[id].parents, a.id), `children[{a.id}] lists {id} wrongly`)
		end
		if a.tier == 1 or a.tier == 2 then
			local inFamily = 0
			for _, id in kids do
				local kid = Affinities.byId[id]
				inFamily += if kid.family == a.family and kid.tier == a.tier + 1 then 1 else 0
			end
			assert(#kids == 2 and inFamily == 2, `{a.id} needs exactly 2 children in its family`)
		end

		assert(next(a.attributes) ~= nil, `{a.id} has no attributes`)
		for key, value in a.attributes do
			assert(CAPS[key], `{a.id} has unknown attribute {key}`)
			assert(value > 0 and value <= CAPS[key], `{a.id} {key} = {value} is out of range`)
		end
		if a.tier < 4 then -- hybrids do not inherit
			local total: { [string]: number } = {}
			lineage(a, total, 1)
			for key, value in total do
				assert(value <= CAPS[key] + EPSILON, `{a.id} lineage {key} = {value} is over the cap`)
			end
		end

		assert(#a.effects >= 1 and #a.effects <= 3, `{a.id} has {#a.effects} effects`)
		for _, effect in a.effects do
			local params = PARAMS[effect.p]
			assert(params, `{a.id} has unknown primitive {effect.p}`)
			local count = 0
			for key in effect :: { [string]: any } do
				count += if key == "p" then 0 else 1
			end
			assert(count == #params, `{a.id} {effect.p} must have exactly: {table.concat(params, ", ")}`)
			for _, key in params do
				local expected = if STRING_PARAMS[key] then "string" else "number"
				assert(type(effect[key]) == expected, `{a.id} {effect.p}.{key} must be a {expected}`)
			end
			if effect.p == "Stacks" then
				assert(ON[effect.on], `{a.id} Stacks.on = {effect.on} is not Hit, Takedown, Dodge or Cast`)
			end
		end
	end

	-- Prototype values from the Ability System GDD, section 15, and the Vampire worked example.
	assert(has("Angel", "ShieldOnHit", { coef = 0.08, icd = 4 }), "Angel shield prototype values")
	assert(has("Vampire", "Lifesteal", { frac = 0.02, cap = 0.04 }), "Vampire lifesteal prototype values")
	assert(has("Vampire", "MarkOnHit", { mark = "BloodMark" }), "Vampire needs the Blood Mark")
	local vampire = Affinities.byId.Vampire.attributes
	assert(vampire.maxHealth == 0.05 and vampire.crit == 0.02 and vampire.regen, "Vampire attribute prototype values")
	assert(has("Demon", "Finisher", { below = 0.25, bonus = 0.1 }), "Demon finisher prototype values")
	assert(has("Elf", "Precision", { hits = 2, bonus = 0.05 }), "Elf precision prototype values")
	assert(has("Voidborn", "SlowOnHit", { slow = 0.1, duration = 2, icd = 4 }), "Voidborn slow prototype values")
end
