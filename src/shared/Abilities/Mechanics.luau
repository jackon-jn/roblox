--!strict
-- How a technique behaves (docs/ABILITY-REDESIGN.md section 3). Each technique has one mechanic; the mechanic
-- fixes its frame (energy, cooldown, range from Frames), its timings and how it is answered in PvP.
-- windup: seconds before it fires (the visible tell). recovery: seconds after it fires before the next cast.
-- input: Tap (cast on press), Hold (charges while held, fires on release or at `maxHold`), Recast (a second press
-- within `recastWindow` does the second half). move = a movement technique (at most MAX_MOVE per loadout).

export type Mechanic = {
	id: string,
	frame: string,
	windup: number,
	recovery: number,
	input: "Tap" | "Hold" | "Recast",
	maxHold: number?,
	recastWindow: number?,
	move: boolean?,
	channel: number?, -- seconds the effect keeps the caster busy after it fires (no other cast meanwhile)
	range: number?, -- aim reach in studs, when it differs from the frame's (Sky Strike aims from high up)
	counter: string,
	text: string,
}

local function m(
	id: string,
	frame: string,
	windup: number,
	recovery: number,
	counter: string,
	text: string,
	extra: { [string]: any }?
): Mechanic
	local entry: any = {
		id = id,
		frame = frame,
		windup = windup,
		recovery = recovery,
		input = "Tap",
		counter = counter,
		text = text,
	}
	for key, value in (extra or {}) :: { [string]: any } do
		entry[key] = value
	end
	return entry
end

local LIST: { Mechanic } = {
	-- Ranged (Bolt frame)
	m("Bolt", "Bolt", 0.25, 0.3, "Sidestep, walls", "Straight projectile"),
	m("BurstFire", "Bolt", 0.2, 0.4, "Strafe", "Quick projectiles in a line"),
	m("Lob", "Bolt", 0.35, 0.3, "Leave the landing circle", "Arcing throw that splashes where it lands"),
	m(
		"Lance",
		"Bolt",
		0.1,
		0.5,
		"Watch the charge glow, sidestep",
		"Hold to charge; full charge flies faster and pierces",
		{ input = "Hold", maxHold = 1 }
	),
	m(
		"ChargeBolt",
		"Bolt",
		0.1,
		0.35,
		"Watch it grow, sidestep the big one",
		"Charge a fireball (full at 1.2 s, holds 2 s more); click to throw it far, right click to lob it close",
		{ input = "Hold", maxHold = 3.2 }
	),
	m("Boomerang", "Bolt", 0.25, 0.3, "Move off the line twice", "Flies out and returns"),
	m("Ricochet", "Bolt", 0.25, 0.3, "Spread out", "Bounces to more enemies"),
	m("Orb", "Bolt", 0.3, 0.3, "Outrun it, walls", "Slow homing orb"),
	m("Phase", "Bolt", 0.4, 0.4, "Dodge (it ignores walls)", "Passes through walls and shields"),
	m("Feint", "Bolt", 0.3, 0.3, "Dodge both", "A real and a fake projectile"),
	m(
		"Channel",
		"Bolt",
		0.3,
		0.4,
		"Break line of sight, interrupt",
		"Continuous beam; the caster walks slowly",
		{ channel = 1.2 }
	),
	-- Melee (Strike frame)
	m("Sweep", "Strike", 0.3, 0.35, "Stay out of the cone", "Cone in front"),
	m("Hook", "Strike", 0.3, 0.5, "Sidestep; a miss is punishable", "Pulls the first enemy to you"),
	m("Lunge", "Strike", 0.25, 0.4, "Dodge sideways", "Steps in, then hits"),
	m("Launcher", "Strike", 0.3, 0.4, "Dodge", "Uppercut that lifts"),
	m(
		"Combo",
		"Strike",
		0.2,
		0.4,
		"Dodge between hits",
		"Recast up to 2 times; the 3rd hit is heavy",
		{ input = "Recast", recastWindow = 1.2 }
	),
	m("Spin", "Strike", 0.35, 0.4, "Range", "Slash all around"),
	m(
		"Charge",
		"Strike",
		0.1,
		0.6,
		"Interrupt it or back away",
		"Hold to power up; super armor while charging",
		{ input = "Hold", maxHold = 1.5 }
	),
	m("Grab", "Strike", 0.25, 0.6, "Dodge beats grab", "Catches even a blocking target"),
	m("Interrupt", "Strike", 0.2, 0.4, "Do not cast in its range", "Cancels a target's windup and silences"),
	m("Seal", "Strike", 0.3, 0.4, "Keep distance", "Target cannot dash or blink"),
	-- Area (Burst frame)
	m("Pillar", "Burst", 0.8, 0.4, "Leave the circle", "Telegraphed eruption at a point"),
	m("Implode", "Burst", 0.6, 0.4, "Dodge out during the pull", "Pulls in, then pops"),
	m("Wave", "Burst", 0.5, 0.5, "Jump over it", "Ground ring that expands outward"),
	m("Line", "Burst", 0.5, 0.5, "Step sideways", "Eruption that travels forward"),
	m("Mark", "Burst", 0.3, 0.3, "Dodge at the right moment", "Marks a target that detonates later"),
	m("Nova", "Burst", 0.4, 0.4, "Range", "Pulse around the caster"),
	m("Leap", "Burst", 0.25, 0.4, "Leave the landing circle", "Pounce to a point and hit on landing"),
	m("Silence", "Burst", 0.8, 0.6, "Leave the circle", "Hit enemies cannot cast"),
	m(
		"ChargeBurst",
		"Burst",
		0.1,
		0.6,
		"Interrupt it or back away",
		"Hold to grow the slam",
		{ input = "Hold", maxHold = 1.5 }
	),
	-- Showpieces (docs/SHOWPIECES.md): interactive anime moves with their own rules
	m(
		"Horizon",
		"Burst",
		0.6,
		0.4,
		"Dodge sideways out of the pull; hit the caster to drop the hold",
		"A black hole pulls enemies in and swallows them into a pocket dimension; recast to choose where it spits them out",
		{ input = "Recast", recastWindow = 5 }
	),
	m(
		"Reaper",
		"Burst",
		0.35,
		0.4,
		"Dodge (Shift) as the windup ends and the grab misses; beyond 14 studs it cannot start",
		"One press on an enemy: a conjured wall, a kick off it, a spinning slash, a collar drag, a throw into a second wall",
		{ channel = 4.3 }
	),
	m(
		"TimeStop",
		"Field",
		0.8,
		0.4,
		"Leave the dome before it closes; interrupt the wind-up",
		"Time stops inside a dome: frozen enemies take every hit at once when it resumes"
	),
	-- Fields
	m("Zone", "Field", 0.4, 0.3, "Do not stand in it", "Area on the ground"),
	m(
		"Barrage",
		"Field",
		0.45,
		0.3,
		"Get out from under it; it follows slowly",
		"A rain of meteors for 5 s on a circle that follows the caster's pointer"
	),
	m("Storm", "Field", 0.5, 0.4, "Outwalk it", "Moving area that drifts toward the aim"),
	-- Aura's 0.7 s windup is Char Mantle's implosion (0.5 s) and the silence before the snap (0.2 s)
	m("Aura", "Field", 0.7, 0.3, "Keep distance; interrupt the implosion", "Area that follows the caster"),
	m("Cloud", "Field", 0.4, 0.3, "Fight outside it", "Blocks targeting through it"),
	m("Cage", "Field", 0.7, 0.5, "Leave before it closes", "Ring wall that keeps enemies in"),
	m("Gates", "Field", 0.4, 0.3, "Camp the exit", "Linked gates"),
	-- Movement (Dash frame)
	m("Dash", "Dash", 0.1, 0.3, "Hit the end point", "Ground dash", { move = true }),
	m("Steer", "Dash", 0.15, 0.3, "Hit the surfer", "Surf you can steer", { move = true }),
	m(
		"Fuse",
		"Dash",
		0.1,
		0.3,
		"Step off the glowing fuse before the recast",
		"A 4.5 s fire sprint you steer that lays a fuse; recast detonates the whole line",
		{ move = true, input = "Recast", recastWindow = 6.5 }
	),
	m(
		"Charges",
		"Dash",
		0.05,
		0.2,
		"Tiny distance each",
		"Two very short dashes",
		{ move = true, input = "Recast", recastWindow = 2 }
	),
	m("Blink", "Dash", 0.25, 0.35, "Watch the exit spark", "Instant teleport", { move = true }),
	m(
		"Swap",
		"Bolt",
		0.25,
		0.4,
		"Dodge the dart or clear the mark",
		"Marks a target; recast swaps places",
		{ move = true, input = "Recast", recastWindow = 3 }
	),
	m(
		"Grapple",
		"Dash",
		0.15,
		0.3,
		"Hit the anchor point",
		"Throw an anchor; recast pulls you to it",
		{ move = true, input = "Recast", recastWindow = 4 }
	),
	m("Jump", "Dash", 0.25, 0.4, "Leave the landing circle", "Leap to a point", { move = true }),
	m("Air", "Dash", 0.15, 0.3, "Anti-air", "Launch up and forward", { move = true }),
	m(
		"SkyDrop",
		"Dash",
		0.15,
		0.3,
		"Leave the circle on the ground",
		"Shoot into the sky, aim a circle on the ground from straight above; press or click to strike it",
		{ move = true, input = "Recast", recastWindow = 4, range = 90 }
	),
	m("PhaseStep", "Dash", 0.15, 0.4, "Hit the end point", "Pass through; projectiles miss", { move = true }),
	m(
		"Recall",
		"Trap",
		0.2,
		0.3,
		"Camp the anchor",
		"Recast returns you to the anchor",
		{ move = true, input = "Recast", recastWindow = 12 }
	),
	-- Defence (Guard frame)
	m("Parry", "Guard", 0.05, 1, "Wait it out, then punish", "Short window: negate a hit and riposte"),
	m(
		"Block",
		"Guard",
		0.05,
		0.3,
		"Grab or go behind",
		"Hold to block frontal damage",
		{ input = "Hold", maxHold = 4 }
	),
	m("Reflect", "Guard", 0.05, 0.8, "Do not shoot into it", "Projectiles bounce back"),
	m("Absorb", "Guard", 0.1, 0.4, "Stop attacking, back away", "Stores damage, then releases it"),
	m("Armor", "Guard", 0.2, 0.3, "Kite it, use statuses", "No stagger or knockback, less damage"),
	m("Dome", "Guard", 0.4, 0.4, "Walk inside", "Bubble that blocks projectiles for allies"),
	m("Orbit", "Guard", 0.2, 0.3, "Shoot the stones away", "Orbiting stones each block a projectile"),
	m("DeathDefy", "Guard", 0.2, 0.4, "Burst after it ends", "Cannot drop below 1 HP for a while"),
	-- Support (Aid frame)
	m("Heal", "Aid", 0.4, 0.3, "Interrupt the healer", "Heal allies"),
	m("Haste", "Aid", 0.3, 0.3, "Peel the buffed ally", "Speed or resource buff"),
	m("Cleanse", "Aid", 0.3, 0.3, "Reapply", "Remove a debuff"),
	m("Tether", "Aid", 0.3, 0.4, "Walk out of range", "Link: share healing with an ally or drain an enemy"),
	m("Ward", "Aid", 0.3, 0.3, "Break the construct", "Reinforce or shield"),
	-- Constructs (Wall, Summon, Trap frames)
	m("Wall", "Wall", 0.4, 0.3, "Go around, break it", "Barrier with HP"),
	m(
		"Minion",
		"Summon",
		0.4,
		0.3,
		"Kill it",
		"Summons a fighter; press again to send it at an enemy or a spot",
		{ input = "Recast", recastWindow = 12 }
	),
	m(
		"Horde",
		"Summon",
		0.5,
		0.3,
		"Kill them one by one, or the caster",
		"A pack of small fighters claws out of the ground; press again to send them all",
		{ input = "Recast", recastWindow = 12 }
	),
	m("Turret", "Summon", 0.4, 0.3, "Kill it", "Fixed shooter"),
	m("Healer", "Summon", 0.4, 0.3, "Kill it", "Heals or repairs near it"),
	m("Decoy", "Summon", 0.3, 0.3, "Find the real one", "Fake target"),
	m("Clone", "Summon", 0.3, 0.3, "Kill the clone", "Copies your next casts at reduced power"),
	m("Mine", "Trap", 0.3, 0.3, "Spot it, dodge through", "Trap that triggers on the first enemy"),
	m("TetherTrap", "Trap", 0.3, 0.3, "Dodge through it", "Keeps the first enemy near the trap"),
	m("Node", "Trap", 0.3, 0.3, "Break it", "Zaps nearby enemies"),
}

local byId: { [string]: Mechanic } = {}
for _, entry in LIST do
	byId[entry.id] = entry
end

return {
	list = LIST,
	byId = byId,
	MAX_MOVE = 2, -- movement techniques per loadout (user decision 2026-12-08)
}
