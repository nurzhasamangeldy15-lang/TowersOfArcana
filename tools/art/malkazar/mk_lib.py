"""Mal'Kazar, Harbinger of Ruin: shared helpers (primitives, UV islands, procedural atlas textures, material).

Units: metres, Z up, character faces -Y, feet at z = 0. Right side = -X.
Atlas 1024x1024, 8 tiles of 512x256 (2 columns x 4 rows):
  0 armor plate (+ glowing red cracks)   1 chainmail
  2 leather                              3 tattered red cloth
  4 horn / bone / wood                   5 glow (red lines, runes)
  6 red crystal                          7 armor with glowing red cracks
"""
import math
import os
import random
import struct
import zlib

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ATLAS = 1024
# tile id -> (u0, v0, u1, v1, metres per tile width)
TILES = {
    0: (0.0, 0.75, 0.5, 1.0, 1.5),
    1: (0.5, 0.75, 1.0, 1.0, 0.7),
    2: (0.0, 0.5, 0.5, 0.75, 1.0),
    3: (0.5, 0.5, 1.0, 0.75, 1.4),
    4: (0.0, 0.25, 0.5, 0.5, 1.2),
    5: (0.5, 0.25, 1.0, 0.5, 1.0),
    6: (0.0, 0.0, 0.5, 0.25, 0.6),
    7: (0.5, 0.0, 1.0, 0.25, 1.5),
}
PAD = 0.006


def basis(n, hint=Vector((0, 0, 1))):
    n = Vector(n).normalized()
    t = hint.cross(n)
    if t.length < 1e-3:
        t = Vector((1, 0, 0)).cross(n)
    t.normalize()
    b = n.cross(t).normalized()
    return t, b, n


class B:
    """A bmesh plus per-face tile / island / preset-UV tags."""

    def __init__(self, rng):
        self.bm = bmesh.new()
        self.rng = rng
        self.tl = self.bm.faces.layers.int.new("tile")
        self.il = self.bm.faces.layers.int.new("isl")
        self.ul = self.bm.faces.layers.int.new("uvset")
        self.n = 0

    def tag(self, faces, tile, smooth=False, uvset=0):
        self.n += 1
        for f in faces:
            f[self.tl] = tile
            f[self.il] = self.n
            f[self.ul] = uvset
            f.smooth = smooth
        return faces

    # ---- solids ------------------------------------------------------------------
    def solid(self, c, n, sx, sy, h, seg=8, tx=1.0, ty=1.0, tile=0, smooth=False, hint=Vector((0, 0, 1)), rot=None, shear=(0, 0)):
        """Prism/frustum: base centred at c, extruded h along n, width sx (along t), depth sy (along b); top scaled by tx, ty."""
        t, b, n = basis(n, hint)
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=1.0, radius2=1.0, depth=h, matrix=Matrix.Identity(4), calc_uvs=False)
        verts = res["verts"]
        r0 = math.pi / seg if rot is None else rot
        rm = Matrix.Rotation(r0, 3, "Z")
        for v in verts:
            p = rm @ v.co
            top = v.co.z > 0
            x, y = p.x * (tx if top else 1.0), p.y * (ty if top else 1.0)
            x += shear[0] * (1 if top else 0)
            y += shear[1] * (1 if top else 0)
            v.co = Vector((x * sx, y * sy, v.co.z + h / 2))
        m3 = Matrix(((t.x, b.x, n.x), (t.y, b.y, n.y), (t.z, b.z, n.z)))
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(c) @ m3.to_4x4(), verts=verts)
        faces = {f for v in verts for f in v.link_faces}
        return self.tag(faces, tile, smooth)

    def spike(self, base, direction, length, radius, seg=5, tile=0, smooth=False, tip=0.04):
        return self.solid(base, direction, radius, radius, length, seg=seg, tx=tip, ty=tip, tile=tile, smooth=smooth)

    def sphere(self, c, radii, sub=1, tile=0, smooth=True, zmin=None):
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=sub + 1, radius=1.0)
        verts = res["verts"]
        for v in verts:
            v.co = Vector(c) + Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
        faces = {f for v in verts for f in v.link_faces}
        if zmin is not None:  # drop the lower part (dome)
            kill = [f for f in faces if f.calc_center_median().z < zmin]
            bmesh.ops.delete(self.bm, geom=kill, context="FACES")
            faces = {f for f in faces if f.is_valid}
        return self.tag(faces, tile, smooth)

    def crystal(self, c, axis, height, radius, tile=6, sides=6):
        t, b, n = basis(axis)
        rng = self.rng
        top = self.bm.verts.new(Vector(c) + n * (height * 0.5))
        bot = self.bm.verts.new(Vector(c) - n * (height * 0.5))
        ra, rb = [], []
        for k in range(sides):
            a = 2 * math.pi * k / sides + rng.uniform(-0.12, 0.12)
            d = t * math.cos(a) + b * math.sin(a)
            ra.append(self.bm.verts.new(Vector(c) + n * (height * 0.2) + d * radius * rng.uniform(0.92, 1.08)))
            rb.append(self.bm.verts.new(Vector(c) - n * (height * 0.2) + d * radius * rng.uniform(0.92, 1.08)))
        faces = []
        for k in range(sides):
            k2 = (k + 1) % sides
            faces.append(self.bm.faces.new((top, ra[k], ra[k2])))
            faces.append(self.bm.faces.new((ra[k], rb[k], rb[k2], ra[k2])))
            faces.append(self.bm.faces.new((bot, rb[k2], rb[k])))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        return self.tag(set(faces), tile, False)

    def tube(self, pts, radii, seg=6, tile=0, smooth=False, caps=(True, True), ridges=0.0, flat_x=1.0):
        """Swept tube along a polyline with per-point radii; UVs set so the texture runs along it."""
        pts = [Vector(p) for p in pts]
        rings, frames = [], []
        d0 = (pts[1] - pts[0]).normalized()
        u = d0.cross(Vector((0, 1, 0)))
        if u.length < 0.2:
            u = d0.cross(Vector((1, 0, 0)))
        u.normalize()
        for i, p in enumerate(pts):
            d = ((pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])).normalized()
            u = (u - d * u.dot(d)).normalized()
            v = d.cross(u)
            r = radii[i] * (1.0 - ridges * (i % 2))
            ring = []
            for k in range(seg):
                a = 2 * math.pi * k / seg
                ring.append(self.bm.verts.new(p + (u * math.cos(a) * flat_x + v * math.sin(a)) * r))
            rings.append(ring)
            frames.append((u.copy(), v.copy()))
        faces = []
        for i in range(len(rings) - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                faces.append(self.bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])))
        cap_faces = []
        if caps[0]:
            cap_faces.append(self.bm.faces.new(list(reversed(rings[0]))))
        if caps[1]:
            cap_faces.append(self.bm.faces.new(rings[-1]))
        allf = faces + cap_faces
        bmesh.ops.recalc_face_normals(self.bm, faces=allf)
        self.tag(set(allf), tile, smooth)
        # preset UVs on the side faces: u around, v along (metres converted to the tile)
        u0, v0, u1, v1, size = TILES[tile]
        tw, th = (u1 - u0) - 2 * PAD, (v1 - v0) - 2 * PAD
        lens = [0.0]
        for i in range(1, len(pts)):
            lens.append(lens[-1] + (pts[i] - pts[i - 1]).length)
        circ = 2 * math.pi * max(radii)
        fu = circ / size
        fv = lens[-1] / (size / 2)
        k = min(1.0, 0.95 * tw / fu, 0.95 * th / fv)
        ou = self.rng.uniform(u0 + PAD, u0 + PAD + max(0.0, tw - fu * k))
        ov = self.rng.uniform(v0 + PAD, v0 + PAD + max(0.0, th - fv * k))
        uvl = self.bm.loops.layers.uv.verify()
        vmap = {v: (i, kk) for i, ring in enumerate(rings) for kk, v in enumerate(ring)}
        idx = 0
        for i in range(len(rings) - 1):
            for kk in range(seg):
                f = faces[idx]
                idx += 1
                f[self.ul] = 1
                for loop in f.loops:
                    ri, rk = vmap[loop.vert]
                    if rk == 0 and kk == seg - 1:
                        rk = seg
                    cu = rk / seg
                    cv = lens[ri] / lens[-1]
                    loop[uvl].uv = (ou + cu * fu * k, ov + cv * fv * k)
        return set(allf)

    def cloth(self, grid, tile=3, thick=0.006):
        """grid[j][i] = Vector, rows top to bottom. Double-sided panel."""
        nr, nc = len(grid), len(grid[0])
        v_front = [[self.bm.verts.new(grid[j][i]) for i in range(nc)] for j in range(nr)]
        # normal from the first quad
        a, b, c = grid[0][0], grid[0][1], grid[1][0]
        nrm = (b - a).cross(c - a).normalized()
        v_back = [[self.bm.verts.new(grid[j][i] + nrm * thick) for i in range(nc)] for j in range(nr)]
        faces = []
        for j in range(nr - 1):
            for i in range(nc - 1):
                faces.append(self.bm.faces.new((v_front[j][i], v_front[j + 1][i], v_front[j + 1][i + 1], v_front[j][i + 1])))
                faces.append(self.bm.faces.new((v_back[j][i], v_back[j][i + 1], v_back[j + 1][i + 1], v_back[j + 1][i])))
        return self.tag(set(faces), tile, False)

    def finish(self):
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        self.uv()

    # ---- UV islands (planar projection per island, random spot inside the tile) -----------
    def uv(self):
        bm = self.bm
        bm.normal_update()
        uvl = bm.loops.layers.uv.verify()
        islands = {}
        for f in bm.faces:
            if f[self.ul]:
                continue
            islands.setdefault(f[self.il], []).append(f)
        rng = self.rng
        for faces in islands.values():
            tile = faces[0][self.tl]
            u0, v0, u1, v1, size = TILES[tile]
            nsum = Vector((0, 0, 0))
            for f in faces:
                nsum += f.normal * f.calc_area()
            ax = max(range(3), key=lambda i: abs(nsum[i]))
            ua, va = [i for i in range(3) if i != ax]
            if ax == 0:  # side views: u runs front-to-back, v up (keeps cracks upright)
                ua, va = 1, 2
            elif ax == 1:
                ua, va = 0, 2
            else:
                ua, va = 0, 1
            pts = [(l.vert.co[ua] / size, l.vert.co[va] / (size / 2)) for f in faces for l in f.loops]
            mnu, mxu = min(p[0] for p in pts), max(p[0] for p in pts)
            mnv, mxv = min(p[1] for p in pts), max(p[1] for p in pts)
            eu, ev = mxu - mnu + 1e-6, mxv - mnv + 1e-6
            tw, th = (u1 - u0) - 2 * PAD, (v1 - v0) - 2 * PAD
            k = min(1.0, 0.97 * tw / eu, 0.97 * th / ev)
            ou = rng.uniform(u0 + PAD, u0 + PAD + max(0.0, tw - eu * k))
            ov = rng.uniform(v0 + PAD, v0 + PAD + max(0.0, th - ev * k))
            for f in faces:
                for l in f.loops:
                    l[uvl].uv = (ou + (l.vert.co[ua] / size - mnu) * k, ov + (l.vert.co[va] / (size / 2) - mnv) * k)


def part_object(name, bb, bone, collection=None):
    bb.finish()
    mesh = bpy.data.meshes.new(name)
    bb.bm.to_mesh(mesh)
    bb.bm.free()
    obj = bpy.data.objects.new(name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)
    if bone:
        vg = obj.vertex_groups.new(name=bone)
        vg.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    return obj


def tri_count(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# ----------------------------------------------------------------------------- textures
def _fbm(h, w, octaves, rng, persistence=0.55, base=3):
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    tot = 0.0
    ys = np.arange(h, dtype=np.float32) / h
    xs = np.arange(w, dtype=np.float32) / w
    for o in range(octaves):
        gy, gx = base * 2 ** o, base * 2 ** o * 2
        grid = rng.random((gy + 2, gx + 2)).astype(np.float32)
        y = ys * gy
        x = xs * gx
        y0, x0 = y.astype(int), x.astype(int)
        fy, fx = y - y0, x - x0
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        a = grid[np.ix_(y0, x0)]
        bb = grid[np.ix_(y0, x0 + 1)]
        c = grid[np.ix_(y0 + 1, x0)]
        d = grid[np.ix_(y0 + 1, x0 + 1)]
        top = a * (1 - fx)[None, :] + bb * fx[None, :]
        bot = c * (1 - fx)[None, :] + d * fx[None, :]
        out += amp * (top * (1 - fy)[:, None] + bot * fy[:, None])
        tot += amp
        amp *= persistence
    return out / tot


def _draw_cracks(mask, rng, count, length, branch=0.25, width=2):
    """Random-walk crack network drawn into mask (float array, 0..1)."""
    h, w = mask.shape

    def walk(x, y, ang, steps, depth):
        for _ in range(steps):
            ang += rng.uniform(-0.55, 0.55)
            x += math.cos(ang) * 3
            y += math.sin(ang) * 3
            xi, yi = int(x) % w, int(y) % h
            for dy in range(-width, width + 1):
                for dx in range(-width, width + 1):
                    if dx * dx + dy * dy <= width * width:
                        mask[(yi + dy) % h, (xi + dx) % w] = 1.0
            if depth < 2 and rng.random() < branch / 6:
                walk(x, y, ang + rng.choice((-1, 1)) * rng.uniform(0.5, 1.2), steps // 2, depth + 1)

    for _ in range(count):
        walk(rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0, 6.28), length, 0)


def _line(mask, x0, y0, x1, y1, w):
    h, wd = mask.shape
    n = int(max(abs(x1 - x0), abs(y1 - y0)) * 1.5) + 2
    for i in range(n + 1):
        t = i / n
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        xi, yi = int(x), int(y)
        for dy in range(-w, w + 1):
            for dx in range(-w, w + 1):
                if dx * dx + dy * dy <= w * w and 0 <= yi + dy < h and 0 <= xi + dx < wd:
                    mask[yi + dy, xi + dx] = 1.0


def _runes(th, tw, rng, cell=44):
    """Rows of angular glyphs made of straight strokes on a 3x3 lattice."""
    m = np.zeros((th, tw), np.float32)
    pts = [(i, j) for i in range(3) for j in range(3)]
    for cy in range(0, th - cell, cell):
        for cx in range(0, tw - cell, cell):
            if rng.random() < 0.12:
                continue
            chosen = rng.sample(pts, rng.randint(3, 5))
            for k in range(len(chosen) - 1):
                (i0, j0), (i1, j1) = chosen[k], chosen[k + 1]
                _line(m, cx + 8 + i0 * 14, cy + 6 + j0 * 15, cx + 8 + i1 * 14, cy + 6 + j1 * 15, 2)
            _line(m, cx + 22, cy + 2, cx + 22, cy + cell - 3, 1) if rng.random() < 0.5 else None
    return m


def _normal(height, strength):
    """Tangent-space normal map (OpenGL, +Y up) from a height field whose row 0 is the bottom (v = 0)."""
    dv, du = np.gradient(height)
    nx, ny, nz = -du * strength, -dv * strength, np.ones_like(height)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5], -1)


def make_textures():
    """Returns color RGB, emissive, roughness, metalness, normal (OpenGL); row 0 = bottom of the image."""
    rng_np = np.random.default_rng(5)
    rng = random.Random(5)
    N = ATLAS
    color = np.zeros((N, N, 3), np.float32)
    emis = np.zeros((N, N), np.float32)
    rough = np.full((N, N), 0.7, np.float32)
    metal = np.zeros((N, N), np.float32)
    height = np.full((N, N), 0.5, np.float32)
    tw, th = 512, 256
    yy, xx = np.mgrid[0:th, 0:tw].astype(np.float32)

    def region(tile):
        u0, v0, u1, v1, _ = TILES[tile]
        return slice(int(v0 * N), int(v1 * N)), slice(int(u0 * N), int(u1 * N))

    # --- armor base (shared by tiles 0 and 7): gunmetal, hammered dents, scratches, rust in the pits
    base = _fbm(th, tw, 6, rng_np)
    fine = _fbm(th, tw, 7, rng_np, 0.7, 6)
    ridge = 1.0 - np.abs(_fbm(th, tw, 4, rng_np) * 2 - 1)
    dents = _fbm(th, tw, 3, rng_np, 0.5, 9)
    metalc = np.array([0.115, 0.115, 0.125], np.float32)
    rust = np.array([0.24, 0.13, 0.08], np.float32)
    t = np.clip(base * 1.5 - 0.35, 0, 1)[..., None]
    pits = np.clip((0.45 - dents) * 3.0, 0, 1)[..., None]
    col = metalc * (0.65 + 0.7 * fine[..., None]) + (rust - metalc) * (0.3 * t * np.clip(ridge[..., None] - 0.45, 0, 1) + 0.35 * pits)
    scratch = np.clip((ridge - 0.962) * 26, 0, 1)
    col = col + scratch[..., None] * 0.14
    ah = 0.55 * dents + 0.25 * fine - 0.35 * scratch
    arm_rough = 0.38 + 0.32 * fine + 0.2 * pits[..., 0]

    ys, xs = region(0)
    color[ys, xs], rough[ys, xs], metal[ys, xs], height[ys, xs] = col, arm_rough, 0.78 * (1 - 0.4 * pits[..., 0]), ah

    # --- 1 chainmail
    ys, xs = region(1)
    p = 14.0
    ring = np.abs(np.sin(xx / p * math.pi) * np.sin(yy / p * math.pi))
    ring2 = np.abs(np.sin((xx + p / 2) / p * math.pi) * np.sin((yy + p / 2) / p * math.pi))
    link = np.clip(np.maximum(ring, ring2) * 1.4, 0, 1)
    shade = 0.05 + 0.22 * link ** 1.6
    n2 = _fbm(th, tw, 5, rng_np)
    color[ys, xs] = np.stack([shade * 0.95, shade * 0.97, shade * 1.05], -1) * (0.7 + 0.6 * n2[..., None])
    rough[ys, xs], metal[ys, xs], height[ys, xs] = 0.5, 0.85, link ** 1.5

    # --- 2 leather
    ys, xs = region(2)
    g = _fbm(th, tw, 6, rng_np, 0.65, 5)
    leather = np.array([0.14, 0.08, 0.042], np.float32) * (0.6 + 0.9 * g[..., None])
    stitch = ((np.arange(tw)[None, :] % 18) < 9) & (np.abs(np.arange(th)[:, None] - 20) < 2)
    leather[stitch] = np.array([0.34, 0.26, 0.16], np.float32)
    color[ys, xs], rough[ys, xs] = leather, 0.82
    height[ys, xs] = 0.5 + 0.5 * g - 0.4 * stitch

    # --- 3 tattered red cloth
    ys, xs = region(3)
    weave = 0.5 + 0.5 * np.sin(xx / 3.0) * np.sin(yy / 3.0)
    sc = _fbm(th, tw, 6, rng_np)
    cloth = np.array([0.11, 0.016, 0.02], np.float32) * (0.45 + 0.85 * sc[..., None]) * (0.85 + 0.15 * weave[..., None])
    cloth *= (1 - 0.5 * np.clip((_fbm(th, tw, 4, rng_np) - 0.55) * 4, 0, 1))[..., None]
    color[ys, xs], rough[ys, xs], height[ys, xs] = cloth, 0.95, 0.5 + 0.3 * weave + 0.2 * sc

    # --- 4 horn / bone / wood
    ys, xs = region(4)
    rid = 0.5 + 0.5 * np.sin(yy / 5.0 + 3 * _fbm(th, tw, 3, rng_np))
    hn = _fbm(th, tw, 6, rng_np)
    horn = np.array([0.08, 0.052, 0.046], np.float32) * (0.5 + 0.9 * hn[..., None]) * (0.75 + 0.5 * rid[..., None])
    hc = np.zeros((th, tw), np.float32)
    _draw_cracks(hc, rng, 4, 40, 0.3, 1)
    horn = horn * (1 - hc[..., None]) + hc[..., None] * np.array([0.9, 0.1, 0.07], np.float32)
    color[ys, xs], emis[ys, xs], rough[ys, xs] = horn, hc * 0.7, 0.55
    height[ys, xs] = 0.5 + 0.35 * rid + 0.2 * hn - 0.5 * hc

    # --- 5 runes: bright angular glyphs on dark metal
    ys, xs = region(5)
    rn = _runes(th, tw, rng)
    halo = np.clip(_blur(rn, 3) * 2.0, 0, 1)
    dark = np.array([0.06, 0.045, 0.05], np.float32) * (0.7 + 0.6 * _fbm(th, tw, 4, rng_np)[..., None])
    glyph = np.array([1.0, 0.28, 0.14], np.float32)
    color[ys, xs] = dark * (1 - rn[..., None]) + glyph * rn[..., None]
    emis[ys, xs] = np.clip(rn + 0.22 * halo, 0, 1)
    rough[ys, xs], metal[ys, xs], height[ys, xs] = 0.45, 0.5, 0.55 - 0.3 * rn

    # --- 6 crystal / eyes / gems: bright red with facets
    ys, xs = region(6)
    cn = _fbm(th, tw, 5, rng_np)
    cr = np.zeros((th, tw, 3), np.float32)
    cr[..., 0] = 0.85 + 0.15 * cn
    cr[..., 1] = 0.05 + 0.25 * cn ** 2
    cr[..., 2] = 0.05 + 0.12 * cn ** 2
    color[ys, xs], emis[ys, xs], rough[ys, xs], height[ys, xs] = cr, 0.75 + 0.25 * cn, 0.15, 0.5 + 0.4 * cn

    # --- 7 cracked armor: same metal, a few deliberate glowing cracks, cut as grooves
    ys, xs = region(7)
    cracks = np.zeros((th, tw), np.float32)
    _draw_cracks(cracks, rng, 4, 55, 0.5, 2)
    halo = np.clip(_blur(cracks, 5) * 2.2, 0, 1)
    col7 = col * (1 - 0.6 * halo[..., None])
    col7 = col7 * (1 - cracks[..., None]) + cracks[..., None] * np.array([1.0, 0.16, 0.1], np.float32)
    color[ys, xs] = col7
    emis[ys, xs] = np.clip(cracks + 0.18 * halo, 0, 1)
    rough[ys, xs], metal[ys, xs], height[ys, xs] = arm_rough, 0.78 * (1 - cracks), ah - 0.9 * cracks - 0.25 * halo

    normal = _normal(height, 7.0)
    return color, emis, rough, metal, normal


def _blur(a, r):
    out = a.copy()
    for _ in range(r):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5.0
    return out


def write_png(path, arr):
    """arr uint8 shape (H, W, 3) or (H, W); row 0 = top. Minimal PNG writer (no external libs)."""
    h, w = arr.shape[:2]
    ch = 1 if arr.ndim == 2 else arr.shape[2]
    ctype = {1: 0, 3: 2, 4: 6}[ch]
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ctype, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def save_textures(outdir):
    os.makedirs(outdir, exist_ok=True)
    color, emis, rough, metal, normal = make_textures()

    def to8(a, srgb=False):
        a = np.clip(np.flipud(a), 0, 1)
        if srgb:
            a = a ** (1 / 2.2)
        return (a * 255 + 0.5).astype(np.uint8)

    write_png(f"{outdir}/MalKazar_ColorMap.png", to8(color, True))
    write_png(f"{outdir}/MalKazar_EmissiveMask.png", to8(emis))
    write_png(f"{outdir}/MalKazar_RoughnessMap.png", to8(rough))
    write_png(f"{outdir}/MalKazar_MetalnessMap.png", to8(metal))
    write_png(f"{outdir}/MalKazar_NormalMap_OpenGL.png", to8(normal))
    flipped = normal.copy()
    flipped[..., 1] = 1.0 - flipped[..., 1]
    write_png(f"{outdir}/MalKazar_NormalMap_DirectX.png", to8(flipped))


def make_material(outdir, name="MalKazar_Mat", emission=2.2):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")

    def img(fname, cs):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(f"{outdir}/{fname}")
        n.image.colorspace_settings.name = cs
        return n

    col, em, ro, me = img("MalKazar_ColorMap.png", "sRGB"), img("MalKazar_EmissiveMask.png", "Non-Color"), img("MalKazar_RoughnessMap.png", "Non-Color"), img("MalKazar_MetalnessMap.png", "Non-Color")
    nm_img = img("MalKazar_NormalMap_OpenGL.png", "Non-Color")
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 0.9
    nt.links.new(nm_img.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    nt.links.new(em.outputs["Color"], mix.inputs[6])
    nt.links.new(col.outputs["Color"], mix.inputs[7])
    nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(ro.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(me.outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(mix.outputs[2], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = emission
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat
