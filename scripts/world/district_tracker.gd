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
	return TerrainSampler.get_district_name(p.x, p.z)
