--!strict
-- Kill rewards per enemy kind (code-free data): XP and a gold range. Kinds not listed (training dummies) give nothing.
-- Values are starting proposals.

export type Reward = { xp: number, gold: { min: number, max: number } }

local rewards: { [string]: Reward } = {
	Bandit = { xp = 20, gold = { min = 3, max = 8 } },
}

return rewards
