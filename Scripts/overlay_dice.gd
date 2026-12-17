extends Node

const MAX_DICE_PER_ROW: int = 5

var ov
var dice_scenes: Dictionary = {}
var active_dice: Array[RigidBody3D] = []
var rolled_values: Array[int] = []
var dice_waiting_count: int = 0
var flat_modifier: int = 0
var has_advantage: bool = false
var current_dice_color: Color = Color.WHITE
var current_label_color: Color = Color.BLACK
var current_dice_metallic: float = 0.0
var current_dice_roughness: float = 0.45

var is_presenting: bool = false
var is_dissolving: bool = false
var dissolve_shader: Shader

var dim_mesh: MeshInstance3D
var dim_mat: StandardMaterial3D

var plaque_canvas: CanvasLayer
var plaque_root: Control
var chain_rect: TextureRect
var desk_rect: TextureRect
var plaque_sub_label: Label
var plaque_label: Label
var chain_audio: AudioStreamPlayer
var burn_audio: AudioStreamPlayer
var plaque_tween: Tween
var dim_tween: Tween
var dissolve_tween: Tween

var plaque_width: float = 340.0
var plaque_height: float = 700.0
var sway_time: float = 0.0
var sway_impulse: float = 0.0


func setup(overlay_ref) -> void:
	ov = overlay_ref
	dice_scenes = {
		4: ov.d4_scene, 6: ov.d6_scene, 8: ov.d8_scene,
		10: ov.d10_scene, 12: ov.d12_scene, 20: ov.d20_scene
	}
	_build_dissolve_shader()
	_build_dim_plane()
	_build_plaque_ui()

	Events.dice_roll_requested.connect(_on_dice_roll_requested)
	Events.die_settled.connect(_on_die_settled)
	Events.dice_color_changed.connect(func(c): current_dice_color = c; call_deferred("_update_all_dice_appearance"))
	Events.label_color_changed.connect(func(c): current_label_color = c; call_deferred("_update_all_dice_appearance"))
	Events.dice_material_changed.connect(func(met, rough):
		current_dice_metallic = met
		current_dice_roughness = rough
		call_deferred("_update_all_dice_appearance")
	)


func _process(delta: float) -> void:
	if plaque_root and plaque_root.visible:
		sway_time += delta
		sway_impulse = move_toward(sway_impulse, 0.0, delta * 0.09)
		var amp = 0.025 + sway_impulse
		plaque_root.rotation = sin(sway_time * 2.1) * amp


func _set_camera_locked(locked: bool) -> void:
	if not ov or not ov.camera:
		return
	var cam: Node = ov.camera
	cam.set_process(not locked)
	cam.set_physics_process(not locked)
	cam.set_process_input(not locked)
	cam.set_process_unhandled_input(not locked)


func _load_trimmed_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var tex = load(path) as Texture2D
	if not tex:
		return null
	var img = tex.get_image()
	if not img:
		return tex
	var used = img.get_used_rect()
	if used.has_area() and (used.position != Vector2i.ZERO or used.size != img.get_size()):
		var cropped = img.get_region(used)
		return ImageTexture.create_from_image(cropped)
	return tex


func _build_dim_plane() -> void:
	dim_mesh = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(200.0, 200.0)
	dim_mesh.mesh = qm
	dim_mesh.layers = 1

	dim_mat = StandardMaterial3D.new()
	dim_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	dim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dim_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dim_mat.no_depth_test = false
	dim_mat.render_priority = 16
	dim_mesh.material_override = dim_mat
	dim_mesh.visible = false
	ov.sub_viewport.add_child(dim_mesh)


func _position_dim_plane(dist_from_cam: float) -> void:
	if not dim_mesh or not ov.camera:
		return
	var cam = ov.camera
	var cam_forward = -cam.global_transform.basis.z
	dim_mesh.global_basis = cam.global_basis
	dim_mesh.global_position = cam.global_position + cam_forward * dist_from_cam


func _fade_dim(target_alpha: float, duration: float) -> void:
	if not dim_mesh or not dim_mat:
		return
	if is_instance_valid(dim_tween) and dim_tween.is_running():
		dim_tween.kill()

	if target_alpha > 0.0:
		dim_mesh.visible = true

	dim_tween = create_tween()
	dim_tween.tween_property(dim_mat, "albedo_color:a", target_alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if target_alpha <= 0.0:
		dim_tween.tween_callback(func(): dim_mesh.visible = false)


func _build_dissolve_shader() -> void:
	dissolve_shader = Shader.new()
	dissolve_shader.code = """
	shader_type spatial;
	render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

	uniform float dissolve_amount : hint_range(0.0, 1.0) = 0.0;
	uniform vec3 direction = vec3(0.0, 1.0, 0.0);
	uniform float front_extent : hint_range(0.05, 20.0) = 1.0;
	uniform float noise_amount : hint_range(0.0, 1.0) = 0.35;
	uniform float noise_scale : hint_range(0.5, 30.0) = 5.0;
	uniform float seed : hint_range(0.0, 100.0) = 0.0;

	uniform float edge_width : hint_range(0.01, 0.5) = 0.15;
	uniform vec4 edge_color : source_color = vec4(1.0, 0.45, 0.08, 1.0);
	uniform float edge_energy : hint_range(0.0, 12.0) = 2.8;

	uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
	uniform bool use_albedo_tex = false;
	uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
	uniform float roughness : hint_range(0.0, 1.0) = 0.45;
	uniform float metallic : hint_range(0.0, 1.0) = 0.0;

	varying vec3 v_local;

	float ds_hash(vec3 p) {
		vec3 p3 = fract(p * 0.1031);
		p3 += dot(p3, p3.zyx + 31.32);
		return fract((p3.x + p3.y) * p3.z);
	}

	float ds_noise(vec3 p) {
		vec3 i = floor(p);
		vec3 f = fract(p);
		f = f * f * (3.0 - 2.0 * f);
		float a = mix(ds_hash(i), ds_hash(i + vec3(1.0, 0.0, 0.0)), f.x);
		float b = mix(ds_hash(i + vec3(0.0, 1.0, 0.0)), ds_hash(i + vec3(1.0, 1.0, 0.0)), f.x);
		float c = mix(ds_hash(i + vec3(0.0, 0.0, 1.0)), ds_hash(i + vec3(1.0, 0.0, 1.0)), f.x);
		float d = mix(ds_hash(i + vec3(0.0, 1.0, 1.0)), ds_hash(i + vec3(1.0, 1.0, 1.0)), f.x);
		return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
	}

	float ds_fbm(vec3 p) {
		float sum = 0.0;
		float amp = 0.5;
		for (int o = 0; o < 3; o++) {
			sum += ds_noise(p) * amp;
			p *= 2.02;
			amp *= 0.5;
		}
		return sum / 0.875;
	}

	void vertex() {
		v_local = VERTEX;
	}

	void fragment() {
		float along = clamp(dot(v_local, normalize(direction)) / (front_extent * 2.0) + 0.5, 0.0, 1.0);
		float n = clamp(ds_fbm(v_local * noise_scale + seed * 3.7), 0.0, 1.0);
		float field = mix(along, n, noise_amount);
		float front = dissolve_amount * (1.0 + edge_width);
		if (field < front - edge_width) {
			discard;
		}
		float heat = clamp((front - field) / edge_width, 0.0, 1.0);
		heat = heat * heat;

		vec3 base_col = albedo_color.rgb;
		if (use_albedo_tex) {
			base_col *= texture(albedo_tex, UV).rgb;
		}

		if (!FRONT_FACING) {
			ALBEDO = base_col * 0.35;
			EMISSION = edge_color.rgb * edge_energy * heat * 0.6;
		} else {
			ALBEDO = mix(base_col, edge_color.rgb * 0.3, heat);
			EMISSION = edge_color.rgb * edge_energy * heat;
		}
		ROUGHNESS = roughness;
		METALLIC = metallic;
	}
	"""


func _build_plaque_ui() -> void:
	plaque_canvas = CanvasLayer.new()
	plaque_canvas.layer = 8
	ov.add_child(plaque_canvas)

	var chain_tex = _load_trimmed_texture("res://Chain.png")
	var desk_tex = _load_trimmed_texture("res://Desk.png")

	var desk_w = 340.0
	var desk_h = 560.0
	if desk_tex and desk_tex.get_width() > 0:
		desk_h = desk_w * (float(desk_tex.get_height()) / float(desk_tex.get_width()))

	var chain_visible_len = 165.0
	var chain_top_overhang = 140.0
	var chain_overlap = 34.0
	var chain_h = chain_top_overhang + chain_visible_len + chain_overlap
	var chain_w = 72.0
	if chain_tex and chain_tex.get_height() > 0:
		chain_w = chain_h * (float(chain_tex.get_width()) / float(chain_tex.get_height()))

	plaque_width = desk_w
	plaque_height = chain_visible_len + desk_h

	plaque_root = Control.new()
	plaque_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque_root.size = Vector2(plaque_width, plaque_height)
	plaque_root.pivot_offset = Vector2(plaque_width * 0.5, 0.0)
	plaque_root.visible = false
	plaque_canvas.add_child(plaque_root)

	chain_rect = TextureRect.new()
	chain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chain_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	chain_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	chain_rect.texture = chain_tex
	chain_rect.position = Vector2((plaque_width - chain_w) * 0.5, -chain_top_overhang)
	chain_rect.size = Vector2(chain_w, chain_h)
	plaque_root.add_child(chain_rect)

	# Придвигаем доску на 10px выше, чтобы нижнее звено цепи входило прямо в верхний край
	desk_rect = TextureRect.new()
	desk_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	desk_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	desk_rect.texture = desk_tex
	desk_rect.position = Vector2(18.0, chain_visible_len - 10.0)
	desk_rect.size = Vector2(desk_w, desk_h)
	plaque_root.add_child(desk_rect)

	var text_box := VBoxContainer.new()
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.add_theme_constant_override("separation", 8)
	desk_rect.add_child(text_box)

	plaque_sub_label = Label.new()
	plaque_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plaque_sub_label.add_theme_font_size_override("font_size", 44)
	plaque_sub_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65, 0.95))
	plaque_sub_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03, 0.95))
	plaque_sub_label.add_theme_constant_override("outline_size", 10)
	plaque_sub_label.visible = false
	text_box.add_child(plaque_sub_label)

	plaque_label = Label.new()
	plaque_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plaque_label.add_theme_font_size_override("font_size", 112)
	plaque_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85, 1.0))
	plaque_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03, 0.95))
	plaque_label.add_theme_constant_override("outline_size", 18)
	text_box.add_child(plaque_label)

	chain_audio = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://sound/chain.mp3"):
		chain_audio.stream = load("res://sound/chain.mp3")
	add_child(chain_audio)

	burn_audio = AudioStreamPlayer.new()
	if ResourceLoader.exists("res://sound/burn.mp3"):
		burn_audio.stream = load("res://sound/burn.mp3")
	add_child(burn_audio)


func handle_input(event: InputEvent) -> bool:
	if not is_presenting or is_dissolving:
		return false
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			_dismiss_dice()
			return true
	return false


func _apply_material_to_die(die: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	var _labels: Array[Node3D] = []
	_collect_meshes(die, meshes, _labels)
	for m in meshes:
		if m.material_override is ShaderMaterial:
			continue
		var mat = m.get_active_material(0)
		if mat is BaseMaterial3D:
			if not m.has_meta("mat_duped"):
				mat = mat.duplicate()
				m.material_override = mat
				m.set_meta("mat_duped", true)
			mat.metallic = current_dice_metallic
			mat.roughness = current_dice_roughness


func _update_all_dice_appearance() -> void:
	if not ov or not is_instance_valid(ov.sub_viewport):
		return
	for child in ov.sub_viewport.get_children():
		if child is RigidBody3D:
			if child.has_method("setup_colors"):
				child.setup_colors(current_dice_color, current_label_color)
			_apply_material_to_die(child)


func _clear_previous_dice() -> void:
	if is_instance_valid(plaque_tween) and plaque_tween.is_running():
		plaque_tween.kill()
	if is_instance_valid(dim_tween) and dim_tween.is_running():
		dim_tween.kill()
	if is_instance_valid(dissolve_tween) and dissolve_tween.is_running():
		dissolve_tween.kill()

	for child in ov.sub_viewport.get_children():
		if child is RigidBody3D:
			child.queue_free()
	active_dice.clear()
	is_presenting = false
	is_dissolving = false
	_set_camera_locked(false)
	if dim_mesh and dim_mat:
		dim_mat.albedo_color.a = 0.0
		dim_mesh.visible = false
	if plaque_root:
		plaque_root.visible = false
		plaque_root.rotation = 0.0
	if ov.click_through_manager and not ov.is_map_enabled:
		ov.click_through_manager.SetClickThrough(true)


func _on_dice_roll_requested(formula: String, advantage: bool) -> void:
	call_deferred("_execute_roll", formula, advantage)


func _execute_roll(formula: String, advantage: bool) -> void:
	_clear_previous_dice()
	_set_camera_locked(true)
	rolled_values.clear()
	dice_waiting_count = 0
	flat_modifier = 0
	has_advantage = advantage
	ov.result_label.modulate.a = 0.0

	var regex = RegEx.new()
	regex.compile("(\\d*)d(\\d+)")
	for result in regex.search_all(formula):
		var count_str = result.get_string(1)
		var count = int(count_str) if count_str != "" else 1
		for i in range(count):
			_spawn_die(int(result.get_string(2)))
			dice_waiting_count += 1

	var mod_regex = RegEx.new()
	mod_regex.compile("\\+(\\d+)")
	for mod in mod_regex.search_all(formula):
		flat_modifier += int(mod.get_string(1))

	if dice_waiting_count == 0:
		_position_dim_plane(9.5)
		_fade_dim(0.5, 0.4)
		_show_plaque(flat_modifier, "")
		is_presenting = true


func _spawn_die(die_type: int) -> void:
	var scn = dice_scenes.get(die_type, ov.d6_scene)
	if not scn:
		return
	var die = scn.instantiate()
	if "die_type" in die:
		if typeof(die.get("die_type")) == TYPE_STRING:
			die.set("die_type", str(die_type))
		else:
			die.set("die_type", die_type)

	var spawn_y: float = clampf(ov.camera.global_position.y - 3.0, ov.map_y + 8.0, ov.map_y + 18.0) + randf_range(0, 2)
	die.position = Vector3(
		ov.camera.global_position.x + randf_range(-3, 3),
		spawn_y,
		ov.camera.global_position.z + randf_range(-3, 3)
	)
	ov.sub_viewport.add_child(die)
	if die is RigidBody3D:
		active_dice.append(die)
	if die.has_method("setup_colors"):
		die.setup_colors(current_dice_color, current_label_color)
	_apply_material_to_die(die)
	die.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
	die.apply_central_impulse(Vector3(randf_range(-2, 2), -8, randf_range(-2, 2)))


func _on_die_settled(value: int) -> void:
	rolled_values.append(value)
	dice_waiting_count -= 1
	if dice_waiting_count == 0:
		var dice_sum: int = 0
		if rolled_values.size() > 0:
			if has_advantage:
				dice_sum = int(rolled_values.max())
			else:
				for val in rolled_values:
					dice_sum += val
		var final_result = dice_sum + flat_modifier
		var breakdown = ""
		if flat_modifier > 0 and rolled_values.size() > 0:
			breakdown = "%d + %d" % [dice_sum, flat_modifier]
		_present_dice_row(final_result, breakdown)


func _calc_face_camera_quat(die: RigidBody3D, target_pos: Vector3, cam: Camera3D) -> Quaternion:
	var to_cam = (cam.global_position - target_pos).normalized()
	var cam_up = cam.global_transform.basis.y.normalized()

	var _meshes: Array[MeshInstance3D] = []
	var labels: Array[Node3D] = []
	_collect_meshes(die, _meshes, labels)

	var top_lbl: Node3D = null
	var best_dot: float = -2.0
	for lbl in labels:
		var n = lbl.global_transform.basis.z.normalized()
		var d = n.dot(Vector3.UP)
		if d > best_dot:
			best_dot = d
			top_lbl = lbl

	if top_lbl != null and best_dot > 0.3:
		var z_axis = to_cam
		var x_axis = cam_up.cross(z_axis)
		if x_axis.length_squared() < 0.0001:
			x_axis = cam.global_transform.basis.x
		x_axis = x_axis.normalized()
		var y_axis = z_axis.cross(x_axis).normalized()
		var desired_lbl_basis = Basis(x_axis, y_axis, z_axis)
		var lbl_local_in_die = die.global_transform.basis.inverse() * top_lbl.global_transform.basis
		var target_die_basis = (desired_lbl_basis * lbl_local_in_die.inverse()).orthonormalized()
		return target_die_basis.get_rotation_quaternion()

	var cur_q = die.global_transform.basis.orthonormalized().get_rotation_quaternion()
	var tilt_q = Quaternion(Vector3.UP, to_cam)
	return (tilt_q * cur_q).normalized()


func _present_dice_row(result: int, breakdown: String = "") -> void:
	is_presenting = true
	_set_camera_locked(true)

	if ov.click_through_manager and not ov.is_map_enabled:
		ov.click_through_manager.SetClickThrough(false)

	var valid_dice: Array[RigidBody3D] = []
	for d in active_dice:
		if is_instance_valid(d):
			valid_dice.append(d)
	active_dice = valid_dice

	var count = active_dice.size()
	var dist: float = 7.0
	if count > 0 and ov.camera:
		var cam = ov.camera
		var cam_right = cam.global_transform.basis.x
		var cam_up = cam.global_transform.basis.y
		var cam_forward = -cam.global_transform.basis.z

		var rows: int = int(ceil(float(count) / float(MAX_DICE_PER_ROW)))
		var max_cols: int = mini(count, MAX_DICE_PER_ROW)

		dist = 7.0 + maxf(0.0, float(rows - 3)) * 1.8
		var center_pos = cam.global_position + cam_forward * dist
		var half_h = dist * tan(deg_to_rad(cam.fov * 0.5))
		var vp_sz = ov.get_viewport_rect().size
		var aspect = vp_sz.x / maxf(vp_sz.y, 1.0)
		var max_span_x = half_h * aspect * 1.45
		var max_span_y = half_h * 1.45

		var spacing_x = minf(2.2, max_span_x / maxf(float(max_cols), 1.0))
		var spacing_y = minf(2.2, max_span_y / maxf(float(rows), 1.0))

		var tw = create_tween().set_parallel(true)

		for i in range(count):
			var die = active_dice[i]
			die.freeze = true
			die.linear_velocity = Vector3.ZERO
			die.angular_velocity = Vector3.ZERO
			die.collision_layer = 0
			die.collision_mask = 0

			var row: int = i / MAX_DICE_PER_ROW
			var col: int = i % MAX_DICE_PER_ROW
			var cols_in_row: int = mini(MAX_DICE_PER_ROW, count - row * MAX_DICE_PER_ROW)

			var x_offset = (float(col) - float(cols_in_row - 1) * 0.5) * spacing_x
			var y_offset = (float(rows - 1) * 0.5 - float(row)) * spacing_y

			var target_pos = center_pos + cam_right * x_offset + cam_up * y_offset
			var target_q = _calc_face_camera_quat(die, target_pos, cam)
			tw.tween_property(die, "global_position", target_pos, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(die, "quaternion", target_q, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_position_dim_plane(dist + 2.5)
	_fade_dim(0.5, 0.45)
	_show_plaque(result, breakdown)


func _show_plaque(result: int, breakdown: String = "") -> void:
	if not plaque_root:
		return
	if is_instance_valid(plaque_tween) and plaque_tween.is_running():
		plaque_tween.kill()

	if plaque_sub_label:
		plaque_sub_label.text = breakdown
		plaque_sub_label.visible = (breakdown != "")
	plaque_label.text = str(result)

	var vp_sz = ov.get_viewport_rect().size
	var x_pos = vp_sz.x - plaque_width - 52.0
	var hidden_y = -plaque_height - 160.0
	var shown_y = 0.0

	sway_time = 0.0
	sway_impulse = 0.085
	plaque_root.rotation = 0.0
	plaque_root.position = Vector2(x_pos, hidden_y)
	plaque_root.visible = true

	if chain_audio and chain_audio.stream:
		chain_audio.pitch_scale = 1.0
		chain_audio.play()

	plaque_tween = create_tween()
	plaque_tween.tween_property(plaque_root, "position:y", shown_y, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _hide_plaque() -> void:
	_fade_dim(0.0, 0.4)
	if not plaque_root or not plaque_root.visible:
		return
	if is_instance_valid(plaque_tween) and plaque_tween.is_running():
		plaque_tween.kill()

	if chain_audio and chain_audio.stream:
		chain_audio.pitch_scale = 1.18
		chain_audio.play()

	var hidden_y = -plaque_height - 160.0
	plaque_tween = create_tween()
	plaque_tween.tween_property(plaque_root, "position:y", hidden_y, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	plaque_tween.tween_callback(func():
		plaque_root.visible = false
		plaque_root.rotation = 0.0
	)


func _collect_meshes(node: Node, out_meshes: Array[MeshInstance3D], out_labels: Array[Node3D]) -> void:
	if node is MeshInstance3D:
		out_meshes.append(node)
	elif node is Label3D or node is Sprite3D:
		out_labels.append(node)
	for child in node.get_children():
		_collect_meshes(child, out_meshes, out_labels)


func _dismiss_dice() -> void:
	is_presenting = false
	is_dissolving = true

	if burn_audio and burn_audio.stream:
		burn_audio.pitch_scale = randf_range(0.95, 1.05)
		burn_audio.play()

	var mats: Array[ShaderMaterial] = []
	var labels: Array[Node3D] = []

	for die in active_dice:
		if not is_instance_valid(die):
			continue
		var meshes: Array[MeshInstance3D] = []
		_collect_meshes(die, meshes, labels)
		var die_seed = randf_range(0.0, 100.0)
		for m in meshes:
			var orig_mat = m.get_active_material(0)
			var mat := ShaderMaterial.new()
			mat.shader = dissolve_shader
			mat.set_shader_parameter("dissolve_amount", 0.0)
			mat.set_shader_parameter("seed", die_seed)

			if orig_mat is BaseMaterial3D:
				mat.set_shader_parameter("albedo_color", orig_mat.albedo_color)
				mat.set_shader_parameter("roughness", current_dice_roughness)
				mat.set_shader_parameter("metallic", current_dice_metallic)
				if orig_mat.albedo_texture:
					mat.set_shader_parameter("use_albedo_tex", true)
					mat.set_shader_parameter("albedo_tex", orig_mat.albedo_texture)
				else:
					mat.set_shader_parameter("use_albedo_tex", false)
			else:
				mat.set_shader_parameter("albedo_color", current_dice_color)
				mat.set_shader_parameter("roughness", current_dice_roughness)
				mat.set_shader_parameter("metallic", current_dice_metallic)
				mat.set_shader_parameter("use_albedo_tex", false)

			var aabb = m.get_aabb()
			var ext = maxf(maxf(aabb.size.x, aabb.size.y), aabb.size.z) * 0.55
			mat.set_shader_parameter("front_extent", maxf(ext, 0.25))
			m.material_override = mat
			mats.append(mat)

	var set_dissolve = func(v: float):
		for mat in mats:
			if is_instance_valid(mat):
				mat.set_shader_parameter("dissolve_amount", v)
		var lbl_a = clampf(1.0 - v * 2.2, 0.0, 1.0)
		for lbl in labels:
			if is_instance_valid(lbl):
				lbl.modulate.a = lbl_a

	var finish_dismiss = func():
		for die in active_dice:
			if is_instance_valid(die):
				die.queue_free()
		active_dice.clear()
		is_dissolving = false
		_set_camera_locked(false)
		_hide_plaque()
		if ov.click_through_manager and not ov.is_map_enabled:
			ov.click_through_manager.SetClickThrough(true)

	if mats.size() > 0:
		dissolve_tween = create_tween()
		dissolve_tween.tween_method(set_dissolve, 0.0, 1.0, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		dissolve_tween.tween_callback(finish_dismiss)
	else:
		finish_dismiss.call()
