class_name PostFXController
extends CanvasLayer
## Stage 2.2 Post-Processing Overlay Controller for MILESTONE 87.
## Drives subtle velocity-based camera motion blur (disabled on LOW, zero blur when camera is still).

var blur_rect: ColorRect
var blur_mat: ShaderMaterial
var enabled_by_preset: bool = true
var max_strength: float = 0.008

var _last_cam_basis: Basis = Basis.IDENTITY
var _has_prev: bool = false
var _cur_strength: float = 0.0

func _ready() -> void:
	layer = 5 # Below MobileHUD (layer 10) so HUD stays 100% razor sharp!
	blur_rect = ColorRect.new()
	blur_rect.name = "VelocityMotionBlur"
	blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_rect.color = Color(0, 0, 0, 0)

	blur_mat = ShaderMaterial.new()
	blur_mat.shader = load("res://scripts/environment/motion_blur.gdshader")
	blur_mat.set_shader_parameter("blur_strength", 0.0)
	blur_rect.material = blur_mat
	add_child(blur_rect)

func set_quality(preset: String) -> void:
	match preset.to_lower():
		"low":
			enabled_by_preset = false
			max_strength = 0.0
			blur_rect.visible = false
		"medium":
			enabled_by_preset = true
			max_strength = 0.005
			blur_rect.visible = true
		"high":
			enabled_by_preset = true
			max_strength = 0.008
			blur_rect.visible = true
		"ultra":
			enabled_by_preset = true
			max_strength = 0.011
			blur_rect.visible = true

func _process(delta: float) -> void:
	if not enabled_by_preset or not blur_mat or delta <= 0.0001:
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var cur_basis := cam.global_transform.basis
	if not _has_prev:
		_last_cam_basis = cur_basis
		_has_prev = true
		return

	# Measure angular turn velocity (radians/sec)
	var prev_fwd := -_last_cam_basis.z
	var cur_fwd := -cur_basis.z
	var diff := cur_fwd - prev_fwd
	var ang_speed := diff.length() / delta
	_last_cam_basis = cur_basis

	var target := 0.0
	if ang_speed > 0.75:
		target = clampf((ang_speed - 0.75) * 0.004, 0.0, max_strength)
		var local_right := diff.dot(cur_basis.x)
		var local_up := diff.dot(cur_basis.y)
		var d2 := Vector2(local_right, -local_up)
		if d2.length() > 0.0001:
			blur_mat.set_shader_parameter("blur_dir", d2.normalized())

	_cur_strength = lerpf(_cur_strength, target, minf(1.0, delta * 14.0))
	blur_mat.set_shader_parameter("blur_strength", _cur_strength if _cur_strength > 0.0003 else 0.0)
