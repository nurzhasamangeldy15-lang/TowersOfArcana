"""Mal'Kazar rig (R15-style bone names + 3 cape bones), animations and export."""
import math

import bpy
from mathutils import Matrix, Vector

from mk_build import CAPE, J

FPS = 24
AXES = {"X": Vector((1, 0, 0)), "Y": Vector((0, 1, 0)), "Z": Vector((0, 0, 1))}


def build_armature():
    data = bpy.data.armatures.new("MalKazar_Rig")
    arm = bpy.data.objects.new("MalKazar_Rig", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = data.edit_bones

    def bone(name, head, tail, parent=None, connect=False):
        b = eb.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        return b

    bone("HumanoidRootPart", (0, 0, 1.0), (0, 0, 1.28))
    bone("LowerTorso", (0, 0, 1.28), (0, 0, 1.5), "HumanoidRootPart", True)
    bone("UpperTorso", (0, 0, 1.5), (0, 0, 2.0), "LowerTorso", True)
    bone("Head", (0, 0, 2.0), (0, 0, 2.5), "UpperTorso", True)
    bone("CapeBone1", CAPE[0], CAPE[1], "UpperTorso", False)
    bone("CapeBone2", CAPE[1], CAPE[2], "CapeBone1", True)
    bone("CapeBone3", CAPE[2], CAPE[3], "CapeBone2", True)
    for side, s in (("Left", 1), ("Right", -1)):
        j = J(s)
        bone(f"{side}UpperArm", j["shoulder"], j["elbow"], "UpperTorso", False)
        bone(f"{side}LowerArm", j["elbow"], j["wrist"], f"{side}UpperArm", True)
        bone(f"{side}Hand", j["wrist"], j["fingers"], f"{side}LowerArm", True)
        bone(f"{side}UpperLeg", j["hip"], j["knee"], "LowerTorso", False)
        bone(f"{side}LowerLeg", j["knee"], j["ankle"], f"{side}UpperLeg", True)
        bone(f"{side}Foot", j["ankle"], j["toe"], f"{side}LowerLeg", True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def bind(body, arm):
    body.parent = arm
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm


def attach_staff(staff, arm, bone="RightHand"):
    b = arm.data.bones[bone]
    tail_mat = arm.matrix_world @ b.matrix_local @ Matrix.Translation((0, b.length, 0))
    world = staff.matrix_world.copy()
    staff.parent = arm
    staff.parent_type = "BONE"
    staff.parent_bone = bone
    staff.matrix_parent_inverse = tail_mat.inverted()
    staff.matrix_world = world


# ----------------------------------------------------------------------------- animation helpers
def _rot(spec):
    r = Matrix.Identity(3)
    for axis, deg in spec:
        r = Matrix.Rotation(math.radians(deg), 3, AXES[axis]) @ r
    return r


def pose(arm, bones):
    for pb in arm.pose.bones:
        rest = pb.bone.matrix_local.to_3x3()
        spec = bones.get(pb.name, {})
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (rest.inverted() @ _rot(spec.get("rot", [])) @ rest).to_quaternion()
        pb.location = rest.inverted() @ Vector(spec.get("move", (0, 0, 0)))


def key(arm, frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def make_action(arm, name, keys, loop=False):
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    for frame, spec in keys:
        pose(arm, spec)
        key(arm, frame)
    act.use_fake_user = True
    act.frame_range = (keys[0][0], keys[-1][0])
    if hasattr(act, "use_frame_range"):
        act.use_frame_range = True
    act.use_cyclic = loop
    return act


def mirror(spec):
    out = {}
    for k, v in spec.items():
        if k.startswith("Left"):
            k2 = "Right" + k[4:]
        elif k.startswith("Right"):
            k2 = "Left" + k[5:]
        else:
            k2 = k
        v = dict(v)
        if "rot" in v and (k.startswith("Left") or k.startswith("Right") or k in ("UpperTorso", "LowerTorso", "Head")):
            v["rot"] = [(a, -d if a in ("Z", "Y") else d) for a, d in v["rot"]]
        out[k2] = v
    return out


def cape(a1, a2, a3):
    return {"CapeBone1": {"rot": [("X", a1)]}, "CapeBone2": {"rot": [("X", a2)]}, "CapeBone3": {"rot": [("X", a3)]}}


def merge(*dicts):
    out = {}
    for d in dicts:
        for k, v in d.items():
            out.setdefault(k, {}).update(v)
    return out


def build_animations(arm):
    A = {}

    # ---- Idle: relaxed combat stance (weight on the left leg, knees bent, torso turned), breathing on top
    def idle(tz, tx, yaw, arm_x, c):
        return merge(
            {"HumanoidRootPart": {"move": (0, 0, -0.05 + tz)}, "LowerTorso": {"rot": [("Z", 5), ("X", 2)]},
             "UpperTorso": {"rot": [("X", 6 + tx), ("Z", -9 + yaw)]}, "Head": {"rot": [("X", 3 - tx * 1.2), ("Z", 10 - yaw * 0.8)]},
             "LeftUpperArm": {"rot": [("X", -20 + arm_x), ("Z", 6)]}, "LeftLowerArm": {"rot": [("X", -28 - arm_x * 1.5)]},
             "RightUpperArm": {"rot": [("X", -14 + arm_x * 0.3)]}, "RightLowerArm": {"rot": [("X", -22)]},
             "LeftUpperLeg": {"rot": [("X", -12)]}, "LeftLowerLeg": {"rot": [("X", 20)]},
             "RightUpperLeg": {"rot": [("X", 8), ("Z", -4)]}, "RightLowerLeg": {"rot": [("X", 16)]},
             "LeftFoot": {"rot": [("X", -8)]}, "RightFoot": {"rot": [("X", -8)]}},
            cape(*c))
    A["Idle"] = make_action(arm, "MalKazar_Idle", [
        (1, idle(0.0, 0.0, 0.0, 0.0, (4, 6, 8))),
        (19, idle(0.02, 1.5, 1.2, -2.5, (6, 9, 12))),
        (37, idle(0.035, 2.5, 0.0, -3.5, (8, 12, 15))),
        (55, idle(0.02, 1.5, -1.2, -2.5, (6, 9, 12))),
        (73, idle(0.0, 0.0, 0.0, 0.0, (4, 6, 8))),
    ], loop=True)

    # ---- Walk (1 s loop)
    def walk(lu, ll, ru, rl, la, ra, yaw, dz, c):
        return merge(
            {"HumanoidRootPart": {"move": (0, 0, dz)},
             "LeftUpperLeg": {"rot": [("X", lu)]}, "LeftLowerLeg": {"rot": [("X", ll)]},
             "RightUpperLeg": {"rot": [("X", ru)]}, "RightLowerLeg": {"rot": [("X", rl)]},
             "LeftUpperArm": {"rot": [("X", la)]}, "LeftLowerArm": {"rot": [("X", -6)]},
             "RightUpperArm": {"rot": [("X", ra)]}, "RightLowerArm": {"rot": [("X", -8)]},
             "UpperTorso": {"rot": [("Z", yaw), ("X", 3)]}, "Head": {"rot": [("Z", -yaw * 0.6)]}},
            cape(*c))
    w1 = walk(-26, 4, 20, 8, 16, -10, 4, -0.035, (8, 12, 16))
    w2 = walk(-4, 6, -12, 58, 4, -4, 0, 0.03, (5, 8, 12))
    w3 = walk(20, 8, -26, 4, -14, 2, -4, -0.035, (8, 12, 16))
    w4 = walk(-12, 58, -4, 6, -2, -6, 0, 0.03, (5, 8, 12))
    A["Walk"] = make_action(arm, "MalKazar_Walk", [(1, w1), (7, w2), (13, w3), (19, w4), (25, w1)], loop=True)

    # ---- Attack: two-handed overhead staff slam
    def atk(tx, yaw, ru, rl, lu, ll, root, lf, bk, hd, c):
        return merge(
            {"HumanoidRootPart": {"move": root}, "UpperTorso": {"rot": [("X", tx), ("Z", yaw)]}, "Head": {"rot": [("X", hd)]},
             "RightUpperArm": {"rot": [("X", ru)]}, "RightLowerArm": {"rot": [("X", rl)]},
             "LeftUpperArm": {"rot": [("X", lu), ("Z", 12)]}, "LeftLowerArm": {"rot": [("X", ll)]},
             "LeftUpperLeg": {"rot": [("X", -lf)]}, "LeftLowerLeg": {"rot": [("X", lf * 0.8)]},
             "RightUpperLeg": {"rot": [("X", bk)]}, "RightLowerLeg": {"rot": [("X", bk * 0.8)]}},
            cape(*c))
    A["Attack"] = make_action(arm, "MalKazar_Attack", [
        (1, atk(0, 0, -3, -6, 0, 0, (0, 0, 0), 0, 0, 0, (0, 0, 0))),
        (14, atk(-14, 8, -152, -22, -110, -30, (0, 0.08, 0.04), 4, 6, -10, (-6, -4, -2))),
        (20, atk(-16, 10, -165, -18, -122, -26, (0, 0.1, 0.05), 6, 8, -12, (-8, -6, -4))),
        (27, atk(26, -8, -48, -10, -42, -22, (0, -0.35, -0.16), 24, 14, 20, (14, 18, 22))),
        (34, atk(22, -6, -52, -12, -46, -24, (0, -0.35, -0.16), 24, 14, 16, (10, 14, 16))),
        (48, atk(8, -2, -14, -8, -10, -10, (0, -0.12, -0.05), 8, 6, 4, (4, 6, 8))),
        (60, atk(0, 0, -3, -6, 0, 0, (0, 0, 0), 0, 0, 0, (0, 0, 0))),
    ])

    # ---- Cast: staff raised overhead, left palm forward
    def cast(tx, ru, rl, lu, ll, hd, up, c):
        return merge(
            {"HumanoidRootPart": {"move": (0, 0, up)}, "UpperTorso": {"rot": [("X", tx)]}, "Head": {"rot": [("X", hd)]},
             "RightUpperArm": {"rot": [("X", ru), ("Z", -8)]}, "RightLowerArm": {"rot": [("X", rl)]},
             "LeftUpperArm": {"rot": [("X", lu), ("Z", 14)]}, "LeftLowerArm": {"rot": [("X", ll)]}},
            cape(*c))
    A["Cast"] = make_action(arm, "MalKazar_Cast", [
        (1, cast(0, -3, -6, 0, 0, 0, 0, (0, 0, 0))),
        (16, cast(-6, -110, -22, -70, -14, -8, 0.04, (-4, -2, 0))),
        (32, cast(-10, -152, -16, -86, -10, -14, 0.1, (-8, -6, -4))),
        (52, cast(-10, -152, -16, -86, -10, -14, 0.1, (-8, -6, -4))),
        (68, cast(0, -3, -6, 0, 0, 0, 0, (0, 0, 0))),
    ])

    # ---- Summon: lift the staff, stamp it down, left arm sweeps outward
    def summon(tx, ru, rl, lu, lz, root, hd, c):
        return merge(
            {"HumanoidRootPart": {"move": root}, "UpperTorso": {"rot": [("X", tx)]}, "Head": {"rot": [("X", hd)]},
             "RightUpperArm": {"rot": [("X", ru)]}, "RightLowerArm": {"rot": [("X", rl)]},
             "LeftUpperArm": {"rot": [("X", lu), ("Z", lz)]}, "LeftLowerArm": {"rot": [("X", -14)]}},
            cape(*c))
    A["Summon"] = make_action(arm, "MalKazar_Summon", [
        (1, summon(0, -3, -6, 0, 0, (0, 0, 0), 0, (0, 0, 0))),
        (18, summon(-8, -138, -18, -40, 40, (0, 0, 0.1), -12, (-6, -4, -2))),
        (28, summon(-12, -160, -14, -30, 58, (0, 0, 0.14), -16, (-8, -6, -4))),
        (36, summon(16, -38, -8, -60, 30, (0, -0.1, -0.12), 14, (14, 18, 22))),
        (60, summon(14, -34, -8, -64, 34, (0, -0.1, -0.12), 10, (8, 10, 12))),
        (76, summon(0, -3, -6, 0, 0, (0, 0, 0), 0, (0, 0, 0))),
    ])

    # ---- Hit
    def hit(tx, hd, ua, back, leg, c):
        return merge(
            {"HumanoidRootPart": {"move": (0, back, 0)}, "UpperTorso": {"rot": [("X", tx)]}, "Head": {"rot": [("X", hd)]},
             "LeftUpperArm": {"rot": [("X", ua)]}, "RightUpperArm": {"rot": [("X", -3 + ua * 0.5)]},
             "LeftUpperLeg": {"rot": [("X", -leg)]}, "LeftLowerLeg": {"rot": [("X", leg * 1.5)]},
             "RightUpperLeg": {"rot": [("X", leg * 0.5)]}},
            cape(*c))
    A["Hit"] = make_action(arm, "MalKazar_Hit", [
        (1, hit(0, 0, 0, 0, 0, (0, 0, 0))),
        (5, hit(-14, -18, 14, 0.14, 6, (12, 16, 20))),
        (12, hit(-5, -6, 5, 0.05, 2, (4, 6, 8))),
        (22, hit(0, 0, 0, 0, 0, (0, 0, 0))),
    ])

    # ---- Death: stagger, kneel, topple forward
    def die(rootmove, rootrot, torso, head, leg, knee, arms, c):
        return merge(
            {"HumanoidRootPart": {"move": rootmove, "rot": rootrot}, "UpperTorso": {"rot": [("X", torso)]}, "Head": {"rot": [("X", head)]},
             "LeftUpperArm": {"rot": [("X", arms), ("Z", 12)]}, "RightUpperArm": {"rot": [("X", arms), ("Z", -12)]},
             "LeftUpperLeg": {"rot": [("X", -leg)]}, "RightUpperLeg": {"rot": [("X", -leg)]},
             "LeftLowerLeg": {"rot": [("X", knee)]}, "RightLowerLeg": {"rot": [("X", knee)]}},
            cape(*c))
    A["Death"] = make_action(arm, "MalKazar_Death", [
        (1, die((0, 0, 0), [], 0, 0, 0, 0, 0, (0, 0, 0))),
        (10, die((0, 0.12, -0.02), [], -12, -16, 4, 6, 10, (12, 16, 20))),
        (26, die((0, 0.05, -0.5), [], 10, 14, 72, 120, -10, (4, 6, 8))),
        (44, die((0, 0.12, -0.62), [("X", 38)], 22, 22, 74, 124, -30, (-10, -14, -18))),
        (62, die((0, 0.3, -0.84), [("X", 80)], 18, 14, 40, 70, -60, (-30, -40, -50))),
        (80, die((0, 0.34, -0.88), [("X", 84)], 14, 10, 30, 56, -70, (-34, -46, -56))),
    ])
    return A


# ----------------------------------------------------------------------------- export
FBX = dict(apply_scale_options="FBX_SCALE_UNITS", add_leaf_bones=False, use_custom_props=True, mesh_smooth_type="FACE", use_mesh_modifiers=False)


def clean_attributes(obj):
    for name in ("tile", "isl", "uvset"):
        if name in obj.data.attributes:
            obj.data.attributes.remove(obj.data.attributes[name])


def export_rig(path, arm, body):
    clean_attributes(body)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"ARMATURE", "MESH"}, path_mode="COPY", embed_textures=True, bake_anim=False, **FBX)


def export_animation(path, arm, action):
    arm.animation_data_create()
    arm.animation_data.action = action
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    s, e = action.frame_range
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = int(s), int(e)
    bpy.context.scene.render.fps = FPS
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"ARMATURE"}, bake_anim=True, bake_anim_use_all_actions=False, bake_anim_use_nla_strips=False, bake_anim_force_startend_keying=True, bake_anim_simplify_factor=0.0, **FBX)


def export_staff(path, staff):
    clean_attributes(staff)
    keep = (staff.parent, staff.parent_type, staff.parent_bone, staff.matrix_world.copy())
    mw = staff.matrix_world.copy()
    staff.parent = None
    staff.matrix_world = mw
    staff.location = (0, 0, 0)  # staff exported upright with its bottom at the origin
    bpy.ops.object.select_all(action="DESELECT")
    staff.select_set(True)
    bpy.context.view_layer.objects.active = staff
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"}, path_mode="COPY", embed_textures=True, bake_anim=False, **FBX)
    return keep
