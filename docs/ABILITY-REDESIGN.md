# Ability redesign: every technique unique, built for PvP outplay

Status: **proposal, waiting for the user's OK** (2026-12-08). Nothing here is built yet. The Ability System GDD (`references/`, outer folder) stays the base: same 24 domains, same statuses and 36 reactions, same 144 names (a few renamed), 2 techniques per rank per domain, 4 equipped.

## 1. What the audit found

| Problem | Where | Count |
|---|---|---|
| The rank-1 Bolt of almost every domain is "a projectile that applies my status". Only the colour differs. | 23 of 24 domains | 23 |
| Guards are "a shield plus a small rider" | Fire, Frost, Lightning, Earth, Metal, Light, Blood, Undead, Gravity, Space, Time, Mind, Illusion | 13 |
| Heavy "telegraph + stagger" slams that play the same | Inferno Pillar, Seismic Crown, Cataclysm, Crescendo, Apex Pounce | 5 |
| Dashes that are "dash through and apply status" | Fire, Frost, Lightning, Spirit, Force, Gravity, Beast | 7 |
| Two identical push rings | Repulsion Ring, Pressure Break | 2 |
| Plain "destructible wall" | Glacier Wall, Rampart, Bone Barricade, Rune Lattice | 4 |
| Missing tools PvP needs | no parry, no hold-block, no grapple, no swap, no charge attack, no channel beam, no interrupt, no anti-mobility, no feint projectile, no jumpable wave | – |

## 2. Rules every technique follows (PvP checklist)

1. **A tell.** Every cast shows a windup pose and hand glow in the domain colour (already built in the VFX pass). Strong effects (stun, root, big damage) have a windup of at least 0.35 s or a visible travel time.
2. **Counterplay ∝ power.** The stronger the effect, the easier it is to dodge, block or outrange.
3. **A universal answer.** Every technique can be answered by at least one of: dodge (Shift, has i-frames), guard/parry, range, line of sight, or jumping. Never only by one specific technique.
4. **Whiffs are punishable.** Recovery after a missed cast is longer than the fastest punish (a basic attack, 0.4 s).
5. **One job each.** Damage, control, mobility, defence or support. Rank 3 may do one job very well.
6. **Hard control is short.** PvP durations from the GDD: root 0.3 s, freeze 0.6 s, stagger 0.4 s, slow cap 20%. Repeat stagger immunity 5 s.
7. **Mobility is limited.** A loadout may hold at most **2 movement techniques** (tag `Move`). Otherwise one player could hold every escape.
8. **Readable on a phone.** Shapes and colours, not tiny text.

## 3. Mechanic catalogue (new behaviours on the same 10 frames)

Each technique picks one mechanic. Timings are starting values (windup / active / recovery, seconds).

| Mechanic | Frame | What it does | Timing | Answer |
|---|---|---|---|---|
| Bolt | Bolt | Fast straight projectile | 0.25 / travel / 0.3 | Sidestep, walls |
| Volley | Bolt | 3 projectiles in a fan | 0.3 / travel / 0.4 | Range (fan spreads), walls |
| Burst-fire | Bolt | 3 quick projectiles in a line | 0.2 / 0.3 / 0.4 | Strafe |
| Lob | Bolt | Arcing throw, splashes where it lands; ground circle shows the landing | 0.35 / 0.7 flight / 0.3 | Walk out of the circle |
| Lance | Bolt | Hold to charge up to 1 s; full charge pierces and flies faster | hold / travel / 0.5 | Watch the charge glow, sidestep |
| Boomerang | Bolt | Flies out and returns; can hit on both passes | 0.25 / 1.2 / 0.3 | Move off the line twice |
| Ricochet | Bolt | Bounces to up to 3 enemies or off walls | 0.25 / travel / 0.3 | Spread out |
| Orb | Bolt | Slow homing orb (speed 25) | 0.3 / 3 s life / 0.3 | Outrun it, block with walls |
| Phase | Bolt | Passes through walls and shields | 0.4 / travel / 0.4 | Dodge only (slower bolt) |
| Feint | Bolt | Fires a real and a fake projectile that look the same | 0.3 / travel / 0.3 | Dodge both, or read the faint shimmer |
| Channel beam | Bolt | 1.2 s continuous beam; caster walks at 40% | 0.3 / 1.2 / 0.4 | Break line of sight, interrupt |
| Hook | Strike | Vine/chain pulls the first enemy to you | 0.3 / travel / 0.5 | Sidestep; a miss leaves a long recovery |
| Sweep | Strike | Wide cone | 0.3 / 0.1 / 0.35 | Stay out of the cone |
| Lunge | Strike | Steps 8 studs in, then hits | 0.25 / 0.2 / 0.4 | Dodge sideways |
| Launcher | Strike | Uppercut; lifts light targets | 0.3 / 0.1 / 0.4 | Dodge; airborne victims can still dodge once |
| Combo | Strike | Recast up to 2 times within 1.2 s; 3rd hit is heavy | 0.2 each / 0.4 | Dodge between hits |
| Spin | Strike | 360° slash around the caster | 0.35 / 0.15 / 0.4 | Range |
| Charge | Strike/Burst | Hold up to 1.5 s; bigger and stronger; super armor while charging | hold / 0.1 / 0.6 | Interrupt (Mind) or back away |
| Grab | Strike | Very short range; catches a guarding target and throws it | 0.25 / 0.1 / 0.6 | Dodge beats grab |
| Interrupt | Strike | If it hits a target during its windup: cancel the cast, silence 1 s (PvP 0.6 s) | 0.2 / 0.1 / 0.4 | Do not cast in its range |
| Seal | Strike | Hit target cannot dash or blink for 2 s | 0.3 / 0.1 / 0.4 | Keep distance |
| Pillar | Burst | Telegraphed point eruption | 0.8 / 0.1 / 0.4 | Leave the circle |
| Implode | Burst | Pulls in, then pops | 0.6 / 0.4 / 0.4 | Dodge out during the pull |
| Wave | Burst | Ring that expands along the ground to 20 studs | 0.5 / 1.0 / 0.5 | **Jump over it** |
| Line | Burst | Eruption that travels forward along the ground | 0.5 / 0.6 / 0.5 | Step sideways |
| Mark | Burst | Marks a target; it detonates after a delay | 0.3 / 1.0 delay / 0.3 | Dodge at the right moment |
| Nova | Burst | Self-centred pulse | 0.4 / 0.1 / 0.4 | Range |
| Silence | Burst | Hit targets cannot cast for 1 s (PvP 0.6 s) | 0.8 / 0.1 / 0.6 | Leave the circle |
| Zone | Field | Static area | 0.4 / life / 0.3 | Do not stand in it |
| Hazard line | Field | A 14-stud line on the ground | 0.4 / life / 0.3 | Go around |
| Storm | Field | Moving area that drifts toward the aim point | 0.5 / life / 0.4 | Outwalk it |
| Aura | Field/Guard | Area that follows the caster | 0.3 / 4 s / 0.3 | Keep distance |
| Cloud | Field | Blocks targeting and vision through it | 0.4 / life / 0.3 | Fight outside, Wind clears it |
| Cage | Field | Ring wall; enemies inside cannot walk out for 1.5 s | 0.7 / 1.5 / 0.5 | Leave before it closes, break a segment |
| Dash | Dash | Ground travel, 14 studs | 0.1 / 0.25 / 0.3 | – |
| Steer | Dash | 1.2 s surf you can turn | 0.15 / 1.2 / 0.3 | Hit the surfer (no i-frames) |
| Charges | Dash | Very short dash, 2 charges | 0.05 / 0.15 / 0.2 | Tiny distance each |
| Blink | Dash | Instant teleport; a spark shows at both ends | 0.25 / 0 / 0.35 | Watch the exit spark |
| Swap | Dash | Recast swaps places with the marked target | 0.2 / 0 / 0.4 | Clear the mark (dodge cleanses it) |
| Grapple | Dash | Pull yourself to your own anchor point | 0.15 / 0.4 / 0.3 | Hit the anchor point |
| Leap | Dash | Arcing jump to a point, hit on landing | 0.25 / 0.6 / 0.4 | Leave the landing circle |
| Air | Dash | Launch up and forward; airborne 1.5 s | 0.15 / 1.5 / 0.3 | Anti-air (lift/slam) |
| Phase step | Dash | Passes through enemies; ignores projectiles while moving | 0.15 / 0.3 / 0.4 | Hit the end point |
| Recall | Trap | Recast returns you to the anchor | – | Camp the anchor |
| Parry | Guard | 0.35 s window: negates one hit and ripostes; a miss leaves 1.0 s recovery | 0.05 / 0.35 / 1.0 | Wait it out, then punish |
| Hold block | Guard | Hold: 60% less frontal damage, walk at 50%; Grab breaks it | – / hold / 0.3 | Grab, go behind |
| Reflect | Guard | 0.5 s: projectiles bounce back | 0.05 / 0.5 / 0.8 | Do not shoot into it |
| Absorb | Guard | Stores 2 s of damage, then releases it as a burst | 0.1 / 2 / 0.4 | Stop attacking, back away |
| Armor | Guard | 3 s: no stagger or knockback, 30% less damage, walk at 70% | 0.2 / 3 / 0.3 | Kite it, use status |
| Dome | Guard/Wall | Bubble that blocks projectiles for everyone inside | 0.4 / 3 / 0.4 | Walk inside |
| Wall | Wall | Barrier with HP | 0.4 / life / 0.3 | Go around, break it |
| Clone | Summon | Copies your next casts at 30% power for 4 s | 0.3 / 4 / 0.3 | Kill the clone |
| Minion, Turret, Decoy, Healer | Summon | As now | – | Kill it |
| Mine, Snare, Tether | Trap | As now; Tether keeps the victim within 10 studs of the trap for 2 s | – | Spot it, dodge through |

## 4. Domain roles

Each domain gets one PvP identity, so mono and mixed builds feel different.

| Group | Domain | Identity |
|---|---|---|
| Elemental | Fire | Pressure and area denial |
| | Water | Displacement and sustain |
| | Frost | Lockdown and precision |
| | Lightning | Speed and chains |
| | Earth | Armor and terrain |
| | Wind | Air mobility and knockback lines |
| | Nature | Roots, hooks and growth |
| | Metal | Magnetism and armor-break combos |
| Mystic | Light | Reveal, beams and protection |
| | Shadow | Stealth and backstabs |
| | Blood | Drain at a cost of your own HP |
| | Poison | Attrition and spread |
| | Spirit | Support and phasing |
| | Undead | Minions |
| | Beast | Pursuit and target marking |
| | Mind | Interrupts and counters |
| Arcane | Force | Knockback combos |
| | Gravity | Pull and air control |
| | Space | Teleports and swaps |
| | Time | Delays, rewinds and echoes |
| | Sound | Silence and area interrupts |
| | Illusion | Feints and decoys |
| | Rune | Traps and detonations |
| | Construct | Turrets and walls |

## 5. All 144 techniques

Columns: rank, name, mechanic (frame), new behaviour, combo role (sets a status / triggers a reaction), changed vs the PDF. `Move` marks a movement technique (max 2 per loadout).

### Fire: pressure and area denial
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Ember Bolt | Volley | 3 embers in a fan; all 3 hit at point-blank range | sets Scorch; triggers R01, R04, R06 | was a single bolt |
| 1 | Flame Sweep | Sweep | Short cone; leaves embers on the ground for 1.5 s | sets Scorch | adds ground embers |
| 2 | Cinder Field | Hazard line | A 14-stud wall of fire; crossing it scorches | sets Scorch; R05 with Wind | was a circle |
| 2 | Blazing Step | Fuse `Move` | Dash and lay a burning fuse; recast within 2 s to detonate the whole line | sets Scorch | fuse (section 8) |
| 3 | Inferno Pillar | Pillar | 0.9 s telegraph, then a pillar that launches enemies | sets Scorch, Lifted (R16 setup) | launch instead of stagger |
| 3 | Ember Mantle | Aura | Flame aura for 4 s; burns nearby enemies and melee attackers | sets Scorch | aura instead of a shield |

### Water: displacement and sustain
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Tidal Shot | Bolt (wide) | Slow, wide wave projectile with a small push | sets Wet | wide and slow |
| 1 | Wavebreak | Sweep | Broad push 8 studs | sets Wet | kept |
| 2 | Rain Circle | Zone | Wets enemies, douses fire; allies inside regenerate | sets Wet; R09, R14, R20 | adds ally regen |
| 2 | Current Ride | Steer `Move` | 1.2 s surf you can steer; wets on contact | sets Wet | steerable |
| 3 | Undertow | Implode | Pulls toward a point, then splashes | sets Wet | kept |
| 3 | Restoring Spring | Heal | Heal pulse; also removes Scorch from allies | – | adds cleanse of burning |

### Frost: lockdown and precision
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Ice Needle | Lance | Hold to charge; full charge pierces | sets Chill; R03 with Wet | charge |
| 1 | Frost Ring | Nova | Chilling pulse around you | sets Chill | kept |
| 2 | Glacier Wall | Wall | Ice wall; breaks into shards with Force (R08), melts with Fire (R10) | construct | kept |
| 2 | Skater's Path | Dash `Move` | Slide on an ice lane; allies on the lane move faster | sets Chill | ally speed on lane |
| 3 | Winter Prison | Cage | Ice ring: enemies inside cannot walk out for 1.5 s; Wet inside freezes | sets Chill, Frozen | cage instead of a slow field |
| 3 | Crystal Ward | Reflect | 0.5 s: projectiles bounce back as ice | sets Chill | reflect instead of a shield |

### Lightning: speed and chains
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Spark Lance | Bolt | Fastest projectile in the game, lower damage | sets Charged; R02, R11 | speed identity |
| 1 | Arc Palm | Sweep | Close hit that arcs to 1 more enemy | sets Charged | adds arc |
| 2 | Storm Node | Turret trap | Node zaps the nearest enemy every second | sets Charged | kept |
| 2 | Flashstep | Charges `Move` | Two very short, fast dashes | sets Charged | 2 charges |
| 3 | Chain Tempest | Ricochet | Bolt that chains through up to 3 enemies | triggers R02, R11, R16 | was a burst |
| 3 | Static Aegis | Absorb | Stores 2 s of damage, then discharges it around you | sets Charged | absorb-release |

### Earth: armor and terrain
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Stone Dart | Bolt (heavy) | Slow, heavy stone; stagger | sets Fractured; R07 with Frozen | slower, heavier |
| 1 | Tectonic Fist | Charge | Hold to power up; super armor while charging | sets Fractured; R12 setup | charge |
| 2 | Rampart | Wall | Wall rises under the target point and launches anyone on it | construct; Lifted | adds launch |
| 2 | Fault Line | Line | Crack runs 18 studs forward and slows | sets Fractured; R14 with Water | travelling line |
| 3 | Seismic Crown | Wave | Ground ring expands to 20 studs; **jump over it** | sets Fractured | jumpable wave |
| 3 | Stone Carapace | Armor | 3 s no stagger, 30% less damage, slower | – | armor instead of a shield |

### Wind: air mobility and knockback lines
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Gale Dart | Boomerang | Wind blade flies out and back | triggers R05, R17 | boomerang |
| 1 | Rising Gust | Launcher | Uppercut that lifts | sets Lifted (R16) | kept |
| 2 | Tailwind | Haste | Speed for you and allies in a cone | – | includes self |
| 2 | Cyclone | Storm | Tornado drifts toward the aim point and pulls light enemies | triggers R05 | moving |
| 3 | Skystride | Air `Move` | Launch up and forward; airborne 1.5 s | Lifted on contact | air mobility |
| 3 | Pressure Break | Line push | 20-stud wind corridor pushes enemies away and clears clouds | triggers R18 | was a ring like Repulsion Ring |

### Nature: roots, hooks and growth
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Thorn Seed | Bolt | Brief root on hit (PvP 0.3 s) | sets Entangled; R06, R19 | the only rooting bolt |
| 1 | Vine Lash | Hook | Vine pulls the first enemy to you | sets Entangled | hook |
| 2 | Briar Patch | Zone | Slows and entangles; grows with Water (R20) | sets Entangled | kept |
| 2 | Blooming Mend | Healer summon | Flower that heals allies near it for 6 s | – | heal over time at a spot |
| 3 | Grove Guardian | Turret | Plant sentry firing Thorn Seeds | sets Entangled | kept |
| 3 | Worldroot Gate | Wall | Root wall that grabs enemies touching it | sets Entangled | kept |

### Metal: magnetism and armor-break
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Iron Shard | Ricochet | Shard bounces between up to 3 enemies | sets Conductive; R11 | ricochet |
| 1 | Steel Rend | Combo | 3-hit chain; the 3rd hit breaks guard | sets Conductive | combo |
| 2 | Magnet Anchor | Grapple `Move` | Throw an anchor; recast to pull yourself to it, dragging enemies near it | – | grapple |
| 2 | Alloy Plate | Hold block | Hold to block 60% frontal damage | – | hold block |
| 3 | Rail Burst | Line | 0.6 s aim line, then a 40-stud rail that pierces everything | sets Conductive | sniper line |
| 3 | Iron Sentinel | Ranged minion | As now | sets Conductive | kept |

### Light: reveal, beams and protection
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Sunray | Channel beam | 1.2 s beam; you walk slowly | sets Radiant; R21, R22 | channel |
| 1 | Luminous Edge | Sweep | Slash that blinds (white screen flash on the victim, 0.4 s) and reveals | reveal | adds blind |
| 2 | Beacon | Zone | Reveals and marks Radiant | sets Radiant | kept |
| 2 | Mercy Pulse | Heal | Heal plus cleanse | R23 with Blessing | kept |
| 3 | Prism Guard | Dome | Bubble blocks projectiles for all allies inside, 3 s | – | team dome |
| 3 | Dawnfall | Pillar | Light from the sky; bonus vs decoys, reveals | triggers R22 | kept |

### Shadow: stealth and backstabs
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Shade Bolt | Orb | Slow homing orb | sets Umbral; R21, R24 | homing |
| 1 | Night Cut | Lunge | Lunge; +30% from behind | triggers R34 | adds lunge |
| 2 | Veil Step | Dash `Move` | Dash, hidden for 1.5 s after | – | kept |
| 2 | Smoke Cloak | Cloud | Blocks targeting through it | cloud; R18 | kept |
| 3 | Umbral Snare | Tether trap | First enemy is tethered within 10 studs for 2 s | sets Umbral | tether |
| 3 | Midnight Echo | Mark | Marks a target; 1 s later a shadow strikes from behind | sets Umbral | kept, from behind |

### Blood: drain at a cost
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Crimson Dart | Bolt | Costs 4% of your HP instead of energy; deals 25% more | sets Sanguine; R25, R26 | HP cost |
| 1 | Siphon Strike | Sweep | Lifesteal | – | kept |
| 2 | Pulse Pool | Zone | Enemies inside are marked and drained to you | sets Sanguine | adds drain |
| 2 | Blood Thread | Tether | On an ally: share healing. On an enemy: drain while within 15 studs (walk away to break) | sets Sanguine | enemy tether added |
| 3 | Scarlet Reversal | Absorb | Stores 2 s of damage, then releases it as a Sanguine burst | sets Sanguine | absorb |
| 3 | Crimson Harvest | Nova | Consumes your Sanguine marks for a capped heal and hit | consumes Sanguine | kept |

### Poison: attrition and spread
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Venom Needle | Bolt | Toxin stacks up to 3 | sets Toxin; R19, R26 | stacking |
| 1 | Toxic Cut | Spin | 360° toxic slash | sets Toxin | spin |
| 2 | Miasma | Cloud | Poison cloud that grows over 4 s | cloud; R17 with Wind | grows |
| 2 | Alchemist Flask | Lob | Thrown flask leaves an Oilcoat puddle | sets Oilcoat; R04 | lob |
| 3 | Antidote Ward | Cleanse | Cleanse plus brief toxin resistance | – | kept |
| 3 | Plague Bloom | Implode | Burst on a Toxin target spreads Toxin to 2 others | spreads Toxin | kept |

### Spirit: support and phasing
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Soul Dart | Phase | Passes through walls and shields | sets Soulmarked; R25, R27 | ignores walls |
| 1 | Spirit Touch | Sweep | Steals 10 energy from the target | sets Soulmarked | energy steal |
| 2 | Ancestor's Blessing | Heal | Heal plus Blessing | sets Blessing (R23) | kept |
| 2 | Spectral Step | Phase step `Move` | Pass through enemies; projectiles miss you while moving | sets Soulmarked | adds projectile immunity |
| 3 | Guardian Wisp | Shield summon | As now | – | kept |
| 3 | Soul Chorus | Nova | Marks enemies, heals allies | sets Soulmarked | kept |

### Undead: minions
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Bone Dart | Bolt (split) | Splits into 3 shards behind the first target | sets Gravebound; R27 | split |
| 1 | Raise Skeleton | Minion | As now | sets Gravebound | kept |
| 2 | Grave Ring | Zone | Slows; your minions inside hit harder | sets Gravebound | minion buff |
| 2 | Bone Barricade | Wall | Spiked bone wall; touching it hurts | construct; R08 | adds spikes |
| 3 | Grave Captain | Elite minion | As now (2 slots) | – | kept |
| 3 | Last Stand | Guard | For 3 s you cannot drop below 1 HP; minions get stagger resistance | – | death-defy |

### Beast: pursuit and marks
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Fang Rush | Lunge | Lunge strike; marks Hunted | sets Hunted; R29, R30 | lunge |
| 1 | Scent Dart | Bolt | Reveals the target for 4 s, even through stealth | sets Hunted | longer reveal |
| 2 | Pack Call | Minion | Wolf that hunts Hunted targets | – | kept |
| 2 | Predator Leap | Leap `Move` | Leap to a point; range +50% toward a Hunted target | – | Hunted range bonus |
| 3 | Territorial Howl | Nova | Enemies flee briefly (NPCs) or are slowed 20% (PvP); allies get stamina | sets Hunted | fear |
| 3 | Apex Pounce | Leap slam | Telegraphed pounce; bonus vs Hunted | – | kept |

### Mind: interrupts and counters
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Thought Spike | Bolt | A hit during the target's windup interrupts it | sets Disoriented; R24, R33 | interrupt on hit |
| 1 | Focus Break | Interrupt | Interrupt plus a 1 s silence (PvP 0.6 s) | sets Disoriented | real interrupt |
| 2 | Mind Link | Haste | Faster casting for one ally | – | kept |
| 2 | Confusion Field | Zone | Confuses NPCs; in PvP, enemies' target lock breaks | sets Disoriented | PvP effect |
| 3 | Premonition | Parry | 0.35 s window: negate the hit, riposte, and you appear behind the attacker | sets Disoriented | parry |
| 3 | Psyche Break | Nova | Big stagger vs Disoriented | triggers R33 | kept |

### Force: knockback combos
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Kinetic Shot | Bolt | Knockback bolt | sets Impact; R07, R12, R16 | kept |
| 1 | Hammer Palm | Sweep | Knockback 6; slamming a target into a wall staggers it | sets Impact | wall slam |
| 2 | Repulsion Ring | Nova | Push everyone away | sets Impact | kept |
| 2 | Momentum Dash | Dash `Move` | Bulldoze: carries the first enemy hit along | sets Impact | carry |
| 3 | Vector Wall | Wall | Projectiles that hit it bounce back | construct; R08 | reflect wall |
| 3 | Cataclysm | Charge | Hold up to 1.5 s for a bigger slam | sets Impact | charge |

### Gravity: pull and air control
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Mass Bolt | Bolt | Weighted: the target cannot jump for 2 s | sets Weighted; R31 | no-jump |
| 1 | Gravity Palm | Grab | Grab and slam to the ground; beats blocks | sets Weighted | grab |
| 2 | Gravity Well | Zone | Pull field | sets Weighted | kept |
| 2 | Lightfall | Air `Move` | Float up for 1 s, then crash down at a point | – | float-slam |
| 3 | Orbit Guard | Guard | 3 orbiting stones each block one projectile | – | blocks 3 |
| 3 | Singularity | Implode | Pull then burst | sets Weighted; R31 | kept |

### Space: teleports and swaps
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Rift Dart | Swap `Move` | Marks the hit target; recast within 3 s to swap places | sets Riftmarked; R31, R32 | swap |
| 1 | Spatial Cut | Sweep (long) | Thin cut with 12-stud reach | sets Riftmarked | kept |
| 2 | Blink | Blink `Move` | Teleport to a clear point | – | kept |
| 2 | Paired Gates | Gates | As now | R28 | kept |
| 3 | Pocket Ward | Absorb | Swallows one projectile, recast fires it back | – | re-fire |
| 3 | Rift Collapse | Mark | Delayed area impact | sets Riftmarked | kept |

### Time: delays, rewinds and echoes
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Delay Dart | Bolt | Stasis: the target's next cast has +0.3 s windup | sets Stasis; R32 | slows casting |
| 1 | Tick Strike | Sweep | Hit plus a delayed follow-up | sets Stasis | kept |
| 2 | Haste Pulse | Haste | Allies move and regain energy faster | – | kept |
| 2 | Time Anchor | Recall `Move` | Recast returns you to the anchor | – | kept |
| 3 | Still Field | Zone | Slows enemies and enemy projectiles inside | sets Stasis | slows projectiles |
| 3 | Afterimage | Clone | Your afterimage repeats your next technique 1 s later at 50% power | – | echo clone |

### Sound: silence and area interrupts
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Echo Bolt | Ricochet (walls) | Bounces off walls up to 2 times | sets Resonant; R30, R33 | wall bounce |
| 1 | Bass Strike | Sweep | Cone shockwave with stagger | sets Resonant | kept |
| 2 | Harmony | Haste | Stamina and Harmony for allies | sets Harmony | kept |
| 2 | Resonance Zone | Zone | Pulses Resonant | sets Resonant | kept |
| 3 | Sonic Screen | Wall | Absorbs 4 projectiles | – | kept |
| 3 | Crescendo | Silence | 0.8 s telegraph; hit enemies cannot cast for 1 s (PvP 0.6 s) | sets Resonant | silence |

### Illusion: feints and decoys
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Mirage Dart | Feint | A real and a fake projectile | sets Glamoured; R22, R34 | feint |
| 1 | False Edge | Sweep (feint) | Shows a strike tell, real hit 0.25 s later | sets Glamoured | feint timing |
| 2 | Decoy | Decoy | As now; in PvP it copies your name and look | – | PvP decoy |
| 2 | Mirror Step | Dash `Move` | Dash, leave a decoy, hidden 0.5 s | – | kept |
| 3 | Hall of Mirrors | Zone | Decoys in a zone | sets Glamoured | kept |
| 3 | False Horizon | Clone | A mirror clone copies your casts at 30% power for 4 s | – | clone |

### Rune: traps and detonations
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Glyph Bolt | Bolt | Inscribed; any other domain's hit detonates it (R35) | sets Inscribed | kept |
| 1 | Seal Strike | Seal | Target cannot dash or blink for 2 s | sets Inscribed | anti-mobility |
| 2 | Ward Glyph | Shield | Reinforce a shield or construct | R13 | kept |
| 2 | Trigger Sigil | Mine | Invisible to enemies beyond 6 studs | sets Inscribed | stealth mine |
| 3 | Rune Lattice | Wall | Marks enemies touching it | sets Inscribed | kept |
| 3 | Grand Inscription | Zone | When it ends, every Inscribed enemy inside detonates | consumes Inscribed | finale detonation |

### Construct: turrets and walls
| R | Technique | Mechanic | Behaviour | Combo | Change |
|---|---|---|---|---|---|
| 1 | Arcane Rivet | Burst-fire | 3 quick rivets in a line | sets Anchored; R36 | burst-fire |
| 1 | Mechanic's Hammer | Sweep | Hit, or repair your construct | R15 | kept |
| 2 | Sentry | Turret | As now | – | kept |
| 2 | Tripwire | Snare | Line trap roots | sets Anchored | kept |
| 3 | Mobile Bulwark | Wall | Wall that follows you | construct | kept |
| 3 | Assembly Drone | Healer summon | Repairs constructs | R15 | kept |

## 6. Coverage check

- Every domain sets at least one status and can trigger at least one reaction (R35 lets any non-Rune hit detonate Inscribed; Rune triggers R13). Unchanged from the GDD.
- Mechanic spread: no mechanic is used by more than 5 domains except plain Bolt, Sweep, Zone and Wall. Every PvP tool exists in at least one domain: parry (Mind), hold block (Metal), reflect (Frost, Force wall), absorb (Lightning, Blood, Space), armor (Earth), grab (Gravity), interrupt and silence (Mind, Sound), anti-mobility (Rune), swap (Space), grapple (Metal), blink (Space), air (Wind, Gravity), clone (Time, Illusion), jumpable wave (Earth), channel beam (Light), homing (Shadow), feint (Illusion), lob (Poison).
- Movement: 15 techniques tagged `Move`, spread over 14 domains (Space has 2). With the 2-per-loadout limit, a player picks their escapes.

## 7. Class bonuses (Resonance)

Counted from the 4 equipped techniques. All bonuses stay under the existing clamps (outgoing bonus max +35%, cooldown floor 65%).

**Domain resonance**: 2 techniques from one domain = **Attuned**. 3-4 = **Devoted** (Attuned plus a perk).

| Domain | Attuned (2) | Devoted perk (3+) |
|---|---|---|
| Fire | Scorch lasts +2 s | Takedowns on Scorched enemies spread Scorch to 2 nearby |
| Water | Push and pull +25% | Wet allies regenerate 1% HP/s |
| Frost | Chill slows 5% more | Freeze lasts +0.3 s (PvE only) |
| Lightning | Bolts fly 20% faster | Charged enemies take +10% from chains |
| Earth | +20% stagger | Armor and walls +20% HP |
| Wind | Dash cooldowns -10% | Airborne: +10% damage |
| Nature | Roots +0.1 s | Your heals plant a small regen patch |
| Metal | Conductive lasts +2 s | Guard breaks last +0.5 s |
| Light | Reveal lasts +1 s | Heals give a small shield |
| Shadow | Rear hits +10% | 0.5 s stealth after a takedown |
| Blood | Lifesteal +20% (cap kept) | HP costs -25% |
| Poison | Toxin ticks +15% | Toxin spreads on takedown |
| Spirit | Marks last +1 s | Phase effects +0.2 s |
| Undead | Minions +15% HP | +1 summon slot |
| Beast | Hunted lasts +2 s | +10% speed toward Hunted targets |
| Mind | Interrupt silence +0.2 s | Parry window +0.1 s |
| Force | Knockback +20% | Wall slams stagger more |
| Gravity | Pulls +20% | Weighted also slows 10% |
| Space | Teleport range +15% | Swap recast window +1 s |
| Time | Delayed hits +10% | Recall also restores 10% energy |
| Sound | Stagger +10% | Silence +0.2 s |
| Illusion | Decoys last +2 s | First hit from stealth or a decoy swap +15% |
| Rune | Inscribed lasts +2 s | Detonations +15% |
| Construct | Constructs +20% HP | Turrets fire 15% faster |

**Group resonance** (Elemental, Mystic, Arcane): 3 techniques from one group = **Harmonised**. 4 = **Pure** (x1.5).

| Group | Harmonised (3) | Pure (4) |
|---|---|---|
| Elemental | Reactions you trigger deal +10% | +15%, statuses last +1 s |
| Mystic | Heals, shields and drains +10% | +15%, marks last +1 s |
| Arcane | Summons, traps, walls and fields last +20% | +30%, their cooldowns -10% |

**Mixed builds** (4 different domains, no Attuned): **Convergence**: the first reaction per cast deals +10%, and you see your loadout's combos highlighted. Mixed stays strong through reactions, pure builds get consistency: neither hard-counters the other.

## 8. What the build changes

- Data: `Techniques.luau` gets `mechanic`, `windup`, `recovery`, `move` and `counteredBy` per technique; `TechniqueOptions.luau` new keys; a spec checks every technique has a tell, a counter, and the 2-`Move` loadout rule.
- Engine: new mechanic handlers in `Combat/FrameRunner.luau` (charge input needs a `Combat.Release` remote for hold-to-charge, checked server-side), `Projectiles.luau` (arc, boomerang, ricochet, homing, phase, split, feint), `Entities.luau` (cage, hazard line, storm, aura, dome, tether, clone), `Status.luau` (silence, no-jump, no-dash, blind, interrupt).
- `Combat.SetSlot` refuses a third `Move` technique.
- New `src/shared/Abilities/Resonance.luau` (tables above) and a provider hook.
- VFX: each mechanic gets its own shape on top of the domain look.

## 8. Dash techniques must beat the Shift dodge (user, 2026-12-08)

The Shift dodge is free (stamina only): 12 studs in 0.25 s with i-frames. A movement technique that is only "a 14-stud dash plus a rider" is a worse dodge that costs a slot, so each one gets one job the dodge cannot do, in its class's style. Fire is built now; the others are redesigned in their domain's VFX pass, and each idea below is kept for that pass.

| Technique | Now | New job | Idea | Counterplay |
|---|---|---|---|---|
| Fire: Blazing Step | dash + burning trail | **set-up and detonate** (area pressure) | **Fuse Run**: dash, hitting what you pass through, and leave a glowing fuse along the path. Recast within 2 s and the fuse erupts in a chain of blasts from start to end. Dash in, Shift out, set it off. | The fuse glows for everyone: step off the line before the recast. |
| Frost: Skater's Path | dash + ally speed lane | **peel and control** | **Black Ice**: slide on a frozen lane that lasts 3 s. Enemies who step on it skid along it out of control and are Chilled; allies on it move faster. | Jump over or walk around the lane; it is clearly drawn. |
| Shadow: Veil Step | dash + 1.5 s hidden | **flank** | **Shadow Meld**: sink into your shadow for 0.8 s, untargetable and faster, able to pass under enemies. Surface behind an enemy and your next hit is a backstab. | The shadow puddle is visible on the ground; hit the exit point. |
| Force: Momentum Dash | dash + carry first enemy | **hit and run** | **Kinetic Rebound**: dash; the first enemy you hit is blasted away and you bounce back the way you came. Bouncing off a wall instead lets you recast within 1 s to rush again (pinball). | Stay out of its line; a missed rebound leaves you open. |
| Illusion: Mirror Step | dash + decoy + 0.5 s hidden | **misdirection** | **Mirror Scatter**: you and two identical copies dash out in a fan; the copies keep running for 1.5 s. A copy that is hit bursts in a dazzling flash (Glamoured). | Read which one casts or takes damage; area hits find you. |

