#!/usr/bin/env python3
"""Bake exact axis-aligned cuboid colliders directly from building .glb meshes.

Each building shell's triangles are rasterized onto a fine 3D voxel grid across
height bands (preserving doorways, windows, verandas, and interior space) and
greedily merged into minimal normalized [0..1]^3 AABBs relative to the shell's
own bounding box so Roblox runtime placement stays exact regardless of scale
or root pivot.
"""

from __future__ import annotations

import json
import os
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_FILE = ROOT / "src" / "ServerScriptService" / "Internal" / "BakedBuildingColliders.lua"


def load_glb_triangles(path: Path) -> list[tuple[tuple[float, float, float], tuple[float, float, float], tuple[float, float, float]]]:
    data = path.read_bytes()
    jlen, _ = struct.unpack("<2I", data[12:20])
    gltf = json.loads(data[20 : 20 + jlen])
    blen, _ = struct.unpack("<2I", data[20 + jlen : 28 + jlen])
    bin_data = data[28 + jlen : 28 + jlen + blen]

    def read_acc(idx: int):
        acc = gltf["accessors"][idx]
        bv = gltf["bufferViews"][acc["bufferView"]]
        off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        ct = acc["componentType"]
        tp = acc["type"]
        ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[tp]
        fmt_ch = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}[ct]
        sz = struct.calcsize(fmt_ch) * ncomp
        stride = bv.get("byteStride", sz)
        out = []
        for i in range(acc["count"]):
            vals = struct.unpack_from("<" + fmt_ch * ncomp, bin_data, off + i * stride)
            out.append(vals if ncomp > 1 else vals[0])
        return out

    tris = []
    for node in gltf.get("nodes", []):
        m_idx = node.get("mesh")
        if m_idx is None:
            continue
        t = node.get("translation", [0.0, 0.0, 0.0])
        for prim in gltf["meshes"][m_idx]["primitives"]:
            pos = read_acc(prim["attributes"]["POSITION"])
            ind = read_acc(prim["indices"]) if "indices" in prim else list(range(len(pos)))
            for i in range(0, len(ind), 3):
                p0, p1, p2 = pos[ind[i]], pos[ind[i + 1]], pos[ind[i + 2]]
                tris.append((
                    (p0[0] + t[0], p0[1] + t[1], p0[2] + t[2]),
                    (p1[0] + t[0], p1[1] + t[1], p1[2] + t[2]),
                    (p2[0] + t[0], p2[1] + t[1], p2[2] + t[2]),
                ))
    return tris


def greedy_2d_rects(grid: list[list[int]]) -> list[tuple[int, int, int, int]]:
    nz = len(grid)
    nx = len(grid[0])
    used = [[False] * nx for _ in range(nz)]
    rects: list[tuple[int, int, int, int]] = []
    for z in range(nz):
        for x in range(nx):
            if grid[z][x] and not used[z][x]:
                w = 1
                while x + w < nx and grid[z][x + w] and not used[z][x + w]:
                    w += 1
                h = 1
                while z + h < nz and all(grid[z + h][xx] and not used[z + h][xx] for xx in range(x, x + w)):
                    h += 1
                for zz in range(z, z + h):
                    for xx in range(x, x + w):
                        used[zz][xx] = True
                rects.append((x, z, x + w, z + h))
    return rects


def bake_shell(path: Path, bands: list[tuple[float, float]], cell: float, add_cap_slab: bool = False):
    tris = load_glb_triangles(path)
    xs = [v[0] for tri in tris for v in tri]
    ys = [v[1] for tri in tris for v in tri]
    zs = [v[2] for tri in tris for v in tri]
    x0, x1 = min(xs), max(xs)
    y0, y1 = min(ys), max(ys)
    z0, z1 = min(zs), max(zs)
    sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
    nx = max(1, round(sx / cell))
    nz = max(1, round(sz / cell))
    dx = sx / nx
    dz = sz / nz

    boxes: list[tuple[float, float, float, float, float, float]] = []
    for by0, by1 in bands:
        grid = [[0] * nx for _ in range(nz)]
        for v0, v1, v2 in tris:
            ty0 = min(v0[1], v1[1], v2[1])
            ty1 = max(v0[1], v1[1], v2[1])
            if ty1 < by0 or ty0 > by1:
                continue
            edge = max(
                abs(v1[0] - v0[0]), abs(v1[1] - v0[1]), abs(v1[2] - v0[2]),
                abs(v2[0] - v0[0]), abs(v2[1] - v0[1]), abs(v2[2] - v0[2]),
                abs(v2[0] - v1[0]), abs(v2[1] - v1[1]), abs(v2[2] - v1[2]),
            )
            steps = max(2, min(48, int(edge / (cell * 0.4)) + 1))
            for i in range(steps + 1):
                u = i / steps
                for j in range(steps + 1 - i):
                    v = j / steps
                    w = 1.0 - u - v
                    py = v0[1] * u + v1[1] * v + v2[1] * w
                    if by0 <= py <= by1:
                        px = v0[0] * u + v1[0] * v + v2[0] * w
                        pz = v0[2] * u + v1[2] * v + v2[2] * w
                        gx = min(nx - 1, max(0, int((px - x0) / dx)))
                        gz = min(nz - 1, max(0, int((pz - z0) / dz)))
                        grid[gz][gx] = 1
        fy0 = max(0.0, (by0 - y0) / sy)
        fy1 = min(1.0, (by1 - y0) / sy)
        for rx0, rz0, rx1, rz1 in greedy_2d_rects(grid):
            boxes.append((rx0 / nx, fy0, rz0 / nz, rx1 / nx, fy1, rz1 / nz))

    if add_cap_slab:
        # Solid ceiling cap inside main building shell footprint so players cannot climb/drop through the roof
        boxes.append((0.03, 0.88, 0.03, 0.97, 1.00, 0.82))

    return boxes


SPECS = [
    ("b01", ROOT / "assets/models/buildings/Building01_AwakeningHouse/Building01_Shell.glb", [(0.42, 2.75), (2.85, 6.45)], 0.28, True),
    ("b01_roof", ROOT / "assets/models/buildings/Building01_AwakeningHouse/Building01_Roof.glb", [(3.15, 3.90), (3.90, 4.75), (4.75, 5.65), (5.65, 6.90), (6.90, 8.45)], 0.38, False),
    ("b02", ROOT / "assets/models/buildings/Building02_ArcaneArchive/Building02_Shell.glb", [(0.55, 3.15), (3.50, 4.10), (4.10, 7.60), (7.60, 10.90)], 0.32, True),
    ("b02_roof", ROOT / "assets/models/buildings/Building02_ArcaneArchive/Building02_Roof.glb", [(7.75, 8.80), (8.80, 9.90), (9.90, 11.10), (11.10, 12.90)], 0.42, False),
    ("b03_a", ROOT / "assets/models/buildings/Building03_MainGate/Building03_A_StoneArchway.glb", [(0.20, 5.65), (5.90, 8.80)], 0.30, False),
    ("b03_c", ROOT / "assets/models/buildings/Building03_MainGate/Building03_C_Watchtower.glb", [(0.20, 6.20), (6.20, 11.15)], 0.32, False),
    ("b04", ROOT / "assets/models/buildings/Building04_RuinedTower/Building04_Tower.glb", [(0.45, 3.55), (4.25, 9.00), (9.00, 20.20)], 0.32, False),
]


def main() -> None:
    lines = [
        "--!strict",
        "-- Auto-generated by tools/bake_building_colliders.py from assets/models/buildings/*.glb.",
        "-- Each entry is { fx0, fy0, fz0, fx1, fy1, fz1 } normalized inside the Shell bounding box.",
        "",
        "local BakedBuildingColliders: { [string]: { { number } } } = {",
    ]
    for key, path, bands, cell, cap in SPECS:
        boxes = bake_shell(path, bands, cell, cap)
        print(f"{key}: {len(boxes)} boxes")
        lines.append(f"\t{key} = {{")
        for b in boxes:
            lines.append(f"\t\t{{ {b[0]:.4f}, {b[1]:.4f}, {b[2]:.4f}, {b[3]:.4f}, {b[4]:.4f}, {b[5]:.4f} }},")
        lines.append("\t},")
    lines.append("}")
    lines.append("")
    lines.append("return BakedBuildingColliders")
    OUT_FILE.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {OUT_FILE}")


if __name__ == "__main__":
    main()
