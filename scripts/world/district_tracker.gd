class_name DistrictTracker
extends Node
## Tracks RyuDX's current Simpang 87 district and notifies the HUD on transitions.

var player: Node3D
var current_district: String = ""
var _timer: float = 0.0

func _process(delta: float) -> void:
	if not player or not is_instance_valid(player):
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25

	var p := player.global_position
	var d := _classify_district(p)
	if d != current_district:
		current_district = d
		GameEvents.district_changed.emit(d)

func _classify_district(p: Vector3) -> String:
	if Vector2(p.x, p.z).length() < 15.0:
		return "Bundaran Simpang 87"
	if p.x < 0.0 and p.z < 0.0:
		return "Kampung Melati"
	if p.x < 0.0 and p.z >= 0.0:
		return "Pasar & Ruko Selatan"
	if p.x >= 0.0 and p.z >= 0.0:
		return "Bengkel Jaya & Selatan"
	return "Taman Kota & Kantor Timur"
