--!strict
-- Combat sound bank (data only): role -> variants. Sfx.luau is the only reader; nothing else names an asset id.
-- Every id is free Creator Store audio used by id (no upload), found with the roblox-sfx skill and
-- proven in Studio on 2026-12-08: IsLoaded, and `length` is the measured Sound.TimeLength in seconds.
-- `skip` is the quiet lead-in (seconds) Sfx jumps over so a hit lands on its frame; `volume` is evened out
-- inside each role. Both come from Sound.PlaybackLoudness sampled in a Studio playtest.
-- Sources: Roblox's licensed libraries (ProSoundEffects, APMOfficial), except flame_loop and
-- crackle_loop, which are community uploads (the licensed library had no fire bed) - replace those first.

export type Variant = { id: number, volume: number, pitchMin: number, pitchMax: number, length: number, skip: number }

local function v(id: number, volume: number, pitchMin: number, pitchMax: number, length: number, skip: number): Variant
	return { id = id, volume = volume, pitchMin = pitchMin, pitchMax = pitchMax, length = length, skip = skip }
end

local SoundBank: { [string]: { Variant } } = {
	whoosh_light = {
		v(9120742716, 0.3, 0.92, 1.1, 0.538, 0.01), -- Whoosh Thick Quick Multiple Variations 2 (SFX) [ProSoundEffects]
		v(9126013644, 0.5, 0.92, 1.1, 0.460, 0.03), -- Swish Med High End Sharp Swords Fast Punches (SFX) [ProSoundEffects]
		v(9126283272, 0.8, 0.92, 1.1, 0.577, 0.17), -- Wood Swish Ruler Whoosh Fast Movement In Air (SFX) [ProSoundEffects]
	},
	whoosh_heavy = {
		v(9120728815, 0.7, 0.9, 1.05, 0.666, 0.01), -- Whoosh Heavy Punches 1 (SFX) [ProSoundEffects]
		v(9120729007, 0.83, 0.9, 1.05, 0.650, 0.01), -- Whoosh Heavy Punches 3 (SFX) [ProSoundEffects]
		v(9120728883, 0.68, 0.9, 1.05, 0.877, 0.03), -- Whoosh Heavy Punches 2 (SFX) [ProSoundEffects]
	},
	dash_whoosh = {
		v(9118890708, 0.6, 0.95, 1.1, 1.579, 0.39), -- Searing Whoosh Med Fast Rushing Pass By 2 (SFX) [ProSoundEffects]
		v(9114157322, 0.96, 0.95, 1.1, 1.684, 0.03), -- Doppler Whooshes Crackly Airy Bursts 1 (SFX) [ProSoundEffects]
		v(9116414181, 0.45, 0.95, 1.1, 2.229, 0.83), -- Magic Swoosh Fast Zooming Pass Bys 15 (SFX) [ProSoundEffects]
	},
	hit_light = {
		v(9113570289, 0.36, 0.92, 1.08, 0.481, 0.0), -- Boxing Hits 14 (SFX) [ProSoundEffects]
		v(9113568908, 0.6, 0.92, 1.08, 0.543, 0.0), -- Boxing Hits 22 (SFX) [ProSoundEffects]
		v(9113576289, 0.93, 0.92, 1.08, 0.584, 0.0), -- Boxing Hits 18 (SFX) [ProSoundEffects]
	},
	hit_heavy = {
		v(9117969687, 0.85, 0.88, 1.02, 0.618, 0.0), -- Punch Kit Beefy Hit 2 (SFX) [ProSoundEffects]
		v(9117969878, 0.75, 0.88, 1.02, 0.579, 0.01), -- Punch Kit Beefy Hit 4 (SFX) [ProSoundEffects]
		v(9117971636, 1.36, 0.88, 1.02, 1.685, 0.18), -- Punch Some Crack And Thud 2 (SFX) [ProSoundEffects]
	},
	hit_crit_sting = {
		v(9113798197, 0.54, 0.96, 1.06, 0.540, 0.03), -- Chin Socks 1 (SFX) [ProSoundEffects]
		v(9113542363, 0.9, 0.96, 1.06, 0.587, 0.08), -- Bone Cracks 10 (SFX) [ProSoundEffects]
		v(9113612888, 1.44, 0.96, 1.06, 0.439, 0.01), -- Buggy Whip Quick Swish Crack 11 (SFX) [ProSoundEffects]
	},
	bass_boom = {
		v(1837830084, 0.6, 0.9, 1.0, 4.000, 0.0), -- BOOM-Sub Boom 05 [APMOfficial]
		v(9113552058, 1.05, 0.9, 1.0, 3.704, 0.42), -- Boom Thump Rumble Deep Resonant Impact 2 (SFX) [ProSoundEffects]
		v(9125402735, 1.0, 0.9, 1.0, 2.882, 0.0), -- Boom Impact Deep Distant Thumping Hits Boomi (SFX) [ProSoundEffects]
	},
	shockwave = {
		v(9125577699, 0.8, 0.92, 1.05, 1.343, 0.19), -- Giant Air Blast Low Bursts Pound Many Versio (SFX) [ProSoundEffects]
		v(9125577652, 1.16, 0.92, 1.05, 1.430, 0.16), -- Giant Air Blast Low Bursts Pound Many Versio (SFX) [ProSoundEffects]
		v(9119378289, 0.75, 0.92, 1.05, 2.261, 0.24), -- Soft Suck Explosion Med Whoosh 8 (SFX) [ProSoundEffects]
	},
	fire_ignite = {
		v(9117988736, 0.86, 0.94, 1.08, 0.648, 0.1), -- Pyro Fire Ball Burst 7 (SFX) [ProSoundEffects]
		v(9117987817, 0.7, 0.94, 1.08, 0.807, 0.1), -- Pyro Fire Ball Burst 1 (SFX) [ProSoundEffects]
		v(9117987278, 0.52, 0.94, 1.08, 1.163, 0.37), -- Pyro Fire Ball Burst 12 (SFX) [ProSoundEffects]
	},
	fireball_launch = {
		v(9114428740, 1.12, 0.95, 1.08, 3.989, 0.42), -- Fireball Pass By 1 (SFX) [ProSoundEffects]
		v(9125445726, 0.7, 0.95, 1.08, 3.720, 0.41), -- Comet Pass By Intense Fiery Whoosh By Sizzli (SFX) [ProSoundEffects]
		v(9117983605, 0.48, 0.95, 1.08, 1.483, 0.3), -- Pyro Fire Ball Burst 9 (SFX) [ProSoundEffects]
	},
	fire_explosion_small = {
		v(9119236749, 0.85, 0.92, 1.06, 2.246, 0.01), -- Small Explosion 1 (SFX) [ProSoundEffects]
		v(9119236757, 1.25, 0.92, 1.06, 2.657, 0.0), -- Small Explosion 2 (SFX) [ProSoundEffects]
		v(9125616715, 0.51, 0.92, 1.06, 1.212, 0.1), -- Kerosene Explosion Whooshing Poofs Crackling (SFX) [ProSoundEffects]
	},
	fire_explosion_big = {
		v(9117876706, 1.21, 0.9, 1.02, 4.859, 0.12), -- Power Explosions Big Heavy Searing Boom 2 (SFX) [ProSoundEffects]
		v(9117876319, 1.0, 0.9, 1.02, 5.134, 0.28), -- Power Explosions Big Heavy Searing Boom 1 (SFX) [ProSoundEffects]
		v(9117876774, 0.89, 0.9, 1.02, 4.768, 0.61), -- Power Explosions Big Heavy Searing Boom 2 (SFX) [ProSoundEffects]
	},
	fire_whoosh = {
		v(9114446852, 0.65, 0.92, 1.08, 0.832, 0.05), -- Fire Whoosh 15 (SFX) [ProSoundEffects]
		v(9114446183, 1.12, 0.92, 1.08, 0.725, 0.23), -- Fire Whoosh 2 (SFX) [ProSoundEffects]
		v(9114446802, 0.7, 0.92, 1.08, 1.150, 0.12), -- Fire Whoosh 13 (SFX) [ProSoundEffects]
	},
	flame_loop = {
		v(9082326368, 0.92, 0.97, 1.03, 6.000, 0), -- Fire Loop [GIBUSHAT4]
		v(111280053910468, 0.71, 0.97, 1.03, 7.385, 0), -- Fire Burning Loop [romaocindasus29]
	},
	crackle_loop = {
		v(124214522655713, 0.6, 0.97, 1.03, 4.920, 0), -- CampFire_loop [Fox_OfPandora]
	},
	rumble = {
		v(9113222322, 0.51, 0.9, 1.0, 4.992, 0.08), -- Avalanche Rumble 8 (SFX) [ProSoundEffects]
		v(9113223222, 0.8, 0.9, 1.0, 6.091, 0.17), -- Avalanche Rumble 15 (SFX) [ProSoundEffects]
		v(9113221411, 1.28, 0.9, 1.0, 7.851, 0.14), -- Avalanche Rumble 2 (SFX) [ProSoundEffects]
	},
	rock_debris = {
		v(9125884196, 0.58, 0.92, 1.08, 1.492, 0.42), -- Rocks Tumble Falling Down Cliff Grit Scatter (SFX) [ProSoundEffects]
		v(9125884515, 0.6, 0.92, 1.08, 2.164, 0.6), -- Rocks Tumble Falling Down Cliff Grit Scatter (SFX) [ProSoundEffects]
		v(9125869141, 0.82, 0.92, 1.08, 1.506, 0.0), -- Rock Cracks Rock Hitting Rock Impact Debris  (SFX) [ProSoundEffects]
	},
	ground_crack = {
		v(9119050283, 0.71, 0.9, 1.05, 1.376, 0.13), -- Shale Break Low End Crackling Rock 1 (SFX) [ProSoundEffects]
		v(9119050772, 1.22, 0.9, 1.05, 1.168, 0.08), -- Shale Break Low End Crackling Rock 6 (SFX) [ProSoundEffects]
		v(9119050286, 0.8, 0.9, 1.05, 1.196, 0.04), -- Shale Break Low End Crackling Rock 9 (SFX) [ProSoundEffects]
	},
	fuse_hiss = {
		v(9120191206, 0.8, 0.98, 1.04, 5.771, 0), -- Torch Lighter 3 (SFX) [ProSoundEffects]
	},
	charge_up = {
		v(9125980435, 1.12, 0.96, 1.04, 1.355, 0.17), -- Spaceship Pre Blast Electric Charge Up Buzzy (SFX) [ProSoundEffects]
		v(9125973984, 0.52, 0.96, 1.04, 1.429, 0.09), -- Spaceship Blast High Pitch Energy Charge Up  (SFX) [ProSoundEffects]
		v(9125980459, 0.7, 0.96, 1.04, 1.771, 0.13), -- Spaceship Pre Blast Electric Charge Up Buzzy (SFX) [ProSoundEffects]
	},
}

return SoundBank
