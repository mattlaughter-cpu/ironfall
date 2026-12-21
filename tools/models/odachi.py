"""Builds ODACHI, a fully rigged and animated mech, into assets/mechs/odachi.glb.

    blender -b --python tools/models/odachi.py -- [--preview out.png]

Blender space: Z up, the mech faces -Y (Godot +Z after export), his left is +X.
Every bone points straight up at rest, so a pose's X rotation is always pitch
(negative swings a hanging limb forward), Y is twist about the vertical axis and
Z is roll.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "mechs", "odachi.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(7)

# ---------------------------------------------------------------- materials
def grime(name, base, scratches=260):
    """Tiling worn-paint albedo: blotches, grain, chips and scratches."""
    n = 512
    rng = np.random.default_rng(abs(hash(name)) % 1000 if False else len(name) * 31)
    tone = np.zeros((n, n))
    for cells, amp in ((6, 0.14), (24, 0.09), (96, 0.05)):
        g = rng.random((cells, cells))
        x = np.arange(n) * cells / n
        i = x.astype(int)
        f = x - i
        j = (i + 1) % cells
        a = g[i][:, i] * (1 - f) + g[i][:, j] * f
        b = g[j][:, i] * (1 - f) + g[j][:, j] * f
        tone += (a * (1 - f[:, None]) + b * f[:, None] - 0.5) * amp * 2
    tone += (rng.random((n, n)) - 0.5) * 0.05
    for _ in range(scratches):
        x, y = rng.integers(0, n, 2)
        ang = rng.random() * math.tau
        light = 0.22 if rng.random() < 0.6 else -0.2
        for s in range(int(rng.integers(4, 34))):
            tone[int(y + math.sin(ang) * s) % n, int(x + math.cos(ang) * s) % n] += light
    rgb = np.clip(np.array(base)[None, None, :] * (1.0 + tone[:, :, None] * 1.25), 0, 1)
    img = bpy.data.images.new(name, n, n, alpha=True)
    img.pixels = np.dstack([rgb, np.ones((n, n))]).astype(np.float32).ravel()
    img.pack()
    return img


def material(name, color, metal, rough, tex=False, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    lin = [(c / 12.92) if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in color]
    p.inputs["Base Color"].default_value = (*lin, 1)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if tex:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = grime(name, color)
        nt.links.new(t.outputs["Color"], p.inputs["Base Color"])
    if emit > 0:
        p.inputs["Emission Color"].default_value = (*lin, 1)
        p.inputs["Emission Strength"].default_value = emit
    return m


MATS = {
    "plate": material("plate", (0.56, 0.57, 0.57), 0.55, 0.48, True),
    "plate2": material("plate2", (0.39, 0.40, 0.41), 0.6, 0.5, True),
    "dark": material("dark", (0.16, 0.17, 0.18), 0.7, 0.45, True),
    "joint": material("joint", (0.08, 0.08, 0.09), 0.8, 0.35),
    "steel": material("steel", (0.80, 0.82, 0.85), 0.95, 0.22),
    "orange": material("orange", (0.93, 0.42, 0.06), 0.3, 0.5),
    "team": material("team", (0.20, 0.45, 0.90), 0.4, 0.45),
    "visor": material("visor", (1.0, 0.45, 0.02), 0.0, 0.25, emit=2.0),
    "kneeglow": material("kneeglow", (1.0, 0.42, 0.02), 0.0, 0.3, emit=2.4),
    "edge": material("edge", (1.0, 0.40, 0.04), 0.0, 0.3, emit=1.8),
}

# ---------------------------------------------------------------- skeleton
# name: (parent, joint position)
BONES = {
    "Root": (None, (0, 0, 0)),
    "Hips": ("Root", (0, 0, 2.32)),
    "Torso": ("Hips", (0, 0, 2.6)),
    "Chest": ("Torso", (0, 0, 3.0)),
    "Head": ("Chest", (0, 0, 3.78)),
}
for side, s in (("L", 1), ("R", -1)):
    BONES["UpperArm." + side] = ("Chest", (s * 1.05, 0, 3.45))
    BONES["LowerArm." + side] = ("UpperArm." + side, (s * 1.34, 0, 2.72))
    BONES["Hand." + side] = ("LowerArm." + side, (s * 1.47, -0.08, 2.02))
    BONES["UpperLeg." + side] = ("Hips", (s * 0.46, 0, 2.25))
    BONES["LowerLeg." + side] = ("UpperLeg." + side, (s * 0.66, -0.02, 1.38))
    BONES["Foot." + side] = ("LowerLeg." + side, (s * 0.76, 0.04, 0.42))

PARTS = []


def finish(bm, bone, mat, name="p"):
    bm.normal_update()
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        ax = max(range(3), key=lambda i: abs(f.normal[i]))
        for lp in f.loops:
            c = lp.vert.co
            u, v = [(c.y, c.z), (c.x, c.z), (c.x, c.y)][ax]
            lp[uv].uv = (u * 0.55, v * 0.55)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATS[mat])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.vertex_groups.new(name=bone).add(range(len(me.vertices)), 1.0, "REPLACE")
    PARTS.append(ob)
    return ob


def box(bone, mat, c, size, rot=(0, 0, 0), bevel=0.05, taper=(1.0, 1.0)):
    """Bevelled box; `taper` scales the top face in x and y."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    b = min(bevel, min(size) * 0.3)
    if b > 0.004:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=b, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ Euler(rot).to_matrix().to_4x4(), verts=bm.verts)
    return finish(bm, bone, mat)


def cyl(bone, mat, a, b, r, segs=12, r2=None):
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    d = b - a
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4(), verts=bm.verts)
    return finish(bm, bone, mat)


def ball(bone, mat, c, r, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal((*scale, 1)), verts=bm.verts)
    return finish(bm, bone, mat)


def rivets(bone, pts, r=0.028):
    for p in pts:
        ball(bone, "joint", p, r)


# ---------------------------------------------------------------- body
# Pelvis and waist
box("Hips", "dark", (0, 0, 2.36), (0.92, 0.62, 0.36))
box("Hips", "plate2", (0, -0.36, 2.22), (0.40, 0.16, 0.52), taper=(1.35, 1.0))
box("Hips", "plate", (0, -0.45, 2.30), (0.26, 0.05, 0.22))
box("Hips", "plate2", (0, 0.36, 2.34), (0.6, 0.16, 0.34))
for s in (1, -1):
    box("Hips", "plate", (s * 0.56, 0, 2.38), (0.22, 0.56, 0.36), rot=(0, s * 0.22, 0))
cyl("Torso", "joint", (0, 0, 2.45), (0, 0, 3.05), 0.33, 14)
for k in range(4):
    box("Torso", "dark", (0, -0.27, 2.60 + k * 0.12), (0.52 + k * 0.05, 0.20, 0.09), bevel=0.02)
for s in (1, -1):
    cyl("Torso", "steel", (s * 0.34, -0.05, 2.45), (s * 0.55, -0.1, 3.05), 0.055, 8)
    cyl("Torso", "dark", (s * 0.34, -0.05, 2.45), (s * 0.45, -0.07, 2.75), 0.085, 8)

# Chest: broad, layered, with a raised centre block
box("Chest", "plate2", (0, 0.02, 3.30), (1.50, 0.86, 0.74), taper=(1.08, 0.9), bevel=0.1)
for s in (1, -1):
    box("Chest", "plate", (s * 0.47, -0.45, 3.40), (0.62, 0.20, 0.46), rot=(-0.1, s * 0.12, -s * 0.16), bevel=0.07)
    box("Chest", "plate", (s * 0.56, -0.40, 3.05), (0.36, 0.16, 0.22), rot=(0, s * 0.3, 0))
    box("Chest", "orange", (s * 0.68, -0.56, 3.48), (0.15, 0.03, 0.07), rot=(-0.1, 0, -s * 0.16), bevel=0.008)
    box("Chest", "team", (s * 0.42, -0.56, 3.57), (0.30, 0.03, 0.08), rot=(-0.1, s * 0.12, -s * 0.16), bevel=0.008)
    rivets("Chest", [(s * 0.70, -0.55, 3.28), (s * 0.28, -0.565, 3.24), (s * 0.24, -0.55, 3.56)])
box("Chest", "plate", (0, -0.54, 3.33), (0.46, 0.22, 0.54), taper=(1.15, 0.85), bevel=0.06)
box("Chest", "dark", (0, -0.66, 3.38), (0.30, 0.06, 0.20), bevel=0.02)
for k in range(3):
    box("Chest", "joint", (0, -0.70, 3.31 + k * 0.07), (0.24, 0.03, 0.028), bevel=0.0)
box("Chest", "dark", (0, -0.45, 2.98), (0.62, 0.24, 0.18))
box("Chest", "plate", (0, -0.1, 3.72), (0.92, 0.66, 0.18), taper=(0.75, 0.75))
# collar guards around the head
for s in (1, -1):
    box("Chest", "plate2", (s * 0.42, -0.14, 3.82), (0.18, 0.46, 0.26), rot=(0, s * 0.28, 0))
# backpack, exhaust stacks and the whip antenna
box("Chest", "plate2", (0, 0.60, 3.38), (1.10, 0.42, 0.82), bevel=0.09)
box("Chest", "dark", (0, 0.84, 3.34), (0.70, 0.14, 0.52))
for s in (1, -1):
    cyl("Chest", "dark", (s * 0.40, 0.66, 3.6), (s * 0.44, 0.78, 4.02), 0.12, 10)
    cyl("Chest", "joint", (s * 0.44, 0.78, 4.0), (s * 0.45, 0.81, 4.10), 0.085, 10)
cyl("Chest", "dark", (0.66, 0.52, 3.6), (0.66, 0.52, 4.18), 0.065, 8)
cyl("Chest", "joint", (0.66, 0.52, 4.18), (0.66, 0.52, 4.98), 0.024, 6)
ball("Chest", "joint", (0.66, 0.52, 4.98), 0.042)

# Head: helmet with a wide glowing visor
cyl("Head", "joint", (0, 0, 3.68), (0, 0, 3.90), 0.17, 10)
box("Head", "plate2", (0, 0.04, 4.08), (0.66, 0.60, 0.46), bevel=0.12)
box("Head", "plate", (0, 0.03, 4.33), (0.62, 0.62, 0.20), taper=(0.62, 0.66), bevel=0.07)
box("Head", "plate", (0, -0.29, 4.30), (0.58, 0.14, 0.09), rot=(0.12, 0, 0), bevel=0.025)
box("Head", "joint", (0, -0.27, 4.12), (0.60, 0.08, 0.30), bevel=0.03)
box("Head", "visor", (0, -0.315, 4.12), (0.50, 0.05, 0.22), taper=(1.08, 1.0), bevel=0.04)
box("Head", "plate", (0, -0.27, 3.93), (0.40, 0.14, 0.14), taper=(1.3, 1.0))
for k in (-1, 0, 1):
    box("Head", "joint", (k * 0.08, -0.35, 3.92), (0.035, 0.02, 0.08), bevel=0.0)
for s in (1, -1):
    cyl("Head", "dark", (s * 0.30, 0, 4.10), (s * 0.41, 0, 4.10), 0.14, 12)
    cyl("Head", "orange", (s * 0.40, 0, 4.10), (s * 0.43, 0, 4.10), 0.055, 8)
    box("Head", "visor", (s * 0.34, -0.22, 4.12), (0.05, 0.12, 0.14), bevel=0.01)

# Arms
for side, s in (("L", 1), ("R", -1)):
    ua, la, hd = "UpperArm." + side, "LowerArm." + side, "Hand." + side
    ball(ua, "joint", (s * 1.02, 0, 3.45), 0.27)
    box(ua, "plate", (s * 1.18, 0, 3.67), (0.66, 0.78, 0.34), rot=(0, s * 0.30, 0), taper=(0.7, 0.8), bevel=0.11)
    box(ua, "plate2", (s * 1.34, 0, 3.40), (0.26, 0.70, 0.38), rot=(0, s * 0.14, 0), bevel=0.07)
    box(ua, "team", (s * 1.20, -0.01, 3.855), (0.14, 0.64, 0.035), rot=(0, s * 0.30, 0), bevel=0.01)
    box(ua, "orange", (s * 1.475, -0.12, 3.42), (0.02, 0.16, 0.10), rot=(0, s * 0.14, 0), bevel=0.005)
    rivets(ua, [(s * 1.20, -0.40, 3.66), (s * 1.38, -0.36, 3.40), (s * 1.0, -0.40, 3.70)])
    cyl(ua, "dark", (s * 1.10, 0, 3.35), (s * 1.34, 0, 2.74), 0.17, 10)
    box(ua, "plate", (s * 1.29, -0.02, 3.03), (0.36, 0.42, 0.40), rot=(0, -s * 0.38, 0))
    ball(la, "joint", (s * 1.34, 0, 2.72), 0.19)
    cyl(la, "steel", (s * 1.34, 0.19, 2.72), (s * 1.34, -0.19, 2.72), 0.09, 8)
    box(la, "plate", (s * 1.42, -0.04, 2.38), (0.44, 0.50, 0.62), rot=(0, -s * 0.18, 0), taper=(0.82, 0.82), bevel=0.09)
    box(la, "plate2", (s * 1.58, -0.04, 2.40), (0.16, 0.36, 0.48), rot=(0, -s * 0.18, 0))
    cyl(la, "steel", (s * 1.28, 0.2, 2.6), (s * 1.44, 0.18, 2.1), 0.045, 6)
    cyl(la, "joint", (s * 1.46, -0.07, 2.12), (s * 1.48, -0.08, 1.96), 0.13, 10)
    box(hd, "dark", (s * 1.49, -0.10, 1.88), (0.28, 0.32, 0.24))
    for k in range(3):
        y = -0.21 + k * 0.11
        box(hd, "plate2", (s * 1.49, y, 1.70), (0.13, 0.085, 0.18), bevel=0.02)
        box(hd, "joint", (s * 1.45, y, 1.58), (0.11, 0.075, 0.12), rot=(0, s * 0.5, 0), bevel=0.015)
    box(hd, "plate2", (s * 1.33, -0.22, 1.82), (0.09, 0.10, 0.20), rot=(0, -s * 0.5, 0), bevel=0.02)

# Legs: heavy thighs, knees with a lamp, flared shins, wide boots
for side, s in (("L", 1), ("R", -1)):
    ul, ll, ft = "UpperLeg." + side, "LowerLeg." + side, "Foot." + side
    ball(ul, "joint", (s * 0.46, 0, 2.24), 0.24)
    cyl(ul, "dark", (s * 0.47, 0, 2.2), (s * 0.66, -0.02, 1.42), 0.19, 10)
    box(ul, "plate", (s * 0.62, -0.07, 1.90), (0.52, 0.56, 0.68), rot=(0, -s * 0.21, 0), taper=(0.9, 0.9), bevel=0.11)
    box(ul, "plate2", (s * 0.87, 0.02, 1.90), (0.14, 0.40, 0.50), rot=(0, -s * 0.21, 0))
    box(ul, "orange", (s * 0.64, -0.365, 1.90), (0.19, 0.025, 0.23), rot=(0, -s * 0.21, 0), bevel=0.01)
    box(ul, "joint", (s * 0.64, -0.38, 1.90), (0.08, 0.02, 0.09), rot=(0, -s * 0.21 + 0.785, 0), bevel=0.0)
    rivets(ul, [(s * 0.46, -0.35, 2.12), (s * 0.80, -0.35, 2.06), (s * 0.57, -0.35, 1.64)])
    cyl(ll, "steel", (s * 0.34, 0, 1.40), (s * 1.0, 0, 1.40), 0.11, 10)
    ball(ll, "joint", (s * 0.66, -0.02, 1.38), 0.22)
    box(ll, "plate", (s * 0.67, -0.34, 1.40), (0.46, 0.24, 0.46), taper=(0.75, 0.8), bevel=0.09)
    # knee lamp: dark bezel, glowing lens, two guard bars
    cyl(ll, "joint", (s * 0.67, -0.43, 1.40), (s * 0.67, -0.50, 1.40), 0.16, 16)
    cyl(ll, "kneeglow", (s * 0.67, -0.48, 1.40), (s * 0.67, -0.525, 1.40), 0.115, 16)
    ball(ll, "kneeglow", (s * 0.67, -0.515, 1.40), 0.085, (1, 0.45, 1))
    for dz in (0.19, -0.19):
        box(ll, "dark", (s * 0.67, -0.47, 1.40 + dz), (0.34, 0.11, 0.07), bevel=0.015)
    box(ll, "dark", (s * 0.71, 0.04, 0.95), (0.34, 0.38, 0.84))
    box(ll, "plate", (s * 0.73, -0.14, 0.86), (0.54, 0.40, 0.76), rot=(0, -s * 0.09, 0), taper=(0.74, 0.8), bevel=0.1)
    box(ll, "plate2", (s * 0.75, 0.24, 0.84), (0.46, 0.28, 0.60), taper=(0.8, 0.8), bevel=0.08)
    box(ll, "joint", (s * 0.73, -0.345, 0.90), (0.12, 0.03, 0.40), bevel=0.01)
    box(ll, "orange", (s * 0.89, -0.335, 0.70), (0.09, 0.025, 0.05), bevel=0.005)
    cyl(ll, "steel", (s * 0.62, 0.34, 1.25), (s * 0.73, 0.34, 0.52), 0.055, 8)
    ball(ft, "joint", (s * 0.76, 0.04, 0.42), 0.19)
    box(ft, "plate2", (s * 0.78, -0.10, 0.22), (0.62, 0.90, 0.30), taper=(0.78, 0.72), bevel=0.09)
    box(ft, "plate", (s * 0.78, -0.42, 0.24), (0.50, 0.32, 0.22), rot=(0.2, 0, 0), bevel=0.06)
    box(ft, "dark", (s * 0.78, -0.10, 0.055), (0.70, 1.02, 0.11), bevel=0.03)
    box(ft, "dark", (s * 0.78, 0.40, 0.22), (0.34, 0.20, 0.28))
    rivets(ft, [(s * 0.98, -0.42, 0.26), (s * 0.58, -0.42, 0.26)])
# holstered sidearm on the left thigh
box("UpperLeg.L", "dark", (0.98, -0.08, 1.86), (0.14, 0.24, 0.62), rot=(0.15, -0.2, 0))
cyl("UpperLeg.L", "joint", (1.02, -0.12, 1.65), (1.10, -0.17, 1.28), 0.05, 8)

# ---------------------------------------------------------------- the long curved sword
GRIP = Vector((-1.49, -0.13, 1.82))
AXIS = Vector((0.55, -0.84, -0.33)).normalized()       # forward and down from the right hand
UP = (Vector((0, 0, 1)) - AXIS * AXIS.z).normalized()
SIDE = AXIS.cross(UP).normalized()
cyl("Hand.R", "joint", GRIP - AXIS * 0.62, GRIP + AXIS * 0.28, 0.062, 8)
for k in range(5):
    p = GRIP + AXIS * (-0.50 + k * 0.17)
    cyl("Hand.R", "dark", p, p + AXIS * 0.055, 0.078, 8)
ball("Hand.R", "steel", GRIP - AXIS * 0.66, 0.092)
guard = GRIP + AXIS * 0.32
cyl("Hand.R", "dark", guard, guard + AXIS * 0.075, 0.21, 14)
cyl("Hand.R", "orange", guard + AXIS * 0.075, guard + AXIS * 0.10, 0.13, 14)

LENGTH, CURVE, SEGS = 3.65, 0.62, 22


def blade_point(t):
    return guard + AXIS * (0.10 + LENGTH * t) + UP * (CURVE * t * t - 0.10 * t)


def strip(mat, lo, hi, thick_lo, thick_hi):
    """A ribbon following the blade curve between heights lo..hi (fractions of the width)."""
    bm = bmesh.new()
    rings = []
    for i in range(SEGS + 1):
        t = i / SEGS
        p = blade_point(t)
        tip = max(0.0, (t - 0.84) / 0.16)
        w = 0.27 * (1.0 - 0.12 * t)
        floor = -0.5 * w + tip * tip * w * 0.96        # the cutting edge sweeps up into the point
        low = max((lo - 0.5) * w, floor)
        high = max((hi - 0.5) * w, low + 0.004)
        k = 1.0 - 0.85 * tip
        rings.append([bm.verts.new(p + UP * z + SIDE * x * k) for x, z in
                      ((thick_lo, low), (thick_hi, high), (-thick_hi, high), (-thick_lo, low))])
    for a, b in zip(rings, rings[1:]):
        for j in range(4):
            bm.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    finish(bm, "Hand.R", mat)


strip("steel", 0.22, 1.0, 0.040, 0.026)     # body of the blade
strip("edge", 0.0, 0.24, 0.016, 0.044)      # glowing cutting edge
strip("dark", 0.93, 1.07, 0.048, 0.030)     # spine

# ---------------------------------------------------------------- rig
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for name, (parent, head) in BONES.items():
    b = arm_data.edit_bones.new(name)
    b.head = head
    b.tail = Vector(head) + Vector((0, 0, 0.2))
    b.roll = 0
    if parent:
        b.parent = arm_data.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")

bpy.ops.object.select_all(action="DESELECT")
for o in PARTS:
    o.select_set(True)
bpy.context.view_layer.objects.active = PARTS[0]
bpy.ops.object.join()
body = PARTS[0]
body.name = "OdachiBody"
body.parent = arm
body.modifiers.new("Armature", "ARMATURE").object = arm

# ---------------------------------------------------------------- animation
FPS = 30
bpy.context.scene.render.fps = FPS


def action(name, keys):
    """keys: [(frame, {bone: (rx, ry, rz) degrees, "@Hips": (x, y, z) offset})]"""
    ad = arm.animation_data_create()
    act = bpy.data.actions.new(name)
    ad.action = act
    used = {k for _, pose in keys for k in pose}
    for frame, pose in keys:
        for k in used:
            bone = arm.pose.bones[k.lstrip("@")]
            if k.startswith("@"):
                x, y, z = pose.get(k, (0, 0, 0))
                bone.location = (x, z, -y)       # bone local: Y is world up, Z is world -Y
                bone.keyframe_insert("location", frame=frame)
            else:
                bone.rotation_mode = "XYZ"
                rx, ry, rz = pose.get(k, (0, 0, 0))
                bone.rotation_euler = [math.radians(v) for v in (rx, ry, rz)]
                bone.keyframe_insert("rotation_euler", frame=frame)
    tr = ad.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, int(keys[0][0]), act)
    tr.mute = True
    ad.action = None
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)


# Idle: slow breathing, sword held low and ready.
idle_a = {"@Hips": (0, 0, 0), "Chest": (0, 0, 0), "Head": (0, 0, 0), "UpperArm.L": (0, 0, 0), "UpperArm.R": (0, 0, 0)}
idle_b = {"@Hips": (0, 0, -0.045), "Chest": (2.0, 0, 0), "Head": (-1.5, 5, 0), "UpperArm.L": (-3, 0, -2), "UpperArm.R": (-3, 0, 2)}
action("Idle", [(1, idle_a), (36, idle_b), (71, idle_a)])

# Run: heavy striding gait, sword carried forward.
run = []
for i in range(9):
    ph = i / 8.0 * math.tau
    s, c = math.sin(ph), math.cos(ph)
    run.append((1 + i * 3, {
        "UpperLeg.L": (-38 * s - 6, 0, 0), "UpperLeg.R": (38 * s - 6, 0, 0),
        "LowerLeg.L": (8 + 52 * max(0, c), 0, 0), "LowerLeg.R": (8 + 52 * max(0, -c), 0, 0),
        "Foot.L": (-6 * s, 0, 0), "Foot.R": (6 * s, 0, 0),
        "Torso": (9, 7 * s, 0), "Chest": (3, 4 * s, 0), "Head": (-9, -9 * s, 0),
        "UpperArm.L": (30 * s, 0, 0), "LowerArm.L": (-22, 0, 0),
        "UpperArm.R": (10 - 9 * s, 0, 0), "LowerArm.R": (-8, 0, 0),
        "@Hips": (0, 0, -0.10 + 0.13 * abs(c)),
    }))
action("Run", run)

# SwordSlash: coil the blade high over the right shoulder, then cut across the front.
action("SwordSlash", [
    (1, {}),
    (6, {"Torso": (-4, -28, 0), "Chest": (-4, -16, 0), "Head": (0, 36, 0),
         "UpperArm.R": (-95, -35, -20), "LowerArm.R": (-55, 0, 0), "Hand.R": (-20, 0, 0),
         "UpperArm.L": (20, 0, 18), "UpperLeg.L": (-14, 0, 0), "UpperLeg.R": (12, 0, 0),
         "@Hips": (0, 0, -0.05)}),
    (10, {"Torso": (10, 30, 0), "Chest": (6, 20, 0), "Head": (-6, -40, 0),
          "UpperArm.R": (-55, 45, 10), "LowerArm.R": (-12, 0, 0), "Hand.R": (20, 25, 0),
          "UpperArm.L": (28, 0, 26), "UpperLeg.L": (-24, 0, 0), "UpperLeg.R": (20, 0, 0),
          "LowerLeg.L": (24, 0, 0), "@Hips": (0, -0.12, -0.14)}),
    (13, {"Torso": (11, 40, 0), "Chest": (6, 24, 0), "Head": (-6, -52, 0),
          "UpperArm.R": (-30, 62, 14), "LowerArm.R": (-8, 0, 0), "Hand.R": (25, 35, 0),
          "UpperArm.L": (30, 0, 26), "UpperLeg.L": (-24, 0, 0), "UpperLeg.R": (20, 0, 0),
          "LowerLeg.L": (24, 0, 0), "@Hips": (0, -0.12, -0.14)}),
    (21, {}),
])

action("Jump", [
    (1, {}),
    (6, {"Torso": (16, 0, 0), "UpperLeg.L": (-45, 0, 0), "UpperLeg.R": (-10, 0, 0), "LowerLeg.L": (70, 0, 0),
         "LowerLeg.R": (45, 0, 0), "UpperArm.R": (45, 0, -15), "UpperArm.L": (30, 0, 20), "Head": (-14, 0, 0)}),
    (20, {}),
])

# Death: knees give out, he topples forward onto the ground.
action("Death", [
    (1, {}),
    (12, {"@Hips": (0, 0, -0.6), "UpperLeg.L": (-50, 0, 0), "UpperLeg.R": (-42, 0, 0), "LowerLeg.L": (95, 0, 0),
          "LowerLeg.R": (90, 0, 0), "Foot.L": (-40, 0, 0), "Foot.R": (-40, 0, 0), "Torso": (14, 0, 0), "Head": (20, 0, 0),
          "UpperArm.L": (-20, 0, 12), "UpperArm.R": (-20, 0, -12)}),
    (30, {"@Hips": (0, -0.5, -1.65), "Hips": (68, 0, 8), "UpperLeg.L": (-60, 0, 0), "UpperLeg.R": (-52, 0, 0),
          "LowerLeg.L": (100, 0, 0), "LowerLeg.R": (88, 0, 0), "Torso": (12, 0, 0), "Head": (10, 25, 0),
          "UpperArm.L": (-85, 0, 30), "UpperArm.R": (-60, 0, -35)}),
])

for tr in arm.animation_data.nla_tracks:
    tr.mute = False

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=True,
                          export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_yup=True)
body.data.calc_loop_triangles()
print("ODACHI tris:", len(body.data.loop_triangles))

# ---------------------------------------------------------------- preview render
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if "--preview" in argv:
    path = argv[argv.index("--preview") + 1]
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 40
    sc.render.resolution_x = sc.render.resolution_y = 900
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.5, 0.5, 0.52, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85
    for rot, e in (((0.8, 0, 0.6), 3.2), ((1.0, 0, -1.9), 1.6)):
        L = bpy.data.lights.new("sun", "SUN")
        L.energy = e
        o = bpy.data.objects.new("sun", L)
        o.rotation_euler = rot
        sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c")
    cam.lens = 70
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    target = Vector((-0.25, -0.5, 2.35))
    yaw = math.radians(float(argv[argv.index("--yaw") + 1]) if "--yaw" in argv else 14)
    co.location = target + Vector((math.sin(yaw), -math.cos(yaw), 0.12)) * 12.5
    co.rotation_euler = (target - co.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
