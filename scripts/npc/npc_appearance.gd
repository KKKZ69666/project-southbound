class_name NPCAppearance
extends RefCounted
## Configures NPC mesh variant visibility (hair, outfit, shoes), realistic material tints,
## and subtle height variation on MPFB2 multi-variant NPC GLBs.

const MODEL_PATHS := {
	"male_avg": "res://assets/characters/npc/npc_male_avg.glb",
	"male_heavy": "res://assets/characters/npc/npc_male_heavy.glb",
	"female_avg": "res://assets/characters/npc/npc_female_avg.glb",
}

const ROLE_PRESETS := {
	"civilian": {
		"outfits_m": ["outfit_casual01", "outfit_casual03", "outfit_casual06"],
		"outfits_f": ["outfit_casual01", "outfit_casual02", "outfit_sport01"],
		"tints": [Color(0.95, 0.92, 0.88), Color(0.75, 0.86, 0.96), Color(0.94, 0.82, 0.72), Color(0.80, 0.92, 0.82), Color(0.92, 0.78, 0.82)],
	},
	"shopkeeper": {
		"outfits_m": ["outfit_casual03", "outfit_casual01"],
		"outfits_f": ["outfit_elegant01", "outfit_casual01"],
		"tints": [Color(0.96, 0.86, 0.72), Color(0.84, 0.94, 0.80)],
	},
	"mechanic": {
		"outfits_m": ["outfit_work"],
		"outfits_f": ["outfit_sport01"],
		"tints": [Color(0.72, 0.80, 0.95), Color(0.82, 0.82, 0.78)],
	},
	"security": {
		"outfits_m": ["outfit_casual01"],
		"outfits_f": ["outfit_elegant01"],
		"tints": [Color(0.55, 0.62, 0.76)],
	},
	"driver": {
		"outfits_m": ["outfit_casual06", "outfit_casual01"],
		"outfits_f": ["outfit_casual02"],
		"tints": [Color(0.85, 0.88, 0.92), Color(0.90, 0.84, 0.72)],
	},
	"mission_contact": {
		"outfits_m": ["outfit_elegant", "outfit_casual01"],
		"outfits_f": ["outfit_elegant01"],
		"tints": [Color(0.92, 0.88, 0.82)],
	},
	"worker": {
		"outfits_m": ["outfit_work", "outfit_casual06"],
		"outfits_f": ["outfit_sport01"],
		"tints": [Color(0.98, 0.80, 0.45), Color(0.92, 0.72, 0.42)],
	},
	"resident": {
		"outfits_m": ["outfit_casual06", "outfit_casual03"],
		"outfits_f": ["outfit_casual01", "outfit_casual02"],
		"tints": [Color(0.94, 0.90, 0.84), Color(0.82, 0.90, 0.94), Color(0.92, 0.82, 0.76)],
	},
}

static func apply_variation(model_root: Node3D, body_type: String, role: String, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var is_female := body_type == "female_avg"
	var preset: Dictionary = ROLE_PRESETS.get(role, ROLE_PRESETS["civilian"])
	var allowed_outfits: Array = preset["outfits_f"] if is_female else preset["outfits_m"]
	var tints: Array = preset["tints"]
	var chosen_tint: Color = tints[rng.randi() % tints.size()]

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)

	var hairs: Array[MeshInstance3D] = []
	var outfits: Array[MeshInstance3D] = []
	var shoes: Array[MeshInstance3D] = []

	for m in meshes:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var n := m.name.to_lower()
		if n.begins_with("hair_"):
			hairs.append(m)
		elif n.begins_with("outfit_"):
			outfits.append(m)
		elif n.begins_with("shoes_"):
			shoes.append(m)

	# Pick exactly 1 hair
	if hairs.size() > 0:
		var h_idx := rng.randi() % hairs.size()
		for i in range(hairs.size()):
			hairs[i].visible = (i == h_idx)

	# Pick exactly 1 role-appropriate outfit
	var matching_outfits: Array[MeshInstance3D] = []
	for o in outfits:
		for allowed in allowed_outfits:
			if o.name.to_lower() == String(allowed).to_lower():
				matching_outfits.append(o)
				break
	if matching_outfits.is_empty():
		matching_outfits = outfits
	var chosen_outfit: MeshInstance3D = matching_outfits[rng.randi() % matching_outfits.size()] if matching_outfits.size() > 0 else null
	for o in outfits:
		o.visible = (o == chosen_outfit)
		if o == chosen_outfit and o.mesh:
			# Apply subtle tint via duplicated surface override material
			var base_mat := o.get_active_material(0)
			if base_mat is StandardMaterial3D:
				var dup := base_mat.duplicate() as StandardMaterial3D
				dup.albedo_color = dup.albedo_color * chosen_tint
				o.set_surface_override_material(0, dup)

	# Pick exactly 1 shoe pair
	if shoes.size() > 0:
		var s_idx := rng.randi() % shoes.size()
		for i in range(shoes.size()):
			shoes[i].visible = (i == s_idx)

	# Subtle realistic height scale variation
	var height_scale := rng.randf_range(0.96, 1.04)
	model_root.scale = Vector3(height_scale, height_scale, height_scale)

static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)
