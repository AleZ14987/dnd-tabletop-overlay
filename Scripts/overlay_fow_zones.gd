extends Node

const MASK_RES: int = 512
const ZONE_KEYS: Array[String] = ["all", "rain", "puddles", "wetness", "ripples", "snow", "leaves", "fog", "elec", "light"]
const ZONE_COLORS: Dictionary = {
	"all": Color(1.0, 0.5, 0.0, 0.45),
	"rain": Color(0.25, 0.65, 1.0, 0.48),
	"puddles": Color(0.15, 0.85, 0.85, 0.48),
	"wetness": Color(0.45, 0.45, 0.95, 0.48),
	"ripples": Color(0.55, 0.95, 1.0, 0.48),
	"snow": Color(0.85, 0.95, 1.0, 0.48),
	"leaves": Color(0.85, 0.55, 0.15, 0.48),
	"fog": Color(0.85, 0.85, 0.85, 0.48),
	"elec": Color(0.85, 0.35, 1.0, 0.48),
	"light": Color(1.0, 0.9, 0.2, 0.48)
}

var ov

var zone_imgs: Dictionary = {}
var zone_texs: Dictionary = {}
var active_zone_target: String = "all"

var zones_mask_img: Image
var zones_mask_tex: ImageTexture
var zones_visual_mesh: MeshInstance3D
var zones_visual_mat: ShaderMaterial

var fow_mask_img: Image
var fow_mask_tex: ImageTexture
var fow_mesh: MeshInstance3D
var fow_mat: ShaderMaterial
var gm_fow_outline_mesh: MeshInstance3D
var gm_fow_outline_mat: ShaderMaterial

var is_editing_zones: bool = false
var is_fow_on: bool = true
var is_editing_fow: bool = false
var fow_color: Color = Color(0.85, 0.85, 0.9, 1.0)
var fow_speed: float = 0.3
var fow_time: float = 0.0

var zone_tool_mode: String = "brush"
var zone_brush_size: int = 2
var is_painting: bool = false
var is_erasing: bool = false
var last_paint_world: Vector2 = Vector2.ZERO
var has_last_paint: bool = false

var is_dragging_rect: bool = false
var rect_is_erasing: bool = false
var rect_start_world: Vector2 = Vector2.ZERO

var tool_preview_mesh: MeshInstance3D
var tool_preview_mat: StandardMaterial3D


func setup(overlay_ref) -> void:
	ov = overlay_ref

	for k in ZONE_KEYS:
		var img := Image.create_empty(MASK_RES, MASK_RES, false, Image.FORMAT_L8)
		img.fill(Color.BLACK)
		zone_imgs[k] = img
		zone_texs[k] = ImageTexture.create_from_image(img)

	zones_mask_img = zone_imgs["all"]
	zones_mask_tex = zone_texs["all"]

	fow_mask_img = Image.create_empty(MASK_RES, MASK_RES, false, Image.FORMAT_L8)
	fow_mask_img.fill(Color.BLACK)
	fow_mask_tex = ImageTexture.create_from_image(fow_mask_img)

	_build_meshes()

	Events.edit_zones_toggled.connect(_on_edit_zones_toggled)
	Events.zone_target_changed.connect(_on_zone_target_changed)
	Events.zones_loaded.connect(_on_zones_loaded)
	Events.zones_clear_requested.connect(_on_zones_clear_requested)
	Events.zone_tool_changed.connect(_on_zone_tool_changed)

	Events.fow_toggled.connect(_on_fow_toggled)
	Events.fow_edit_toggled.connect(_on_fow_edit_toggled)
	Events.fow_color_changed.connect(_on_fow_color_changed)
	Events.fow_speed_changed.connect(func(v): fow_speed = v)
	Events.fow_fill_requested.connect(_on_fow_fill_requested)
	Events.fow_loaded.connect(_on_fow_loaded)


func get_zone_mask_tex(key: String) -> ImageTexture:
	if zone_texs.has(key):
		return zone_texs[key]
	return zone_texs["all"]


func is_editing() -> bool:
	return is_editing_zones or is_editing_fow


func tick(delta: float) -> void:
	if not ov.is_map_enabled:
		return
	fow_time += delta * fow_speed
	if fow_mat:
		fow_mat.set_shader_parameter("anim_time", fow_time)
	if ov.weather:
		ov.weather.set_fow_time(fow_time)


func set_map_visible(is_enabled: bool) -> void:
	if fow_mesh:
		fow_mesh.visible = is_enabled and is_fow_on
	if gm_fow_outline_mesh:
		gm_fow_outline_mesh.visible = is_enabled and (is_fow_on or is_editing_fow)
	if zones_visual_mesh:
		zones_visual_mesh.visible = is_enabled and is_editing_zones
	if tool_preview_mesh and not is_enabled:
		tool_preview_mesh.visible = false


func is_in_zone(wx: float, wz: float, effect_key: String = "all") -> bool:
	var px = _world_to_mask_px(wx, wz)
	if px.x < 0 or px.x >= MASK_RES or px.y < 0 or px.y >= MASK_RES:
		return false
	if (zone_imgs["all"] as Image).get_pixel(px.x, px.y).r > 0.5:
		return true
	if effect_key != "all" and zone_imgs.has(effect_key):
		return (zone_imgs[effect_key] as Image).get_pixel(px.x, px.y).r > 0.5
	return false


func update_bounds() -> void:
	if zones_visual_mesh:
		(zones_visual_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		zones_visual_mesh.position = Vector3(ov.map_x, ov.map_y + 0.14, ov.map_z)
	if fow_mesh:
		(fow_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		fow_mesh.position = Vector3(ov.map_x, ov.map_y + 0.48, ov.map_z)
	if gm_fow_outline_mesh:
		(gm_fow_outline_mesh.mesh as PlaneMesh).size = Vector2(ov.map_w, ov.map_h)
		gm_fow_outline_mesh.position = Vector3(ov.map_x, ov.map_y + 0.48, ov.map_z)
	update_blur()


func update_blur() -> void:
	var c_size = max(ov.grid_size, 0.1)
	if fow_mat:
		var blur_radius_world = max(ov.grid_size * ov.fow_blur_cells * 0.5, 0.3)
		var blur_uv = Vector2(blur_radius_world / max(ov.map_w, 0.001), blur_radius_world / max(ov.map_h, 0.001))
		var wave_world = ov.grid_size * ov.fow_wave_strength
		var wave_uv_amp = Vector2(wave_world / max(ov.map_w, 0.001), wave_world / max(ov.map_h, 0.001))
		fow_mat.set_shader_parameter("blur_uv", blur_uv)
		fow_mat.set_shader_parameter("wave_uv_amp", wave_uv_amp)
		fow_mat.set_shader_parameter("wave_strength", ov.fow_wave_strength)
		fow_mat.set_shader_parameter("cell_size", c_size)
	if gm_fow_outline_mat:
		var b_world = max(ov.grid_size * 0.14, 0.12)
		var b_uv = Vector2(
			max(b_world / max(ov.map_w, 0.001), 0.003),
			max(b_world / max(ov.map_h, 0.001), 0.003)
		)
		gm_fow_outline_mat.set_shader_parameter("border_uv", b_uv)
	if ov.weather:
		ov.weather.update_edge_fog()


func handle_pointer_event(event: InputEvent, active_cam: Camera3D) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		return

	var target_img: Image = zone_imgs[active_zone_target] if is_editing_zones else fow_mask_img
	var target_tex: ImageTexture = zone_texs[active_zone_target] if is_editing_zones else fow_mask_tex

	if event is InputEventMouseMotion:
		_update_tool_preview(event.position, active_cam)
		if zone_tool_mode == "brush" and (is_painting or is_erasing):
			var hit = ov.raycast_to_map(event.position, active_cam)
			if hit != null:
				var cur_w = Vector2(hit.x, hit.z)
				var col = Color.WHITE if is_painting else Color.BLACK
				if has_last_paint:
					_paint_stroke(target_img, target_tex, last_paint_world, cur_w, col)
				else:
					_paint_brush_at(target_img, cur_w, col)
					target_tex.update(target_img)
				last_paint_world = cur_w
				has_last_paint = true
		return

	if event is InputEventMouseButton:
		var is_lmb = (event.button_index == MOUSE_BUTTON_LEFT)
		var is_rmb = (event.button_index == MOUSE_BUTTON_RIGHT)
		if not is_lmb and not is_rmb:
			return

		var hit = ov.raycast_to_map(event.position, active_cam)
		if zone_tool_mode == "brush":
			if event.pressed:
				if is_lmb: is_painting = true; is_erasing = false
				elif is_rmb: is_erasing = true; is_painting = false
				if hit != null:
					var cur_w = Vector2(hit.x, hit.z)
					_paint_brush_at(target_img, cur_w, Color.WHITE if is_lmb else Color.BLACK)
					target_tex.update(target_img)
					last_paint_world = cur_w
					has_last_paint = true
			else:
				var was_active = is_painting or is_erasing
				if is_lmb: is_painting = false
				if is_rmb: is_erasing = false
				has_last_paint = false
				if was_active:
					if is_editing_zones: _save_zones_mask()
					else: _save_fow_mask()
		else:
			if event.pressed:
				if hit != null:
					is_dragging_rect = true
					rect_is_erasing = is_rmb
					rect_start_world = Vector2(hit.x, hit.z)
			else:
				if is_dragging_rect and ((is_lmb and not rect_is_erasing) or (is_rmb and rect_is_erasing)):
					if hit != null:
						var col = Color.BLACK if rect_is_erasing else Color.WHITE
						_paint_rect_world(target_img, target_tex, rect_start_world, Vector2(hit.x, hit.z), col)
						if is_editing_zones: _save_zones_mask()
						else: _save_fow_mask()
					is_dragging_rect = false
		_update_tool_preview(event.position, active_cam)


func _build_meshes() -> void:
	zones_visual_mesh = MeshInstance3D.new()
	zones_visual_mesh.mesh = PlaneMesh.new()
	zones_visual_mesh.layers = 4
	var zv_shd = Shader.new()
	zv_shd.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D mask_tex : filter_linear, repeat_disable;
	uniform sampler2D global_mask_tex : filter_linear, repeat_disable;
	uniform vec4 tint : source_color = vec4(1.0, 0.5, 0.0, 0.45);
	uniform float show_global_bg = 0.0;
	void fragment() {
		float m = texture(mask_tex, UV).r;
		float g = texture(global_mask_tex, UV).r * show_global_bg;
		if (m < 0.05 && g < 0.05) discard;
		vec3 col = m >= 0.05 ? tint.rgb : vec3(1.0, 0.5, 0.0);
		float a = max(m * tint.a, g * 0.22);
		ALBEDO = col;
		ALPHA = a;
	}
	"""
	zones_visual_mat = ShaderMaterial.new()
	zones_visual_mat.shader = zv_shd
	zones_visual_mat.set_shader_parameter("mask_tex", zone_texs["all"])
	zones_visual_mat.set_shader_parameter("global_mask_tex", zone_texs["all"])
	zones_visual_mat.set_shader_parameter("tint", ZONE_COLORS["all"])
	zones_visual_mat.set_shader_parameter("show_global_bg", 0.0)
	zones_visual_mat.render_priority = 6
	zones_visual_mesh.material_override = zones_visual_mat
	zones_visual_mesh.visible = false
	ov.sub_viewport.add_child(zones_visual_mesh)

	fow_mesh = MeshInstance3D.new()
	fow_mesh.mesh = PlaneMesh.new()
	fow_mesh.layers = 2
	var fow_shd = Shader.new()
	fow_shd.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D tex : source_color, repeat_enable;
	uniform sampler2D mask_tex : filter_linear, repeat_disable;
	uniform vec4 fow_color : source_color = vec4(0.85, 0.85, 0.9, 1.0);
	uniform vec2 uv_scale = vec2(0.06, 0.06);
	uniform vec2 blur_uv = vec2(0.03, 0.03);
	uniform vec2 wave_uv_amp = vec2(0.008, 0.008);
	uniform float wave_strength = 0.45;
	uniform float cell_size = 1.0;
	uniform float anim_time = 0.0;

	void fragment() {
		vec2 w_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
		vec2 w_cell = w_pos / max(cell_size, 0.1);
		float wt = anim_time * 2.6;

		float wx = sin(w_cell.y * 0.9 + wt) * 0.6 + cos((w_cell.x - w_cell.y) * 0.65 - wt * 0.75) * 0.4;
		float wy = cos(w_cell.x * 0.9 - wt * 0.85) * 0.6 + sin((w_cell.x + w_cell.y) * 0.65 + wt * 0.7) * 0.4;
		vec2 base_uv = clamp(UV + vec2(wx, wy) * wave_uv_amp, vec2(0.0), vec2(1.0));

		float m = texture(mask_tex, base_uv).r * 0.08;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.78539816;
			vec2 dir = vec2(cos(a), sin(a));
			m += texture(mask_tex, clamp(base_uv + dir * blur_uv * 0.25, vec2(0.0), vec2(1.0))).r * 0.035;
		}
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.52359877 + 0.26179938;
			vec2 dir = vec2(cos(a), sin(a));
			m += texture(mask_tex, clamp(base_uv + dir * blur_uv * 0.50, vec2(0.0), vec2(1.0))).r * 0.025;
		}
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.52359877;
			vec2 dir = vec2(cos(a), sin(a));
			m += texture(mask_tex, clamp(base_uv + dir * blur_uv * 0.75, vec2(0.0), vec2(1.0))).r * 0.0175;
		}
		for (int i = 0; i < 16; i++) {
			float a = float(i) * 0.39269908 + 0.19634954;
			vec2 dir = vec2(cos(a), sin(a));
			m += texture(mask_tex, clamp(base_uv + dir * blur_uv, vec2(0.0), vec2(1.0))).r * 0.008125;
		}

		vec2 cloud_warp = vec2(wx, wy) * (0.022 * wave_strength);
		vec2 uv1 = w_pos * uv_scale + cloud_warp + vec2(anim_time * 0.03, anim_time * 0.015);
		vec2 uv2 = w_pos * (uv_scale * 1.45) - cloud_warp * 0.8 - vec2(anim_time * 0.02, -anim_time * 0.025);
		vec3 cloud = mix(texture(tex, uv1).rgb, texture(tex, uv2).rgb, 0.45);
		float lum = dot(cloud, vec3(0.299, 0.587, 0.114));

		float edge_zone = sin(clamp(m, 0.0, 1.0) * 3.14159265);
		float w_crest = sin(w_cell.x * 1.1 + w_cell.y * 0.75 + wt * 1.1) * 0.5 + cos(w_cell.x * 0.6 - w_cell.y * 1.2 - wt * 0.9) * 0.5;
		float border_wave = ((lum - 0.5) * 0.30 + w_crest * 0.16 * wave_strength) * edge_zone;

		float hidden = smoothstep(0.0, 1.0, clamp(1.0 - (m + border_wave), 0.0, 1.0));
		if (hidden < 0.01) discard;

		ALBEDO = cloud * fow_color.rgb;
		ALPHA = hidden * fow_color.a;
	}
	"""
	fow_mat = ShaderMaterial.new()
	fow_mat.shader = fow_shd
	fow_mat.render_priority = 5
	if ResourceLoader.exists("res://fogofwar.jpg"):
		fow_mat.set_shader_parameter("tex", load("res://fogofwar.jpg"))
	fow_mat.set_shader_parameter("mask_tex", fow_mask_tex)
	fow_mat.set_shader_parameter("fow_color", fow_color)
	fow_mesh.material_override = fow_mat
	fow_mesh.visible = false
	ov.sub_viewport.add_child(fow_mesh)

	gm_fow_outline_mesh = MeshInstance3D.new()
	gm_fow_outline_mesh.mesh = PlaneMesh.new()
	gm_fow_outline_mesh.layers = 4
	var gm_fow_shd = Shader.new()
	gm_fow_shd.code = """
	shader_type spatial;
	render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled;
	uniform sampler2D mask_tex : filter_linear, repeat_disable;
	uniform vec4 tint_color : source_color = vec4(0.06, 0.10, 0.24, 0.28);
	uniform vec4 border_color : source_color = vec4(0.35, 0.88, 1.0, 0.95);
	uniform vec2 border_uv = vec2(0.004, 0.004);
	uniform float is_editing = 0.0;

	void fragment() {
		float c = texture(mask_tex, UV).r;
		float hidden = 1.0 - c;
		float max_n = c;
		float min_n = c;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.78539816;
			vec2 dir = vec2(cos(a), sin(a));
			float s = texture(mask_tex, clamp(UV + dir * border_uv, vec2(0.0), vec2(1.0))).r;
			max_n = max(max_n, s);
			min_n = min(min_n, s);
		}
		float edge = smoothstep(0.15, 0.55, max_n - min_n);
		float map_frame = 0.0;
		if (UV.x < border_uv.x || UV.x > 1.0 - border_uv.x || UV.y < border_uv.y || UV.y > 1.0 - border_uv.y) {
			map_frame = hidden;
		}
		edge = max(edge, map_frame * 0.75);
		float fill_alpha = hidden * (tint_color.a + is_editing * 0.12);
		float final_alpha = max(fill_alpha, edge * border_color.a);
		if (final_alpha < 0.01) discard;
		ALBEDO = mix(tint_color.rgb, border_color.rgb, edge);
		ALPHA = final_alpha;
	}
	"""
	gm_fow_outline_mat = ShaderMaterial.new()
	gm_fow_outline_mat.shader = gm_fow_shd
	gm_fow_outline_mat.render_priority = 5
	gm_fow_outline_mat.set_shader_parameter("mask_tex", fow_mask_tex)
	gm_fow_outline_mat.set_shader_parameter("is_editing", 0.0)
	gm_fow_outline_mesh.material_override = gm_fow_outline_mat
	gm_fow_outline_mesh.visible = false
	ov.sub_viewport.add_child(gm_fow_outline_mesh)

	tool_preview_mesh = MeshInstance3D.new()
	tool_preview_mesh.layers = 4
	var pm = PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	tool_preview_mesh.mesh = pm
	tool_preview_mat = StandardMaterial3D.new()
	tool_preview_mat.albedo_color = Color(1.0, 0.6, 0.0, 0.35)
	tool_preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tool_preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tool_preview_mat.no_depth_test = true
	tool_preview_mat.render_priority = 10
	tool_preview_mesh.material_override = tool_preview_mat
	tool_preview_mesh.visible = false
	ov.sub_viewport.add_child(tool_preview_mesh)


func _world_to_mask_px(wx: float, wz: float) -> Vector2i:
	if ov.map_w <= 0.0 or ov.map_h <= 0.0:
		return Vector2i(-1, -1)
	var u = (wx - (ov.map_x - ov.map_w * 0.5)) / ov.map_w
	var v = (wz - (ov.map_z - ov.map_h * 0.5)) / ov.map_h
	return Vector2i(int(floor(u * MASK_RES)), int(floor(v * MASK_RES)))


func _paint_brush_at(img: Image, world_pos: Vector2, col: Color) -> void:
	if ov.map_w <= 0.0 or ov.map_h <= 0.0:
		return
	var brush_world = ov.grid_size * 0.5 * float(zone_brush_size)
	var half_w = brush_world * 0.5
	var p1 = _world_to_mask_px(world_pos.x - half_w, world_pos.y - half_w)
	var p2 = _world_to_mask_px(world_pos.x + half_w, world_pos.y + half_w)
	var rect = Rect2i(p1.x, p1.y, max(1, p2.x - p1.x), max(1, p2.y - p1.y))
	rect = rect.intersection(Rect2i(0, 0, MASK_RES, MASK_RES))
	if rect.has_area():
		img.fill_rect(rect, col)


func _paint_stroke(img: Image, tex: ImageTexture, from_w: Vector2, to_w: Vector2, col: Color) -> void:
	var dist = from_w.distance_to(to_w)
	var step = max(0.05, ov.grid_size * 0.15)
	var steps = max(1, int(ceil(dist / step)))
	for i in range(steps + 1):
		var t = float(i) / float(steps)
		_paint_brush_at(img, from_w.lerp(to_w, t), col)
	tex.update(img)


func _paint_rect_world(img: Image, tex: ImageTexture, a: Vector2, b: Vector2, col: Color) -> void:
	if ov.map_w <= 0.0 or ov.map_h <= 0.0:
		return
	var p1 = _world_to_mask_px(min(a.x, b.x), min(a.y, b.y))
	var p2 = _world_to_mask_px(max(a.x, b.x), max(a.y, b.y))
	var rect = Rect2i(p1.x, p1.y, max(1, p2.x - p1.x), max(1, p2.y - p1.y))
	rect = rect.intersection(Rect2i(0, 0, MASK_RES, MASK_RES))
	if rect.has_area():
		img.fill_rect(rect, col)
		tex.update(img)


func _update_tool_preview(mouse_pos: Vector2, active_cam: Camera3D = null) -> void:
	if not tool_preview_mesh:
		return
	if not ov.is_map_enabled or not is_editing():
		tool_preview_mesh.visible = false
		return

	var hit = ov.raycast_to_map(mouse_pos, active_cam)
	if hit == null:
		tool_preview_mesh.visible = false
		return

	var hit_xz = Vector2(hit.x, hit.z)
	var base_col: Color = ZONE_COLORS.get(active_zone_target, Color(1.0, 0.55, 0.0, 0.4)) if is_editing_zones else Color(0.2, 0.9, 1.0, 0.4)
	if is_erasing or (is_dragging_rect and rect_is_erasing):
		base_col = Color(1.0, 0.2, 0.2, 0.45)
	tool_preview_mat.albedo_color = base_col

	var pm = tool_preview_mesh.mesh as PlaneMesh
	if zone_tool_mode == "rect" and is_dragging_rect:
		var center = (rect_start_world + hit_xz) * 0.5
		pm.size = Vector2(max(0.1, abs(hit_xz.x - rect_start_world.x)), max(0.1, abs(hit_xz.y - rect_start_world.y)))
		tool_preview_mesh.position = Vector3(center.x, ov.map_y + 0.55, center.y)
	elif zone_tool_mode == "brush":
		var bw = ov.grid_size * 0.5 * float(zone_brush_size)
		pm.size = Vector2(bw, bw)
		tool_preview_mesh.position = Vector3(hit_xz.x, ov.map_y + 0.55, hit_xz.y)
	else:
		var small = max(0.15, ov.grid_size * 0.35)
		pm.size = Vector2(small, small)
		tool_preview_mesh.position = Vector3(hit_xz.x, ov.map_y + 0.55, hit_xz.y)
	tool_preview_mesh.visible = true


func _decode_mask_into(b64: String, target_img: Image, target_tex: ImageTexture, default_col: Color) -> void:
	target_img.fill(default_col)
	if b64 != "":
		var raw = Marshalls.base64_to_raw(b64)
		var loaded = Image.new()
		if loaded.load_png_from_buffer(raw) == OK:
			if loaded.get_format() != Image.FORMAT_L8:
				loaded.convert(Image.FORMAT_L8)
			if loaded.get_size() != Vector2i(MASK_RES, MASK_RES):
				loaded.resize(MASK_RES, MASK_RES, Image.INTERPOLATE_NEAREST)
			target_img.blit_rect(loaded, Rect2i(0, 0, MASK_RES, MASK_RES), Vector2i.ZERO)
	target_tex.update(target_img)


func _save_zones_mask() -> void:
	var out: Dictionary = {}
	for k in ZONE_KEYS:
		var img: Image = zone_imgs[k]
		if not img.is_invisible():
			out[k] = Marshalls.raw_to_base64(img.save_png_to_buffer())
	Events.zones_state_saved.emit(out)


func _save_fow_mask() -> void:
	Events.fow_state_saved.emit(Marshalls.raw_to_base64(fow_mask_img.save_png_to_buffer()))


func _on_zone_tool_changed(tool_mode: String, brush_size: int) -> void:
	zone_tool_mode = tool_mode
	zone_brush_size = max(1, brush_size)
	is_dragging_rect = false; is_painting = false; is_erasing = false


func _on_zone_target_changed(target: String) -> void:
	if not zone_imgs.has(target):
		target = "all"
	active_zone_target = target
	if zones_visual_mat:
		zones_visual_mat.set_shader_parameter("mask_tex", zone_texs[target])
		zones_visual_mat.set_shader_parameter("tint", ZONE_COLORS.get(target, ZONE_COLORS["all"]))
		zones_visual_mat.set_shader_parameter("show_global_bg", 0.0 if target == "all" else 1.0)


func _on_edit_zones_toggled(is_editing_flag: bool) -> void:
	is_editing_zones = is_editing_flag
	is_painting = false; is_erasing = false; is_dragging_rect = false
	if zones_visual_mesh:
		zones_visual_mesh.visible = ov.is_map_enabled and is_editing_zones
	if tool_preview_mesh and not is_editing():
		tool_preview_mesh.visible = false


func _on_zones_clear_requested(target: String = "all_layers") -> void:
	if target == "all_layers":
		for k in ZONE_KEYS:
			(zone_imgs[k] as Image).fill(Color.BLACK)
			(zone_texs[k] as ImageTexture).update(zone_imgs[k])
	elif zone_imgs.has(target):
		(zone_imgs[target] as Image).fill(Color.BLACK)
		(zone_texs[target] as ImageTexture).update(zone_imgs[target])
	_save_zones_mask()


func _on_zones_loaded(data) -> void:
	for k in ZONE_KEYS:
		(zone_imgs[k] as Image).fill(Color.BLACK)
		(zone_texs[k] as ImageTexture).update(zone_imgs[k])

	if typeof(data) == TYPE_DICTIONARY:
		for k in ZONE_KEYS:
			if data.has(k) and typeof(data[k]) == TYPE_STRING:
				_decode_mask_into(data[k], zone_imgs[k], zone_texs[k], Color.BLACK)
	elif typeof(data) == TYPE_STRING:
		_decode_mask_into(data, zone_imgs["all"], zone_texs["all"], Color.BLACK)
	elif typeof(data) == TYPE_ARRAY:
		var h_grid = ov.grid_size * 0.5
		for v in data:
			var cell = v if typeof(v) == TYPE_VECTOR2 else Vector2(v.x, v.y)
			var wx = cell.x * h_grid + ov.grid_offset_x
			var wz = cell.y * h_grid + ov.grid_offset_y
			_paint_rect_world(zone_imgs["all"], zone_texs["all"], Vector2(wx, wz), Vector2(wx + h_grid, wz + h_grid), Color.WHITE)
		(zone_texs["all"] as ImageTexture).update(zone_imgs["all"])


func _on_fow_toggled(is_on: bool) -> void:
	is_fow_on = is_on
	if fow_mesh:
		fow_mesh.visible = ov.is_map_enabled and is_fow_on
	if gm_fow_outline_mesh:
		gm_fow_outline_mesh.visible = ov.is_map_enabled and (is_fow_on or is_editing_fow)


func _on_fow_edit_toggled(is_editing_flag: bool) -> void:
	is_editing_fow = is_editing_flag
	is_painting = false; is_erasing = false; is_dragging_rect = false
	if gm_fow_outline_mat:
		gm_fow_outline_mat.set_shader_parameter("is_editing", 1.0 if is_editing_fow else 0.0)
	if gm_fow_outline_mesh:
		gm_fow_outline_mesh.visible = ov.is_map_enabled and (is_fow_on or is_editing_fow)
	if tool_preview_mesh and not is_editing():
		tool_preview_mesh.visible = false


func _on_fow_color_changed(col: Color) -> void:
	fow_color = col
	if fow_mat:
		fow_mat.set_shader_parameter("fow_color", fow_color)
	if ov.weather:
		ov.weather.set_fow_color(fow_color)


func _on_fow_fill_requested(reveal_all: bool) -> void:
	fow_mask_img.fill(Color.WHITE if reveal_all else Color.BLACK)
	fow_mask_tex.update(fow_mask_img)
	_save_fow_mask()


func _on_fow_loaded(data: String) -> void:
	_decode_mask_into(data, fow_mask_img, fow_mask_tex, Color.BLACK)
