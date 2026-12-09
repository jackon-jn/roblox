--!strict
-- Kill rewards per enemy kind (code-free data): XP and a gold range. Kinds not listed (training dummies) give nothing.
-- Values are starting proposals.

-- `fadeAbove`: a player above this level gets 25% less per extra level (nothing 4 levels above), so a camp by town cannot be farmed.
export type Reward = { xp: number, gold: { min: number, max: number }, fadeAbove: number? }

local rewards: { [string]: Reward } = {
	Bandit = { xp = 20, gold = { min = 3, max = 8 } },
	Scrapper = { xp = 25, gold = { min = 1, max = 3 }, fadeAbove = 3 },
}

return rewards
