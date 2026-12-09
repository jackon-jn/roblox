# Phase 2 plan: the open map as one fallen ancient kingdom (draft for lead, not built)

Principles only from the research notes: decay gradient, one stone palette, one landmark per region visible from afar, roads that frame it, fewer denser points of interest. Nothing copied: no named shapes or landmarks, no giant tree. Region names and bounds stay exactly #108's R.BIOMES (Heartland, Desert, Jungle, Coast, Peaks); weather's markers need no change.

## Shared rules
- Stone: one CastleStone family (pale weathered, (168,163,148) lit) and one CliffRock family (cool grey-brown (120,112,100)) from the castle atlas. Every region reuses the same ruin kit; only tint (BrickColor/Color on the part), moss/sand/snow overlay parts and placement change.
- Decay D runs 0 to 1 with distance from the plaza along each road: D0 = repaired (plaza, castle forecourt), D0.4 = weathered, intact shells, D0.7 = broken tops and collapsed runs, D1 = stumps, rubble, buried. Kit variant by D: WallRun_Intact (D<0.3), Broken (0.3-0.7), Collapsed (>0.7); gate posts and arches: intact, one-pillar, fallen.
- Roads: curved, from each plaza exit, #108 routes unchanged. A set piece every 120-200 studs on alternating sides; the region landmark framed at the exit's view end (the road bends so it appears in the exit arch).
- Terrain: Terrain:SetMaterialColor map-wide, then per-region material choice for ground; dirt aprons around every placed ruin, no clean seams. Grass decoration stays off crests.
- Budget per region: at most 250 parts + 40 kit meshes, at most 2 lights near the landmark; far landmarks as SLIM LOD models. Counts reported at the region's G3.

## Terrain colours (Terrain:SetMaterialColor, dusk-gold baseline already approved)
Grass (110,125,70) · LeafyGrass (96,112,64) · Ground (116,98,72) · Rock (120,112,100) · Slate (92,90,88) · Sand (190,170,120) · Mud (92,80,62) · Sandstone (176,150,110) · Limestone (170,164,150) · Snow (225,228,232). Regions pick which materials dominate; the colours stay map-wide so seams never clash.

## Regions
| Region | Identity (one line) | Ground palette | Decay along the road | Landmark silhouettes (on #108 roads) | Ruin kit placement |
|---|---|---|---|---|---|
| Heartland (0,0) | The repaired kingdom core: warm, safe, the castle spur above the plaza. | Grass and Ground, dirt aprons, Limestone outcrops | D0 near plaza to D0.4 at the region edge | Castle spur and spire (built); a toppled bridge arch over the Forest road ~250 studs out | Gate posts at every exit, a broken wall run along the field edges, a collapsed milestone pillar every 150 studs |
| Desert (1536,-512) | Wind-buried sun kingdom: sand over pale stone, long shadows. | Sand, Sandstone, Limestone, Rock | D0.4 at the border to D1 at Sunspire | #108 Sunspire (1280,880) as the far beacon; a half-buried colonnade of leaning pillars 1 per 160 studs (silhouette: row of broken columns) | Pillars and arches 30-60% sunk in sand (shift Y down), wall stumps, sand overlay parts on the lee side |
| Jungle (512,1536) | Swallowed shrine road: stone under roots and canopy, damp green light. | LeafyGrass, Mud, Rock, Ground | D0.5 at the border to D0.9 at the Temple | #108 Temple (150,1650) as the far beacon; a toppled statue head or giant broken arch half in the canopy gap | Wall runs with moss and ivy patches (green tint), arches forming a tunnel over the road, collapsed steps |
| Coast (-1536,512) | Salt-bitten harbour kingdom: grey stone, driftwood, cold light off the sea. | Sand, Slate, Rock, Mud | D0.4 at the Saltmarsh arch (now open) to D0.8 at the Lighthouse | #108 Lighthouse (-1800,640) as the far beacon; a broken sea-wall / jetty arch line ~300 studs from the arch | Wall runs along the shore, collapsed quay posts, rock outcrops, weathered grey tint |
| Peaks (-512,-1536) | Frozen high keep: black-grey stone, snow, the oldest ruins. | Rock, Slate, Snow, Ground | D0.6 at the border to D1 at the Crown | #108 Crown (396,-1716) as the far beacon; a broken wall zigzag climbing the pass | Collapsed runs and stumps only, snow caps on ledges, a single standing gate frame framing the Crown |

## Order of work (each region on its own G1 to G3)
1. Map-wide SetMaterialColor + shared kit loaded (needs the castle kit approved).
2. Heartland roads and exit framing (already near the castle).
3. Coast (the west arch is open), then Desert, Jungle, Peaks.
Per region: greybox set pieces first (captures from the exit and the road), then kit meshes, then the AAA reviewer loop.

## Open questions for lead
- Is it OK to place set pieces only within about 600 studs of each road at first, leaving the far interior to a later pass?
- Do #108's four exits already exist as terrain roads (Test shows only the plaza exits so far), or must I carve them?
