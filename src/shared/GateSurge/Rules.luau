--!strict
-- Gate Surge pure maths: enemy count and health for the players in the ring, and each player's reward from contribution.

local Waves = require(script.Parent.Waves)

local HEALTH_CAP = 3

local Rules = {}

-- `mult` is the LiveConfig enemy-count multiplier; a wave never ends up empty.
function Rules.count(wave: Waves.Wave, players: number, mult: number?): number
	local count = math.min(wave.cap, wave.base + wave.perPlayer * (math.max(players, 1) - 1))
	return math.max(1, math.floor(count * (mult or 1) + 0.5))
end

function Rules.healthMult(wave: Waves.Wave, players: number): number
	local scaled = math.min(HEALTH_CAP, 1 + wave.healthPerPlayer * (math.max(players, 1) - 1))
	return scaled * (wave.healthBase or 1)
end

-- Everyone with contribution above 0 gets the minimum plus up to one full pool part. The part is scaled by
-- value / total * count and capped at 1, so a solo player and an equal group member earn the same, and extra
-- one-hit alts never raise what a strong player gets.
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
			local part = math.min(value / total * count, 1)
			out[key] = {
				xp = math.floor(reward.minXp + reward.poolXp * part),
				gold = math.floor(reward.minGold + reward.poolGold * part),
			}
		end
	end
	return out
end

return Rules
