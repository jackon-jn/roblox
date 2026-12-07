--!strict
-- Every option key a technique in Techniques.luau may set, with its Luau type. The Combat system implements each
-- key; the spec rejects any key not listed here, so data and engine cannot drift apart.

return {
	status = "string|false", -- status applied instead of the domain's primary status (false = none)
	nonDamaging = "boolean", -- deals no damage (utility only)
	pierce = "number", -- Bolt passes through this many extra targets
	chain = "number", -- after the first hit, jumps to this many enemies within 10 studs (damage split)
	pull = "number", -- pulls hit enemies this many studs toward the caster or the cast point
	push = "number", -- pushes hit enemies this many studs away
	lift = "boolean", -- lifts light enemies briefly
	stagger = "number", -- extra stagger buildup on hit
	slow = "number", -- extra movement slow (fraction) for 2 s
	lifesteal = "number", -- caster recovers this fraction of damage dealt (capped)
	heal = "number", -- heal coefficient (overrides the frame value)
	shield = "number", -- shield coefficient for the caster or allies
	cleanse = "boolean", -- removes one ordinary debuff from allies
	allyStatus = "string", -- allied buff status given (Blessing, Harmony)
	allySpeed = "number", -- allied movement speed bonus (fraction) for 4 s
	allyEnergy = "number", -- energy given to allies
	allyStamina = "number", -- stamina given to allies
	allyHaste = "number", -- allied windup reduction (fraction) for 5 s
	delayed = "number", -- the hit lands this many seconds after the windup
	followup = "number", -- a second capped hit of this coefficient 0.5 s later
	conceal = "number", -- caster is hidden from enemies for this many seconds
	teleport = "boolean", -- Dash teleports to a checked clear point instead of sliding
	trail = "boolean", -- Dash leaves a short field of its status along the path
	decoy = "boolean", -- leaves a decoy that enemies target
	spread = "number", -- spreads one stack of the applied status to this many nearby enemies
	consumeOwn = "boolean", -- consumes the caster's own marks on targets for a capped heal
	bonusVs = "table", -- { status = string, mult = number }: more damage against targets with that status
	rearBonus = "number", -- extra damage fraction when hitting from behind
	reflect = "boolean", -- Guard: the first melee attacker gets the status
	repair = "boolean", -- repairs owned constructs instead of damaging
	reinforce = "boolean", -- reinforces allied constructs and shields (R13)
	anchor = "boolean", -- recast returns the caster to the saved point
	gates = "boolean", -- places linked gates (R28)
	summon = "string", -- Melee, Ranged, Shield, Repair, Decoy, Turret, Plant
	slots = "number", -- summon slots used (default 1)
	follow = "boolean", -- the field, wall or ward follows the caster
	absorb = "number", -- Wall/Guard absorbs at most this many projectiles
	revealOnHit = "boolean", -- reveals concealed or decoy targets it hits
	markOnTouch = "boolean", -- Wall marks enemies that touch it
	slowProjectiles = "boolean", -- Guard slows enemy projectiles near the caster
	npcConfuse = "boolean", -- enemies inside lose their target
	cloud = "boolean", -- the field is a cloud (R17, R18)
	living = "boolean", -- the field is living growth (R06, R20)
	speedBoost = "number", -- caster speed bonus (fraction) for 2 s after the cast
	hpCost = "number", -- costs this fraction of the caster's max health instead of energy (never lethal)
}
