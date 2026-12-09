--!strict
-- The numbers of the movements the client starts on its own at once (no wait for the server): both sides read
-- them, so the client's move and the server's check are the same move. The server's Movement handlers take
-- their PARAMS from here; Hud predicts with them.

return {
	SkyDrop = {
		up = 55, -- studs straight up
		time = 0.4, -- seconds of the rise
		hover = 3.2, -- seconds aiming from above
		reach = 55, -- the dive lands at most this far (flat) from where the caster hovers
		diveSpeed = 170, -- studs/s
		stand = 3, -- the dive ends this far above the ground (root height)
	},
	Fuse = {
		speed = 34, -- studs/s
		run = 4.5, -- seconds of steered sprint
	},
	Chase = {
		speed = 160, -- studs/s flying up to the launched target
		minFlight = 0.18,
		maxFlight = 0.4,
		lift = 1.5, -- aims this far above the target's root
		short = 2.5, -- stops this far short of it
	},
}
