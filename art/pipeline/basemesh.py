"""Stud-scale blockout helpers (1 unit = 1 stud, feet on z=0, model faces -Y). Import from Blender.
`blender -b --python basemesh.py` builds a 3-stud critter blockout into reports/demo_critter.blend (a NEW file)."""
import bpy, bmesh, os
from mathutils import Vector as V

def _new(name, me=None):
    o = bpy.data.objects.new(name, me or bpy.data.meshes.new(name))
    bpy.context.scene.collection.objects.link(o)
    return o

def ellipsoid(name, center, radii):
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
    bmesh.ops.scale(bm, vec=V(radii), verts=bm.verts); bmesh.ops.translate(bm, vec=V(center), verts=bm.verts)
    o = _new(name); bm.to_mesh(o.data); bm.free(); return o

def tapered_limb(name, p0, p1, r0, r1, segs=12):
    """Cone frustum from p0 (radius r0) to p1 (radius r1), flat caps."""
    p0, p1 = V(p0), V(p1); d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r0, radius2=r1, depth=d.length)
    rot = V((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot, verts=bm.verts); bmesh.ops.translate(bm, vec=(p0 + p1) / 2, verts=bm.verts)
    o = _new(name); bm.to_mesh(o.data); bm.free(); return o

def capsule(name, p0, p1, r, segs=12):
    """Cylinder p0..p1 with a hemisphere-ish sphere at each end, joined into one object."""
    parts = [tapered_limb(name + "_c", p0, p1, r, r, segs), ellipsoid(name + "_a", p0, (r,) * 3), ellipsoid(name + "_b", p1, (r,) * 3)]
    return join(parts, name)

def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join(); objs[0].name = name; return objs[0]

def mirror_x(obj):
    """Add a mirror modifier across X (apply with apply_all)."""
    m = obj.modifiers.new("Mirror", 'MIRROR'); m.use_axis[0] = True; m.use_clip = False; return obj

def apply_all(obj):
    """Apply modifiers, then object scale/rotation/location-less transform; smooth shading."""
    bpy.ops.object.select_all(action='DESELECT'); obj.select_set(True); bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers): bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.shade_smooth()
    return obj

def join_remesh(objs, voxel_size=0.08, smooth=2, name="Base"):
    """Join blockout parts, voxel remesh into one organic surface, smooth it (Laplacian-ish via Smooth modifier)."""
    o = join(list(objs), name)
    o.data.remesh_voxel_size = voxel_size
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.voxel_remesh()
    s = o.modifiers.new("Smooth", 'SMOOTH'); s.iterations = smooth * 5; s.factor = 0.8
    apply_all(o)
    dz = min(v.co.z for v in o.data.vertices)  # remesh and smoothing lift the feet; put them back on z = 0
    for v in o.data.vertices:
        v.co.z -= dz
    return o

def demo():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = [ellipsoid("body", (0, 0, 1.3), (0.9, 1.3, 0.8)), ellipsoid("head", (0, -1.5, 1.9), (0.6, 0.6, 0.55))]
    for x, y in ((0.5, -0.7), (0.5, 0.7)):  # legs (right side), mirrored below
        parts.append(tapered_limb(f"leg{y}", (x, y, 0.8), (x, y, 0.0), 0.28, 0.2))
    tail = tapered_limb("tail", (0, 1.2, 1.5), (0, 2.3, 2.0), 0.3, 0.12)
    parts.append(tail)
    # 4 limbs = 2 built + mirrored: join right-side limbs, then mirror via duplicate across X
    mir = []
    for o in parts[2:4]:
        c = o.copy(); c.data = o.data.copy(); c.scale.x = -1
        bpy.context.scene.collection.objects.link(c); mir.append(c)
    bpy.ops.object.select_all(action='DESELECT')
    for c in mir: c.select_set(True); bpy.context.view_layer.objects.active = c
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode='OBJECT')
    o = join_remesh(parts + mir, voxel_size=0.2, smooth=2, name="Critter_Body")
    bpy.ops.object.shade_smooth()
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "reports", "demo_critter.blend")
    assert not os.path.exists(out), "refusing to overwrite " + out
    bpy.ops.wm.save_as_mainfile(filepath=out)
    print("saved", out, "tris", sum(len(p.vertices) - 2 for p in o.data.polygons))

if __name__ == "__main__":
    demo()
