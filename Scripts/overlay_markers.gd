extends Node

var ov
var current_marker_size: float = 1.0
var current_marker_texture: String = ""

var is_text_mode: bool = false
var current_text_content: String = ""
var current_text_color: Color = Color.WHITE
var current_text_font_size: int = 48

var markers_list: Array[Node3D] = []
var moving_marker: Node3D = null
var moving_marker_start_cell: Vector2 = Vector2.ZERO
var moving_marker_offset: Vector2 = Vector2.ZERO


func setup(overlay_ref) -> void:
	ov = overlay_ref
	Events.marker_size_changed.connect(func(sz): current_marker_size = float(sz))
	Events.marker_texture_changed.connect(func(tex): current_marker_texture = tex)
	Events.markers_loaded.connect(_on_markers_loaded)
	Events.text_marker_mode_changed.connect(_on_text_marker_mode_changed)


func _get_markers_dir() -> String:
	var base_dir = OS.get_executable_path().get_base_dir()
	if OS.has_feature("editor"):
		base_dir = ProjectSettings.globalize_path("res://")
	return base_dir.replace("\\", "/").trim_suffix("/") + "/Markers"


func _to_rel_marker_path(raw_path: String) -> String:
	if raw_path == "":
		return ""
	var norm = raw_path.replace("\\", "/")
	while norm.contains("//"):
		norm = norm.replace("//", "/")
	var root = _get_markers_dir() + "/"
	if norm.begins_with(root):
		return norm.substr(root.length())
	var idx = norm.rfind("/Markers/")
	if idx != -1:
		return norm.substr(idx + "/Markers/".length())
	return norm


func _resolve_marker_path(saved_path: String) -> String:
	if saved_path == "":
		return ""
	var rel = _to_rel_marker_path(saved_path)
	return _get_markers_dir() + "/" + rel


func _on_text_marker_mode_changed(enabled: bool, text_val: String, col: Color, font_sz: int) -> void:
	is_text_mode = enabled
	current_text_content = text_val
	current_text_color = col
	current_text_font_size = font_sz


func handle_key_event(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R and not event.is_echo():
		if moving_marker != null:
			moving_marker.rotation.y -= deg_to_rad(45.0)
			return true
	return false


func handle_pointer_event(event: InputEvent, active_cam: Camera3D) -> void:
	if event is InputEventMouseMotion and moving_marker != null:
		var hit = ov.raycast_to_map(event.position, active_cam)
		if hit != null:
			var m_size = _get_marker_size(moving_marker)
			var snap_cell = ov.world_to_cell_snapped(hit, m_size)
			moving_marker.global_position = _marker_world_pos(moving_marker, snap_cell - moving_marker_offset)
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			return
		var hit = ov.raycast_to_map(event.position, active_cam)
		if hit == null:
			return
		var exact_cell = ov.world_to_exact_cell(hit)

		if event.button_index == MOUSE_BUTTON_LEFT:
			if moving_marker != null:
				var m_size = _get_marker_size(moving_marker)
				var snap_cell = ov.world_to_cell_snapped(hit, m_size)
				_set_marker_cell(moving_marker, snap_cell - moving_marker_offset)
				_reposition_marker(moving_marker)
				moving_marker = null
				_save_state()
			else:
				var m = _get_marker_at(exact_cell)
				if m != null:
					moving_marker = m
					var m_size = _get_marker_size(m)
					moving_marker_start_cell = _get_marker_cell(m)
					moving_marker_offset = ov.world_to_cell_snapped(hit, m_size) - moving_marker_start_cell
				else:
					if is_text_mode:
						var txt = current_text_content.strip_edges()
						if txt != "":
							var spawn_cell = ov.world_to_cell_snapped(hit, 1.0)
							_spawn_text_marker(spawn_cell, txt, current_text_color, current_text_font_size, 0.0)
							_save_state()
					else:
						var spawn_cell = ov.world_to_cell_snapped(hit, current_marker_size)
						_spawn_marker(spawn_cell, current_marker_size, current_marker_texture)
						_save_state()

		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if moving_marker != null:
				_set_marker_cell(moving_marker, moving_marker_start_cell)
				_reposition_marker(moving_marker)
				moving_marker = null
			else:
				var m = _get_marker_at(exact_cell)
				if m != null:
					markers_list.erase(m)
					m.queue_free()
					_save_state()


func reposition_all() -> void:
	for m in markers_list:
		_reposition_marker(m)


func update_color(color: Color) -> void:
	for m in markers_list:
		if m.get_meta("is_text", false):
			continue
		var m_inst = m.find_child("MeshInstance3D", true, false)
		if not m_inst and m.get_child_count() > 0:
			m_inst = m.get_child(0)
		if m_inst and m_inst.material_override:
			var mat = m_inst.material_override as StandardMaterial3D
			if mat:
				mat.albedo_color = color


func _marker_world_pos(m: Node3D, cell: Vector2) -> Vector3:
	var pos = ov.cell_to_world(cell, _get_marker_size(m))
	if m.get_meta("is_text", false):
		pos.y = ov.map_y + 0.008
	return pos


func _set_marker_cell(m: Node3D, c: Vector2) -> void:
	m.set_meta("cell_pos_v2", c)
	if not m.get_meta("is_text", false):
		m.set("cell_pos", c)


func _get_marker_cell(m: Node3D) -> Vector2:
	if m.has_meta("cell_pos_v2"):
		return m.get_meta("cell_pos_v2")
	var v = m.get("cell_pos")
	return v if v is Vector2 else Vector2.ZERO


func _set_marker_size(m: Node3D, s: float) -> void:
	m.set_meta("size_cells_f", s)
	if not m.get_meta("is_text", false):
		m.set("size_cells", s)


func _get_marker_size(m: Node3D) -> float:
	if m.has_meta("size_cells_f"):
		return float(m.get_meta("size_cells_f"))
	return max(0.5, float(m.get("size_cells")))


func _get_marker_at(exact_cell: Vector2) -> Node3D:
	var best_m: Node3D = null
	var best_s: float = 999999.0
	for m in markers_list:
		var c = _get_marker_cell(m)
		var s = _get_marker_size(m)
		if exact_cell.x >= c.x and exact_cell.x < c.x + s and exact_cell.y >= c.y and exact_cell.y < c.y + s:
			if s <= best_s:
				best_s = s
				best_m = m
	return best_m


func _save_state() -> void:
	var data = []
	for m in markers_list:
		var c = _get_marker_cell(m)
		if m.get_meta("is_text", false):
			data.append({
				"type": "text",
				"x": c.x,
				"y": c.y,
				"text": m.get_meta("label_text", ""),
				"color": m.get_meta("label_color", Color.WHITE),
				"font_size": int(m.get_meta("label_font_size", 48)),
				"rot": m.rotation.y
			})
		else:
			data.append({
				"type": "image",
				"x": c.x,
				"y": c.y,
				"size": _get_marker_size(m),
				"texture": _to_rel_marker_path(m.get_meta("tex_path", "")),
				"rot": m.rotation.y
			})
	Events.markers_state_saved.emit(data)


func _spawn_text_marker(cell: Vector2, text_val: String, col: Color, font_sz: int, rot_y: float = 0.0) -> void:
	var holder := Node3D.new()
	holder.set_meta("is_text", true)
	holder.set_meta("label_text", text_val)
	holder.set_meta("label_color", col)
	holder.set_meta("label_font_size", font_sz)
	holder.rotation.y = rot_y

	var lbl := Label3D.new()
	lbl.name = "TextLabel3D"
	lbl.text = text_val
	lbl.font_size = font_sz
	lbl.outline_size = max(8, int(font_sz * 0.22))
	lbl.modulate = col
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.95)
	lbl.pixel_size = max(ov.grid_size * 0.011, 0.005)
	lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	lbl.render_priority = 2
	lbl.outline_render_priority = 1
	lbl.shaded = false
	holder.add_child(lbl)

	ov.sub_viewport.add_child(holder)
	_set_marker_cell(holder, cell)
	_set_marker_size(holder, 1.0)
	markers_list.append(holder)
	_reposition_marker(holder)


func _spawn_marker(cell: Vector2, size: float, tex_path: String, rot_y: float = 0.0) -> void:
	if not ov.marker_scene:
		return
	var m = ov.marker_scene.instantiate()
	ov.sub_viewport.add_child(m)
	_set_marker_cell(m, cell)
	_set_marker_size(m, size)
	m.set_meta("is_text", false)
	var rel_path = _to_rel_marker_path(tex_path)
	var abs_path = _resolve_marker_path(tex_path)
	m.set_meta("tex_path", rel_path)
	m.rotation.y = rot_y

	var m_inst = m.find_child("MeshInstance3D", true, false)
	if not m_inst and m.get_child_count() > 0:
		m_inst = m.get_child(0)
	if m_inst and m_inst is MeshInstance3D:
		m_inst.mesh = m_inst.mesh.duplicate()
		m_inst.mesh.size = Vector2(ov.grid_size * size, ov.grid_size * size)
		if abs_path != "":
			var img = Image.new()
			if img.load(abs_path) == OK:
				var mat = StandardMaterial3D.new()
				mat.albedo_texture = ImageTexture.create_from_image(img)
				mat.albedo_color = ov.current_map_color
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.render_priority = -1
				m_inst.material_override = mat

	markers_list.append(m)
	_reposition_marker(m)


func _reposition_marker(m: Node3D) -> void:
	var m_size = _get_marker_size(m)
	m.global_position = _marker_world_pos(m, _get_marker_cell(m))
	if m.get_meta("is_text", false):
		var lbl = m.get_node_or_null("TextLabel3D") as Label3D
		if lbl:
			lbl.pixel_size = max(ov.grid_size * 0.011, 0.005)
		return

	var m_inst = m.find_child("MeshInstance3D", true, false)
	if not m_inst and m.get_child_count() > 0:
		m_inst = m.get_child(0)
	if m_inst and m_inst.mesh:
		m_inst.mesh.size = Vector2(ov.grid_size * m_size, ov.grid_size * m_size)


func _on_markers_loaded(data: Array) -> void:
	for m in markers_list:
		m.queue_free()
	markers_list.clear()
	moving_marker = null
	for item in data:
		if item.get("type", "image") == "text":
			_spawn_text_marker(
				Vector2(float(item["x"]), float(item["y"])),
				str(item.get("text", "")),
				item.get("color", Color.WHITE),
				int(item.get("font_size", 48)),
				float(item.get("rot", 0.0))
			)
		else:
			_spawn_marker(
				Vector2(float(item["x"]), float(item["y"])),
				float(item["size"]),
				item.get("texture", ""),
				float(item.get("rot", 0.0))
			)
