"""Mesh helpers for the fallen-castle kit (run inside Blender). Units = studs, Z up, base centre at the origin.

A Piece collects closed shells (boxes, profile extrusions, rings, rock domes) in one bmesh. Every face carries a family
(pale stone, dark rock, soot, slate, wood, void, dirt) and a mapping mode; finish() then
  1. cuts every face that is longer than one 16-stud atlas cell along the cell borders,
  2. gives each cut face UVs inside ONE atlas cell at 16 px per stud (planar in the face's own frame, or around a tower axis),
  3. triangulates, writes the mesh, exports the glb and the blend.
"""

import math
import os
import random

import bmesh
import bpy
import castle_atlas as atlas
from mathutils import Euler, Matrix, Vector

CELL = 16.0
FAMS = ["pale", "dark", "soot", "slate", "wood", "void", "dirt"]
PALE, DARK, SOOT, SLATE, WOOD, VOID, DIRT = range(7)

_MAT = {}


def material(png):
    if "m" not in _MAT:
        m = bpy.data.materials.new("CastleStone")
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(png)
        t.image.colorspace_settings.name = "sRGB"
        t.interpolation = "Linear"
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.92
        _MAT["m"] = m
    return _MAT["m"]


def pointed_arch(half, spring, n=4):
    """Equilateral pointed arch of span 2*half, springing at z=spring: list of (x, z) from the left spring to the right."""
    r = 2 * half
    left = []
    for i in range(n + 1):
        ph = math.radians(60) * i / n
        left.append((half - r * math.cos(ph), spring + r * math.sin(ph)))
    right = [(-x, z) for x, z in left[-2::-1]]
    return left + right


class Piece:
    def __init__(self, name, seed=1):
        self.name = name
        self.rng = random.Random(seed)
        self.bm = bmesh.new()
        li, lf = self.bm.faces.layers.int, self.bm.faces.layers.float
        self.fam, self.mode, self.ncell = li.new("fam"), li.new("mode"), li.new("ncell")
        self.e1x, self.e1y, self.e1z = lf.new("e1x"), lf.new("e1y"), lf.new("e1z")
        self.amin, self.bmin, self.cx, self.cy = lf.new("amin"), lf.new("bmin"), lf.new("cx"), lf.new("cy")
        self.parts = {}
        self.smooth = False

    def part(self, suffix, seed=1):
        p = Piece(f"{self.name}_{suffix}", seed)
        self.parts[suffix] = p
        return p

    # ---- tagging -------------------------------------------------------------------------------------------------
    def _begin(self):
        return set(self.bm.faces)

    def _end(self, old, fam, mode=0, cyl=None, ncell=4, bev=0.0, skip=None, zbase=None):
        bm = self.bm
        new = [f for f in bm.faces if f not in old]
        bmesh.ops.recalc_face_normals(bm, faces=new)
        if bev > 0:
            edges = {e for f in new for e in f.edges if len(e.link_faces) == 2}
            zs = [v.co.z for f in new for v in f.verts]
            z0 = min(zs)
            sel = [e for e in edges if not (e.verts[0].co.z <= z0 + 1e-3 and e.verts[1].co.z <= z0 + 1e-3) and not (skip and skip(e))]
            if sel:
                bmesh.ops.bevel(bm, geom=sel, offset=bev, offset_type="OFFSET", segments=1, affect="EDGES", clamp_overlap=True)
            new = [f for f in bm.faces if f not in old]
            bmesh.ops.recalc_face_normals(bm, faces=new)
        for f in new:
            f[self.fam] = fam
            m = mode
            if m == 1 and abs(f.normal.z) > 0.85:
                m = 0
            f[self.mode] = m
            f[self.ncell] = ncell
            if cyl:
                f[self.cx], f[self.cy] = cyl
        return new

    def _tagfam(self, faces, test, fam):
        for f in faces:
            if f.is_valid and test(f.normal):
                f[self.fam] = fam

    # ---- primitives ----------------------------------------------------------------------------------------------
    def solid(self, bot, top, fam=PALE, mode=0, cyl=None, ncell=4, bev=0.0, skip=None):
        """Closed prism between two equal-length rings (counter-clockwise seen from above)."""
        bm, old = self.bm, self._begin()
        vb = [bm.verts.new(p) for p in bot]
        vt = [bm.verts.new(p) for p in top]
        n = len(vb)
        bm.faces.new(vb[::-1])
        bm.faces.new(vt)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((vb[i], vb[j], vt[j], vt[i]))
        return self._end(old, fam, mode, cyl, ncell, bev, skip)

    def box(self, cx, cy, z0, sx, sy, sz, rot=0.0, taper=1.0, lean=(0.0, 0.0), tz=None, fam=PALE, bev=0.0, mode=0, cyl=None,
            jit=0.0, bot_taper=1.0, skip=None):
        c = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
        rm = Matrix.Rotation(rot, 2)
        tz = tz or (0, 0, 0, 0)
        j = lambda: self.rng.uniform(-jit, jit) if jit else 0.0
        bot, top = [], []
        for i, (a, b) in enumerate(c):
            p = rm @ Vector((a * sx * bot_taper, b * sy * bot_taper))
            bot.append((cx + p.x, cy + p.y, z0))
            q = rm @ Vector((a * sx * taper + lean[0], b * sy * taper + lean[1]))
            top.append((cx + q.x + j(), cy + q.y + j(), z0 + sz + tz[i] + j()))
        return self.solid(bot, top, fam, mode, cyl, bev=bev, skip=skip)

    def tilted(self, cx, cy, sx, sy, sz, eul, fam=PALE, ground=0.0, mode=2, bev=0.0):
        """Box tilted by Euler angles and lowered/raised to rest on `ground` (fallen blocks, rubble)."""
        m = Euler(eul).to_matrix()
        pts = [m @ Vector((a * sx, b * sy, c * sz)) for c in (-0.5, 0.5) for a, b in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5))]
        lo = min(p.z for p in pts)
        pts = [(cx + p.x, cy + p.y, ground + p.z - lo) for p in pts]
        return self.solid(pts[:4], pts[4:], fam, mode, bev=bev)

    def prof(self, pts, o, d, t0, t1, fam=PALE, bev=0.0, sf=0.0, sb=0.0, cap_fam=None, mode=0, cyl=None, flush_ends=True, h=None):
        """Extrude the (u, z) polygon `pts` (counter-clockwise) along the wall normal n=(-dy, dx) from t0 to t1.
        World point = o + d*u + n*t. Front (t0) face leans out by sf at z=0 (batter), back (t1) by sb."""
        bm, old = self.bm, self._begin()
        o, d = Vector(o), Vector(d)
        n = Vector((-d.y, d.x))
        H = h or max(z for _, z in pts) or 1.0

        def w(u, z, t):
            p = o + d * u + n * t
            return (p.x, p.y, z)

        F = [bm.verts.new(w(u, z, t0 - sf * (1 - z / H))) for u, z in pts]
        B = [bm.verts.new(w(u, z, t1 + sb * (1 - z / H))) for u, z in pts]
        k = len(pts)
        bm.faces.new(F)
        bm.faces.new(B[::-1])
        for i in range(k):
            j = (i + 1) % k
            bm.faces.new((F[i], F[j], B[j], B[i]))
        umin, umax = min(u for u, _ in pts), max(u for u, _ in pts)
        pu = [(p - o).dot(d) for p in ()]  # placeholder, ends handled below by coordinates

        def skip(e):
            if not flush_ends:
                return False
            us = [((Vector((v.co.x, v.co.y)) - o).dot(d)) for v in e.verts]
            return all(abs(u - umin) < 0.05 for u in us) or all(abs(u - umax) < 0.05 for u in us)

        new = self._end(old, fam, mode, cyl, bev=bev, skip=skip)
        if cap_fam:
            for f in new:
                if not f.is_valid:
                    continue
                dn = Vector((f.normal.x, f.normal.y)).dot(n)
                if dn < -0.7 and cap_fam[0] is not None:
                    f[self.fam] = cap_fam[0]
                elif dn > 0.7 and cap_fam[1] is not None:
                    f[self.fam] = cap_fam[1]
        return new

    def ring(self, cx, cy, levels, seg=20, fam=PALE, jit=0.0, lean=(0.0, 0.0), top_dz=None, bev=0.0, ncell=None):
        """Vertical round shaft through (z, r) levels. Side faces are mapped around the axis, caps flat."""
        bm, old = self.bm, self._begin()
        zt = levels[-1][0]
        rows = []
        for li, (z, r) in enumerate(levels):
            row = []
            for k in range(seg):
                a = 2 * math.pi * k / seg
                rr = r * (1 + self.rng.uniform(-jit, jit)) if jit else r
                dz = top_dz[k] if (top_dz and li == len(levels) - 1) else 0.0
                row.append(bm.verts.new((cx + lean[0] * z / zt + rr * math.cos(a), cy + lean[1] * z / zt + rr * math.sin(a), z + dz)))
            rows.append(row)
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[-1])
        for li in range(len(rows) - 1):
            for k in range(seg):
                j = (k + 1) % seg
                bm.faces.new((rows[li][k], rows[li][j], rows[li + 1][j], rows[li + 1][k]))
        rmax = max(r for _, r in levels)
        nc = ncell or max(1, round(2 * math.pi * rmax / CELL))
        return self._end(old, fam, 1, (cx, cy), nc, bev)

    def tube(self, cx, cy, r_out, r_in, seg, top_out, top_in, fam_out=PALE, fam_in=SOOT, floor=0.4, jit=0.0):
        """Hollow round tower wall, closed solid: outer wall, inner wall, ragged rim (top_out/top_in per vertex), base annulus."""
        bm = self.bm
        ncell_o = max(1, round(2 * math.pi * r_out / CELL))
        ncell_i = max(1, round(2 * math.pi * r_in / CELL))
        ang = [2 * math.pi * k / seg for k in range(seg)]
        jo = [1 + self.rng.uniform(-jit, jit) for _ in ang]
        ji = [1 + self.rng.uniform(-jit, jit) for _ in ang]
        ob = [bm.verts.new((cx + r_out * jo[k] * math.cos(a), cy + r_out * jo[k] * math.sin(a), 0)) for k, a in enumerate(ang)]
        ot = [bm.verts.new((v.co.x, v.co.y, top_out[k])) for k, v in enumerate(ob)]
        ib = [bm.verts.new((cx + r_in * ji[k] * math.cos(a), cy + r_in * ji[k] * math.sin(a), floor)) for k, a in enumerate(ang)]
        it = [bm.verts.new((v.co.x, v.co.y, top_in[k])) for k, v in enumerate(ib)]
        for fam, mode, nc, mk in ((fam_out, 1, ncell_o, lambda i, j: (ob[i], ob[j], ot[j], ot[i])),
                                  (fam_in, 1, ncell_i, lambda i, j: (ib[j], ib[i], it[i], it[j])),
                                  (fam_out, 0, 0, lambda i, j: (ot[i], ot[j], it[j], it[i]))):
            old = self._begin()
            for i in range(seg):
                bm.faces.new(mk(i, (i + 1) % seg))
            new = [f for f in bm.faces if f not in old]
            for f in new:
                f[self.fam], f[self.mode], f[self.ncell] = fam, mode, nc
                f[self.cx], f[self.cy] = cx, cy
        # inner floor disc so the shell is closed: fan from the ring
        old = self._begin()
        bm.faces.new(ib)
        bm.faces.new(ob[::-1])  # flat base under the outer wall
        for f in [f for f in bm.faces if f not in old]:
            f[self.fam], f[self.mode], f[self.ncell] = DIRT, 0, 0
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    def dome(self, cx, cy, rx, ry, h, nz=14, ne=5, fam=DARK, noise=0.18, seed=0, mode=2, flat=0.0):
        """Rock dome with a flat base on z=0 and faceted, noisy shoulders."""
        bm, old = self.bm, self._begin()
        r = random.Random(seed)
        ph = [r.uniform(0, 6.28) for _ in range(6)]
        rows = []
        for e in range(1, ne + 1):
            th = (e / ne) * math.pi / 2
            row = []
            for k in range(nz):
                a = 2 * math.pi * k / nz
                f = 1 + noise * (math.sin(2 * a + ph[0]) * 0.6 + math.sin(3 * a + ph[1] + e) * 0.4) + r.uniform(-noise * 0.5, noise * 0.5)
                rr = math.sin(th) * f
                z = h * math.cos(th) * (1 + r.uniform(-0.12, 0.12)) * (1 + 0.12 * math.sin(2 * a + ph[2]))
                if e == ne:
                    z = 0.0
                row.append(bm.verts.new((cx + rx * rr * math.cos(a), cy + ry * rr * math.sin(a), z)))
            rows.append(row)
        top = bm.verts.new((cx + r.uniform(-0.1, 0.1) * rx, cy + r.uniform(-0.1, 0.1) * ry, h))
        for k in range(nz):
            bm.faces.new((top, rows[0][(k + 1) % nz], rows[0][k]) if False else (rows[0][k], rows[0][(k + 1) % nz], top))
        for e in range(ne - 1):
            for k in range(nz):
                j = (k + 1) % nz
                bm.faces.new((rows[e][k], rows[e][j], rows[e + 1][j], rows[e + 1][k]))
        bm.faces.new(rows[-1][::-1])
        return self._end(old, fam, mode)

    def merlons(self, p0, p1, z, n, w, thick, h, skip=(), broken=None, taper=0.85, fam=PALE, inset=0.0, ring=None):
        """Row of crenellation blocks along p0->p1 (n blocks, centres evenly spaced). broken: {index: height}; skip: indices."""
        a, b = Vector(p0), Vector(p1)
        d = (b - a)
        L = d.length
        d.normalize()
        rot = math.atan2(d.y, d.x)
        for i in range(n):
            if i in skip:
                continue
            c = a + d * (L * (i + 0.5) / n)
            hh = (broken or {}).get(i, h)
            tz = None
            if broken and i in broken:
                tz = (0, self.rng.uniform(-0.4, 0.3), self.rng.uniform(-0.8, 0.0), -0.3)
            self.box(c.x, c.y, z, w, thick, hh, rot=rot, taper=taper if not (broken and i in broken) else 0.95, tz=tz, fam=fam,
                     mode=1 if ring else 0, cyl=ring)

    def window(self, c, nrm, zc, w, h, fam=VOID, frame=True, t=0.35, uoff=0.0):
        """Pointed-arch window panel standing proud of a wall. c = point on the wall (x, y), nrm = outward normal (x, y)."""
        zc = max(zc, 0.4)  # doors keep a 0.4 sill so the reveal ring stays a closed shell above z=0
        nv = Vector(nrm).normalized()
        d = Vector((nv.y, -nv.x))
        o = Vector(c) + d * uoff
        pts = [(-w / 2, zc), (w / 2, zc), (w / 2, zc + h), (0, zc + h + w * 0.95), (-w / 2, zc + h)]
        # dark void barely proud of the wall, inside a hollow stone reveal 0.9 deep past the void: the opening reads recessed
        self.prof(pts, o, d, -0.3, 0.6, fam=fam, flush_ends=False, h=1.0)
        rw = 0.45 if w < 1.5 else 0.65
        fw = w + 2 * rw
        z0 = max(zc - 0.4, 0.0)
        outer = [(-fw / 2, z0), (fw / 2, z0), (fw / 2, zc + h), (0, zc + h + fw * 0.95), (-fw / 2, zc + h)]
        n = Vector((-d.y, d.x))
        t0, t1 = -0.3, 1.5

        def vert(u, z, tt):
            q = o + d * u + n * tt
            return self.bm.verts.new((q.x, q.y, z))

        old = self._begin()
        k = len(pts)
        inner = list(pts)
        OF, OB = [vert(u, z, t1) for u, z in outer], [vert(u, z, t0) for u, z in outer]
        IF, IB = [vert(u, z, t1) for u, z in inner], [vert(u, z, t0) for u, z in inner]
        for i in range(k):
            j = (i + 1) % k
            self.bm.faces.new((OF[i], OF[j], IF[j], IF[i]))
            self.bm.faces.new((OB[j], OB[i], IB[i], IB[j]))
            self.bm.faces.new((OF[j], OF[i], OB[i], OB[j]))
            self.bm.faces.new((IF[i], IF[j], IB[j], IB[i]))
        self._end(old, PALE, 0, None)

    # ---- finish --------------------------------------------------------------------------------------------------
    def _prep(self):
        bm = self.bm
        bm.faces.ensure_lookup_table()
        gmin = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), 0.0))
        for f in bm.faces:
            m = f[self.mode]
            if m == 1:
                continue
            n = f.normal
            if m == 2:
                ax = max(range(3), key=lambda i: abs(n[i]))
                e1 = Vector((1, 0, 0)) if ax in (1, 2) else Vector((0, 1, 0))
                amin = gmin.x if e1.x else gmin.y
                e2 = self._e2(n, e1)
                bmin = gmin.y if (ax == 2) else 0.0
            else:
                if abs(n.z) > 0.92:
                    e1 = Vector((1, 0, 0))
                else:
                    e1 = Vector((-n.y, n.x, 0))
                    e1 = e1.normalized() if e1.length > 1e-6 else Vector((1, 0, 0))
                e2 = self._e2(n, e1)
                amin = min(v.co.dot(e1) for v in f.verts)
                bmin = min(v.co.dot(e2) for v in f.verts)
            f[self.e1x], f[self.e1y], f[self.e1z] = e1
            f[self.amin], f[self.bmin] = amin, bmin

    @staticmethod
    def _e2(n, e1):
        e2 = n.cross(e1)
        e2 = e2.normalized() if e2.length > 1e-6 else Vector((0, 1, 0))
        if abs(e2.z) > 1e-3:
            if e2.z < 0:
                e2 = -e2
        elif e2.y < -1e-3 or (abs(e2.y) <= 1e-3 and e2.x < 0):
            e2 = -e2
        return e2

    def _cut(self):
        bm = self.bm
        for _ in range(16):
            todo = []
            for f in bm.faces:
                m = f[self.mode]
                if m == 1:
                    zs = [v.co.z for v in f.verts]
                    lo, hi = math.floor(min(zs) / CELL + 1e-3), math.floor(max(zs) / CELL - 1e-3)
                    if hi > lo:
                        todo.append((f, (0, 0, CELL * (lo + 1)), (0, 0, 1)))
                    continue
                e1 = Vector((f[self.e1x], f[self.e1y], f[self.e1z]))
                e2 = self._e2(f.normal, e1)
                am, bm_ = f[self.amin], f[self.bmin]
                for ax, base in ((e1, am), (e2, bm_)):
                    ds = [v.co.dot(ax) for v in f.verts]
                    lo, hi = math.floor((min(ds) - base) / CELL + 1e-3), math.floor((max(ds) - base) / CELL - 1e-3)
                    if hi > lo:
                        todo.append((f, tuple(ax * (base + CELL * (lo + 1))), tuple(ax)))
                        break
            if not todo:
                return
            for f, co, no in todo:
                if not f.is_valid:
                    continue
                geom = [f] + list(f.edges) + list(f.verts)
                bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=co, plane_no=no)

    def _uvs(self):
        bm = self.bm
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            fam, m = f[self.fam], f[self.mode]
            c = f.calc_center_median()
            if m == 1:
                cx, cy, nc = f[self.cx], f[self.cy], max(1, f[self.ncell])
                tc = 2 * math.pi / nc
                ac = math.atan2(c.y - cy, c.x - cx) % (2 * math.pi)
                ia = int(ac / tc) % nc
                ib = max(0, math.floor(c.z / CELL))
                zmin = min(v.co.z for v in f.verts)
                args = (ia, ib, zmin, 0.0, 0.0)

                def loc(v):
                    a = math.atan2(v.co.y - cy, v.co.x - cx) - ia * tc
                    a = (a + math.pi) % (2 * math.pi) - math.pi
                    return a / tc, (v.co.z - CELL * ib) / CELL
            else:
                e1 = Vector((f[self.e1x], f[self.e1y], f[self.e1z]))
                e2 = self._e2(f.normal, e1)
                am, bmn = f[self.amin], f[self.bmin]
                ia = math.floor((c.dot(e1) - am) / CELL)
                ib = math.floor((c.dot(e2) - bmn) / CELL)
                zmin = min(v.co.z for v in f.verts)
                args = (ia, ib, zmin, am, bmn)

                def loc(v):
                    return (v.co.dot(e1) - am - CELL * ia) / CELL, (v.co.dot(e2) - bmn - CELL * ib) / CELL
            ia, ib, zmin, am, bmn = args
            h = (ia * 73856093 ^ ib * 19349663 ^ int(round(am * 7)) * 83492791 ^ int(round(bmn * 7)) * 2654435761 ^ fam * 40503) & 0xFFFF
            key = FAMS[fam]
            vertical = abs(f.normal.z) < 0.5
            if fam == PALE and vertical and zmin < 0.6 and ib == (math.floor(c.z / CELL) if m == 1 else ib) and h % 100 < 65:
                zb = c.z - 0 if m == 1 else None
                if m == 1 and ib == 0 or (m != 1 and bmn < 0.6 and ib == 0):
                    key = "moss"
            cells = atlas.CELLS[key]
            col, row = cells[(h >> 4) % len(cells)]
            for lp in f.loops:
                u, v = loc(lp.vert)
                lp[uv].uv = atlas.cell_uv(col, row, min(max(u, 0.0), 1.0), min(max(v, 0.0), 1.0))

    def build_mesh(self):
        self._prep()
        self._cut()
        self._prep_new()
        self._uvs()
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for p in me.polygons:
            p.use_smooth = self.smooth
        me.materials.append(material(MAT_PNG))
        return me

    def _prep_new(self):
        pass


MAT_PNG = ""


def export(pieces, out, name):
    """pieces: list of (object name, mesh). Writes <out>/<name>.glb and .blend."""
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    coll = bpy.data.collections.get("Export") or bpy.data.collections.new("Export")
    if coll.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(coll)
    objs = []
    for nm, me in pieces:
        o = bpy.data.objects.new(nm, me)
        coll.objects.link(o)
        objs.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    glb = os.path.join(out, name + ".glb")
    kw = dict(filepath=glb, use_selection=True, export_format="GLB", export_apply=True, export_yup=True,
              export_materials="EXPORT", export_cameras=False, export_lights=False)
    try:
        bpy.ops.export_scene.gltf(export_image_format="JPEG", export_jpeg_quality=92, **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, name + ".blend"))
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
    allv = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    dim = tuple(max(c[i] for c in allv) - min(c[i] for c in allv) for i in range(3))
    mn = tuple(min(c[i] for c in allv) for i in range(3))
    mx = tuple(max(c[i] for c in allv) for i in range(3))
    for o in objs:
        bpy.data.objects.remove(o)
    return tris, dim, mn, mx
