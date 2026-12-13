--!strict
-- Every Ember Bolt number (copied from the old game's Ranged.ChargeBolt, Frames and Core). The server owns all of
-- them; the client reads only what it needs to draw the same timings and sizes.

local POWER = 100 -- damage of a full-strength hit, before the move's magnitude
local MAGNITUDE = 0.85 -- the Bolt frame's damage share

local Config = {
	TOOL_NAME = "Ember Bolt", -- the hotbar Tool (StarterPack, slot 1); the move only works while it is equipped
	TAP_TIME = 0.3, -- a click shorter than this latches the charge; longer, and letting go throws
	AIM_RANGE = 300, -- how far the client's pointer ray reaches
	MAX_AIM_DISTANCE = 600, -- the server refuses an aim point further than this from the caster

	WINDUP = 0.1, -- seconds before the ball starts to grow
	MAX_HOLD = 3.2, -- seconds the charge can be held before it throws itself
	GROW_TIME = 1.2, -- seconds of holding to a full-size ball
	HIT_PLAYERS = false, -- friendly fire off until the game has PvP rules; NPCs are always hit
	COOLDOWN = 4, -- seconds from the start of a cast
	MIN_CALL_GAP = 0.05, -- per player and remote: closer calls are dropped

	FULL_GROWN = 0.98, -- grown at or above this counts as a full ball

	-- the far throw
	RANGE = 75,
	SPEED = 95,
	SPEED_SMALL = 1.15, -- speed multiplier at grown 0 ...
	SPEED_FULL_LESS = 0.3, -- ... minus this at grown 1 (a big ball is slower)
	SMALL_RADIUS = 0.9,
	FULL_RADIUS = 3.2,
	SPIN_TIME = 0.3, -- the spin before the bolt leaves
	MUZZLE_HEIGHT = 1, -- the bolt leaves this far above the caster's root
	LEVEL_DROP = 1.5, -- the aim is never lower than this below the muzzle, so the bolt flies at chest height
	PIERCE_FULL = 2, -- extra bodies a full ball passes through
	DIRECT_BASE = 0.6,
	DIRECT_GROWN = 0.75,
	PUSH_BASE = 4,
	PUSH_GROWN = 8,
	PUSH_TIME = 0.2,
	BLAST_RADIUS = 9, -- a full ball explodes where it ends
	BLAST_PUSH = 10,
	BLAST_SCALE = 0.7,

	-- the close lob
	LOB_RANGE = 30,
	HOP_TIME = 0.45,
	LOB_FLIGHT = 0.25,
	LOB_RADIUS_BASE = 4,
	LOB_RADIUS_GROWN = 5,
	LOB_SCALE_BASE = 0.5,
	LOB_SCALE_GROWN = 0.6,
	LOB_LAUNCH_HEIGHT = 4.5, -- above the root, plus half the ball
	FIELD_BASE = 3, -- seconds the crater burns ...
	FIELD_GROWN = 2, -- ... plus this at full charge
	FIELD_DPS = POWER * MAGNITUDE * 0.4 / 5,

	-- Scorch: the burn left on a body the ball touched
	BURN_TIME = 4,
	BURN_DPS_PER_STACK = POWER * 0.1 / 4,
	BURN_MAX_STACKS = 2,

	-- drawn sizes (the client)
	SMALL_BALL = 0.9 * 1.6,
	FULL_BALL = 3.2 * 1.6,
}

-- Damage of one hit at `scale` (1 = a full-strength Bolt hit); the part above 1 adds at most 35%.
function Config.damage(scale: number): number
	return POWER * MAGNITUDE * math.min(scale, 1) * (1 + math.clamp(scale - 1, 0, 0.35))
end

return Config
