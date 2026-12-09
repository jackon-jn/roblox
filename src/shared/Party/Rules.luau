--!strict
-- Co-op numbers (issue #66, docs/MVP-SPEC.md "Co-op"). Code-free: only values, read by the server and the client.

return {
	PARTY_SIZE = 4,
	INVITE_SECONDS = 60,
	MAX_PENDING = 5, -- invites one player can hold at once

	DOWN_TIME = 20, -- seconds before a downed player dies
	TEAM_RANGE = 80, -- a capable teammate must be this close for a hit to down instead of kill
	REVIVE_RANGE = 8,
	REVIVE_TIME = 3,
	REVIVE_HEALTH = 0.3, -- fraction of max health after a revive
	REVIVE_SHIELD = 3, -- seconds of ForceField after a revive
	REDOWN_PROTECT = 10, -- seconds after a revive in which a lethal hit kills

	SCALE_RADIUS = 60,
	SCALE_MAX = 4,
	HEALTH_PER_EXTRA = 0.6,

	BONUS_RADIUS = 40,
	BONUS_PER_MEMBER = 0.1,
	BONUS_CAP = 0.3,
}
