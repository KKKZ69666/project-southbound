class_name PickupInteractable
extends Interactable
## World pickup (Jamu Health Drink, Kopi Stamina, Collectible Cassette, Cash) with bobbing animation.

@export var item_id: String = "jamu_tonic"
@export var heal_amount: float = 0.0
@export var stamina_amount: float = 0.0

var visual_root: Node3D
var _bob_t: float = 0.0
var _base_y: float = 0.0

func _ready() -> void:
	interact_type = "pickup"
	action_verb = "Pick Up"
	interaction_radius = 2.2
	show_marker = true
	marker_offset = Vector3(0.0, 0.95, 0.0)
	super._ready()
	if visual_root:
		_base_y = visual_root.position.y

func _process(delta: float) -> void:
	super._process(delta)
	if visual_root and is_enabled:
		_bob_t += delta * 2.4
		visual_root.position.y = _base_y + sin(_bob_t) * 0.06
		visual_root.rotation.y += delta * 1.5

func execute(player: Node3D) -> void:
	if not is_enabled:
		return
	is_enabled = false
	visible = false
	set_marker_visible(false)
	if player.has_method("play_action_animation"):
		player.play_action_animation("pickup")
	if heal_amount > 0.0 and player.has_method("heal"):
		player.heal(heal_amount)
	if stamina_amount > 0.0 and player.has_method("restore_stamina"):
		player.restore_stamina(stamina_amount)
	GameEvents.item_picked_up.emit(item_id, display_name)
	var extra := ""
	if heal_amount > 0.0:
		extra = " (+%d HP)" % int(heal_amount)
	elif stamina_amount > 0.0:
		extra = " (+%d Stamina)" % int(stamina_amount)
	GameEvents.notification_requested.emit("Picked up %s%s" % [display_name, extra], 2.5)
