extends Node2D

const FowZonesScript = preload("res://Scripts/overlay_fow_zones.gd")
const WeatherScript = preload("res://Scripts/overlay_weather.gd")
const MeasureScript = preload("res://Scripts/overlay_measure.gd")
const GmMapScript = preload("res://Scripts/overlay_gm_map.gd")
const MarkersScript = preload("res://Scripts/overlay_markers.gd")
const InitiativeScript = preload("res://Scripts/overlay_initiative.gd")
const DiceScript = preload("res://Scripts/overlay_dice.gd")

# ==========================================
# --- СЦЕНЫ (НАЗНАЧЬ В ИНСПЕКТОРЕ!) ---
# ==========================================
@export_group("Сцены (Назначь в инспекторе!)")
@export var control_panel_scene: PackedScene
@export var marker_scene: PackedScene
@export var d4_scene: PackedScene
@export var d6_scene: PackedScene
@export var d8_scene: PackedScene
@export var d10_scene: PackedScene
@export var d12_scene: PackedScene
@export var d20_scene: PackedScene

# ==========================================
# --- НАСТРОЙКИ КАРУСЕЛИ ---
# ==========================================
@export_group("Настройки Карусели")
@export var portrait_width: int = 140
@export var portrait_height: int = 210
@export var carousel_spacing: float = 220.0
@export var active_scale: float = 1.3
@export var inactive_scale: float = 0.8
@export var text_spacing: int = 8
@export var frame_border: int = 5
@export var glow_size: int = 15
@export var blood_mark_texture: Texture2D

# ==========================================
# --- НАСТРОЙКИ ТУМАНА ВОЙНЫ ---
# ==========================================
@export_group("Туман Войны")
@export_range(0.2, 8.0, 0.1) var fow_blur_cells: float = 3.0
@export_range(0.0, 8.0, 0.1) var map_edge_fog_cells: float = 3.0
@export_range(0.0, 1.5, 0.05) var fow_wave_strength: float = 0.45

# ==========================================
# --- НАСТРОЙКИ УКАЗКИ (ПИНГА) ---
# ==========================================
@export_group("Указка (Пинг)")
@export var ping_color: Color = Color(1.0, 0.85, 0.15, 1.0)

# ==========================================
# --- НАСТРОЙКИ ЛИНЕЙКИ И РАДИУСА (SHIFT) ---
# ==========================================
@export_group("Линейка и Радиус (Shift)")
@export var measure_line_color: Color = Color(0.2, 0.9, 1.0, 0.95)
@export var measure_radius_color: Color = Color(1.0, 0.45, 0.15, 0.9)
@export var measure_show_feet: bool = false

@onready var sub_viewport: SubViewport = $SubViewportContainer/SubViewport
@onready var click_through_manager = $ClickThroughManager
@onready var result_label: Label = $CanvasLayer/ResultLabel
@onready var camera: Camera3D = $SubViewportContainer/SubViewport/Camera3D
@onready var canvas_layer: CanvasLayer = $CanvasLayer

# --- ОБЩЕЕ СОСТОЯНИЕ КАРТЫ ---
var grid_size: float = 1.0
var grid_offset_x: float = 0.0
var grid_offset_y: float = 0.0
var is_map_enabled: bool = false
var current_map_color: Color = Color("afafaf")
var current_screen_index: int = 0

var backdrop_window: Window = null
var _backdrop_seq: int = 0
var control_panel_instance: Window = null

# --- ПЕРЕХОД СМЕНЫ КАРТЫ (INK BRUSH) ---
var ink_canvas: CanvasLayer
var ink_rect: ColorRect
var ink_mat: ShaderMaterial
var _map_trans_seq: int = 0

var map_x: float = 0.0
var map_y: float = 0.0
var map_z: float = 0.0
var map_w: float = 50.0
var map_h: float = 50.0

# --- МОДУЛИ ---
var fow_zones
var weather
var measure
var gm_map
var markers
var initiative
var dice


func _ready() -> void:
	var win := get_window()
	win.close_requested.connect(func(): get_tree().quit())

	win.transparent = false
	await get_tree().process_frame

	win.size = Vector2i(1920, 1079)
	win.borderless = true
	win.unresizable = true
	win.always_on_top = true

	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
	win.transparent = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)

	sub_viewport.transparent_bg = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if camera:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 75.0
		# Слой 2 (маска 2) = Туман Войны (виден игрокам)
		# Слой 3 (маска 4) = Редакторы зон, кисть и контуры тумана (только для карты мастера)
		camera.cull_mask = (camera.cull_mask | 2) & (~4)
	result_label.modulate.a = 0.0

	_setup_backdrop_window()
	_setup_ink_transition()

	# Подключаем все модули
	fow_zones = FowZonesScript.new(); add_child(fow_zones); fow_zones.setup(self)
	weather = WeatherScript.new(); add_child(weather); weather.setup(self)
	fow_zones.update_blur()
	measure = MeasureScript.new(); add_child(measure); measure.setup(self)
	gm_map = GmMapScript.new(); add_child(gm_map); gm_map.setup(self)
	markers = MarkersScript.new(); add_child(markers); markers.setup(self)
	initiative = InitiativeScript.new(); add_child(initiative); initiative.setup(self)
	dice = DiceScript.new(); add_child(dice); dice.setup(self)

	await get_tree().process_frame
	if click_through_manager:
		click_through_manager.SetClickThrough(true)

	Events.overlay_screen_changed.connect(_move_overlay_to_screen)
	Events.map_loaded.connect(_on_map_loaded)
	Events.map_toggled.connect(_on_map_toggled)
	Events.grid_size_changed.connect(_on_grid_size_changed)
	Events.grid_offset_changed.connect(_on_grid_offset_changed)
	Events.map_color_changed.connect(_on_map_color_changed)
	Events.grid_color_changed.connect(_on_grid_color_changed)
	Events.grid_thickness_changed.connect(_on_grid_thickness_changed)
	Events.camera_save_requested.connect(_on_camera_save_requested)
	Events.camera_load_requested.connect(_on_camera_load_requested)

	await _move_overlay_to_screen(0)

	if control_panel_scene:
		var panel_instance = control_panel_scene.instantiate()
		if panel_instance is Window:
			control_panel_instance = panel_instance
			panel_instance.visible = false
			panel_instance.always_on_top = true
		add_child(panel_instance)
		call_deferred("_force_show_panel", panel_instance)


func _force_show_panel(panel) -> void:
	if panel is Window:
		var scr_pos := DisplayServer.screen_get_position(current_screen_index)
		var scr_size := DisplayServer.screen_get_size(current_screen_index)
		panel.position = scr_pos + Vector2i(max(20, scr_size.x - panel.size.x - 100), 100)
		panel.show()
		panel.grab_focus()


func _process(delta: float) -> void:
	measure.tick()
	fow_zones.tick(delta)
	gm_map.tick()
	weather.tick(delta)
	initiative.tick(delta)


func _unhandled_input(event: InputEvent) -> void:
	if dice.handle_input(event):
		return
	if measure.handle_key_event(event):
		return
	if markers.handle_key_event(event):
		return

	if event is InputEventMouseMotion and is_map_enabled:
		var hit_main = raycast_to_map(event.position, camera)
		if hit_main != null:
			gm_map.update_main_mouse(hit_main)

	handle_map_pointer_event(event, camera)


func on_gm_window_input(event: InputEvent) -> void:
	if measure.handle_key_event(event):
		return
	markers.handle_key_event(event)


func handle_map_pointer_event(event: InputEvent, active_cam: Camera3D) -> void:
	if not active_cam:
		return
	if measure.handle_pointer_event(event, active_cam):
		return
	if fow_zones.is_editing():
		fow_zones.handle_pointer_event(event, active_cam)
		return
	markers.handle_pointer_event(event, active_cam)


# ==========================================
# --- КООРДИНАТЫ КАРТЫ И СЕТКИ ---
# ==========================================
func raycast_to_map(mouse_pos: Vector2, active_cam: Camera3D = null):
	var cam = active_cam if active_cam else camera
	if not cam:
		return null
	var bm = sub_viewport.find_child("BattleMapMesh", true, false)
	var py = bm.global_position.y if bm else 0.0
	var plane = Plane(Vector3.UP, py)
	return plane.intersects_ray(cam.project_ray_origin(mouse_pos), cam.project_ray_normal(mouse_pos))


func world_to_exact_cell(world_pos: Vector3) -> Vector2:
	return Vector2((world_pos.x - grid_offset_x) / grid_size, (world_pos.z - grid_offset_y) / grid_size)


func world_to_cell_snapped(world_pos: Vector3, size_cells: float) -> Vector2:
	var step = 0.5 if size_cells < 1.0 else 1.0
	var exact = world_to_exact_cell(world_pos)
	return Vector2(floor(exact.x / step) * step, floor(exact.y / step) * step)


func cell_to_world(cell: Vector2, size_cells: float) -> Vector3:
	var y_off = 0.006 if size_cells < 1.0 else 0.004
	return Vector3(
		cell.x * grid_size + grid_offset_x + (grid_size * size_cells * 0.5),
		map_y + y_off,
		cell.y * grid_size + grid_offset_y + (grid_size * size_cells * 0.5)
	)


# ==========================================
# --- ПЕРЕХОД СМЕНЫ КАРТЫ (INK BRUSH) ---
# ==========================================
func _setup_ink_transition() -> void:
	ink_canvas = CanvasLayer.new()
	ink_canvas.layer = 20
	add_child(ink_canvas)

	ink_rect = ColorRect.new()
	ink_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ink_rect.visible = false

	var shd := Shader.new()
	shd.code = """
	shader_type canvas_item;

	uniform float progress : hint_range(0.0, 1.0) = 0.0;
	uniform vec4 ink_color : source_color = vec4(0.045, 0.04, 0.055, 1.0);
	uniform float angle : hint_range(-180.0, 180.0) = -10.0;
	uniform int stroke_count : hint_range(1, 12) = 5;
	uniform float edge_softness : hint_range(0.0, 1.0) = 0.2;
	uniform float dry_brush : hint_range(0.0, 1.0) = 0.6;
	uniform float splatter : hint_range(0.0, 1.0) = 0.5;
	uniform float wash : hint_range(0.0, 1.0) = 0.4;
	uniform bool invert = false;
	uniform float rect_aspect : hint_range(0.25, 4.0) = 1.7778;
	uniform float seed : hint_range(0.0, 100.0) = 0.0;

	const float TAIL = 0.2;
	const float STAGGER = 0.5;

	float hash(vec2 p) {
		p = fract(p * vec2(123.34, 456.21));
		p += dot(p, p + 45.32);
		return fract(p.x * p.y);
	}

	float vnoise(vec2 p) {
		vec2 i = floor(p);
		vec2 f = fract(p);
		vec2 u = f * f * (3.0 - 2.0 * f);
		float a = hash(i);
		float b = hash(i + vec2(1.0, 0.0));
		float c = hash(i + vec2(0.0, 1.0));
		float d = hash(i + vec2(1.0, 1.0));
		return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
	}

	float arrival(vec2 uv, out vec2 sl) {
		vec2 p = (uv - 0.5) * vec2(rect_aspect, 1.0);
		float a = radians(angle);
		vec2 dir = vec2(cos(a), sin(a));
		vec2 nor = vec2(-dir.y, dir.x);
		float hu = 0.5 * (rect_aspect * abs(dir.x) + abs(dir.y));
		float hv = 0.5 * (rect_aspect * abs(nor.x) + abs(nor.y));
		float su = dot(p, dir) / (2.0 * hu) + 0.5;
		float sv = dot(p, nor) / (2.0 * hv) + 0.5;
		float n = float(stroke_count);
		float lane = mix(0.1, n - 0.1, sv);
		float len = 2.0 * hu;
		float lw = 2.0 * hv / n;
		sl = vec2(su * len, lane);
		float d = (1.0 - TAIL) / (1.0 + (n - 1.0) * STAGGER);
		float lag = min(0.5 * d, TAIL * 0.7);
		float t = 9.0;
		float k0 = floor(lane);
		for (int i = -1; i <= 1; i++) {
			float k = k0 + float(i);
			if (k < 0.0 || k > n - 0.5) {
				continue;
			}
			float ks = k * 17.31 + seed * 7.13;
			float x = su * len;
			float centre = k + 0.5 + 0.26 * (vnoise(vec2(x * 1.3 + ks, ks)) - 0.5);
			float half_w = 0.74 + 0.16 * vnoise(vec2(x * 2.2 + ks + 31.7, ks + 3.0));
			float across = lane * lw;
			float bristle = vnoise(vec2(x * 1.6 + ks, across * 55.0 + ks));
			float fine = vnoise(vec2(x * 5.0 + ks, across * 170.0 - ks));
			float streak = bristle * bristle * (0.7 + 0.3 * fine);
			float dv = abs(lane - centre) + 0.14 * dry_brush * (bristle * 0.7 + fine * 0.3 - 0.5);
			float edge = clamp(dv / half_w, 0.0, 1.0);
			float along = mod(k, 2.0) < 0.5 ? su : 1.0 - su;
			float dry = dry_brush * streak * (0.25 + 0.75 * along) * (0.5 + 1.0 * edge * edge);
			float head = 0.07 * edge * edge;
			float outside = max(dv - half_w, 0.0) * 2.0;
			float tk = k * STAGGER * d + d * (along * 0.9 + head) + lag * min(dry, 1.0) + outside;
			t = min(t, tk);
		}
		return clamp(t, 0.0, 1.0);
	}

	float drops(vec2 uv, float cells, float pm, float soft, float layer_seed) {
		vec2 p = uv * vec2(rect_aspect, 1.0) * cells;
		vec2 cell = floor(p);
		vec2 f = fract(p);
		vec2 cs = cell + layer_seed + seed * 3.7;
		float h = hash(cs);
		if (h > splatter * 0.5) {
			return 0.0;
		}
		vec2 c = 0.25 + 0.5 * vec2(hash(cs + 1.7), hash(cs + 5.3));
		float h2 = hash(cs + 9.1);
		float r = 0.035 + 0.17 * h2 * h2 * h2;
		vec2 centre_uv = (cell + c) / (vec2(rect_aspect, 1.0) * cells);
		vec2 unused;
		float td = max(arrival(centre_uv, unused) - 0.01 - 0.035 * hash(cs + 2.9), 0.0);
		float grow = smoothstep(td - soft, td + soft, pm);
		vec2 dd = f - c;
		float rr = r * (1.0 + 0.25 * (vnoise(vec2(atan(dd.y, dd.x) * 1.6, h * 50.0)) - 0.5));
		return (1.0 - smoothstep(rr * 0.7, rr, length(dd))) * grow;
	}

	void fragment() {
		float pr = clamp(progress, 0.0, 1.0);
		float soft = 0.002 + 0.03 * edge_softness;
		float pm = mix(-soft, 1.0 + soft, pr);
		vec2 sl;
		float t = arrival(UV, sl);
		float cover = smoothstep(t - soft, t + soft, pm);
		if (splatter > 0.001) {
			cover = max(cover, drops(UV, 9.0, pm, soft, 0.0));
			cover = max(cover, drops(UV, 21.0, pm, soft, 37.0));
		}

		float alpha = invert ? 1.0 - cover : cover;
		float full = invert ? 1.0 - pr : pr;
		float settle = smoothstep(0.7, 0.95, full);

		float lw = 1.0 / float(stroke_count);
		float inside = invert ? t - pm : pm - t;
		float rim = 1.0 - smoothstep(0.0, 0.05, inside);
		float lines = vnoise(vec2(sl.x * 2.5 + seed, sl.y * lw * 120.0)) * 0.65 + vnoise(vec2(sl.x * 0.9 - seed, sl.y * lw * 26.0)) * 0.35;
		float body = 1.0 - wash * 0.16 * smoothstep(0.35, 0.8, lines) * (1.0 - rim);

		alpha *= mix(body, 1.0, settle);
		COLOR = vec4(ink_color.rgb, ink_color.a * alpha);
	}
	"""

	ink_mat = ShaderMaterial.new()
	ink_mat.shader = shd
	ink_rect.material = ink_mat
	ink_canvas.add_child(ink_rect)


# ==========================================
# --- ЗАГРУЗКА КАРТЫ, СЕТКИ И КАМЕРЫ ---
# ==========================================
func _on_map_color_changed(color: Color) -> void:
	current_map_color = color
	var bm = sub_viewport.find_child("BattleMapMesh", true, false)
	if bm and bm.material_override:
		var mat = bm.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = color
	markers.update_color(color)


func _on_grid_color_changed(color: Color) -> void:
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if gm and gm.material_override:
		gm.material_override.set_shader_parameter("grid_color", color)


func _on_grid_thickness_changed(thick: float) -> void:
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if gm and gm.material_override:
		gm.material_override.set_shader_parameter("line_thickness", thick)


func _on_grid_size_changed(new_size: float) -> void:
	grid_size = new_size
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if gm and gm.material_override:
		gm.material_override.set_shader_parameter("grid_size", new_size)
	markers.reposition_all()
	weather.update_particle_sizes()
	fow_zones.update_blur()


func _on_grid_offset_changed(offset_x: float, offset_y: float) -> void:
	grid_offset_x = offset_x
	grid_offset_y = offset_y
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if gm and gm.material_override:
		gm.material_override.set_shader_parameter("offset", Vector2(offset_x, offset_y))
	markers.reposition_all()


func _on_map_toggled(is_enabled: bool) -> void:
	is_map_enabled = is_enabled
	var bm = sub_viewport.find_child("BattleMapMesh", true, false)
	if bm: bm.visible = is_enabled
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if gm: gm.visible = is_enabled

	weather.set_map_visible(is_enabled)
	fow_zones.set_map_visible(is_enabled)
	if not is_enabled:
		measure.clear()

	if camera and camera.has_method("set_map_bounds"):
		camera.clamping_enabled = is_enabled
		if is_enabled:
			camera._clamp_camera()
	if click_through_manager:
		click_through_manager.SetClickThrough(not is_enabled)
	_sync_backdrop_window()


func _on_map_loaded(path: String) -> void:
	var image = Image.new()
	if image.load(path) != OK:
		return

	_map_trans_seq += 1
	var my_seq := _map_trans_seq

	if ink_rect and ink_mat:
		var vp_sz = get_viewport_rect().size
		ink_mat.set_shader_parameter("rect_aspect", vp_sz.x / maxf(vp_sz.y, 1.0))
		ink_mat.set_shader_parameter("seed", randf_range(0.0, 100.0))
		ink_mat.set_shader_parameter("invert", false)
		ink_mat.set_shader_parameter("progress", 0.0)
		ink_rect.visible = true

		var tw_in = create_tween()
		tw_in.tween_method(func(v):
			if is_instance_valid(ink_mat):
				ink_mat.set_shader_parameter("progress", v)
		, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw_in.finished
		if my_seq != _map_trans_seq:
			return

	_apply_loaded_map_image(image)
	await get_tree().process_frame
	if my_seq != _map_trans_seq:
		return

	if ink_rect and ink_mat:
		ink_mat.set_shader_parameter("seed", randf_range(0.0, 100.0))
		ink_mat.set_shader_parameter("invert", true)
		ink_mat.set_shader_parameter("progress", 0.0)

		var tw_out = create_tween()
		tw_out.tween_method(func(v):
			if is_instance_valid(ink_mat):
				ink_mat.set_shader_parameter("progress", v)
		, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw_out.finished
		if my_seq != _map_trans_seq:
			return
		ink_rect.visible = false


func _apply_loaded_map_image(image: Image) -> void:
	var bm = sub_viewport.find_child("BattleMapMesh", true, false)
	var gm = sub_viewport.find_child("GridMesh", true, false)
	if not (bm and bm is MeshInstance3D):
		return

	var mat = bm.material_override as StandardMaterial3D
	if not mat:
		mat = StandardMaterial3D.new()
		bm.material_override = mat
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.albedo_color = current_map_color

	var mesh = bm.mesh as PlaneMesh
	if not mesh:
		return

	var sz_x = 50.0 * (float(image.get_width()) / float(image.get_height()))
	mesh.size = Vector2(sz_x, 50.0)

	if gm and gm.mesh is PlaneMesh:
		gm.mesh.size = Vector2(sz_x, 50.0)
		gm.global_position.y = bm.global_position.y + 0.005

	var gs = bm.global_transform.basis.get_scale()
	map_w = sz_x * gs.x
	map_h = 50.0 * gs.z
	map_x = bm.global_position.x
	map_y = bm.global_position.y
	map_z = bm.global_position.z

	weather.update_map_bounds()
	fow_zones.update_bounds()
	gm_map.call_deferred("fit_to_map")

	if camera and camera.has_method("set_map_bounds"):
		camera.set_map_bounds(map_w, map_h, map_x, bm.global_position.y, map_z)


func _on_camera_save_requested() -> void:
	if not camera:
		return
	Events.camera_saved.emit({
		"x": camera.position.x,
		"y": camera.position.y,
		"z": camera.position.z,
		"size": camera.size
	})


func _on_camera_load_requested(cam_data: Dictionary) -> void:
	if not camera or cam_data.is_empty():
		return
	camera.position = Vector3(
		float(cam_data.get("x", camera.position.x)),
		float(cam_data.get("y", camera.position.y)),
		float(cam_data.get("z", camera.position.z))
	)
	if cam_data.has("size"):
		camera.size = float(cam_data["size"])
	if camera.has_method("_clamp_camera"):
		camera._clamp_camera()


# ==========================================
# --- МОНИТОРЫ, ОКНО И НЕПРОЗРАЧНАЯ ПОДЛОЖКА GODOT ---
# ==========================================
func _setup_backdrop_window() -> void:
	backdrop_window = Window.new()
	backdrop_window.title = "MapBackdrop"
	backdrop_window.visible = false
	backdrop_window.transparent = false
	backdrop_window.transparent_bg = false
	backdrop_window.borderless = true
	backdrop_window.unfocusable = true
	backdrop_window.always_on_top = false
	backdrop_window.transient = false
	backdrop_window.exclusive = false
	backdrop_window.disable_3d = true
	add_child(backdrop_window)

	var rect := ColorRect.new()
	rect.color = Color(0.02, 0.02, 0.03, 1.0)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_window.add_child(rect)


func _sync_backdrop_window() -> void:
	if not backdrop_window:
		return
	_backdrop_seq += 1
	var my_seq := _backdrop_seq

	if not is_map_enabled:
		backdrop_window.hide()
		return

	var scr_pos := DisplayServer.screen_get_position(current_screen_index)
	var scr_size := DisplayServer.screen_get_size(current_screen_index)

	backdrop_window.hide()
	backdrop_window.mode = Window.MODE_WINDOWED
	backdrop_window.borderless = true
	backdrop_window.unfocusable = true
	backdrop_window.always_on_top = true
	backdrop_window.current_screen = current_screen_index
	backdrop_window.position = scr_pos + Vector2i(20, 20)
	backdrop_window.size = Vector2i(min(400, scr_size.x - 40), min(300, scr_size.y - 40))
	backdrop_window.show()
	await get_tree().process_frame
	if my_seq != _backdrop_seq:
		return

	backdrop_window.mode = Window.MODE_FULLSCREEN
	await get_tree().process_frame
	if my_seq != _backdrop_seq:
		return

	var win := get_window()
	win.always_on_top = true
	win.move_to_foreground()
	if is_instance_valid(control_panel_instance) and control_panel_instance.visible:
		control_panel_instance.move_to_foreground()
	if gm_map and is_instance_valid(gm_map.gm_window) and gm_map.gm_window.visible:
		gm_map.gm_window.move_to_foreground()


func _fit_overlay_viewport() -> void:
	var svc := get_node_or_null("SubViewportContainer") as SubViewportContainer
	if not svc:
		return
	var vp_sz := get_viewport_rect().size
	svc.stretch = true
	svc.stretch_shrink = 1
	svc.position = Vector2.ZERO
	svc.size = vp_sz


func _move_overlay_to_screen(screen_index: int) -> void:
	if screen_index < 0 or screen_index >= DisplayServer.get_screen_count():
		return
	current_screen_index = screen_index

	if backdrop_window:
		backdrop_window.hide()

	var win := get_window()
	if not win.size_changed.is_connected(_fit_overlay_viewport):
		win.size_changed.connect(_fit_overlay_viewport)

	var scr_pos := DisplayServer.screen_get_position(screen_index)
	var scr_size := DisplayServer.screen_get_size(screen_index)

	win.unresizable = false
	if win.mode != Window.MODE_WINDOWED:
		win.mode = Window.MODE_WINDOWED
	await get_tree().process_frame

	win.borderless = true
	win.current_screen = screen_index
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	win.position = scr_pos + Vector2i(20, 20)
	win.size = Vector2i(min(800, scr_size.x - 40), min(600, scr_size.y - 40))
	await get_tree().process_frame

	scr_pos = DisplayServer.screen_get_position(screen_index)
	scr_size = DisplayServer.screen_get_size(screen_index)
	win.position = scr_pos
	win.size = Vector2i(scr_size.x, scr_size.y - 1)
	win.always_on_top = true
	win.unresizable = true
	win.show()
	await get_tree().process_frame

	if not win.transparent:
		win.transparent = true
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	_fit_overlay_viewport()

	if click_through_manager:
		click_through_manager.SetClickThrough(not is_map_enabled)
	_sync_backdrop_window()
