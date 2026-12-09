--!strict
-- Forge numbers and pure maths (starting proposals): odds, pity, strike quality, crack chance. No state, no random
-- source here: the server passes in what it rolled. See docs/MVP-SPEC.md, "Forge: heat, strike and quench".

local Forge = {}

Forge.HEAT_SECONDS = 8 -- heat falls from 1 to 0 over this long
Forge.HOT_SECONDS = 5.2 -- heat of at least 0.35: strikes inside it can score
Forge.BEAT = 0.9 -- seconds between beats, from the start of the attempt
Forge.PERFECT = 0.12 -- seconds either side of a beat
Forge.GOOD = 0.25
Forge.MIN_GAP = 0.25 -- least seconds between two counted strikes
Forge.SAFE_STRIKES = 3
Forge.MAX_STRIKES = 12
Forge.TIMEOUT = 20 -- the server quenches this long after Begin
Forge.BONUS_CAP = 0.15
Forge.CHANCE_CAP = 0.95
Forge.CHARM_BONUS = 0.05
Forge.WEATHER_BONUS = 0.05 -- per weather material added to an attempt (0 to Weather.FORGE_MAX of them)
Forge.PING_GRACE = 0.1 -- a strike is judged at receive time minus min(ping, this)
Forge.RANGE = 12 -- studs from a `Forge` for Begin and Bellows
Forge.WATCH_RANGE = 40 -- players this close see the attempt
Forge.ANNOUNCE_AT = 7
Forge.BELLOWS_COOLDOWN = 1.5
Forge.BELLOWS_MAX = 4
Forge.BELLOWS_EXTRA = 0.8 -- seconds of heat one pump adds
Forge.HELPER_XP = 5

-- Base chance to reach each level (index = level reached).
Forge.odds = { 1, 0.95, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2 }

-- Essence item id to the element it gives a weapon.
Forge.essences = { essence_fire = "Fire", essence_frost = "Frost" } :: { [string]: string }
Forge.CHARM = "charm_forge"

local QUALITY_BONUS = { Perfect = 0.03, Good = 0.015, Miss = 0 }

function Forge.baseChance(reach: number): number
	return Forge.odds[reach] or 0
end

-- Attempts since the last success after which the next attempt is guaranteed (0: never fails).
function Forge.pityNeeded(reach: number): number
	local base = Forge.baseChance(reach)
	if base >= 1 then
		return 0
	end
	return math.max(2, math.ceil(1 / base))
end

-- The chance shown and rolled: base plus the strike bonus, a charm and weather materials, capped at 95% (a 100% base stays 100%).
function Forge.chance(reach: number, bonus: number, charm: boolean, weatherMaterials: number?): number
	local base = Forge.baseChance(reach)
	if base >= 1 then
		return 1
	end
	return math.min(
		Forge.CHANCE_CAP,
		base
			+ math.min(bonus, Forge.BONUS_CAP)
			+ (if charm then Forge.CHARM_BONUS else 0)
			+ (weatherMaterials or 0) * Forge.WEATHER_BONUS
	)
end

-- Seconds since the attempt began (already ping-adjusted) to "Perfect" / "Good" / "Miss". `hotSeconds` grows with bellows.
function Forge.quality(elapsed: number, hotSeconds: number): string
	if elapsed > hotSeconds or elapsed < 0 then
		return "Miss"
	end
	local beat = math.max(1, math.floor(elapsed / Forge.BEAT + 0.5))
	local off = math.abs(elapsed - beat * Forge.BEAT)
	if off <= Forge.PERFECT then
		return "Perfect"
	elseif off <= Forge.GOOD then
		return "Good"
	end
	return "Miss"
end

function Forge.strikeBonus(quality: string): number
	return QUALITY_BONUS[quality] or 0
end

-- Chance that strike number `strikes` cracks the metal (0 for the first SAFE_STRIKES).
function Forge.crackChance(strikes: number, miss: boolean, charm: boolean): number
	if strikes <= Forge.SAFE_STRIKES then
		return 0
	end
	local chance = 0.06 * (strikes - Forge.SAFE_STRIKES) + (if miss then 0.04 else 0)
	return math.min(1, chance * (if charm then 0.75 else 1))
end

return Forge
