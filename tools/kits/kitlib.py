# Shared Blender helpers for Ironfall's platform kits.
#
# Pieces are authored in GODOT coordinates (x right, y up, +z forward along the mech's facing) and
# converted to Blender's z-up frame on the way out, so the numbers here match platform_parts.gd.
#
# A piece is an Empty with:
#   * one static mesh (every material as its own slot, bevelled, hardened normals), and
#   * animated children named "anim-<type>-<axis>-<a>-<b>-<n>" (pivot = object origin), and
#   * effect markers named "fx-<kind>-<a>-<n>" (Empties) where Godot spawns steam / frost.
# Material names map to the game's own steampunk materials in scripts/kits.gd.
import bpy, bmesh, math, random
from mathutils import Matrix, Vector, Euler

G = Matrix.Rotation(math.radians(90.0), 4, 'X')   # godot (y-up) -> blender (z-up)
_uid = [0]


def uid():
    _uid[0] += 1
    return _uid[0]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _uid[0] = 0


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        # Rough preview colours only; Godot swaps in its own materials by name.
        prev = {"brass": (0.8, 0.6, 0.25), "copper": (0.75, 0.38, 0.2), "iron": (0.3, 0.3, 0.3),
                "dark": (0.06, 0.06, 0.06), "steel": (0.6, 0.62, 0.65), "enamel": (0.15, 0.25, 0.6),
                "rubber": (0.04, 0.04, 0.04), "leather": (0.3, 0.16, 0.08), "glow_hot": (1, 0.5, 0.1),
                "glow_ice": (0.4, 0.85, 1.0), "glass_ice": (0.6, 0.85, 1.0), "frost": (0.88, 0.95, 1.0),
                "firebrick": (0.45, 0.16, 0.1), "glass_amber": (1.0, 0.6, 0.2), "gauge_face": (0.95, 0.9, 0.8)}
        m.diffuse_color = (*prev.get(name, (0.5, 0.5, 0.5)), 1.0)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = (*prev.get(name, (0.5, 0.5, 0.5)), 1.0)
            b.inputs["Metallic"].default_value = 0.0 if name in ("rubber", "leather", "frost", "firebrick", "gauge_face") or name.startswith("glow") or name.startswith("glass") else 1.0
            b.inputs["Roughness"].default_value = 0.35
            if name.startswith("glow"):
                b.inputs["Emission Color"].default_value = (*prev[name], 1.0)
                b.inputs["Emission Strength"].default_value = 6.0
    return m


def xf(pos=(0, 0, 0), rot=(0, 0, 0), scl=(1, 1, 1)):
    """Transform in godot space: translate * rotate(XYZ euler) * scale."""
    s = Matrix.Diagonal((scl[0], scl[1], scl[2], 1.0))
    return Matrix.Translation(Vector(pos)) @ Euler(rot, 'XYZ').to_matrix().to_4x4() @ s


# Axis presets: primitives are built along +Y; these turn them to lie along X or Z.
AX = {"y": (0, 0, 0), "x": (0, 0, -math.pi / 2), "z": (math.pi / 2, 0, 0)}


class Piece:
    """Accumulates geometry per material, then emits one bevelled static mesh + animated children."""

    def __init__(self, name):
        self.name = name
        self.bms = {}        # material -> bmesh (static)
        self.subs = []       # Piece children that animate: (piece, pivot, anim name)
        self.fx = []         # (name, pos)
        self.bevel = 0.018
        self.pivot = Vector((0, 0, 0))
        self.anim = ""

    def bm(self, m, bev=True):
        # Hard-surface primitives (boxes, cylinders) get bevelled; curved ones (spheres, tori, tubes,
        # crystals) don't need it and would only multiply their triangles, so they live apart.
        key = (m, bev)
        if key not in self.bms:
            self.bms[key] = bmesh.new()
        return self.bms[key]

    # -- primitives ------------------------------------------------------------------------
    def cyl(self, r, h, pos, m, axis="y", segs=24, r2=None, rot=(0, 0, 0), caps=True):
        base = Euler(AX[axis], 'XYZ').to_matrix().to_4x4()
        M = xf(pos, rot) @ base @ Matrix.Rotation(-math.pi / 2, 4, 'X')
        bmesh.ops.create_cone(self.bm(m), cap_ends=caps, cap_tris=False, segments=segs, radius1=r,
                              radius2=r if r2 is None else r2, depth=h, matrix=M)

    def box(self, size, pos, m, rot=(0, 0, 0)):
        M = xf(pos, rot, size)
        bmesh.ops.create_cube(self.bm(m), size=1.0, matrix=M)

    def sphere(self, r, pos, m, scl=(1, 1, 1), segs=20, rings=12, rot=(0, 0, 0)):
        M = xf(pos, rot, (scl[0] * r, scl[1] * r, scl[2] * r))
        bmesh.ops.create_uvsphere(self.bm(m, False), u_segments=segs, v_segments=rings, radius=1.0, matrix=M)

    def dome(self, r, pos, m, h=None, segs=24, rot=(0, 0, 0)):
        """Half sphere, flat side down (y-)."""
        b = bmesh.new()
        bmesh.ops.create_uvsphere(b, u_segments=segs, v_segments=12, radius=1.0)
        bmesh.ops.delete(b, geom=[v for v in b.verts if v.co.z < -0.001], context='VERTS')
        bmesh.ops.transform(b, matrix=xf(pos, rot, (r, (h or r), r)) @ Matrix.Rotation(-math.pi / 2, 4, 'X'), verts=b.verts)
        self._merge_bm(b, m)

    def torus(self, R, r, pos, m, axis="y", segs=32, rsegs=10, rot=(0, 0, 0), arc=2 * math.pi):
        b = bmesh.new()
        rings = []
        closed = arc >= 2 * math.pi - 1e-4
        n = segs if closed else segs + 1
        for i in range(n):
            a = arc * i / segs
            c = Vector((math.cos(a) * R, 0, math.sin(a) * R))
            ring = []
            for j in range(rsegs):
                t = 2 * math.pi * j / rsegs
                d = Vector((math.cos(a), 0, math.sin(a)))
                p = c + d * (math.cos(t) * r) + Vector((0, math.sin(t) * r, 0))
                ring.append(b.verts.new(p))
            rings.append(ring)
        for i in range(n if closed else n - 1):
            r0, r1 = rings[i], rings[(i + 1) % n]
            for j in range(rsegs):
                b.faces.new((r0[j], r0[(j + 1) % rsegs], r1[(j + 1) % rsegs], r1[j]))
        base = Euler(AX[axis], 'XYZ').to_matrix().to_4x4()
        bmesh.ops.transform(b, matrix=xf(pos, rot) @ base, verts=b.verts)
        self._merge_bm(b, m)

    def tube(self, pts, r, m, segs=10, smooth=3, caps=True):
        """Swept circle along a polyline (hoses, pipes). Corners are rounded by Chaikin smoothing."""
        P = [Vector(p) for p in pts]
        for _ in range(smooth):
            if len(P) < 3:
                break
            Q = [P[0]]
            for i in range(len(P) - 1):
                a, b2 = P[i], P[i + 1]
                Q += [a.lerp(b2, 0.25), a.lerp(b2, 0.75)]
            Q.append(P[-1])
            P = Q
        b = bmesh.new()
        rings = []
        prev_n = None
        for i, p in enumerate(P):
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            n = prev_n if prev_n is not None else (Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0)))
            n = (n - t * n.dot(t)).normalized()
            prev_n = n
            bi = t.cross(n)
            ring = [b.verts.new(p + (n * math.cos(2 * math.pi * j / segs) + bi * math.sin(2 * math.pi * j / segs)) * r) for j in range(segs)]
            rings.append(ring)
        for i in range(len(rings) - 1):
            for j in range(segs):
                b.faces.new((rings[i][j], rings[i][(j + 1) % segs], rings[i + 1][(j + 1) % segs], rings[i + 1][j]))
        if caps:
            b.faces.new(list(reversed(rings[0])))
            b.faces.new(rings[-1])
        self._merge_bm(b, m)

    def helix(self, R, r, y0, y1, turns, m, center=(0, 0, 0), axis="y"):
        n = int(turns * 24)
        pts = []
        for i in range(n + 1):
            a = 2 * math.pi * turns * i / n
            y = y0 + (y1 - y0) * i / n
            p = Vector((math.cos(a) * R, y, math.sin(a) * R))
            p = Euler(AX[axis], 'XYZ').to_matrix() @ p
            pts.append(Vector(center) + p)
        self.tube(pts, r, m, segs=8, smooth=0)

    def wedge(self, size, pos, m, rot=(0, 0, 0)):
        """Tapered spike along +Y (crystals, icicles, blade tips)."""
        self.cyl(size[0] * 0.5, size[1], pos, m, segs=6, r2=0.0, rot=rot)

    def crystal(self, w, h, pos, m, rot=(0, 0, 0)):
        b = bmesh.new()
        bmesh.ops.create_cone(b, cap_ends=True, segments=6, radius1=w * 0.5, radius2=w * 0.5, depth=h * 0.65,
                              matrix=Matrix.Translation((0, 0, h * 0.325)))
        bmesh.ops.create_cone(b, cap_ends=True, segments=6, radius1=w * 0.5, radius2=0.0, depth=h * 0.35,
                              matrix=Matrix.Translation((0, 0, h * 0.65 + h * 0.175)))
        bmesh.ops.transform(b, matrix=xf(pos, rot) @ Matrix.Rotation(-math.pi / 2, 4, 'X'), verts=b.verts)
        self._merge_bm(b, m)

    def rivets(self, a, b2, n, r, m):
        a, b2 = Vector(a), Vector(b2)
        for i in range(n):
            p = a.lerp(b2, i / max(1, n - 1))
            self.sphere(r, tuple(p), m, segs=6, rings=3)

    def rivet_ring(self, R, y, n, r, m, center=(0, 0, 0), axis="y"):
        for i in range(n):
            a = 2 * math.pi * i / n
            p = Vector((math.cos(a) * R, y, math.sin(a) * R))
            p = Euler(AX[axis], 'XYZ').to_matrix() @ p
            self.sphere(r, tuple(Vector(center) + p), m, segs=6, rings=3)

    def gear(self, R, th, pos, m, teeth=12, axis="y", rot=(0, 0, 0)):
        self.cyl(R * 0.82, th, pos, m, axis=axis, segs=teeth * 2, rot=rot)
        base = Euler(AX[axis], 'XYZ').to_matrix()
        for i in range(teeth):
            a = 2 * math.pi * i / teeth
            c = base @ Vector((math.cos(a) * R * 0.92, 0, math.sin(a) * R * 0.92))
            self.box((R * 0.22, th, R * 0.22), tuple(Vector(pos) + c), m,
                     rot=tuple(Vector(rot) + Vector(AX[axis]) + Vector((0, -a, 0))) if axis == "y" else rot)

    def gauge(self, r, pos, rot, rim="brass", face="gauge_face"):
        """Pressure gauge facing local +Z after rot."""
        R = Euler(rot, 'XYZ').to_matrix()
        p = Vector(pos)
        self.cyl(r, 0.08, tuple(p), rim, axis="z", rot=rot, segs=20)
        self.cyl(r * 0.84, 0.02, tuple(p + R @ Vector((0, 0, 0.045))), face, axis="z", rot=rot, segs=20)
        self.box((r * 0.08, r * 0.7, 0.012), tuple(p + R @ Vector((r * 0.15, r * 0.15, 0.06))), "dark",
                 rot=tuple(Vector(rot) + Vector((0, 0, -0.7))))
        self.torus(r * 0.95, 0.018, tuple(p + R @ Vector((0, 0, 0.05))), rim, axis="z", rot=rot, segs=20, rsegs=6)

    def valve_wheel(self, r, pos, m, axis="z", rot=(0, 0, 0)):
        self.torus(r, r * 0.12, pos, m, axis=axis, rot=rot, segs=20, rsegs=6)
        base = Euler(rot, 'XYZ').to_matrix() @ Euler(AX[axis], 'XYZ').to_matrix()
        for i in range(4):
            a = math.pi * i / 2
            d = base @ Vector((math.cos(a), 0, math.sin(a)))
            self.tube([tuple(Vector(pos)), tuple(Vector(pos) + d * r)], r * 0.07, m, segs=6, smooth=0)
        self.cyl(r * 0.2, r * 0.3, pos, m, axis=axis, rot=rot, segs=10)

    def band(self, R, y, m, th=0.07, depth=0.03, center=(0, 0, 0), axis="y", segs=28):
        self.cyl(R + depth, th, tuple(Vector(center) + Euler(AX[axis], 'XYZ').to_matrix() @ Vector((0, y, 0))), m,
                 axis=axis, segs=segs)

    def chain(self, a, b2, link=0.07, m="steel"):
        a, b2 = Vector(a), Vector(b2)
        L = (b2 - a).length
        n = max(2, int(L / (link * 1.6)))
        d = (b2 - a).normalized()
        for i in range(n):
            p = a + d * (L * (i + 0.5) / n)
            # links alternate 90 degrees; each is a small torus stood along the chain direction
            self.torus(link * 0.6, link * 0.16, tuple(p), m, axis="z" if i % 2 else "x", segs=10, rsegs=5)

    # -- composition ---------------------------------------------------------------------
    def _merge_bm(self, b, m, bev=False):
        me = bpy.data.meshes.new("tmp")
        b.to_mesh(me)
        b.free()
        self.bm(m, bev).from_mesh(me)
        bpy.data.meshes.remove(me)

    def sub(self, pivot, anim, name=None):
        """Animated child piece; its geometry is authored around `pivot` in this piece's space."""
        p = Piece(name or self.name + "_s%d" % uid())
        p.pivot = Vector(pivot)
        p.anim = anim
        p.bevel = self.bevel
        self.subs.append(p)
        return p

    def marker(self, kind, pos, amount=1.0):
        self.fx.append(("fx-%s-%d-%d" % (kind, int(amount * 100), uid()), Vector(pos)))

    def emit(self, parent=None, offset=Vector((0, 0, 0))):
        root = bpy.data.objects.new(self.name if parent is None else "anim-%s-%d" % (self.anim, uid()), None)
        bpy.context.scene.collection.objects.link(root)
        if parent is not None:
            root.parent = parent
            root.location = G @ (self.pivot - offset)
        # static meshes: one bevelled (hard surface), one plain (curved parts)
        for bev in (True, False):
            keys = [k for k in self.bms if k[1] == bev]
            if not keys:
                continue
            me = bpy.data.meshes.new(self.name + "_mesh")
            big = bmesh.new()
            slots = []
            for key in keys:
                b = self.bms[key]
                if parent is not None:
                    bmesh.ops.translate(b, verts=b.verts, vec=-self.pivot)
                mi = len(slots)
                slots.append(key[0])
                tmp = bpy.data.meshes.new("t")
                b.to_mesh(tmp)
                for poly in tmp.polygons:
                    poly.material_index = mi
                big.from_mesh(tmp)
                bpy.data.meshes.remove(tmp)
                b.free()
            bmesh.ops.transform(big, matrix=G, verts=big.verts)
            bmesh.ops.remove_doubles(big, verts=big.verts, dist=0.0005)
            big.to_mesh(me)
            big.free()
            for m in slots:
                me.materials.append(mat(m))
            for poly in me.polygons:
                poly.use_smooth = True
            base = self.name if parent is None else root.name
            o = bpy.data.objects.new(base + ("_static" if bev else "_round"), me)
            bpy.context.scene.collection.objects.link(o)
            o.parent = root
            if bev and self.bevel > 0:
                bv = o.modifiers.new("bevel", 'BEVEL')
                bv.width = self.bevel
                bv.segments = 2
                bv.limit_method = 'ANGLE'
                bv.angle_limit = math.radians(35)
                bv.harden_normals = True
                bv.use_clamp_overlap = True
                o.modifiers.new("wn", 'WEIGHTED_NORMAL').keep_sharp = True
            else:
                me.set_sharp_from_angle(angle=math.radians(40))
        for nm, p in self.fx:
            e = bpy.data.objects.new(nm, None)
            bpy.context.scene.collection.objects.link(e)
            e.parent = root
            e.location = G @ (p - (self.pivot if parent is not None else Vector()))
        for s in self.subs:
            s.emit(root, self.pivot if parent is not None else Vector((0, 0, 0)))
        return root


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=True, export_yup=True,
                              export_extras=False, export_animations=False, export_materials='EXPORT')


def preview(roots, path, cam=(5.5, -6.0, 3.6), look=(0, 0, 0.6), res=(900, 700)):
    """Cycles preview of the given piece roots laid out along X (for vision checks)."""
    sc = bpy.context.scene
    cd = bpy.data.cameras.new("cam")
    c = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(c)
    c.location = cam
    d = Vector(look) - Vector(cam)
    c.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cd.lens = 50
    sc.camera = c
    for loc, e in [((4, -3, 6), 3.0), ((-5, 2, 3), 1.2)]:
        ld = bpy.data.lights.new("l", 'SUN')
        ld.energy = e
        lo = bpy.data.objects.new("l", ld)
        sc.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (Vector((0, 0, 0)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.18, 0.2, 0.24, 1)
    sc.world = w
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 24
    sc.cycles.device = 'CPU'
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
