--!strict
-- Pure lookups over the reaction (combo) data for the client: a reaction's recipe as coloured terms, which domains
-- set up a status, the reaction a hit would trigger, and the combos a loadout can do alone. No engine rules here:
-- the server (Combat/ReactionEngine) decides what really fires.

local Domains = require(script.Parent.Domains)
local Reactions = require(script.Parent.Reactions)
local Statuses = require(script.Parent.Statuses)
local Techniques = require(script.Parent.Techniques)

local ComboLookup = {}

type Reaction = Reactions.Reaction
type Technique = Techniques.Technique

-- One side of a recipe. Exactly one of status / domain / any / cloud says what provides it.
export type Term = {
	text: string,
	color: Color3,
	status: string?,
	domain: string?,
	any: boolean?, -- any domain except `except`
	except: string?,
	cloud: boolean?, -- a steam or smoke cloud field
	hit: boolean?, -- the trigger of a Hit reaction: needs a damaging technique
	makes: string?, -- "field", "construct" or "gates": the technique must place one
}

local NEUTRAL = Color3.fromRGB(215, 205, 185)
local SUFFIX = { Field = " field", Construct = " construct", Ally = " heal", Gate = " gates" }
local MAKES = { Field = "field", Construct = "construct", Gate = "gates" }

local function statusTerm(id: string): Term
	return { text = id, color = Statuses.byId[id].color, status = id }
end

local function domainTerm(id: string, suffix: string?, except: string?): Term
	if id == "*" then
		local text = if suffix then `Any{suffix}` elseif except then `any non-{except} hit` else "any hit"
		return { text = text, color = NEUTRAL, any = true, except = except }
	end
	if id == "Cloud" then
		return { text = "Steam or smoke cloud", color = NEUTRAL, cloud = true }
	end
	return { text = id .. (suffix or ""), color = Domains.byId[id].color, domain = id }
end

-- The status a technique leaves on what it hits (the server's rule), or nil.
function ComboLookup.techniqueStatus(technique: Technique): string?
	local override = technique.options.status
	if override == false then
		return nil
	end
	return if type(override) == "string" then override else Domains.byId[technique.domain].status
end

-- Whether a technique's hits can trigger Hit reactions (the server skips non-damaging techniques).
function ComboLookup.triggers(technique: Technique): boolean
	return technique.options.nonDamaging ~= true
end

-- Every way to make a reaction: a list of recipes, each one or two terms (setup first, trigger second).
function ComboLookup.recipes(reaction: Reaction): { { Term } }
	if reaction.kind == "Hit" then
		local list = {}
		for _, pair in reaction.pairs :: { Reactions.Pair } do
			local trigger = domainTerm(pair.domain, nil, reaction.except)
			trigger.hit = true
			table.insert(list, { statusTerm(pair.status), trigger })
		end
		return list
	end
	local a, b = reaction.a :: string, reaction.b :: string
	local suffix = SUFFIX[reaction.kind]
	local first = if reaction.kind == "Ally" then statusTerm(a) else domainTerm(a, suffix)
	first.makes = if first.cloud then nil else MAKES[reaction.kind]
	if reaction.kind == "Gate" then
		return { { first } }
	end
	-- the second side is a field only when two fields meet; a cloud or a construct reacts to a plain cast
	local fields = reaction.kind == "Field" and not first.cloud
	local second = domainTerm(b, if fields or reaction.kind == "Ally" then suffix else nil)
	second.makes = if fields then "field" else nil
	return { { first, second } }
end

-- What the reaction does: its text without the leading "Wet + Fire: " recipe, capitalised.
function ComboLookup.summary(reaction: Reaction): string
	local effect = string.match(reaction.text, ": (.+)$") or reaction.text
	return string.upper(string.sub(effect, 1, 1)) .. string.sub(effect, 2)
end

-- One colour for a reaction: its first recipe's trigger (the hit that sets it off), or the setup when any hit does.
function ComboLookup.color(reaction: Reaction): Color3
	local terms = ComboLookup.recipes(reaction)[1]
	local trigger = terms[#terms]
	return if trigger.any then terms[1].color else trigger.color
end

-- Who applies a status: each domain whose primary status it is, then each technique that overrides to it.
function ComboLookup.setters(status: string): { { domain: string, technique: string? } }
	local list = {}
	for _, domain in Domains.list do
		if domain.status == status then
			table.insert(list, { domain = domain.id })
		end
	end
	for _, technique in Techniques.list do
		if technique.options.status == status or technique.options.allyStatus == status then
			table.insert(list, { domain = technique.domain, technique = technique.name })
		end
	end
	return list
end

-- The Hit reaction a direct hit of `domain` triggers on a target carrying `statuses`, in the server's R order.
-- Ignores the server's per-target locks, so it can name a reaction that is still locked for a few seconds.
function ComboLookup.hitReaction(statuses: { string }, domain: string): Reaction?
	for _, reaction in Reactions.list do
		for _, pair in (reaction.pairs or {}) :: { Reactions.Pair } do
			local domainFits = if pair.domain == "*" then domain ~= reaction.except else pair.domain == domain
			if domainFits and table.find(statuses, pair.status) then
				return reaction
			end
		end
	end
	return nil
end

-- Whether a technique can supply one side of a recipe.
function ComboLookup.provides(technique: Technique, term: Term): boolean
	local options = technique.options
	if term.hit and not ComboLookup.triggers(technique) then
		return false
	elseif term.makes == "field" and not (technique.frame == "Field" or options.trail) then
		return false
	elseif term.makes == "construct" and not (technique.frame == "Wall" or technique.frame == "Summon") then
		return false
	elseif term.makes == "gates" and not options.gates then
		return false
	elseif term.status then
		return ComboLookup.techniqueStatus(technique) == term.status or technique.options.allyStatus == term.status
	elseif term.any then
		return technique.domain ~= term.except
	elseif term.cloud then
		return technique.options.cloud == true
	end
	return technique.domain == term.domain
end

-- Reaction ids this loadout (technique ids, "" = empty) can do alone: one technique provides the setup term and
-- a different one the trigger term.
-- ponytail: the trigger side of Construct and Ally recipes is checked by domain only (R13 really needs the Ward
-- Glyph, R23 a heal). Check technique options here if the guide promises one of those wrongly.
function ComboLookup.loadoutCombos(ids: { string }): { [string]: boolean }
	local techniques = {}
	for _, id in ids do
		local technique = Techniques.byId[id]
		if technique then
			table.insert(techniques, technique)
		end
	end
	local doable = {}
	for _, reaction in Reactions.list do
		for _, terms in ComboLookup.recipes(reaction) do
			for i, first in techniques do
				for j, second in techniques do
					local setup = ComboLookup.provides(first, terms[1])
					if setup and (#terms == 1 or (i ~= j and ComboLookup.provides(second, terms[2]))) then
						doable[reaction.id] = true
					end
				end
			end
		end
	end
	return doable
end

return ComboLookup
