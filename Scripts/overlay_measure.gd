extends Node

var ov
var shockwave_shader: Shader
var measure_line_shader: Shader
var radius_shockwave_shader: Shader

var ping_ring_color: Color = Color(1.0, 0.95, 0.8, 1.0)
var ping_trail_color: Color = Color(1.0, 0.45, 0.1, 1.0)
var ping_intensity: float = 3.0
var ping_size_cells: float = 4.5
var line_color: Color = Color(0.2, 0.9, 1.0, 0.95)

var measure_line_mesh: MeshInstance3D
var measure_line_mat: ShaderMaterial
var measure_line_label: Label3D
var measure_line_active: bool = false
var is_dragging_measure_line: bool = false
var measure_line_start_cell: Vector2 = Vector2.ZERO
var measure_line_end_cell: Vector2 = Vector2.ZERO

var measure_radius_mesh: MeshInstance3D
var measure_radius_mat: ShaderMaterial
var measure_radius_label: Label3D
var measure_radius_active: bool = false
var is_dragging_measure_radius: bool = false
var measure_radius_center_cell: Vector2 = Vector2.ZERO
var measure_radius_end_cell: Vector2 = Vector2.ZERO


func setup(overlay_ref) -> void:
	ov = overlay_ref
	line_color = ov.measure_line_color
	_build_tools()
	Events.ping_settings_changed.connect(_on_ping_settings_changed)
	Events.measure_line_color_changed.connect(_on_measure_line_color_changed)


func _on_ping_settings_changed(ring_col: Color, trail_col: Color, intensity: float, size_cells: float) -> void:
	ping_ring_color = ring_col
	ping_trail_color = trail_col
	ping_intensity = intensity
	ping_size_cells = size_cells
	if measure_radius_mat:
		measure_radius_mat.set_shader_parameter("ring_color", ping_ring_color)
		measure_radius_mat.set_shader_parameter("trail_color", ping_trail_color)
		measure_radius_mat.set_shader_parameter("intensity", maxf(ping_intensity * 0.75, 0.8))


func _on_measure_line_color_changed(col: Color) -> void:
	line_color = col
	if measure_line_mat:
		measure_line_mat.set_shader_parameter("line_color", line_color)


func tick() -> void:
	if (measure_line_active or measure_radius_active) and not Input.is_key_pressed(KEY_SHIFT):
		clear()


func handle_key_event(event: InputEvent) -> bool:
	if event is InputEventKey and not event.pressed and event.keycode == KEY_SHIFT:
		clear()
		return true
	return false


func handle_pointer_event(event: InputEvent, active_cam: Camera3D) -> bool:
	if not ov.is_map_enabled:
		return false

	# Указка / Пинг (Alt + ЛКМ)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.alt_pressed:
		var ping_hit = ov.raycast_to_map(event.position, active_cam)
		if ping_hit != null:
			_spawn_ping(ping_hit)
		return true

	# Линейка (Shift + ЛКМ) и Радиус (Shift + ПКМ)
	if event is InputEventMouseButton:
		if event.pressed and event.shift_pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				var hit_m = ov.raycast_to_map(event.position, active_cam)
				if hit_m != null:
					var cell_m = ov.world_to_cell_snapped(hit_m, 1.0)
					measure_line_start_cell = cell_m
					measure_line_end_cell = cell_m
					measure_line_active = true
					is_dragging_measure_line = true
					_update_line_visual()
				return true
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				var hit_m = ov.raycast_to_map(event.position, active_cam)
				if hit_m != null:
					var cell_m = ov.world_to_cell_snapped(hit_m, 1.0)
					measure_radius_center_cell = cell_m
					measure_radius_end_cell = cell_m
					measure_radius_active = true
					is_dragging_measure_radius = true
					_update_radius_visual()
				return true
		elif not event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT and is_dragging_measure_line:
				is_dragging_measure_line = false
				return true
			elif event.button_index == MOUSE_BUTTON_RIGHT and is_dragging_measure_radius:
				is_dragging_measure_radius = false
				return true

	if event is InputEventMouseMotion and (is_dragging_measure_line or is_dragging_measure_radius):
		if not event.shift_pressed:
			clear()
			return true
		var hit_m = ov.raycast_to_map(event.position, active_cam)
		if hit_m != null:
			var cell_m = ov.world_to_cell_snapped(hit_m, 1.0)
			if is_dragging_measure_line and cell_m != measure_line_end_cell:
				measure_line_end_cell = cell_m
				_update_line_visual()
			if is_dragging_measure_radius and cell_m != measure_radius_end_cell:
				measure_radius_end_cell = cell_m
				_update_radius_visual()
		return true

	return false


func clear() -> void:
	measure_line_active = false
	is_dragging_measure_line = false
	measure_radius_active = false
	is_dragging_measure_radius = false
	if measure_line_mesh: measure_line_mesh.visible = false
	if measure_line_label: measure_line_label.visible = false
	if measure_radius_mesh: measure_radius_mesh.visible = false
	if measure_radius_label: measure_radius_label.visible = false


func _spawn_ping(world_pos: Vector3) -> void:
	var ping_mesh = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	var sz = max(ov.grid_size * ping_size_cells, 1.5)
	pm.size = Vector2(sz, sz)
	ping_mesh.mesh = pm
	ping_mesh.layers = 1
	ping_mesh.position = Vector3(world_pos.x, ov.map_y + 0.52, world_pos.z)

	var mat = ShaderMaterial.new()
	mat.shader = shockwave_shader
	mat.render_priority = 12
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("ring_color", ping_ring_color)
	mat.set_shader_parameter("trail_color", ping_trail_color)
	mat.set_shader_parameter("intensity", ping_intensity)
	mat.set_shader_parameter("seed", randf_range(0.0, 100.0))
	ping_mesh.material_override = mat
	ov.sub_viewport.add_child(ping_mesh)

	var tw = create_tween()
	tw.tween_method(func(v):
		if is_instance_valid(mat):
			mat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ping_mesh.queue_free)


func _build_tools() -> void:
	shockwave_shader = Shader.new()
	shockwave_shader.code = """
	shader_type spatial;
	render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

	uniform float progress : hint_range(0.0, 1.0) = 0.3;
	uniform float thickness : hint_range(0.01, 0.4) = 0.12;
	uniform float trail : hint_range(0.0, 1.0) = 0.5;
	uniform float streaks : hint_range(0.0, 1.0) = 0.6;
	uniform float streak_count : hint_range(8.0, 120.0) = 48.0;
	uniform float seed : hint_range(0.0, 100.0) = 0.0;

	uniform vec4 ring_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
	uniform vec4 trail_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
	uniform float intensity : hint_range(0.0, 8.0) = 3.0;

	float sw_hash(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * 0.1031);
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.x + p3.y) * p3.z);
	}

	float sw_noise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		f = f * f * (3.0 - 2.0 * f);
		return mix(mix(sw_hash(i), sw_hash(i + vec2(1.0, 0.0)), f.x),
				mix(sw_hash(i + vec2(0.0, 1.0)), sw_hash(i + vec2(1.0, 1.0)), f.x), f.y);
	}

	void fragment() {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float a = atan(p.y, p.x);
		float e = 1.0 - pow(1.0 - progress, 2.6);
		float rr = e * 0.96;
		float th = thickness * (1.0 - 0.8 * progress) + 0.004;
		float d = r - rr;
		float ang = a * 3.0 + seed;
		float wob = (sw_noise(vec2(ang * 2.0, progress * 3.0 + seed)) - 0.5) * 0.05 * (0.3 + progress);
		d += wob;
		float ringcore = exp(-pow(d / th, 2.0));
		float behind = d < 0.0 ? exp(d / (0.05 + trail * 0.35)) : 0.0;
		behind *= smoothstep(0.0, 0.1, r);
		float cell = floor((a / 6.2832 + 0.5) * streak_count);
		float sr = sw_hash(vec2(cell, seed));
		float len = (0.06 + sr * 0.3) * streaks;
		float st = (d < 0.0 && d > -len) ? (1.0 + d / len) : 0.0;
		st *= step(0.45, sr) * (0.5 + 0.5 * sw_hash(vec2(cell, 9.0))) * streaks;
		float fade = (1.0 - progress * progress) * smoothstep(1.0, 0.8, r);
		vec3 c = ring_color.rgb * ringcore + trail_color.rgb * (behind * 0.7 + st * 0.9);
		float alpha = clamp(ringcore + behind * 0.7 + st, 0.0, 1.0) * fade;
		if (alpha < 0.01) discard;
		ALBEDO = c * intensity * fade;
		ALPHA = alpha;
	}
	"""

	radius_shockwave_shader = Shader.new()
	radius_shockwave_shader.code = """
	shader_type spatial;
	render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

	uniform float thickness : hint_range(0.01, 0.4) = 0.09;
	uniform float trail : hint_range(0.0, 1.0) = 0.45;
	uniform float streaks : hint_range(0.0, 1.0) = 0.55;
	uniform float streak_count : hint_range(8.0, 120.0) = 48.0;
	uniform float seed : hint_range(0.0, 100.0) = 12.0;

	uniform vec4 ring_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
	uniform vec4 trail_color : source_color = vec4(1.0, 0.45, 0.1, 1.0);
	uniform float intensity : hint_range(0.0, 8.0) = 2.0;

	float sw_hash(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * 0.1031);
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.x + p3.y) * p3.z);
	}

	float sw_noise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		f = f * f * (3.0 - 2.0 * f);
		return mix(mix(sw_hash(i), sw_hash(i + vec2(1.0, 0.0)), f.x),
				mix(sw_hash(i + vec2(0.0, 1.0)), sw_hash(i + vec2(1.0, 1.0)), f.x), f.y);
	}

	void fragment() {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		if (r > 1.0) discard;
		float a = atan(p.y, p.x);

		float prog = fract(TIME * 0.72);
		float e = 1.0 - pow(1.0 - prog, 2.4);
		float rr = e * 0.96;
		float th = thickness * (1.0 - 0.75 * prog) + 0.005;
		float d = r - rr;
		float ang = a * 3.0 + seed;
		float wob = (sw_noise(vec2(ang * 2.0, prog * 3.0 + seed)) - 0.5) * 0.045 * (0.3 + prog);
		d += wob;

		float ringcore = exp(-pow(d / th, 2.0));
		float behind = d < 0.0 ? exp(d / (0.05 + trail * 0.32)) : 0.0;
		behind *= smoothstep(0.0, 0.08, r);
		float cell = floor((a / 6.2832 + 0.5) * streak_count);
		float sr = sw_hash(vec2(cell, seed));
		float len = (0.06 + sr * 0.28) * streaks;
		float st = (d < 0.0 && d > -len) ? (1.0 + d / len) : 0.0;
		st *= step(0.45, sr) * (0.5 + 0.5 * sw_hash(vec2(cell, 9.0))) * streaks;
		float wave_fade = (1.0 - prog * prog) * smoothstep(1.0, 0.85, r);

		float outer_rim = exp(-pow((r - 0.965) / 0.018, 2.0)) * 0.85;
		float center_dot = smoothstep(0.055, 0.02, r) * 0.75;

		vec3 wave_c = (ring_color.rgb * ringcore + trail_color.rgb * (behind * 0.65 + st * 0.85)) * wave_fade;
		vec3 rim_c = mix(trail_color.rgb, ring_color.rgb, 0.65) * (outer_rim + center_dot);
		float alpha = clamp((ringcore + behind * 0.65 + st) * wave_fade + outer_rim + center_dot, 0.0, 1.0);
		if (alpha < 0.01) discard;

		ALBEDO = (wave_c + rim_c) * intensity;
		ALPHA = alpha;
	}
	"""

	measure_line_shader = Shader.new()
	measure_line_shader.code = """
	shader_type spatial;
	render_mode blend_add, depth_draw_never, depth_test_disabled, unshaded, shadows_disabled, cull_disabled;
	uniform vec4 line_color : source_color = vec4(0.2, 0.9, 1.0, 0.95);
	uniform vec2 plane_size = vec2(1.0, 0.6);
	uniform float cell_size = 1.0;

	void fragment() {
		vec2 p = (UV - 0.5) * plane_size;
		float half_w = plane_size.y * 0.5;
		float half_len = max(0.0, (plane_size.x - plane_size.y) * 0.5);

		vec2 q = vec2(max(abs(p.x) - half_len, 0.0), p.y);
		float d_seg = length(q);
		if (d_seg > half_w) discard;

		float core = exp(-pow(d_seg / max(half_w * 0.18, 0.01), 2.0));
		float halo = exp(-pow(d_seg / max(half_w * 0.58, 0.01), 2.0)) * 0.55;

		float along = p.x + half_len;
		float chevron_coord = (along - abs(p.y) * 1.15) / max(cell_size * 0.55, 0.15) - TIME * 2.8;
		float chev_wave = smoothstep(0.58, 0.92, sin(chevron_coord * 6.2831853) * 0.5 + 0.5);
		float in_span = step(abs(p.x), half_len);
		float chev_mask = smoothstep(half_w * 0.72, half_w * 0.2, abs(p.y)) * in_span;
		float chev = chev_wave * chev_mask * 0.85;

		float d_start = length(p - vec2(-half_len, 0.0));
		float d_end = length(p - vec2(half_len, 0.0));
		float node_r = half_w * 0.58;
		float nodes = (exp(-pow((d_start - node_r * 0.7) / (node_r * 0.22), 2.0)) +
					   exp(-pow((d_end - node_r * 0.7) / (node_r * 0.22), 2.0))) * 0.95 +
					  (smoothstep(node_r * 0.4, 0.0, d_start) + smoothstep(node_r * 0.4, 0.0, d_end)) * 0.85;

		float energy = core * 1.25 + halo + chev + nodes;
		float alpha = clamp(energy * line_color.a, 0.0, 1.0);
		if (alpha < 0.01) discard;

		vec3 col = mix(line_color.rgb, vec3(1.0), clamp(core * 0.65 + nodes * 0.45, 0.0, 1.0));
		ALBEDO = col * 1.65;
		ALPHA = alpha;
	}
	"""

	measure_line_mesh = MeshInstance3D.new()
	measure_line_mesh.mesh = PlaneMesh.new()
	measure_line_mesh.layers = 1
	measure_line_mat = ShaderMaterial.new()
	measure_line_mat.shader = measure_line_shader
	measure_line_mat.render_priority = 11
	measure_line_mat.set_shader_parameter("line_color", line_color)
	measure_line_mesh.material_override = measure_line_mat
	measure_line_mesh.visible = false
	ov.sub_viewport.add_child(measure_line_mesh)

	measure_line_label = _create_label()
	ov.sub_viewport.add_child(measure_line_label)

	measure_radius_mesh = MeshInstance3D.new()
	measure_radius_mesh.mesh = PlaneMesh.new()
	measure_radius_mesh.layers = 1
	measure_radius_mat = ShaderMaterial.new()
	measure_radius_mat.shader = radius_shockwave_shader
	measure_radius_mat.render_priority = 10
	measure_radius_mat.set_shader_parameter("ring_color", ping_ring_color)
	measure_radius_mat.set_shader_parameter("trail_color", ping_trail_color)
	measure_radius_mat.set_shader_parameter("intensity", maxf(ping_intensity * 0.75, 0.8))
	measure_radius_mesh.material_override = measure_radius_mat
	measure_radius_mesh.visible = false
	ov.sub_viewport.add_child(measure_radius_mesh)

	measure_radius_label = _create_label()
	ov.sub_viewport.add_child(measure_radius_label)


func _create_label() -> Label3D:
	var lbl = Label3D.new()
	lbl.layers = 1
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.fixed_size = true
	lbl.pixel_size = 0.001
	lbl.font_size = 34
	lbl.outline_size = 10
	lbl.modulate = Color.WHITE
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.95)
	lbl.render_priority = 15
	lbl.outline_render_priority = 14
	lbl.visible = false
	return lbl


func _calc_5105_cells(a: Vector2, b: Vector2) -> int:
	var dx = int(abs(round(b.x - a.x)))
	var dy = int(abs(round(b.y - a.y)))
	var diag = min(dx, dy)
	var straight = max(dx, dy) - diag
	return straight + diag + int(floor(float(diag) * 0.5))


func _format_cells(cells: int, prefix: String = "") -> String:
	if ov.measure_show_feet:
		return "%s%d кл. (%d фт.)" % [prefix, cells, cells * 5]
	return "%s%d кл." % [prefix, cells]


func _position_segment(mesh_node: MeshInstance3D, mat: ShaderMaterial, start_w: Vector3, end_w: Vector3) -> void:
	var diff = Vector2(end_w.x - start_w.x, end_w.z - start_w.z)
	var dist = diff.length()
	var thick = max(ov.grid_size * 0.55, 0.35)
	var p_size = Vector2(dist + thick, thick)

	(mesh_node.mesh as PlaneMesh).size = p_size
	mat.set_shader_parameter("plane_size", p_size)
	mat.set_shader_parameter("cell_size", max(ov.grid_size, 0.1))

	var mid = (start_w + end_w) * 0.5
	mesh_node.position = Vector3(mid.x, ov.map_y + 0.54, mid.z)
	mesh_node.rotation = Vector3(0.0, atan2(-diff.y, diff.x) if dist > 0.001 else 0.0, 0.0)
	mesh_node.visible = true


func _update_line_visual() -> void:
	if not measure_line_mesh:
		return
	var start_w = ov.cell_to_world(measure_line_start_cell, 1.0)
	var end_w = ov.cell_to_world(measure_line_end_cell, 1.0)
	var cells = _calc_5105_cells(measure_line_start_cell, measure_line_end_cell)

	measure_line_mat.set_shader_parameter("line_color", line_color)
	_position_segment(measure_line_mesh, measure_line_mat, start_w, end_w)

	if measure_line_label:
		measure_line_label.text = _format_cells(cells)
		measure_line_label.position = Vector3(end_w.x, ov.map_y + 0.62, end_w.z - ov.grid_size * 0.35)
		measure_line_label.visible = true


func _update_radius_visual() -> void:
	if not measure_radius_mesh:
		return
	var center_w = ov.cell_to_world(measure_radius_center_cell, 1.0)
	var end_w = ov.cell_to_world(measure_radius_end_cell, 1.0)
	var cells = _calc_5105_cells(measure_radius_center_cell, measure_radius_end_cell)

	var radius_world = max(float(cells), 0.5) * ov.grid_size
	var diam = radius_world * 2.0
	(measure_radius_mesh.mesh as PlaneMesh).size = Vector2(diam, diam)
	measure_radius_mesh.position = Vector3(center_w.x, ov.map_y + 0.53, center_w.z)
	measure_radius_mesh.visible = true

	if measure_radius_label:
		measure_radius_label.text = _format_cells(cells, "R: ")
		measure_radius_label.position = Vector3(end_w.x, ov.map_y + 0.62, end_w.z - ov.grid_size * 0.35)
		measure_radius_label.visible = true
