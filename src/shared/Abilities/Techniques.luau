--!strict
-- The 144 techniques (Ability System GDD sections 12.01-12.24, redesigned for PvP in docs/ABILITY-REDESIGN.md):
-- 6 per domain, in GDD order. Code-free data: a technique takes its frame and timings from its mechanic (Mechanics),
-- its frame's values (Frames) and its domain's status (Domains); `options` holds only keys listed in TechniqueOptions.

local Mechanics = require(script.Parent.Mechanics)

export type Technique = {
	id: string,
	name: string,
	domain: string,
	rank: number,
	mechanic: string,
	frame: string,
	move: boolean, -- a movement technique (at most Mechanics.MAX_MOVE per loadout)
	text: string,
	synergy: string,
	options: { [string]: any },
}

local LIST: { Technique } = {}

-- id is "<Domain>.<Name in PascalCase, letters only>"; the domain is read from the id, the frame from the mechanic.
local function t(
	id: string,
	name: string,
	rank: number,
	mechanic: string,
	text: string,
	synergy: string,
	options: { [string]: any }?
)
	local entry = Mechanics.byId[mechanic]
	assert(entry, `{id}: unknown mechanic {mechanic}`)
	table.insert(LIST, {
		id = id,
		name = name,
		domain = string.match(id, "^(%a+)%.") :: string,
		rank = rank,
		mechanic = mechanic,
		frame = entry.frame,
		move = entry.move == true,
		text = text,
		synergy = synergy,
		options = options or {},
	})
end

-- 12.01 Fire
t(
	"Fire.EmberBolt",
	"Ember Bolt",
	1,
	"ChargeBolt",
	"Tap to leash a fireball that circles your palm as you move (full at 1.2 s). Click: spin and hurl it as a comet, a full one explodes. Right click: hop and spike it into a burning crater.",
	"Fire + Wet = Steam Veil (R01)."
)
t(
	"Fire.FlameSweep",
	"Flame Sweep",
	1,
	"Spin",
	"Your heel draws a ring around you that blooms into twelve flame petals; each enemy is hit as the petal on its side lights, thrown away and left in embers.",
	"Fire + Oilcoat = Flashover (R04)."
)
t(
	"Fire.CinderRain",
	"Cinder Rain",
	2,
	"Barrage",
	"Punch a flare into the sky: it sets the sky on fire and rains meteors for 5 s on a circle that follows your cursor, ending in one giant meteor.",
	"Wind spreads the zone (R05)."
)
t(
	"Fire.BlazingStep",
	"Blazing Step",
	2,
	"Fuse",
	"Burst into a 4.5 s fire sprint that lays a fuse where you run. Recast: skid, strike your heel like a match, and the fuse blows up in a chain back to where you started.",
	"Nature vines ignite along the fuse (R06)."
)
t(
	"Fire.InfernoPillar",
	"Inferno Pillar",
	3,
	"Pillar",
	"Fissures race to the target, then a braided pillar of fire blasts it high under a second sun; M1 to chase, grab and throw it down like a comet.",
	"Gravity gathers targets inside it.",
	{ stagger = 30 }
)
t(
	"Fire.EmberMantle",
	"Ember Mantle",
	3,
	"Aura",
	"Draw the heat into your chest, then ignite: for 4 s your body turns to charcoal with white-hot edges, burns nearby enemies and melee attackers, and your strikes leave black slashes. Ends in a blast that pushes enemies away.",
	"A Water ally can use the resulting Steam Veil for cover (R01).",
	{ reflect = true }
)

-- 12.02 Water
t(
	"Water.TidalShot",
	"Tidal Shot",
	1,
	"Bolt",
	"Slow, wide wave projectile with a small push.",
	"Lightning electrifies Wet (R02)."
)
t(
	"Water.Wavebreak",
	"Wavebreak",
	1,
	"Sweep",
	"Broad push 8 studs.",
	"Push into a Rune trap or allied hazard.",
	{ push = 8 }
)
t(
	"Water.RainCircle",
	"Rain Circle",
	2,
	"Zone",
	"Wets enemies, douses fire; allies inside regenerate.",
	"Frost freezes wet enemies (R03).",
	{ nonDamaging = true }
)
t(
	"Water.CurrentRide",
	"Current Ride",
	2,
	"Steer",
	"1.2 s surf you can steer; wets on contact.",
	"Cross an allied Frost field to create an ice lane (R09).",
	{ speedBoost = 0.2 }
)
t(
	"Water.Undertow",
	"Undertow",
	3,
	"Implode",
	"Pulls toward a point, then splashes.",
	"Group enemies for Fire Steam Veil (R01).",
	{ pull = 8 }
)
t(
	"Water.RestoringSpring",
	"Restoring Spring",
	3,
	"Heal",
	"Heal pulse; also removes Scorch from allies.",
	"Light cleanses allies; Lightning reacts only with enemies (R02).",
	{ heal = 0.8 }
)

-- 12.03 Frost
t(
	"Frost.IceNeedle",
	"Ice Needle",
	1,
	"Lance",
	"Hold to charge; full charge pierces.",
	"Wet becomes Frozen (R03).",
	{ pierce = 1 }
)
t("Frost.FrostRing", "Frost Ring", 1, "Nova", "Chilling pulse around you.", "Earth shatters Frozen enemies (R07).")
t(
	"Frost.GlacierWall",
	"Glacier Wall",
	2,
	"Wall",
	"Ice wall; breaks into shards with Force (R08), melts with Fire (R10).",
	"Force breaks it into a shard burst (R08)."
)
t(
	"Frost.SkatersPath",
	"Skater's Path",
	2,
	"Dash",
	"Slide on an ice lane; allies on the lane move faster.",
	"Water extends the lane (R09).",
	{ trail = true }
)
t(
	"Frost.WinterPrison",
	"Winter Prison",
	3,
	"Cage",
	"Ice ring: enemies inside cannot walk out for 1.5 s; Wet inside freezes.",
	"Force or Earth shatters Frozen (R07)."
)
t(
	"Frost.CrystalWard",
	"Crystal Ward",
	3,
	"Reflect",
	"0.5 s: projectiles bounce back as ice.",
	"Fire melts its ice construct into Wet (R10).",
	{ reflect = true }
)

-- 12.04 Lightning
t(
	"Lightning.SparkLance",
	"Spark Lance",
	1,
	"Bolt",
	"Fastest projectile in the game, lower damage.",
	"Wet triggers Conductive Surge (R02)."
)
t(
	"Lightning.ArcPalm",
	"Arc Palm",
	1,
	"Sweep",
	"Close hit that arcs to 1 more enemy.",
	"Metal conducts to a nearby enemy (R11)."
)
t(
	"Lightning.StormNode",
	"Storm Node",
	2,
	"Node",
	"Node zaps the nearest enemy every second.",
	"Water fields extend the effective arc radius (R02).",
	{ chain = 1 }
)
t(
	"Lightning.Flashstep",
	"Flashstep",
	2,
	"Charges",
	"Two very short, fast dashes.",
	"Allied Metal relays carry arcs (R11)."
)
t(
	"Lightning.ChainTempest",
	"Chain Tempest",
	3,
	"Ricochet",
	"Bolt that chains through up to 3 enemies.",
	"Wet extends the chain within the reaction cap (R02).",
	{ chain = 2 }
)
t(
	"Lightning.StaticAegis",
	"Static Aegis",
	3,
	"Absorb",
	"Stores 2 s of damage, then discharges it around you.",
	"Gravity clusters charged targets for arcs.",
	{ reflect = true }
)

-- 12.05 Earth
t("Earth.StoneDart", "Stone Dart", 1, "Bolt", "Slow, heavy stone; stagger.", "Frozen shatters on an Earth hit (R07).")
t(
	"Earth.TectonicFist",
	"Tectonic Fist",
	1,
	"Charge",
	"Hold to power up; super armor while charging.",
	"Force exploits Fractured (R12).",
	{ stagger = 20 }
)
t(
	"Earth.Rampart",
	"Rampart",
	2,
	"Wall",
	"Wall rises under the target point and launches anyone on it.",
	"Rune reinforces wall durability (R13)."
)
t(
	"Earth.FaultLine",
	"Fault Line",
	2,
	"Line",
	"Crack runs 18 studs forward and slows.",
	"Water makes Mud (R14).",
	{ slow = 0.2 }
)
t(
	"Earth.SeismicCrown",
	"Seismic Crown",
	3,
	"Wave",
	"Ground ring expands to 20 studs; **jump over it**.",
	"Gravity gathers targets for the slam.",
	{ stagger = 30 }
)
t(
	"Earth.StoneCarapace",
	"Stone Carapace",
	3,
	"Armor",
	"3 s no stagger, 30% less damage, slower.",
	"Metal reinforcement improves barrier durability (R15)."
)

-- 12.06 Wind
t(
	"Wind.GaleDart",
	"Gale Dart",
	1,
	"Boomerang",
	"Wind blade flies out and back.",
	"Scorch spreads to adjacent enemies (R05).",
	{ push = 3 }
)
t(
	"Wind.RisingGust",
	"Rising Gust",
	1,
	"Launcher",
	"Uppercut that lifts.",
	"Lightning hits airborne targets with bonus stagger (R16).",
	{ lift = true }
)
t(
	"Wind.Tailwind",
	"Tailwind",
	2,
	"Haste",
	"Speed for you and allies in a cone.",
	"Beast momentum attacks benefit from the faster approach.",
	{ allySpeed = 0.2, heal = 0, nonDamaging = true, status = false }
)
t(
	"Wind.Cyclone",
	"Cyclone",
	2,
	"Storm",
	"Tornado drifts toward the aim point and pulls light enemies.",
	"A Poison cloud is transported, not duplicated (R17).",
	{ push = 2 }
)
t(
	"Wind.SkyStrike",
	"Sky Strike",
	3,
	"SkyDrop",
	"Shoot into the sky and look straight down: move the circle inside your strike zone, click (or press again) to dive-bomb it.",
	"Force knocks lifted targets down (R16).",
	{ lift = true }
)
t(
	"Wind.PressureBreak",
	"Pressure Break",
	3,
	"Line",
	"20-stud wind corridor pushes enemies away and clears clouds.",
	"Clear Steam or Smoke for team visibility (R18).",
	{ push = 8 }
)

-- 12.07 Nature
t("Nature.ThornSeed", "Thorn Seed", 1, "Bolt", "Brief root on hit (PvP 0.3 s).", "Fire ignites the growth (R06).")
t(
	"Nature.VineLash",
	"Vine Lash",
	1,
	"Hook",
	"Vine pulls the first enemy to you.",
	"Poison adds Venom Bloom (R19).",
	{ pull = 3 }
)
t(
	"Nature.BriarPatch",
	"Briar Patch",
	2,
	"Zone",
	"Slows and entangles; grows with Water (R20).",
	"Water grows the patch once (R20).",
	{ living = true, slow = 0.2 }
)
t(
	"Nature.BloomingMend",
	"Blooming Mend",
	2,
	"Healer",
	"Flower that heals allies near it for 6 s.",
	"Water strengthens the living patch (R20).",
	{ living = true }
)
t(
	"Nature.GroveGuardian",
	"Grove Guardian",
	3,
	"Turret",
	"Plant sentry firing Thorn Seeds.",
	"Fire burns its vines; Rune reinforces it (R13).",
	{ summon = "Plant" }
)
t(
	"Nature.WorldrootGate",
	"Worldroot Gate",
	3,
	"Wall",
	"Root wall that grabs enemies touching it.",
	"Earth increases barrier stability; Fire consumes growth (R06).",
	{ markOnTouch = true }
)

-- 12.08 Metal
t(
	"Metal.IronShard",
	"Iron Shard",
	1,
	"Ricochet",
	"Shard bounces between up to 3 enemies.",
	"Lightning chains through it (R11)."
)
t(
	"Metal.SteelRend",
	"Steel Rend",
	1,
	"Combo",
	"3-hit chain; the 3rd hit breaks guard.",
	"Force exploits Fractured targets (R12)."
)
t(
	"Metal.MagnetAnchor",
	"Magnet Anchor",
	2,
	"Grapple",
	"Throw an anchor; recast to pull yourself to it, dragging enemies near it.",
	"Lightning uses it as an arc relay (R11).",
	{ pull = 3 }
)
t(
	"Metal.AlloyPlate",
	"Alloy Plate",
	2,
	"Block",
	"Hold to block 60% frontal damage.",
	"An Earth construct touching it gains reinforcement (R15)."
)
t(
	"Metal.RailBurst",
	"Rail Burst",
	3,
	"Line",
	"0.6 s aim line, then a 40-stud rail that pierces everything.",
	"Gravity lines up enemies for the shot."
)
t(
	"Metal.WireReaper",
	"Wire Reaper",
	3,
	"Reaper",
	"Press near an enemy (within 14 studs): an iron wall erupts behind you, you kick off it into a spinning slash pass, grab them by the collar, drag them through a spark trench, swing them round and hurl them into a second wall, where they stay buried until it breaks. A target that dodges as the windup ends slips the grab.",
	"Lightning arcs through the grip (R11)."
)

-- 12.09 Light
t("Light.Sunray", "Sunray", 1, "Channel", "1.2 s beam; you walk slowly.", "Shadow triggers Eclipse (R21).")
t(
	"Light.LuminousEdge",
	"Luminous Edge",
	1,
	"Sweep",
	"Slash that blinds (white screen flash on the victim, 0.4 s) and reveals.",
	"Illusion decoys are exposed (R22).",
	{ revealOnHit = true }
)
t(
	"Light.Beacon",
	"Beacon",
	2,
	"Zone",
	"Reveals and marks Radiant.",
	"Shadow creates an Eclipse burst (R21).",
	{ revealOnHit = true }
)
t(
	"Light.MercyPulse",
	"Mercy Pulse",
	2,
	"Heal",
	"Heal plus cleanse.",
	"A Spirit mark boosts effective recovery (R23).",
	{ cleanse = true }
)
t(
	"Light.PrismGuard",
	"Prism Guard",
	3,
	"Dome",
	"Bubble blocks projectiles for all allies inside, 3 s.",
	"Rune reinforces the shield; Shadow hits Radiant foes (R21).",
	{ revealOnHit = true }
)
t(
	"Light.Dawnfall",
	"Dawnfall",
	3,
	"Pillar",
	"Light from the sky; bonus vs decoys, reveals.",
	"A Shadow mark creates Eclipse (R21).",
	{ bonusVs = { mult = 1.3, status = "Glamoured" } }
)

-- 12.10 Shadow
t("Shadow.ShadeBolt", "Shade Bolt", 1, "Orb", "Slow homing orb.", "Light triggers Eclipse (R21).")
t(
	"Shadow.NightCut",
	"Night Cut",
	1,
	"Lunge",
	"Lunge; +30% from behind.",
	"Illusion distracts enemies for flank damage.",
	{ rearBonus = 0.3 }
)
t(
	"Shadow.VeilStep",
	"Veil Step",
	2,
	"Dash",
	"Dash, hidden for 1.5 s after.",
	"Mind Disoriented improves disengagement opportunities.",
	{ conceal = 1.5 }
)
t(
	"Shadow.SmokeCloak",
	"Smoke Cloak",
	2,
	"Cloud",
	"Blocks targeting through it.",
	"Wind disperses the cloud (R18).",
	{ cloud = true, nonDamaging = true, npcConfuse = true }
)
t(
	"Shadow.UmbralSnare",
	"Umbral Snare",
	3,
	"TetherTrap",
	"First enemy is tethered within 10 studs for 2 s.",
	"Mind triggers Dread (R24).",
	{ slow = 0.3 }
)
t(
	"Shadow.MidnightEcho",
	"Midnight Echo",
	3,
	"Mark",
	"Marks a target; 1 s later a shadow strikes from behind.",
	"Light Radiant creates Eclipse (R21).",
	{ delayed = 1 }
)

-- 12.11 Blood
t(
	"Blood.CrimsonDart",
	"Crimson Dart",
	1,
	"Bolt",
	"Costs 4% of your HP instead of energy; deals 25% more.",
	"Spirit converts the mark into recovery (R25).",
	{ hpCost = 0.04 }
)
t("Blood.SiphonStrike", "Siphon Strike", 1, "Sweep", "Lifesteal.", "Poison creates Sepsis (R26).", { lifesteal = 0.3 })
t(
	"Blood.PulsePool",
	"Pulse Pool",
	2,
	"Zone",
	"Enemies inside are marked and drained to you.",
	"Poison creates Sepsis (R26)."
)
t(
	"Blood.BloodThread",
	"Blood Thread",
	2,
	"Tether",
	"On an ally: share healing. On an enemy: drain while within 15 studs (walk away to break).",
	"Spirit amplifies one eligible healing event (R23).",
	{ heal = 0.4 }
)
t(
	"Blood.ScarletReversal",
	"Scarlet Reversal",
	3,
	"Absorb",
	"Stores 2 s of damage, then releases it as a Sanguine burst.",
	"Spirit triggers Soul Siphon (R25)."
)
t(
	"Blood.CrimsonHarvest",
	"Crimson Harvest",
	3,
	"Nova",
	"Consumes your Sanguine marks for a capped heal and hit.",
	"Shadow concealment helps approach multiple marked targets.",
	{ consumeOwn = true }
)

-- 12.12 Poison
t("Poison.VenomNeedle", "Venom Needle", 1, "Bolt", "Toxin stacks up to 3.", "Nature triggers Venom Bloom (R19).")
t("Poison.ToxicCut", "Toxic Cut", 1, "Spin", "Toxic slash all around you.", "Blood triggers Sepsis (R26).")
t(
	"Poison.Miasma",
	"Miasma",
	2,
	"Cloud",
	"Poison cloud that grows over 4 s.",
	"Wind moves the cloud (R17).",
	{ cloud = true }
)
t(
	"Poison.AlchemistFlask",
	"Alchemist Flask",
	2,
	"Lob",
	"Thrown flask leaves an Oilcoat puddle.",
	"Fire triggers Flashover (R04).",
	{ status = "Oilcoat" }
)
t(
	"Poison.AntidoteWard",
	"Antidote Ward",
	3,
	"Cleanse",
	"Cleanse plus brief toxin resistance.",
	"Light can cleanse a second distinct effect, subject to caps.",
	{ cleanse = true, heal = 0, status = false }
)
t(
	"Poison.PlagueBloom",
	"Plague Bloom",
	3,
	"Implode",
	"Burst on a Toxin target spreads Toxin to 2 others.",
	"Nature reacts with marked enemies (R19).",
	{ spread = 2 }
)

-- 12.13 Spirit
t("Spirit.SoulDart", "Soul Dart", 1, "Phase", "Passes through walls and shields.", "Blood triggers Soul Siphon (R25).")
t(
	"Spirit.SpiritTouch",
	"Spirit Touch",
	1,
	"Sweep",
	"Steals 10 energy from the target.",
	"Undead converts a marked enemy into a brief wisp (R27)."
)
t(
	"Spirit.AncestorsBlessing",
	"Ancestor's Blessing",
	2,
	"Heal",
	"Heal plus Blessing.",
	"Light triggers Renewed Grace (R23).",
	{ allyStatus = "Blessing" }
)
t(
	"Spirit.SpectralStep",
	"Spectral Step",
	2,
	"PhaseStep",
	"Pass through enemies; projectiles miss you while moving.",
	"A Space portal extends team repositioning options."
)
t(
	"Spirit.GuardianWisp",
	"Guardian Wisp",
	3,
	"Healer",
	"As now.",
	"Rune reinforces wisp health (R13).",
	{ nonDamaging = true, summon = "Shield" }
)
t(
	"Spirit.SoulChorus",
	"Soul Chorus",
	3,
	"Nova",
	"Marks enemies, heals allies.",
	"Blood triggers Soul Siphon (R25).",
	{ heal = 0.4 }
)

-- 12.14 Undead
t(
	"Undead.BoneDart",
	"Bone Dart",
	1,
	"Bolt",
	"Splits into 3 shards behind the first target.",
	"Spirit triggers Wisp Release (R27)."
)
t(
	"Undead.RaiseSkeleton",
	"Raise Skeleton",
	1,
	"Horde",
	"5 skeletons claw out of the ground one after another; press again to send the pack at an enemy.",
	"Rune reinforces it (R13).",
	{ summon = "Melee" }
)
t(
	"Undead.GraveRing",
	"Grave Ring",
	2,
	"Zone",
	"Slows; your minions inside hit harder.",
	"Spirit triggers Wisp Release (R27).",
	{ slow = 0.1 }
)
t(
	"Undead.BoneBarricade",
	"Bone Barricade",
	2,
	"Wall",
	"Spiked bone wall; touching it hurts.",
	"Rune reinforces it; Force shatters eligible constructs (R08)."
)
t(
	"Undead.GraveCaptain",
	"Grave Captain",
	3,
	"Minion",
	"As now (2 slots).",
	"A Space portal moves your minion with owner permission (R28).",
	{ slots = 2, summon = "Melee" }
)
t(
	"Undead.LastStand",
	"Last Stand",
	3,
	"DeathDefy",
	"For 3 s you cannot drop below 1 HP; minions get stagger resistance.",
	"Spirit shielding sustains minions within caps."
)

-- 12.15 Beast
t("Beast.FangRush", "Fang Rush", 1, "Lunge", "Lunge strike; marks Hunted.", "Mind exposes marked enemies (R29).")
t(
	"Beast.ScentDart",
	"Scent Dart",
	1,
	"Bolt",
	"Reveals the target for 4 s, even through stealth.",
	"Light extends visibility through reveal, not duration stacking.",
	{ revealOnHit = true }
)
t(
	"Beast.PackCall",
	"Pack Call",
	2,
	"Minion",
	"Wolf that hunts Hunted targets.",
	"Rune reinforces the companion (R13).",
	{ summon = "Melee" }
)
t(
	"Beast.PredatorLeap",
	"Predator Leap",
	2,
	"Jump",
	"Leap to a point; range +50% toward a Hunted target.",
	"Wind Lifted gives a Force follow-up (R16)."
)
t(
	"Beast.TerritorialHowl",
	"Territorial Howl",
	3,
	"Nova",
	"Enemies flee briefly (NPCs) or are slowed 20% (PvP); allies get stamina.",
	"Sound Resonant triggers Pack Signal (R30).",
	{ allyStamina = 20, heal = 0 }
)
t(
	"Beast.ApexPounce",
	"Apex Pounce",
	3,
	"Leap",
	"Telegraphed pounce; bonus vs Hunted.",
	"Gravity groups targets for the pounce.",
	{ bonusVs = { mult = 1.25, status = "Hunted" } }
)

-- 12.16 Force
t("Force.KineticShot", "Kinetic Shot", 1, "Bolt", "Knockback bolt.", "Earth Fractured triggers Fault Break (R12).")
t(
	"Force.HammerPalm",
	"Hammer Palm",
	1,
	"Sweep",
	"Knockback 6; slamming a target into a wall staggers it.",
	"Frozen shatters (R07).",
	{ push = 6 }
)
t(
	"Force.RepulsionRing",
	"Repulsion Ring",
	2,
	"Nova",
	"Push everyone away.",
	"Push enemies onto allied traps.",
	{ push = 10 }
)
t(
	"Force.MomentumDash",
	"Momentum Dash",
	2,
	"Dash",
	"Bulldoze: carries the first enemy hit along.",
	"Wind Lifted triggers Air Crash (R16).",
	{ stagger = 25 }
)
t("Force.VectorWall", "Vector Wall", 3, "Wall", "Projectiles that hit it bounce back.", "Rune reinforces it (R13).")
t(
	"Force.Cataclysm",
	"Cataclysm",
	3,
	"ChargeBurst",
	"Hold up to 1.5 s for a bigger slam.",
	"Gravity clusters foes; Frost constructs shatter (R08).",
	{ stagger = 30 }
)

-- 12.17 Gravity
t(
	"Gravity.MassBolt",
	"Mass Bolt",
	1,
	"Bolt",
	"Weighted: the target cannot jump for 2 s.",
	"Space Riftmarked triggers Collapse (R31).",
	{ slow = 0.2 }
)
t(
	"Gravity.GravityPalm",
	"Gravity Palm",
	1,
	"Grab",
	"Grab and slam to the ground; beats blocks.",
	"Follow with Fire or Earth area attacks.",
	{ pull = 3 }
)
t(
	"Gravity.GravityWell",
	"Gravity Well",
	2,
	"Zone",
	"Pull field.",
	"Combine with almost any allied area field.",
	{ pull = 4 }
)
t(
	"Gravity.Lightfall",
	"Lightfall",
	2,
	"Air",
	"Float up for 1 s, then crash down at a point.",
	"Wind Lifted triggers Air Crash (R16, via Impact module)."
)
t(
	"Gravity.OrbitGuard",
	"Orbit Guard",
	3,
	"Orbit",
	"3 orbiting stones each block one projectile.",
	"Rune reinforces the shield (R13).",
	{ slowProjectiles = true }
)
t(
	"Gravity.EventHorizon",
	"Event Horizon",
	3,
	"Horizon",
	"Open a black hole that drags enemies in and swallows them into another dimension. Recast to tear a rift where you point and spit them out, launched.",
	"Space triggers Collapse (R31)."
)

-- 12.18 Space
t(
	"Space.RiftDart",
	"Rift Dart",
	1,
	"Swap",
	"Marks the hit target; recast within 3 s to swap places.",
	"Gravity triggers Collapse (R31)."
)
t(
	"Space.SpatialCut",
	"Spatial Cut",
	1,
	"Sweep",
	"Thin cut with 12-stud reach.",
	"Time Stasis triggers Fractured Moment (R32)."
)
t(
	"Space.Blink",
	"Blink",
	2,
	"Blink",
	"Teleport to a clear point.",
	"Exit into an allied Nature healing field or Wind Tailwind.",
	{ nonDamaging = true, status = false, teleport = true }
)
t(
	"Space.PairedGates",
	"Paired Gates",
	2,
	"Gates",
	"As now.",
	"Undead minions or eligible allied projectiles traverse (R28).",
	{ gates = true, nonDamaging = true, status = false }
)
t(
	"Space.PocketWard",
	"Pocket Ward",
	3,
	"Absorb",
	"Swallows one projectile, recast fires it back.",
	"Rune reinforces it (R13).",
	{ absorb = 1 }
)
t(
	"Space.RiftCollapse",
	"Rift Collapse",
	3,
	"Mark",
	"Delayed area impact.",
	"Gravity Weighted triggers Collapse (R31).",
	{ delayed = 0.8 }
)

-- 12.19 Time
t(
	"Time.DelayDart",
	"Delay Dart",
	1,
	"Bolt",
	"Stasis: the target's next cast has +0.3 s windup.",
	"Space triggers Fractured Moment (R32)."
)
t(
	"Time.TickStrike",
	"Tick Strike",
	1,
	"Sweep",
	"Hit plus a delayed follow-up.",
	"Rune sigils benefit from the delayed timing.",
	{ followup = 0.3 }
)
t(
	"Time.HastePulse",
	"Haste Pulse",
	2,
	"Haste",
	"Allies move and regain energy faster.",
	"Beast and Wind movement skills exploit the speed.",
	{ allyEnergy = 15, allySpeed = 0.15, heal = 0, nonDamaging = true, status = false }
)
t(
	"Time.TimeAnchor",
	"Time Anchor",
	2,
	"Recall",
	"Recast returns you to the anchor.",
	"Space gates enable coordinated repositioning.",
	{ anchor = true, nonDamaging = true, status = false }
)
t(
	"Time.ZeroHour",
	"Zero Hour",
	3,
	"TimeStop",
	"Stop time in a dome around you for 2.5 s. Every hit you land on a frozen enemy waits, then all of them land at once.",
	"Space triggers Fractured Moment (R32)."
)
t(
	"Time.Afterimage",
	"Afterimage",
	3,
	"Clone",
	"Your afterimage repeats your next technique 1 s later at 50% power.",
	"Space hits marked enemies (R32)."
)

-- 12.20 Mind
t(
	"Mind.ThoughtSpike",
	"Thought Spike",
	1,
	"Bolt",
	"A hit during the target's windup interrupts it.",
	"Shadow triggers Dread (R24)."
)
t(
	"Mind.FocusBreak",
	"Focus Break",
	1,
	"Interrupt",
	"Interrupt plus a 1 s silence (PvP 0.6 s).",
	"Sound triggers Feedback (R33).",
	{ stagger = 15 }
)
t(
	"Mind.MindLink",
	"Mind Link",
	2,
	"Haste",
	"Faster casting for one ally.",
	"Rune delayed traps can be placed during the window.",
	{ allyHaste = 0.2, heal = 0, nonDamaging = true, status = false }
)
t(
	"Mind.ConfusionField",
	"Confusion Field",
	2,
	"Zone",
	"Confuses NPCs; in PvP, enemies' target lock breaks.",
	"Shadow triggers Dread (R24).",
	{ npcConfuse = true }
)
t(
	"Mind.Premonition",
	"Premonition",
	3,
	"Parry",
	"0.35 s window: negate the hit, riposte, and you appear behind the attacker.",
	"Time movement buffs help dodge it."
)
t(
	"Mind.PsycheBreak",
	"Psyche Break",
	3,
	"Nova",
	"Big stagger vs Disoriented.",
	"Beast Hunted triggers Exposed Quarry (R29).",
	{ bonusVs = { mult = 1.25, status = "Disoriented" } }
)

-- 12.21 Sound
t("Sound.EchoBolt", "Echo Bolt", 1, "Ricochet", "Bounces off walls up to 2 times.", "Mind triggers Feedback (R33).")
t(
	"Sound.BassStrike",
	"Bass Strike",
	1,
	"Sweep",
	"Cone shockwave with stagger.",
	"Force can follow the stagger with a heavy impact.",
	{ stagger = 20 }
)
t(
	"Sound.Harmony",
	"Harmony",
	2,
	"Haste",
	"Stamina and Harmony for allies.",
	"Beast triggers Pack Signal against Hunted foes (R30).",
	{ allyStamina = 20, allyStatus = "Harmony", heal = 0 }
)
t("Sound.ResonanceZone", "Resonance Zone", 2, "Zone", "Pulses Resonant.", "Mind interrupts via Feedback (R33).")
t(
	"Sound.SonicScreen",
	"Sonic Screen",
	3,
	"Wall",
	"Absorbs 4 projectiles.",
	"Rune reinforces the barrier (R13).",
	{ absorb = 4 }
)
t(
	"Sound.Crescendo",
	"Crescendo",
	3,
	"Silence",
	"0.8 s telegraph; hit enemies cannot cast for 1 s (PvP 0.6 s).",
	"Beast Hunted triggers Pack Signal (R30).",
	{ stagger = 25 }
)

-- 12.22 Illusion
t(
	"Illusion.MirageDart",
	"Mirage Dart",
	1,
	"Feint",
	"A real and a fake projectile.",
	"Light exposes the illusion state (R22)."
)
t(
	"Illusion.FalseEdge",
	"False Edge",
	1,
	"Sweep",
	"Shows a strike tell, real hit 0.25 s later.",
	"Shadow exploits the target's distraction (R34)."
)
t(
	"Illusion.Decoy",
	"Decoy",
	2,
	"Decoy",
	"As now; in PvP it copies your name and look.",
	"Light exposes it; Shadow uses the distraction to flank.",
	{ nonDamaging = true, summon = "Decoy" }
)
t(
	"Illusion.MirrorStep",
	"Mirror Step",
	2,
	"Dash",
	"Dash, leave a decoy, hidden 0.5 s.",
	"Mind disruption assists disengagement.",
	{ decoy = true }
)
t(
	"Illusion.HallOfMirrors",
	"Hall of Mirrors",
	3,
	"Zone",
	"Decoys in a zone.",
	"Shadow triggers False Opening (R34).",
	{ decoy = true }
)
t(
	"Illusion.FalseHorizon",
	"False Horizon",
	3,
	"Clone",
	"A mirror clone copies your casts at 30% power for 4 s.",
	"Light counters decoys; allied Shadow exploits the distraction.",
	{ decoy = true }
)

-- 12.23 Rune
t(
	"Rune.GlyphBolt",
	"Glyph Bolt",
	1,
	"Bolt",
	"Inscribed; any other domain's hit detonates it (R35).",
	"Any non-Rune direct hit detonates the sigil (R35)."
)
t(
	"Rune.SealStrike",
	"Seal Strike",
	1,
	"Seal",
	"Target cannot dash or blink for 2 s.",
	"Fire or Force follows with Sigil Detonation (R35)."
)
t(
	"Rune.WardGlyph",
	"Ward Glyph",
	2,
	"Ward",
	"Reinforce a shield or construct.",
	"Earth, Metal and Construct benefit (R13).",
	{ heal = 0, reinforce = true, shield = 0.5 }
)
t(
	"Rune.TriggerSigil",
	"Trigger Sigil",
	2,
	"Mine",
	"Invisible to enemies beyond 6 studs.",
	"A Water or Force follow-up detonates it (R35)."
)
t(
	"Rune.RuneLattice",
	"Rune Lattice",
	3,
	"Wall",
	"Marks enemies touching it.",
	"Allied projectiles detonate the marks (R35).",
	{ markOnTouch = true }
)
t(
	"Rune.GrandInscription",
	"Grand Inscription",
	3,
	"Zone",
	"When it ends, every Inscribed enemy inside detonates.",
	"Any teammate can detonate marks within the cap (R35)."
)

-- 12.24 Construct
t(
	"Construct.ArcaneRivet",
	"Arcane Rivet",
	1,
	"BurstFire",
	"3 quick rivets in a line.",
	"Gravity gathers anchored enemies with reduced pull; Force breaks anchors (R36)."
)
t(
	"Construct.MechanicsHammer",
	"Mechanic's Hammer",
	1,
	"Sweep",
	"Hit, or repair your construct.",
	"Rune reinforces repaired constructs (R13).",
	{ repair = true }
)
t(
	"Construct.Sentry",
	"Sentry",
	2,
	"Turret",
	"As now.",
	"Metal and Lightning form a conductive relay if the module is installed (R11).",
	{ summon = "Turret" }
)
t("Construct.Tripwire", "Tripwire", 2, "Mine", "Line trap roots.", "Force breaks the anchor for stagger (R36).")
t(
	"Construct.MobileBulwark",
	"Mobile Bulwark",
	3,
	"Wall",
	"Wall that follows you.",
	"Rune reinforces it (R13).",
	{ follow = true }
)
t(
	"Construct.AssemblyDrone",
	"Assembly Drone",
	3,
	"Healer",
	"Repairs constructs.",
	"Metal and Rune reinforce repaired constructs (R13, R15).",
	{ nonDamaging = true, summon = "Repair" }
)

local byId: { [string]: Technique } = {}
for _, entry in LIST do
	byId[entry.id] = entry
end

return {
	list = LIST,
	byId = byId,
}
