"""Builds the anime-style VFX meshes (shockwave rings, slash crescent, flame twister, spike, cone blast, dome)
and exports each one for Roblox, with preview renders.

Run headless from the repo root:
  /Applications/Blender.app/Contents/MacOS/Blender -b --python art/vfx/meshes.py

Writes art/vfx/meshes/<name>.fbx, art/vfx/meshes/previews/<name>.png and previews/all.png, then re-imports
every FBX, checks it (triangles, closed surface, UVs inside 0..1) and prints the table used in meshes/README.md.

How the meshes are made: each one is a grid of points (rows = V, columns = U), so the UVs come for free:
U runs around (or across), V runs along the height or length. Thin open shells get a real wall thickness
(Solidify), because Roblox MeshParts draw one side of a face only. Every mesh ends up a closed surface.

Space: Blender is Z up. The export is the same as art/demon/build.py, where Roblox (x, y, z) = Blender (-x, z, y).
So Blender +Z is Roblox up (+Y) and Blender +Y is Roblox +Z (Roblox "forward" is -Z, so Blender -Y).
The largest side of every mesh is about 1; game code sets the real size.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "meshes")
PREVIEWS = os.path.join(OUT, "previews")
MAX_TRIS = 1500  # hard limit from the brief; the target is 600
TAU = 2 * math.pi


# ---------------------------------------------------------------- helpers
def grid_mesh(name, rows, thickness=0.0, flat=False, centre=True):
    """Make an object from a grid of points: rows[v][u] is a Vector. UV = (u, v) scaled to 0..1.
    Points at the same place are welded, so a row repeated at one point makes a sharp tip, and a first
    column equal to the last one closes a tube. thickness > 0 turns an open sheet into a thin closed wall."""
    nv, nu = len(rows), len(rows[0])
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    verts = [[bm.verts.new(p) for p in row] for row in rows]
    for v in range(nv - 1):
        for u in range(nu - 1):
            corners = [(v, u), (v, u + 1), (v + 1, u + 1), (v + 1, u)]
            face = bm.faces.new([verts[a][b] for a, b in corners])
            for loop, (a, b) in zip(face.loops, corners):
                loop[uv].uv = (b / (nu - 1), a / (nv - 1))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)

    if thickness:
        mod = ob.modifiers.new("wall", "SOLIDIFY")
        mod.thickness, mod.offset, mod.use_even_offset = thickness, 0.0, True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=mod.name)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # every mesh is closed, so "outside" is well defined
    if centre:
        lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
        hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
        bmesh.ops.translate(bm, verts=bm.verts, vec=-(lo + hi) / 2)
    bm.to_mesh(me)
    bm.free()

    for p in me.polygons:
        p.use_smooth = not flat
    if not flat:
        me.set_sharp_from_angle(angle=math.radians(40))  # keeps rims and blade edges crisp
    return ob


def ring(radius, z, n, phase=0.0):
    """n + 1 points on a circle (the last equals the first, which closes the tube and gives the UV seam)."""
    return [Vector((radius * math.cos(phase + TAU * u / n), radius * math.sin(phase + TAU * u / n), z)) for u in range(n + 1)]


# ---------------------------------------------------------------- the meshes
def shock_ring():
    """Ground shockwave wall: a short band, height 0.25 of the diameter, top edge flared outward."""
    profile = [(0.43, -0.125), (0.44, -0.04), (0.46, 0.06), (0.50, 0.125)]  # (radius, z), bottom to top
    return grid_mesh("shock_ring", [ring(r, z, 32) for r, z in profile], thickness=0.012)


def shock_ring_tilted():
    """Flat halo ring for mid-air shock rings: knife-sharp inner edge, slightly thicker outer edge."""
    section = [(0.34, 0.0), (0.50, 0.022), (0.50, -0.022), (0.34, 0.0)]  # wedge cross-section, closed
    return grid_mesh("shock_ring_tilted", [ring(r, z, 32) for r, z in section])


def crescent():
    """Slash crescent: 150 degrees of arc, widest in the middle, sharp points at both ends, slightly cupped.
    It lies flat (Roblox XZ plane) and bulges toward Blender -Y = Roblox -Z (forward)."""
    n, half_arc, r_out, width, thick = 18, math.radians(75), 0.5, 0.2, 0.022
    columns = []
    for i in range(n + 1):
        s = -1 + 2 * i / n  # -1 .. 1 along the arc
        a = -math.pi / 2 + s * half_arc
        k = math.cos(s * math.pi / 2) ** 0.8  # 1 in the middle, 0 at the tips
        lift = 0.09 * s * s  # the tips curl up: the cup

        def at(r, z):
            return Vector((r * math.cos(a), r * math.sin(a), z + lift))

        w, t = width * k, thick * k
        # diamond cross-section: outer edge, top ridge, inner edge (raised a little), bottom ridge, outer edge
        columns.append([at(r_out, 0), at(r_out - 0.35 * w, t), at(r_out - w, 0.25 * w), at(r_out - 0.35 * w, -t + 0.08 * w), at(r_out, 0)])
    rows = [list(row) for row in zip(*columns)]  # U along the arc, V around the blade section
    return grid_mesh("crescent", rows)


def twister():
    """Flame tornado: 3 ribbons that spiral upward 1.5 turns, narrow at the bottom, wide at the top.
    Height 1, top width about 1/3. Each ribbon has pointed ends. U across the ribbon, V up."""
    n, turns, bands = 20, 1.5, 3
    rows = []
    for band in range(bands):
        strip = []
        for i in range(n + 1):
            v = i / n
            radius = 0.035 + 0.13 * v**1.4
            half_width = math.radians(38) * math.sin(math.pi * v**1.3) ** 0.7  # 0 at both ends, widest above the middle
            mid = TAU * (band / bands + turns * v)
            strip.append([Vector((radius * math.cos(mid + d), radius * math.sin(mid + d), v - 0.5)) for d in (-half_width, 0, half_width)])
        rows.append(strip)
    # the 3 ribbons are separate grids joined into one object, so they share the same UV space
    parts = [grid_mesh("twister", strip, thickness=0.008, centre=False) for strip in rows]
    return join(parts, "twister")


def spike():
    """Jagged eruption spike: 6 uneven sides, bent to one side, sharp tip. Flat shaded, like rock or ice."""
    rnd = random.Random(7)
    sides, height = 6, 1.0
    rows = [[Vector((0, 0, 0))] * (sides + 1)]  # centre of the base: closes the bottom
    for t, base_r in [(0.0, 0.21), (0.28, 0.17), (0.58, 0.115), (0.84, 0.05)]:
        bend = 0.16 * t * t
        twist = rnd.uniform(-0.35, 0.35)
        pts = []
        for u in range(sides):
            a = TAU * u / sides + twist
            r = base_r * rnd.uniform(0.7, 1.3)
            pts.append(Vector((bend + r * math.cos(a), r * math.sin(a), t * height)))
        rows.append(pts + [pts[0]])
    rows.append([Vector((0.2, 0.0, height))] * (sides + 1))  # the tip, off-centre: the bend
    return grid_mesh("spike", rows, flat=True)


def cone_blast():
    """Open horn for cone sweeps and flame breath: apex at the origin, opening along Blender +Y = Roblox +Z,
    ragged rim (long and short flame tongues). NOT centred: the apex stays at the origin."""
    rnd = random.Random(3)
    n, steps = 20, 6
    reach = [(1.0 if u % 2 == 0 else 0.74) + rnd.uniform(-0.05, 0.0) for u in range(n)]
    reach.append(reach[0])
    rows = []
    for i in range(steps + 1):
        v = i / steps
        row = []
        for u in range(n + 1):
            y = 0.8 * v + (reach[u] - 0.8) * v**3  # only the rim is ragged
            r = 0.46 * y**0.75  # horn profile: opens fast, then straightens
            a = TAU * u / n
            row.append(Vector((r * math.cos(a), y, r * math.sin(a))))
        rows.append(row)
    return grid_mesh("cone_blast", rows, thickness=0.012, centre=False)


def dome():
    """Impact dome / barrier flash: half-sphere shell with a rippled (scalloped) rim."""
    n, steps, lobes = 24, 6, 6
    rows = []
    for i in range(steps + 1):
        v = i / steps
        phi = v * math.pi / 2  # 0 at the rim, 90 degrees at the top
        row = []
        for u in range(n + 1):
            a = TAU * u / n
            ripple = math.cos(lobes * a) * (1 - v) ** 2  # fades out above the rim
            r = 0.5 * math.cos(phi) * (1 + 0.05 * ripple)
            row.append(Vector((r * math.cos(a), r * math.sin(a), 0.5 * math.sin(phi) + 0.09 * ripple)))
        rows.append(row)
    return grid_mesh("dome", rows, thickness=0.012)


MESHES = [shock_ring, shock_ring_tilted, crescent, twister, spike, cone_blast, dome]


# ---------------------------------------------------------------- export, check, preview
def join(parts, name):
    for o in bpy.data.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = parts[0].data.name = name
    return parts[0]


def export(ob):
    """Same FBX settings as art/demon/build.py (Roblox imports it with Y up)."""
    for o in bpy.data.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, f"{ob.name}.fbx")
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, apply_scale_options="FBX_SCALE_UNITS", path_mode="COPY",
                             embed_textures=False, add_leaf_bones=False, bake_anim=False, axis_forward="-Y", axis_up="Z")
    return path


def check(path):
    """Re-import the FBX and measure what Roblox will get. Returns (tris, size, centre) in Blender axes."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    assert len(new) == 1 and new[0].type == "MESH", f"{path}: expected one mesh, got {new}"
    ob = new[0]
    me = ob.data
    name = os.path.basename(path)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    pts = [ob.matrix_world @ v.co for v in me.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    bm = bmesh.new()
    bm.from_mesh(me)
    open_edges = sum(1 for e in bm.edges if not e.is_manifold)
    bm.free()
    uvs = [l.uv for l in me.uv_layers.active.data]
    assert tris <= MAX_TRIS, f"{name}: {tris} triangles (max {MAX_TRIS})"
    assert all(len(p.vertices) == 3 for p in me.polygons), f"{name}: not all triangles"
    assert open_edges == 0, f"{name}: {open_edges} open or non-manifold edges (one-sided faces would show in Roblox)"
    assert all(-1e-4 <= c <= 1 + 1e-4 for uv in uvs for c in uv), f"{name}: UVs outside 0..1"
    assert 0.9 <= max(hi - lo) <= 1.1, f"{name}: largest side {max(hi - lo):.3f}, expected about 1"
    bpy.data.objects.remove(ob)
    return tris, hi - lo, (lo + hi) / 2


def setup_render():
    """Workbench: one bright colour, studio light, dark background. Back faces are culled, like in Roblox."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.world = bpy.data.worlds.new("dark")
    scene.world.color = (0.012, 0.012, 0.02)
    shading = scene.display.shading
    shading.light, shading.color_type, shading.single_color = "STUDIO", "SINGLE", (1.0, 0.42, 0.08)
    shading.show_backface_culling = True
    shading.show_cavity = True
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def render(cam, target, ortho_scale, size, name, objects):
    """3/4 view from the front right, a little above. Only `objects` are drawn."""
    scene = bpy.context.scene
    view_from = Vector((0.75, -1.0, 0.62)).normalized()
    cam.location = target + view_from * 10
    cam.rotation_euler = (-view_from).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = ortho_scale
    scene.render.resolution_x, scene.render.resolution_y = size
    for o in bpy.data.objects:
        o.hide_render = o.type == "MESH" and o not in objects
    scene.render.filepath = os.path.join(PREVIEWS, f"{name}.png")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(PREVIEWS, exist_ok=True)
    objects = [build() for build in MESHES]
    stats = [(ob.name, *check(export(ob))) for ob in objects]

    cam = setup_render()
    for ob, (_, _, _, centre) in zip(objects, stats):
        render(cam, centre, 1.5, (700, 700), ob.name, [ob])
    # all.png: the meshes in a row, across the camera's view
    bpy.context.view_layer.update()
    right = cam.matrix_world.col[0].xyz
    step = 1.3
    for i, (ob, (_, _, _, centre)) in enumerate(zip(objects, stats)):
        ob.location = right * step * (i - (len(objects) - 1) / 2) - centre
    width = step * len(objects) + 0.3
    render(cam, Vector((0, 0, 0)), width, (2800, int(2800 * 1.6 / width)), "all", objects)

    # Roblox axes: X = Blender -X (same size), Y (up) = Blender Z, Z = Blender Y
    print("\n| name | triangles | size in Roblox X, Y, Z | centre in Roblox X, Y, Z |\n|---|---|---|---|")
    for name, tris, size, c in stats:
        print(f"| `{name}` | {tris} | {size.x:.3f}, {size.z:.3f}, {size.y:.3f} | {-c.x + 0:.3f}, {c.z + 0:.3f}, {c.y + 0:.3f} |")


main()
