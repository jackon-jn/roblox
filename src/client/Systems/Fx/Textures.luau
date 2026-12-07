--!strict
-- Every texture the effects use, in one place. All are white-on-transparent single images (no flipbooks),
-- so they read the same on low-memory phones; colour comes from the emitter or beam.

local function asset(id: number): string
	return `rbxassetid://{id}`
end

return {
	-- Built into Roblox Studio (rbxasset://, no upload).
	sparkles = "rbxasset://textures/particles/sparkles_main.dds",

	-- Kenney Particle Pack 1.1 (CC0, https://kenney.nl/assets/particle-pack), "PNG (Transparent)" folder,
	-- 512 x 512, uploaded unchanged on 2026-12-08. The name is the source file.
	ring = asset(138839218618581), -- circle_02.png: crisp ring
	dot = asset(126019832229202), -- circle_05.png: soft dot
	debris = asset(84939073850648), -- dirt_02.png: rock chips
	wisp = asset(78146716417869), -- flame_02.png: wispy flame
	flame = asset(96814020727462), -- flame_05.png: flame tongue
	pulse = asset(98461674902686), -- light_01.png: concentric glow
	sigil = asset(135518988231584), -- magic_01.png: pentagon sigil
	reticle = asset(119934984644321), -- magic_03.png: ring with four points
	muzzle = asset(74069495832530), -- muzzle_02.png: flame burst
	burst = asset(98053550715693), -- scorch_01.png: spiky burst
	claws = asset(130365835238811), -- scratch_01.png: three claw marks
	slash = asset(89763421149913), -- slash_02.png: crescent
	smoke = asset(140176376084070), -- smoke_05.png: cloud puff
	smokeRing = asset(108416439542135), -- smoke_10.png: smoke ring
	arcs = asset(131964282805441), -- spark_02.png: lightning cluster
	bolt = asset(78055784253758), -- spark_06.png: lightning strip
	glint = asset(90209371303190), -- star_07.png: four-point glint
	flare = asset(93387993419055), -- star_09.png: bright flare
	streak = asset(80011800344974), -- trace_01.png: thin streak
	swirl = asset(92815386256201), -- twirl_02.png: swirl
	-- Same pack, uploaded unchanged on 2026-12-08 (second batch).
	fire = asset(85265573159082), -- fire_01.png: fiery cloud
	disc = asset(81149084198728), -- light_03.png: soft disc with faint rings
	seal = asset(138560717401563), -- magic_02.png: rune circle

	-- Made for this game (no source to credit): a 512 x 128 soft-edged strip of light with a slow braid along
	-- its length, drawn with ffmpeg's geq filter. Beams scroll it; bolt trails stretch it.
	ray = asset(79892533546000),
}
