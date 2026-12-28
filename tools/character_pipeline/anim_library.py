"""Complete biomechanical humanoid animation library for MILESTONE 87 (MPFB2 'game_engine' rig).

Inspired by classic GTA San Andreas third-person locomotion with smooth modern transitions:
  - Natural relaxed hands & fingers (soft curl in idle/walk, athletic fist in run/sprint/combat,
    steering grip in vehicle).
  - Exact stance-foot ground pinning (evaluates lowest foot/ball vertex/bone Z and adjusts
    pelvis Z per keyframe so planted feet sit cleanly on Z = 0.0 with zero floating/sinking).
  - Distinct silhouettes for Idle, Walk (1.45 m/s), Run (3.45 m/s), Sprint (6.10 m/s),
    Crouch/Crouch-Walk (1.15 m/s), Jump/Fall/Land (matching athletic knee-drive arc),
    Combat (guard, jab, hit_react, stagger), Interactions, and Vehicle (enter/sit/steer/exit).

Coordinate conventions in Blender (MPFB2 default):
  - Forward: -Y  (exports to +Z in glTF / Godot)
  - Left:    +X
  - Up:      +Z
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
    # Locomotion (distinct Walk / Run / Sprint)
    ("walk",            1.00, True,  1.45),
    ("jog",             0.70, True,  3.45),
    ("run",             0.70, True,  3.45),
    ("sprint",          0.50, True,  6.10),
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

# Ground-pinned clips: pelvis Z is auto-adjusted so lowest foot bone never floats or sinks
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
    """Apply natural finger curl (0.0 = flat, 0.35 = relaxed, 0.95 = tight fist) in bone-local X."""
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


def _apply_pose_dict(arm_obj, pose_rot: dict, pelvis_world_delta: Vector,
                     curl_l: float = 0.35, curl_r: float = 0.35,
                     pin_ground: bool = False, rest_foot_z: float = 0.07):
    _reset_pose(arm_obj)
    for bname, degs in pose_rot.items():
        if bname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[bname]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = _world_euler_to_bone_quat(arm_obj, bname, degs[0], degs[1], degs[2])
    _apply_finger_curl(arm_obj, curl_l, curl_r)

    if "pelvis" in arm_obj.pose.bones:
        arm_obj.pose.bones["pelvis"].location = _world_offset_to_bone_loc(arm_obj, "pelvis", pelvis_world_delta)

    # Auto-pin lowest foot/ball to rest_foot_z so grounded clips NEVER float or penetrate terrain
    if pin_ground and "pelvis" in arm_obj.pose.bones:
        bpy.context.view_layer.update()
        min_foot_z = 999.0
        for fname in ("foot_l", "ball_l", "foot_r", "ball_r"):
            if fname in arm_obj.pose.bones:
                pb = arm_obj.pose.bones[fname]
                z_h = (arm_obj.matrix_world @ pb.head).z
                z_t = (arm_obj.matrix_world @ pb.tail).z
                min_foot_z = min(min_foot_z, z_h, z_t)
        if min_foot_z < 900.0:
            dz = rest_foot_z - min_foot_z
            adj_delta = pelvis_world_delta + Vector((0.0, 0.0, dz))
            arm_obj.pose.bones["pelvis"].location = _world_offset_to_bone_loc(arm_obj, "pelvis", adj_delta)


def _keyframe_all(arm_obj, frame: int):
    for bname in ALL_KEY_BONES:
        if bname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[bname]
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if bname == "pelvis":
                pb.keyframe_insert(data_path="location", frame=frame)


def _base_relaxed_arms(arm_drop=38.0, elbow_bend=16.0):
    """Confident GTA-inspired relaxed streetwear stance with natural shoulder drop."""
    return {
        "clavicle_l": (0.0, 4.0, 0.0),
        "upperarm_l": (3.0, arm_drop, -4.0),
        "lowerarm_l": (-elbow_bend, 0.0, 6.0),
        "hand_l": (0.0, 0.0, 6.0),
        "clavicle_r": (0.0, -4.0, 0.0),
        "upperarm_r": (3.0, -arm_drop, 4.0),
        "lowerarm_r": (-elbow_bend, 0.0, -6.0),
        "hand_r": (0.0, 0.0, -6.0),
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
    """Smoothly interpolate cyclic keyframes: list of (phase, pose_dict, pelvis_delta, curl_l, curl_r).
    Last key wraps seamlessly to first key at phase=1.0.
    """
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
    # Smooth cubic ease for natural acceleration/deceleration between key poses
    a = u * u * (3.0 - 2.0 * u)
    pose = _lerp_pose(keys[idx0][1], keys[idx1][1], a)
    delta = keys[idx0][2].lerp(keys[idx1][2], a)
    cl = keys[idx0][3] + (keys[idx1][3] - keys[idx0][3]) * a
    cr = keys[idx0][4] + (keys[idx1][4] - keys[idx0][4]) * a
    return pose, delta, cl, cr


def _mirror_pose(pose: dict) -> dict:
    """Mirror a pose dictionary left <-> right (inverting roll & yaw signs on center/paired bones)."""
    out = {}
    for k, v in pose.items():
        if k.endswith("_l"):
            mk = k[:-2] + "_r"
            out[mk] = (v[0], -v[1], -v[2])
        elif k.endswith("_r"):
            mk = k[:-2] + "_l"
            out[mk] = (v[0], -v[1], -v[2])
        else:
            out[k] = (v[0], -v[1], -v[2])
    return out


def _eval_walk_keys(t: float):
    """Crisp, natural 4-phase human walk cycle (1.45 m/s):
    t=0.00: Right heel strike, Left toe-off, Left arm forward, Right arm back.
    t=0.25: Right stance passing, Left knee swinging through, arms passing sides.
    t=0.50: Left heel strike (mirror of 0.00).
    t=0.75: Left stance passing (mirror of 0.25).
    """
    contact_r = {
        "pelvis": (3.0, -2.0, -6.0),
        "spine_01": (2.5, 1.0, 3.0),
        "spine_02": (2.0, 1.0, 5.0),
        "spine_03": (1.5, 0.0, 4.0),
        "neck_01": (-2.0, 0.0, -3.0),
        "head": (-2.5, 0.0, -3.0),
        # Opposite arm (Left) swings forward; Right arm swings cleanly back behind hip
        "clavicle_l": (0.0, 3.0, 3.0),
        "upperarm_l": (-32.0, 36.0, -4.0),
        "lowerarm_l": (-22.0, 0.0, 6.0),
        "clavicle_r": (0.0, -3.0, 3.0),
        "upperarm_r": (46.0, -36.0, 4.0),
        "lowerarm_r": (14.0, 0.0, -4.0),
        # Right leg reaching forward for heel strike; Left leg extending back at toe-off
        "thigh_r": (-28.0, 0.0, 0.0),
        "calf_r": (8.0, 0.0, 0.0),
        "foot_r": (-14.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (24.0, 0.0, 0.0),
        "calf_l": (16.0, 0.0, 0.0),
        "foot_l": (22.0, 0.0, 0.0),
        "ball_l": (-22.0, 0.0, 0.0),
    }
    passing_r = {
        "pelvis": (2.5, 2.5, 0.0),
        "spine_01": (2.0, -1.0, 0.0),
        "spine_02": (2.0, -1.0, 0.0),
        "spine_03": (1.0, 0.0, 0.0),
        "neck_01": (-1.5, 0.0, 0.0),
        "head": (-2.0, 0.0, 0.0),
        "clavicle_l": (0.0, 4.0, 0.0),
        "upperarm_l": (6.0, 38.0, -3.0),
        "lowerarm_l": (-10.0, 0.0, 5.0),
        "clavicle_r": (0.0, -4.0, 0.0),
        "upperarm_r": (6.0, -38.0, 3.0),
        "lowerarm_r": (-10.0, 0.0, -5.0),
        # Right leg vertical supporting weight; Left leg flexing forward through mid-swing
        "thigh_r": (-4.0, 0.0, 0.0),
        "calf_r": (10.0, 0.0, 0.0),
        "foot_r": (-4.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (-14.0, 0.0, 0.0),
        "calf_l": (48.0, 0.0, 0.0),
        "foot_l": (8.0, 0.0, 0.0),
        "ball_l": (0.0, 0.0, 0.0),
    }
    keys = [
        (0.00, contact_r, Vector((0.0, 0.0, -0.04)), 0.36, 0.36),
        (0.25, passing_r, Vector((0.0, 0.0, 0.01)),  0.36, 0.36),
        (0.50, _mirror_pose(contact_r), Vector((0.0, 0.0, -0.04)), 0.36, 0.36),
        (0.75, _mirror_pose(passing_r), Vector((0.0, 0.0, 0.01)),  0.36, 0.36),
    ]
    return _sample_cyclic_keys(t, keys)


def _eval_run_keys(t: float, is_sprint: bool = False):
    """Exact 4-phase / 5-frame Run & Sprint cycle matching the user's attached reference diagram:
    - Frame 1 (t=0.00): Full stride flight — Front thigh high forward (-52°/-62°), shin reaching
      forward (knee +34°), Back leg extended straight back (thigh +34°/+44°, knee +30°),
      Front arm bent ~90° horizontally forward, Back arm extended straight behind hip!
    - Frame 2 (t=0.25): Stance passing — Stance foot planted flat on ground, Swing knee tucked
      tight forward (thigh -44°, knee +98°), arms passing torso.
    - Frame 3 (t=0.50): Exact mirror of Frame 1.
    - Frame 4 (t=0.75): Exact mirror of Frame 2.
    """
    lean = 18.0 if is_sprint else 11.0
    f_thigh = -62.0 if is_sprint else -52.0
    f_knee = 36.0 if is_sprint else 34.0
    b_thigh = 44.0 if is_sprint else 34.0
    b_knee = 36.0 if is_sprint else 30.0
    f_arm = -48.0 if is_sprint else -38.0
    f_elb = -78.0 if is_sprint else -72.0
    b_arm = 80.0 if is_sprint else 68.0
    b_elb = 20.0 if is_sprint else 24.0
    curl = 0.90 if is_sprint else 0.72

    # Frame 1 / Frame 5: Full extension stride (Right leg forward, Left leg back)
    flight_r = {
        "pelvis": (lean * 0.30, -3.0, -9.0),
        "spine_01": (lean * 0.35, 1.5, 4.5),
        "spine_02": (lean * 0.35, 1.0, 6.5),
        "spine_03": (lean * 0.25, 0.0, 4.5),
        "neck_01": (-lean * 0.45, 0.0, -4.0),
        "head": (-lean * 0.45, 0.0, -4.0),
        # Left arm (opposite front leg) bent ~90° forward; Right arm swung straight back!
        "clavicle_l": (0.0, 2.0, 5.0),
        "upperarm_l": (f_arm, 32.0, -4.0),
        "lowerarm_l": (f_elb, 0.0, 10.0),
        "clavicle_r": (0.0, -2.0, 5.0),
        "upperarm_r": (b_arm, -34.0, 4.0),
        "lowerarm_r": (b_elb, 0.0, -4.0),
        # Right leg reaching far forward; Left leg trailing far back
        "thigh_r": (f_thigh, 0.0, 0.0),
        "calf_r": (f_knee, 0.0, 0.0),
        "foot_r": (-14.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (b_thigh, 0.0, 0.0),
        "calf_l": (b_knee, 0.0, 0.0),
        "foot_l": (28.0, 0.0, 0.0),
        "ball_l": (-18.0, 0.0, 0.0),
    }

    # Frame 2: Contact / Passing (Right foot planted flat on ground, Left knee tucked high!)
    pass_r = {
        "pelvis": (lean * 0.35, 3.0, 2.0),
        "spine_01": (lean * 0.35, -1.5, -1.0),
        "spine_02": (lean * 0.35, -1.0, -1.0),
        "spine_03": (lean * 0.20, 0.0, 0.0),
        "neck_01": (-lean * 0.45, 0.0, 0.0),
        "head": (-lean * 0.45, 0.0, 0.0),
        # Arms passing alongside ribs (elbows bent cleanly)
        "clavicle_l": (0.0, 3.0, 0.0),
        "upperarm_l": (8.0, 34.0, -3.0),
        "lowerarm_l": (-56.0, 0.0, 8.0),
        "clavicle_r": (0.0, -3.0, 0.0),
        "upperarm_r": (-6.0, -34.0, 3.0),
        "lowerarm_r": (-64.0, 0.0, -8.0),
        # Right leg planted supporting body; Left leg tucked tight & driving knee forward
        "thigh_r": (-8.0, 0.0, 0.0),
        "calf_r": (24.0, 0.0, 0.0),
        "foot_r": (-14.0, 0.0, 0.0),
        "ball_r": (0.0, 0.0, 0.0),
        "thigh_l": (-42.0 if not is_sprint else -50.0, 0.0, 0.0),
        "calf_l": (96.0 if not is_sprint else 108.0, 0.0, 0.0),
        "foot_l": (20.0, 0.0, 0.0),
        "ball_l": (0.0, 0.0, 0.0),
    }

    z_flight = 0.075 if is_sprint else 0.055
    z_contact = -0.055 if is_sprint else -0.045
    keys = [
        (0.00, flight_r, Vector((0.0, 0.0, z_flight)),  curl, curl),
        (0.25, pass_r,   Vector((0.0, 0.0, z_contact)), curl, curl),
        (0.50, _mirror_pose(flight_r), Vector((0.0, 0.0, z_flight)),  curl, curl),
        (0.75, _mirror_pose(pass_r),   Vector((0.0, 0.0, z_contact)), curl, curl),
    ]
    return _sample_cyclic_keys(t, keys)


def _eval_gait(phase: float, stride_deg: float, back_ext_deg: float, knee_lift: float,
               knee_stance: float, arm_swing: float, arm_elbow: float, arm_drop: float,
               lean: float, bob: float, hip_drop: float, crouch_base: float = 0.0,
               flight_lift: float = 0.0):
    """Used for crouch_walk."""
    tau = 2.0 * math.pi
    pL = phase
    pR = (phase + 0.5) % 1.0

    def leg_angles(p):
        c_val = math.cos(tau * p)
        thigh = (-stride_deg * c_val if c_val >= 0.0 else -back_ext_deg * c_val) - crouch_base * 0.85
        swing_bump = max(0.0, math.sin(tau * (p - 0.52))) ** 1.25
        accept_bump = max(0.0, math.sin(math.pi * (p / 0.34))) if p < 0.34 else 0.0
        knee = crouch_base * 1.55 + knee_stance * accept_bump + knee_lift * swing_bump
        foot = -12.0 * max(0.0, c_val) + 22.0 * max(0.0, -math.cos(tau * (p - 0.04))) - crouch_base * 0.50
        ball = -22.0 * max(0.0, math.sin(tau * (p - 0.32))) if (0.32 < p < 0.62) else 0.0
        return thigh, knee, foot, ball

    thL, knL, ftL, blL = leg_angles(pL)
    thR, knR, ftR, blR = leg_angles(pR)
    z_bob = -hip_drop - bob * math.cos(2.0 * tau * (phase - 0.12))
    pelvis_yaw = 5.0 * math.cos(tau * phase)
    torso_yaw = -pelvis_yaw * 1.2
    armL = arm_swing * math.cos(tau * phase)
    armR = -arm_swing * math.cos(tau * phase)
    pose = {
        "pelvis": (lean * 0.25, 2.5 * math.sin(tau * phase), pelvis_yaw),
        "spine_01": (lean * 0.35, 0.0, torso_yaw * 0.35),
        "spine_02": (lean * 0.35, 0.0, torso_yaw * 0.40),
        "spine_03": (lean * 0.25, 0.0, torso_yaw * 0.25),
        "neck_01": (-lean * 0.45, 0.0, -torso_yaw * 0.35),
        "head": (-lean * 0.45, 0.0, -torso_yaw * 0.35),
        "upperarm_l": (armL, arm_drop, -4.0),
        "lowerarm_l": (-arm_elbow, 0.0, 8.0),
        "upperarm_r": (armR, -arm_drop, 4.0),
        "lowerarm_r": (-arm_elbow, 0.0, -8.0),
        "thigh_l": (thL, 0.0, 0.0), "calf_l": (knL, 0.0, 0.0), "foot_l": (ftL, 0.0, 0.0), "ball_l": (blL, 0.0, 0.0),
        "thigh_r": (thR, 0.0, 0.0), "calf_r": (knR, 0.0, 0.0), "foot_r": (ftR, 0.0, 0.0), "ball_r": (blR, 0.0, 0.0),
    }
    return pose, Vector((0.0, 0.0, z_bob))


def _eval_clip(name: str, t: float):
    """Return (pose_dict, pelvis_world_delta, curl_l, curl_r) for normalized time t in [0, 1]."""
    tau = 2.0 * math.pi
    s = math.sin(tau * t)
    c = math.cos(tau * t)
    s2 = math.sin(2.0 * tau * t)
    base = _base_relaxed_arms(38.0, 16.0)

    # --- IDLE VARIATIONS ---
    if name == "idle":
        p = _merge(base, {
            "pelvis": (0.0, 1.8 * s, 2.2 * s),
            "spine_01": (1.2 * s2, -0.8 * s, -0.8 * s),
            "spine_02": (1.8 * s2, -0.5 * s, -1.4 * s),
            "spine_03": (1.4 * s2, 0.0, -1.0 * s),
            "neck_01": (-0.8 * s2, 0.6 * s, 3.0 * s),
            "head": (-1.0 * s2, 1.0 * c, 5.5 * math.sin(tau * t * 0.5)),
            "upperarm_l": (3.0 + 1.5 * s, 38.0 - 1.2 * s2, -4.0),
            "upperarm_r": (3.0 - 1.5 * s, -38.0 + 1.2 * s2, 4.0),
            "thigh_l": (-3.0, 2.0, 0.0),
            "calf_l": (5.0, 0.0, 0.0),
            "thigh_r": (2.5, -2.0, 0.0),
            "calf_r": (4.0, 0.0, 0.0),
        })
        return p, Vector((0.014 * s, 0.0, -0.008)), 0.36, 0.36

    if name == "idle_alt":
        look = 28.0 * math.sin(tau * t)
        p = _merge(base, {
            "pelvis": (0.0, 2.2 * s, 3.0 * s),
            "spine_02": (2.2 * s2, -1.0 * s, look * 0.22),
            "neck_01": (0.0, 0.0, look * 0.38),
            "head": (2.5 * c, 2.0 * s, look * 0.55),
            "upperarm_l": (5.0 * s, 36.0, -4.0),
            "lowerarm_l": (-24.0 - 8.0 * s, 0.0, 6.0),
            "upperarm_r": (-5.0 * s, -36.0, 4.0),
            "lowerarm_r": (-24.0 + 8.0 * s, 0.0, -6.0),
        })
        return p, Vector((0.016 * s, 0.0, -0.01)), 0.38, 0.38

    if name == "idle_look_watch":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (5.0 * bump, 0.0, 8.0 * bump),
            "head": (18.0 * bump, 0.0, 14.0 * bump),
            "upperarm_l": (-44.0 * bump, 30.0, -8.0),
            "lowerarm_l": (-88.0 * bump - 16.0, 0.0, 16.0 * bump),
        })
        return p, Vector((0.0, 0.0, -0.01)), 0.40, 0.35

    # --- LOCOMOTION: WALK / RUN / SPRINT (Exact reference-sheet keyframes) ---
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
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.36, 0.36

    if name == "walk_stop":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("walk", 0.0)
        p1, d1, _, _ = _eval_clip("idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.36, 0.36

    if name in ("turn_left_90", "turn_right_90"):
        sgn = 1.0 if name == "turn_left_90" else -1.0
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (0.0, 0.0, 14.0 * sgn * bump),
            "spine_02": (3.0 * bump, 0.0, 18.0 * sgn * bump),
            "head": (0.0, 0.0, 22.0 * sgn * bump),
            "thigh_l": (-22.0 * bump if sgn > 0 else -6.0 * bump, 0.0, 0.0),
            "calf_l": (42.0 * bump if sgn > 0 else 14.0 * bump, 0.0, 0.0),
            "thigh_r": (-22.0 * bump if sgn < 0 else -6.0 * bump, 0.0, 0.0),
            "calf_r": (42.0 * bump if sgn < 0 else 14.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.03 * bump)), 0.38, 0.38

    # --- JUMP & LAND (Matches attached Jump reference!) ---
    if name == "jump_start":
        # 0..0.32 anticipation dip -> 0.32..1.0 explosive single-leg knee-drive takeoff
        if t < 0.32:
            a = t / 0.32
            p = _merge(_base_relaxed_arms(30.0, 50.0), {
                "spine_01": (16.0 * a, 0.0, 0.0),
                "spine_02": (12.0 * a, 0.0, 0.0),
                "upperarm_l": (36.0 * a, 32.0, 0.0),
                "upperarm_r": (36.0 * a, -32.0, 0.0),
                "thigh_l": (-42.0 * a, 0.0, 0.0), "calf_l": (76.0 * a, 0.0, 0.0), "foot_l": (-24.0 * a, 0.0, 0.0),
                "thigh_r": (-42.0 * a, 0.0, 0.0), "calf_r": (76.0 * a, 0.0, 0.0), "foot_r": (-24.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.22 * a)), 0.70, 0.70
        else:
            a = (t - 0.32) / 0.68
            p = _merge(_base_relaxed_arms(18.0, 45.0), {
                "spine_01": (8.0 * (1.0 - a) - 4.0 * a, 0.0, 0.0),
                "spine_02": (6.0 * (1.0 - a) - 6.0 * a, 0.0, 0.0),
                "upperarm_l": (-74.0 * a, 18.0, 0.0), "lowerarm_l": (-58.0 * a - 16.0, 0.0, 0.0),
                "upperarm_r": (-64.0 * a, -18.0, 0.0), "lowerarm_r": (-50.0 * a - 16.0, 0.0, 0.0),
                # Lead knee drives up high, trail leg extends backward at push-off
                "thigh_l": (-62.0 * a, 0.0, 0.0), "calf_l": (88.0 * a, 0.0, 0.0), "foot_l": (18.0 * a, 0.0, 0.0),
                "thigh_r": (24.0 * a, 0.0, 0.0), "calf_r": (22.0 * a, 0.0, 0.0), "foot_r": (36.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.22 * (1.0 - a) + 0.08 * a)), 0.78, 0.78

    if name == "fall":
        # Airborne athletic tuck & reach matching Jump reference apex->descent
        p = {
            "pelvis": (8.0, 0.0, 0.0),
            "spine_01": (6.0, 0.0, 0.0),
            "spine_02": (5.0, 0.0, 0.0),
            "head": (10.0, 0.0, 0.0),
            "upperarm_l": (-52.0 + 7.0 * s, 14.0, 0.0), "lowerarm_l": (-56.0, 0.0, 0.0),
            "upperarm_r": (-44.0 - 7.0 * s, -14.0, 0.0), "lowerarm_r": (-52.0, 0.0, 0.0),
            "thigh_l": (-46.0 + 5.0 * s, 3.0, 0.0), "calf_l": (72.0, 0.0, 0.0), "foot_l": (16.0, 0.0, 0.0),
            "thigh_r": (-18.0 - 5.0 * s, -3.0, 0.0), "calf_r": (48.0, 0.0, 0.0), "foot_r": (22.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, 0.02 * s)), 0.65, 0.65

    if name == "land":
        # Impact absorption knee-bend + smooth stand recovery
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (18.0 * bump, 0.0, 0.0),
            "spine_02": (14.0 * bump, 0.0, 0.0),
            "upperarm_l": (-22.0 * bump, 26.0, 0.0), "lowerarm_l": (-48.0 * bump - 16.0, 0.0, 0.0),
            "upperarm_r": (-22.0 * bump, -26.0, 0.0), "lowerarm_r": (-48.0 * bump - 16.0, 0.0, 0.0),
            "thigh_l": (-48.0 * bump, 0.0, 0.0), "calf_l": (88.0 * bump, 0.0, 0.0), "foot_l": (-28.0 * bump, 0.0, 0.0),
            "thigh_r": (-42.0 * bump, 0.0, 0.0), "calf_r": (80.0 * bump, 0.0, 0.0), "foot_r": (-26.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.26 * bump)), 0.55, 0.55

    # --- CROUCH ---
    if name == "crouch_idle":
        p = _merge(_base_relaxed_arms(30.0, 48.0), {
            "pelvis": (14.0, 0.0, 0.0),
            "spine_01": (12.0 + 1.5 * s, 0.0, 0.0),
            "spine_02": (10.0 + 1.5 * s, 0.0, 0.0),
            "neck_01": (-12.0, 0.0, 0.0),
            "head": (-14.0, 0.0, 2.5 * s),
            "thigh_l": (-56.0, 4.0, 0.0), "calf_l": (96.0, 0.0, 0.0), "foot_l": (-34.0, 0.0, 0.0),
            "thigh_r": (-48.0, -4.0, 0.0), "calf_r": (88.0, 0.0, 0.0), "foot_r": (-34.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.34 - 0.008 * s)), 0.48, 0.48

    if name == "crouch_walk":
        p, d = _eval_gait(t, stride_deg=23.0, back_ext_deg=18.0, knee_lift=34.0, knee_stance=12.0,
                          arm_swing=20.0, arm_elbow=54.0, arm_drop=30.0, lean=24.0, bob=0.016,
                          hip_drop=0.33, crouch_base=42.0)
        return p, d, 0.50, 0.50

    if name == "crouch_down":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("idle", 0.0)
        p1, d1, _, _ = _eval_clip("crouch_idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.42, 0.42

    if name == "stand_up":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0, _, _ = _eval_clip("crouch_idle", 0.0)
        p1, d1, _, _ = _eval_clip("idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a), 0.42, 0.42

    # --- INTERACTIONS ---
    if name == "interact":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (10.0 * bump, 0.0, -10.0 * bump),
            "upperarm_r": (-68.0 * bump, -28.0, 0.0),
            "lowerarm_r": (-34.0 * bump - 14.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.02 * bump)), 0.35, 0.65

    if name == "pickup":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (16.0 * bump, 0.0, 0.0),
            "spine_01": (22.0 * bump, 0.0, -6.0 * bump),
            "spine_02": (22.0 * bump, 0.0, -6.0 * bump),
            "upperarm_r": (-76.0 * bump, -26.0, 0.0),
            "lowerarm_r": (-24.0 * bump - 12.0, 0.0, 0.0),
            "thigh_l": (-62.0 * bump, 0.0, 0.0), "calf_l": (104.0 * bump, 0.0, 0.0), "foot_l": (-34.0 * bump, 0.0, 0.0),
            "thigh_r": (-52.0 * bump, 0.0, 0.0), "calf_r": (94.0 * bump, 0.0, 0.0), "foot_r": (-34.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.36 * bump)), 0.40, 0.80

    if name == "door_open":
        bump = math.sin(math.pi * t)
        pull = math.sin(tau * t) if t > 0.35 else 0.0
        p = _merge(base, {
            "spine_02": (8.0 * bump, 0.0, -14.0 * bump),
            "upperarm_r": (-64.0 * bump, -26.0, -12.0 * pull),
            "lowerarm_r": (-44.0 * bump - 14.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.02 * bump)), 0.35, 0.78

    if name == "door_close":
        return _eval_clip("door_open", 1.0 - t)

    if name == "sit_bench":
        p = _merge(_base_relaxed_arms(34.0, 32.0), {
            "pelvis": (-4.0, 0.0, 0.0),
            "spine_01": (4.0, 0.0, 0.0),
            "spine_02": (4.0 + 1.2 * s, 0.0, 2.0 * s),
            "head": (-2.0, 0.0, 6.0 * s),
            "upperarm_l": (-18.0, 32.0, 0.0), "lowerarm_l": (-46.0, 0.0, 0.0),
            "upperarm_r": (-18.0, -32.0, 0.0), "lowerarm_r": (-46.0, 0.0, 0.0),
            "thigh_l": (-86.0, 4.0, 0.0), "calf_l": (86.0, 0.0, 0.0), "foot_l": (4.0, 0.0, 0.0),
            "thigh_r": (-86.0, -4.0, 0.0), "calf_r": (86.0, 0.0, 0.0), "foot_r": (4.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.44)), 0.36, 0.36

    # --- COMBAT (Non-graphic melee) ---
    if name == "combat_guard":
        bob_g = math.sin(2.0 * tau * t)
        p = _merge(base, {
            "pelvis": (6.0, 0.0, -18.0),
            "spine_01": (6.0, 0.0, -8.0),
            "spine_02": (8.0 + 2.0 * bob_g, 0.0, -6.0),
            "head": (-6.0, 0.0, 22.0),
            "upperarm_l": (-56.0 + 4.0 * bob_g, 24.0, -12.0), "lowerarm_l": (-96.0, 0.0, 14.0),
            "upperarm_r": (-48.0 - 4.0 * bob_g, -22.0, 12.0), "lowerarm_r": (-106.0, 0.0, -14.0),
            "thigh_l": (-22.0, 4.0, 0.0), "calf_l": (28.0, 0.0, 0.0),
            "thigh_r": (16.0, -4.0, 0.0), "calf_r": (24.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.06 - 0.012 * bob_g)), 0.96, 0.96

    if name == "punch":
        if t < 0.30:
            a = t / 0.30
            twist = -26.0 * a
            arm_r = -40.0 + 58.0 * a
            elb_r = 104.0
        elif t < 0.56:
            a = (t - 0.30) / 0.26
            twist = -26.0 + 68.0 * a
            arm_r = 18.0 - 110.0 * a
            elb_r = 104.0 - 92.0 * a
        else:
            a = (t - 0.56) / 0.44
            twist = 42.0 * (1.0 - a) - 18.0 * a
            arm_r = -92.0 * (1.0 - a) - 48.0 * a
            elb_r = 12.0 + 92.0 * a
        p = _merge(base, {
            "pelvis": (6.0, 0.0, twist * 0.45),
            "spine_02": (10.0, 0.0, twist * 0.65),
            "head": (-6.0, 0.0, -twist * 0.55),
            "upperarm_l": (-54.0, 22.0, -10.0), "lowerarm_l": (-98.0, 0.0, 12.0),
            "upperarm_r": (arm_r, -20.0, 6.0), "lowerarm_r": (-elb_r, 0.0, -6.0),
            "thigh_l": (-22.0, 0.0, 0.0), "calf_l": (26.0, 0.0, 0.0),
            "thigh_r": (16.0, 0.0, 0.0), "calf_r": (22.0, 0.0, 0.0),
        })
        return p, Vector((0.0, -0.04 * math.sin(math.pi * t), -0.06)), 0.98, 0.98

    if name == "hit_react":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (-16.0 * bump, 0.0, 12.0 * bump),
            "spine_02": (-18.0 * bump, 0.0, 10.0 * bump),
            "head": (-22.0 * bump, 0.0, 14.0 * bump),
            "upperarm_l": (-26.0 * bump, 24.0, 0.0), "lowerarm_l": (-54.0 * bump - 16.0, 0.0, 0.0),
            "upperarm_r": (-26.0 * bump, -24.0, 0.0), "lowerarm_r": (-54.0 * bump - 16.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.05 * bump, -0.03 * bump)), 0.60, 0.60

    if name == "stagger":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (-10.0 * bump, 6.0 * s, 14.0 * bump),
            "spine_01": (-18.0 * bump, -4.0 * s, 10.0 * bump),
            "spine_02": (-16.0 * bump, 0.0, 8.0 * bump),
            "head": (-14.0 * bump, 0.0, 12.0 * bump),
            "upperarm_l": (-34.0 * bump, 16.0, 0.0), "lowerarm_l": (-46.0 * bump - 16.0, 0.0, 0.0),
            "upperarm_r": (-28.0 * bump, -16.0, 0.0), "lowerarm_r": (-42.0 * bump - 16.0, 0.0, 0.0),
            "thigh_l": (-18.0 * bump, 0.0, 0.0), "calf_l": (32.0 * bump, 0.0, 0.0),
            "thigh_r": (24.0 * bump, 0.0, 0.0), "calf_r": (28.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.14 * bump, -0.06 * bump)), 0.55, 0.55

    # --- VEHICLES ---
    if name == "sit_drive":
        p = {
            "pelvis": (-8.0, 0.0, 0.0),
            "spine_01": (6.0, 0.0, 0.0),
            "spine_02": (6.0 + 1.0 * s, 0.0, 0.0),
            "head": (-2.0, 0.0, 3.0 * s),
            "upperarm_l": (-56.0, 26.0, 0.0), "lowerarm_l": (-46.0, 0.0, 0.0),
            "upperarm_r": (-56.0, -26.0, 0.0), "lowerarm_r": (-46.0, 0.0, 0.0),
            "thigh_l": (-84.0, 4.0, 0.0), "calf_l": (82.0, 0.0, 0.0), "foot_l": (12.0, 0.0, 0.0),
            "thigh_r": (-84.0, -4.0, 0.0), "calf_r": (82.0, 0.0, 0.0), "foot_r": (12.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, -0.44)), 0.82, 0.82

    if name in ("steer_left", "steer_right"):
        sgn = 1.0 if name == "steer_left" else -1.0
        p, d, cl, cr = _eval_clip("sit_drive", t)
        p["spine_02"] = (6.0, 3.0 * sgn, 6.0 * sgn)
        p["head"] = (-2.0, 0.0, 12.0 * sgn)
        p["upperarm_l"] = (-56.0 + 10.0 * sgn, 26.0, 0.0)
        p["upperarm_r"] = (-56.0 - 10.0 * sgn, -26.0, 0.0)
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
            "upperarm_l": (-26.0 - 12.0 * g1, 30.0, 0.0), "lowerarm_l": (-68.0 - 14.0 * g2, 0.0, 0.0),
            "upperarm_r": (-30.0 + 14.0 * g1, -30.0, 0.0), "lowerarm_r": (-72.0 + 14.0 * g2, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.01)), 0.30, 0.30

    if name == "work":
        w = math.sin(tau * t * 2.0)
        p = _merge(base, {
            "spine_01": (12.0, 0.0, 0.0),
            "spine_02": (10.0 + 3.0 * w, 0.0, -6.0 * w),
            "head": (12.0, 0.0, 0.0),
            "upperarm_l": (-46.0, 28.0, 0.0), "lowerarm_l": (-64.0, 0.0, 0.0),
            "upperarm_r": (-52.0 - 18.0 * w, -26.0, 0.0), "lowerarm_r": (-66.0 + 24.0 * w, 0.0, 0.0),
            "thigh_l": (-10.0, 0.0, 0.0), "calf_l": (16.0, 0.0, 0.0),
            "thigh_r": (-10.0, 0.0, 0.0), "calf_r": (16.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.04)), 0.85, 0.90

    if name == "wait_lean":
        p = _merge(base, {
            "pelvis": (-2.0, 2.5, 4.0),
            "spine_02": (2.0 + 1.0 * s, -2.0, -4.0),
            "head": (10.0, 0.0, 4.0 * s),
            "upperarm_l": (-22.0, 32.0, 0.0), "lowerarm_l": (-84.0, 0.0, 0.0),
            "upperarm_r": (-26.0, -32.0, 0.0), "lowerarm_r": (-88.0, 0.0, 0.0),
            "thigh_l": (-6.0, 2.0, 0.0), "calf_l": (12.0, 0.0, 0.0),
        })
        return p, Vector((0.015, 0.0, -0.02)), 0.42, 0.42

    if name == "react_flee_look":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (-8.0 * bump, 0.0, 26.0 * bump),
            "head": (-6.0 * bump, 0.0, 34.0 * bump),
            "upperarm_l": (-54.0 * bump, 22.0, 0.0), "lowerarm_l": (-76.0 * bump - 16.0, 0.0, 0.0),
            "upperarm_r": (-54.0 * bump, -22.0, 0.0), "lowerarm_r": (-76.0 * bump - 16.0, 0.0, 0.0),
            "thigh_l": (-16.0 * bump, 0.0, 0.0), "calf_l": (32.0 * bump, 0.0, 0.0),
            "thigh_r": (-16.0 * bump, 0.0, 0.0), "calf_r": (32.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.08 * bump)), 0.65, 0.65

    return base, Vector((0.0, 0.0, 0.0)), 0.35, 0.35


def generate_all_actions(arm_obj):
    """Create Blender Actions and NLA tracks on arm_obj for all 36 clips in ANIM_CATALOG."""
    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    while len(arm_obj.animation_data.nla_tracks) > 0:
        arm_obj.animation_data.nla_tracks.remove(arm_obj.animation_data.nla_tracks[0])

    bpy.context.scene.render.fps = FPS
    _reset_pose(arm_obj)
    bpy.context.view_layer.update()

    # Measure rest foot bone lowest Z so ground pinning preserves exact shoe-sole contact at Z=0
    rest_foot_z = 999.0
    for fname in ("foot_l", "ball_l", "foot_r", "ball_r"):
        if fname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[fname]
            rest_foot_z = min(rest_foot_z, (arm_obj.matrix_world @ pb.head).z, (arm_obj.matrix_world @ pb.tail).z)
    if rest_foot_z > 900.0:
        rest_foot_z = 0.06

    diagnostics = {}

    for name, duration, loop, speed in ANIM_CATALOG:
        n_frames = max(4, int(round(duration * FPS)))
        action = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = action

        step = 2 if n_frames >= 24 else 1
        frames = list(range(0, n_frames, step))
        if frames[-1] != n_frames:
            frames.append(n_frames)

        pin = name in GROUND_PIN_CLIPS
        for f in frames:
            t = float(f) / float(n_frames)
            if loop and f == n_frames:
                t = 0.0
            pose, delta, curl_l, curl_r = _eval_clip(name, t)
            _apply_pose_dict(arm_obj, pose, delta, curl_l, curl_r, pin_ground=pin, rest_foot_z=rest_foot_z)
            _keyframe_all(arm_obj, f)

        if speed > 0.0 and loop:
            foot_ys = []
            for f in range(0, n_frames + 1):
                bpy.context.scene.frame_set(f)
                bpy.context.view_layer.update()
                pb = arm_obj.pose.bones["foot_l"]
                foot_ys.append((arm_obj.matrix_world @ pb.head).y)
            stance_end = max(1, int(0.42 * n_frames))
            dy = foot_ys[stance_end] - foot_ys[0]
            dt = stance_end / float(FPS)
            foot_back_speed = dy / dt if dt > 0 else 0.0
            diagnostics[name] = {
                "authored_speed_mps": speed,
                "measured_stance_foot_speed_mps": round(foot_back_speed, 3),
                "slip_ratio": round(abs(foot_back_speed - speed) / max(0.01, speed), 3),
            }

        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.action_frame_start = 0
        strip.action_frame_end = n_frames

    arm_obj.animation_data.action = None
    _reset_pose(arm_obj)
    return diagnostics
