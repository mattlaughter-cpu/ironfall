# ICEBOX — cryo frame kit. Run: blender -b --python tools/kits/icebox.py -- [--preview out.png]
# Slots (tiers 0-3, swapped in game as the matching item family is upgraded):
#   tank     (core)     coolant plant on the back
#   emitter  (energy)   freeze-ray emitter on the right arm
#   armour   (plating)  chest plate, plus _L / _R shoulder pieces
#   jets     (mobility) cryo jets on the lower back, plus _FL / _FR skates under the feet
import sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kitlib as K
from kitlib import Piece
from mathutils import Vector

PI = math.pi


def frost_crown(p, center, R, n, h, seed, m="frost"):
    rnd = random.Random(seed)
    for k in range(n):
        a = 2 * PI * k / n + rnd.uniform(-0.2, 0.2)
        hh = h * rnd.uniform(0.6, 1.25)
        p.crystal(0.1 + 0.05 * rnd.random(), hh,
                  (center[0] + math.cos(a) * R, center[1], center[2] + math.sin(a) * R), m,
                  rot=(math.sin(a) * 0.35, 0, -math.cos(a) * 0.35))


def tank_unit(p, c, R, H, coil_anim=True, seed=1):
    """A glass coolant cylinder with steel cages, glowing fluid and a turning coil."""
    x, y, z = c
    p.cyl(R, H, c, "glass_ice", segs=28)
    p.cyl(R * 0.82, H * 0.9, (x, y - H * 0.02, z), "glow_ice", segs=20)                 # fluid column
    p.cyl(R + 0.06, 0.16, (x, y - H * 0.5 - 0.02, z), "iron", segs=28)
    p.cyl(R + 0.06, 0.16, (x, y + H * 0.5 + 0.02, z), "iron", segs=28, r2=R * 0.7)
    for yy in [-H * 0.25, H * 0.2]:
        p.band(R, yy, "steel", th=0.06, depth=0.02, center=(x, y, z))
    for k in range(4):   # cage rods
        a = 2 * PI * k / 4 + PI / 4
        p.cyl(0.025, H, (x + math.cos(a) * (R + 0.03), y, z + math.sin(a) * (R + 0.03)), "steel", segs=6)
    p.rivet_ring(R + 0.05, -H * 0.5 - 0.02, 12, 0.02, "brass", center=(x, y, z))
    if coil_anim:
        coil = p.sub((x, y, z), "spin-y-120-0")
        coil.helix(R * 0.45, 0.03, y - H * 0.4, y + H * 0.4, 4.0, "glow_ice", center=(x, 0, z))
    frost_crown(p, (x, y + H * 0.5 + 0.08, z), R * 0.75, 7, 0.32, seed)


# --- Coolant plant (core) --------------------------------------------------------------------------
def tank(t):
    p = Piece("tank_t%d" % t)
    # Back plate the plant is bolted to.
    p.box((1.1 + 0.2 * t, 1.5, 0.1), (0, 0.3, 0.55), "iron")
    p.rivets((-0.45 - 0.1 * t, 0.95, 0.61), (0.45 + 0.1 * t, 0.95, 0.61), 6, 0.025, "brass")
    p.rivets((-0.45 - 0.1 * t, -0.35, 0.61), (0.45 + 0.1 * t, -0.35, 0.61), 6, 0.025, "brass")
    if t < 2:
        tank_unit(p, (0, 0.3, 0), 0.55, 1.5)
    elif t == 2:
        tank_unit(p, (-0.36, 0.3, 0), 0.38, 1.4, seed=2)
        tank_unit(p, (0.36, 0.3, 0), 0.38, 1.4, seed=3)
        # Radiator fins between the pair.
        for k in range(7):
            p.box((0.02, 1.0, 0.36), (-0.09 + k * 0.03, 0.3, -0.05), "steel")
    else:
        tank_unit(p, (0, 0.45, -0.1), 0.48, 1.7, seed=4)
        tank_unit(p, (-0.62, 0.15, 0.05), 0.28, 1.1, coil_anim=False, seed=5)
        tank_unit(p, (0.62, 0.15, 0.05), 0.28, 1.1, coil_anim=False, seed=6)
        for sx in [-1, 1]:
            p.tube([(sx * 0.62, 0.75, 0.05), (sx * 0.4, 1.15, -0.05), (sx * 0.2, 1.35, -0.1)], 0.045, "copper")
        # Condenser fan on top.
        p.cyl(0.36, 0.12, (0, 1.42, -0.1), "iron", segs=28)
        p.torus(0.36, 0.035, (0, 1.5, -0.1), "brass", segs=28, rsegs=6)
        fan = p.sub((0, 1.52, -0.1), "spin-y-900-0")
        for k in range(6):
            a = 2 * PI * k / 6
            fan.box((0.3, 0.02, 0.1), (math.cos(a) * 0.17, 1.52, -0.1 + math.sin(a) * 0.17), "steel", rot=(0.35, -a, 0))
        fan.cyl(0.07, 0.06, (0, 1.53, -0.1), "brass", segs=12)
        p.marker("frost", (0, 1.6, -0.1), 0.8)
    p.gauge(0.14, (0.0, 0.15 if t < 3 else -0.25, -0.62 if t < 2 else -0.55), (0, PI, 0), face="gauge_face")
    if t >= 1:
        # Compressor at the base, its piston pumping, with copper refrigerant lines.
        p.box((0.8, 0.34, 0.5), (0, -0.62, 0.15), "dark")
        p.box((0.84, 0.06, 0.54), (0, -0.45, 0.15), "brass")
        for k in range(5):
            p.box((0.03, 0.26, 0.4), (-0.3 + k * 0.15, -0.62, -0.12), "steel")              # cooling fins
        p.cyl(0.1, 0.3, (0.3, -0.3, 0.15), "iron", segs=14)
        pis = p.sub((0.3, -0.15, 0.15), "piston-y-10-600-0")
        pis.cyl(0.05, 0.3, (0.3, -0.05, 0.15), "steel", segs=10)
        pis.cyl(0.08, 0.06, (0.3, 0.1, 0.15), "brass", segs=12)
        p.tube([(-0.3, -0.45, -0.1), (-0.55, -0.2, -0.25), (-0.5, 0.5, -0.35), (-0.25, 0.9, -0.3)], 0.035, "copper")
        p.marker("frost", (0, -0.75, -0.1), 0.4)
    return p


# --- Freeze-ray emitter (energy) ------------------------------------------------------------------
def emitter(t):
    p = Piece("emitter_t%d" % t)
    p.cyl(0.3, 0.8, (0, 0, -0.35), "iron", axis="z", segs=24)
    for z in [-0.1, -0.62]:
        p.cyl(0.33, 0.07, (0, 0, z), "steel", axis="z", segs=24)
    p.rivet_ring(0.31, -0.35, 12, 0.02, "brass", axis="z")
    gun = p.sub((0, 0, 0), "recoil-z-8-0")
    L = 1.15 + 0.2 * min(t, 2)
    gun.cyl(0.17, L, (0, 0, L * 0.5), "dark", axis="z", segs=20)
    for k in range(int(L / 0.3)):
        gun.cyl(0.22, 0.05, (0, 0, 0.3 + k * 0.3), "frost", axis="z", segs=20)              # frosted ribs
    gun.cyl(0.3, 0.3, (0, 0, L + 0.05), "steel", axis="z", segs=24, r2=0.2)
    pr = gun.sub((0, 0, L + 0.32), "flicker-z-20-900")
    pr.crystal(0.24, 0.55, (0, 0, L + 0.15), "glow_ice", rot=(PI / 2, 0, 0))
    for k in range(4):
        a = 2 * PI * k / 4 + 0.4
        gun.crystal(0.09, 0.45, (math.cos(a) * 0.22, math.sin(a) * 0.22, L + 0.05), "frost", rot=(PI / 2 - 0.25, 0, a))
    gun.tube([(0, -0.24, -0.55), (0, -0.4, 0.3), (0, -0.13, 1.05)], 0.055, "rubber")
    if t >= 1:
        # Focusing rings with lenses.
        for k in range(3):
            z = L - 0.45 + k * 0.17
            gun.torus(0.26 - 0.02 * k, 0.03, (0, 0, z), "brass", axis="z", segs=24, rsegs=6)
        gun.cyl(0.15, 0.03, (0, 0, L - 0.2), "glass_ice", axis="z", segs=20)
    if t >= 2:
        # Copper cooling coil wound round the barrel, and capacitor jars on top.
        gun.helix(0.25, 0.028, 0.25, L - 0.55, 5.0, "copper", axis="z")
        for k in range(2):
            z = 0.15 + k * 0.35
            gun.cyl(0.1, 0.3, (0, 0.33, z), "glass_ice", segs=16)
            gun.cyl(0.06, 0.22, (0, 0.33, z), "glow_ice", segs=10)
            gun.cyl(0.11, 0.05, (0, 0.5, z), "brass", segs=16)
            gun.cyl(0.11, 0.05, (0, 0.17, z), "brass", segs=16)
    if t >= 3:
        # Crystal array: three prisms orbit the muzzle.
        orb = gun.sub((0, 0, L + 0.2), "spin-z-150-0")
        for k in range(3):
            a = 2 * PI * k / 3
            orb.crystal(0.14, 0.6, (math.cos(a) * 0.36, math.sin(a) * 0.36, L - 0.05), "glow_ice", rot=(PI / 2 - 0.15, 0, a))
        gun.torus(0.4, 0.035, (0, 0, L - 0.05), "steel", axis="z", segs=28, rsegs=6)
        gun.marker("frost", (0, 0, L + 0.4), 0.4)
    return p


# --- Armour (plating) ------------------------------------------------------------------------------
def armour(t):
    p = Piece("armour_t%d" % t)
    if t == 0:
        p.box((0.6, 0.35, 0.06), (0, 0.1, 0), "steel")                                    # small grille
        for k in range(4):
            p.box((0.5, 0.03, 0.04), (0, -0.02 + k * 0.08, 0.04), "glow_ice")
        return p
    w = 0.95 + 0.12 * t
    p.box((w, 0.8 + 0.08 * t, 0.1), (0, 0, 0), "enamel")
    p.box((w + 0.06, 0.06, 0.14), (0, 0.42 + 0.04 * t, 0), "steel")
    p.box((w + 0.06, 0.06, 0.14), (0, -0.42 - 0.04 * t, 0), "steel")
    p.rivets((-w * 0.45, 0.33, 0.06), (w * 0.45, 0.33, 0.06), 7, 0.024, "steel")
    rnd = random.Random(10 + t)
    for k in range(9 + 4 * t):   # rime: frost crusting the plate edges
        x = rnd.uniform(-w * 0.5, w * 0.5)
        y = rnd.choice([-1, 1]) * rnd.uniform(0.25, 0.4 + 0.04 * t)
        p.crystal(0.06, rnd.uniform(0.1, 0.22), (x, y, 0.05), "frost", rot=(PI / 2 + rnd.uniform(-0.6, 0.6), 0, rnd.uniform(-0.8, 0.8)))
    p.cyl(0.18, 0.1, (0, 0.0, 0.06), "steel", axis="z", segs=24)
    p.cyl(0.13, 0.05, (0, 0.0, 0.1), "glow_ice", axis="z", segs=24)
    if t >= 3:
        # Rime collar: a high crest of ice behind the head.
        frost_crown(p, (0, 0.55, -0.35), 0.45, 11, 0.6, 21)
        p.cyl(0.24, 0.12, (0, 0.0, 0.12), "glass_ice", axis="z", segs=24)
    return p


def pauldron(t, side):
    p = Piece("armour_t%d_%s" % (t, "L" if side > 0 else "R"))
    # Frosted shoulder vent (always).
    p.cyl(0.2, 0.5, (0, 0, 0), "iron", segs=14)
    p.cyl(0.24, 0.07, (0, 0.25, 0), "frost", segs=14)
    p.cyl(0.14, 0.04, (0, 0.29, 0), "glow_ice", segs=14)
    p.marker("frost", (0, 0.35, 0), 0.25)
    if t >= 2:
        s = 0.78 + 0.1 * (t - 2)
        p.dome(0.52 * s, (0, 0.05, 0), "steel", h=0.26 * s, segs=28)
        p.torus(0.53 * s, 0.04, (0, 0.05, 0), "frost", segs=28, rsegs=6)
        p.cyl(0.2, 0.5, (0, 0.2, 0), "iron", segs=14)
        p.cyl(0.24, 0.07, (0, 0.45, 0), "frost", segs=14)
        for j in range(2):
            p.box((0.26, 0.14, 0.9 - 0.1 * j), (side * (0.55 + 0.16 * j) * s, -0.1 - 0.14 * j, 0), "enamel", rot=(0, 0, -0.55 * side))
        # Icicles hanging from the rim; they sway a little.
        ic = p.sub((side * 0.5 * s, -0.05, 0), "swing-z-300-80")
        rnd = random.Random(30 + t + (1 if side > 0 else 0))
        for k in range(6):
            z = -0.4 + k * 0.16
            ic.crystal(0.07, rnd.uniform(0.25, 0.45), (side * (0.5 + 0.18) * s, -0.15, z), "frost", rot=(PI, 0, 0))
    if t >= 3:
        frost_crown(p, (0, 0.35, 0), 0.32, 6, 0.4, 40 + (1 if side > 0 else 0))
    return p


# --- Cryo jets (mobility) ---------------------------------------------------------------------------
def jets(t):
    p = Piece("jets_t%d" % t)
    n = 1 if t < 2 else 2
    xs = [0.0] if n == 1 else [-0.38, 0.38]
    for x in xs:
        r = 0.16 + 0.05 * t
        p.cyl(r, 0.5 + 0.1 * t, (x, 0, 0), "iron", axis="z", segs=20)
        p.cyl(r + 0.04, 0.3, (x, 0, -0.35 - 0.05 * t), "steel", axis="z", segs=20, r2=r + 0.1)
        p.cyl(r * 0.8, 0.03, (x, 0, -0.48 - 0.05 * t), "glow_ice", axis="z", segs=20)
        p.torus(r + 0.02, 0.03, (x, 0, 0.1), "brass", axis="z", segs=20, rsegs=6)
        if t >= 3:
            fan = p.sub((x, 0, -0.4), "spin-z-1200-0")
            for k in range(5):
                a = 2 * PI * k / 5
                fan.box((0.04, r * 0.9, 0.02), (x + math.cos(a) * r * 0.45, math.sin(a) * r * 0.45, -0.42), "steel", rot=(0, 0.3, a + PI / 2))
        p.marker("frost", (x, 0, -0.6 - 0.05 * t), 0.3 + 0.15 * t)
    p.box((0.4 + 0.5 * (n - 1), 0.12, 0.3), (0, 0.18, 0.15), "dark")
    return p


def skate(t, side):
    p = Piece("jets_t%d_%s" % (t, "FL" if side > 0 else "FR"))
    if t < 1:
        return p
    L = 1.0 + 0.15 * t
    p.box((0.32, 0.08, L * 0.8), (0, 0.06, 0.05), "steel")
    for z in [-L * 0.3, L * 0.3]:
        p.box((0.06, 0.18, 0.08), (0, -0.04, z), "iron")
    p.box((0.04, 0.06, L), (0, -0.14, 0.05), "frost" if t < 3 else "glow_ice")
    p.cyl(0.04, 0.06, (0, -0.1, 0.05 + L * 0.5), "frost", axis="x", segs=10)
    if t >= 2:
        p.box((0.36, 0.04, 0.15), (0, 0.12, 0.05 + L * 0.4), "brass")
    return p


def build_all():
    roots = []
    for t in range(4):
        roots.append(tank(t).emit())
        roots.append(emitter(t).emit())
        roots.append(armour(t).emit())
        roots.append(pauldron(t, 1).emit())
        roots.append(pauldron(t, -1).emit())
        roots.append(jets(t).emit())
        roots.append(skate(t, 1).emit())
        roots.append(skate(t, -1).emit())
    return roots


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    K.reset()
    roots = build_all()
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "kits", "icebox.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    K.export(os.path.abspath(out))
    print("EXPORTED", os.path.abspath(out))
    if "--preview" in argv:
        for r in roots:
            n = r.name
            t = int(n.split("_t")[1][0])
            row = {"tank": 0, "emitter": 1, "armour": 2, "jets": 3}[n.split("_t")[0]]
            r.location = (t * 3.2, row * 3.4, 0)
            for suf, off in [("_L", (1.0, 0, 1.2)), ("_R", (-1.0, 0, 1.2)), ("_FL", (0.6, -0.8, 0)), ("_FR", (-0.6, -0.8, 0))]:
                if n.endswith(suf):
                    r.location = (t * 3.2 + off[0], row * 3.4 + off[1], off[2])
        K.preview(roots, argv[argv.index("--preview") + 1], cam=(4.8, -9.5, 14.0), look=(4.8, 5.0, 0.0), res=(1400, 1100))
