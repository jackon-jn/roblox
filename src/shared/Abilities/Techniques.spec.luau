--!strict
-- Headless spec for the technique registry: 144 entries, 6 per domain in GDD order, valid frames and options.
local Domains = require(script.Parent.Domains)
local Frames = require(script.Parent.Frames)
local Mechanics = require(script.Parent.Mechanics)
local Statuses = require(script.Parent.Statuses)
local TechniqueOptions = require(script.Parent.TechniqueOptions)
local Techniques = require(script.Parent.Techniques)

local OPTION_TYPES: { [string]: string } = TechniqueOptions :: any
local SUMMONS = { Melee = true, Ranged = true, Shield = true, Repair = true, Decoy = true, Turret = true, Plant = true }
local ALLY_STATUSES = { Blessing = true, Harmony = true }
local RANKS = { 1, 1, 2, 2, 3, 3 }

-- "Ancestor's Blessing" -> "AncestorsBlessing", "Hall of Mirrors" -> "HallOfMirrors"
local function pascal(name: string): string
	local letters = string.gsub(name, "[^%a ]", "")
	local words = string.gsub(letters, "%a+", function(word: string)
		return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
	end)
	return (string.gsub(words, " ", ""))
end

return function()
	-- every mechanic is used, and its input mode has the timing it needs
	local used: { [string]: boolean } = {}
	for _, technique in Techniques.list do
		used[technique.mechanic] = true
	end
	for _, mechanic in Mechanics.list do
		assert(used[mechanic.id], `mechanic {mechanic.id} is not used by any technique`)
		assert(Frames.byId[mechanic.frame], `mechanic {mechanic.id} has unknown frame {mechanic.frame}`)
		assert(mechanic.windup >= 0 and mechanic.recovery >= 0, `mechanic {mechanic.id} needs timings`)
		assert(mechanic.counter ~= "", `mechanic {mechanic.id} needs a counter (PvP checklist)`)
		if mechanic.input == "Hold" then
			assert((mechanic.maxHold or 0) > 0, `Hold mechanic {mechanic.id} needs maxHold`)
		elseif mechanic.input == "Recast" then
			assert((mechanic.recastWindow or 0) > 0, `Recast mechanic {mechanic.id} needs recastWindow`)
		end
	end

	assert(#Techniques.list == 144, `expected 144 techniques, got {#Techniques.list}`)

	local seen: { [string]: boolean } = {}
	for index, technique in Techniques.list do
		local id = technique.id
		assert(not seen[id], `duplicate id {id}`)
		seen[id] = true
		assert(Techniques.byId[id] == technique, `byId is missing {id}`)
		assert(technique.name ~= "" and technique.text ~= "", `{id} needs a name and text`)
		assert(id == `{technique.domain}.{pascal(technique.name)}`, `{id} does not match its domain and name`)
		assert(Domains.byId[technique.domain], `{id} has unknown domain {technique.domain}`)
		assert(Frames.byId[technique.frame], `{id} has unknown frame {technique.frame}`)
		local mechanic = Mechanics.byId[technique.mechanic]
		assert(mechanic, `{id} has unknown mechanic {technique.mechanic}`)
		assert(technique.frame == mechanic.frame, `{id} frame must be its mechanic's frame {mechanic.frame}`)
		assert(technique.move == (mechanic.move == true), `{id} move flag must match its mechanic`)

		-- GDD order: 6 per domain in Domains.list order, ranks I, I, II, II, III, III.
		local domain = Domains.list[(index - 1) // 6 + 1]
		assert(technique.domain == domain.id, `{id} is out of order: expected a {domain.id} technique`)
		local rank = RANKS[(index - 1) % 6 + 1]
		assert(technique.rank == rank, `{id} should be rank {rank}, got {technique.rank}`)

		for key, value in technique.options do
			local expected = OPTION_TYPES[key]
			assert(expected, `{id} has unknown option {key}`)
			if expected == "string|false" then
				assert(typeof(value) == "string" or value == false, `{id}.{key} must be a string or false`)
			else
				assert(typeof(value) == expected, `{id}.{key} must be a {expected}`)
			end
		end

		local options = technique.options
		if options.status then
			assert(Statuses.byId[options.status], `{id} has unknown status {options.status}`)
		end
		if options.allyStatus then
			assert(ALLY_STATUSES[options.allyStatus], `{id} has unknown allyStatus {options.allyStatus}`)
		end
		if options.summon then
			assert(SUMMONS[options.summon], `{id} has unknown summon {options.summon}`)
		end
		if options.bonusVs then
			assert(Statuses.byId[options.bonusVs.status], `{id} bonusVs has an unknown status`)
			assert(typeof(options.bonusVs.mult) == "number", `{id} bonusVs needs a number mult`)
		end
	end
end
