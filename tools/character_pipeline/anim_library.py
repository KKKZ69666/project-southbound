"""Biomechanically authored humanoid animation generator for MPFB2 'game_engine' rig.

Character coordinate conventions in Blender (MPFB2 default):
  - Forward: -Y  (exports to +Z in glTF / Godot)
  - Left:    +X
  - Up:      +Z

All rotations are authored in character-world space (Euler XYZ in degrees) and
converted into each bone's local quaternion space via:
    q_local = rest_mat_3x3.inverted() @ world_rot_mat @ rest_mat_3x3

World-space sign conventions (right-hand rule):
  - Pitch around +X:
      * For downward limbs (thigh, calf, upperarm, lowerarm):
          rx < 0 swings FORWARD (-Y), rx > 0 swings BACKWARD (+Y).
          For calf/knee: rx > 0 bends knee backward (+Y).
          For lowerarm/elbow: rx < 0 bends elbow forward/up (-Y/+Z).
      * For upward bones (pelvis, spine, neck, head):
          rx > 0 leans FORWARD (-Y), rx < 0 leans BACKWARD (+Y).
  - Roll around +Y:
      * For upperarm_l: ry > 0 lowers arm down toward body (-Z).
      * For upperarm_r: ry < 0 lowers arm down toward body (-Z).
  - Yaw around +Z:
      * rz > 0 rotates counter-clockwise (facing left, +X).
      * rz < 0 rotates clockwise (facing right, -X).
"""
import math
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

FPS = 30

# Authored animation catalog: (name, duration_sec, loop, authored_speed_mps)
ANIM_CATALOG = [
    ("idle",            2.40, True,  0.0),
    ("idle_alt",        3.20, True,  0.0),
    ("walk",            1.00, True,  1.45),
    ("jog",             0.72, True,  3.40),
    ("sprint",          0.52, True,  6.00),
    ("crouch_idle",     2.00, True,  0.0),
    ("crouch_walk",     1.10, True,  1.10),
    ("crouch_down",     0.36, False, 0.0),
    ("stand_up",        0.36, False, 0.0),
    ("turn_left_90",    0.44, False, 0.0),
    ("turn_right_90",   0.44, False, 0.0),
    ("walk_start",      0.36, False, 1.00),
    ("walk_stop",       0.36, False, 0.70),
    ("jump_start",      0.40, False, 0.0),
    ("fall",            0.80, True,  0.0),
    ("land",            0.36, False, 0.0),
    ("interact",        0.90, False, 0.0),
    ("talk",            2.20, True,  0.0),
    ("pickup",          1.10, False, 0.0),
    ("door_open",       0.84, False, 0.0),
    ("car_enter",       1.20, False, 0.0),
    ("car_exit",        1.20, False, 0.0),
    ("sit_drive",       2.00, True,  0.0),
    ("hit_react",       0.50, False, 0.0),
    ("punch",           0.54, False, 0.0),
    ("work",            1.60, True,  0.0),
    ("wait_lean",       2.40, True,  0.0),
    ("react_flee_look", 0.80, False, 0.0),
]

KEY_BONES = [
    "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
    "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
    "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
    "thigh_l", "calf_l", "foot_l", "ball_l",
    "thigh_r", "calf_r", "foot_r", "ball_r",
]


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


def _apply_pose_dict(arm_obj, pose_rot: dict, pelvis_world_delta: Vector = Vector((0, 0, 0))):
    _reset_pose(arm_obj)
    for bname, degs in pose_rot.items():
        if bname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[bname]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = _world_euler_to_bone_quat(arm_obj, bname, degs[0], degs[1], degs[2])
    if "pelvis" in arm_obj.pose.bones:
        arm_obj.pose.bones["pelvis"].location = _world_offset_to_bone_loc(arm_obj, "pelvis", pelvis_world_delta)


def _keyframe_all(arm_obj, frame: int):
    for bname in KEY_BONES:
        if bname in arm_obj.pose.bones:
            pb = arm_obj.pose.bones[bname]
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if bname == "pelvis":
                pb.keyframe_insert(data_path="location", frame=frame)


def _base_relaxed_arms(arm_drop=32.0, elbow_bend=14.0):
    """MPFB2 rest pose is an A-pose; drop arms naturally to the character's sides."""
    return {
        "upperarm_l": (2.0, arm_drop, 0.0),
        "lowerarm_l": (-elbow_bend, 0.0, 0.0),
        "upperarm_r": (2.0, -arm_drop, 0.0),
        "lowerarm_r": (-elbow_bend, 0.0, 0.0),
    }


def _merge(base: dict, overrides: dict) -> dict:
    out = dict(base)
    for k, v in overrides.items():
        out[k] = v
    return out


def _eval_gait(phase: float, stride_deg: float, knee_lift: float, knee_stance: float,
               arm_swing: float, arm_elbow: float, lean: float, bob: float,
               hip_drop: float, crouch_base: float = 0.0):
    """Evaluate a smooth biomechanical gait pose at phase in [0, 1).
    phase=0.0: Left heel strike, Right toe-off.
    phase=0.5: Right heel strike, Left toe-off.
    """
    tau = 2.0 * math.pi
    pL = phase
    pR = (phase + 0.5) % 1.0

    def leg_angles(p):
        # Thigh swings smoothly forward at p=0 (contact), backward through p=0.5 (toe-off)
        thigh = -stride_deg * math.cos(tau * p) - crouch_base * 0.85
        # Knee bends slightly on weight acceptance (p~0.12), extends at push-off (p~0.42),
        # and lifts high during mid-swing (p~0.75).
        swing_bump = max(0.0, math.sin(tau * (p - 0.5))) ** 1.4
        accept_bump = max(0.0, math.sin(tau * p)) * (1.0 if p < 0.35 else 0.0)
        knee = crouch_base * 1.55 + knee_stance * accept_bump + knee_lift * swing_bump
        # Ankle dorsiflexes slightly at heel strike, plantarflexes at toe-off (p~0.5)
        foot = -10.0 * math.cos(tau * p) + 14.0 * max(0.0, -math.cos(tau * (p - 0.05))) - crouch_base * 0.55
        ball = -18.0 * max(0.0, math.sin(tau * (p - 0.35))) if (0.35 < p < 0.65) else 0.0
        return thigh, knee, foot, ball

    thL, knL, ftL, blL = leg_angles(pL)
    thR, knR, ftR, blR = leg_angles(pR)

    # Vertical hip bob: lowest on double-support/down (p~0.12, 0.62), highest on passing (p~0.35, 0.85)
    z_bob = -hip_drop - bob * math.cos(2.0 * tau * (phase - 0.12))
    # Subtle pelvis yaw & roll
    pelvis_yaw = 5.5 * math.cos(tau * phase)
    pelvis_roll = 2.5 * math.sin(tau * phase)
    # Counter-rotating upper torso
    torso_yaw = -pelvis_yaw * 1.15
    # Counter-swinging arms (right arm forward when left leg forward)
    armL = arm_swing * math.cos(tau * phase)
    armR = -arm_swing * math.cos(tau * phase)
    elbL = arm_elbow + max(0.0, -armL) * 0.45
    elbR = arm_elbow + max(0.0, -armR) * 0.45

    pose = {
        "pelvis": (lean * 0.25, pelvis_roll, pelvis_yaw),
        "spine_01": (lean * 0.35, -pelvis_roll * 0.4, torso_yaw * 0.35),
        "spine_02": (lean * 0.35, -pelvis_roll * 0.3, torso_yaw * 0.40),
        "spine_03": (lean * 0.25, 0.0, torso_yaw * 0.25),
        "neck_01": (-lean * 0.45, 0.0, -torso_yaw * 0.35),
        "head": (-lean * 0.45, 0.0, -torso_yaw * 0.35),
        "upperarm_l": (armL, 30.0, 0.0),
        "lowerarm_l": (-elbL, 0.0, 0.0),
        "upperarm_r": (armR, -30.0, 0.0),
        "lowerarm_r": (-elbR, 0.0, 0.0),
        "thigh_l": (thL, 0.0, 0.0),
        "calf_l": (knL, 0.0, 0.0),
        "foot_l": (ftL, 0.0, 0.0),
        "ball_l": (blL, 0.0, 0.0),
        "thigh_r": (thR, 0.0, 0.0),
        "calf_r": (knR, 0.0, 0.0),
        "foot_r": (ftR, 0.0, 0.0),
        "ball_r": (blR, 0.0, 0.0),
    }
    return pose, Vector((0.0, 0.0, z_bob))


def _eval_clip(name: str, t: float):
    """Return (pose_dict, pelvis_world_delta) for normalized time t in [0, 1]."""
    tau = 2.0 * math.pi
    s = math.sin(tau * t)
    c = math.cos(tau * t)
    base = _base_relaxed_arms(34.0, 15.0)

    if name == "idle":
        p = _merge(base, {
            "pelvis": (0.0, 1.0 * s, 1.5 * s),
            "spine_01": (1.0 * s, -0.5 * s, 0.0),
            "spine_02": (1.5 * s, 0.0, -1.0 * s),
            "spine_03": (1.2 * s, 0.0, -1.0 * s),
            "head": (-1.0 * s, 0.8 * math.sin(tau * t * 0.5), 2.5 * math.sin(tau * t)),
            "thigh_l": (-2.0, 1.5, 0.0),
            "calf_l": (4.0, 0.0, 0.0),
            "thigh_r": (2.0, -1.5, 0.0),
            "calf_r": (3.0, 0.0, 0.0),
        })
        return p, Vector((0.008 * s, 0.0, -0.006 * (1.0 - c)))

    if name == "idle_alt":
        look = 22.0 * math.sin(tau * t)
        p = _merge(base, {
            "pelvis": (0.0, 1.5 * s, 2.0 * s),
            "spine_02": (2.0 * math.sin(tau * t * 2.0), 0.0, look * 0.2),
            "neck_01": (0.0, 0.0, look * 0.4),
            "head": (2.0 * c, 0.0, look * 0.6),
            "upperarm_l": (4.0 * s, 32.0, 0.0),
            "lowerarm_l": (-20.0 - 6.0 * s, 0.0, 0.0),
            "upperarm_r": (-4.0 * s, -32.0, 0.0),
            "lowerarm_r": (-20.0 + 6.0 * s, 0.0, 0.0),
        })
        return p, Vector((0.012 * s, 0.0, -0.008))

    if name == "walk":
        return _eval_gait(t, stride_deg=24.0, knee_lift=44.0, knee_stance=10.0,
                          arm_swing=22.0, arm_elbow=18.0, lean=4.0, bob=0.022, hip_drop=0.028)

    if name == "jog":
        return _eval_gait(t, stride_deg=38.0, knee_lift=72.0, knee_stance=18.0,
                          arm_swing=44.0, arm_elbow=68.0, lean=11.0, bob=0.042, hip_drop=0.055)

    if name == "sprint":
        return _eval_gait(t, stride_deg=52.0, knee_lift=96.0, knee_stance=22.0,
                          arm_swing=64.0, arm_elbow=88.0, lean=20.0, bob=0.055, hip_drop=0.075)

    if name == "crouch_idle":
        p = _merge(_base_relaxed_arms(26.0, 48.0), {
            "pelvis": (14.0, 0.0, 0.0),
            "spine_01": (12.0 + 1.5 * s, 0.0, 0.0),
            "spine_02": (10.0 + 1.5 * s, 0.0, 0.0),
            "neck_01": (-12.0, 0.0, 0.0),
            "head": (-14.0, 0.0, 2.0 * s),
            "thigh_l": (-56.0, 4.0, 0.0),
            "calf_l": (96.0, 0.0, 0.0),
            "foot_l": (-34.0, 0.0, 0.0),
            "thigh_r": (-48.0, -4.0, 0.0),
            "calf_r": (88.0, 0.0, 0.0),
            "foot_r": (-34.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.34 - 0.008 * s))

    if name == "crouch_walk":
        return _eval_gait(t, stride_deg=22.0, knee_lift=34.0, knee_stance=12.0,
                          arm_swing=18.0, arm_elbow=52.0, lean=24.0, bob=0.018,
                          hip_drop=0.33, crouch_base=42.0)

    if name == "crouch_down":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p_idle, d_idle = _eval_clip("idle", 0.0)
        p_cr, d_cr = _eval_clip("crouch_idle", 0.0)
        return _lerp_pose(p_idle, p_cr, a), d_idle.lerp(d_cr, a)

    if name == "stand_up":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p_cr, d_cr = _eval_clip("crouch_idle", 0.0)
        p_idle, d_idle = _eval_clip("idle", 0.0)
        return _lerp_pose(p_cr, p_idle, a), d_cr.lerp(d_idle, a)

    if name in ("turn_left_90", "turn_right_90"):
        sgn = 1.0 if name == "turn_left_90" else -1.0
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (0.0, 0.0, 12.0 * sgn * bump),
            "spine_02": (2.0 * bump, 0.0, 16.0 * sgn * bump),
            "head": (0.0, 0.0, 20.0 * sgn * bump),
            "thigh_l": (-18.0 * bump if sgn > 0 else -6.0 * bump, 0.0, 0.0),
            "calf_l": (36.0 * bump if sgn > 0 else 12.0 * bump, 0.0, 0.0),
            "thigh_r": (-18.0 * bump if sgn < 0 else -6.0 * bump, 0.0, 0.0),
            "calf_r": (36.0 * bump if sgn < 0 else 12.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.03 * bump))

    if name == "walk_start":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0 = _eval_clip("idle", 0.0)
        p1, d1 = _eval_clip("walk", 0.25)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a)

    if name == "walk_stop":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        p0, d0 = _eval_clip("walk", 0.0)
        p1, d1 = _eval_clip("idle", 0.0)
        return _lerp_pose(p0, p1, a), d0.lerp(d1, a)

    if name == "jump_start":
        # 0..0.4 dip crouch, 0.4..1.0 explosive push-off
        if t < 0.4:
            a = t / 0.4
            p = _merge(_base_relaxed_arms(25.0, 45.0), {
                "spine_01": (14.0 * a, 0.0, 0.0),
                "spine_02": (10.0 * a, 0.0, 0.0),
                "upperarm_l": (32.0 * a, 28.0, 0.0),
                "upperarm_r": (32.0 * a, -28.0, 0.0),
                "thigh_l": (-40.0 * a, 0.0, 0.0), "calf_l": (72.0 * a, 0.0, 0.0), "foot_l": (-25.0 * a, 0.0, 0.0),
                "thigh_r": (-40.0 * a, 0.0, 0.0), "calf_r": (72.0 * a, 0.0, 0.0), "foot_r": (-25.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.22 * a))
        else:
            a = (t - 0.4) / 0.6
            p = _merge(_base_relaxed_arms(12.0, 35.0), {
                "spine_02": (-6.0 * a, 0.0, 0.0),
                "upperarm_l": (-65.0 * a, 14.0, 0.0), "lowerarm_l": (-40.0 * a, 0.0, 0.0),
                "upperarm_r": (-55.0 * a, -14.0, 0.0), "lowerarm_r": (-35.0 * a, 0.0, 0.0),
                "thigh_l": (-34.0 * a, 0.0, 0.0), "calf_l": (56.0 * a, 0.0, 0.0), "foot_l": (22.0 * a, 0.0, 0.0),
                "thigh_r": (12.0 * a, 0.0, 0.0), "calf_r": (22.0 * a, 0.0, 0.0), "foot_r": (28.0 * a, 0.0, 0.0),
            })
            return p, Vector((0.0, 0.0, -0.22 * (1.0 - a) + 0.06 * a))

    if name == "fall":
        p = {
            "pelvis": (6.0, 0.0, 0.0),
            "spine_01": (4.0, 0.0, 0.0),
            "spine_02": (4.0, 0.0, 0.0),
            "head": (8.0, 0.0, 0.0),
            "upperarm_l": (-42.0 + 6.0 * s, 8.0, 0.0), "lowerarm_l": (-48.0, 0.0, 0.0),
            "upperarm_r": (-36.0 - 6.0 * s, -8.0, 0.0), "lowerarm_r": (-44.0, 0.0, 0.0),
            "thigh_l": (-32.0 + 4.0 * s, 4.0, 0.0), "calf_l": (54.0, 0.0, 0.0), "foot_l": (16.0, 0.0, 0.0),
            "thigh_r": (-16.0 - 4.0 * s, -4.0, 0.0), "calf_r": (34.0, 0.0, 0.0), "foot_r": (20.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, 0.02 * s))

    if name == "land":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (16.0 * bump, 0.0, 0.0),
            "spine_02": (12.0 * bump, 0.0, 0.0),
            "upperarm_l": (-18.0 * bump, 22.0, 0.0), "lowerarm_l": (-38.0 * bump - 14.0, 0.0, 0.0),
            "upperarm_r": (-18.0 * bump, -22.0, 0.0), "lowerarm_r": (-38.0 * bump - 14.0, 0.0, 0.0),
            "thigh_l": (-44.0 * bump, 0.0, 0.0), "calf_l": (82.0 * bump, 0.0, 0.0), "foot_l": (-28.0 * bump, 0.0, 0.0),
            "thigh_r": (-44.0 * bump, 0.0, 0.0), "calf_r": (82.0 * bump, 0.0, 0.0), "foot_r": (-28.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.24 * bump))

    if name == "interact":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (10.0 * bump, 0.0, -8.0 * bump),
            "upperarm_r": (-68.0 * bump, -26.0, 0.0),
            "lowerarm_r": (-32.0 * bump - 12.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.02 * bump))

    if name == "talk":
        g1 = math.sin(tau * t)
        g2 = math.sin(tau * t * 2.0 + 0.6)
        p = _merge(base, {
            "spine_02": (3.0 + 2.0 * g1, 0.0, 5.0 * g1),
            "head": (4.0 * g2, 3.0 * g1, 6.0 * g1),
            "upperarm_l": (-26.0 - 12.0 * g1, 28.0, 0.0),
            "lowerarm_l": (-68.0 - 14.0 * g2, 0.0, 0.0),
            "upperarm_r": (-30.0 + 14.0 * g1, -28.0, 0.0),
            "lowerarm_r": (-72.0 + 14.0 * g2, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.01))

    if name == "pickup":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "pelvis": (16.0 * bump, 0.0, 0.0),
            "spine_01": (22.0 * bump, 0.0, -6.0 * bump),
            "spine_02": (22.0 * bump, 0.0, -6.0 * bump),
            "upperarm_r": (-76.0 * bump, -24.0, 0.0),
            "lowerarm_r": (-24.0 * bump - 10.0, 0.0, 0.0),
            "thigh_l": (-62.0 * bump, 0.0, 0.0), "calf_l": (104.0 * bump, 0.0, 0.0), "foot_l": (-34.0 * bump, 0.0, 0.0),
            "thigh_r": (-52.0 * bump, 0.0, 0.0), "calf_r": (94.0 * bump, 0.0, 0.0), "foot_r": (-34.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.36 * bump))

    if name == "door_open":
        bump = math.sin(math.pi * t)
        pull = math.sin(tau * t) if t > 0.35 else 0.0
        p = _merge(base, {
            "spine_02": (8.0 * bump, 0.0, -14.0 * bump),
            "upperarm_r": (-62.0 * bump, -22.0, -12.0 * pull),
            "lowerarm_r": (-44.0 * bump - 12.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.02 * bump))

    if name == "car_enter":
        a = 0.5 - 0.5 * math.cos(math.pi * t)
        duck = math.sin(math.pi * t)
        p_idle, d_idle = _eval_clip("idle", 0.0)
        p_sit, d_sit = _eval_clip("sit_drive", 0.0)
        p = _lerp_pose(p_idle, p_sit, a)
        p["spine_02"] = (p["spine_02"][0] + 18.0 * duck, 0.0, -16.0 * duck)
        return p, d_idle.lerp(d_sit, a) + Vector((0.0, 0.0, -0.08 * duck))

    if name == "car_exit":
        return _eval_clip("car_enter", 1.0 - t)

    if name == "sit_drive":
        p = {
            "pelvis": (-8.0, 0.0, 0.0),
            "spine_01": (6.0, 0.0, 0.0),
            "spine_02": (6.0 + 1.0 * s, 0.0, 0.0),
            "head": (-2.0, 0.0, 3.0 * s),
            "upperarm_l": (-56.0, 24.0, 0.0), "lowerarm_l": (-46.0, 0.0, 0.0),
            "upperarm_r": (-56.0, -24.0, 0.0), "lowerarm_r": (-46.0, 0.0, 0.0),
            "thigh_l": (-84.0, 4.0, 0.0), "calf_l": (82.0, 0.0, 0.0), "foot_l": (12.0, 0.0, 0.0),
            "thigh_r": (-84.0, -4.0, 0.0), "calf_r": (82.0, 0.0, 0.0), "foot_r": (12.0, 0.0, 0.0),
        }
        return p, Vector((0.0, 0.0, -0.44))

    if name == "hit_react":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_01": (-16.0 * bump, 0.0, 12.0 * bump),
            "spine_02": (-18.0 * bump, 0.0, 10.0 * bump),
            "head": (-22.0 * bump, 0.0, 14.0 * bump),
            "upperarm_l": (-24.0 * bump, 20.0, 0.0), "lowerarm_l": (-48.0 * bump - 14.0, 0.0, 0.0),
            "upperarm_r": (-24.0 * bump, -20.0, 0.0), "lowerarm_r": (-48.0 * bump - 14.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.04 * bump, -0.03 * bump))

    if name == "punch":
        # 0..0.35 windup, 0.35..0.60 strike, 0.60..1.0 recover
        if t < 0.35:
            a = t / 0.35
            twist = -24.0 * a
            arm_r = 22.0 * a
            elb_r = 95.0 * a + 15.0
        elif t < 0.60:
            a = (t - 0.35) / 0.25
            twist = -24.0 + 62.0 * a
            arm_r = 22.0 - 110.0 * a
            elb_r = 110.0 - 96.0 * a
        else:
            a = (t - 0.60) / 0.40
            twist = 38.0 * (1.0 - a)
            arm_r = -88.0 * (1.0 - a)
            elb_r = 14.0 + 10.0 * a
        p = _merge(base, {
            "pelvis": (4.0, 0.0, twist * 0.45),
            "spine_02": (8.0, 0.0, twist * 0.65),
            "head": (-4.0, 0.0, -twist * 0.55),
            "upperarm_l": (-48.0, 22.0, 0.0), "lowerarm_l": (-92.0, 0.0, 0.0),
            "upperarm_r": (arm_r, -20.0, 0.0), "lowerarm_r": (-elb_r, 0.0, 0.0),
            "thigh_l": (-18.0, 0.0, 0.0), "calf_l": (22.0, 0.0, 0.0),
            "thigh_r": (14.0, 0.0, 0.0), "calf_r": (18.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.05))

    if name == "work":
        w = math.sin(tau * t * 2.0)
        p = _merge(base, {
            "spine_01": (12.0, 0.0, 0.0),
            "spine_02": (10.0 + 3.0 * w, 0.0, -6.0 * w),
            "head": (12.0, 0.0, 0.0),
            "upperarm_l": (-46.0, 26.0, 0.0), "lowerarm_l": (-64.0, 0.0, 0.0),
            "upperarm_r": (-52.0 - 18.0 * w, -24.0, 0.0), "lowerarm_r": (-66.0 + 24.0 * w, 0.0, 0.0),
            "thigh_l": (-10.0, 0.0, 0.0), "calf_l": (16.0, 0.0, 0.0),
            "thigh_r": (-10.0, 0.0, 0.0), "calf_r": (16.0, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.04))

    if name == "wait_lean":
        p = _merge(base, {
            "pelvis": (-2.0, 2.5, 4.0),
            "spine_02": (2.0 + 1.0 * s, -2.0, -4.0),
            "head": (10.0, 0.0, 4.0 * s),
            "upperarm_l": (-22.0, 30.0, 0.0), "lowerarm_l": (-84.0, 0.0, 0.0),
            "upperarm_r": (-26.0, -30.0, 0.0), "lowerarm_r": (-88.0, 0.0, 0.0),
            "thigh_l": (-6.0, 2.0, 0.0), "calf_l": (12.0, 0.0, 0.0),
        })
        return p, Vector((0.015, 0.0, -0.02))

    if name == "react_flee_look":
        bump = math.sin(math.pi * t)
        p = _merge(base, {
            "spine_02": (-8.0 * bump, 0.0, 26.0 * bump),
            "head": (-6.0 * bump, 0.0, 34.0 * bump),
            "upperarm_l": (-54.0 * bump, 20.0, 0.0), "lowerarm_l": (-76.0 * bump - 14.0, 0.0, 0.0),
            "upperarm_r": (-54.0 * bump, -20.0, 0.0), "lowerarm_r": (-76.0 * bump - 14.0, 0.0, 0.0),
            "thigh_l": (-16.0 * bump, 0.0, 0.0), "calf_l": (32.0 * bump, 0.0, 0.0),
            "thigh_r": (-16.0 * bump, 0.0, 0.0), "calf_r": (32.0 * bump, 0.0, 0.0),
        })
        return p, Vector((0.0, 0.0, -0.08 * bump))

    return base, Vector((0.0, 0.0, 0.0))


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


def generate_all_actions(arm_obj):
    """Create Blender Actions and NLA tracks on arm_obj for all clips in ANIM_CATALOG.
    Returns a dict of foot-slide diagnostics for locomotion clips.
    """
    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    # Clear existing NLA tracks
    while len(arm_obj.animation_data.nla_tracks) > 0:
        arm_obj.animation_data.nla_tracks.remove(arm_obj.animation_data.nla_tracks[0])

    bpy.context.scene.render.fps = FPS
    diagnostics = {}

    for name, duration, loop, speed in ANIM_CATALOG:
        n_frames = max(4, int(round(duration * FPS)))
        action = bpy.data.actions.new(name=name)
        arm_obj.animation_data.action = action

        # Sample evenly across [0, n_frames]
        step = 2 if n_frames >= 24 else 1
        frames = list(range(0, n_frames, step))
        if frames[-1] != n_frames:
            frames.append(n_frames)

        for f in frames:
            t = float(f) / float(n_frames)
            if loop and f == n_frames:
                t = 0.0
            pose, delta = _eval_clip(name, t)
            _apply_pose_dict(arm_obj, pose, delta)
            _keyframe_all(arm_obj, f)

        # Measure foot world Y travel during stance for locomotion clips
        if speed > 0.0 and loop:
            foot_ys = []
            for f in range(0, n_frames + 1):
                bpy.context.scene.frame_set(f)
                bpy.context.view_layer.update()
                pb = arm_obj.pose.bones["foot_l"]
                world_pos = arm_obj.matrix_world @ pb.head
                foot_ys.append(world_pos.y)
            # During stance (0..0.45 of cycle), foot moves backward (+Y) relative to pelvis.
            # Compare foot backward speed to authored forward speed.
            stance_end = max(1, int(0.42 * n_frames))
            dy = foot_ys[stance_end] - foot_ys[0]
            dt = stance_end / float(FPS)
            foot_back_speed = dy / dt if dt > 0 else 0.0
            diagnostics[name] = {
                "authored_speed_mps": speed,
                "measured_stance_foot_speed_mps": round(foot_back_speed, 3),
                "slip_ratio": round(abs(foot_back_speed - speed) / max(0.01, speed), 3),
            }

        # Push action to NLA track so glTF exporter exports every clip cleanly
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 0, action)
        strip.action_frame_start = 0
        strip.action_frame_end = n_frames

    arm_obj.animation_data.action = None
    _reset_pose(arm_obj)
    return diagnostics
