extends RigidBody3D

@export var die_type: int = 6

var has_settled: bool = false
var elapsed_time: float = 0.0
var settle_timer: float = 0.0
var _labels_generated: bool = false

var hit_audio: Node = null
var _hit_cooldown: float = 0.0


func _ready() -> void:
	_ensure_face_labels()
	_setup_hit_audio()
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _setup_hit_audio() -> void:
	hit_audio = _find_audio_player(self)
	if hit_audio:
		return

	var stream: AudioStream = null
	var candidates := [
		"res://sound/dice_hit.mp3",
		"res://sound/dice_hit.wav",
		"res://sound/dice_hit.ogg",
		"res://sound/dice.mp3",
		"res://sound/dice.wav",
		"res://sound/dice.ogg",
		"res://sound/hit.mp3",
		"res://sound/hit.wav",
		"res://sound/hit.ogg"
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			stream = load(p)
			break

	if not stream:
		var dir := DirAccess.open("res://sound")
		if dir:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while fname != "":
				if not dir.current_is_dir() and not fname.ends_with(".import"):
					var low := fname.to_lower()
					if (low.ends_with(".mp3") or low.ends_with(".wav") or low.ends_with(".ogg")) and ("dice" in low or "hit" in low):
						stream = load("res://sound/" + fname)
						break
				fname = dir.get_next()

	if stream:
		var player := AudioStreamPlayer.new()
		player.stream = stream
		add_child(player)
		hit_audio = player


func _find_audio_player(node: Node) -> Node:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
		return node
	for child in node.get_children():
		var found := _find_audio_player(child)
		if found:
			return found
	return null


func _on_body_entered(_body: Node) -> void:
	if freeze or _hit_cooldown > 0.0 or not hit_audio:
		return
	var speed := linear_velocity.length()
	if speed < 0.35 and angular_velocity.length() < 1.2:
		return
	_hit_cooldown = 0.06
	var vol := clampf(speed / 12.0, 0.15, 1.0)
	hit_audio.volume_db = linear_to_db(vol)
	hit_audio.pitch_scale = randf_range(0.88, 1.15)
	hit_audio.play()


func _physics_process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown -= delta

	if has_settled or freeze:
		return

	elapsed_time += delta
	if elapsed_time < 0.35:
		return

	if (linear_velocity.length() < 0.08 and angular_velocity.length() < 0.08) or sleeping:
		settle_timer += delta
	else:
		settle_timer = 0.0

	if settle_timer >= 0.25 or elapsed_time >= 5.0:
		has_settled = true
		var result := _get_top_face_value()
		Events.die_settled.emit(result)


func setup_colors(dice_color: Color, label_color: Color) -> void:
	_ensure_face_labels()
	_apply_colors_recursive(self, dice_color, label_color)


func _ensure_face_labels() -> void:
	if _labels_generated:
		return
	var existing: Array[Label3D] = []
	_collect_labels(self, existing)
	if not existing.is_empty():
		_labels_generated = true
		return

	var mesh_inst := _find_first_mesh(self)
	if not mesh_inst or not mesh_inst.mesh:
		return

	var tris: PackedVector3Array = mesh_inst.mesh.get_faces()
	if tris.size() < 3:
		return

	var aabb := mesh_inst.mesh.get_aabb()
	var mesh_center := aabb.get_center()
	var mesh_size := maxf(maxf(aabb.size.x, aabb.size.y), aabb.size.z)

	var faces: Array[Dictionary] = []
	var i := 0
	while i + 2 < tris.size():
		var v0 := tris[i]
		var v1 := tris[i + 1]
		var v2 := tris[i + 2]
		i += 3

		var cross_v := (v1 - v0).cross(v2 - v0)
		var area := cross_v.length() * 0.5
		if area < 0.00001:
			continue

		var n := cross_v.normalized()
		var tri_center := (v0 + v1 + v2) / 3.0
		if n.dot(tri_center - mesh_center) < 0.0:
			n = -n

		var d := n.dot(tri_center)
		var merged := false
		for f in faces:
			if n.dot(f["normal"]) > 0.96 and absf(d - f["dist"]) < mesh_size * 0.05:
				f["weighted_center"] += tri_center * area
				f["area"] += area
				merged = true
				break

		if not merged:
			faces.append({
				"normal": n,
				"dist": d,
				"weighted_center": tri_center * area,
				"area": area
			})

	if faces.is_empty():
		return

	var size_mult := 0.0046
	if faces.size() >= 18:
		size_mult = 0.0028
	elif faces.size() >= 10:
		size_mult = 0.0036

	for idx in range(faces.size()):
		var f: Dictionary = faces[idx]
		var f_normal: Vector3 = f["normal"].normalized()
		var f_center: Vector3 = f["weighted_center"] / maxf(f["area"], 0.00001)

		var lbl := Label3D.new()
		lbl.name = "FaceLabel_%d" % (idx + 1)
		var num := idx + 1
		if faces.size() >= 10 and (num == 6 or num == 9):
			lbl.text = "%d." % num
		else:
			lbl.text = str(num)

		lbl.font_size = 96
		lbl.outline_size = 12
		lbl.pixel_size = maxf(mesh_size * size_mult, 0.002)
		lbl.shaded = false
		lbl.double_sided = false
		lbl.modulate = Color.BLACK
		lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.35)

		var z_axis := f_normal
		var ref_up := Vector3.UP if absf(z_axis.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
		var x_axis := ref_up.cross(z_axis).normalized()
		var y_axis := z_axis.cross(x_axis).normalized()
		lbl.basis = Basis(x_axis, y_axis, z_axis)
		lbl.position = f_center + f_normal * maxf(mesh_size * 0.012, 0.015)

		mesh_inst.add_child(lbl)

	_labels_generated = true


func _find_first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for child in node.get_children():
		var found := _find_first_mesh(child)
		if found:
			return found
	return null


func _apply_colors_recursive(node: Node, dice_color: Color, label_color: Color) -> void:
	if node is MeshInstance3D:
		var mat = node.get_active_material(0)
		if mat is BaseMaterial3D:
			if not node.has_meta("mat_duped"):
				mat = mat.duplicate()
				node.material_override = mat
				node.set_meta("mat_duped", true)
			mat.albedo_color = dice_color
	elif node is Label3D:
		node.modulate = label_color

	for child in node.get_children():
		_apply_colors_recursive(child, dice_color, label_color)


func _collect_labels(node: Node, out_labels: Array[Label3D]) -> void:
	if node is Label3D:
		out_labels.append(node)
	for child in node.get_children():
		_collect_labels(child, out_labels)


func _get_top_face_value() -> int:
	var labels: Array[Label3D] = []
	_collect_labels(self, labels)
	if labels.is_empty():
		return randi_range(1, max(1, die_type))

	var best_lbl: Label3D = labels[0]
	var best_score: float = -999999.0

	for lbl in labels:
		var normal_up = lbl.global_transform.basis.z.normalized().dot(Vector3.UP)
		var height_bonus = (lbl.global_position.y - global_position.y) * 0.1
		var score = normal_up + height_bonus
		if score > best_score:
			best_score = score
			best_lbl = lbl

	var parsed := int(best_lbl.text.strip_edges().replace(".", ""))
	return parsed if parsed > 0 else randi_range(1, max(1, die_type))
