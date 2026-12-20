# BELLOWS — foundry frame kit. Run: blender -b --python tools/kits/bellows.py -- [--preview out.png]
# Slots (each in tiers 0-3, swapped in game as the matching item family is upgraded):
#   boiler  (core)    riveted furnace boiler on the back
#   fuel    (energy)  bellows / fuel plant on the left hip
#   lance   (melee)   flame lance on the right arm
#   armour  (plating) chest heat shield, plus _L / _R shoulder pieces
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kitlib as K
from kitlib import Piece
from mathutils import Vector

PI = math.pi


# --- Boiler (core) -------------------------------------------------------------------------------
def boiler(t):
    p = Piece("boiler_t%d" % t)
    R = 0.6 + 0.04 * t
    # Drum: riveted iron shell with copper bands and a dark smokebox cap.
    p.cyl(R, 1.45, (0, 0.3, 0), "iron", segs=32)
    for y in [-0.3, 0.3, 0.88]:
        p.band(R, y, "copper", th=0.1)
        p.rivet_ring(R + 0.035, y, 18, 0.028, "brass")
    p.cyl(R + 0.05, 0.12, (0, -0.44, 0), "dark", segs=32)
    p.dome(R + 0.02, (0, 1.02, 0), "dark", h=0.28, segs=32)
    p.rivet_ring(R + 0.01, 1.03, 20, 0.026, "brass")
    # Saddle straps that hold it to the chest (front, +Z).
    for x in [-0.32, 0.32]:
        p.box((0.12, 1.2, 0.1), (x, 0.3, R + 0.05), "dark")
        p.box((0.16, 0.12, 0.35), (x, 0.85, R - 0.08), "iron")
    # Firebox on the back face: an iron door frame, a glowing grate behind bars, a latch.
    door = (0, 0.05, -R - 0.02)
    p.box((0.62, 0.58, 0.1), door, "dark")
    p.box((0.48, 0.42, 0.04), (0, 0.05, -R - 0.08), "glow_hot")
    for j in range(5):
        p.box((0.04, 0.46, 0.06), (-0.18 + j * 0.09, 0.05, -R - 0.1), "iron")
    p.cyl(0.05, 0.14, (0.33, 0.05, -R - 0.1), "brass", axis="z", segs=10)
    for y in [-0.18, 0.28]:
        p.cyl(0.04, 0.16, (-0.33, y, -R - 0.06), "brass", segs=8)   # hinges
    fire = p.sub((0, 0.05, -R - 0.06), "flicker-y-25-1300")
    fire.box((0.42, 0.36, 0.02), (0, 0.05, -R - 0.06), "glow_hot")
    # Chimney.
    stacks = [(0.15, -0.1)] if t < 2 else ([(0.3, -0.12), (-0.3, -0.12)] if t == 2 else [(0.34, -0.16), (-0.34, -0.16), (0.0, 0.18)])
    for sx, sz in stacks:
        h = 1.25 + 0.15 * t
        p.cyl(0.17, h, (sx, 1.15 + h * 0.5, sz), "iron", segs=20, r2=0.15)
        p.band(0.16, 1.15 + h * 0.35, "brass", th=0.06, center=(sx, 0, sz))
        p.cyl(0.26, 0.16, (sx, 1.15 + h + 0.02, sz), "dark", segs=20, r2=0.19)      # flared crown
        p.torus(0.24, 0.03, (sx, 1.15 + h + 0.1, sz), "brass", segs=20, rsegs=6)
        if t >= 3:   # spark arrester cage
            for k in range(6):
                a = 2 * PI * k / 6
                p.tube([(sx + math.cos(a) * 0.2, 1.15 + h + 0.1, sz + math.sin(a) * 0.2),
                        (sx + math.cos(a) * 0.1, 1.15 + h + 0.4, sz + math.sin(a) * 0.1)], 0.018, "iron", segs=5, smooth=0)
        p.marker("steam", (sx, 1.15 + h + 0.2, sz), 0.6 + 0.15 * t)
    p.gauge(0.14, (R * 0.72, 0.65, -R * 0.72), (0, PI + 0.78, 0))
    if t >= 1:
        # Steam dome, safety valve with weighted lever, whistle and a second gauge.
        p.dome(0.24, (-0.15, 1.24, 0.1), "brass", h=0.3)
        p.cyl(0.06, 0.3, (0.18, 1.35, 0.2), "brass", segs=10)
        p.box((0.5, 0.04, 0.05), (0.32, 1.5, 0.2), "iron", rot=(0, 0, -0.15))
        p.sphere(0.07, (0.55, 1.46, 0.2), "iron")
        p.cyl(0.04, 0.35, (-0.38, 1.3, 0.25), "brass", segs=10)
        p.cyl(0.07, 0.12, (-0.38, 1.5, 0.25), "brass", segs=12, r2=0.05)
        p.gauge(0.12, (-R * 0.72, 0.65, -R * 0.72), (0, PI - 0.78, 0))
    if t >= 2:
        # Superheater: a copper coil wound round the drum, fed by a pipe from the firebox.
        p.helix(R + 0.1, 0.035, -0.2, 0.75, 3.0, "copper")
        p.tube([(R * 0.7, -0.3, -R * 0.75), (R + 0.15, -0.35, -0.2), (R + 0.12, -0.2, 0.0)], 0.04, "copper")
        p.box((0.7, 0.12, 0.45), (0, -0.56, -R + 0.1), "dark")          # ash pan
        p.box((0.6, 0.04, 0.3), (0, -0.63, -R + 0.05), "glow_hot")
    if t >= 3:
        # Twin side drums in an iron frame, and a flyball governor that spins on the dome.
        for sx in [-1, 1]:
            c = (sx * (R + 0.42), 0.35, -0.05)
            p.cyl(0.3, 1.05, c, "copper", segs=24)
            p.dome(0.3, (c[0], 0.875, c[2]), "brass", h=0.15)
            p.band(0.3, -0.05, "brass", center=c)
            p.band(0.3, 0.55, "brass", center=c)
            p.tube([(c[0], 0.75, c[2]), (sx * R * 0.6, 1.1, 0.0)], 0.045, "copper")
            for y in [-0.15, 0.7]:
                p.box((0.6, 0.08, 0.08), (sx * (R + 0.2), y, -0.05), "dark")
        gov = p.sub((-0.15, 1.6, 0.1), "spin-y-450-0")
        gov.cyl(0.03, 0.5, (-0.15, 1.75, 0.1), "brass", segs=8)
        for a in [0, PI]:
            ex = Vector((math.cos(a) * 0.22, 0, math.sin(a) * 0.22))
            gov.tube([(-0.15, 1.95, 0.1), (-0.15 + ex.x, 1.75, 0.1 + ex.z)], 0.015, "steel", segs=5, smooth=0)
            gov.sphere(0.07, (-0.15 + ex.x, 1.72, 0.1 + ex.z), "brass")
    return p


# --- Fuel plant (energy) ---------------------------------------------------------------------------
def fuel(t):
    p = Piece("fuel_t%d" % t)
    # Bellows: leather accordion between brass boards; it pumps.
    bel = p.sub((0, 0, 0), "throb-y-10-400")
    bel.box((0.08, 0.62, 0.52), (0.0, 0, 0), "brass")
    for j in range(5):
        bel.box((0.07, 0.54 - j * 0.025, 0.46 - j * 0.025), (0.07 + j * 0.065, 0, 0), "leather")
    bel.box((0.08, 0.62, 0.52), (0.4, 0, 0), "brass")
    bel.cyl(0.05, 0.2, (0.5, 0.0, 0.0), "brass", axis="x", segs=10, r2=0.03)
    p.rivets((0.0, 0.28, -0.22), (0.0, 0.28, 0.22), 4, 0.022, "iron")
    p.tube([(0.52, 0.0, 0.0), (0.6, 0.2, 0.25), (0.35, 0.45, 0.5)], 0.045, "rubber")
    if t >= 1:
        # Copper fuel tank with an amber sight glass.
        tank = (0.35, 0.65, -0.05)
        p.cyl(0.24, 0.8, tank, "copper", axis="z", segs=24)
        p.cyl(0.25, 0.06, (tank[0], tank[1], tank[2] - 0.3), "brass", axis="z", segs=24)
        p.cyl(0.25, 0.06, (tank[0], tank[1], tank[2] + 0.3), "brass", axis="z", segs=24)
        p.box((0.05, 0.12, 0.5), (tank[0] + 0.24, tank[1], tank[2]), "glass_amber")
        p.box((0.06, 0.16, 0.56), (tank[0] + 0.22, tank[1], tank[2]), "dark")
        p.cyl(0.07, 0.12, (tank[0], tank[1] + 0.27, tank[2]), "brass", segs=10)
    if t >= 2:
        # Second tank, iron straps and a hand pump that works up and down.
        tank2 = (0.35, 0.65, -0.05)
        p.cyl(0.2, 0.7, (tank2[0] + 0.05, tank2[1] - 0.45, tank2[2]), "copper", axis="z", segs=24)
        for z in [-0.22, 0.2]:
            p.torus(0.27, 0.03, (tank2[0], tank2[1] - 0.2, tank2[2] + z), "dark", axis="z", segs=24, rsegs=6)
        p.cyl(0.06, 0.5, (0.65, 0.7, 0.25), "iron", segs=10)
        pump = p.sub((0.65, 0.95, 0.25), "piston-y-12-500-0")
        pump.cyl(0.025, 0.4, (0.65, 1.05, 0.25), "steel", segs=8)
        pump.box((0.22, 0.04, 0.05), (0.65, 1.25, 0.25), "brass")
        p.valve_wheel(0.11, (0.35, 0.65, 0.42), "brass", axis="z")
    if t >= 3:
        # Pressurised oil sphere with riveted bands and hoses that swing as Bellows moves.
        c = (0.42, 1.25, -0.1)
        p.sphere(0.34, c, "copper", segs=24, rings=14)
        p.torus(0.345, 0.03, c, "brass", segs=28, rsegs=6)
        p.torus(0.345, 0.03, c, "brass", axis="x", segs=28, rsegs=6)
        p.rivet_ring(0.35, 0.0, 14, 0.022, "brass", center=c)
        p.gauge(0.1, (c[0] + 0.3, c[1] + 0.1, c[2]), (0, PI / 2, 0))
        for k, dz in enumerate([-0.15, 0.15]):
            h = p.sub((0.55, 1.05, dz), "swing-x-220-70")
            h.tube([(0.55, 1.05, dz), (0.75, 0.7, dz * 1.6), (0.7, 0.3, dz * 1.4), (0.55, 0.0, dz)], 0.035, "rubber")
            h.cyl(0.05, 0.1, (0.55, 0.0, dz), "brass", segs=10)
    return p


# --- Flame lance (melee) ---------------------------------------------------------------------------
def lance(t):
    p = Piece("lance_t%d" % t)
    # Fuel chamber at the elbow, banded.
    p.cyl(0.28, 0.75, (0, 0, -0.35), "copper", axis="z", segs=24)
    for z in [-0.08, -0.62]:
        p.cyl(0.31, 0.07, (0, 0, z), "brass", axis="z", segs=24)
    p.rivet_ring(0.3, -0.35, 12, 0.022, "brass", axis="z")
    p.gauge(0.09, (0.0, 0.3, -0.35), (-PI / 2, 0, 0))
    gun = p.sub((0, 0, 0), "recoil-z-14-0")
    L = 1.4 + 0.3 * min(t, 2)
    barrels = [(0.0, 0.0)] if t < 2 else ([(-0.13, 0.0), (0.13, 0.0)] if t == 2 else [])
    for bx, by in barrels:
        gun.cyl(0.13 if t >= 2 else 0.15, L, (bx, by, L * 0.5), "iron", axis="z", segs=20)
        for z in [0.3 + i * 0.34 for i in range(int((L - 0.4) / 0.34))]:
            gun.cyl(0.19 if t >= 2 else 0.2, 0.035, (bx, by, z), "iron", axis="z", segs=20)   # cooling fins
        gun.cyl(0.27 if t < 2 else 0.2, 0.38, (bx, by, L + 0.12), "brass", axis="z", segs=24, r2=0.17 if t < 2 else 0.13)
        gun.cyl(0.15 if t < 2 else 0.11, 0.06, (bx, by, L + 0.32), "dark", axis="z", segs=20)
    if t >= 3:
        # Rotary three-barrel cluster around a central spindle.
        rot = gun.sub((0, 0, 0.9), "spin-z-250-0")
        rot.cyl(0.08, 2.0, (0, 0, 1.0), "steel", axis="z", segs=12)
        for k in range(3):
            a = 2 * PI * k / 3 + PI / 2
            bx, by = math.cos(a) * 0.17, math.sin(a) * 0.17
            rot.cyl(0.1, 1.9, (bx, by, 1.0), "iron", axis="z", segs=16)
            rot.cyl(0.14, 0.28, (bx, by, 2.0), "brass", axis="z", segs=16, r2=0.1)
        for z in [0.35, 1.0, 1.6]:
            rot.cyl(0.32, 0.06, (0, 0, z), "dark", axis="z", segs=24)
        gun.box((0.52, 0.05, 1.3), (0, 0.34, 0.95), "iron")                                  # heat shield
        for k in range(4):
            gun.box((0.36, 0.02, 0.06), (0, 0.37, 0.5 + k * 0.28), "glow_hot")
        gun.cyl(0.24, 0.5, (0, -0.35, 0.1), "copper", axis="z", segs=20)                      # drum canister
        L = 2.0
    # Pilot flame at the muzzle.
    pz = L + (0.32 if t < 3 else 0.25)
    pil = gun.sub((0, -0.2, pz + 0.1), "flicker-z-35-1700")
    pil.sphere(0.1, (0, -0.2, pz + 0.12), "glow_hot", scl=(0.8, 0.8, 1.7), segs=12, rings=8)
    gun.cyl(0.025, 0.3, (0, -0.2, pz - 0.15), "steel", axis="z", segs=6)
    # Fuel line from the chamber.
    gun.tube([(0, -0.15, -0.6), (0, -0.32, 0.2), (0, -0.14, 1.0)], 0.055, "rubber")
    if t >= 1:
        # Igniter cage around the muzzle and a forward grip.
        cz = L + 0.15
        for k in range(6):
            a = 2 * PI * k / 6
            gun.tube([(math.cos(a) * 0.3, math.sin(a) * 0.3, cz - 0.3), (math.cos(a) * 0.24, math.sin(a) * 0.24, cz + 0.25)], 0.018, "steel", segs=5, smooth=0)
        gun.torus(0.3, 0.025, (0, 0, cz - 0.3), "brass", axis="z", segs=20, rsegs=6)
        gun.torus(0.24, 0.025, (0, 0, cz + 0.25), "brass", axis="z", segs=20, rsegs=6)
        gun.box((0.08, 0.3, 0.1), (0, -0.3, 0.55), "dark", rot=(0.25, 0, 0))
    if t >= 2:
        # Bayonet blade slung under the barrels.
        gun.box((0.05, 0.12, 1.1), (0, -0.32, L * 0.6), "steel")
        gun.wedge((0.12, 0.4, 0.05), (0, -0.32, L * 0.6 + 0.75), "steel", rot=(PI / 2, 0, 0))
        gun.box((0.2, 0.1, 0.12), (0, -0.25, 0.4), "brass")
    return p


# --- Armour (plating) ------------------------------------------------------------------------------
def armour(t):
    p = Piece("armour_t%d" % t)
    # Chest heat shield: a curved riveted iron plate with glowing vent slots.
    w = 1.0 + 0.12 * t
    p.box((w, 0.78 + 0.1 * t, 0.1), (0, 0, 0), "iron")
    p.box((w + 0.06, 0.06, 0.14), (0, 0.4 + 0.05 * t, 0), "brass")
    p.box((w + 0.06, 0.06, 0.14), (0, -0.4 - 0.05 * t, 0), "brass")
    p.rivets((-w * 0.45, 0.32, 0.06), (w * 0.45, 0.32, 0.06), 7, 0.025, "brass")
    p.rivets((-w * 0.45, -0.32, 0.06), (w * 0.45, -0.32, 0.06), 7, 0.025, "brass")
    for j in range(3):
        p.box((0.66, 0.05, 0.04), (0, -0.16 + j * 0.16, 0.07), "glow_hot")
        p.box((0.7, 0.025, 0.06), (0, -0.13 + j * 0.16, 0.08), "dark")
    if t >= 1:
        p.box((w * 0.55, 0.18, 0.06), (0, 0.18, 0.1), "enamel")   # team-coloured nameplate
    if t >= 2:
        # Firebrick apron hanging below.
        for x in [-0.32, 0.0, 0.32]:
            p.box((0.3, 0.32, 0.08), (x, -0.62, 0.02), "firebrick")
            p.box((0.3, 0.02, 0.09), (x, -0.62, 0.03), "glow_hot")
    if t >= 3:
        # Furnace mouth grille in the centre.
        p.cyl(0.22, 0.12, (0, 0.0, 0.1), "dark", axis="z", segs=24)
        p.cyl(0.17, 0.05, (0, 0.0, 0.15), "glow_hot", axis="z", segs=24)
        for k in range(4):
            p.box((0.36, 0.03, 0.04), (0, -0.12 + k * 0.08, 0.18), "iron")
    return p


def pauldron(t, side):
    p = Piece("armour_t%d_%s" % (t, "L" if side > 0 else "R"))
    if t == 0:
        # Just a riveted shoulder cap at tier 0.
        p.dome(0.34, (0, 0, 0), "iron", h=0.22)
        p.torus(0.34, 0.03, (0, 0.0, 0), "brass", segs=24, rsegs=6)
        return p
    s = 0.78 + 0.1 * (t - 1)
    p.dome(0.55 * s, (0, 0, 0), "iron", h=0.3 * s, segs=28)
    p.torus(0.56 * s, 0.04, (0, 0.0, 0), "brass", segs=28, rsegs=8)
    p.rivet_ring(0.5 * s, 0.08, 12, 0.026, "brass")
    p.box((0.1, 0.1, 0.85 * s), (0, 0.27 * s, 0), "dark")                               # ridge
    for j in range(2):
        lame = (side * (0.55 + 0.17 * j) * s, -0.13 - 0.15 * j, 0)
        p.box((0.28, 0.16, 0.95 * s - 0.1 * j), lame, "iron", rot=(0, 0, -0.55 * side))
    p.box((0.5 * s, 0.05, 0.3), (side * 0.15, 0.2 * s, 0.25), "enamel", rot=(0.35, 0, 0))
    if t >= 2:
        # Chains slung from the pauldron: they swing with momentum.
        for z in [-0.25, 0.25]:
            ch = p.sub((side * 0.75 * s, -0.25, z), "swing-x-160-60")
            ch.chain((side * 0.75 * s, -0.25, z), (side * 0.8 * s, -0.95, z), link=0.08, m="steel")
            ch.box((0.12, 0.12, 0.12), (side * 0.8 * s, -1.0, z), "iron")
    if t >= 3:
        # A stub smokestack on each shoulder.
        p.cyl(0.1, 0.55, (-side * 0.15, 0.55, -0.3), "iron", segs=14, r2=0.08)
        p.cyl(0.15, 0.1, (-side * 0.15, 0.85, -0.3), "dark", segs=14, r2=0.11)
        p.marker("steam", (-side * 0.15, 0.95, -0.3), 0.35)
    return p


def build_all():
    roots = []
    for t in range(4):
        roots.append(boiler(t).emit())
        roots.append(fuel(t).emit())
        roots.append(lance(t).emit())
        roots.append(armour(t).emit())
        roots.append(pauldron(t, 1).emit())
        roots.append(pauldron(t, -1).emit())
    return roots


if __name__ == "__main__":
    import bpy
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    K.reset()
    roots = build_all()
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "kits", "bellows.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    K.export(os.path.abspath(out))
    print("EXPORTED", os.path.abspath(out))
    if "--preview" in argv:
        # Lay out the four tiers of each slot in a grid for a visual check.
        for r in roots:
            n = r.name
            t = int(n.split("_t")[1][0])
            row = {"boiler": 0, "fuel": 1, "lance": 2, "armour": 3}[n.split("_t")[0]]
            r.location = (t * 3.2, row * 3.4, 0)
            if n.endswith("_L"):
                r.location = (t * 3.2 + 1.0, row * 3.4, 1.2)
            if n.endswith("_R"):
                r.location = (t * 3.2 - 1.0, row * 3.4, 1.2)
        K.preview(roots, argv[argv.index("--preview") + 1], cam=(4.8, -9.5, 14.0), look=(4.8, 5.0, 0.0), res=(1400, 1100))
