--!strict
-- Reusable affinity effects. Affinities.luau lists effects as { p = "<name>", ...params }; the Affinity system
-- implements each name. Params are listed so the spec can reject typos. All values are capped by the engine.

return {
	ShieldOnHit = { "coef", "icd" }, -- shield of coef x Power on a direct hit, once per icd seconds
	Lifesteal = { "frac", "cap" }, -- recover frac of direct damage, at most cap x max HP per second
	Finisher = { "below", "bonus" }, -- +bonus damage against targets under below HP fraction
	Berserk = { "below", "bonus" }, -- +bonus damage while own HP is under below fraction
	LastStand = { "below", "reduction" }, -- take reduction less damage while under below HP fraction
	Precision = { "hits", "bonus" }, -- +bonus damage after this many landed casts in a row
	SlowOnHit = { "slow", "duration", "icd" }, -- affinity slow (not a domain status)
	MarkOnHit = { "mark", "hits", "heal", "damage" }, -- after hits, applies an affinity mark; next hit consumes it
	Echo = { "chance", "coef" }, -- chance of a delayed extra hit (cannot trigger anything)
	CooldownRefund = { "chance", "frac" }, -- chance to refund frac of the cooldown on cast
	EnergyOnDodge = { "amount" }, -- energy on a successful dodge
	Evasion = { "chance" }, -- chance to avoid an incoming hit
	CheatDeath = { "cooldown", "heal" }, -- survive a killing blow at heal fraction HP, long cooldown
	Regen = { "perSec" }, -- recover perSec x max HP every second
	Mitigation = { "frac" }, -- take frac less damage
	StaggerPower = { "bonus" }, -- +bonus stagger on hits
	Flank = { "bonus" }, -- +bonus damage from behind
	Stacks = { "on", "max", "bonus", "decay" }, -- on Hit/Takedown/Dodge/Cast: +bonus damage per stack
	ConcealOnTakedown = { "duration" }, -- hidden from enemies after a takedown
	HealOnTakedown = { "frac" }, -- recover frac of max HP on a takedown
	ShieldOnDodge = { "coef", "icd" }, -- shield after a dodge
	EmpowerAfterDodge = { "bonus", "window" }, -- next cast within window seconds after a dodge deals +bonus
	ExplodeOnHit = { "chance", "coef", "radius" }, -- chance of a small explosion at the target
	Cleanse = { "interval" }, -- removes one debuff from self every interval seconds
	AllyAura = { "radius", "heal", "mitigation" }, -- nearby allies regenerate heal x max HP/s and take less damage
	AbsorbShield = { "frac", "icd" }, -- frac of damage taken comes back as a shield
	VsDebuffed = { "bonus" }, -- +bonus damage against targets with any debuff
	DebuffDuration = { "bonus" }, -- statuses you apply last +bonus fraction longer (max 8 s)
	OpeningHit = { "bonus" }, -- +bonus damage on the first hit against a full-HP target
	MoveEmpower = { "bonus", "after" }, -- +bonus damage on the first cast after moving for `after` seconds
	AirborneBonus = { "bonus" }, -- +bonus damage while airborne or against lifted targets
	EmergencyHeal = { "below", "frac", "cooldown" }, -- heal frac of max HP when dropping under below, on cooldown
	ShieldBreakEmpower = { "bonus" }, -- when your shield breaks, the next cast deals +bonus
	EmpowerAfterRecovery = { "bonus", "window" }, -- after a heal or emergency recovery, next cast deals +bonus
}
