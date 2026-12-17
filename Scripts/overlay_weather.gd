extends Node

var ov

var bg_mesh: MeshInstance3D
var bg_mat: ShaderMaterial
var bg_base_mesh: MeshInstance3D
var bg_base_mat: ShaderMaterial

var wetness_mesh: MeshInstance3D
var wetness_mat: ShaderMaterial
var puddles_mesh: MeshInstance3D
var puddles_mat: ShaderMaterial
var ripples_mesh: MeshInstance3D
var ripples_mat: ShaderMaterial

var rain_particles_far: GPUParticles3D
var rain_particles_near: GPUParticles3D
var rain_mat_far: ShaderMaterial
var rain_mat_near: ShaderMaterial

var snow_particles_far: GPUParticles3D
var snow_particles_near: GPUParticles3D
var snow_mat_far: ShaderMaterial
var snow_mat_near: ShaderMaterial
var snow_tex: Texture2D

var leaves_particles_1: GPUParticles3D
var leaves_particles_2: GPUParticles3D
var leaves_mat_1: ShaderMaterial
var leaves_mat_2: ShaderMaterial
var leaf1_tex: Texture2D
var leaf2_tex: Texture2D
var leaves_variant: int = 0 # 0 = Лист 1, 1 = Лист 2, 2 = Оба

var elec_sprite: Sprite3D
var light_omni: OmniLight3D
var screen_flash: ColorRect
var fog_layers: Array[MeshInstance3D] = []

var fog_shader: Shader
var lightning_shader: Shader
var impact_flash_shader: Shader
var impact_scorch_shader: Shader
var ground_decal_shader: Shader
var impact_scorch_tex: Texture2D

var current_rain_color := Color(0.8, 0.9, 1.0, 0.5)
var current_snow_color := Color(0.95, 0.98, 1.0, 0.9)
var current_leaves_color := Color(1.0, 1.0, 1.0, 1.0)
var current_fog_color := Color(1, 1, 1, 0.5)
var current_puddles_color := Color(0.35, 0.45, 0.6, 1.0)
var current_wetness_color := Color(0.04, 0.06, 0.1, 0.65)
var current_ripples_color := Color(0.7, 0.85, 1.0, 1.0)
var light_impact_color := Color(0.12, 0.12, 0.15, 0.95)

var is_fog_on: bool = false
var is_rain_on: bool = false
var is_snow_on: bool = false
var is_leaves_on: bool = false
var is_puddles_on: bool = false
var is_wetness_on: bool = false
var is_ripples_on: bool = false
var is_elec_on: bool = false
var is_light_on: bool = false

var elec_color: Color = Color.WHITE
var light_color: Color = Color(0.45, 0.7, 1.0, 1.0)

var rain_intensity: float = 0.5
var snow_intensity: float = 0.5
var leaves_intensity: float = 0.5
var puddles_intensity: float = 0.5
var wetness_intensity: float = 0.5
var ripples_intensity: float = 0.5
var fog_speed: float = 0.5
var elec_intensity: float = 0.5
var light_intensity: float = 0.5

var current_puddles_level: float = 0.0
var current_wetness_level: float = 0.0
var elec_timer: float = 0.0
var light_timer: float = 0.0
var snow_ground_timer: float = 0.0
var leaves_ground_timer: float = 0.0
var elec_tex: Array = []
var fog_tex: Array = []


func setup(overlay_ref) -> void:
	ov = overlay_ref
	_build_systems()
	Events.weather_toggled.connect(_on_weather_toggled)
	Events.weather_color_changed.connect(_on_weather_color_changed)
	Events.weather_intensity_changed.connect(_on_weather_intensity_changed)
	Events.weather_variant_changed.connect(_on_weather_variant_changed)


func set_fow_time(t: float) -> void:
	if bg_mat: bg_mat.set_shader_parameter("anim_time", t)
	if bg_base_mat: bg_base_mat.set_shader_parameter("anim_time", t)


func set_fow_color(col: Color) -> void:
	if bg_mat: bg_mat.set_shader_parameter("fow_color", col)
	if bg_base_mat: bg_base_mat.set_shader_parameter("fow_color", col)


func update_edge_fog() -> void:
	var c_size = max(ov.grid_size, 0.1)
	if bg_mat:
		bg_mat.set_shader_parameter("edge_fade", ov.grid_size * ov.map_edge_fog_cells)
		bg_mat.set_shader_parameter("edge_inset", max(ov.grid_size * 0.25, 0.2))
		bg_mat.set_shader_parameter("wave_strength", ov.fow_wave_strength)
		bg_mat.set_shader_parameter("cell_size", c_size)
	if bg_base_mat:
		bg_base_mat.set_shader_parameter("wave_strength", ov.fow_wave_strength)
		bg_base_mat.set_shader_parameter("cell_size", c_size)
	_update_ground_wetness_scale()


func update_map_bounds() -> void:
	if bg_base_mesh:
		bg_base_mesh.position = Vector3(ov.map_x, ov.map_y - 0.05, ov.map_z)
	if bg_mesh:
		bg_mesh.position = Vector3(ov.map_x, ov.map_y + 0.12, ov.map_z)

	if wetness_mesh:
		(wetness_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		wetness_mesh.position = Vector3(ov.map_x, ov.map_y + 0.010, ov.map_z)

	if puddles_mesh:
		(puddles_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		puddles_mesh.position = Vector3(ov.map_x, ov.map_y + 0.013, ov.map_z)

	if ripples_mesh:
		(ripples_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		ripples_mesh.position = Vector3(ov.map_x, ov.map_y + 0.017, ov.map_z)

	var fog_margin = ov.grid_size * 4.0
	for index in range(fog_layers.size()):
		var fm = fog_layers[index]
		var f_m = fm.mesh as PlaneMesh
		if f_m:
			f_m.size = Vector2(ov.map_w + fog_margin, ov.map_h + fog_margin)
		fm.position = Vector3(ov.map_x, ov.map_y + 0.25 + (index * 0.05), ov.map_z)
		if fm.material_override:
			var b_scale = fm.get_meta("base_scale")
			fm.material_override.set_shader_parameter("uv_scale", Vector2(0.015, 0.015) * b_scale)

	var bounds = Vector4(ov.map_x - ov.map_w * 0.5, ov.map_z - ov.map_h * 0.5, max(ov.map_w, 0.001), max(ov.map_h, 0.001))
	var global_mask = ov.fow_zones.get_zone_mask_tex("all")
	var puddles_mask = ov.fow_zones.get_zone_mask_tex("puddles")

	if bg_mat:
		bg_mat.set_shader_parameter("map_bounds", bounds)
	if wetness_mat:
		wetness_mat.set_shader_parameter("map_bounds", bounds)
		wetness_mat.set_shader_parameter("zones_mask", global_mask)
		wetness_mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("wetness"))
	if puddles_mat:
		puddles_mat.set_shader_parameter("map_bounds", bounds)
		puddles_mat.set_shader_parameter("zones_mask", global_mask)
		puddles_mat.set_shader_parameter("effect_zones_mask", puddles_mask)
	if ripples_mat:
		ripples_mat.set_shader_parameter("map_bounds", bounds)
		ripples_mat.set_shader_parameter("zones_mask", global_mask)
		ripples_mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("ripples"))
		ripples_mat.set_shader_parameter("puddle_zones_mask", puddles_mask)
	for fm in fog_layers:
		if fm and fm.material_override:
			fm.material_override.set_shader_parameter("map_bounds", bounds)
			fm.material_override.set_shader_parameter("zones_mask", global_mask)
			fm.material_override.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("fog"))
	for rm in [rain_mat_far, rain_mat_near]:
		if rm:
			rm.set_shader_parameter("map_bounds", bounds)
			rm.set_shader_parameter("zones_mask", global_mask)
			rm.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("rain"))
	for sm in [snow_mat_far, snow_mat_near]:
		if sm:
			sm.set_shader_parameter("map_bounds", bounds)
			sm.set_shader_parameter("zones_mask", global_mask)
			sm.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("snow"))
	for lm in [leaves_mat_1, leaves_mat_2]:
		if lm:
			lm.set_shader_parameter("map_bounds", bounds)
			lm.set_shader_parameter("zones_mask", global_mask)
			lm.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("leaves"))

	var box_ext = Vector3(max(ov.map_w * 0.7, 55.0), 4.0, max(ov.map_h * 0.7, 55.0))
	for rp in [rain_particles_far, rain_particles_near, snow_particles_far, snow_particles_near, leaves_particles_1, leaves_particles_2]:
		if rp and rp.process_material is ParticleProcessMaterial:
			(rp.process_material as ParticleProcessMaterial).emission_box_extents = box_ext

	update_particle_sizes()
	_update_ground_wetness_scale()


func update_particle_sizes() -> void:
	if rain_particles_far and rain_particles_far.draw_pass_1:
		var w = max(ov.grid_size * 0.028, 0.018)
		var l = max(ov.grid_size * 1.15, 0.65)
		rain_particles_far.draw_pass_1.size = Vector3(w, l, w)
	if rain_particles_near and rain_particles_near.draw_pass_1:
		var w2 = max(ov.grid_size * 0.055, 0.032)
		var l2 = max(ov.grid_size * 2.1, 1.15)
		rain_particles_near.draw_pass_1.size = Vector3(w2, l2, w2)
	if snow_particles_far and snow_particles_far.draw_pass_1:
		var s1 = max(ov.grid_size * 0.18, 0.12)
		(snow_particles_far.draw_pass_1 as PlaneMesh).size = Vector2(s1, s1)
	if snow_particles_near and snow_particles_near.draw_pass_1:
		var s2 = max(ov.grid_size * 0.28, 0.18)
		(snow_particles_near.draw_pass_1 as PlaneMesh).size = Vector2(s2, s2)
	var leaf_sz = max(ov.grid_size * 0.42, 0.26)
	if leaves_particles_1 and leaves_particles_1.draw_pass_1:
		(leaves_particles_1.draw_pass_1 as PlaneMesh).size = Vector2(leaf_sz, leaf_sz)
	if leaves_particles_2 and leaves_particles_2.draw_pass_1:
		(leaves_particles_2.draw_pass_1 as PlaneMesh).size = Vector2(leaf_sz, leaf_sz)
	_update_ground_wetness_scale()


func _update_ground_wetness_scale() -> void:
	var c_size = max(ov.grid_size, 0.1)
	var p_scale = 0.35 / c_size
	var p_amount = clampf(puddles_intensity, 0.05, 1.0)
	if wetness_mat:
		wetness_mat.set_shader_parameter("film_scale", 1.8 / c_size)
		wetness_mat.set_shader_parameter("darken", lerpf(0.12, 0.62, wetness_intensity))
	if puddles_mat:
		puddles_mat.set_shader_parameter("puddle_scale", p_scale)
		puddles_mat.set_shader_parameter("puddle_amount", p_amount)
	if ripples_mat:
		var drops_per_cell = lerpf(0.35, 3.2, ripples_intensity)
		ripples_mat.set_shader_parameter("density", drops_per_cell / (c_size * c_size))
		ripples_mat.set_shader_parameter("ring_size", 0.48 * c_size)
		ripples_mat.set_shader_parameter("ring_width", 0.022 * c_size)
		ripples_mat.set_shader_parameter("speed", lerpf(0.7, 1.8, ripples_intensity))
		ripples_mat.set_shader_parameter("puddle_scale", p_scale)
		ripples_mat.set_shader_parameter("puddle_amount", p_amount)


func _update_leaves_visibility() -> void:
	var show_1 = ov.is_map_enabled and is_leaves_on and (leaves_variant == 0 or leaves_variant == 2)
	var show_2 = ov.is_map_enabled and is_leaves_on and (leaves_variant == 1 or leaves_variant == 2)
	if leaves_particles_1:
		leaves_particles_1.emitting = is_leaves_on and (leaves_variant == 0 or leaves_variant == 2)
		leaves_particles_1.visible = show_1
	if leaves_particles_2:
		leaves_particles_2.emitting = is_leaves_on and (leaves_variant == 1 or leaves_variant == 2)
		leaves_particles_2.visible = show_2


func set_map_visible(is_enabled: bool) -> void:
	if bg_mesh: bg_mesh.visible = is_enabled
	if bg_base_mesh: bg_base_mesh.visible = is_enabled
	if wetness_mesh: wetness_mesh.visible = is_enabled and (is_wetness_on or current_wetness_level > 0.005)
	if puddles_mesh: puddles_mesh.visible = is_enabled and (is_puddles_on or current_puddles_level > 0.005)
	if ripples_mesh: ripples_mesh.visible = is_enabled and is_ripples_on
	if rain_particles_far: rain_particles_far.visible = is_enabled and is_rain_on
	if rain_particles_near: rain_particles_near.visible = is_enabled and is_rain_on
	if snow_particles_far: snow_particles_far.visible = is_enabled and is_snow_on
	if snow_particles_near: snow_particles_near.visible = is_enabled and is_snow_on
	_update_leaves_visibility()
	for fm in fog_layers:
		fm.visible = is_enabled and is_fog_on


func tick(delta: float) -> void:
	if wetness_mesh and wetness_mat:
		var target_w = 1.0 if is_wetness_on else 0.0
		if abs(current_wetness_level - target_w) > 0.002:
			current_wetness_level = move_toward(current_wetness_level, target_w, delta * (0.55 if target_w > current_wetness_level else 0.4))
			wetness_mat.set_shader_parameter("wetness", current_wetness_level)
		wetness_mesh.visible = ov.is_map_enabled and (is_wetness_on or current_wetness_level > 0.005)

	if puddles_mesh and puddles_mat:
		var target_p = 1.0 if is_puddles_on else 0.0
		if abs(current_puddles_level - target_p) > 0.002:
			current_puddles_level = move_toward(current_puddles_level, target_p, delta * (0.55 if target_p > current_puddles_level else 0.4))
			puddles_mat.set_shader_parameter("wetness", current_puddles_level)
			if ripples_mat:
				ripples_mat.set_shader_parameter("puddle_wetness", current_puddles_level)
		var puddles_active = is_puddles_on or current_puddles_level > 0.005
		puddles_mesh.visible = ov.is_map_enabled and puddles_active
		if ripples_mat:
			ripples_mat.set_shader_parameter("restrict_to_puddles", 1.0 if puddles_active else 0.0)

	if is_elec_on and ov.is_map_enabled:
		elec_timer -= delta
		if elec_timer <= 0:
			_trigger_elec()
			var max_t = lerp(2.0, 0.1, elec_intensity)
			elec_timer = randf_range(max_t * 0.5, max_t)

	if is_light_on and ov.is_map_enabled:
		light_timer -= delta
		if light_timer <= 0:
			_trigger_light()
			var max_t = lerp(15.0, 2.0, light_intensity)
			light_timer = randf_range(max_t * 0.5, max_t)

	if is_snow_on and ov.is_map_enabled and snow_tex:
		snow_ground_timer -= delta
		if snow_ground_timer <= 0.0:
			_spawn_ground_particle("snow", snow_tex, current_snow_color, ov.grid_size * randf_range(0.16, 0.30), randf_range(2.8, 4.8))
			snow_ground_timer = lerpf(0.25, 0.025, snow_intensity)

	if is_leaves_on and ov.is_map_enabled:
		leaves_ground_timer -= delta
		if leaves_ground_timer <= 0.0:
			var l_tex: Texture2D = null
			if leaves_variant == 0:
				l_tex = leaf1_tex
			elif leaves_variant == 1:
				l_tex = leaf2_tex
			else:
				l_tex = leaf1_tex if (randi() % 2 == 0) else leaf2_tex
			if l_tex:
				_spawn_ground_particle("leaves", l_tex, current_leaves_color, ov.grid_size * randf_range(0.34, 0.52), randf_range(3.5, 6.0))
			leaves_ground_timer = lerpf(0.40, 0.04, leaves_intensity)

	if ov.camera:
		var cam_pos = ov.camera.global_position

		# Дождь падает строго вертикально вниз по центру камеры (точка схода точно в центре экрана)
		if is_rain_on:
			if is_instance_valid(rain_particles_far):
				rain_particles_far.global_position = Vector3(cam_pos.x, cam_pos.y + 11.0, cam_pos.z)
			if is_instance_valid(rain_particles_near):
				rain_particles_near.global_position = Vector3(cam_pos.x, cam_pos.y + 16.0, cam_pos.z)

		# Снег и листья летят в безопасном коридоре над картой (никогда не у объектива камеры)
		var safe_sky_y: float = clampf(cam_pos.y - 5.5, ov.map_y + 4.0, ov.map_y + 13.0)
		if is_snow_on:
			if is_instance_valid(snow_particles_far):
				snow_particles_far.global_position = Vector3(cam_pos.x + 8.0, safe_sky_y - 1.5, cam_pos.z - 5.0)
			if is_instance_valid(snow_particles_near):
				snow_particles_near.global_position = Vector3(cam_pos.x + 10.0, safe_sky_y, cam_pos.z - 6.0)
		if is_leaves_on:
			if is_instance_valid(leaves_particles_1):
				leaves_particles_1.global_position = Vector3(cam_pos.x + 12.0, safe_sky_y, cam_pos.z - 7.0)
			if is_instance_valid(leaves_particles_2):
				leaves_particles_2.global_position = Vector3(cam_pos.x + 12.0, safe_sky_y - 1.0, cam_pos.z - 7.0)


func _spawn_ground_particle(effect_key: String, tex: Texture2D, col: Color, sz: float, hold_sec: float) -> void:
	var vp_size = ov.sub_viewport.size
	if vp_size.x <= 0 or vp_size.y <= 0:
		return
	var rand_screen = Vector2(randf_range(0, vp_size.x), randf_range(0, vp_size.y))
	var hit = ov.raycast_to_map(rand_screen, ov.camera)
	if hit == null:
		return
	if hit.x < ov.map_x - ov.map_w * 0.5 or hit.x > ov.map_x + ov.map_w * 0.5 or hit.z < ov.map_z - ov.map_h * 0.5 or hit.z > ov.map_z + ov.map_h * 0.5:
		return
	if ov.fow_zones.is_in_zone(hit.x, hit.z, effect_key):
		return

	var decal := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(sz, sz)
	decal.mesh = pm
	decal.position = Vector3(hit.x, ov.map_y + 0.018, hit.z)
	decal.rotation.y = randf_range(0.0, TAU)

	var bounds = Vector4(ov.map_x - ov.map_w * 0.5, ov.map_z - ov.map_h * 0.5, max(ov.map_w, 0.001), max(ov.map_h, 0.001))
	var mat := ShaderMaterial.new()
	mat.shader = ground_decal_shader
	mat.render_priority = -1
	mat.set_shader_parameter("tex", tex)
	mat.set_shader_parameter("tint_color", col)
	mat.set_shader_parameter("fade", 0.0)
	mat.set_shader_parameter("map_bounds", bounds)
	mat.set_shader_parameter("zones_mask", ov.fow_zones.get_zone_mask_tex("all"))
	mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex(effect_key))
	decal.material_override = mat
	ov.sub_viewport.add_child(decal)

	var set_fade = func(v: float):
		if is_instance_valid(mat):
			mat.set_shader_parameter("fade", v)

	var tw = create_tween()
	tw.tween_method(set_fade, 0.0, 0.85, 0.35)
	tw.tween_interval(hold_sec)
	tw.tween_method(set_fade, 0.85, 0.0, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(decal.queue_free)


func _build_systems() -> void:
	screen_flash = ColorRect.new()
	screen_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_flash.color = Color(1, 1, 1, 0)
	ov.canvas_layer.add_child(screen_flash)

	var bg_tex = null
	if ResourceLoader.exists("res://fogofwar.jpg"):
		bg_tex = load("res://fogofwar.jpg")
	elif ResourceLoader.exists("res://bg.jpg"):
		bg_tex = load("res://bg.jpg")

	# --- 1. ФОНОВЫЕ ОБЛАКА ЗА КАРТОЙ ---
	bg_base_mesh = MeshInstance3D.new()
	var bg_base_plane = PlaneMesh.new()
	bg_base_plane.size = Vector2(8000, 8000)
	bg_base_mesh.mesh = bg_base_plane
	bg_base_mat = ShaderMaterial.new()
	var bg_base_shd = Shader.new()
	bg_base_shd.code = """
	shader_type spatial;
	render_mode unshaded, depth_draw_opaque, shadows_disabled;
	uniform sampler2D tex : source_color, repeat_enable;
	uniform vec4 fow_color : source_color = vec4(0.85, 0.85, 0.9, 1.0);
	uniform vec2 uv_scale = vec2(0.06, 0.06);
	uniform float wave_strength = 0.45;
	uniform float cell_size = 1.0;
	uniform float anim_time = 0.0;

	void fragment() {
		vec2 w_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 w_cell = w_pos / max(cell_size, 0.1);
		float wt = anim_time * 2.6;
		float wx = sin(w_cell.y * 0.9 + wt) * 0.6 + cos((w_cell.x - w_cell.y) * 0.65 - wt * 0.75) * 0.4;
		float wy = cos(w_cell.x * 0.9 - wt * 0.85) * 0.6 + sin((w_cell.x + w_cell.y) * 0.65 + wt * 0.7) * 0.4;
		vec2 cloud_warp = vec2(wx, wy) * (0.022 * wave_strength);
		vec2 uv1 = w_pos * uv_scale + cloud_warp + vec2(anim_time * 0.03, anim_time * 0.015);
		vec2 uv2 = w_pos * (uv_scale * 1.45) - cloud_warp * 0.8 - vec2(anim_time * 0.02, -anim_time * 0.025);
		vec3 cloud = mix(texture(tex, uv1).rgb, texture(tex, uv2).rgb, 0.45);
		ALBEDO = cloud * fow_color.rgb;
	}
	"""
	bg_base_mat.shader = bg_base_shd
	if bg_tex: bg_base_mat.set_shader_parameter("tex", bg_tex)
	bg_base_mat.set_shader_parameter("fow_color", ov.fow_zones.fow_color)
	bg_base_mesh.material_override = bg_base_mat
	bg_base_mesh.visible = false
	ov.sub_viewport.add_child(bg_base_mesh)

	bg_mesh = MeshInstance3D.new()
	var bg_plane = PlaneMesh.new()
	bg_plane.size = Vector2(8000, 8000)
	bg_mesh.mesh = bg_plane
	bg_mat = ShaderMaterial.new()
	bg_mat.render_priority = 1
	var bg_shd = Shader.new()
	bg_shd.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D tex : source_color, repeat_enable;
	uniform vec4 fow_color : source_color = vec4(0.85, 0.85, 0.9, 1.0);
	uniform vec2 uv_scale = vec2(0.06, 0.06);
	uniform float anim_time = 0.0;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);
	uniform float edge_fade = 3.0;
	uniform float edge_inset = 0.25;
	uniform float wave_strength = 0.45;
	uniform float cell_size = 1.0;

	void fragment() {
		vec2 w_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 w_cell = w_pos / max(cell_size, 0.1);
		float wt = anim_time * 2.6;
		float wx = sin(w_cell.y * 0.9 + wt) * 0.6 + cos((w_cell.x - w_cell.y) * 0.65 - wt * 0.75) * 0.4;
		float wy = cos(w_cell.x * 0.9 - wt * 0.85) * 0.6 + sin((w_cell.x + w_cell.y) * 0.65 + wt * 0.7) * 0.4;

		vec2 center = map_bounds.xy + map_bounds.zw * 0.5;
		vec2 safe_outer = max(map_bounds.zw * 0.5 - vec2(edge_inset), vec2(0.0));
		vec2 inner_half = max(safe_outer - vec2(edge_fade), vec2(0.0));

		vec2 w_pos_waved = w_pos + vec2(wx, wy) * (wave_strength * cell_size * 0.9);
		vec2 q_waved = abs(w_pos_waved - center) - inner_half;
		float dist_waved = length(max(q_waved, vec2(0.0)));

		float t = 1.0;
		if (edge_fade > 0.001) {
			t = clamp(dist_waved / edge_fade, 0.0, 1.0);
		} else {
			vec2 q_raw = abs(w_pos - center) - safe_outer;
			t = max(q_raw.x, q_raw.y) > 0.0 ? 1.0 : 0.0;
		}

		vec2 q_real = abs(w_pos - center) - safe_outer;
		float hard_outer = smoothstep(-max(edge_inset * 1.5, 0.25), 0.0, max(q_real.x, q_real.y));
		t = max(t, hard_outer);
		if (t <= 0.001) discard;

		vec2 cloud_warp = vec2(wx, wy) * (0.022 * wave_strength);
		vec2 uv1 = w_pos * uv_scale + cloud_warp + vec2(anim_time * 0.03, anim_time * 0.015);
		vec2 uv2 = w_pos * (uv_scale * 1.45) - cloud_warp * 0.8 - vec2(anim_time * 0.02, -anim_time * 0.025);
		vec3 cloud = mix(texture(tex, uv1).rgb, texture(tex, uv2).rgb, 0.45);
		float lum = dot(cloud, vec3(0.299, 0.587, 0.114));

		float edge_zone = sin(t * 3.14159265);
		float w_crest = sin(w_cell.x * 1.1 + w_cell.y * 0.75 + wt * 1.1) * 0.5 + cos(w_cell.x * 0.6 - w_cell.y * 1.2 - wt * 0.9) * 0.5;
		float wave_alpha = ((lum - 0.5) * 0.30 + w_crest * 0.18 * wave_strength) * edge_zone;
		float alpha = smoothstep(0.0, 1.0, clamp(t + wave_alpha, 0.0, 1.0));
		alpha = max(alpha, hard_outer);
		if (alpha < 0.01) discard;

		ALBEDO = cloud * fow_color.rgb;
		ALPHA = alpha;
	}
	"""
	bg_mat.shader = bg_shd
	if bg_tex: bg_mat.set_shader_parameter("tex", bg_tex)
	bg_mat.set_shader_parameter("fow_color", ov.fow_zones.fow_color)
	bg_mesh.material_override = bg_mat
	bg_mesh.visible = false
	ov.sub_viewport.add_child(bg_mesh)

	var global_mask = ov.fow_zones.get_zone_mask_tex("all")
	var puddles_mask = ov.fow_zones.get_zone_mask_tex("puddles")

	# --- 2A. НАМОКАНИЕ ---
	var wetness_shader = Shader.new()
	wetness_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

	uniform float wetness : hint_range(0.0, 1.0) = 0.0;
	uniform float darken : hint_range(0.0, 1.0) = 0.36;
	uniform float film_gloss : hint_range(0.0, 1.0) = 0.55;
	uniform float film_bumps : hint_range(0.0, 1.0) = 0.14;
	uniform float film_scale = 1.8;
	uniform vec4 tint_color : source_color = vec4(0.04, 0.06, 0.1, 0.65);

	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	varying vec3 v_world;

	float wf_hash(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * 0.1031);
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.x + p3.y) * p3.z);
	}

	float wf_noise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
		return mix(mix(wf_hash(i), wf_hash(i + vec2(1.0, 0.0)), u.x),
				mix(wf_hash(i + vec2(0.0, 1.0)), wf_hash(i + vec2(1.0, 1.0)), u.x), u.y);
	}

	float wf_smooth_fbm(vec2 p) {
		return wf_noise(p) * 0.65 + wf_noise(p * 1.9 + 7.3) * 0.35;
	}

	void vertex() {
		v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX += NORMAL * 0.001;
	}

	void fragment() {
		vec2 mask_uv = (v_world.xz - map_bounds.xy) / map_bounds.zw;
		float in_zone = 0.0;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float o = 0.004;
			float g = (
				texture(zones_mask, mask_uv).r * 2.0 +
				texture(zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			float e_m = (
				texture(effect_zones_mask, mask_uv).r * 2.0 +
				texture(effect_zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(effect_zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			in_zone = max(g, e_m);
		}

		float eff_wet = wetness * (1.0 - in_zone);
		if (eff_wet < 0.005) discard;

		float film = smoothstep(0.0, 0.5, eff_wet);
		ALBEDO = tint_color.rgb;
		ALPHA = clamp(film * darken * tint_color.a, 0.0, 1.0);
		ROUGHNESS = mix(0.85, 0.34, film_gloss * film);
		SPECULAR = 0.35 * film;

		vec2 bw = v_world.xz * film_scale;
		float e = 0.22;
		float c = wf_smooth_fbm(bw);
		vec2 gr = vec2(wf_smooth_fbm(bw + vec2(e, 0.0)) - c, wf_smooth_fbm(bw + vec2(0.0, e)) - c) / e;
		float amt = film * film_bumps * 0.22;
		vec3 wn = normalize(vec3(-gr.x * amt, 1.0, -gr.y * amt));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	"""
	wetness_mesh = MeshInstance3D.new()
	wetness_mesh.mesh = PlaneMesh.new()
	wetness_mat = ShaderMaterial.new()
	wetness_mat.shader = wetness_shader
	wetness_mat.render_priority = -4
	wetness_mat.set_shader_parameter("tint_color", current_wetness_color)
	wetness_mat.set_shader_parameter("zones_mask", global_mask)
	wetness_mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("wetness"))
	wetness_mesh.material_override = wetness_mat
	wetness_mesh.visible = false
	ov.sub_viewport.add_child(wetness_mesh)

	# --- 2B. ЛУЖИ ---
	var puddles_shader = Shader.new()
	puddles_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

	uniform float wetness : hint_range(0.0, 1.0) = 0.0;
	uniform float puddle_amount : hint_range(0.0, 1.0) = 0.5;
	uniform float puddle_scale : hint_range(0.01, 4.0) = 0.35;
	uniform float edge_softness : hint_range(0.005, 0.3) = 0.06;
	uniform float seed : hint_range(0.0, 100.0) = 0.0;

	uniform vec4 water_color : source_color = vec4(0.03, 0.04, 0.06, 1.0);
	uniform vec4 sky_color : source_color = vec4(0.35, 0.45, 0.6, 1.0);
	uniform float sky_reflection : hint_range(0.0, 2.0) = 0.78;

	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	varying vec3 v_world;

	float wf_hash(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * 0.1031);
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.x + p3.y) * p3.z);
	}

	float wf_noise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		f = f * f * (3.0 - 2.0 * f);
		return mix(mix(wf_hash(i), wf_hash(i + vec2(1.0, 0.0)), f.x),
				mix(wf_hash(i + vec2(0.0, 1.0)), wf_hash(i + vec2(1.0, 1.0)), f.x), f.y);
	}

	float wf_fbm(vec2 p) {
		float s = 0.0;
		float a = 0.5;
		for (int o = 0; o < 4; o++) {
			s += wf_noise(p) * a;
			p = p * 2.03 + 11.7;
			a *= 0.5;
		}
		return s / 0.9375;
	}

	void vertex() {
		v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX += NORMAL * 0.0015;
	}

	void fragment() {
		vec2 mask_uv = (v_world.xz - map_bounds.xy) / map_bounds.zw;
		float in_zone = 0.0;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float o = 0.004;
			float g = (
				texture(zones_mask, mask_uv).r * 2.0 +
				texture(zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			float e_m = (
				texture(effect_zones_mask, mask_uv).r * 2.0 +
				texture(effect_zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(effect_zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			in_zone = max(g, e_m);
		}

		float eff_wet = wetness * (1.0 - in_zone);
		if (eff_wet < 0.005) discard;

		vec2 w = v_world.xz + seed * 13.0;
		float field = wf_fbm(w * puddle_scale);
		float level = 1.0 - puddle_amount * 0.6 - 0.2;
		float lvl = mix(1.1, level, smoothstep(0.0, 0.8, eff_wet));
		float puddle = smoothstep(lvl, lvl + edge_softness, field);
		if (puddle < 0.01) discard;

		float a = puddle * smoothstep(0.1, 0.9, eff_wet) * 0.72 * sky_color.a;
		ALBEDO = water_color.rgb;
		ALPHA = clamp(a, 0.0, 1.0);
		ROUGHNESS = 0.02;
		SPECULAR = 0.9;

		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		float sky_cloud = wf_fbm(w * (puddle_scale * 0.65) + vec2(TIME * 0.06, TIME * 0.03));
		float refl = max(fres, 0.22 + 0.42 * sky_cloud);
		EMISSION = sky_color.rgb * sky_reflection * refl * puddle * smoothstep(0.1, 0.9, eff_wet) * sky_color.a;
	}
	"""
	puddles_mesh = MeshInstance3D.new()
	puddles_mesh.mesh = PlaneMesh.new()
	puddles_mat = ShaderMaterial.new()
	puddles_mat.shader = puddles_shader
	puddles_mat.render_priority = -3
	puddles_mat.set_shader_parameter("sky_color", current_puddles_color)
	puddles_mat.set_shader_parameter("zones_mask", global_mask)
	puddles_mat.set_shader_parameter("effect_zones_mask", puddles_mask)
	puddles_mesh.material_override = puddles_mat
	puddles_mesh.visible = false
	ov.sub_viewport.add_child(puddles_mesh)

	# --- 3. КРУГИ НА ВОДЕ ---
	var ripples_shader = Shader.new()
	ripples_shader.code = """
	shader_type spatial;
	render_mode blend_add, depth_draw_never, cull_back, shadows_disabled, specular_schlick_ggx;

	uniform float density : hint_range(0.05, 16.0) = 1.8;
	uniform float ring_size : hint_range(0.05, 5.0) = 0.5;
	uniform float speed : hint_range(0.1, 4.0) = 1.0;
	uniform float seed : hint_range(0.0, 100.0) = 0.0;

	uniform float normal_strength : hint_range(0.0, 6.0) = 4.0;
	uniform float ring_width : hint_range(0.002, 0.25) = 0.02;
	uniform float wet_roughness : hint_range(0.0, 1.0) = 0.15;
	uniform float ring_glow : hint_range(0.0, 1.5) = 0.45;
	uniform vec4 glow_color : source_color = vec4(0.7, 0.85, 1.0, 1.0);

	uniform float restrict_to_puddles = 0.0;
	uniform float puddle_wetness = 0.0;
	uniform float puddle_amount = 0.5;
	uniform float puddle_scale = 0.35;
	uniform float puddle_edge_softness = 0.06;
	uniform float puddle_seed = 0.0;

	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform sampler2D puddle_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	varying vec2 v_pos;

	float rr_hash(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * 0.1031);
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.x + p3.y) * p3.z);
	}

	vec2 rr_hash2(vec2 p) {
		vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
		p3 += dot(p3, p3.yzx + 33.33);
		return fract((p3.xx + p3.yz) * p3.zy);
	}

	float wf_noise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		f = f * f * (3.0 - 2.0 * f);
		return mix(mix(rr_hash(i), rr_hash(i + vec2(1.0, 0.0)), f.x),
				mix(rr_hash(i + vec2(0.0, 1.0)), rr_hash(i + vec2(1.0, 1.0)), f.x), f.y);
	}

	float wf_fbm(vec2 p) {
		float s = 0.0;
		float a = 0.5;
		for (int o = 0; o < 4; o++) {
			s += wf_noise(p) * a;
			p = p * 2.03 + 11.7;
			a *= 0.5;
		}
		return s / 0.9375;
	}

	void vertex() {
		v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	}

	void rr_ring(float d, float r, float w, float amp, vec2 dir, inout vec2 grad, inout float mask) {
		float x = (d - r) / max(w, 0.0005);
		float env = exp(-x * x) * amp;
		grad -= dir * x * env;
		mask += env;
	}

	void fragment() {
		vec2 mask_uv = (v_pos - map_bounds.xy) / map_bounds.zw;
		float in_zone = 0.0;
		float in_puddle_zone = 0.0;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float g = texture(zones_mask, mask_uv).r;
			in_zone = max(g, texture(effect_zones_mask, mask_uv).r);
			in_puddle_zone = max(g, texture(puddle_zones_mask, mask_uv).r);
		}
		if (in_zone > 0.5) discard;

		float puddle_mask = 1.0;
		if (restrict_to_puddles > 0.5) {
			float eff_wet = puddle_wetness * (1.0 - in_puddle_zone);
			if (eff_wet < 0.005) discard;
			vec2 w = v_pos + puddle_seed * 13.0;
			float field = wf_fbm(w * puddle_scale);
			float level = 1.0 - puddle_amount * 0.6 - 0.2;
			float lvl = mix(1.1, level, smoothstep(0.0, 0.8, eff_wet));
			puddle_mask = smoothstep(lvl, lvl + puddle_edge_softness, field) * smoothstep(0.1, 0.9, eff_wet);
			if (puddle_mask < 0.02) discard;
		}

		float cell = 1.0 / sqrt(max(density, 0.01));
		vec2 p = v_pos / cell + seed * 1.7;
		vec2 base = floor(p);
		vec2 grad = vec2(0.0);
		float mask = 0.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 id = base + vec2(float(i), float(j));
				vec2 rnd = rr_hash2(id);
				float rnd3 = rr_hash(id + 17.0);
				float size = ring_size * (0.25 + 0.75 * rnd.y * rnd.y * rnd.y);
				float life = fract(TIME * speed * 0.5 + rnd.x * 7.0 + rnd3 * 3.0);
				vec2 off = (p - (id + 0.1 + 0.8 * rnd)) * cell;
				float d = length(off);
				vec2 dir = off / max(d, 0.0001);
				float amp = pow(1.0 - life, 1.5);
				float w = ring_width * (1.0 - 0.5 * life);
				float r = size * (1.0 - pow(1.0 - life, 2.0));
				rr_ring(d, r, w, amp, dir, grad, mask);
				rr_ring(d, r * 0.78, w, amp * 0.55, dir, grad, mask);
				rr_ring(d, r * 0.58, w, amp * 0.3, dir, grad, mask);
			}
		}

		float a = clamp(mask * 1.5, 0.0, 1.0) * (1.0 - in_zone) * puddle_mask * glow_color.a;
		if (a < 0.004) discard;

		vec3 n_world = normalize(vec3(-grad.x * normal_strength * 0.35, 1.0, -grad.y * normal_strength * 0.35));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

		float rim = 0.65 + 0.35 * clamp(dot(normalize(grad + vec2(0.0001)), vec2(0.707, 0.707)) * 0.5 + 0.5, 0.0, 1.0);
		ALBEDO = vec3(0.0);
		ALPHA = a;
		ROUGHNESS = wet_roughness;
		SPECULAR = 1.0;
		EMISSION = glow_color.rgb * ring_glow * a * rim;
	}
	"""
	ripples_mesh = MeshInstance3D.new()
	ripples_mesh.mesh = PlaneMesh.new()
	ripples_mat = ShaderMaterial.new()
	ripples_mat.shader = ripples_shader
	ripples_mat.render_priority = -2
	ripples_mat.set_shader_parameter("glow_color", current_ripples_color)
	ripples_mat.set_shader_parameter("zones_mask", global_mask)
	ripples_mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("ripples"))
	ripples_mat.set_shader_parameter("puddle_zones_mask", puddles_mask)
	ripples_mesh.material_override = ripples_mat
	ripples_mesh.visible = false
	ov.sub_viewport.add_child(ripples_mesh)

	# --- 4. ТУМАН / ДЫМ ---
	fog_shader = Shader.new()
	fog_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D tex : source_color, repeat_enable;
	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);
	uniform vec4 fog_color : source_color = vec4(1.0);
	uniform vec2 scroll = vec2(0.02, 0.01);
	uniform float density = 1.0;
	uniform vec2 uv_scale = vec2(1.0, 1.0);
	uniform float uv_rotation = 0.0;

	void fragment() {
		vec2 w_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 moving_pos = w_pos - (TIME * scroll);
		float s = sin(uv_rotation);
		float c = cos(uv_rotation);
		mat2 rot_mat = mat2(vec2(c, -s), vec2(s, c));
		vec2 final_uv = rot_mat * (moving_pos * uv_scale);
		vec4 tex_c = texture(tex, final_uv);

		vec2 mask_uv = (w_pos - map_bounds.xy) / map_bounds.zw;
		float in_zone = 0.0;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float o = 0.005;
			float g = (
				texture(zones_mask, mask_uv).r * 2.0 +
				texture(zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			float e_m = (
				texture(effect_zones_mask, mask_uv).r * 2.0 +
				texture(effect_zones_mask, mask_uv + vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv - vec2(o, 0.0)).r +
				texture(effect_zones_mask, mask_uv + vec2(0.0, o)).r +
				texture(effect_zones_mask, mask_uv - vec2(0.0, o)).r
			) / 6.0;
			in_zone = max(g, e_m);
		}

		float edge = smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x) * smoothstep(0.0, 0.05, UV.y) * smoothstep(1.0, 0.95, UV.y);
		ALBEDO = fog_color.rgb;
		ALPHA = tex_c.a * fog_color.a * density * edge * (1.0 - in_zone);
	}
	"""

	var available_fogs = [
		"res://effects/smoke/smoke_01_a.png",
		"res://effects/smoke/smoke_02_a.png",
		"res://effects/smoke/smoke_04_a.png",
		"res://effects/smoke/smoke_05_a.png",
		"res://effects/smoke/smoke_06_a.png",
		"res://effects/smoke/smoke_07_a.png"
	]
	for p in available_fogs:
		if ResourceLoader.exists(p): fog_tex.append(load(p))

	var base_dir = Vector2(0.5, 0.25).normalized() * 2.0
	var base_scrolls = [
		base_dir * 0.9,
		base_dir.rotated(deg_to_rad(1.5)) * 1.1,
		base_dir.rotated(deg_to_rad(-2.0)) * 0.85,
		base_dir.rotated(deg_to_rad(3.0)) * 1.2
	]
	var base_scales = [1.5, 2.2, 2.9, 3.6]
	var base_rots = [0.1, -0.7, 1.3, -2.2]

	for i in range(4):
		var fm = MeshInstance3D.new()
		fm.mesh = PlaneMesh.new()
		var f_mat = ShaderMaterial.new()
		f_mat.render_priority = 3
		f_mat.shader = fog_shader
		if fog_tex.size() > 0:
			f_mat.set_shader_parameter("tex", fog_tex[i % fog_tex.size()])
		f_mat.set_shader_parameter("density", 1.8 / 4.0)
		f_mat.set_shader_parameter("uv_rotation", base_rots[i])
		f_mat.set_shader_parameter("fog_color", current_fog_color)
		f_mat.set_shader_parameter("zones_mask", global_mask)
		f_mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("fog"))
		fm.material_override = f_mat
		fm.visible = false
		fm.set_meta("base_scroll", base_scrolls[i])
		fm.set_meta("base_scale", base_scales[i])
		ov.sub_viewport.add_child(fm)
		fog_layers.append(fm)

	# --- 5. ДОЖДЬ (2 слоя глубины, строго вертикально вниз в центр камеры) ---
	var rain_shader = Shader.new()
	rain_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform vec4 rain_color : source_color = vec4(0.8, 0.9, 1.0, 0.5);
	uniform float alpha_mult = 1.0;
	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	void fragment() {
		vec3 w_pos3 = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cam_fade = smoothstep(2.0, 5.5, distance(w_pos3, CAMERA_POSITION_WORLD));
		if (cam_fade < 0.01) discard;
		vec2 mask_uv = (w_pos3.xz - map_bounds.xy) / map_bounds.zw;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float m = max(texture(zones_mask, mask_uv).r, texture(effect_zones_mask, mask_uv).r);
			if (m > 0.5) { discard; }
		}
		float taper = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
		float a = rain_color.a * alpha_mult * taper * cam_fade;
		if (a < 0.01) discard;
		ALBEDO = rain_color.rgb;
		ALPHA = a;
	}
	"""
	rain_mat_far = ShaderMaterial.new()
	rain_mat_far.render_priority = 4
	rain_mat_far.shader = rain_shader
	rain_mat_far.set_shader_parameter("rain_color", current_rain_color)
	rain_mat_far.set_shader_parameter("alpha_mult", 0.45)
	rain_mat_far.set_shader_parameter("zones_mask", global_mask)
	rain_mat_far.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("rain"))

	rain_mat_near = ShaderMaterial.new()
	rain_mat_near.render_priority = 4
	rain_mat_near.shader = rain_shader
	rain_mat_near.set_shader_parameter("rain_color", current_rain_color)
	rain_mat_near.set_shader_parameter("alpha_mult", 0.9)
	rain_mat_near.set_shader_parameter("zones_mask", global_mask)
	rain_mat_near.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("rain"))

	rain_particles_far = _create_rain_layer(7500, 0.72, 28.0, 38.0, Vector3(0.028, 1.15, 0.028), rain_mat_far)
	rain_particles_near = _create_rain_layer(3500, 0.48, 46.0, 62.0, Vector3(0.055, 2.1, 0.055), rain_mat_near)

	# --- 6. СНЕГОПАД И ЛИСТОПАД ---
	var sprite_particle_shader = Shader.new()
	sprite_particle_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled, cull_disabled;
	uniform sampler2D tex : source_color, filter_linear;
	uniform vec4 tint_color : source_color = vec4(1.0);
	uniform float alpha_mult = 1.0;
	uniform float spin_speed = 0.6;
	uniform float tumble_amp = 0.25;
	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	varying float v_life;

	void vertex() {
		v_life = INSTANCE_CUSTOM.y;
		float phase = INSTANCE_CUSTOM.x * 6.28318 + float(INSTANCE_ID) * 1.37;
		float a_spin = TIME * spin_speed + phase;
		float cs = cos(a_spin);
		float sn = sin(a_spin);
		vec3 v = VERTEX;
		v.xz = vec2(v.x * cs - v.z * sn, v.x * sn + v.z * cs);
		float tilt = sin(TIME * (spin_speed * 0.9) + phase * 1.7) * tumble_amp;
		float ct = cos(tilt);
		float st = sin(tilt);
		v.xy = vec2(v.x * ct - v.y * st, v.x * st + v.y * ct);
		VERTEX = v;
	}

	void fragment() {
		vec3 w_pos3 = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float cam_fade = smoothstep(3.0, 7.0, distance(w_pos3, CAMERA_POSITION_WORLD));
		float life_fade = smoothstep(0.0, 0.18, v_life) * smoothstep(1.0, 0.80, v_life);
		if (cam_fade * life_fade < 0.01) discard;

		vec2 mask_uv = (w_pos3.xz - map_bounds.xy) / map_bounds.zw;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float m = max(texture(zones_mask, mask_uv).r, texture(effect_zones_mask, mask_uv).r);
			if (m > 0.5) { discard; }
		}
		vec4 c = texture(tex, UV);
		float a = c.a * tint_color.a * alpha_mult * cam_fade * life_fade;
		if (a < 0.02) discard;
		ALBEDO = c.rgb * tint_color.rgb;
		ALPHA = a;
	}
	"""

	ground_decal_shader = Shader.new()
	ground_decal_shader.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D tex : source_color, filter_linear;
	uniform vec4 tint_color : source_color = vec4(1.0);
	uniform float fade = 1.0;
	uniform sampler2D zones_mask : filter_linear, repeat_disable;
	uniform sampler2D effect_zones_mask : filter_linear, repeat_disable;
	uniform vec4 map_bounds = vec4(-25.0, -25.0, 50.0, 50.0);

	void fragment() {
		vec2 w_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 mask_uv = (w_pos - map_bounds.xy) / map_bounds.zw;
		if (mask_uv.x >= 0.0 && mask_uv.x <= 1.0 && mask_uv.y >= 0.0 && mask_uv.y <= 1.0) {
			float m = max(texture(zones_mask, mask_uv).r, texture(effect_zones_mask, mask_uv).r);
			if (m > 0.5) discard;
		}
		vec4 c = texture(tex, UV);
		float a = c.a * tint_color.a * fade;
		if (a < 0.01) discard;
		ALBEDO = c.rgb * tint_color.rgb;
		ALPHA = a;
	}
	"""

	snow_tex = load("res://snow.png") if ResourceLoader.exists("res://snow.png") else null
	var snow_mask = ov.fow_zones.get_zone_mask_tex("snow")

	snow_mat_far = ShaderMaterial.new()
	snow_mat_far.render_priority = 4
	snow_mat_far.shader = sprite_particle_shader
	if snow_tex: snow_mat_far.set_shader_parameter("tex", snow_tex)
	snow_mat_far.set_shader_parameter("tint_color", current_snow_color)
	snow_mat_far.set_shader_parameter("alpha_mult", 0.65)
	snow_mat_far.set_shader_parameter("spin_speed", 0.35)
	snow_mat_far.set_shader_parameter("tumble_amp", 0.18)
	snow_mat_far.set_shader_parameter("zones_mask", global_mask)
	snow_mat_far.set_shader_parameter("effect_zones_mask", snow_mask)

	snow_mat_near = ShaderMaterial.new()
	snow_mat_near.render_priority = 4
	snow_mat_near.shader = sprite_particle_shader
	if snow_tex: snow_mat_near.set_shader_parameter("tex", snow_tex)
	snow_mat_near.set_shader_parameter("tint_color", current_snow_color)
	snow_mat_near.set_shader_parameter("alpha_mult", 0.95)
	snow_mat_near.set_shader_parameter("spin_speed", 0.5)
	snow_mat_near.set_shader_parameter("tumble_amp", 0.24)
	snow_mat_near.set_shader_parameter("zones_mask", global_mask)
	snow_mat_near.set_shader_parameter("effect_zones_mask", snow_mask)

	snow_particles_far = _create_drift_layer(15000, 6.5, 2.8, 4.5, 0.18, snow_mat_far, Vector3(-0.65, -0.75, 0.40), 16.0, 1.2)
	snow_particles_near = _create_drift_layer(8000, 5.0, 4.0, 6.5, 0.28, snow_mat_near, Vector3(-0.72, -0.70, 0.45), 14.0, 1.5)

	leaf1_tex = load("res://leaf_1.png") if ResourceLoader.exists("res://leaf_1.png") else null
	leaf2_tex = load("res://leaf_2.png") if ResourceLoader.exists("res://leaf_2.png") else null
	var leaves_mask = ov.fow_zones.get_zone_mask_tex("leaves")

	leaves_mat_1 = ShaderMaterial.new()
	leaves_mat_1.render_priority = 4
	leaves_mat_1.shader = sprite_particle_shader
	if leaf1_tex: leaves_mat_1.set_shader_parameter("tex", leaf1_tex)
	leaves_mat_1.set_shader_parameter("tint_color", current_leaves_color)
	leaves_mat_1.set_shader_parameter("alpha_mult", 0.95)
	leaves_mat_1.set_shader_parameter("spin_speed", 0.7)
	leaves_mat_1.set_shader_parameter("tumble_amp", 0.35)
	leaves_mat_1.set_shader_parameter("zones_mask", global_mask)
	leaves_mat_1.set_shader_parameter("effect_zones_mask", leaves_mask)

	leaves_mat_2 = ShaderMaterial.new()
	leaves_mat_2.render_priority = 4
	leaves_mat_2.shader = sprite_particle_shader
	if leaf2_tex: leaves_mat_2.set_shader_parameter("tex", leaf2_tex)
	leaves_mat_2.set_shader_parameter("tint_color", current_leaves_color)
	leaves_mat_2.set_shader_parameter("alpha_mult", 0.95)
	leaves_mat_2.set_shader_parameter("spin_speed", 0.85)
	leaves_mat_2.set_shader_parameter("tumble_amp", 0.42)
	leaves_mat_2.set_shader_parameter("zones_mask", global_mask)
	leaves_mat_2.set_shader_parameter("effect_zones_mask", leaves_mask)

	leaves_particles_1 = _create_drift_layer(5000, 6.0, 3.8, 6.5, 0.42, leaves_mat_1, Vector3(-0.85, -0.55, 0.45), 18.0, 2.0)
	leaves_particles_2 = _create_drift_layer(5000, 6.0, 3.8, 6.5, 0.42, leaves_mat_2, Vector3(-0.85, -0.55, 0.45), 18.0, 2.0)

	# --- 7. ЭЛЕКТРИЧЕСТВО, МОЛНИЯ И СЛЕДЫ ОТ УДАРА ---
	for i in range(1, 5):
		var p = "res://effects/spark/spark_%02d_a.png" % i
		if ResourceLoader.exists(p): elec_tex.append(load(p))

	if ResourceLoader.exists("res://lightning_impact.png"):
		impact_scorch_tex = load("res://lightning_impact.png")

	elec_sprite = Sprite3D.new()
	elec_sprite.axis = Vector3.AXIS_Y
	elec_sprite.transparent = true
	elec_sprite.shaded = false
	elec_sprite.modulate.a = 0
	ov.sub_viewport.add_child(elec_sprite)

	lightning_shader = Shader.new()
	lightning_shader.code = """
	shader_type spatial;
	render_mode blend_add, depth_draw_never, unshaded, shadows_disabled, cull_disabled;

	uniform vec3 Main_Color : source_color = vec3(1.0);
	uniform vec3 Effect_Color : source_color = vec3(0.35, 0.55, 1.0);

	uniform int Octave_Count : hint_range(1, 20) = 8;
	uniform float Amp_Start = 0.5;
	uniform float Amp_Coeff = 0.5;
	uniform float Freq_Coeff = 2.0;
	uniform float Speed = 3.5;

	uniform float Y_Size = 4.0;
	uniform float X_Size = 1.6;

	uniform float Emission_Power = 2.2;
	uniform float fade = 1.0;
	uniform float seed = 0.0;

	float Hash12(vec2 UV_) {
		return fract(cos(mod(dot(UV_, vec2(13.9898, 8.141)), 3.14)) * 43758.5453);
	}

	vec2 Hash22(vec2 UV_) {
		UV_ = vec2(dot(UV_, vec2(127.1, 311.7)), dot(UV_, vec2(269.5, 183.3)));
		return 2.0 * fract(sin(UV_) * 43758.5453123);
	}

	float Noise(vec2 UV_) {
		vec2 IUV = floor(UV_);
		vec2 FUV = fract(UV_);
		vec2 Blur = smoothstep(0.0, 1.0, FUV);

		float A = dot(Hash22(IUV + vec2(0.0, 0.0)), FUV - vec2(0.0, 0.0));
		float B = dot(Hash22(IUV + vec2(1.0, 0.0)), FUV - vec2(1.0, 0.0));
		float C = dot(Hash22(IUV + vec2(0.0, 1.0)), FUV - vec2(0.0, 1.0));
		float D = dot(Hash22(IUV + vec2(1.0, 1.0)), FUV - vec2(1.0, 1.0));

		float Mix_X1 = mix(A, B, Blur.x);
		float Mix_X2 = mix(C, D, Blur.x);
		return mix(Mix_X1, Mix_X2, Blur.y) + 0.5;
	}

	float FBM(vec2 UV_) {
		float Value = 0.0;
		float Amplitude = Amp_Start;
		for (int Index = 0; Index < Octave_Count; Index++) {
			Value += Amplitude * Noise(UV_);
			UV_ *= Freq_Coeff;
			Amplitude *= Amp_Coeff;
		}
		return Value;
	}

	void fragment() {
		vec2 Modified_UV = 2.0 * UV - 1.0;
		Modified_UV.y *= Y_Size;
		Modified_UV.x *= X_Size;

		Modified_UV.x -= Amp_Start;
		Modified_UV += FBM(Modified_UV + vec2(seed * 7.3, TIME * Speed + seed * 3.1));
		Modified_UV.x += 0.5 - Amp_Coeff;

		float Dist = max(abs(Modified_UV.x), 0.004);
		float end_fade = smoothstep(0.0, 0.08, UV.y) * smoothstep(1.0, 0.92, UV.y);
		float side_fade = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
		float mask = end_fade * side_fade * fade;

		float flicker = mix(0.022, 0.068, Hash12(vec2(floor(TIME * 28.0) + seed, seed + 1.7)));
		float glow = (flicker / Dist) * mask;
		float core = smoothstep(0.06, 0.012, Dist) * mask * 1.4;

		vec3 Final_Color = (Effect_Color * glow + Main_Color * core) * Emission_Power;
		float alpha = clamp(max(Final_Color.r, max(Final_Color.g, Final_Color.b)), 0.0, 1.0);
		if (alpha < 0.01) discard;

		ALBEDO = Final_Color;
		ALPHA = alpha;
	}
	"""

	impact_flash_shader = Shader.new()
	impact_flash_shader.code = """
	shader_type spatial;
	render_mode blend_add, depth_draw_never, unshaded, shadows_disabled;
	uniform vec4 flash_color : source_color = vec4(0.6, 0.8, 1.0, 1.0);
	uniform float fade = 1.0;

	void fragment() {
		vec2 p = UV * 2.0 - 1.0;
		float d = length(p);
		if (d > 1.0) discard;
		float core = exp(-d * d * 9.0);
		float halo = pow(1.0 - d, 2.2) * 0.65;
		float a = (core + halo) * fade * flash_color.a;
		if (a < 0.01) discard;
		ALBEDO = mix(flash_color.rgb, vec3(1.0), core * 0.75) * 1.8;
		ALPHA = clamp(a, 0.0, 1.0);
	}
	"""

	impact_scorch_shader = ground_decal_shader

	light_omni = OmniLight3D.new()
	light_omni.light_energy = 0
	light_omni.omni_range = 80.0
	ov.sub_viewport.add_child(light_omni)


func _create_rain_layer(amt: int, life: float, v_min: float, v_max: float, box_sz: Vector3, mat: ShaderMaterial) -> GPUParticles3D:
	var rp = GPUParticles3D.new()
	rp.amount = amt
	rp.lifetime = life
	rp.preprocess = life
	rp.visibility_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))

	var r_mat = ParticleProcessMaterial.new()
	r_mat.particle_flag_align_y = true
	r_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	r_mat.emission_box_extents = Vector3(60, 4, 60)
	r_mat.direction = Vector3(0.0, -1.0, 0.0)
	r_mat.spread = 1.5
	r_mat.gravity = Vector3.ZERO
	r_mat.initial_velocity_min = v_min
	r_mat.initial_velocity_max = v_max
	rp.process_material = r_mat

	var r_mesh = BoxMesh.new()
	r_mesh.size = box_sz
	r_mesh.material = mat
	rp.draw_pass_1 = r_mesh
	rp.visible = false
	ov.sub_viewport.add_child(rp)
	return rp


func _create_drift_layer(amt: int, life: float, v_min: float, v_max: float, plane_sz: float, mat: ShaderMaterial, dir: Vector3, spread_deg: float, turb_strength: float) -> GPUParticles3D:
	var rp = GPUParticles3D.new()
	rp.amount = amt
	rp.lifetime = life
	rp.preprocess = life
	rp.visibility_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))

	var p_mat = ParticleProcessMaterial.new()
	p_mat.particle_flag_rotate_y = true
	p_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p_mat.emission_box_extents = Vector3(60, 4, 60)
	p_mat.direction = dir.normalized()
	p_mat.spread = spread_deg
	p_mat.gravity = Vector3.ZERO
	p_mat.initial_velocity_min = v_min
	p_mat.initial_velocity_max = v_max
	p_mat.angle_min = -180.0
	p_mat.angle_max = 180.0
	p_mat.angular_velocity_min = -20.0
	p_mat.angular_velocity_max = 20.0
	p_mat.scale_min = 0.65
	p_mat.scale_max = 1.35
	p_mat.turbulence_enabled = true
	p_mat.turbulence_noise_strength = turb_strength
	p_mat.turbulence_noise_scale = 2.5
	rp.process_material = p_mat

	var pm = PlaneMesh.new()
	pm.size = Vector2(plane_sz, plane_sz)
	pm.material = mat
	rp.draw_pass_1 = pm
	rp.visible = false
	ov.sub_viewport.add_child(rp)
	return rp


func _trigger_elec() -> void:
	if elec_tex.size() == 0:
		return
	var spawn_x = 0.0; var spawn_z = 0.0; var valid = false
	for i in range(10):
		spawn_x = ov.map_x + randf_range(-ov.map_w / 2.0, ov.map_w / 2.0)
		spawn_z = ov.map_z + randf_range(-ov.map_h / 2.0, ov.map_h / 2.0)
		if not ov.fow_zones.is_in_zone(spawn_x, spawn_z, "elec"):
			valid = true; break
	if not valid:
		return

	elec_sprite.texture = elec_tex[randi() % elec_tex.size()]
	elec_sprite.position = Vector3(spawn_x, ov.map_y + 0.05, spawn_z)
	elec_sprite.rotation.y = randf_range(0, TAU)
	var s = ov.grid_size * randf_range(2.0, 4.0)
	elec_sprite.scale = Vector3(s, s, s)
	elec_sprite.modulate = elec_color
	elec_sprite.modulate.a = 1.0
	var tw = create_tween()
	tw.tween_property(elec_sprite, "modulate:a", 0.0, 0.15)


func _spawn_lightning_bolt(p_start: Vector3, p_end: Vector3, width: float, y_scale: float) -> ShaderMaterial:
	var diff = Vector2(p_end.x - p_start.x, p_end.z - p_start.z)
	var length = max(diff.length(), 0.2)

	var mesh_inst = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(width, length)
	mesh_inst.mesh = pm

	var mat = ShaderMaterial.new()
	mat.shader = lightning_shader
	mat.render_priority = 4
	mat.set_shader_parameter("Main_Color", Vector3(1.0, 1.0, 1.0))
	mat.set_shader_parameter("Effect_Color", Vector3(light_color.r, light_color.g, light_color.b))
	mat.set_shader_parameter("Y_Size", y_scale)
	mat.set_shader_parameter("X_Size", 1.55)
	mat.set_shader_parameter("seed", randf_range(0.0, 100.0))
	mat.set_shader_parameter("fade", 1.0)
	mesh_inst.material_override = mat

	var mid = (p_start + p_end) * 0.5
	mesh_inst.position = Vector3(mid.x, ov.map_y + 0.42, mid.z)
	mesh_inst.rotation = Vector3(0.0, atan2(diff.x, diff.y), 0.0)
	ov.sub_viewport.add_child(mesh_inst)
	mat.set_meta("owner_mesh", mesh_inst)
	return mat


func _spawn_lightning_scorch(wx: float, wz: float) -> void:
	if not impact_scorch_tex:
		return
	var scorch = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	var sz = max(ov.grid_size * randf_range(2.4, 3.6), 1.4)
	pm.size = Vector2(sz, sz)
	scorch.mesh = pm
	scorch.position = Vector3(wx, ov.map_y + 0.019, wz)
	scorch.rotation.y = randf_range(0.0, TAU)

	var bounds = Vector4(ov.map_x - ov.map_w * 0.5, ov.map_z - ov.map_h * 0.5, max(ov.map_w, 0.001), max(ov.map_h, 0.001))
	var mat = ShaderMaterial.new()
	mat.shader = impact_scorch_shader
	mat.render_priority = -1
	mat.set_shader_parameter("tex", impact_scorch_tex)
	mat.set_shader_parameter("tint_color", light_impact_color)
	mat.set_shader_parameter("fade", 1.0)
	mat.set_shader_parameter("map_bounds", bounds)
	mat.set_shader_parameter("zones_mask", ov.fow_zones.get_zone_mask_tex("all"))
	mat.set_shader_parameter("effect_zones_mask", ov.fow_zones.get_zone_mask_tex("light"))
	scorch.material_override = mat
	ov.sub_viewport.add_child(scorch)

	var tw = create_tween()
	tw.tween_method(func(v):
		if is_instance_valid(mat):
			mat.set_shader_parameter("fade", v)
	, 1.0, 0.0, 10.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(scorch.queue_free)


func _trigger_light() -> void:
	var vp_size = ov.sub_viewport.size
	var spawn_x = 0.0; var spawn_z = 0.0; var valid = false
	for i in range(15):
		var rand_screen_pos = Vector2(randf_range(0, vp_size.x), randf_range(0, vp_size.y))
		var hit = ov.raycast_to_map(rand_screen_pos, ov.camera)
		if hit != null:
			if hit.x >= ov.map_x - ov.map_w / 2.0 and hit.x <= ov.map_x + ov.map_w / 2.0 and hit.z >= ov.map_z - ov.map_h / 2.0 and hit.z <= ov.map_z + ov.map_h / 2.0:
				if not ov.fow_zones.is_in_zone(hit.x, hit.z, "light"):
					spawn_x = hit.x; spawn_z = hit.z; valid = true; break
	if not valid:
		return

	_spawn_lightning_scorch(spawn_x, spawn_z)

	if ResourceLoader.exists("res://sound/lightning_strike.mp3"):
		var strike_audio = AudioStreamPlayer.new()
		strike_audio.stream = load("res://sound/lightning_strike.mp3")
		add_child(strike_audio)
		strike_audio.play()
		strike_audio.finished.connect(strike_audio.queue_free)

	if screen_flash:
		screen_flash.color = light_color
		screen_flash.color.a = 0.5
		var tw_flash = create_tween()
		tw_flash.tween_property(screen_flash, "color:a", 0.0, 0.65)

	light_omni.position = Vector3(spawn_x, ov.map_y + 5.0, spawn_z)
	light_omni.light_color = light_color
	light_omni.light_energy = 15.0
	var tw_f = create_tween()
	tw_f.tween_property(light_omni, "light_energy", 0.0, 1.0)

	var impact = Vector3(spawn_x, ov.map_y + 0.42, spawn_z)
	var mats: Array[ShaderMaterial] = []

	var top_hit = ov.raycast_to_map(Vector2(randf_range(vp_size.x * 0.15, vp_size.x * 0.85), -vp_size.y * 0.15), ov.camera)
	var sky_start: Vector3
	if top_hit != null:
		sky_start = Vector3(top_hit.x, ov.map_y + 0.42, top_hit.z)
	else:
		var sky_angle = randf_range(-PI * 0.75, -PI * 0.25)
		var main_len = max(ov.camera.size * 1.4, ov.grid_size * 22.0)
		sky_start = impact + Vector3(cos(sky_angle) * main_len, 0.0, sin(sky_angle) * main_len)

	mats.append(_spawn_lightning_bolt(sky_start, impact, max(ov.grid_size * 3.2, 1.5), 4.6))

	var branch_count = randi_range(2, 3)
	for b in range(branch_count):
		var b_angle = randf_range(0.0, TAU)
		var b_len = ov.grid_size * randf_range(3.5, 7.5)
		var b_end = impact + Vector3(cos(b_angle) * b_len, 0.0, sin(b_angle) * b_len)
		mats.append(_spawn_lightning_bolt(impact, b_end, max(ov.grid_size * 2.0, 1.0), 3.0))

	var flash_mesh = MeshInstance3D.new()
	var f_pm = PlaneMesh.new()
	var f_sz = max(ov.grid_size * 7.0, 3.2)
	f_pm.size = Vector2(f_sz, f_sz)
	flash_mesh.mesh = f_pm
	flash_mesh.position = Vector3(spawn_x, ov.map_y + 0.41, spawn_z)
	var f_mat = ShaderMaterial.new()
	f_mat.shader = impact_flash_shader
	f_mat.render_priority = 4
	f_mat.set_shader_parameter("flash_color", light_color)
	f_mat.set_shader_parameter("fade", 1.0)
	flash_mesh.material_override = f_mat
	ov.sub_viewport.add_child(flash_mesh)

	var set_fade = func(v: float):
		for m in mats:
			if is_instance_valid(m):
				m.set_shader_parameter("fade", v)
		if is_instance_valid(f_mat):
			f_mat.set_shader_parameter("fade", v)

	var cleanup = func():
		for m in mats:
			if is_instance_valid(m) and m.has_meta("owner_mesh"):
				var node = m.get_meta("owner_mesh")
				if is_instance_valid(node):
					node.queue_free()
		if is_instance_valid(flash_mesh):
			flash_mesh.queue_free()

	var tw = create_tween()
	tw.tween_method(set_fade, 1.0, 0.25, 0.08)
	tw.tween_method(set_fade, 0.25, 1.0, 0.06)
	tw.tween_method(set_fade, 1.0, 0.0, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(cleanup)


func _on_weather_variant_changed(effect: String, variant: int) -> void:
	if effect == "leaves":
		leaves_variant = variant
		_update_leaves_visibility()


func _on_weather_intensity_changed(effect: String, val: float) -> void:
	match effect:
		"rain":
			rain_intensity = val
			if rain_particles_far: rain_particles_far.amount = max(200, int(12000 * val))
			if rain_particles_near: rain_particles_near.amount = max(100, int(6000 * val))
		"snow":
			snow_intensity = val
			if snow_particles_far: snow_particles_far.amount = max(100, int(30000 * val))
			if snow_particles_near: snow_particles_near.amount = max(60, int(16000 * val))
		"leaves":
			leaves_intensity = val
			var amt = max(40, int(10000 * val))
			if leaves_particles_1: leaves_particles_1.amount = amt
			if leaves_particles_2: leaves_particles_2.amount = amt
		"puddles":
			puddles_intensity = val
			_update_ground_wetness_scale()
		"wetness":
			wetness_intensity = val
			_update_ground_wetness_scale()
		"ripples":
			ripples_intensity = val
			_update_ground_wetness_scale()
		"fog":
			fog_speed = val
			for fm in fog_layers:
				if fm and fm.material_override:
					var bs = fm.get_meta("base_scroll")
					fm.material_override.set_shader_parameter("scroll", bs * (val * 2.5))
		"elec": elec_intensity = val
		"light": light_intensity = val


func _on_weather_toggled(effect: String, is_on: bool) -> void:
	match effect:
		"rain":
			is_rain_on = is_on
			if rain_particles_far:
				rain_particles_far.emitting = is_on
				rain_particles_far.visible = ov.is_map_enabled and is_on
			if rain_particles_near:
				rain_particles_near.emitting = is_on
				rain_particles_near.visible = ov.is_map_enabled and is_on
		"snow":
			is_snow_on = is_on
			if snow_particles_far:
				snow_particles_far.emitting = is_on
				snow_particles_far.visible = ov.is_map_enabled and is_on
			if snow_particles_near:
				snow_particles_near.emitting = is_on
				snow_particles_near.visible = ov.is_map_enabled and is_on
		"leaves":
			is_leaves_on = is_on
			_update_leaves_visibility()
		"puddles":
			is_puddles_on = is_on
			if puddles_mesh and is_on:
				puddles_mesh.visible = ov.is_map_enabled
			if ripples_mat:
				ripples_mat.set_shader_parameter("restrict_to_puddles", 1.0 if (is_puddles_on or current_puddles_level > 0.005) else 0.0)
		"wetness":
			is_wetness_on = is_on
			if wetness_mesh and is_on:
				wetness_mesh.visible = ov.is_map_enabled
		"ripples":
			is_ripples_on = is_on
			if ripples_mesh:
				ripples_mesh.visible = ov.is_map_enabled and is_on
		"fog":
			is_fog_on = is_on
			for fm in fog_layers: fm.visible = ov.is_map_enabled and is_on
		"elec":
			is_elec_on = is_on
			if not is_on: elec_sprite.modulate.a = 0
		"light":
			is_light_on = is_on
			if not is_on and screen_flash: screen_flash.color.a = 0


func _on_weather_color_changed(effect: String, color: Color) -> void:
	match effect:
		"rain":
			current_rain_color = color
			if rain_mat_far: rain_mat_far.set_shader_parameter("rain_color", color)
			if rain_mat_near: rain_mat_near.set_shader_parameter("rain_color", color)
		"snow":
			current_snow_color = color
			if snow_mat_far: snow_mat_far.set_shader_parameter("tint_color", color)
			if snow_mat_near: snow_mat_near.set_shader_parameter("tint_color", color)
		"leaves":
			current_leaves_color = color
			if leaves_mat_1: leaves_mat_1.set_shader_parameter("tint_color", color)
			if leaves_mat_2: leaves_mat_2.set_shader_parameter("tint_color", color)
		"puddles":
			current_puddles_color = color
			if puddles_mat: puddles_mat.set_shader_parameter("sky_color", color)
		"wetness":
			current_wetness_color = color
			if wetness_mat: wetness_mat.set_shader_parameter("tint_color", color)
		"ripples":
			current_ripples_color = color
			if ripples_mat: ripples_mat.set_shader_parameter("glow_color", color)
		"fog":
			current_fog_color = color
			for fm in fog_layers:
				if fm and fm.material_override:
					fm.material_override.set_shader_parameter("fog_color", current_fog_color)
		"elec": elec_color = color
		"light": light_color = color
		"light_impact": light_impact_color = color
