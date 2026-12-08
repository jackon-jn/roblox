--!strict
-- Effect looks as data. A domain "kit" is the material (core, bits, haze, beam); the frame gives the shape (init).
-- Sizes are in studs for an effect of scale 1 (about a 5-stud radius). Colour comes from the domain at use time,
-- unless a spec carries its own `tint`. Budget per spec: one texture, short lifetimes. A texture listed in
-- Textures.grid is a flipbook sheet and plays as one.

local T = require(script.Parent.Textures)

export type Spec = {
	key: string, -- pool key, unique
	texture: string,
	size: { number }, -- keypoints over the particle's life
	alpha: { number }?, -- transparency keypoints (default 0, 0.2, 1)
	life: { number }, -- min, max seconds
	speed: { number }, -- min, max studs per second
	spread: number?, -- cone half-angle in degrees (default 180: every direction)
	fan: boolean?, -- spread in one plane only: a flat ring of directions round the emitter (see init's SIDEWAYS)
	accel: Vector3?,
	drag: number?,
	rot: { number }?, -- start rotation min, max
	rotSpeed: { number }?,
	emission: number?, -- LightEmission (default 0.6: glows but keeps its colour; 1 = white-hot; 0 = smoke, rock)
	orient: Enum.ParticleOrientation?,
	rate: number?, -- particles per second when used as a stream (default 20)
	shades: { number }?, -- colour keypoints: mix toward white (+) or black (-); default 0.6, 0, -0.3
	tint: Color3?, -- fixed colour instead of the domain colour
	locked: boolean?, -- LockedToPart: the particle rides its emitter (ground seals under a moving field)
	brightness: number?, -- Brightness (default 1.5); a white-hot core runs 5-15, a hard cel shape with emission 0 runs 5-55
	zOffset: number?, -- draw order nudge: a dark twin sits one step behind its bright layer
	flipbook: boolean?, -- play the texture's flipbook (Textures.grid) once over each particle's life; off = loop
}

-- core: a white inner beam this fraction of the width (the outer beam keeps the domain colour); such a beam
-- also scrolls its texture and fades out at both ends.
export type BeamLook = { texture: string, width: number, jitter: number, core: number? }
export type Kit = { core: Spec, bits: Spec, haze: Spec, beam: BeamLook }

-- Per-technique looks (Signatures/init explains the contract). The types live here because the domain files
-- are required by Signatures/init and cannot require it back.
-- (fx, colour, the domain's kit, size from the technique's rank, the technique) -> true if the generic handler
-- must not run
export type Handler = (fx: any, color: Color3, kit: Kit, big: number, technique: any) -> boolean?
-- An emitter layer on a field's twin. at: where the particles appear. nil = anywhere inside the part,
-- "point" = its centre, "surface" = on the shell of a ball, "rim" = on the edge of a disc.
export type Layer = { spec: Spec, rate: number, scale: number, at: ("point" | "surface" | "rim")? }
export type BoltLook = {
	trailWidth: number?, -- share of the generic trail's width (default 1)
	core: Spec?,
	orb: Spec?,
	head: Spec?,
	ball: boolean?, -- a solid ball of fire the bolt's size flies with it (a charged fireball, a meteor)
	-- where the bolt ends (hit or wall): at the impact point, `direction` = the way the bolt was flying
	impact: ((at: Vector3, direction: Vector3, color: Color3, scale: number) -> ())?,
}
export type Signature = {
	Cast: Handler?,
	CastEnd: Handler?, -- a Hold technique's charge ended (released or interrupted)
	Bolt: Handler?,
	BoltEnd: Handler?,
	Slash: Handler?,
	Blast: Handler?,
	Telegraph: Handler?,
	Ring: Handler?,
	Beam: Handler?,
	Hit: Handler?,
	bolt: BoltLook?,
	-- fresh: the field was just born (play an intro); false when it is dressed again later (streamed in again,
	-- camera folder replaced), so only its layers come back
	entity: ((twin: Part, part: BasePart, color: Color3, kind: string, fresh: boolean) -> { Layer }?)?,
}

type Props = { [string]: any }

local PARALLEL = Enum.ParticleOrientation.VelocityParallel
local FLAT = Enum.ParticleOrientation.VelocityPerpendicular
local UP = Vector3.yAxis

local function spec(key: string, base: Props, override: Props?): Spec
	local made: any = table.clone(base)
	if override then
		for name, value in override do
			made[name] = value
		end
	end
	made.key = key
	return made
end

-- Materials: the starting look of a kind of particle. A kit overrides what makes its domain different.
local M: { [string]: Props } = {
	flames = {
		texture = T.flame,
		size = { 2.2, 1.6, 0.3 },
		rot = { -20, 20 },
		life = { 0.3, 0.55 },
		speed = { 5, 11 },
		spread = 40,
		accel = UP * 14,
		shades = { 0.45, 0, -0.5 },
	},
	wisps = {
		texture = T.wisp,
		size = { 0.8, 1.8, 2.4 },
		life = { 0.4, 0.7 },
		speed = { 3, 8 },
		accel = UP * 6,
		drag = 2,
		rot = { 0, 360 },
		rotSpeed = { -90, 90 },
		alpha = { 0.2, 0.4, 1 },
	},
	embers = {
		texture = T.dot,
		size = { 0.35, 0.25, 0 },
		life = { 0.5, 0.9 },
		speed = { 9, 20 },
		accel = UP * 7,
		drag = 3,
		shades = { 0.5, 0.1, -0.2 },
	},
	drops = {
		texture = T.dot,
		size = { 0.5, 0.4, 0.15 },
		life = { 0.45, 0.75 },
		speed = { 10, 18 },
		spread = 60,
		accel = UP * -45,
		alpha = { 0, 0, 0.6 },
	},
	chips = {
		texture = T.debris,
		size = { 1.2, 1.1, 0.7 },
		life = { 0.5, 0.8 },
		speed = { 10, 18 },
		spread = 50,
		accel = UP * -50,
		rot = { 0, 360 },
		rotSpeed = { -200, 200 },
		emission = 0,
		shades = { 0.1, 0, -0.2 },
		alpha = { 0, 0, 1 },
	},
	shards = {
		texture = T.streak,
		size = { 1.6, 1.3, 0.5 },
		life = { 0.25, 0.45 },
		speed = { 18, 30 },
		drag = 5,
		orient = PARALLEL,
	},
	glints = {
		texture = T.glint,
		size = { 0, 1.1, 0 },
		life = { 0.3, 0.6 },
		speed = { 2, 7 },
		drag = 2,
		rot = { 0, 90 },
		rotSpeed = { -120, 120 },
		alpha = { 0, 0, 0.5 },
		emission = 1,
		shades = { 0.7, 0.3, 0 },
	},
	flares = {
		texture = T.flare,
		size = { 1, 3.2, 2 },
		life = { 0.14, 0.24 },
		speed = { 0, 1 },
		rot = { 0, 360 },
		emission = 1,
		shades = { 0.6, 0.15, 0 },
	},
	puffs = {
		texture = T.smoke,
		size = { 1.2, 2.6, 3.4 },
		life = { 0.6, 1.1 },
		speed = { 1, 4 },
		drag = 2,
		rot = { 0, 360 },
		rotSpeed = { -40, 40 },
		emission = 0.3,
		alpha = { 0.5, 0.65, 1 },
		shades = { 0.2, 0, -0.3 },
	},
	smokeRings = {
		texture = T.smokeRing,
		size = { 0.8, 2.4, 3.2 },
		life = { 0.45, 0.8 },
		speed = { 2, 6 },
		drag = 2,
		rot = { 0, 360 },
		rotSpeed = { -60, 60 },
		emission = 0,
		alpha = { 0.2, 0.5, 1 },
		shades = { 0, -0.4, -0.7 },
	},
	swirls = {
		texture = T.swirl,
		size = { 0.8, 2.4, 3 },
		life = { 0.3, 0.5 },
		speed = { 1, 5 },
		rot = { 0, 360 },
		rotSpeed = { 360, 720 },
		alpha = { 0.1, 0.4, 1 },
	},
	rings = {
		texture = T.ring,
		size = { 0.3, 2.2, 3 },
		life = { 0.22, 0.34 },
		speed = { 0, 3 },
		alpha = { 0, 0.3, 1 },
	},
	pulses = {
		texture = T.pulse,
		size = { 0.6, 2.6, 3.4 },
		life = { 0.3, 0.5 },
		speed = { 0, 2 },
		rot = { 0, 360 },
		alpha = { 0.1, 0.4, 1 },
	},
	arcs = {
		texture = T.arcs,
		size = { 2.2, 3, 2.6 },
		life = { 0.07, 0.15 },
		speed = { 0, 3 },
		rot = { 0, 360 },
		emission = 1,
		shades = { 0.8, 0.4, 0.1 },
		alpha = { 0, 0, 0.6 },
	},
	sigils = {
		texture = T.sigil,
		size = { 1, 2.6, 2.8 },
		life = { 0.45, 0.6 },
		speed = { 0, 1 },
		rot = { 0, 360 },
		rotSpeed = { -60, 60 },
		alpha = { 0, 0.1, 1 },
	},
	claws = {
		texture = T.claws,
		size = { 2, 3.4, 3.6 },
		life = { 0.18, 0.28 },
		speed = { 0, 2 },
		rot = { -40, 40 },
		shades = { 0.9, 0.3, 0 },
	},
	motes = {
		texture = T.sparkles,
		size = { 0.5, 0.7, 0 },
		life = { 0.5, 0.9 },
		speed = { 2, 8 },
		drag = 2,
		rotSpeed = { -90, 90 },
		emission = 1,
	},
}

-- A streak beam is a soft strip of light in two layers (see Pool.beam): the streak image is a hairline, bright
-- only in its middle, so a beam textured with it all but vanishes when it is seen from behind the caster.
local RAY = T.ray
local RAY_WIDTH = 0.8 -- of the nominal width: the strip is soft, so it reads thinner than it is
local RAY_CORE = 0.4

local function beam(texture: string, width: number, jitter: number?): BeamLook
	if texture == T.streak then
		return { texture = RAY, width = width * RAY_WIDTH, jitter = jitter or 0, core = RAY_CORE }
	end
	return { texture = texture, width = width, jitter = jitter or 0 }
end

local byDomain: { [string]: Kit } = {}

-- core = the main burst, bits = small fast pieces, haze = the soft slow layer (fields, clouds, auras).
local function kit(
	id: string,
	core: Props,
	coreSet: Props?,
	bits: Props,
	bitsSet: Props?,
	haze: Props,
	hazeSet: Props?,
	look: BeamLook
)
	byDomain[id] = {
		core = spec(id .. ".core", core, coreSet),
		bits = spec(id .. ".bits", bits, bitsSet),
		haze = spec(id .. ".haze", haze, hazeSet),
		beam = look,
	}
end

local DARK = { 0, -0.4, -0.8 }
local SMOKE_GREY = Color3.fromRGB(70, 60, 55)

-- Elemental
kit(
	"Fire",
	M.flames,
	nil,
	M.embers,
	nil,
	M.puffs,
	{ tint = SMOKE_GREY, emission = 0, accel = UP * 5 },
	beam(T.wisp, 2.4)
)
kit(
	"Water",
	M.drops,
	nil,
	M.rings,
	{ size = { 0.2, 1.2, 1.6 }, shades = { 0.8, 0.4, 0 } },
	M.puffs,
	{ shades = { 0.7, 0.4, 0.1 }, emission = 0.6 },
	beam(T.streak, 2.2)
)
kit(
	"Frost",
	M.shards,
	{ shades = { 0.6, 0.15, 0 } },
	M.glints,
	nil,
	M.puffs,
	{ shades = { 0.9, 0.6, 0.3 }, emission = 0.7, accel = UP * -1 },
	beam(T.streak, 2)
)
kit(
	"Lightning",
	M.arcs,
	nil,
	M.shards,
	{ size = { 1.1, 0.8, 0.2 }, speed = { 25, 45 }, life = { 0.12, 0.26 }, shades = { 0.8, 0.4, 0.1 }, emission = 1 },
	M.flares,
	{ size = { 0.6, 1.8, 1 } },
	beam(T.bolt, 3.4, 2.5)
)
kit(
	"Earth",
	M.chips,
	nil,
	M.drops,
	{ texture = T.debris, size = { 0.5, 0.45, 0.3 }, emission = 0, rot = { 0, 360 } },
	M.puffs,
	{ tint = Color3.fromRGB(170, 145, 110), emission = 0 },
	beam(T.streak, 2.6)
)
kit(
	"Wind",
	M.swirls,
	nil,
	M.shards,
	{ size = { 2.2, 1.6, 0.4 }, shades = { 0.9, 0.5, 0.2 }, alpha = { 0.3, 0.5, 1 } },
	M.puffs,
	{ shades = { 0.9, 0.7, 0.5 }, alpha = { 0.75, 0.85, 1 }, speed = { 4, 9 } },
	beam(T.streak, 3)
)
kit(
	"Nature",
	M.shards,
	{ speed = { 12, 20 }, spread = 50, accel = UP * -30, drag = 1, shades = { 0.3, 0, -0.3 } },
	M.motes,
	{ accel = UP * 3, shades = { 0.8, 0.4, 0 } },
	M.puffs,
	{ shades = { 0.3, 0, -0.3 } },
	beam(T.streak, 2.2, 1.2)
)
kit("Metal", M.glints, { size = { 0, 2, 0 }, life = { 0.2, 0.35 }, speed = { 0, 4 } }, M.shards, {
	size = { 0.9, 0.7, 0.2 },
	speed = { 20, 34 },
	accel = UP * -40,
	drag = 1,
	tint = Color3.fromRGB(255, 190, 110),
}, M.flares, { size = { 0.6, 1.6, 1 } }, beam(T.streak, 1.8))

-- Mystic
kit("Light", M.flares, nil, M.glints, { accel = UP * 8 }, M.pulses, { shades = { 1, 0.6, 0.3 } }, beam(T.streak, 3.2))
kit(
	"Shadow",
	M.smokeRings,
	nil,
	M.wisps,
	{ emission = 0, shades = DARK },
	M.puffs,
	{ emission = 0, shades = DARK, alpha = { 0.3, 0.5, 1 } },
	beam(T.wisp, 2.6)
)
kit(
	"Blood",
	M.drops,
	{ emission = 0.15, shades = { 0.1, 0, -0.4 }, size = { 0.6, 0.5, 0.2 } },
	M.flares,
	{ texture = T.burst, emission = 0.2, shades = { 0.2, 0, -0.4 }, size = { 0.8, 2.2, 2.4 } },
	M.puffs,
	{ emission = 0.1, shades = { 0, -0.2, -0.5 } },
	beam(T.streak, 2)
)
kit(
	"Poison",
	M.rings,
	{ size = { 0.2, 0.9, 1.1 }, life = { 0.5, 0.9 }, speed = { 2, 6 }, accel = UP * 5, alpha = { 0, 0, 1 } },
	M.drops,
	{ size = { 0.35, 0.3, 0.1 }, emission = 0.5 },
	M.puffs,
	{ shades = { 0.2, 0, -0.4 }, emission = 0.2, alpha = { 0.4, 0.55, 1 } },
	beam(T.wisp, 2)
)
kit(
	"Spirit",
	M.wisps,
	{ shades = { 0.9, 0.3, 0 } },
	M.embers,
	{ size = { 0.5, 0.4, 0 }, speed = { 2, 6 }, accel = UP * 9 },
	M.pulses,
	nil,
	beam(T.wisp, 2.4)
)
kit(
	"Undead",
	M.wisps,
	{ emission = 0.35, accel = UP * -3, shades = { 0.4, 0, -0.5 } },
	M.chips,
	{ size = { 0.6, 0.5, 0.3 }, emission = 0.2, shades = { 0.6, 0.3, 0 } },
	M.smokeRings,
	{ shades = { 0.2, -0.2, -0.6 } },
	beam(T.wisp, 2.2)
)
kit(
	"Beast",
	M.claws,
	nil,
	M.shards,
	{ size = { 1.2, 0.9, 0.3 }, shades = { 0.6, 0.1, -0.2 } },
	M.puffs,
	{ tint = Color3.fromRGB(175, 150, 120), emission = 0 },
	beam(T.claws, 3)
)

-- Arcane
kit(
	"Force",
	M.rings,
	{ size = { 0.4, 3, 4.2 }, life = { 0.16, 0.24 } },
	M.shards,
	{ size = { 2.4, 1.6, 0.4 }, speed = { 28, 44 }, life = { 0.14, 0.24 } },
	M.flares,
	{ texture = T.burst },
	beam(T.streak, 3.4)
)
kit(
	"Gravity",
	M.swirls,
	{ size = { 3.4, 1.6, 0 }, rotSpeed = { -720, -420 }, alpha = { 0.6, 0.1, 0 }, shades = { 0.3, 0, -0.5 } },
	M.embers,
	{ accel = UP * -30, speed = { 4, 10 }, shades = { 0.5, 0, -0.4 } },
	M.pulses,
	{ size = { 3, 1.6, 0.4 }, shades = { 0.2, -0.2, -0.6 } },
	beam(T.streak, 2.6)
)
kit(
	"Space",
	M.sigils,
	{ texture = T.reticle, size = { 0, 2.8, 0 }, rotSpeed = { 180, 300 }, life = { 0.3, 0.45 } },
	M.glints,
	{ shades = { 1, 0.7, 0.3 } },
	M.swirls,
	{ shades = { 0.2, -0.2, -0.6 }, rotSpeed = { 120, 240 }, life = { 0.5, 0.8 } },
	beam(T.streak, 2.2)
)
kit(
	"Time",
	M.sigils,
	{ texture = T.reticle, rotSpeed = { -200, -120 }, size = { 2.8, 2.2, 1.2 } },
	M.rings,
	{ size = { 2.2, 1, 0.2 }, life = { 0.35, 0.5 }, alpha = { 0.6, 0.2, 0 } },
	M.motes,
	{ accel = UP * -4 },
	beam(T.streak, 2)
)
kit(
	"Mind",
	M.pulses,
	{ shades = { 0.8, 0.2, 0 } },
	M.glints,
	nil,
	M.swirls,
	{ rotSpeed = { 60, 140 }, life = { 0.6, 0.9 }, alpha = { 0.5, 0.7, 1 } },
	beam(T.streak, 2.2, 1)
)
kit(
	"Sound",
	M.rings,
	{ size = { 0.4, 2.6, 3.8 }, life = { 0.25, 0.45 }, speed = { 0, 1 } },
	M.shards,
	{ size = { 0.9, 0.9, 0.6 }, orient = FLAT, speed = { 14, 22 } },
	M.pulses,
	nil,
	beam(T.ring, 2.4)
)
kit(
	"Illusion",
	M.flares,
	{ size = { 0.6, 2.4, 0.4 }, life = { 0.2, 0.4 } },
	M.motes,
	nil,
	M.puffs,
	{ shades = { 0.8, 0.4, 0 }, emission = 0.8, alpha = { 0.6, 0.75, 1 } },
	beam(T.streak, 2.4, 1)
)
kit(
	"Rune",
	M.sigils,
	nil,
	M.shards,
	{ size = { 1.2, 1, 0.3 }, spread = 15, speed = { 8, 16 }, drag = 2 },
	M.rings,
	{ size = { 0.6, 1.8, 2.2 }, life = { 0.5, 0.8 }, alpha = { 0.3, 0.5, 1 } },
	beam(T.streak, 2)
)
kit(
	"Construct",
	M.sigils,
	{ texture = T.reticle, rotSpeed = { 30, 60 } },
	M.chips,
	{ size = { 0.6, 0.5, 0.3 }, emission = 0.3, shades = { 0.5, 0.2, 0 } },
	M.glints,
	{ life = { 0.5, 0.9 }, speed = { 1, 3 } },
	beam(T.streak, 2)
)
-- Basic attacks, enemies and anything without a domain.
kit(
	"Basic",
	M.flares,
	{ texture = T.burst, size = { 0.6, 2, 1.4 } },
	M.shards,
	{ size = { 1, 0.7, 0.2 } },
	M.puffs,
	nil,
	beam(T.streak, 1.8)
)

local GOLD = Color3.fromRGB(255, 205, 70)

-- Shared pieces, coloured at use time.
local shared = {
	-- flat on the ground, grows to a diameter of 2 x scale
	ring = spec("ring", {
		texture = T.ring,
		size = { 0.3, 1.7, 2 },
		life = { 0.35, 0.35 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0, 0.3, 1 },
		shades = { 0.7, 0.2, 0 },
	}),
	-- telegraph: a steady rim at the real radius and a disc that fills it (life is set per use)
	rim = spec("rim", {
		texture = T.ring,
		size = { 2, 2 },
		life = { 1, 1 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0.5, 0.1, 0 },
	}),
	fill = spec("fill", {
		texture = T.dot,
		size = { 0.2, 2.6 },
		life = { 1, 1 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0.75, 0.45 },
	}),
	-- soft glows fed as streams of very short-lived particles, so they stay on a moving emitter without
	-- LockedToPart (which does not draw for an emitter in an Attachment far from its part)
	orb = spec("orb", {
		texture = T.dot,
		size = { 1, 0.6 },
		life = { 0.06, 0.08 },
		speed = { 0, 0 },
		rate = 40,
		alpha = { 0.3, 0.75 },
		shades = { 0.15, 0 },
	}),
	-- the white-hot point at the front of a bolt: under a third of the orb round it
	head = spec("head", {
		texture = T.dot,
		size = { 1, 0.7 },
		life = { 0.05, 0.07 },
		speed = { 0, 0 },
		rate = 40,
		emission = 1,
		alpha = { 0, 0.5 },
		tint = Color3.new(1, 1, 1),
		shades = { 0 },
	}),
	-- the glow on a caster's hands: about 2.2 studs across at scale 1, and clearly the domain's colour
	charge = spec("charge", {
		texture = T.dot,
		size = { 1.4, 2.2, 1.4 },
		life = { 0.2, 0.28 },
		speed = { 0, 0 },
		rate = 16,
		emission = 0.5,
		alpha = { 0.45, 0.2, 1 },
		shades = { 0.15, 0, -0.1 },
	}),
	-- hit impact: white-hot spikes
	impact = spec("impact", {
		texture = T.burst,
		size = { 0.8, 2.6, 2 },
		life = { 0.1, 0.16 },
		speed = { 0, 1 },
		rot = { 0, 360 },
		emission = 1,
		shades = { 1, 0.7, 0.3 },
	}),
	dome = spec("dome", {
		texture = T.pulse,
		size = { 1.2, 2.4, 2.6 },
		life = { 0.5, 0.5 },
		speed = { 0, 0 },
		alpha = { 0.5, 0.65, 1 },
	}),
	vortex = spec("vortex", {
		texture = T.swirl,
		size = { 2, 2 },
		life = { 1.4, 1.4 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rotSpeed = { 200, 200 },
		rate = 1.5,
		alpha = { 1, 0.2, 1 },
	}),
	-- Seismic Crown: the flat front of the ground wave (life = the wave's travel time) and its rolling dust wall
	wave = spec("wave", {
		texture = T.ring,
		size = { 0.05, 2 },
		life = { 1, 1 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0.5, 0.55, 0.9 },
		shades = { 0.5, 0.2 },
	}),
	-- sized per stud/second of the wave: its scale is the wave's speed and its life the wave's travel time
	wall = spec("wall", {
		texture = T.smoke,
		size = { 0.13, 0.22, 0.27 },
		life = { 1, 1 },
		speed = { 0.95, 1.02 },
		fan = true,
		rot = { 0, 360 },
		rotSpeed = { -90, 90 },
		emission = 0.3,
		alpha = { 0.15, 0.1, 0.25, 1 },
		shades = { 0.5, 0.15, -0.1 },
	}),
	-- implode telegraph: a swirl that closes in on the centre (life is set per use)
	inward = spec("inward", {
		texture = T.swirl,
		size = { 2.3, 0.2 },
		life = { 1, 1 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rotSpeed = { -420, -420 },
		alpha = { 0.6, 0.15, 0 },
	}),
	-- a short steady ground ring, re-emitted under something that moves (charge on a caster)
	beat = spec("beat", {
		texture = T.ring,
		size = { 1.9, 2 },
		life = { 0.3, 0.3 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0.6, 0.65, 1 },
		shades = { 0.4, 0 },
	}),
	-- a turning reticle on the ground under a marked target
	mark = spec("mark", {
		texture = T.reticle,
		size = { 2.6, 2 },
		life = { 0.32, 0.32 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rotSpeed = { 160, 160 },
		alpha = { 0.1, 0.2, 1 },
		shades = { 0.7, 0.2 },
	}),
	-- pale wisps: phase bolts, homing orbs, afterimages, phasing characters
	ghost = spec("ghost", M.wisps, { shades = { 1, 0.7, 0.4 }, alpha = { 0.45, 0.65, 1 }, rate = 14 }),
	-- block stance: a shield glow held in front of the caster
	-- (a flat disc that faces the way its emitter points: CharacterFx points it forward)
	shield = spec("shield", {
		texture = T.pulse,
		size = { 3.6, 3.9 },
		life = { 0.14, 0.17 },
		speed = { 0.05, 0.05 },
		spread = 0,
		orient = FLAT,
		rate = 14,
		alpha = { 0.45, 0.75 },
		shades = { 0.5, 0.1 },
	}),
	-- orbit stones: a glow that leaves a short tail of dots
	glow = spec("glow", {
		texture = T.dot,
		size = { 1.6, 0.2 },
		life = { 0.22, 0.28 },
		speed = { 0, 0 },
		alpha = { 0.3, 1 },
		shades = { 0.7, 0.1 },
	}),
	-- lights that run down a beam (Pool.shoot gives them their speed), so it also reads from behind the caster,
	-- where a camera-facing beam is seen end-on and almost disappears
	tracer = spec("tracer", {
		texture = T.dot,
		size = { 1.6, 0.4 },
		life = { 0.22, 0.3 },
		speed = { 0, 0 },
		spread = 0,
		alpha = { 0.15, 1 },
		emission = 1,
		shades = { 0.8, 0.2 },
	}),
	-- storm funnel: flat swirls that rise and widen (sizes for a 5-stud storm)
	funnel = spec("funnel", {
		texture = T.swirl,
		size = { 2, 5.5, 9 },
		life = { 1, 1.1 },
		speed = { 7, 9 },
		spread = 4,
		orient = FLAT,
		rotSpeed = { 320, 440 },
		emission = 0.5,
		alpha = { 0.1, 0, 0.25, 1 },
		shades = { 0.5, 0.1, -0.3 },
	}),
	-- the wall of a storm funnel: streaks that shoot up from its rim
	updraft = spec("updraft", {
		texture = T.streak,
		size = { 2.5, 4, 2 },
		life = { 0.45, 0.7 },
		speed = { 12, 18 },
		spread = 8,
		orient = PARALLEL,
		alpha = { 0.3, 0.1, 1 },
		shades = { 0.6, 0.2, -0.2 },
	}),
	-- a rune circle lying on the ground under a field; it rides the field (diameter 2 x scale)
	seal = spec("seal", {
		texture = T.seal,
		size = { 2.1, 2.1 },
		life = { 1.6, 1.6 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rotSpeed = { 25, 25 },
		rate = 1.25,
		locked = true,
		alpha = { 1, 0.25, 0.25, 1 },
		shades = { 0.4, 0.4 },
	}),
	-- the body of a field on the ground: a soft disc of its colour (diameter 2 x scale)
	pool = spec("pool", {
		texture = T.disc,
		size = { 2.1, 2.1 },
		life = { 1.6, 1.6 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rot = { 0, 360 },
		rotSpeed = { -12, 12 },
		rate = 1.25,
		locked = true,
		emission = 0.35,
		alpha = { 1, 0.4, 0.4, 1 },
		shades = { 0.1, 0.1 },
	}),
	-- a wall of fire's glowing body: big soft blobs of flame behind the tongues
	blaze = spec("blaze", {
		texture = T.fire,
		size = { 2.5, 4, 3 },
		life = { 0.5, 0.8 },
		speed = { 1, 3 },
		spread = 20,
		accel = UP * 5,
		rot = { 0, 360 },
		rotSpeed = { -60, 60 },
		emission = 0.7,
		alpha = { 1, 0.45, 1 },
		shades = { 0.3, 0, -0.4 },
	}),
	-- the soft glow on the ground under a character with an affinity aura (re-emitted, so it keeps up)
	footGlow = spec("footGlow", {
		texture = T.disc,
		size = { 5, 5.4 },
		life = { 0.8, 0.8 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		rot = { 0, 360 },
		emission = 0.5,
		alpha = { 1, 0.7, 0.7, 1 },
		shades = { 0, 0 },
	}),
	-- a column of dust thrown up by a charged strike
	column = spec("column", M.puffs, {
		size = { 1.5, 3.2, 4.2 },
		life = { 0.7, 1.1 },
		speed = { 9, 20 },
		spread = 12,
		drag = 2.5,
		emission = 0,
		tint = Color3.fromRGB(165, 145, 115),
		alpha = { 0.35, 0.5, 1 },
	}),
	-- speed lines behind a dodge
	lines = spec("lines", M.shards, {
		size = { 2.6, 2, 0.6 },
		life = { 0.15, 0.25 },
		speed = { 14, 26 },
		spread = 14,
		drag = 3,
		alpha = { 0.4, 0.6, 1 },
		tint = Color3.new(1, 1, 1),
	}),
	-- glints lying flat on a slick surface (ice lane, mud)
	sheen = spec("sheen", {
		texture = T.glint,
		size = { 0, 1.5, 0 },
		life = { 0.5, 0.9 },
		speed = { 0.01, 0.01 },
		spread = 0,
		orient = FLAT,
		alpha = { 0, 0, 0.4 },
		shades = { 1, 0.7 },
	}),
	-- grapple anchor: pulses that close in on the point
	magnet = spec("magnet", {
		texture = T.pulse,
		size = { 3.4, 0.4 },
		life = { 0.5, 0.5 },
		speed = { 0, 0 },
		rot = { 0, 360 },
		alpha = { 0.85, 0.2, 0 },
	}),
}

-- Reaction families: one signature emitter each, drawn with a gold ring and flare (see ReactionFx).
export type Family = { spec: Spec, count: number, color: Color3 }

local function family(name: string, base: Props, override: Props?, count: number, color: Color3?): Family
	return { spec = spec("reaction." .. name, base, override), count = count, color = color or GOLD }
end

local reaction: { [string]: Family } = {
	explosion = family("explosion", M.flares, {
		texture = T.muzzle,
		size = { 1.5, 4.5, 5 },
		life = { 0.25, 0.4 },
		speed = { 4, 10 },
		rot = { 0, 360 },
	}, 10, Color3.fromRGB(255, 170, 60)),
	freeze = family("freeze", M.shards, {
		size = { 3, 2.6, 1.6 },
		speed = { 14, 22 },
		drag = 8,
		life = { 0.5, 0.8 },
		alpha = { 0, 0, 1 },
	}, 16, Color3.fromRGB(190, 240, 255)),
	-- Shatter: heavy ice shards that burst out and fall
	shatter = family("shatter", M.shards, {
		size = { 2.6, 2.2, 1.2 },
		speed = { 16, 32 },
		drag = 2,
		accel = UP * -45,
		life = { 0.5, 0.9 },
		emission = 0.8,
		alpha = { 0, 0, 1 },
	}, 14, Color3.fromRGB(175, 232, 255)),
	chain = family("chain", M.arcs, { size = { 3.5, 5, 4 }, life = { 0.1, 0.22 } }, 6, Color3.fromRGB(255, 240, 150)),
	cloud = family("cloud", M.puffs, {
		size = { 2.5, 6, 8 },
		speed = { 3, 9 },
		life = { 0.8, 1.3 },
		emission = 0.6,
		alpha = { 0.35, 0.55, 1 },
	}, 12, Color3.fromRGB(240, 240, 245)),
	pull = family("pull", M.swirls, {
		size = { 12, 5, 0 },
		rotSpeed = { -900, -500 },
		life = { 0.4, 0.6 },
		alpha = { 0.7, 0.1, 0 },
	}, 4, Color3.fromRGB(170, 120, 255)),
	heal = family("heal", M.glints, {
		size = { 0, 1.8, 0 },
		speed = { 3, 8 },
		accel = UP * 10,
		life = { 0.6, 1 },
	}, 16, Color3.fromRGB(150, 255, 150)),
	shield = family("shield", shared.dome :: any, {
		size = { 3, 7, 7.5 },
		life = { 0.7, 0.7 },
	}, 1, Color3.fromRGB(190, 230, 255)),
	cleanse = family("cleanse", M.pulses, {
		size = { 1, 7, 10 },
		life = { 0.4, 0.6 },
	}, 3, Color3.fromRGB(255, 250, 210)),
	delayed = family("delayed", M.sigils, {
		texture = T.reticle,
		size = { 9, 5, 1 },
		life = { 0.5, 0.5 }, -- closes in over the 0.5 s before the second hit
		rotSpeed = { 240, 240 },
		alpha = { 0.6, 0.2, 0 },
	}, 1),
	stagger = family("stagger", M.flares, {
		texture = T.burst,
		size = { 2, 7, 6 },
		life = { 0.18, 0.3 },
	}, 3, Color3.fromRGB(255, 245, 200)),
	spread = family("spread", M.wisps, {
		size = { 1.2, 2.4, 1 },
		speed = { 18, 28 },
		drag = 3,
		spread = 180,
		accel = UP * 4,
		life = { 0.5, 0.8 },
	}, 12, Color3.fromRGB(255, 150, 60)),
	construct = family("construct", M.sigils, {
		size = { 2, 8, 8.5 },
		life = { 0.7, 0.7 },
		orient = FLAT,
		speed = { 0.01, 0.01 },
		spread = 0,
	}, 1),
}

-- Affinity idle auras: one cheap emitter per family in its own colour. `low`/`high` = where around the body it
-- appears (studs from the root). CharacterFx feeds them: 4 to 6 particles alive per character on touch, 12 to 16
-- on PC, plus one soft glow on the ground in the family colour (the spec's tint).
export type Aura = { spec: Spec, low: number, high: number }

local function aura(name: string, base: Props, override: Props, low: number, high: number): Aura
	local made = spec("aura." .. name, base, override)
	made.shades = override.shades or { 0.25, 0, -0.15 } -- keep the family colour: the materials start near white
	return { spec = made, low = low, high = high }
end

local auras: { [string]: Aura } = {
	-- soft golden motes that rise
	Celestial = aura("Celestial", M.glints, {
		tint = Color3.fromRGB(255, 225, 140),
		size = { 0, 0.85, 0 },
		life = { 1.3, 1.7 },
		speed = { 0.4, 1 },
		spread = 30,
		accel = UP * 0.6,
		drag = 0,
	}, -1, 2.5),
	-- embers lifting off the shoulders
	Infernal = aura("Infernal", M.embers, {
		tint = Color3.fromRGB(255, 110, 40),
		size = { 0.65, 0.5, 0 },
		life = { 1.1, 1.5 },
		speed = { 1, 2.2 },
		spread = 35,
		accel = UP * 2,
		drag = 0.5,
	}, -2, 1.5),
	-- moon dust that sinks slowly
	Sylvan = aura("Sylvan", M.motes, {
		tint = Color3.fromRGB(190, 225, 255),
		size = { 0, 0.8, 0 },
		life = { 1.5, 1.9 },
		speed = { 0.2, 0.7 },
		accel = UP * -0.5,
		drag = 0,
	}, 0, 3),
	-- pollen drifting sideways
	Verdant = aura("Verdant", M.embers, {
		tint = Color3.fromRGB(200, 235, 110),
		size = { 0, 0.6, 0.5, 0 },
		life = { 1.5, 1.9 },
		speed = { 0.5, 1.2 },
		accel = Vector3.new(0.5, 0.3, 0),
		drag = 0.5,
		emission = 0.7,
	}, -2, 2),
	-- dark red mist at the feet
	Crimson = aura("Crimson", M.puffs, {
		tint = Color3.fromRGB(120, 10, 25),
		size = { 1, 2.2, 2.6 },
		life = { 1.4, 1.8 },
		speed = { 0.2, 0.8 },
		spread = 90,
		emission = 0.1,
		alpha = { 1, 0.6, 0.7, 1 },
		shades = { 0, 0, -0.3 },
	}, -2.9, -2.4),
	-- ember scales: small flame tongues flicking up
	Draconic = aura("Draconic", M.flames, {
		tint = Color3.fromRGB(255, 150, 50),
		size = { 0.9, 0.7, 0 },
		life = { 0.9, 1.2 },
		speed = { 0.8, 1.8 },
		spread = 25,
		accel = UP * 1.5,
	}, -2.5, 1),
	-- cold wisps curling upward
	Spectral = aura("Spectral", M.wisps, {
		tint = Color3.fromRGB(170, 230, 235),
		size = { 0.4, 1, 1.3 },
		life = { 1.3, 1.7 },
		speed = { 0.4, 1 },
		spread = 30,
		accel = UP * 0.8,
		drag = 0.5,
		alpha = { 1, 0.55, 0.7, 1 },
	}, -2.5, 1),
	-- star sparkles that blink in place
	Cosmic = aura("Cosmic", M.glints, {
		tint = Color3.fromRGB(175, 150, 255),
		size = { 0, 0.9, 0, 0.6, 0 },
		life = { 1.2, 1.6 },
		speed = { 0, 0.3 },
		drag = 0,
		rotSpeed = { -40, 40 },
	}, -2, 3),
}

return {
	byDomain = byDomain,
	auras = auras,
	shared = shared,
	reaction = reaction,
	GOLD = GOLD,
	SLASH = T.slash,
	RAY = RAY, -- the beam texture of aim lines, rails, corridors, channelled rays and bolt trails
	RAY_CORE = RAY_CORE,
}
