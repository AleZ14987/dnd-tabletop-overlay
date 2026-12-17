extends Camera3D

@export_group("Перспективная камера")
@export var zoom_speed: float = 2.0
@export var min_zoom_dist: float = 2.0

@export_group("Ортогональная камера")
@export var ortho_zoom_factor: float = 0.12
@export var min_ortho_size: float = 3.0
@export var max_ortho_size: float = 200.0
@export var ortho_height: float = 30.0

var dragging: bool = false
var last_mouse_pos: Vector2

var map_y: float = 0.0
var clamping_enabled: bool = false

func set_map_bounds(_width: float, _height: float, _pos_x: float, pos_y: float, _pos_z: float) -> void:
	map_y = pos_y
	clamping_enabled = true
	_clamp_camera()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if projection == PROJECTION_ORTHOGONAL:
				size = clampf(size * (1.0 - ortho_zoom_factor), min_ortho_size, max_ortho_size)
			else:
				position.y -= zoom_speed
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if projection == PROJECTION_ORTHOGONAL:
				size = clampf(size * (1.0 + ortho_zoom_factor), min_ortho_size, max_ortho_size)
			else:
				position.y += zoom_speed

		if event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed
			if dragging:
				last_mouse_pos = event.position

	if event is InputEventMouseMotion and dragging:
		var delta_mouse = event.position - last_mouse_pos
		last_mouse_pos = event.position

		var pan_sensitivity: float
		if projection == PROJECTION_ORTHOGONAL:
			var vp_sz := get_viewport().get_visible_rect().size
			var ref_px := vp_sz.x if keep_aspect == KEEP_WIDTH else vp_sz.y
			pan_sensitivity = size / maxf(ref_px, 1.0)
		else:
			pan_sensitivity = maxf(1.0, position.y - map_y) * 0.002

		position.x -= delta_mouse.x * pan_sensitivity
		position.z -= delta_mouse.y * pan_sensitivity

	_clamp_camera()

func _clamp_camera() -> void:
	if not clamping_enabled:
		return
	if projection == PROJECTION_ORTHOGONAL:
		position.y = maxf(position.y, map_y + maxf(ortho_height, min_zoom_dist))
		size = clampf(size, min_ortho_size, max_ortho_size)
	else:
		position.y = maxf(position.y, map_y + min_zoom_dist)
