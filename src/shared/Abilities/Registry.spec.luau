--!strict
-- Headless spec for the hand-written ability registries: domains, frames, statuses and reactions.
local Domains = require(script.Parent.Domains)
local Frames = require(script.Parent.Frames)
local Reactions = require(script.Parent.Reactions)
local Statuses = require(script.Parent.Statuses)

return function()
	assert(#Domains.list == 24, `expected 24 domains, got {#Domains.list}`)
	assert(#Frames.list == 10, `expected 10 frames, got {#Frames.list}`)
	assert(#Reactions.list == 36, `expected 36 reactions, got {#Reactions.list}`)

	for _, domain in Domains.list do
		assert(Statuses.byId[domain.status], `{domain.id} has unknown status {domain.status}`)
	end

	for index, reaction in Reactions.list do
		local expected = string.format("R%02d", index)
		assert(reaction.id == expected, `reaction {index} should be {expected}, got {reaction.id}`)
		if reaction.kind == "Hit" then
			assert(reaction.pairs and #reaction.pairs > 0, `{reaction.id} needs pairs`)
			for _, pair in reaction.pairs :: any do
				assert(Statuses.byId[pair.status], `{reaction.id} unknown status {pair.status}`)
				assert(pair.domain == "*" or Domains.byId[pair.domain], `{reaction.id} unknown domain {pair.domain}`)
			end
		else
			assert(reaction.a and reaction.b, `{reaction.id} needs a and b`)
		end
		if reaction.applyStatus then
			assert(Statuses.byId[reaction.applyStatus], `{reaction.id} unknown applyStatus`)
		end
		if reaction.spread then
			assert(Statuses.byId[reaction.spread.status], `{reaction.id} unknown spread status`)
		end
	end
end
