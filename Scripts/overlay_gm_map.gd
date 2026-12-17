extends Node

const GM_TOP_BAR_HEIGHT: int = 36

var ov
var gm_window: Window
var gm_view_container: SubViewportContainer
var gm_sub_viewport: SubViewport
var gm_camera: Camera3D
var gm_overlay_draw: Control

var gm_cam_dragging: bool = false
var gm_cam_last_mouse: Vector2 = Vector2.ZERO
var main_mouse_world_pos: Vector3 = Vector3.ZERO
var has_main_mouse_world: bool = false


func setup(overlay_ref) -> void:
	ov = overlay_ref
	_build_window()
	Events.gm_map_toggled.connect(toggle)


func update_main_mouse(world_pos: Vector3) -> void:
	main_mouse_world_pos = world_pos
	has_main_mouse_world = true


func tick() -> void:
	if gm_window and gm_window.visible and gm_overlay_draw:
		gm_overlay_draw.queue_redraw()


func toggle() -> void:
	if not gm_window:
		return
	if gm_window.visible:
		gm_window.hide()
		gm_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_apply_window_aspect()
		gm_sub_viewport.world_3d = ov.sub_viewport.find_world_3d()
		gm_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if ov.camera:
			gm_camera.projection = ov.camera.projection
			gm_camera.cull_mask = (ov.camera.cull_mask | 4) & (~2)
		var scr = DisplayServer.window_get_current_screen(ov.get_window().get_window_id())
		var scr_pos = DisplayServer.screen_get_position(scr)
		var scr_size = DisplayServer.screen_get_size(scr)
		gm_window.position = scr_pos + Vector2i(60, max(40, (scr_size.y - gm_window.size.y) / 2))
		gm_window.show()
		gm_window.grab_focus()
		call_deferred("fit_to_map")


func sync_to_main() -> void:
	if not gm_camera or not ov.camera:
		return
	gm_camera.projection = ov.camera.projection
	gm_camera.fov = ov.camera.fov
	gm_camera.size = ov.camera.size
	gm_camera.global_transform = ov.camera.global_transform
	gm_camera.cull_mask = (ov.camera.cull_mask | 4) & (~2)


func fit_to_map() -> void:
	if not gm_camera or not ov.camera:
		return
	gm_camera.projection = ov.camera.projection
	gm_camera.global_basis = ov.camera.global_basis
	gm_camera.fov = ov.camera.fov
	var forward = -gm_camera.global_transform.basis.z
	var aspect = 16.0 / 9.0
	if gm_sub_viewport and gm_sub_viewport.size.y > 0:
		aspect = float(gm_sub_viewport.size.x) / float(gm_sub_viewport.size.y)
	var target = Vector3(ov.map_x, ov.map_y, ov.map_z)

	if gm_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		gm_camera.size = max(ov.map_h * 1.08, (ov.map_w * 1.08) / max(aspect, 0.1))
		gm_camera.global_position = target - forward * 30.0
	else:
		var half_tan = tan(deg_to_rad(gm_camera.fov * 0.5))
		var dist_h = (ov.map_h * 0.56) / max(half_tan, 0.1)
		var dist_w = (ov.map_w * 0.56) / max(half_tan * aspect, 0.1)
		gm_camera.global_position = target - forward * max(dist_h, dist_w)
		gm_camera.global_position.y = max(gm_camera.global_position.y, ov.map_y + 2.0)


func _build_window() -> void:
	gm_window = Window.new()
	gm_window.title = "👁️ Карта Мастера (без тумана войны)"
	gm_window.visible = false
	gm_window.transient = false
	gm_window.exclusive = false
	gm_window.always_on_top = true
	gm_window.close_requested.connect(func():
		gm_window.hide()
		if gm_sub_viewport:
			gm_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	)
	gm_window.window_input.connect(func(ev): ov.on_gm_window_input(ev))
	ov.add_child(gm_window)

	var bg = ColorRect.new()
	bg.color = Color(0.1, 0.1, 0.12, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	gm_window.add_child(bg)

	var vbox = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 4)
	gm_window.add_child(vbox)

	var top_bar = HBoxContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 32)
	top_bar.add_theme_constant_override("separation", 6)

	var btn_sync = Button.new()
	btn_sync.text = "🎯 К камере игроков"
	btn_sync.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_sync.pressed.connect(sync_to_main)

	var btn_fit = Button.new()
	btn_fit.text = "🗺️ Вся карта"
	btn_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_fit.pressed.connect(fit_to_map)

	top_bar.add_child(btn_sync)
	top_bar.add_child(btn_fit)
	vbox.add_child(top_bar)

	var map_holder = Control.new()
	map_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_holder.clip_contents = true
	vbox.add_child(map_holder)

	gm_view_container = SubViewportContainer.new()
	gm_view_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	gm_view_container.stretch = true
	gm_view_container.mouse_filter = Control.MOUSE_FILTER_STOP
	gm_view_container.gui_input.connect(_on_gm_view_gui_input)
	map_holder.add_child(gm_view_container)

	gm_sub_viewport = SubViewport.new()
	gm_sub_viewport.transparent_bg = false
	gm_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	gm_sub_viewport.world_3d = ov.sub_viewport.find_world_3d()
	gm_view_container.add_child(gm_sub_viewport)

	gm_camera = Camera3D.new()
	gm_camera.current = true
	if ov.camera:
		gm_camera.projection = ov.camera.projection
		gm_camera.fov = ov.camera.fov
		gm_camera.size = ov.camera.size
		gm_camera.near = ov.camera.near
		gm_camera.far = ov.camera.far
		gm_camera.global_transform = ov.camera.global_transform
		gm_camera.cull_mask = (ov.camera.cull_mask | 4) & (~2)
	else:
		gm_camera.cull_mask = 1 | 4
	gm_sub_viewport.add_child(gm_camera)

	gm_overlay_draw = Control.new()
	gm_overlay_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	gm_overlay_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gm_overlay_draw.draw.connect(_on_gm_overlay_draw)
	map_holder.add_child(gm_overlay_draw)

	_apply_window_aspect()


func _apply_window_aspect() -> void:
	if not gm_window:
		return
	var main_sz = Vector2(ov.sub_viewport.size)
	if main_sz.x < 100.0 or main_sz.y < 100.0:
		main_sz = Vector2(ov.get_window().size)
	var aspect = main_sz.x / max(main_sz.y, 1.0)
	var target_w = clamp(int(round(main_sz.x * 0.45)), 480, 960)
	var target_h = int(round(float(target_w) / aspect))
	gm_window.size = Vector2i(target_w, target_h + GM_TOP_BAR_HEIGHT)
	gm_window.min_size = Vector2i(400, int(round(400.0 / aspect)) + GM_TOP_BAR_HEIGHT)


func _on_gm_overlay_draw() -> void:
	if not ov.is_map_enabled or not gm_camera or not ov.camera or not gm_overlay_draw:
		return

	var vp_sz = Vector2(ov.sub_viewport.size)
	if vp_sz.x > 0.0 and vp_sz.y > 0.0:
		var screen_corners = [
			Vector2(0.0, 0.0),
			Vector2(vp_sz.x, 0.0),
			Vector2(vp_sz.x, vp_sz.y),
			Vector2(0.0, vp_sz.y)
		]
		var pts := PackedVector2Array()
		var all_valid = true
		for sc in screen_corners:
			var hit = ov.raycast_to_map(sc, ov.camera)
			if hit == null or gm_camera.is_position_behind(hit):
				all_valid = false
				break
			pts.append(gm_camera.unproject_position(hit))

		if all_valid and pts.size() == 4:
			pts.append(pts[0])
			gm_overlay_draw.draw_polyline(pts, Color(0.0, 0.0, 0.0, 0.85), 4.5, true)
			gm_overlay_draw.draw_polyline(pts, Color(1.0, 0.85, 0.15, 0.95), 2.2, true)

	if has_main_mouse_world and not gm_camera.is_position_behind(main_mouse_world_pos):
		var cp = gm_camera.unproject_position(main_mouse_world_pos)
		gm_overlay_draw.draw_line(cp + Vector2(-10, 0), cp + Vector2(10, 0), Color.BLACK, 4.0)
		gm_overlay_draw.draw_line(cp + Vector2(0, -10), cp + Vector2(0, 10), Color.BLACK, 4.0)
		gm_overlay_draw.draw_line(cp + Vector2(-9, 0), cp + Vector2(9, 0), Color(0.1, 1.0, 1.0, 1.0), 2.0)
		gm_overlay_draw.draw_line(cp + Vector2(0, -9), cp + Vector2(0, 9), Color(0.1, 1.0, 1.0, 1.0), 2.0)


func _on_gm_view_gui_input(event: InputEvent) -> void:
	if not ov.is_map_enabled or not gm_camera:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if gm_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				gm_camera.size = clampf(gm_camera.size * 0.88, 3.0, 250.0)
			else:
				gm_camera.position.y = max(gm_camera.position.y - 2.0, ov.map_y + 2.0)
			gm_view_container.accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if gm_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
				gm_camera.size = clampf(gm_camera.size * 1.12, 3.0, 250.0)
			else:
				gm_camera.position.y += 2.0
			gm_view_container.accept_event()
			return
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			gm_cam_dragging = event.pressed
			gm_cam_last_mouse = event.position
			gm_view_container.accept_event()
			return

	if event is InputEventMouseMotion and gm_cam_dragging:
		var delta_m = event.position - gm_cam_last_mouse
		gm_cam_last_mouse = event.position
		var pan_sens: float
		if gm_camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
			var vp_h = maxf(float(gm_sub_viewport.size.y), 1.0)
			pan_sens = gm_camera.size / vp_h
		else:
			pan_sens = maxf(1.0, gm_camera.position.y - ov.map_y) * 0.0025
		gm_camera.position.x -= delta_m.x * pan_sens
		gm_camera.position.z -= delta_m.y * pan_sens
		gm_view_container.accept_event()
		return

	ov.handle_map_pointer_event(event, gm_camera)
