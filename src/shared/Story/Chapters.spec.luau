--!strict
-- Headless spec for the Story chapter table (`lune run test`).
local Chapters = require(script.Parent.Chapters)

local NEEDS_KEY = { talk = true, reach = true, kill = true }

return function()
	assert(#Chapters.list >= 1, "at least one chapter")
	local chapterIds: { [string]: boolean } = {}
	for _, chapter in Chapters.list do
		assert(not chapterIds[chapter.id], `duplicate chapter id {chapter.id}`)
		chapterIds[chapter.id] = true
		assert(#chapter.steps >= 1, `{chapter.id} needs steps`)
		local stepIds: { [string]: boolean } = {}
		for _, step in chapter.steps do
			local where = `{chapter.id}/{step.id}`
			assert(not stepIds[step.id], `duplicate step id {where}`)
			stepIds[step.id] = true
			assert(Chapters.EVENTS[step.event], `{where}: unknown event {step.event}`)
			assert(
				step.count >= 1 and step.count == math.floor(step.count),
				`{where}: count must be a whole number >= 1`
			)
			assert(not NEEDS_KEY[step.event] or step.key ~= nil, `{where}: {step.event} needs a key`)
			assert(step.text ~= "", `{where}: text`)
			if step.reward then
				assert(step.reward.xp >= 0 and step.reward.gold >= 0, `{where}: rewards must be >= 0`)
				assert((step.reward :: any).items == nil, `{where}: rewards are XP and gold only`)
			end
			if step.dialogue then
				for _, line in step.dialogue do
					assert(line.speaker ~= "" and line.line ~= "", `{where}: empty dialogue line`)
				end
			end
		end
	end
end
