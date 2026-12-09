--!strict
-- Every texture the effects use, in one place. White-on-transparent so colour comes from the emitter or beam.
-- Sheets listed in `grid` are flipbooks (a phone low on memory may show only their first frame).

local function asset(id: number): string
	return `rbxassetid://{id}`
end

return {
	-- Flipbook sheets (frames left to right, top to bottom), by texture.
	grid = {
		[asset(115918463288486)] = Enum.ParticleFlipbookLayout.Grid8x8, -- fireBurst
		[asset(120009833177187)] = Enum.ParticleFlipbookLayout.Grid8x8, -- flameLoop
		[asset(71717179825273)] = Enum.ParticleFlipbookLayout.Grid8x8, -- smokeToon
		[asset(80501941361829)] = Enum.ParticleFlipbookLayout.Grid8x8, -- shockwave
		[asset(114320280729231)] = Enum.ParticleFlipbookLayout.Grid8x8, -- slashArc
		[asset(120144878966980)] = Enum.ParticleFlipbookLayout.Grid8x8, -- sparkBurst
		[asset(107842774920999)] = Enum.ParticleFlipbookLayout.Grid4x4, -- ember
	} :: { [string]: Enum.ParticleFlipbookLayout },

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

	-- Toon VFX set made for this game by tools/vfx/maketex.py (art/vfx/textures), uploaded 2026-12-08 as Decals;
	-- these are their image ids. Flipbook sheets are listed in `grid` below.
	-- Cel flipbooks rendered in Blender by art/vfx/flipbooks.py (art/vfx/textures/flip, see its README), uploaded
	-- to the Aevrathos group on 2026-12-09 as Images. 8 x 8 sheets of 64 frames unless noted.
	fireBurst = asset(115918463288486), -- fire_burst.png: white-hot core blooms into cel bands, breaks up
	flameLoop = asset(120009833177187), -- flame_loop.png: rising flame tongue, seamless loop
	smokeToon = asset(71717179825273), -- smoke_toon.png: puffy cel smoke eaten into wisps
	shockwave = asset(80501941361829), -- shockwave.png: flat ring that grows, thins and breaks into arcs
	slashArc = asset(114320280729231), -- slash_arc.png: crescent smear that tears into shards
	sparkBurst = asset(120144878966980), -- spark_burst.png: core flash, then needle sparks
	ember = asset(107842774920999), -- ember.png: 4 x 4 flickering ember, loop
	-- 8 x 4 sheet of tall 256 x 512 frames: not a ParticleEmitter grid, so not in `grid` (code-driven use only).
	fireColumn = asset(100112884596146), -- fire_column_loop.png: tall pillar flame, loop
	impactStar = asset(121094234995450), -- impact_star.png: sharp anime impact spikes
	shockRing = asset(116604875426361), -- shock_ring.png: thin broken ring
	speedLines = asset(94405179917666), -- speed_lines.png: radial speed lines
	crack = asset(93394838966505), -- ground_crack.png: radial ground cracks
	scorch = asset(123456005118471), -- scorch.png: dark scorch splat (decal)
	swoosh = asset(88348192252892), -- swoosh.png: slash crescent with speed streaks
	flameStrip = asset(97677801208131), -- flame_strip.png: vertical tiling flame column (beams)
	heatTrail = asset(107237943915479), -- heat_trail.png: flame ribbon (trails)
	emberStreak = asset(78137628214357), -- ember_streak.png: spark streak
	fireSeal = asset(75553450760362), -- rune_seal_fire.png: fire sigil
}
