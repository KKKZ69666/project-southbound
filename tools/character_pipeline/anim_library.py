"""Complete biomechanical humanoid animation library for MILESTONE 87 (MPFB2 'game_engine' rig).

Fixes & anatomical guarantees:
  1. Zero NLA bleed: all 36 Actions are authored with animation_data.use_nla = False and
     empty nla_tracks; actions are pushed to NLA tracks ONLY after every action is finished.
  2. Exact MPFB2 rest-pose compensation:
       - upperarm_l/r rest ~42° abducted -> drop by ry = ±38° to bring arms naturally to sides.
       - lowerarm_l/r rest ALREADY bent ~43° forward ->
           * rx = +38° straightens the arm (0° anatomical bend)
           * rx = +24° gives a relaxed 19° standing/walk elbow bend
           * rx = -42° gives a crisp ~85° horizontal running forearm (never jammed into face!)
  3. Exact stance-foot ground pinning: evaluates actual world-space foot/ball bone Z while
     action is detached so Blender's depsgraph never overwrites posed bones, pinning stance
     feet squarely to Y = 0.0 in Godot.
  4. Dense 30 FPS baking (step = 1) with quaternion hemisphere continuity (q·prev_q >= 0)
     and LINEAR interpolation so loops are 100% seamless with zero 360° flips or hitches.
"""
import math
import bpy
from mathutils import Euler, Quaternion, Vector

FPS = 30

# Authored animation catalog: (name, duration_sec, loop, authored_speed_mps)
ANIM_CATALOG = [
    # Idle variations
    ("idle",            2.60, True,  0.0),
    ("idle_alt",        3.20, True,  0.0),
    ("idle_look_watch", 2.80, False, 0.0),
    # Locomotion (normal Walk, Run/Jog, Sprint)
    ("walk",            1.00, True,  1.45),
    ("jog",             0.70, True,  3.45),
    ("run",             0.70, True,  3.45),
    ("sprint",          0.54, True,  6.10),
    ("walk_start",      0.34, False, 1.05),
    ("walk_stop",       0.34, False, 0.70),
    ("turn_left_90",    0.42, False, 0.0),
    ("turn_right_90",   0.42, False, 0.0),
    # Jump & Land
    ("jump_start",      0.42, False, 0.0),
    ("fall",            0.76, True,  0.0),
    ("land",            0.38, False, 0.0),
    # Crouch
    ("crouch_down",     0.34, False, 0.0),
    ("crouch_idle",     2.20, True,  0.0),
    ("crouch_walk",     1.06, True,  1.15),
    ("stand_up",        0.34, False, 0.0),
    # Interactions
    ("interact",        0.84, False, 0.0),
    ("pickup",          1.06, False, 0.0),
    ("door_open",       0.80, False, 0.0),
    ("door_close",      0.80, False, 0.0),
    ("sit_bench",       2.40, True,  0.0),
    # Combat (non-graphic melee)
    ("combat_guard",    1.80, True,  0.0),
    ("punch",           0.52, False, 0.0),
    ("hit_react",       0.46, False, 0.0),
    ("stagger",         0.76, False, 0.0),
    # Vehicles
    ("car_enter",       1.10, False, 0.0),
    ("car_exit",        1.10, False, 0.0),
    ("sit_drive",       2.00, True,  0.0),
    ("steer_left",      0.60, True,  0.0),
    ("steer_right",     0.60, True,  0.0),
    # NPC contextual
    ("talk",            2.20, True,  0.0),
    ("work",            1.60, True,  0.0),
    ("wait_lean",       2.40, True,  0.0),
    ("react_flee_look", 0.80, False, 0.0),
]

CORE_BONES = [
    "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
    "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
    "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
    "thigh_l", "calf_l", "foot_l", "ball_l",
    "thigh_r", "calf_r", "foot_r", "ball_r",
]

FINGER_BONES_L = [
    "index_01_l", "index_02_l", "middle_01_l", "middle_02_l",
    "ring_01_l", "ring_02_l", "pinky_01_l", "pinky_02_l", "thumb_01_l",
]
FINGER_BONES_R = [
    "index_01_r", "index_02_r", "middle_01_r", "middle_02_r",
    "ring_01_r", "ring_02_r", "pinky_01_r", "pinky_02_r", "thumb_01_r",
]

ALL_KEY_BONES = CORE_BONES + FINGER_BONES_L + FINGER_BONES_R

# Ground-pinned clips: pelvis Z is auto-adjusted per frame so lowest foot rests cleanly on Z = 0
GROUND_PIN_CLIPS = {
    "idle", "idle_alt", "idle_look_watch",
    "walk", "walk_start", "walk_stop", "turn_left_90", "turn_right_90",
    "crouch_idle", "crouch_walk", "crouch_down", "stand_up",
    "land", "interact", "pickup", "door_open", "door_close",
    "combat_guard", "punch", "hit_react", "stagger",
    "talk", "work", "wait_lean", "react_flee_look",
}


def _world_euler_to_bone_quat(arm_obj, bone_name: str, rx_deg: float, ry_deg: float, rz_deg: float) -> Quaternion:
    bone = arm_obj.data.bones[bone_name]
    rest3 = bone.matrix_local.to_3x3()
    wmat = Euler((math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ").to_matrix()
    local_mat = rest3.inverted() @ wmat @ rest3
    return local_mat.to_quaternion()


def _world_offset_to_bone_loc(arm_obj, bone_name: str, world_delta: Vector) -> Vector:
    bone = arm_obj.data.bones[bone_name]
    rest3 = bone.matrix_local.to_3x3()
    return rest3.inverted() @ world_delta


def _reset_pose(arm_obj):
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion((1, 0, 0, 0))
        pb.location = Vector((0, 0, 0))
        pb.scale = Vector((1, 1, 1))


def _apply_finger_curl(arm_obj, curl_l: float, curl_r: float):
    for bname in FINGER_BONES_L:
        if bname in arm_obj.pose.bones:
            ang = math.radians(52.0 * curl_l) if "thumb" not in bname else math.radians(24.0 * curl_l)
            arm_obj.pose.bones[bname].rotation_mode = "QUATERNION"
            arm_obj.pose.bones[bname].rotation_quaternion = Euler((0.0, 0.0, ang), "XYZ").to_quaternion()
    for bname in FINGER_BONES_R:
        if bname in arm_obj.pose.bones:
            ang = math.radians(-52.0 * curl_r) if "thumb" not in bname else math.radians(-24.0 * curl_r)
            arm_obj.pose.bones[bname].rotation_mode = "QUATERNION"
            arm_obj.pose.bones[bname].rotation_quaternion = Euler((0.0, 0.0, ang), "XYZ").to_quaternion()


def _measure_min_foot_z(arm_obj) -> float:
    min_z = 999.0
    for fname in ("foot_l", "ball_l", "foot_r", "ball_r"):
        if fname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[fname]
            z_h = (arm_obj.matrix_world @ pb.head).z
            z_t = (arm_obj.matrix_world @ pb.tail).z
            min_z = min(min_z, z_h, z_t)
    return min_z


def _apply_pose_dict(arm_obj, pose_rot: dict, pelvis_world_delta: Vector,
                     curl_l: float = 0.35, curl_r: float = 0.35,
                     pin_ground: bool = False, rest_foot_z: float = 0.07,
                     target_flight_z: float = 0.0):
    """Apply pose to arm_obj while NO action or NLA is attached (guaranteed clean evaluation)."""
    _reset_pose(arm_obj)
    for bname, degs in pose_rot.items():
        if bname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[bname]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = _world_euler_to_bone_quat(arm_obj, bname, degs[0], degs[1], degs[2])
    _apply_finger_curl(arm_obj, curl_l, curl_r)

    if "pelvis" in arm_obj.pose.bones:
        arm_obj.pose.bones["pelvis"].location = _world_offset_to_bone_loc(arm_obj, "pelvis", pelvis_world_delta)

    if (pin_ground or target_flight_z >= 0.0) and "pelvis" in arm_obj.pose.bones:
        if pin_ground:
            bpy.context.view_layer.update()
            min_foot_z = _measure_min_foot_z(arm_obj)
            if min_foot_z < 900.0:
                dz = (rest_foot_z + target_flight_z) - min_foot_z
                adj_delta = pelvis_world_delta + Vector((0.0, 0.0, dz))
                arm_obj.pose.bones["pelvis"].location = _world_offset_to_bone_loc(arm_obj, "pelvis", adj_delta)


def _base_relaxed_arms(arm_drop: float = 38.0, elbow_rx: float = 26.0):
    """Natural relaxed arms hanging at the sides.
    Remember: MPFB2 lowerarm rest pose already bends ~43° forward, so:
      elbow_rx = +26° => gentle 17° natural relaxed elbow bend
      elbow_rx = +38° => nearly straight arm (5° bend)
      elbow_rx = -42° => athletic 85° horizontal running forearm
    """
    return {
        "clavicle_l": (0.0, 4.0, 0.0),
        "upperarm_l": (2.0, arm_drop, 0.0),
        "lowerarm_l": (elbow_rx, 0.0, 0.0),
        "hand_l": (0.0, 0.0, 0.0),
        "clavicle_r": (0.0, -4.0, 0.0),
        "upperarm_r": (2.0, -arm_drop, 0.0),
        "lowerarm_r": (elbow_rx, 0.0, 0.0),
        "hand_r": (0.0, 0.0, 0.0),
    }


def _merge(base: dict, overrides: dict) -> dict:
    out = dict(base)
    for k, v in overrides.items():
        out[k] = v
    return out


def _lerp_pose(p0: dict, p1: dict, a: float) -> dict:
    keys = set(p0.keys()) | set(p1.keys())
    out = {}
    for k in keys:
        v0 = p0.get(k, (0.0, 0.0, 0.0))
        v1 = p1.get(k, (0.0, 0.0, 0.0))
        out[k] = (
            v0[0] + (v1[0] - v0[0]) * a,
            v0[1] + (v1[1] - v0[1]) * a,
            v0[2] + (v1[2] - v0[2]) * a,
        )
    return out


def _sample_cyclic_keys(t: float, keys: list):
    """Smoothly interpolate cyclic keyframes: (phase, pose, pelvis_delta, curl_l, curl_r)."""
    t = t % 1.0
    n = len(keys)
    idx0 = 0
    for i in range(n):
        if keys[i][0] <= t:
            idx0 = i
    idx1 = (idx0 + 1) % n
    p0 = keys[idx0][0]
    p1 = keys[idx1][0] if idx1 > idx0 else 1.0
    span = max(1e-5, p1 - p0)
    u = (t - p0) / span
    # Smoothstep for organic acceleration/deceleration
    a = u * u * (3.0 - 2.0 * u)
    pose = _lerp_pose(keys[idx0][1], keys[idx1][1], a)
    delta = keys[idx0][2].lerp(keys[idx1][2], a)
    cl = keys[idx0][3] + (keys[idx1][3] - keys[idx0][3]) * a
    cr = keys[idx0][4] + (keys[idx1][4] - keys[idx0][4]) * a
    return pose, delta, cl, cr


def _mirror_pose(pose: dict) -> dict:
    out = {}
    for k, v in pose.items():
        if k.endswith("_l"):
            out[k[:-2] + "_r"] = (v[0], -v[1], -v[2])
        elif k.endswith("_r"):
            out[k[:-2] + "_l"] = (v[0], -v[1], -v[2])
        else:
            out[k] = (v[0], -v[1], -v[2])
    return out


def _eval_walk_keys(t: float):
    """Normal, relaxed human walking cycle (1.45 m/s, 4 phases).
    t=0.00: Right heel strike, Left toe-off, Left arm forward, Right arm back.
    t=0.25: Right stance passing, Left knee swinging forward, arms passing sides.
    t=0.50: Left heel strike (exact mirror).
    t=0.75: Left stance passing (exact mirror).
    """
    contact_r = {
        "pelvis": (2.5, -2.0, -5.5),
        "spine_01": (2.0, 1.0, 2.5),
        "spine_02": (1.5, 1.0, 4.0),
        "spine_03": (1.0, 0.0, 3.0),
        "neck_01": (-1.5, 0.0, -2.0),
        "head": (-2.0, 0.0, -2.5),
        # Left arm forward (gentle 25° bend => rx=+18°); Right arm back (nearly straight => rx=+34°)
        "clavicle_l": (0.0, 3.0, 2.0),
        "upperarm_l": (-22.0, 38.0, 0.0),
        "lowerarm_l": (16.0, 0.0, 0.0),
        "clavicle_r": (0.0, -3.0, 2.0),
        "upperarm_r": (24.0, -38.0, 0.0),
        "lowerarm_r": (34.0, 0.0, 0.0),
        # Right leg reaching forward; Left leg pushing off behind
        "thigh_r": (-25.0, -3.0, 0.0),
        "calf_r": (6.0, 0.0, 0.0),
        "foot_r": (-12.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (21.0, 3.0, 0.0),
        "calf_l": (14.0, 0.0, 0.0),
        "foot_l": (18.0, 0.0, 0.0),
        "ball_l": (-18.0, 0.0, 0.0),
    }
    passing_r = {
        "pelvis": (2.0, 2.0, 0.0),
        "spine_01": (1.5, -1.0, 0.0),
        "spine_02": (1.5, -1.0, 0.0),
        "spine_03": (1.0, 0.0, 0.0),
        "neck_01": (-1.0, 0.0, 0.0),
        "head": (-1.5, 0.0, 0.0),
        # Both arms hanging cleanly past hips
        "clavicle_l": (0.0, 4.0, 0.0),
        "upperarm_l": (2.0, 39.0, 0.0),
        "lowerarm_l": (25.0, 0.0, 0.0),
        "clavicle_r": (0.0, -4.0, 0.0),
        "upperarm_r": (2.0, -39.0, 0.0),
        "lowerarm_r": (25.0, 0.0, 0.0),
        # Right leg straight supporting body; Left knee swinging smoothly through
        "thigh_r": (-2.0, -3.0, 0.0),
        "calf_r": (8.0, 0.0, 0.0),
        "foot_r": (-4.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (-12.0, 3.0, 0.0),
        "calf_l": (44.0, 0.0, 0.0),
        "foot_l": (6.0, 0.0, 0.0),
        "ball_l": (0.0, 0.0, 0.0),
    }
    keys = [
        (0.00, contact_r, Vector((0.0, 0.0, -0.03)), 0.34, 0.34),
        (0.25, passing_r, Vector((0.0, 0.0, 0.01)),  0.34, 0.34),
        (0.50, _mirror_pose(contact_r), Vector((0.0, 0.0, -0.03)), 0.34, 0.34),
        (0.75, _mirror_pose(passing_r), Vector((0.0, 0.0, 0.01)),  0.34, 0.34),
    ]
    return _sample_cyclic_keys(t, keys)


def _eval_run_keys(t: float, is_sprint: bool = False):
    """Normal athletic Run (3.45 m/s) & Sprint (6.10 m/s) matching the 5-frame reference diagram:
    - t=0.00 (Flight / Full Stride): Front leg reaching forward (-48°/-58° thigh, +32° knee),
      Back leg extended behind (+34°/+44° thigh, +34° knee), Front arm bent cleanly ~85°
      horizontally forward (lowerarm rx=-36°), Back arm swinging straight behind hip
      (upperarm +48°/+60°, lowerarm rx=+26°).
    - t=0.25 (Contact / Passing): Stance foot planted cleanly on ground, Swing knee tucked
      forward (-38°/-46° thigh, +92°/+104° knee), elbows cleanly bent past ribs.
    - t=0.50 / 0.75: Exact left-right mirror.
    """
    lean = 17.0 if is_sprint else 10.0
    f_thigh = -58.0 if is_sprint else -48.0
    f_knee = 34.0 if is_sprint else 30.0
    b_thigh = 44.0 if is_sprint else 34.0
    b_knee = 38.0 if is_sprint else 32.0
    # Arms corrected for 43° rest elbow bend!
    f_arm = -36.0 if is_sprint else -26.0
    f_elb = -42.0 if is_sprint else -34.0   # 43° rest + 34° = 77° clean horizontal forearm!
    b_arm = 58.0 if is_sprint else 46.0
    b_elb = 24.0 if is_sprint else 28.0     # 43° rest - 28° = 15° natural straight-ish backswing!
    curl = 0.88 if is_sprint else 0.72

    flight_r = {
        "pelvis": (lean * 0.30, -2.5, -8.0),
        "spine_01": (lean * 0.35, 1.0, 4.0),
        "spine_02": (lean * 0.35, 1.0, 5.5),
        "spine_03": (lean * 0.25, 0.0, 4.0),
        "neck_01": (-lean * 0.45, 0.0, -3.5),
        "head": (-lean * 0.45, 0.0, -3.5),
        # Left arm forward (clean ~80° bend at waist/chest); Right arm extended back cleanly
        "clavicle_l": (0.0, 2.0, 4.0),
        "upperarm_l": (f_arm, 34.0, 0.0),
        "lowerarm_l": (f_elb, 0.0, 0.0),
        "clavicle_r": (0.0, -2.0, 4.0),
        "upperarm_r": (b_arm, -34.0, 0.0),
        "lowerarm_r": (b_elb, 0.0, 0.0),
        # Right leg reaching forward; Left leg extended back
        "thigh_r": (f_thigh, -3.0, 0.0),
        "calf_r": (f_knee, 0.0, 0.0),
        "foot_r": (-10.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (b_thigh, 3.0, 0.0),
        "calf_l": (b_knee, 0.0, 0.0),
        "foot_l": (26.0, 0.0, 0.0),
        "ball_l": (-16.0, 0.0, 0.0),
    }

    pass_r = {
        "pelvis": (lean * 0.35, 2.5, 1.5),
        "spine_01": (lean * 0.35, -1.0, -1.0),
        "spine_02": (lean * 0.35, -1.0, -1.0),
        "spine_03": (lean * 0.20, 0.0, 0.0),
        "neck_01": (-lean * 0.45, 0.0, 0.0),
        "head": (-lean * 0.45, 0.0, 0.0),
        # Arms passing ribs at natural ~65° bend (43° rest + 22° => rx = -22°)
        "clavicle_l": (0.0, 3.0, 0.0),
        "upperarm_l": (8.0, 36.0, 0.0),
        "lowerarm_l": (-18.0, 0.0, 0.0),
        "clavicle_r": (0.0, -3.0, 0.0),
        "upperarm_r": (-4.0, -36.0, 0.0),
        "lowerarm_r": (-22.0, 0.0, 0.0),
        # Right leg planted flat supporting weight; Left leg tucked driving knee forward
        "thigh_r": (-6.0, -3.0, 0.0),
        "calf_r": (20.0, 0.0, 0.0),
        "foot_r": (-12.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (-46.0 if is_sprint else -38.0, 3.0, 0.0),
        "calf_l": (104.0 if is_sprint else 92.0, 0.0, 0.0),
        "foot_l": (18.0, 0.0, 0.0),
        "ball_l": (0.0, 0.0, 0.0),
    }

    keys = [
        (0.00, flight_r, Vector((0.0, 0.0, 0.0)), curl, curl),
        (0.25, pass_r,   Vector((0.0, 0.0, 0.0)), curl, curl),
        (0.50, _mirror_pose(flight_r), Vector((0.0, 0.0, 0.0)), curl, curl),
        (0.75, _mirror_pose(pass_r),   Vector((0.0, 0.0, 0.0)), curl, curl),
    ]
    return _sample_cyclic_keys(t, keys)


def _eval_crouch_walk(phase: float):
    tau = 2.0 * math.pi
    pL = phase
    pR = (phase + 0.5) % 1.0

    def leg_angles(p):
        c_val = math.cos(tau * p)
        thigh = -22.0 * c_val - 36.0
        swing_bump = max(0.0, math.sin(tau * (p - 0.52))) ** 1.25
        knee = 64.0 + 32.0 * swing_bump
        foot = -22.0 - 8.0 * max(0.0, c_val) + 14.0 * max(0.0, -c_val)
        return thigh, knee, foot

    thL, knL, ftL = leg_angles(pL)
    thR, knR, ftR = leg_angles(pR)
    armL = 18.0 * math.cos(tau * phase)
    armR = -18.0 * math.cos(tau * phase)
    pose = {
        "pelvis": (14.0, 2.0 * math.sin(tau * phase), 4.0 * math.cos(tau * phase)),
        "spine_01": (10.0, 0.0, -2.0 * math.cos(tau * phase)),
        "spine_02": (10.0, 0.0, -2.5 * math.cos(tau * phase)),
        "neck_01": (-10.0, 0.0, 0.0),
        "head": (-12.0, 0.0, 0.0),
        "upperarm_l": (armL, 34.0, 0.0), "lowerarm_l": (-10.0, 0.0, 0.0),
        "upperarm_r": (armR, -34.0, 0.0), "lowerarm_r": (-10.0, 0.0, 0.0),
        "thigh_l": (thL, 3.0, 0.0), "calf_l": (knL, 0.0, 0.0), "foot_l": (ftL, 0.0, 0.0),
        "thigh_r": (thR, -3.0, 0.0), "calf_r": (knR, 0.0, 0.0), "foot_r": (ftR, 0.0, 0.0),
    }
    return pose, Vector((0.0, 0.0, -0.32)), 0.45, 0.45


def _eval_clip(name: str, t: float):
    """Return (pose_dict, pelvis_world_delta, curl_l, curl_r) for normalized time t in [0, 1]."""
    tau = 2.0 * math.pi
    s = math.sin(tau * t)
    c = math.cos(tau * t)
    s2 = math.sin(2.0 * tau * t)
    base = _base_relaxed_arms(38.0, 26.0)

    # --- IDLE VARIATIONS ---
    if name == "idle":
        p = _merge(base, {
            "pelvis": (0.0, 1.5 * s, 1.8 * s),
            "spine_01": (1.0 * s2, -0.6 * s, -0.6 * s),
            "spine_02": (1.5 * s2, -0.4 * s, -1.2 * s),
            "spine_03": (1.2 * s2, 0.0, -0.8 * s),
            "neck_01": (-0.6 * s2, 0.5 * s, 2.5 * s),
            "head": (-0.8 * s2, 0.8 * c, 4.5 * math.sin(tau * t * 0.5)),
            "upperarm_l": (2.0 + 1.2 * s, 38.0 - 1.0 * s2, 0.0),
            "upperarm_r": (2.0 - 1.2 * s, -38.0 + 1.0 * s2, 0.0),
            "thigh_l": (-2.5, 2.5, 0.0), "calf_l": (5.0, 0.0, 0.0),
            "thigh_r": (2.0, -2.5, 0.0), "calf_r": (4.0, 0.0, 0.0),
        })
        return p, Vector((0.012 * s, 0.0, 0.0)), 0.34, 0.34

    if name == "idle_alt":
        look = 26.0 * math.sin(tau * t)
        p = _merge(base, {
            "pelvis": (0.0, 1.8 * s, 2.5 * s),
            "spine_02": (1.8 * s2, -0.8 * s, look * 0.22),
            "neck_01": (0.0, 0.0, look * 0.38),
            "head": (2.0 * c, 1.5 * s, look * 0.55),
            "upperarm_l": (4.0 * s, 37.0, 0.0), "lowerarm_l": (20.0 - 6.0 * s, 0.0, 0.0),
            "upperarm_r": (-4.0 * s, -37.0, 0.0), "lowerarm_r": (20.0 + 6.0 * s, 0.0, 0.0),
        })
        return p, Vector((0.014 * s, 0.0, 0.0)), 0.36, 0.36

    if name == "idle_look_watch":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (4.0 * bump, 0.0, 8.0 * bump),
            "head": (16.0 * bump, 0.0, 14.0 * bump),
            "upperarm_l": (-40.0 * bump, 32.0, 0.0),
            "lowerarm_l": (26.0 - 78.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.38, 0.34

    # --- LOCOMOTION: WALK / RUN / SPRINT ---
    if name == "walk":
        return _eval_walk_keys(t)
    if name in ("jog", "run"):
        return _eval_run_keys(t, is_sprint=False)
    if name == "sprint":
        return _eval_run_keys(t, is_sprint=True)

    if name == "walk_start":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("idle", 0.0)
        p1, d1, _, _ = _eval_clip("walk", 0.20)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.34, 0.34

    if name == "walk_stop":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("walk", 0.0)
        p1, d1, _, _ = _eval_clip("idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.34, 0.34

    if name in ("turn_left_90", "turn_right_90"):
        sgn = 1.0 if name == "turn_left_90" else -1.0
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (0.0, 0.0, 14.0 * sgn * bump),
            "spine_02": (2.5 * bump, 0.0, 18.0 * sgn * bump),
            "head": (0.0, 0.0, 22.0 * sgn * bump),
            "thigh_l": (-20.0 * bump if sgn > 0 else -5.0 * bump, 2.0, 0.0),
            "calf_l": (40.0 * bump if sgn > 0 else 12.0 * bump, 0.0, 0.0),
            "thigh_r": (-20.0 * bump if sgn < 0 else -5.0 * bump, -2.0, 0.0),
            "calf_r": (40.0 * bump if sgn < 0 else 12.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.36, 0.36

    # --- JUMP & LAND (Matches Jump reference arc) ---
    if name == "jump_start":
        if t < 0.32:
            a = t / 0.32
            p = _merge(base, {
                "spine_01": (16.0 * a, 0.0, 0.0), "spine_02": (12.0 * a, 0.0, 0.0),
                "upperarm_l": (36.0 * a, 34.0, 0.0), "lowerarm_l": (26.0 - 20.0 * a, 0.0, 0.0),
                "upperarm_r": (36.0 * a, -34.0, 0.0), "lowerarm_r": (26.0 - 20.0 * a, 0.0, 0.0),
                "thigh_l": (-40.0 * a, 2.0, 0.0), "calf_l": (72.0 * a, 0.0, 0.0), "foot_l": (-22.0 * a, 0.0, 0.0),
                "thigh_r": (-40.0 * a, -2.0, 0.0), "calf_r": (72.0 * a, 0.0, 0.0), "foot_r": (-22.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.20 * a)), 0.68, 0.68
        else:
            a = (t - 0.32) / 0.68
            p = _merge(base, {
                "spine_01": (8.0 * (1.0 - a) - 4.0 * a, 0.0, 0.0),
                "spine_02": (6.0 * (1.0 - a) - 6.0 * a, 0.0, 0.0),
                "upperarm_l": (-66.0 * a, 24.0, 0.0), "lowerarm_l": (6.0 - 44.0 * a, 0.0, 0.0),
                "upperarm_r": (-56.0 * a, -24.0, 0.0), "lowerarm_r": (6.0 - 38.0 * a, 0.0, 0.0),
                "thigh_l": (-58.0 * a, 2.0, 0.0), "calf_l": (86.0 * a, 0.0, 0.0), "foot_l": (16.0 * a, 0.0, 0.0),
                "thigh_r": (22.0 * a, -2.0, 0.0), "calf_r": (22.0 * a, 0.0, 0.0), "foot_r": (32.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.20 * (1.0 - a) + 0.08 * a)), 0.76, 0.76

    if name == "fall":
        p = {
            "pelvis": (8.0, 0.0, 0.0), "spine_01": (6.0, 0.0, 0.0), "spine_02": (5.0, 0.0, 0.0), "head": (10.0, 0.0, 0.0),
            "upperarm_l": (-46.0 + 6.0 * s, 20.0, 0.0), "lowerarm_l": (-32.0, 0.0, 0.0),
            "upperarm_r": (-38.0 - 6.0 * s, -20.0, 0.0), "lowerarm_r": (-28.0, 0.0, 0.0),
            "thigh_l": (-44.0 + 5.0 * s, 3.0, 0.0), "calf_l": (70.0, 0.0, 0.0), "foot_l": (16.0, 0.0, 0.0),
            "thigh_r": (-18.0 - 5.0 * s, -3.0, 0.0), "calf_r": (48.0, 0.0, 0.0), "foot_r": (22.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, 0.02 * s)), 0.64, 0.64

    if name == "land":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (16.0 * bump, 0.0, 0.0), "spine_02": (12.0 * bump, 0.0, 0.0),
            "upperarm_l": (-18.0 * bump, 30.0, 0.0), "lowerarm_l": (26.0 - 44.0 * bump, 0.0, 0.0),
            "upperarm_r": (-18.0 * bump, -30.0, 0.0), "lowerarm_r": (26.0 - 44.0 * bump, 0.0, 0.0),
            "thigh_l": (-46.0 * bump, 2.0, 0.0), "calf_l": (84.0 * bump, 0.0, 0.0), "foot_l": (-26.0 * bump, 0.0, 0.0),
            "thigh_r": (-40.0 * bump, -2.0, 0.0), "calf_r": (76.0 * bump, 0.0, 0.0), "foot_r": (-24.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.50, 0.50

    # --- CROUCH ---
    if name == "crouch_idle":
        p = _merge(_base_relaxed_arms(32.0, -8.0), {
            "pelvis": (14.0, 0.0, 0.0),
            "spine_01": (12.0 + 1.5 * s, 0.0, 0.0), "spine_02": (10.0 + 1.5 * s, 0.0, 0.0),
            "neck_01": (-12.0, 0.0, 0.0), "head": (-14.0, 0.0, 2.5 * s),
            "thigh_l": (-56.0, 4.0, 0.0), "calf_l": (96.0, 0.0, 0.0), "foot_l": (-34.0, 0.0, 0.0),
            "thigh_r": (-48.0, -4.0, 0.0), "calf_r": (88.0, 0.0, 0.0), "foot_r": (-34.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.34 - 0.008 * s)), 0.45, 0.45

    if name == "crouch_walk":
        return _eval_crouch_walk(t)

    if name == "crouch_down":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("idle", 0.0)
        p1, d1, _, _ = _eval_clip("crouch_idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.40, 0.40

    if name == "stand_up":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("crouch_idle", 0.0)
        p1, d1, _, _ = _eval_clip("idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.40, 0.40

    # --- INTERACTIONS ---
    if name == "interact":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (10.0 * bump, 0.0, -10.0 * bump),
            "upperarm_r": (-64.0 * bump, -30.0, 0.0),
            "lowerarm_r": (26.0 - 40.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.34, 0.65

    if name == "pickup":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (16.0 * bump, 0.0, 0.0),
            "spine_01": (22.0 * bump, 0.0, -6.0 * bump), "spine_02": (22.0 * bump, 0.0, -6.0 * bump),
            "upperarm_r": (-74.0 * bump, -28.0, 0.0), "lowerarm_r": (26.0 - 20.0 * bump, 0.0, 0.0),
            "thigh_l": (-62.0 * bump, 2.0, 0.0), "calf_l": (104.0 * bump, 0.0, 0.0), "foot_l": (-34.0 * bump, 0.0, 0.0),
            "thigh_r": (-52.0 * bump, -2.0, 0.0), "calf_r": (94.0 * bump, 0.0, 0.0), "foot_r": (-34.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.40, 0.80

    if name == "door_open":
        bump = math.sin(math.pi * t)
        pull = math.sin(tau * t) if t > 0.35 else 0.0
        p = _merge(base, {
            "spine_02": (8.0 * bump, 0.0, -14.0 * bump),
            "upperarm_r": (-60.0 * bump, -28.0, -12.0 * pull),
            "lowerarm_r": (26.0 - 46.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.34, 0.78

    if name == "door_close":
        return _eval_clip("door_open", 1.0 - t)

    if name == "sit_bench":
        p = _merge(_base_relaxed_arms(34.0, -4.0), {
            "pelvis": (-4.0, 0.0, 0.0), "spine_01": (4.0, 0.0, 0.0),
            "spine_02": (4.0 + 1.2 * s, 0.0, 2.0 * s), "head": (-2.0, 0.0, 6.0 * s),
            "upperarm_l": (-18.0, 34.0, 0.0), "lowerarm_l": (-6.0, 0.0, 0.0),
            "upperarm_r": (-18.0, -34.0, 0.0), "lowerarm_r": (-6.0, 0.0, 0.0),
            "thigh_l": (-86.0, 4.0, 0.0), "calf_l": (86.0, 0.0, 0.0), "foot_l": (4.0, 0.0, 0.0),
            "thigh_r": (-86.0, -4.0, 0.0), "calf_r": (86.0, 0.0, 0.0), "foot_r": (4.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.44)), 0.34, 0.34

    # --- COMBAT ---
    if name == "combat_guard":
        bob_g = math.sin(2.0 * tau * t)
        p = _merge(base, {
            "pelvis": (6.0, 0.0, -18.0), "spine_01": (6.0, 0.0, -8.0),
            "spine_02": (8.0 + 2.0 * bob_g, 0.0, -6.0), "head": (-6.0, 0.0, 22.0),
            "upperarm_l": (-52.0 + 4.0 * bob_g, 28.0, 0.0), "lowerarm_l": (-56.0, 0.0, 0.0),
            "upperarm_r": (-44.0 - 4.0 * bob_g, -26.0, 0.0), "lowerarm_r": (-64.0, 0.0, 0.0),
            "thigh_l": (-22.0, 4.0, 0.0), "calf_l": (28.0, 0.0, 0.0),
            "thigh_r": (16.0, -4.0, 0.0), "calf_r": (24.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.96, 0.96

    if name == "punch":
        if t < 0.30:
            a = t / 0.30
            twist = -24.0 * a
            arm_r = -38.0 + 52.0 * a
            elb_r = -62.0
        elif t < 0.56:
            a = (t - 0.30) / 0.26
            twist = -24.0 + 64.0 * a
            arm_r = 14.0 - 102.0 * a
            elb_r = -62.0 + 96.0 * a
        else:
            a = (t - 0.56) / 0.44
            twist = 40.0 * (1.0 - a) - 18.0 * a
            arm_r = -88.0 * (1.0 - a) - 44.0 * a
            elb_r = 34.0 - 98.0 * a
        p = _merge(base, {
            "pelvis": (6.0, 0.0, twist * 0.45), "spine_02": (10.0, 0.0, twist * 0.65),
            "head": (-6.0, 0.0, -twist * 0.55),
            "upperarm_l": (-50.0, 26.0, 0.0), "lowerarm_l": (-56.0, 0.0, 0.0),
            "upperarm_r": (arm_r, -24.0, 0.0), "lowerarm_r": (elb_r, 0.0, 0.0),
            "thigh_l": (-22.0, 3.0, 0.0), "calf_l": (26.0, 0.0, 0.0),
            "thigh_r": (16.0, -3.0, 0.0), "calf_r": (22.0, 0.0, 0.0),
        })
        return p, Vector((0.0, -0.04 * math.sin(math.pi * t), 0.0)), 0.98, 0.98

    if name == "hit_react":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (-16.0 * bump, 0.0, 12.0 * bump), "spine_02": (-18.0 * bump, 0.0, 10.0 * bump),
            "head": (-22.0 * bump, 0.0, 14.0 * bump),
            "upperarm_l": (-24.0 * bump, 28.0, 0.0), "lowerarm_l": (26.0 - 44.0 * bump, 0.0, 0.0),
            "upperarm_r": (-24.0 * bump, -28.0, 0.0), "lowerarm_r": (26.0 - 44.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.05 * bump, 0.0)), 0.60, 0.60

    if name == "stagger":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (-10.0 * bump, 6.0 * s, 14.0 * bump),
            "spine_01": (-18.0 * bump, -4.0 * s, 10.0 * bump), "spine_02": (-16.0 * bump, 0.0, 8.0 * bump),
            "head": (-14.0 * bump, 0.0, 12.0 * bump),
            "upperarm_l": (-32.0 * bump, 22.0, 0.0), "lowerarm_l": (26.0 - 38.0 * bump, 0.0, 0.0),
            "upperarm_r": (-26.0 * bump, -22.0, 0.0), "lowerarm_r": (26.0 - 34.0 * bump, 0.0, 0.0),
            "thigh_l": (-18.0 * bump, 2.0, 0.0), "calf_l": (32.0 * bump, 0.0, 0.0),
            "thigh_r": (24.0 * bump, -2.0, 0.0), "calf_r": (28.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.14 * bump, 0.0)), 0.55, 0.55

    # --- VEHICLES ---
    if name == "sit_drive":
        p = {
            "pelvis": (-8.0, 0.0, 0.0), "spine_01": (6.0, 0.0, 0.0),
            "spine_02": (6.0 + 1.0 * s, 0.0, 0.0), "head": (-2.0, 0.0, 3.0 * s),
            "upperarm_l": (-54.0, 28.0, 0.0), "lowerarm_l": (-10.0, 0.0, 0.0),
            "upperarm_r": (-54.0, -28.0, 0.0), "lowerarm_r": (-10.0, 0.0, 0.0),
            "thigh_l": (-84.0, 4.0, 0.0), "calf_l": (82.0, 0.0, 0.0), "foot_l": (12.0, 0.0, 0.0),
            "thigh_r": (-84.0, -4.0, 0.0), "calf_r": (82.0, 0.0, 0.0), "foot_r": (12.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, -0.44)), 0.82, 0.82

    if name in ("steer_left", "steer_right"):
        sgn = 1.0 if name == "steer_left" else -1.0
        p, d, cl, cr = _eval_clip("sit_drive", t)
        p["spine_02"] = (6.0, 3.0 * sgn, 6.0 * sgn)
        p["head"] = (-2.0, 0.0, 12.0 * sgn)
        p["upperarm_l"] = (-54.0 + 10.0 * sgn, 28.0, 0.0)
        p["upperarm_r"] = (-54.0 - 10.0 * sgn, -28.0, 0.0)
        return p, d, cl, cr

    if name == "car_enter":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        duck = math.sin(math.pi * t)
        p0, d0, _, _ = _eval_clip("idle", 0.0)
        p1, d1, _, _ = _eval_clip("sit_drive", 0.0)
        p = _lerp_pose(p0, p1, a)
        p["spine_02"] = (p["spine_02"][0] + 18.0 * duck, 0.0, -16.0 * duck)
        return p, d0.lerp(d1, a) + Vector((0.0, 0.0, -0.08 * duck)), 0.55, 0.70

    if name == "car_exit":
        return _eval_clip("car_enter", 1.0 - t)

    # --- NPC CONTEXTUAL ---
    if name == "talk":
        g1 = math.sin(tau * t)
        g2 = math.sin(tau * t * 2.0 + 0.6)
        p = _merge(base, {
            "spine_02": (3.0 + 2.0 * g1, 0.0, 5.0 * g1),
            "head": (4.0 * g2, 3.0 * g1, 6.0 * g1),
            "upperarm_l": (-24.0 - 10.0 * g1, 32.0, 0.0), "lowerarm_l": (-26.0 - 12.0 * g2, 0.0, 0.0),
            "upperarm_r": (-28.0 + 12.0 * g1, -32.0, 0.0), "lowerarm_r": (-30.0 + 12.0 * g2, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.30, 0.30

    if name == "work":
        w = math.sin(tau * t * 2.0)
        p = _merge(base, {
            "spine_01": (12.0, 0.0, 0.0), "spine_02": (10.0 + 3.0 * w, 0.0, -6.0 * w), "head": (12.0, 0.0, 0.0),
            "upperarm_l": (-44.0, 30.0, 0.0), "lowerarm_l": (-24.0, 0.0, 0.0),
            "upperarm_r": (-48.0 - 16.0 * w, -28.0, 0.0), "lowerarm_r": (-26.0 + 20.0 * w, 0.0, 0.0),
            "thigh_l": (-10.0, 2.0, 0.0), "calf_l": (16.0, 0.0, 0.0),
            "thigh_r": (-10.0, -2.0, 0.0), "calf_r": (16.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.85, 0.90

    if name == "wait_lean":
        p = _merge(base, {
            "pelvis": (-2.0, 2.5, 4.0), "spine_02": (2.0 + 1.0 * s, -2.0, -4.0), "head": (10.0, 0.0, 4.0 * s),
            "upperarm_l": (-20.0, 34.0, 0.0), "lowerarm_l": (-38.0, 0.0, 0.0),
            "upperarm_r": (-24.0, -34.0, 0.0), "lowerarm_r": (-42.0, 0.0, 0.0),
            "thigh_l": (-6.0, 2.0, 0.0), "calf_l": (12.0, 0.0, 0.0),
        })
        return p, Vector((0.015, 0.0, 0.0)), 0.40, 0.40

    if name == "react_flee_look":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (-8.0 * bump, 0.0, 26.0 * bump), "head": (-6.0 * bump, 0.0, 34.0 * bump),
            "upperarm_l": (-48.0 * bump, 26.0, 0.0), "lowerarm_l": (26.0 - 62.0 * bump, 0.0, 0.0),
            "upperarm_r": (-48.0 * bump, -26.0, 0.0), "lowerarm_r": (26.0 - 62.0 * bump, 0.0, 0.0),
            "thigh_l": (-16.0 * bump, 2.0, 0.0), "calf_l": (32.0 * bump, 0.0, 0.0),
            "thigh_r": (-16.0 * bump, -2.0, 0.0), "calf_r": (32.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, 0.0)), 0.65, 0.65

    return base, Vector((0.0, 0.0, 0.0)), 0.34, 0.34


def generate_all_actions(arm_obj):
    """Build all 36 Actions cleanly with ZERO NLA interference, dense 30 FPS baking,
    quaternion hemisphere continuity, and exact ground contact, then push to NLA tracks.
    """
    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    # CRITICAL: Disable NLA and clear all tracks BEFORE authoring any actions!
    arm_obj.animation_data.use_nla = False
    arm_obj.animation_data.action = None
    while len(arm_obj.animation_data.nla_tracks) > 0:
        arm_obj.animation_data.nla_tracks.remove(arm_obj.animation_data.nla_tracks[0])

    bpy.context.scene.render.fps = FPS
    _reset_pose(arm_obj)
    bpy.context.view_layer.update()

    rest_foot_z = _measure_min_foot_z(arm_obj)
    if rest_foot_z > 900.0:
        rest_foot_z = 0.06

    created_actions = []
    diagnostics = {}

    for name, duration, loop, speed in ANIM_CATALOG:
        n_frames = max(4, int(round(duration * FPS)))
        action = bpy.data.actions.new(name=name)

        # Precompute every single frame (step=1, 30 FPS) with NO action attached so
        # view_layer.update() NEVER overwrites pose_bones from previous keyframes or NLA!
        arm_obj.animation_data.action = None
        frame_samples = []
        prev_quats = {}

        is_run_like = name in ("run", "jog", "sprint")
        pin = (name in GROUND_PIN_CLIPS) or is_run_like

        for f in range(0, n_frames + 1):
            t = float(f) / float(n_frames)
            if loop and f == n_frames:
                t = 0.0
            pose, delta, curl_l, curl_r = _eval_clip(name, t)
            # For run/sprint: pin exact foot ground contact at stance (t=0.25, 0.75)
            # and smooth realistic flight lift (+0.055m / +0.075m) at full stride (t=0.0, 0.50)!
            flight_z = 0.0
            if is_run_like:
                amp = 0.075 if name == "sprint" else 0.052
                flight_z = amp * max(0.0, math.cos(4.0 * math.pi * t))
            _apply_pose_dict(
                arm_obj, pose, delta, curl_l, curl_r,
                pin_ground=pin, rest_foot_z=rest_foot_z, target_flight_z=flight_z,
            )

            sample = {}
            for bname in ALL_KEY_BONES:
                if bname not in arm_obj.pose.bones:
                    continue
                pb = arm_obj.pose.bones[bname]
                q = pb.rotation_quaternion.copy()
                if bname in prev_quats and q.dot(prev_quats[bname]) < 0.0:
                    q = -q
                prev_quats[bname] = q
                loc = pb.location.copy() if bname == "pelvis" else None
                sample[bname] = (q, loc)
            frame_samples.append((f, sample))

        # Write keyframes directly into the action while it is attached (no view_layer.update!)
        arm_obj.animation_data.action = action
        for f, sample in frame_samples:
            for bname, (q, loc) in sample.items():
                pb = arm_obj.pose.bones[bname]
                pb.rotation_mode = "QUATERNION"
                pb.rotation_quaternion = q
                pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
                if loc is not None:
                    pb.location = loc
                    pb.keyframe_insert(data_path="location", frame=f)

        # Force LINEAR interpolation on dense 30 FPS keys (zero Bezier overshoot)
        for fc in action.fcurves:
            for kp in fc.keyframe_points:
                kp.interpolation = "LINEAR"

        # Measure foot stance speed cleanly
        if speed > 0.0 and loop:
            foot_ys = []
            for f in range(0, n_frames + 1):
                bpy.context.scene.frame_set(f)
                pb = arm_obj.pose.bones["foot_r"]
                foot_ys.append((arm_obj.matrix_world @ pb.head).y)
            stance_end = max(1, int(0.45 * n_frames))
            dy = foot_ys[stance_end] - foot_ys[0]
            dt = stance_end / float(FPS)
            foot_back_speed = dy / dt if dt > 0 else 0.0
            diagnostics[name] = {
                "authored_speed_mps": speed,
                "measured_stance_foot_speed_mps": round(foot_back_speed, 3),
                "slip_ratio": round(abs(foot_back_speed - speed) / max(0.01, speed), 3),
            }

        created_actions.append((name, action, n_frames))

    # ONLY AFTER all 36 actions are completely baked, push them to NLA tracks for glTF export
    arm_obj.animation_data.action = None
    arm_obj.animation_data.use_nla = True
    for name, action, n_frames in created_actions:
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.action_frame_start = 0
        strip.action_frame_end = n_frames

    _reset_pose(arm_obj)
    return diagnostics
