"""Mal'Kazar geometry (v2, bulkier). Right side = -X (s = -1), left = +X (s = +1). Faces -Y."""
import math
import random

import bmesh
import bpy
from mathutils import Vector

from mk_lib import B, part_object


def V(*a):
    return Vector(a[0]) if len(a) == 1 else Vector(a)


ARMOR, CHAIN, LEATHER, CLOTH, HORN, GLOW, CRYSTAL, CRACK = range(8)


def J(s):
    return {
        "shoulder": V((0.64 * s, 0.0, 1.90)),
        "elbow": V((0.70 * s, -0.04, 1.45)),
        "wrist": V((0.72 * s, -0.12, 1.04)),
        "fingers": V((0.72 * s, -0.14, 0.74)),
        "hip": V((0.23 * s, 0.0, 1.25)),
        "knee": V((0.25 * s, -0.03, 0.80)),
        "ankle": V((0.25 * s, 0.0, 0.32)),
        "toe": V((0.25 * s, -0.46, 0.12)),
    }


CAPE = [V((0, 0.32, 1.98)), V((0, 0.36, 1.52)), V((0, 0.40, 1.02)), V((0, 0.42, 0.48))]


def vbox(b, c, wx, wy, h, seg=8, tx=1.0, ty=1.0, tile=ARMOR, smooth=False):
    return b.solid(V(c), (0, 0, 1), wy, wx, h, seg, tx, ty, tile, smooth)


def plate(b, c, n, hw, hh, th, seg=8, tx=0.85, ty=0.8, tile=ARMOR, bevel=False):
    f = b.solid(V(c), n, hw, hh, th, seg, tx, ty, tile, False)
    if bevel:  # a smaller plate on top gives a chamfered, hand-made look
        nn = V(n).normalized()
        b.solid(V(c) + nn * th * 0.9, n, hw * tx * 0.86, hh * ty * 0.86, th * 0.45, seg, 0.9, 0.9, tile, False)
    return f


def chain(b, p0, p1, sag, links, r=0.014, tile=ARMOR):
    p0, p1 = V(p0), V(p1)
    pts = []
    for i in range(links + 1):
        t = i / links
        p = p0 + (p1 - p0) * t
        p.z -= sag * 4 * t * (1 - t)
        pts.append(p)
    for i in range(links):
        d = pts[i + 1] - pts[i]
        b.solid(pts[i], d, r * (1.7 if i % 2 else 1.0), r * (1.0 if i % 2 else 1.7), d.length * 1.12, 6, 0.9, 0.9, tile)


def rivet(b, c, n, r=0.02):
    return b.solid(V(c), n, r, r, r * 1.3, 5, 0.55, 0.55, ARMOR)


def rivet_line(b, p0, p1, n, count, r=0.02):
    p0, p1 = V(p0), V(p1)
    for i in range(count):
        t = i / max(1, count - 1)
        rivet(b, p0 + (p1 - p0) * t, n, r)


def build_lower_torso(rng):
    b = B(rng)
    vbox(b, (0, 0, 1.1), 0.36, 0.26, 0.28, 8, 1.05, 1.05, ARMOR)
    vbox(b, (0, 0, 1.27), 0.43, 0.31, 0.12, 12, 1.0, 1.0, LEATHER, True)  # belt
    vbox(b, (0, 0, 1.2), 0.42, 0.3, 0.035, 12, 1.0, 1.0, LEATHER, True)  # lower strap
    for k in range(11):  # studs on the belt
        a = math.radians(-90 + (k - 5) * 14)
        b.solid(V(0.445 * math.cos(a), 0.32 * math.sin(a), 1.345), (math.cos(a), math.sin(a), 0), 0.022, 0.022, 0.024, 5, 0.7, 0.7, ARMOR)
    b.solid(V(0, -0.31, 1.335), (0, -1, 0), 0.115, 0.115, 0.075, 6, 0.85, 0.85, ARMOR, False, rot=0.0)  # hex buckle
    b.solid(V(0, -0.385, 1.335), (0, -1, 0), 0.055, 0.055, 0.03, 6, 0.8, 0.8, CRYSTAL, False, rot=0.0)
    plate(b, (0, 0.31, 1.335), (0, 1, 0), 0.34, 0.04, 0.02, 8, 0.9, 0.9, GLOW)  # rune strip
    for k in range(7):
        plate(b, (-0.24 + 0.08 * k, 0.33, 1.335), (0, 1, 0), 0.02, 0.055, 0.012, 4, 1, 1, GLOW)
    plate(b, (0, -0.28, 1.2), (0, -1, -0.15), 0.12, 0.19, 0.055, 6, 0.8, 0.55)
    for s in (-1, 1):
        plate(b, (0.2 * s, -0.27, 1.18), (0.45 * s, -0.85, -0.12), 0.1, 0.17, 0.05, 6, 0.8, 0.6)
        plate(b, (0.43 * s, -0.08, 1.2), (s, -0.1, -0.1), 0.17, 0.17, 0.055, 8, 0.85, 0.7, ARMOR)
        plate(b, (0.4 * s, 0.16, 1.2), (0.6 * s, 0.8, -0.1), 0.12, 0.16, 0.05, 6, 0.8, 0.6)
        b.spike(V(0.47 * s, -0.04, 1.33), (s, 0, 0.35), 0.18, 0.04, 5, ARMOR)
        for k in range(3):
            plate(b, (0.36 * s, -0.17 - 0.012 * k, 1.12 - 0.075 * k), (0.55 * s, -0.8, -0.1), 0.11 - 0.012 * k, 0.045, 0.045, 8, 0.9, 0.6, ARMOR)
        for k in range(3):  # leather strips with metal tips on the sides
            x = 0.3 * s
            plate(b, (x + 0.05 * s * k, -0.22 - 0.02 * k, 1.1), (0.3 * s, -0.9, -0.2), 0.02, 0.15, 0.015, 4, 1, 1, LEATHER)
            plate(b, (x + 0.05 * s * k, -0.235 - 0.02 * k, 0.94), (0.3 * s, -0.9, -0.2), 0.03, 0.035, 0.022, 5, 0.7, 0.7, ARMOR)
    for x in (-0.06, 0.06):
        plate(b, (x, -0.31, 1.2), (0, -1, 0), 0.02, 0.17, 0.015, 4, 1, 1, LEATHER)
    for sgn in (-1, 1):
        chain(b, (0.4 * sgn, -0.2, 1.22), (0.47 * sgn, -0.12, 0.93), 0.07, 8, 0.014)
        chain(b, (0.22 * sgn, -0.3, 1.22), (0.31 * sgn, -0.27, 1.0), 0.05, 6, 0.012)
        for k in range(2):  # torn cloth strips beside the loincloth
            x0 = (0.2 + 0.1 * k) * sgn
            grid = []
            for j in range(3):
                t = j / 2
                row = []
                for i in range(2):
                    xx = x0 + (i - 0.5) * 0.07 * sgn
                    z = 1.24 - 0.42 * t - (rng.uniform(0.0, 0.14) if j == 2 else 0)
                    row.append(V((xx, -0.285 - 0.02 * t - 0.01 * k, z)))
                grid.append(row)
            b.cloth(grid, CLOTH)
    rows, cols = 5, 5
    grid = []
    for j in range(rows):
        t = j / (rows - 1)
        row = []
        for i in range(cols):
            x = -0.14 + 0.28 * i / (cols - 1)
            z = 1.26 - 0.5 * t
            if j == rows - 1:
                z += rng.uniform(0.0, 0.17) * (1 if i % 2 else 0.3)
            row.append(V((x, -0.31 - 0.03 * t + 0.01 * math.sin(i), z)))
        grid.append(row)
    b.cloth(grid, CLOTH)
    rows, cols = 6, 11
    grid = []
    for j in range(rows):
        t = j / (rows - 1)
        row = []
        for i in range(cols):
            x = -0.36 + 0.72 * i / (cols - 1)
            z = 1.26 - 0.62 * t
            if j == rows - 1:
                z += rng.uniform(0.0, 0.24) * (1 if i % 2 else 0.2)
            row.append(V((x * (1 + 0.25 * t), 0.3 + 0.05 * t, z)))
        grid.append(row)
    b.cloth(grid, CLOTH)
    return b


def build_upper_torso(rng):
    b = B(rng)
    vbox(b, (0, 0, 1.34), 0.37, 0.26, 0.24, 8, 1.32, 1.12, ARMOR)  # waist
    vbox(b, (0, 0, 1.54), 0.47, 0.29, 0.5, 8, 1.17, 1.02, ARMOR)  # chest
    plate(b, (0, -0.29, 1.62), (0, -1, 0.1), 0.43, 0.27, 0.1, 8, 0.8, 0.6, CRACK, True)  # breastplate
    for s in (-1, 1):
        plate(b, (0.24 * s, -0.33, 1.84), (0.25 * s, -1, 0.35), 0.2, 0.17, 0.08, 6, 0.8, 0.75, CRACK, True)
        rivet_line(b, (0.12 * s, -0.4, 1.99), (0.4 * s, -0.37, 1.97), (0, -1, 0.3), 4, 0.02)
    plate(b, (0, -0.38, 1.75), (0, -1, 0.2), 0.035, 0.22, 0.04, 4, 1, 0.5, ARMOR)  # sternum ridge
    b.solid(V(0, -0.405, 1.72), (0, -1, 0.15), 0.12, 0.15, 0.03, 4, 0.9, 0.9, GLOW, False, rot=0.0)  # rune emblem (diamond)
    b.solid(V(0, -0.43, 1.72), (0, -1, 0.15), 0.045, 0.055, 0.03, 4, 0.7, 0.7, CRYSTAL, False, rot=0.0)
    for sg in (-1, 1):  # crossed leather straps with studs
        for k in range(9):
            t = k / 8
            plate(b, (sg * (0.36 - 0.4 * t), -0.41, 1.99 - 0.5 * t), (0, -1, 0.2), 0.052, 0.046, 0.02, 4, 1, 1, LEATHER)
        rivet(b, (sg * 0.34, -0.43, 1.97), (0, -1, 0.2), 0.02)
        b.solid(V(0.36 * sg, 0.3, 1.94), (0, 1, 0.2), 0.075, 0.075, 0.03, 10, 0.9, 0.9, ARMOR)  # cape clasp
        b.solid(V(0.36 * sg, 0.33, 1.94), (0, 1, 0.2), 0.035, 0.035, 0.03, 6, 0.8, 0.8, CRYSTAL)
    for sg in (-1, 1):
        plate(b, (0.52 * sg, 0.0, 1.78), (sg, 0, 0.05), 0.24, 0.3, 0.07, 8, 0.85, 0.8, ARMOR)  # side flares close the armpit gap
        plate(b, (0.36 * sg, 0.0, 2.0), (0.45 * sg, 0, 1), 0.22, 0.24, 0.09, 8, 0.8, 0.75, ARMOR)  # trapezius yoke
        plate(b, (0.5 * sg, 0.1, 2.0), (0.6 * sg, 0.5, 1), 0.16, 0.2, 0.07, 6, 0.8, 0.7, ARMOR)
        chain(b, (0.52 * sg, -0.2, 2.02), (0.18 * sg, -0.36, 1.86), 0.09, 8, 0.012)
    for k, hw in enumerate((0.34, 0.31, 0.28)):
        plate(b, (0, -0.255, 1.5 - 0.08 * k), (0, -1, 0.05), hw, 0.055, 0.07, 8, 0.9, 0.6, ARMOR)
        rivet_line(b, (-hw * 0.8, -0.32, 1.5 - 0.08 * k), (hw * 0.8, -0.32, 1.5 - 0.08 * k), (0, -1, 0), 4, 0.016)
    for s_ in (-1, 1):  # crossing straps over the breastplate
        for k in range(4):
            plate(b, (0.1 * s_ + 0.07 * s_ * k * 0.0 + (0.11 * k - 0.16) * s_, -0.385, 1.95 - 0.115 * k), (0, -1, 0.25), 0.07, 0.03, 0.02, 4, 1, 1, LEATHER)
        rivet(b, (0.0, -0.4, 1.74), (0, -1, 0.2), 0.03)
    b.solid(V(0, -0.41, 1.74), (0, -1, 0.2), 0.06, 0.06, 0.03, 6, 0.8, 0.8, GLOW, False, rot=0.0)
    vbox(b, (0, 0, 1.98), 0.24, 0.2, 0.13, 12, 1.25, 1.2, ARMOR)  # gorget
    for k in range(9):
        a = math.radians(-135 + 33 * k)
        b.spike(V(0.27 * math.cos(a), 0.23 * math.sin(a), 2.07), (math.cos(a) * 0.5, math.sin(a) * 0.5, 1), 0.15, 0.036, 5, ARMOR)
    plate(b, (0, 0.29, 1.65), (0, 1, 0.1), 0.43, 0.3, 0.08, 8, 0.85, 0.7, CRACK, True)  # back plate
    for k in range(5):
        plate(b, (0, 0.37, 1.95 - 0.12 * k), (0, 1, 0), 0.07, 0.045, 0.05, 6, 0.6, 0.6, ARMOR)
    vbox(b, (0, 0.2, 1.9), 0.46, 0.14, 0.1, 8, 1.0, 1.0, CLOTH)  # cape yoke
    return b


def build_head(rng):
    b = B(rng)
    c = V(0, 0.0, 2.2)
    b.sphere(c, (0.30, 0.32, 0.30), 1, ARMOR, False, zmin=2.1)  # dome
    plate(b, (0, -0.255, 2.12), (0, -1, 0.05), 0.19, 0.22, 0.075, 8, 0.85, 0.8, ARMOR, True)  # skull face
    plate(b, (0, -0.285, 2.3), (0, -1, 0.15), 0.28, 0.05, 0.065, 8, 0.9, 0.5)  # brow
    plate(b, (0, -0.3, 2.14), (0, -1, 0), 0.025, 0.055, 0.03, 4, 1, 1)  # nose slit
    plate(b, (0, -0.235, 1.98), (0, -1, -0.25), 0.13, 0.07, 0.075, 8, 0.8, 0.6)  # jaw
    for x in (-0.085, -0.045, 0.0, 0.045, 0.085):  # upper teeth
        plate(b, (x, -0.295, 2.025), (0, -1, 0.1), 0.014, 0.03, 0.02, 4, 0.6, 0.6, ARMOR)
    b.spike(V(0, -0.25, 1.94), (0, -0.3, -1), 0.11, 0.032, 5, ARMOR)  # chin spike
    vbox(b, (0, 0, 2.09), 0.31, 0.33, 0.035, 12, 1.0, 1.0, ARMOR)  # helmet band
    for k in range(11):
        a = math.radians(-100 + 22 * k)
        rivet(b, (0.315 * math.cos(a + math.pi / 2 * 0), 0.335 * math.sin(a), 2.115), (math.cos(a), math.sin(a), 0), 0.015)
    for x in (-0.07, -0.025, 0.025, 0.07):  # teeth
        plate(b, (x, -0.29, 1.97), (0, -1, -0.1), 0.012, 0.03, 0.02, 4, 0.7, 0.7, ARMOR)
    for s in (-1, 1):
        plate(b, (0.095 * s, -0.322, 2.225), (0.1 * s, -1, 0), 0.058, 0.026, 0.02, 4, 0.9, 0.9, CRYSTAL)  # eyes
        plate(b, (0.22 * s, -0.19, 2.09), (0.7 * s, -0.7, 0), 0.08, 0.12, 0.055, 6, 0.8, 0.7)
        plate(b, (0.2 * s, -0.25, 2.18), (0.5 * s, -0.85, 0.1), 0.06, 0.04, 0.04, 6, 0.7, 0.7, ARMOR)  # cheekbone
        b.spike(V(0.1 * s, -0.27, 1.98), (0.2 * s, -0.5, -1), 0.09, 0.026, 5, ARMOR)  # tusk
        b.spike(V(0.22 * s, -0.21, 2.02), (0.4 * s, -0.4, -1), 0.13, 0.033, 5, ARMOR)
        plate(b, (0.295 * s, 0.0, 2.2), (s, 0, 0), 0.15, 0.13, 0.045, 8, 0.85, 0.8)
        plate(b, (0.1 * s, -0.31, 2.225), (0.1 * s, -1, 0), 0.085, 0.045, 0.02, 6, 0.9, 0.8, ARMOR)  # eye socket frame
        plate(b, (0.31 * s, 0.05, 2.12), (s, 0.3, -0.1), 0.1, 0.16, 0.04, 6, 0.4, 0.8, ARMOR)  # ear fin
        for k in range(3):
            b.spike(V(0.3 * s, -0.05 + 0.08 * k, 2.3), (s, 0.1, 0.6), 0.1 - 0.015 * k, 0.025, 4, ARMOR)
        pts = [V(0.22 * s, 0.02, 2.27), V(0.42 * s, 0.02, 2.28), V(0.6 * s, 0.03, 2.35), V(0.72 * s, 0.04, 2.5), V(0.72 * s, 0.04, 2.68), V(0.6 * s, 0.02, 2.82), V(0.5 * s, 0.01, 2.9)]
        b.tube(pts, [0.1, 0.095, 0.085, 0.07, 0.052, 0.03, 0.01], 10, HORN, False, ridges=0.12)
        b.solid(V(0.21 * s, 0.02, 2.27), (s, 0, 0.12), 0.115, 0.115, 0.055, 8, 1.05, 1.05, ARMOR)
        rivet_line(b, (0.26 * s, -0.09, 2.3), (0.26 * s, 0.1, 2.3), (s, 0, 0.3), 3, 0.016)
    b.spike(V(0, -0.22, 2.44), (0, -0.35, 1), 0.19, 0.045, 5, ARMOR)
    for y, ln in ((-0.06, 0.16), (0.06, 0.15), (0.17, 0.12)):
        b.spike(V(0, y, 2.46 - y * 0.2), (0, 0.15, 1), ln, 0.04, 5, ARMOR)
    plate(b, (0, 0.26, 2.17), (0, 1, -0.2), 0.24, 0.22, 0.065, 8, 0.85, 0.8)
    vbox(b, (0, 0, 1.96), 0.13, 0.13, 0.18, 8, 1, 1, ARMOR)
    return b


def build_upper_arm(rng, s):
    j = J(s)
    S, E = j["shoulder"], j["elbow"]
    b = B(rng)
    b.tube([S + V(0.0, 0, -0.02), (S + E) / 2, E + V(0, 0, 0.03)], [0.13, 0.125, 0.12], 8, CHAIN, True)
    b.sphere(S + V(0.04 * s, 0, 0.09), (0.32, 0.34, 0.21), 1, ARMOR, False, zmin=S.z + 0.09)  # domed top
    plate(b, S + V(0.05 * s, 0, 0.07), (0.5 * s, 0, 0.85), 0.29, 0.34, 0.1, 8, 0.8, 0.75)
    plate(b, S + V(0.14 * s, 0, -0.03), (0.8 * s, 0, 0.5), 0.28, 0.34, 0.1, 8, 0.85, 0.8, ARMOR, True)
    plate(b, S + V(0.19 * s, 0, -0.15), (0.95 * s, 0, 0.2), 0.26, 0.32, 0.09, 8, 0.85, 0.8, CRACK, True)
    plate(b, S + V(0.22 * s, 0, -0.28), (s, 0, -0.05), 0.22, 0.26, 0.07, 8, 0.85, 0.8, CRACK, True)
    rivet_line(b, S + V(0.12 * s, -0.22, 0.18), S + V(0.12 * s, 0.22, 0.18), (0.5 * s, 0, 0.85), 5, 0.02)
    c = S + V(0.28 * s, 0, 0.0)
    b.solid(c, (s, 0, 0.1), 0.16, 0.16, 0.055, 16, 0.92, 0.92, ARMOR)  # round disc
    b.solid(c + V(0.055 * s, 0, 0.005), (s, 0, 0.1), 0.085, 0.085, 0.045, 8, 0.65, 0.65, CRYSTAL)
    for k in range(8):
        a = 2 * math.pi * k / 8
        rivet(b, c + V(0.05 * s, 0.13 * math.cos(a), 0.13 * math.sin(a)), (s, 0, 0.1), 0.017)
    b.spike(S + V(0.0, 0.0, 0.27), (0.2 * s, 0, 1), 0.3, 0.055, 5, ARMOR)
    b.spike(S + V(0.12 * s, -0.12, 0.22), (0.45 * s, -0.35, 1), 0.2, 0.042, 5, ARMOR)
    b.spike(S + V(0.12 * s, 0.12, 0.22), (0.45 * s, 0.35, 1), 0.2, 0.042, 5, ARMOR)
    plate(b, S + V(0.14 * s, 0, -0.5), (s, 0, 0), 0.13, 0.19, 0.045, 6, 0.9, 0.8)
    chain(b, S + V(0.1 * s, -0.16, -0.2), S + V(0.12 * s, -0.16, -0.62), 0.05, 6, 0.011)
    for k in range(5):
        b.spike(S + V(0.26 * s, -0.2 + 0.1 * k, -0.34), (s, 0, -0.7), 0.1, 0.027, 4, ARMOR)
    b.solid(E + V(0.03 * s, 0.09, 0.0), (0.2 * s, 1, 0), 0.13, 0.12, 0.08, 6, 0.6, 0.6, ARMOR)
    b.spike(E + V(0.04 * s, 0.16, 0.0), (0.2 * s, 1, 0), 0.2, 0.06, 5, ARMOR)
    return b


def build_lower_arm(rng, s):
    j = J(s)
    E, W = j["elbow"], j["wrist"]
    b = B(rng)
    b.tube([E, (E + W) / 2 + V(0.02 * s, 0, 0), W + V(0, 0, 0.02)], [0.125, 0.14, 0.12], 8, CRACK, False)
    plate(b, (E + W) / 2 + V(0.13 * s, 0.0, 0.0), (s, 0, 0), 0.13, 0.18, 0.045, 6, 0.9, 0.8, CRACK, True)
    plate(b, (E + W) / 2 + V(0.0, 0.12, 0.02), (0, 1, 0), 0.09, 0.17, 0.045, 6, 0.8, 0.7, ARMOR)
    rivet_line(b, (E + W) / 2 + V(0.14 * s, -0.1, 0.15), (E + W) / 2 + V(0.14 * s, 0.1, 0.15), (s, 0, 0), 3, 0.018)
    for k in range(3):
        b.spike(E + (W - E) * (0.25 + 0.25 * k) + V(0.14 * s, 0, 0), (s, 0.1, -0.4), 0.11 - 0.015 * k, 0.03, 5, ARMOR)
    vbox(b, W + V(0, 0, -0.06), 0.15, 0.145, 0.1, 8, 1.0, 1.0, ARMOR)
    vbox(b, W + V(0, 0, 0.03), 0.155, 0.15, 0.03, 8, 1.0, 1.0, LEATHER)
    return b


def finger(b, base, d1, d2, l1, l2, r):
    p1 = V(base)
    e1 = p1 + V(d1).normalized() * l1
    b.solid(p1, d1, r, r, l1, 5, 0.9, 0.9, ARMOR)
    b.solid(e1, d2, r * 0.9, r * 0.9, l2, 5, 0.85, 0.85, ARMOR)
    e2 = e1 + V(d2).normalized() * l2
    b.spike(e2, V(d2) + V(0, 0, -0.2), 0.075, r * 0.85, 4, ARMOR, False, 0.05)


def build_hand(rng, s, grip):
    j = J(s)
    W = j["wrist"]
    b = B(rng)
    c = W + V(0, -0.01, -0.09)
    vbox(b, c + V(0, 0, -0.1), 0.09, 0.07, 0.13, 8, 1.0, 1.0, ARMOR)
    plate(b, c + V(0, 0.06, -0.05), (0, 1, 0), 0.08, 0.08, 0.035, 6, 0.8, 0.8)
    for y in (-0.05, -0.016, 0.018, 0.052):
        plate(b, c + V(0, y, -0.2), (0, -0.2, -1), 0.016, 0.02, 0.025, 5, 0.8, 0.8, ARMOR)
    for y in (-0.05, -0.016, 0.018, 0.052):
        b.spike(c + V(0, y, -0.21), (0, -0.3, -1), 0.075, 0.017, 4, ARMOR)
    if not grip:
        for k, y in enumerate((-0.052, -0.017, 0.018, 0.053)):
            base = V(c.x, c.y + y, c.z - 0.11)
            finger(b, base, V(0, -0.05, -1), V(0, -0.1, -1) + V(-0.35 * s, 0, 0), 0.085 + 0.006 * (k % 2), 0.075, 0.021)
        b.solid(V(c.x - 0.07 * s, c.y - 0.08, c.z - 0.05), V(-0.3 * s, -0.5, -0.7), 0.024, 0.024, 0.08, 5, 0.9, 0.9, ARMOR)
        b.spike(V(c.x - 0.095 * s, c.y - 0.125, c.z - 0.105), V(-0.3 * s, -0.5, -0.7), 0.08, 0.019, 4, ARMOR)
    else:
        for k in range(4):
            z = c.z - 0.02 - 0.04 * k
            b.solid(V(c.x, c.y - 0.06, z), (0, -1, 0), 0.02, 0.02, 0.15, 5, 0.9, 0.9, ARMOR)
            b.solid(V(c.x, c.y - 0.205, z), (s * 0.7, 0.7, 0), 0.019, 0.019, 0.09, 5, 0.8, 0.8, ARMOR)
            b.spike(V(c.x + 0.06 * s, c.y - 0.165, z), (s * 0.4, 1, 0), 0.06, 0.015, 4, ARMOR, False, 0.05)
        b.solid(V(c.x - 0.09 * s, c.y - 0.05, c.z - 0.07), (-0.2 * s, -1, 0.3), 0.024, 0.024, 0.12, 5, 0.9, 0.9, ARMOR)
    return b


def build_upper_leg(rng, s):
    j = J(s)
    H, K = j["hip"], j["knee"]
    b = B(rng)
    b.tube([H + V(0, 0, 0.02), (H + K) / 2, K + V(0, 0, 0.02)], [0.19, 0.18, 0.16], 8, ARMOR, False)
    plate(b, (H + K) / 2 + V(0, -0.175, 0.0), (0, -1, 0.02), 0.14, 0.22, 0.055, 8, 0.85, 0.7, CRACK, True)
    plate(b, (H + K) / 2 + V(0.185 * s, 0.0, 0.0), (s, 0, 0), 0.12, 0.2, 0.05, 6, 0.9, 0.8, CRACK)
    rivet_line(b, (H + K) / 2 + V(-0.1, -0.23, 0.17), (H + K) / 2 + V(0.1, -0.23, 0.17), (0, -1, 0), 3, 0.02)
    plate(b, K + V(0, -0.15, 0.04), (0, -1, 0.1), 0.17, 0.14, 0.1, 8, 0.6, 0.55, ARMOR, True)
    b.spike(K + V(0, -0.23, 0.05), (0, -1, 0.15), 0.15, 0.048, 5, ARMOR)
    for sg in (-1, 1):
        b.spike(K + V(0.18 * sg, -0.06, 0.04), (sg, -0.2, 0), 0.11, 0.036, 5, ARMOR)
    plate(b, (H + K) / 2 + V(0, 0.18, 0.0), (0, 1, 0), 0.11, 0.2, 0.04, 6, 0.8, 0.7, ARMOR)
    return b


def build_lower_leg(rng, s):
    j = J(s)
    K, A = j["knee"], j["ankle"]
    b = B(rng)
    b.tube([K, (K + A) / 2 + V(0, 0.01, 0), A + V(0, 0, 0.02)], [0.155, 0.145, 0.125], 8, ARMOR, False)
    plate(b, (K + A) / 2 + V(0, -0.135, 0.0), (0, -1, 0.04), 0.12, 0.24, 0.05, 8, 0.85, 0.7, ARMOR, True)
    plate(b, (K + A) / 2 + V(0.15 * s, 0.0, 0.0), (s, 0, 0), 0.12, 0.22, 0.045, 6, 0.9, 0.8)
    plate(b, (K + A) / 2 + V(0, 0.13, 0.02), (0, 1, 0), 0.11, 0.21, 0.045, 6, 0.9, 0.8)
    rivet_line(b, (K + A) / 2 + V(-0.08, -0.19, -0.18), (K + A) / 2 + V(0.08, -0.19, -0.18), (0, -1, 0), 3, 0.018)
    for k in range(3):
        b.spike((K + A) / 2 + V(0, 0.14, 0.1 - 0.09 * k), (0, 1, -0.3), 0.1, 0.03, 4, ARMOR)
    vbox(b, A + V(0, 0, -0.05), 0.145, 0.14, 0.06, 8, 1, 1, LEATHER)
    return b


def build_foot(rng, s):
    j = J(s)
    A = j["ankle"]
    b = B(rng)
    x = A.x
    vbox(b, (x, -0.14, 0.0), 0.14, 0.34, 0.05, 8, 0.95, 0.9, ARMOR)
    vbox(b, (x, -0.13, 0.05), 0.135, 0.3, 0.13, 8, 0.9, 0.7, ARMOR)
    plate(b, (x, -0.44, 0.14), (0, -1, 0.15), 0.115, 0.08, 0.08, 8, 0.7, 0.6)
    b.spike(V(x, -0.51, 0.1), (0, -1, 0.22), 0.13, 0.04, 5, ARMOR)
    b.spike(V(x, 0.2, 0.13), (0, 1, 0.12), 0.1, 0.04, 5, ARMOR)
    vbox(b, (x, 0.0, 0.14), 0.145, 0.14, 0.18, 8, 1, 1, ARMOR)
    vbox(b, (x, 0.0, 0.23), 0.15, 0.145, 0.04, 8, 1, 1, LEATHER)
    plate(b, (x, 0.16, 0.13), (0, 1, 0.1), 0.115, 0.1, 0.055, 6, 0.8, 0.7)
    rivet_line(b, (x - 0.07, -0.3, 0.2), (x + 0.07, -0.3, 0.2), (0, -1, 0.3), 3, 0.018)
    for z in (0.16, 0.3):
        vbox(b, (x, -0.04, z), 0.15, 0.15, 0.03, 8, 1, 1, LEATHER)
        b.solid(V(x, -0.185, z + 0.015), (0, -1, 0), 0.04, 0.025, 0.02, 4, 1, 1, ARMOR)
    return b


def cape_segments(rng):
    segs = []
    zs = [1.98, 1.52, 1.02, 0.48]
    for k in range(3):
        b = B(rng)
        z0, z1 = zs[k], zs[k + 1]
        rows, cols = 3, 11
        grid = []
        for jx in range(rows):
            t = jx / (rows - 1)
            z = z0 + (z1 - z0) * t
            u = (1.98 - z) / 1.5
            half = 0.44 + 0.3 * u
            y = 0.32 + 0.1 * u + 0.015 * math.sin(z * 6)
            row = []
            for i in range(cols):
                f = i / (cols - 1) * 2 - 1
                zz = z
                if k == 2 and jx == rows - 1:
                    zz += rng.uniform(0.0, 0.32) * (1 if i % 2 else 0.2)
                if k == 2 and (i == 0 or i == cols - 1):
                    zz += rng.uniform(0.0, 0.2)
                row.append(V((f * half + 0.03 * math.sin(z * 8 + f * 2), y + 0.06 * f * f * u + 0.025 * math.sin(z * 5 + f * 3), zz)))
            grid.append(row)
        b.cloth(grid, CLOTH)
        if k == 2:
            for i in range(6):  # long ragged tatters hanging from the hem
                x0 = -0.66 + 0.26 * i + rng.uniform(-0.04, 0.04)
                top = 0.66 + rng.uniform(0.0, 0.1)
                g2 = []
                for jx in range(3):
                    tt = jx / 2
                    g2.append([V((x0 + (ii - 0.5) * 0.08 + 0.02 * jx * (1 if i % 2 else -1), 0.43 + 0.015 * jx, top - tt * rng.uniform(0.22, 0.42))) for ii in range(2)])
                b.cloth(g2, CLOTH)
        segs.append(b)
    return segs


def build_body(seed=11):
    rng = random.Random(seed)
    parts = [part_object("P_LowerTorso", build_lower_torso(rng), "LowerTorso"),
             part_object("P_UpperTorso", build_upper_torso(rng), "UpperTorso"),
             part_object("P_Head", build_head(rng), "Head")]
    for side, s in (("Right", -1), ("Left", 1)):
        parts.append(part_object(f"P_{side}UpperArm", build_upper_arm(rng, s), f"{side}UpperArm"))
        parts.append(part_object(f"P_{side}LowerArm", build_lower_arm(rng, s), f"{side}LowerArm"))
        parts.append(part_object(f"P_{side}Hand", build_hand(rng, s, grip=(s == -1)), f"{side}Hand"))
        parts.append(part_object(f"P_{side}UpperLeg", build_upper_leg(rng, s), f"{side}UpperLeg"))
        parts.append(part_object(f"P_{side}LowerLeg", build_lower_leg(rng, s), f"{side}LowerLeg"))
        parts.append(part_object(f"P_{side}Foot", build_foot(rng, s), f"{side}Foot"))
    for k, cb in enumerate(cape_segments(rng)):
        parts.append(part_object(f"P_Cape{k + 1}", cb, f"CapeBone{k + 1}"))
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = "MalKazar_Body"
    body.data.name = "MalKazar_Body"
    return body


def build_staff(seed=23):
    rng = random.Random(seed)
    b = B(rng)
    pts, radii = [], []
    n = 17
    for i in range(n):
        z = 2.7 * i / (n - 1)
        pts.append(V(0.014 * math.sin(z * 9.0), 0.014 * math.cos(z * 9.0), z))
        radii.append(0.046 + (0.009 if i % 4 == 0 else 0.0) - 0.006 * (i / n))
    b.tube(pts, radii, 6, HORN, False, ridges=0.04)
    for k in range(5):
        vbox(b, (0, 0, 0.84 + 0.075 * k), 0.06, 0.06, 0.05, 8, 1, 1, LEATHER)
    for z in (0.3, 0.78, 1.28, 2.22):
        vbox(b, (0, 0, z), 0.062, 0.062, 0.03, 8, 1, 1, ARMOR)
    for s in (-1, 1):
        pp = [V(0.02 * s, 0, 2.22), V(0.11 * s, 0, 2.31), V(0.2 * s, 0, 2.5), V(0.19 * s, 0, 2.72), V(0.1 * s, 0, 2.88), V(0.0, 0, 2.96)]
        b.tube(pp, [0.044, 0.04, 0.035, 0.028, 0.019, 0.006], 5, HORN, False)
        b.spike(V(0.2 * s, 0, 2.52), (s, 0, 0.1), 0.11, 0.03, 4, ARMOR)
        b.spike(V(0.02 * s, 0.03, 2.3), (0.6 * s, 0.7, 0.6), 0.1, 0.026, 4, ARMOR)
    for a in (0.0, 2.1, 4.2):
        b.spike(V(0.04 * math.cos(a), 0.04 * math.sin(a), 2.12), (math.cos(a), math.sin(a), 0.5), 0.11, 0.024, 4, ARMOR)
    b.crystal(V(0, 0, 2.58), (0, 0, 1), 0.46, 0.105, CRYSTAL, 6)
    for z in (0.56, 1.55, 1.92):
        vbox(b, (0, 0, z), 0.054, 0.054, 0.035, 8, 1, 1, GLOW)
    for a in (0.0, 2.1, 4.2):
        b.crystal(V(0.075 * math.cos(a), 0.075 * math.sin(a), 2.2), (math.cos(a), math.sin(a), 1.4), 0.13, 0.03, CRYSTAL, 5)
    chain(b, (0.05, 0.03, 2.15), (0.08, 0.06, 1.84), 0.03, 6, 0.009)
    b.crystal(V(0.085, 0.065, 1.78), (0, 0, 1), 0.1, 0.028, CRYSTAL, 5)
    b.spike(V(0, 0, 0.13), (0, 0, -1), 0.14, 0.055, 6, ARMOR, False, 0.35)
    return part_object("MalKazar_Staff", b, None)
