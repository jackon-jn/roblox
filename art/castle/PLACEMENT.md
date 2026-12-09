# Castle kit placement plan (issue 64, phase 1 castle + village)

Axes: a mesh's Studio Size is (Blender x, Blender z, Blender y). The pivot is at the base centre, so `CFrame.new(x, groundY, z)` stands the piece on the ground. Facing (which side is the front) is checked in the first Edit capture, then fixed with one Y rotation per piece.
Plateau top y=75, road ends at the gate (-41, 520). Same SurfaceAppearance (atlas 116851111168376) on every piece. All parts live in `Map.Mortalis.Castle`; ids are in KIT_ASSETS.md.

| Piece (count) | Where (x, z; y = ground) | Replaces (greybox) | Notes |
|---|---|---|---|
| Keep (1, placed) | (-83, 502) | Keep, KeepCrown | Done. Tris 4,052 (hero_prop 3,000): needs lead's sign-off. |
| GateHouse (1) | (-41, 520), y=75, front to +z | GateTowerW/E, GateLintel, GateShut | 60.2 wide x 40.4 high; gate leaf stays shut. |
| WallRun_Intact (3) | Front wall W: (-93, 520) and (-105, 520); back wall (-40, 472) | WallFrontW, WallBack | 24 long each, tiled along the greybox line. |
| WallRun_Broken (3) | Front wall E: (-0, 520), (12, 520); WallWest (-116, 495) rotated 90° | WallFrontE, WallWest | Broken and collapsed runs sit toward the east and west ends. |
| WallRun_Collapsed (2) | (24, 520) end of front wall E; (-116, 478) | WallEast stub | Marks the fallen end of the circuit. |
| TowerIntact (1) | (28, 480), y=75 | TowerE | 52 high. |
| TowerBroken (1) | (-106, 482), y=75 | TowerWStump, TowerWBreak | Replaces the 4 break parts. |
| GatePosts (1) | forecourt entrance (-41, 548), y from road | none (new) | Frames the road before the forecourt; leave 16+ studs clear in the middle. |
| RetainWall_Straight (about 10) | along the S-road outer edge and the east terraces (x 38..118, z 512..580), one per 16 studs | none (new) | Placed on the terrain slope; bottom is sunk 2 studs so it never floats. |
| HouseIntact (4) | village terraces, 4 greybox House spots with the best view of the road | House + HouseRoof | Doors face the terrace path. |
| HouseRuin (7) | the remaining village spots (greybox has 20) | House + HouseRoof | Plus the 7 ruin parts from the earlier build stay for scatter. |

Placement rule: raycast down against Terrain only, set y = hit.Y - 0.3 so no floor gap. Read back every piece's bottom against the ground.

Budget: about 30 mesh pieces at 120-4,052 tris. About 60 greybox parts removed. Shadow-casting lights unchanged.

Checks after placing: part and mesh counts under Castle, bottom-vs-ground table, the 4 fixed cameras (before/after), Play walk with clean console, tag counts unchanged.
