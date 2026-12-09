--!strict
-- Gate Surge pure maths: enemy count and health for the players in the ring, and each player's reward from contribution.

local Waves = require(script.Parent.Waves)

local HEALTH_CAP = 3

local Rules = {}

function Rules.count(wave: Waves.Wave, players: number): number
	return math.min(wave.cap, wave.base + wave.perPlayer * (math.max(players, 1) - 1))
end

function Rules.healthMult(wave: Waves.Wave, players: number): number
	local scaled = math.min(HEALTH_CAP, 1 + wave.healthPerPlayer * (math.max(players, 1) - 1))
	return scaled * (wave.healthBase or 1)
end

-- Everyone with contribution above 0 gets the minimum plus a pool share (one player at most `maxShare` of the pool).
function Rules.payouts<K>(contribution: { [K]: number }): { [K]: { xp: number, gold: number } }
	local total, count = 0, 0
	for _, value in contribution do
		if value > 0 then
			total += value
			count += 1
		end
	end
	local out = {}
	local reward = Waves.reward
	for key, value in contribution do
		if value > 0 then
			local share = math.min(value / total, reward.maxShare)
			out[key] = {
				xp = math.floor(reward.minXp + reward.poolXp * count * share),
				gold = math.floor(reward.minGold + reward.poolGold * count * share),
			}
		end
	end
	return out
end

return Rules
