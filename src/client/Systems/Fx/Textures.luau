--!strict
-- Every texture the effects use, in one place. All are white-on-transparent single images (no flipbooks),
-- so they read the same on low-memory phones; colour comes from the emitter or beam.

local function kenney(id: number): string
	return `rbxassetid://{id}`
end

return {
	-- Built into Roblox Studio (rbxasset://, no upload).
	sparkles = "rbxasset://textures/particles/sparkles_main.dds",
	forcefield = "rbxasset://textures/particles/forcefield_glow_main.dds",

	-- Kenney Particle Pack 1.1 (CC0, https://kenney.nl/assets/particle-pack), "PNG (Transparent)" folder,
	-- 512 x 512, uploaded unchanged on 2026-12-08. The name is the source file.
	ring = kenney(138839218618581), -- circle_02.png: crisp ring
	dot = kenney(126019832229202), -- circle_05.png: soft dot
	debris = kenney(84939073850648), -- dirt_02.png: rock chips
	wisp = kenney(78146716417869), -- flame_02.png: wispy flame
	flame = kenney(96814020727462), -- flame_05.png: flame tongue
	pulse = kenney(98461674902686), -- light_01.png: concentric glow
	sigil = kenney(135518988231584), -- magic_01.png: pentagon sigil
	reticle = kenney(119934984644321), -- magic_03.png: ring with four points
	muzzle = kenney(74069495832530), -- muzzle_02.png: flame burst
	burst = kenney(98053550715693), -- scorch_01.png: spiky burst
	claws = kenney(130365835238811), -- scratch_01.png: three claw marks
	slash = kenney(89763421149913), -- slash_02.png: crescent
	smoke = kenney(140176376084070), -- smoke_05.png: cloud puff
	smokeRing = kenney(108416439542135), -- smoke_10.png: smoke ring
	arcs = kenney(131964282805441), -- spark_02.png: lightning cluster
	bolt = kenney(78055784253758), -- spark_06.png: lightning strip
	glint = kenney(90209371303190), -- star_07.png: four-point glint
	flare = kenney(93387993419055), -- star_09.png: bright flare
	streak = kenney(80011800344974), -- trace_01.png: thin streak
	swirl = kenney(92815386256201), -- twirl_02.png: swirl
}
