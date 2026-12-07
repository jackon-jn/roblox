--!strict
-- Attribute bonuses an affinity may grant (all fractions, e.g. 0.05 = +5%), with the engine cap for the total.

return {
	maxHealth = 0.3, -- max HP
	power = 0.2, -- outgoing damage, heal and shield
	crit = 0.25, -- critical chance (absolute, base 0.05; crits deal 1.5x)
	speed = 0.25, -- movement speed
	defense = 0.3, -- incoming damage reduction
	regen = 0.02, -- max HP regenerated per second
	energyRegen = 0.5, -- energy recovery speed
	cooldown = 0.35, -- cooldown reduction
	stamina = 0.5, -- stamina recovery speed
	staggerResist = 0.5, -- less stagger taken
	healing = 0.3, -- more healing received
}
