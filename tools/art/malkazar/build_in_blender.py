"""Run inside Blender: builds Mal'Kazar (body, staff, rig, 7 animations), saves .blend and exports FBX.

Usage (Blender Python console / MCP):  exec(open(".../build_in_blender.py").read())  with OUT set to a folder.
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import importlib

import mk_lib as L
import mk_build as M
import mk_rig as G

for m in (L, M, G):
    importlib.reload(m)
