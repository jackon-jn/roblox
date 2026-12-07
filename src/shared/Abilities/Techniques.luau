--!strict
-- The 144 techniques from the Ability System GDD (sections 12.01-12.24): 6 per domain, in GDD order.
-- Code-free data: a technique starts from its frame's values (Frames) and its domain's status (Domains);
-- `options` holds only the keys listed in TechniqueOptions.

export type Technique = {
	id: string,
	name: string,
	domain: string,
	rank: number,
	frame: string,
	text: string,
	synergy: string,
	options: { [string]: any },
}

local LIST: { Technique } = {}

-- id is "<Domain>.<Name in PascalCase, letters only>"; the domain is read from the id.
local function t(
	id: string,
	name: string,
	rank: number,
	frame: string,
	text: string,
	synergy: string,
	options: { [string]: any }?
)
	table.insert(LIST, {
		id = id,
		name = name,
		domain = string.match(id, "^(%a+)%.") :: string,
		rank = rank,
		frame = frame,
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
	"Bolt",
	"Launch a fast ember that scorches its target.",
	"Fire + Wet = Steam Veil (R01)."
)
t(
	"Fire.FlameSweep",
	"Flame Sweep",
	1,
	"Strike",
	"Sweep a short cone of fire; scorch enemies hit.",
	"Fire + Oilcoat = Flashover (R04)."
)
t(
	"Fire.CinderField",
	"Cinder Field",
	2,
	"Field",
	"Place a persistent burning zone; apply Scorch once per target per second.",
	"Wind spreads the zone (R05)."
)
t(
	"Fire.BlazingStep",
	"Blazing Step",
	2,
	"Dash",
	"Dash through enemies, leaving a short burning trail.",
	"Nature vines ignite along the trail (R06).",
	{ trail = true }
)
t(
	"Fire.InfernoPillar",
	"Inferno Pillar",
	3,
	"Burst",
	"Telegraph and erupt a pillar with high stagger.",
	"Gravity gathers targets inside it.",
	{ stagger = 30 }
)
t(
	"Fire.EmberMantle",
	"Ember Mantle",
	3,
	"Guard",
	"Shield yourself; the first eligible melee hit against it applies Scorch to the attacker.",
	"A Water ally can use the resulting Steam Veil for cover (R01).",
	{ reflect = true }
)

-- 12.02 Water
t(
	"Water.TidalShot",
	"Tidal Shot",
	1,
	"Bolt",
	"Send a water projectile that wets enemies.",
	"Lightning electrifies Wet (R02)."
)
t(
	"Water.Wavebreak",
	"Wavebreak",
	1,
	"Strike",
	"Push enemies away with a broad water sweep.",
	"Push into a Rune trap or allied hazard.",
	{ push = 8 }
)
t(
	"Water.RainCircle",
	"Rain Circle",
	2,
	"Field",
	"Rain wets enemies and douses ordinary fire hazards at its centre.",
	"Frost freezes wet enemies (R03).",
	{ nonDamaging = true }
)
t(
	"Water.CurrentRide",
	"Current Ride",
	2,
	"Dash",
	"Surf forward; contact wets targets and grants brief movement momentum.",
	"Cross an allied Frost field to create an ice lane (R09).",
	{ speedBoost = 0.2 }
)
t(
	"Water.Undertow",
	"Undertow",
	3,
	"Burst",
	"Pull enemies towards a marked point and apply Wet.",
	"Group enemies for Fire Steam Veil (R01).",
	{ pull = 8 }
)
t(
	"Water.RestoringSpring",
	"Restoring Spring",
	3,
	"Aid",
	"Heal allies over a brief pulse; wet enemies in the same radius.",
	"Light cleanses allies; Lightning reacts only with enemies (R02).",
	{ heal = 0.8 }
)

-- 12.03 Frost
t(
	"Frost.IceNeedle",
	"Ice Needle",
	1,
	"Bolt",
	"Fire a piercing shard, applying Chill.",
	"Wet becomes Frozen (R03).",
	{ pierce = 1 }
)
t(
	"Frost.FrostRing",
	"Frost Ring",
	1,
	"Burst",
	"Emit a short-range chilling pulse.",
	"Earth shatters Frozen enemies (R07)."
)
t(
	"Frost.GlacierWall",
	"Glacier Wall",
	2,
	"Wall",
	"Create a blocking ice barrier with finite durability.",
	"Force breaks it into a shard burst (R08)."
)
t(
	"Frost.SkatersPath",
	"Skater's Path",
	2,
	"Dash",
	"Slide forward and lay a short ice lane; chill enemies touched.",
	"Water extends the lane (R09).",
	{ trail = true }
)
t(
	"Frost.WinterPrison",
	"Winter Prison",
	3,
	"Field",
	"A small field repeatedly chills enemies; Wet triggers freeze.",
	"Force or Earth shatters Frozen (R07)."
)
t(
	"Frost.CrystalWard",
	"Crystal Ward",
	3,
	"Guard",
	"Create a frost shield; an attacker is chilled on eligible contact.",
	"Fire melts its ice construct into Wet (R10).",
	{ reflect = true }
)

-- 12.04 Lightning
t(
	"Lightning.SparkLance",
	"Spark Lance",
	1,
	"Bolt",
	"Fire a fast electric bolt; charge its target.",
	"Wet triggers Conductive Surge (R02)."
)
t(
	"Lightning.ArcPalm",
	"Arc Palm",
	1,
	"Strike",
	"Strike with electric force at close range.",
	"Metal conducts to a nearby enemy (R11)."
)
t(
	"Lightning.StormNode",
	"Storm Node",
	2,
	"Trap",
	"Place a node that fires limited periodic arcs.",
	"Water fields extend the effective arc radius (R02).",
	{ chain = 1 }
)
t(
	"Lightning.Flashstep",
	"Flashstep",
	2,
	"Dash",
	"Dash rapidly; charge enemies passed through.",
	"Allied Metal relays carry arcs (R11)."
)
t(
	"Lightning.ChainTempest",
	"Chain Tempest",
	3,
	"Burst",
	"Hit a primary enemy and chain to up to two nearby enemies.",
	"Wet extends the chain within the reaction cap (R02).",
	{ chain = 2 }
)
t(
	"Lightning.StaticAegis",
	"Static Aegis",
	3,
	"Guard",
	"Shield yourself; once per cooldown, charge a melee attacker.",
	"Gravity clusters charged targets for arcs.",
	{ reflect = true }
)

-- 12.05 Earth
t(
	"Earth.StoneDart",
	"Stone Dart",
	1,
	"Bolt",
	"Launch a heavy stone; apply Fractured.",
	"Frozen shatters on an Earth hit (R07)."
)
t(
	"Earth.TectonicFist",
	"Tectonic Fist",
	1,
	"Strike",
	"Heavy close-range hit with extra stagger.",
	"Force exploits Fractured (R12).",
	{ stagger = 20 }
)
t(
	"Earth.Rampart",
	"Rampart",
	2,
	"Wall",
	"Raise a destructible stone wall to obstruct projectiles.",
	"Rune reinforces wall durability (R13)."
)
t(
	"Earth.FaultLine",
	"Fault Line",
	2,
	"Field",
	"Create a narrow crack zone; slows enemies and fractures guard.",
	"Water makes Mud (R14).",
	{ slow = 0.2 }
)
t(
	"Earth.SeismicCrown",
	"Seismic Crown",
	3,
	"Burst",
	"Large telegraphed ground slam; high stagger.",
	"Gravity gathers targets for the slam.",
	{ stagger = 30 }
)
t(
	"Earth.StoneCarapace",
	"Stone Carapace",
	3,
	"Guard",
	"Temporary damage shield with stagger resistance.",
	"Metal reinforcement improves barrier durability (R15)."
)

-- 12.06 Wind
t(
	"Wind.GaleDart",
	"Gale Dart",
	1,
	"Bolt",
	"Send a wind blade; lightly displace enemies.",
	"Scorch spreads to adjacent enemies (R05).",
	{ push = 3 }
)
t(
	"Wind.RisingGust",
	"Rising Gust",
	1,
	"Strike",
	"Uppercut of wind; lift light enemies.",
	"Lightning hits airborne targets with bonus stagger (R16).",
	{ lift = true }
)
t(
	"Wind.Tailwind",
	"Tailwind",
	2,
	"Aid",
	"Grant allied movement speed in a short cone.",
	"Beast momentum attacks benefit from the faster approach.",
	{ allySpeed = 0.2, heal = 0, nonDamaging = true, status = false }
)
t(
	"Wind.Cyclone",
	"Cyclone",
	2,
	"Field",
	"Rotate a small field that redirects light enemies.",
	"A Poison cloud is transported, not duplicated (R17).",
	{ push = 2 }
)
t(
	"Wind.Skystride",
	"Skystride",
	3,
	"Dash",
	"Dash through air or ground; lift contacted enemies.",
	"Force knocks lifted targets down (R16).",
	{ lift = true }
)
t(
	"Wind.PressureBreak",
	"Pressure Break",
	3,
	"Burst",
	"Compress then disperse a cloud and push foes.",
	"Clear Steam or Smoke for team visibility (R18).",
	{ push = 8 }
)

-- 12.07 Nature
t(
	"Nature.ThornSeed",
	"Thorn Seed",
	1,
	"Bolt",
	"Fire a seed that briefly entangles on hit.",
	"Fire ignites the growth (R06)."
)
t(
	"Nature.VineLash",
	"Vine Lash",
	1,
	"Strike",
	"Lash targets and pull them slightly closer.",
	"Poison adds Venom Bloom (R19).",
	{ pull = 3 }
)
t(
	"Nature.BriarPatch",
	"Briar Patch",
	2,
	"Field",
	"Persistent vines slow and entangle enemies.",
	"Water grows the patch once (R20).",
	{ living = true, slow = 0.2 }
)
t(
	"Nature.BloomingMend",
	"Blooming Mend",
	2,
	"Aid",
	"Heal allied targets and grow a small patch at the cast point.",
	"Water strengthens the living patch (R20).",
	{ living = true }
)
t(
	"Nature.GroveGuardian",
	"Grove Guardian",
	3,
	"Summon",
	"Deploy a plant sentry that fires Thorn Seed; limited duration.",
	"Fire burns its vines; Rune reinforces it (R13).",
	{ summon = "Plant" }
)
t(
	"Nature.WorldrootGate",
	"Worldroot Gate",
	3,
	"Wall",
	"Raise a root barrier that entangles nearby foes on formation.",
	"Earth increases barrier stability; Fire consumes growth (R06).",
	{ markOnTouch = true }
)

-- 12.08 Metal
t(
	"Metal.IronShard",
	"Iron Shard",
	1,
	"Bolt",
	"Launch a metal shard that marks its target Conductive.",
	"Lightning chains through it (R11)."
)
t(
	"Metal.SteelRend",
	"Steel Rend",
	1,
	"Strike",
	"Wide metal blade swing; conductive contact.",
	"Force exploits Fractured targets (R12)."
)
t(
	"Metal.MagnetAnchor",
	"Magnet Anchor",
	2,
	"Trap",
	"Place a metal anchor that pulls lightweight metal objects.",
	"Lightning uses it as an arc relay (R11).",
	{ pull = 3 }
)
t(
	"Metal.AlloyPlate",
	"Alloy Plate",
	2,
	"Guard",
	"Grant a metal-coated shield to self.",
	"An Earth construct touching it gains reinforcement (R15)."
)
t(
	"Metal.RailBurst",
	"Rail Burst",
	3,
	"Burst",
	"Telegraph and fire a long line of fast metal fragments.",
	"Gravity lines up enemies for the shot."
)
t(
	"Metal.IronSentinel",
	"Iron Sentinel",
	3,
	"Summon",
	"Deploy a short-lived ranged metal automaton.",
	"Rune reinforces it; Lightning uses it as a relay (R11, R13).",
	{ summon = "Ranged" }
)

-- 12.09 Light
t("Light.Sunray", "Sunray", 1, "Bolt", "Fire a light beam; mark enemies Radiant.", "Shadow triggers Eclipse (R21).")
t(
	"Light.LuminousEdge",
	"Luminous Edge",
	1,
	"Strike",
	"Short flash slash that reveals enemies.",
	"Illusion decoys are exposed (R22).",
	{ revealOnHit = true }
)
t(
	"Light.Beacon",
	"Beacon",
	2,
	"Field",
	"Reveal enemies in a zone and mark them Radiant.",
	"Shadow creates an Eclipse burst (R21).",
	{ revealOnHit = true }
)
t(
	"Light.MercyPulse",
	"Mercy Pulse",
	2,
	"Aid",
	"Heal allies and remove one ordinary debuff.",
	"A Spirit mark boosts effective recovery (R23).",
	{ cleanse = true }
)
t(
	"Light.PrismGuard",
	"Prism Guard",
	3,
	"Guard",
	"Shield self and briefly reveal enemies hitting it.",
	"Rune reinforces the shield; Shadow hits Radiant foes (R21).",
	{ revealOnHit = true }
)
t(
	"Light.Dawnfall",
	"Dawnfall",
	3,
	"Burst",
	"Telegraph a radiant burst; strong against exposed decoys.",
	"A Shadow mark creates Eclipse (R21).",
	{ bonusVs = { status = "Glamoured", mult = 1.3 } }
)

-- 12.10 Shadow
t(
	"Shadow.ShadeBolt",
	"Shade Bolt",
	1,
	"Bolt",
	"Launch a shadow projectile marking Umbral.",
	"Light triggers Eclipse (R21)."
)
t(
	"Shadow.NightCut",
	"Night Cut",
	1,
	"Strike",
	"Fast strike with a bonus effect from the rear.",
	"Illusion distracts enemies for flank damage.",
	{ rearBonus = 0.3 }
)
t(
	"Shadow.VeilStep",
	"Veil Step",
	2,
	"Dash",
	"Dash and briefly conceal yourself after arrival.",
	"Mind Disoriented improves disengagement opportunities.",
	{ conceal = 1.5 }
)
t(
	"Shadow.SmokeCloak",
	"Smoke Cloak",
	2,
	"Field",
	"Place a short-lived smoke cloud that obscures NPC targeting.",
	"Wind disperses the cloud (R18).",
	{ cloud = true, nonDamaging = true, npcConfuse = true }
)
t(
	"Shadow.UmbralSnare",
	"Umbral Snare",
	3,
	"Trap",
	"Place a shadow trap; slow and mark the first enemy.",
	"Mind triggers Dread (R24).",
	{ slow = 0.3 }
)
t(
	"Shadow.MidnightEcho",
	"Midnight Echo",
	3,
	"Burst",
	"Delayed shadow hit at a marked target location.",
	"Light Radiant creates Eclipse (R21).",
	{ delayed = 1 }
)

-- 12.11 Blood
t(
	"Blood.CrimsonDart",
	"Crimson Dart",
	1,
	"Bolt",
	"Fire a stylised crimson energy dart; apply Sanguine.",
	"Spirit converts the mark into recovery (R25)."
)
t(
	"Blood.SiphonStrike",
	"Siphon Strike",
	1,
	"Strike",
	"Strike and restore a capped portion of actual damage.",
	"Poison creates Sepsis (R26).",
	{ lifesteal = 0.3 }
)
t(
	"Blood.PulsePool",
	"Pulse Pool",
	2,
	"Field",
	"Mark enemies with Sanguine within a red energy zone.",
	"Poison creates Sepsis (R26)."
)
t(
	"Blood.BloodThread",
	"Blood Thread",
	2,
	"Aid",
	"Link to one ally; share a capped fraction of healing received.",
	"Spirit amplifies one eligible healing event (R23).",
	{ heal = 0.4 }
)
t(
	"Blood.ScarletReversal",
	"Scarlet Reversal",
	3,
	"Guard",
	"Shield; release a small pulse on expiry that applies Sanguine.",
	"Spirit triggers Soul Siphon (R25)."
)
t(
	"Blood.CrimsonHarvest",
	"Crimson Harvest",
	3,
	"Burst",
	"Consume your own Sanguine marks for a capped heal and hit.",
	"Shadow concealment helps approach multiple marked targets.",
	{ consumeOwn = true }
)

-- 12.12 Poison
t(
	"Poison.VenomNeedle",
	"Venom Needle",
	1,
	"Bolt",
	"Fire a toxin dart with capped damage over time.",
	"Nature triggers Venom Bloom (R19)."
)
t(
	"Poison.ToxicCut",
	"Toxic Cut",
	1,
	"Strike",
	"Coat a close attack in toxin; apply Toxin.",
	"Blood triggers Sepsis (R26)."
)
t(
	"Poison.Miasma",
	"Miasma",
	2,
	"Field",
	"Place a poison cloud with bounded periodic damage.",
	"Wind moves the cloud (R17).",
	{ cloud = true }
)
t(
	"Poison.AlchemistFlask",
	"Alchemist Flask",
	2,
	"Trap",
	"Throw a trap that leaves Oilcoat instead of Toxin.",
	"Fire triggers Flashover (R04).",
	{ status = "Oilcoat" }
)
t(
	"Poison.AntidoteWard",
	"Antidote Ward",
	3,
	"Aid",
	"Remove one ordinary poison effect and give brief toxin resistance.",
	"Light can cleanse a second distinct effect, subject to caps.",
	{ cleanse = true, heal = 0, status = false }
)
t(
	"Poison.PlagueBloom",
	"Plague Bloom",
	3,
	"Burst",
	"Burst at a Toxin-marked enemy; spread one Toxin stack to two others.",
	"Nature reacts with marked enemies (R19).",
	{ spread = 2 }
)

-- 12.13 Spirit
t(
	"Spirit.SoulDart",
	"Soul Dart",
	1,
	"Bolt",
	"Fire a spectral bolt that applies Soulmarked.",
	"Blood triggers Soul Siphon (R25)."
)
t(
	"Spirit.SpiritTouch",
	"Spirit Touch",
	1,
	"Strike",
	"Spectral strike that marks enemies.",
	"Undead converts a marked enemy into a brief wisp (R27)."
)
t(
	"Spirit.AncestorsBlessing",
	"Ancestor's Blessing",
	2,
	"Aid",
	"Heal and add a Blessing status to allies.",
	"Light triggers Renewed Grace (R23).",
	{ allyStatus = "Blessing" }
)
t(
	"Spirit.SpectralStep",
	"Spectral Step",
	2,
	"Dash",
	"Dash through eligible enemies, not solid world geometry; mark them.",
	"A Space portal extends team repositioning options."
)
t(
	"Spirit.GuardianWisp",
	"Guardian Wisp",
	3,
	"Summon",
	"Summon a spirit that periodically shields nearby allies.",
	"Rune reinforces wisp health (R13).",
	{ nonDamaging = true, summon = "Shield" }
)
t(
	"Spirit.SoulChorus",
	"Soul Chorus",
	3,
	"Burst",
	"Release a spectral pulse; mark enemies and heal allies at reduced strength.",
	"Blood triggers Soul Siphon (R25).",
	{ heal = 0.4 }
)

-- 12.14 Undead
t(
	"Undead.BoneDart",
	"Bone Dart",
	1,
	"Bolt",
	"Throw bone energy; apply Gravebound.",
	"Spirit triggers Wisp Release (R27)."
)
t(
	"Undead.RaiseSkeleton",
	"Raise Skeleton",
	1,
	"Summon",
	"Summon a melee skeleton for a fixed duration; applies Gravebound.",
	"Rune reinforces it (R13).",
	{ summon = "Melee" }
)
t(
	"Undead.GraveRing",
	"Grave Ring",
	2,
	"Field",
	"Mark enemies in a spectral grave field; slow slightly.",
	"Spirit triggers Wisp Release (R27).",
	{ slow = 0.1 }
)
t(
	"Undead.BoneBarricade",
	"Bone Barricade",
	2,
	"Wall",
	"Raise a destructible bone wall.",
	"Rune reinforces it; Force shatters eligible constructs (R08)."
)
t(
	"Undead.GraveCaptain",
	"Grave Captain",
	3,
	"Summon",
	"Summon an elite minion with a slow cleave; uses two summon slots.",
	"A Space portal moves your minion with owner permission (R28).",
	{ slots = 2, summon = "Melee" }
)
t(
	"Undead.LastStand",
	"Last Stand",
	3,
	"Guard",
	"Shield; nearby owned minions briefly gain stagger resistance.",
	"Spirit shielding sustains minions within caps."
)

-- 12.15 Beast
t("Beast.FangRush", "Fang Rush", 1, "Strike", "Lunge in melee and mark Hunted.", "Mind exposes marked enemies (R29).")
t(
	"Beast.ScentDart",
	"Scent Dart",
	1,
	"Bolt",
	"Fire a tracking projectile that reveals its target briefly.",
	"Light extends visibility through reveal, not duration stacking.",
	{ revealOnHit = true }
)
t(
	"Beast.PackCall",
	"Pack Call",
	2,
	"Summon",
	"Summon a small companion that attacks Hunted foes.",
	"Rune reinforces the companion (R13).",
	{ summon = "Melee" }
)
t(
	"Beast.PredatorLeap",
	"Predator Leap",
	2,
	"Dash",
	"Leap towards a legal target point; mark enemies on landing.",
	"Wind Lifted gives a Force follow-up (R16)."
)
t(
	"Beast.TerritorialHowl",
	"Territorial Howl",
	3,
	"Aid",
	"Grant allies brief stamina recovery; mark nearby foes Hunted.",
	"Sound Resonant triggers Pack Signal (R30).",
	{ allyStamina = 20, heal = 0 }
)
t(
	"Beast.ApexPounce",
	"Apex Pounce",
	3,
	"Burst",
	"Telegraphed leap impact, bonus stagger against Hunted foes.",
	"Gravity groups targets for the pounce.",
	{ bonusVs = { status = "Hunted", mult = 1.25 } }
)

-- 12.16 Force
t(
	"Force.KineticShot",
	"Kinetic Shot",
	1,
	"Bolt",
	"Fire a compact kinetic blast applying Impact.",
	"Earth Fractured triggers Fault Break (R12)."
)
t(
	"Force.HammerPalm",
	"Hammer Palm",
	1,
	"Strike",
	"Strong close-range knockback hit.",
	"Frozen shatters (R07).",
	{ push = 6 }
)
t(
	"Force.RepulsionRing",
	"Repulsion Ring",
	2,
	"Burst",
	"Push nearby enemies away, applying Impact.",
	"Push enemies onto allied traps.",
	{ push = 10 }
)
t(
	"Force.MomentumDash",
	"Momentum Dash",
	2,
	"Dash",
	"Dash into enemies and stagger them.",
	"Wind Lifted triggers Air Crash (R16).",
	{ stagger = 25 }
)
t(
	"Force.VectorWall",
	"Vector Wall",
	3,
	"Wall",
	"Create a temporary force barrier blocking projectiles.",
	"Rune reinforces it (R13)."
)
t(
	"Force.Cataclysm",
	"Cataclysm",
	3,
	"Burst",
	"Heavy telegraphed impact with high stagger.",
	"Gravity clusters foes; Frost constructs shatter (R08).",
	{ stagger = 30 }
)

-- 12.17 Gravity
t(
	"Gravity.MassBolt",
	"Mass Bolt",
	1,
	"Bolt",
	"Fire a projectile increasing target weight and slowing movement.",
	"Space Riftmarked triggers Collapse (R31).",
	{ slow = 0.2 }
)
t(
	"Gravity.GravityPalm",
	"Gravity Palm",
	1,
	"Strike",
	"Pull a nearby enemy slightly and apply Weighted.",
	"Follow with Fire or Earth area attacks.",
	{ pull = 3 }
)
t(
	"Gravity.GravityWell",
	"Gravity Well",
	2,
	"Field",
	"Pull light enemies towards the centre; bosses receive a slow instead.",
	"Combine with almost any allied area field.",
	{ pull = 4 }
)
t(
	"Gravity.Lightfall",
	"Lightfall",
	2,
	"Dash",
	"Leap and descend quickly; mark enemies on landing.",
	"Wind Lifted triggers Air Crash (R16, via Impact module)."
)
t(
	"Gravity.OrbitGuard",
	"Orbit Guard",
	3,
	"Guard",
	"Shield; nearby projectiles lose speed once within its radius.",
	"Rune reinforces the shield (R13).",
	{ slowProjectiles = true }
)
t(
	"Gravity.Singularity",
	"Singularity",
	3,
	"Burst",
	"Telegraph a short pull then burst; apply Weighted.",
	"Space triggers Collapse (R31).",
	{ pull = 6 }
)

-- 12.18 Space
t(
	"Space.RiftDart",
	"Rift Dart",
	1,
	"Bolt",
	"Fire a spatial bolt applying Riftmarked.",
	"Gravity triggers Collapse (R31)."
)
t(
	"Space.SpatialCut",
	"Spatial Cut",
	1,
	"Strike",
	"Short line strike with slightly extended reach.",
	"Time Stasis triggers Fractured Moment (R32)."
)
t(
	"Space.Blink",
	"Blink",
	2,
	"Dash",
	"Teleport to a validated clear point within range.",
	"Exit into an allied Nature healing field or Wind Tailwind.",
	{ nonDamaging = true, status = false, teleport = true }
)
t(
	"Space.PairedGates",
	"Paired Gates",
	2,
	"Field",
	"Deploy linked gates; allies opt in; limited owner summon transport.",
	"Undead minions or eligible allied projectiles traverse (R28).",
	{ gates = true, nonDamaging = true, status = false }
)
t(
	"Space.PocketWard",
	"Pocket Ward",
	3,
	"Guard",
	"Shield that absorbs one eligible projectile within its HP budget.",
	"Rune reinforces it (R13).",
	{ absorb = 1 }
)
t(
	"Space.RiftCollapse",
	"Rift Collapse",
	3,
	"Burst",
	"Close a marked spatial point with a delayed area impact.",
	"Gravity Weighted triggers Collapse (R31).",
	{ delayed = 0.8 }
)

-- 12.19 Time
t(
	"Time.DelayDart",
	"Delay Dart",
	1,
	"Bolt",
	"Projectile that applies a brief slow called Stasis.",
	"Space triggers Fractured Moment (R32)."
)
t(
	"Time.TickStrike",
	"Tick Strike",
	1,
	"Strike",
	"Strike once, then deliver a capped delayed follow-up.",
	"Rune sigils benefit from the delayed timing.",
	{ followup = 0.3 }
)
t(
	"Time.HastePulse",
	"Haste Pulse",
	2,
	"Aid",
	"Give allies brief movement and resource recovery, not a cooldown reset.",
	"Beast and Wind movement skills exploit the speed.",
	{ allyEnergy = 15, allySpeed = 0.15, heal = 0, nonDamaging = true, status = false }
)
t(
	"Time.TimeAnchor",
	"Time Anchor",
	2,
	"Trap",
	"Place an anchor; recast to return to the saved legal position, not HP.",
	"Space gates enable coordinated repositioning.",
	{ anchor = true, nonDamaging = true, status = false }
)
t(
	"Time.StillField",
	"Still Field",
	3,
	"Field",
	"Slow eligible enemies; Stasis buildup does not freeze boss AI.",
	"Space triggers Fractured Moment (R32).",
	{ slow = 0.2 }
)
t(
	"Time.Afterimage",
	"Afterimage",
	3,
	"Guard",
	"Shield; one delayed pulse applies Stasis to nearby enemies.",
	"Space hits marked enemies (R32)."
)

-- 12.20 Mind
t(
	"Mind.ThoughtSpike",
	"Thought Spike",
	1,
	"Bolt",
	"Fire psychic energy; apply Disoriented.",
	"Shadow triggers Dread (R24)."
)
t(
	"Mind.FocusBreak",
	"Focus Break",
	1,
	"Strike",
	"Short hit with interrupt buildup.",
	"Sound triggers Feedback (R33).",
	{ stagger = 15 }
)
t(
	"Mind.MindLink",
	"Mind Link",
	2,
	"Aid",
	"Grant an ally a brief cast-speed improvement within animation floors.",
	"Rune delayed traps can be placed during the window.",
	{ allyHaste = 0.2, heal = 0, nonDamaging = true, status = false }
)
t(
	"Mind.ConfusionField",
	"Confusion Field",
	2,
	"Field",
	"Disorient NPCs, lowering targeting accuracy; players see a clear debuff.",
	"Shadow triggers Dread (R24).",
	{ npcConfuse = true }
)
t(
	"Mind.Premonition",
	"Premonition",
	3,
	"Guard",
	"Shield; show a warning for one incoming telegraphed attack.",
	"Time movement buffs help dodge it."
)
t(
	"Mind.PsycheBreak",
	"Psyche Break",
	3,
	"Burst",
	"Pulse with interrupt buildup against Disoriented foes.",
	"Beast Hunted triggers Exposed Quarry (R29).",
	{ bonusVs = { status = "Disoriented", mult = 1.25 } }
)

-- 12.21 Sound
t(
	"Sound.EchoBolt",
	"Echo Bolt",
	1,
	"Bolt",
	"Fire a sonic projectile applying Resonant.",
	"Mind triggers Feedback (R33)."
)
t(
	"Sound.BassStrike",
	"Bass Strike",
	1,
	"Strike",
	"Close-range sound hit with stagger.",
	"Force can follow the stagger with a heavy impact.",
	{ stagger = 20 }
)
t(
	"Sound.Harmony",
	"Harmony",
	2,
	"Aid",
	"Grant allies brief stamina recovery and a Harmony buff.",
	"Beast triggers Pack Signal against Hunted foes (R30).",
	{ allyStamina = 20, allyStatus = "Harmony", heal = 0 }
)
t(
	"Sound.ResonanceZone",
	"Resonance Zone",
	2,
	"Field",
	"Pulse Resonant onto enemies at bounded intervals.",
	"Mind interrupts via Feedback (R33)."
)
t(
	"Sound.SonicScreen",
	"Sonic Screen",
	3,
	"Wall",
	"Create a barrier that absorbs a limited number of projectiles.",
	"Rune reinforces the barrier (R13).",
	{ absorb = 4 }
)
t(
	"Sound.Crescendo",
	"Crescendo",
	3,
	"Burst",
	"Telegraph a large sound pulse with stagger.",
	"Beast Hunted triggers Pack Signal (R30).",
	{ stagger = 25 }
)

-- 12.22 Illusion
t(
	"Illusion.MirageDart",
	"Mirage Dart",
	1,
	"Bolt",
	"Launch a deceptive projectile applying Glamoured.",
	"Light exposes the illusion state (R22)."
)
t(
	"Illusion.FalseEdge",
	"False Edge",
	1,
	"Strike",
	"Feint then strike; apply Glamoured.",
	"Shadow exploits the target's distraction (R34)."
)
t(
	"Illusion.Decoy",
	"Decoy",
	2,
	"Summon",
	"Deploy a fragile non-damaging decoy that attracts eligible NPCs.",
	"Light exposes it; Shadow uses the distraction to flank.",
	{ nonDamaging = true, summon = "Decoy" }
)
t(
	"Illusion.MirrorStep",
	"Mirror Step",
	2,
	"Dash",
	"Dash and leave a short-lived decoy.",
	"Mind disruption assists disengagement.",
	{ decoy = true }
)
t(
	"Illusion.HallOfMirrors",
	"Hall of Mirrors",
	3,
	"Field",
	"Create bounded decoys in a zone; mark hostile targets Glamoured.",
	"Shadow triggers False Opening (R34).",
	{ decoy = true }
)
t(
	"Illusion.FalseHorizon",
	"False Horizon",
	3,
	"Guard",
	"Shield; spawn a fragile decoy when the shield breaks.",
	"Light counters decoys; allied Shadow exploits the distraction.",
	{ decoy = true }
)

-- 12.23 Rune
t(
	"Rune.GlyphBolt",
	"Glyph Bolt",
	1,
	"Bolt",
	"Fire a rune projectile applying Inscribed.",
	"Any non-Rune direct hit detonates the sigil (R35)."
)
t(
	"Rune.SealStrike",
	"Seal Strike",
	1,
	"Strike",
	"Strike and place an Inscribed mark.",
	"Fire or Force follows with Sigil Detonation (R35)."
)
t(
	"Rune.WardGlyph",
	"Ward Glyph",
	2,
	"Aid",
	"Reinforce an allied shield or construct; otherwise grant a small shield.",
	"Earth, Metal and Construct benefit (R13).",
	{ heal = 0, reinforce = true, shield = 0.5 }
)
t(
	"Rune.TriggerSigil",
	"Trigger Sigil",
	2,
	"Trap",
	"Place a trap that marks the first enemy entering it.",
	"A Water or Force follow-up detonates it (R35)."
)
t(
	"Rune.RuneLattice",
	"Rune Lattice",
	3,
	"Wall",
	"Create a destructible glyph barrier; mark enemies touching it.",
	"Allied projectiles detonate the marks (R35).",
	{ markOnTouch = true }
)
t(
	"Rune.GrandInscription",
	"Grand Inscription",
	3,
	"Field",
	"Apply Inscribed to enemies entering a short-lived ritual zone.",
	"Any teammate can detonate marks within the cap (R35)."
)

-- 12.24 Construct
t(
	"Construct.ArcaneRivet",
	"Arcane Rivet",
	1,
	"Bolt",
	"Fire an engineering projectile applying Anchored.",
	"Gravity gathers anchored enemies with reduced pull; Force breaks anchors (R36)."
)
t(
	"Construct.MechanicsHammer",
	"Mechanic's Hammer",
	1,
	"Strike",
	"Strike an enemy or repair an owned damaged construct (not both).",
	"Rune reinforces repaired constructs (R13).",
	{ repair = true }
)
t(
	"Construct.Sentry",
	"Sentry",
	2,
	"Summon",
	"Deploy a fixed turret firing low-damage rivets.",
	"Metal and Lightning form a conductive relay if the module is installed (R11).",
	{ summon = "Turret" }
)
t(
	"Construct.Tripwire",
	"Tripwire",
	2,
	"Trap",
	"Place a visible line trap that roots the first eligible enemy via Anchored.",
	"Force breaks the anchor for stagger (R36)."
)
t(
	"Construct.MobileBulwark",
	"Mobile Bulwark",
	3,
	"Wall",
	"Deploy a finite-duration mobile barrier that follows its owner slowly.",
	"Rune reinforces it (R13).",
	{ follow = true }
)
t(
	"Construct.AssemblyDrone",
	"Assembly Drone",
	3,
	"Summon",
	"Summon a drone that repairs allied constructs within cap.",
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
