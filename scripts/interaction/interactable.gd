class_name Interactable
extends Node3D
## Base reusable contextual interaction target for MILESTONE 87.
## Add to group "interactables" automatically on _ready().

@export var interact_id: String = ""
@export var display_name: String = "Object"
@export var action_verb: String = "Interact"
@export var interact_type: String = "inspect" # talk, inspect, door, vehicle, shop, pickup, activate
@export var interaction_radius: float = 2.6
@export var is_enabled: bool = true
@export var show_marker: bool = false
@export var marker_offset: Vector3 = Vector3(0.0, 1.8, 0.0)

var _marker_mesh: MeshInstance3D
var _pulse_time: float = 0.0

func _ready() -> void:
	add_to_group("interactables")
	if show_marker:
		_create_marker()

func _process(delta: float) -> void:
	if _marker_mesh and _marker_mesh.visible:
		_pulse_time += delta * 2.6
		_marker_mesh.position.y = marker_offset.y + sin(_pulse_time) * 0.08
		_marker_mesh.rotation.y += delta * 1.4

func _create_marker() -> void:
	_marker_mesh = MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.24, 0.30, 0.24)
	_marker_mesh.mesh = prism
	_marker_mesh.rotation_degrees.x = 180.0
	_marker_mesh.position = marker_offset
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.28)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.18)
	mat.emission_energy_multiplier = 1.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker_mesh.material_override = mat
	add_child(_marker_mesh)

func set_marker_visible(vis: bool) -> void:
	if _marker_mesh:
		_marker_mesh.visible = vis and is_enabled

func get_interaction_point() -> Vector3:
	return global_position

func get_prompt_text() -> String:
	return "%s %s" % [action_verb, display_name]

func can_interact(player: Node3D) -> bool:
	if not is_enabled or not is_inside_tree() or not visible:
		return false
	var dist := player.global_position.distance_to(get_interaction_point())
	return dist <= interaction_radius

func execute(_player: Node3D) -> void:
	pass
