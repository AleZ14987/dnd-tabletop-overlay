extends Node

var ov
var init_canvas: CanvasLayer
var announce_label: Label
var carousel_anchor: Control

var init_is_active: bool = false
var init_combatants: Array = []
var init_current_turn: int = 0
var init_nodes_dict: Dictionary = {}

var last_turn_index: int = -1
var last_round_num: int = -1


func setup(overlay_ref) -> void:
	ov = overlay_ref
	if not ov.blood_mark_texture and ResourceLoader.exists("res://blood_mark.png"):
		ov.blood_mark_texture = load("res://blood_mark.png")

	announce_label = ov.canvas_layer.find_child("AnnounceLabel", true, false)
	if not announce_label:
		announce_label = Label.new()
		announce_label.set_anchors_preset(Control.PRESET_CENTER)
		announce_label.add_theme_font_size_override("font_size", 64)
		announce_label.add_theme_color_override("font_outline_color", Color.BLACK)
		announce_label.add_theme_constant_override("outline_size", 15)
		announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		announce_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ov.canvas_layer.add_child(announce_label)
	announce_label.modulate.a = 0.0

	carousel_anchor = ov.canvas_layer.find_child("CarouselAnchor", true, false)

	init_canvas = CanvasLayer.new()
	init_canvas.layer = 5
	ov.add_child(init_canvas)

	Events.combat_mode_toggled.connect(_on_combat_toggled)
	Events.initiative_updated.connect(_on_initiative_updated)


func tick(delta: float) -> void:
	if not init_is_active or init_combatants.size() == 0:
		return

	var center = carousel_anchor.global_position if carousel_anchor else Vector2(ov.get_window().size.x / 2.0, 200)
	var time_sec = Time.get_ticks_msec() / 1000.0

	for i in range(init_combatants.size()):
		var c = init_combatants[i]
		var node = init_nodes_dict.get(c.id)
		if not node:
			continue

		var offset = i - init_current_turn
		var target_x = center.x + (offset * ov.carousel_spacing)
		var target_y = center.y

		var is_current = (i == init_current_turn)
		var target_scale = ov.active_scale if is_current else ov.inactive_scale
		var target_alpha = 1.0 if is_current else 0.4

		node.global_position = node.global_position.lerp(Vector2(target_x, target_y), delta * 8.0)
		node.scale = node.scale.lerp(Vector2(target_scale, target_scale), delta * 8.0)
		node.modulate.a = lerp(node.modulate.a, target_alpha, delta * 8.0)

		var u_color = c.get("color", Color.WHITE)

		if node.has_meta("glow_panel"):
			var glow_panel = node.get_meta("glow_panel") as PanelContainer
			var sb_glow = glow_panel.get_theme_stylebox("panel") as StyleBoxFlat
			if sb_glow:
				sb_glow.border_color = sb_glow.border_color.lerp(u_color, delta * 15.0)
				var breathe = (sin(time_sec * 4.0) * 0.5 + 0.5)
				var shadow_col = u_color
				shadow_col.a = lerp(0.2, 1.0, breathe) if is_current else 0.0
				sb_glow.shadow_color = sb_glow.shadow_color.lerp(shadow_col, delta * 15.0)

		if node.has_meta("blood_tex"):
			var blood_tex = node.get_meta("blood_tex") as TextureRect
			if is_instance_valid(blood_tex):
				var is_dmg = _is_serious_dmg(c)
				var target_blood_col = Color(u_color.r, u_color.g, u_color.b, 1.0 if is_dmg else 0.0)
				blood_tex.modulate = blood_tex.modulate.lerp(target_blood_col, delta * 12.0)

		if node.has_meta("name_lbl"):
			var name_lbl = node.get_meta("name_lbl") as Label
			if is_instance_valid(name_lbl):
				name_lbl.add_theme_color_override("font_outline_color", u_color)

		if node.has_meta("hp_lbl"):
			var hp_lbl = node.get_meta("hp_lbl") as Label
			if is_instance_valid(hp_lbl):
				hp_lbl.text = _format_hp_text(c)
				hp_lbl.add_theme_color_override("font_outline_color", u_color)


func _show_announcement(msg: String) -> void:
	if not announce_label:
		return
	announce_label.text = msg
	if announce_label.has_meta("tween"):
		var t = announce_label.get_meta("tween")
		if is_instance_valid(t) and t.is_running():
			t.kill()

	var tw = create_tween()
	announce_label.set_meta("tween", tw)
	announce_label.pivot_offset = announce_label.size / 2.0
	announce_label.modulate.a = 1.0
	announce_label.scale = Vector2(0.5, 0.5)
	tw.tween_property(announce_label, "scale", Vector2(1.2, 1.2), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(announce_label, "modulate:a", 0.0, 0.5)


func _on_combat_toggled(is_active: bool) -> void:
	init_is_active = is_active
	if is_active:
		_show_announcement("⚔️ БОЙ НАЧАЛСЯ! ⚔️")
	else:
		_show_announcement("🛡️ БОЙ ЗАВЕРШЁН! 🛡️")
		last_turn_index = -1
		last_round_num = -1

	var tw = create_tween().set_parallel(true)
	for node in init_nodes_dict.values():
		tw.tween_property(node, "modulate:a", 1.0 if is_active else 0.0, 0.5)


func _is_serious_dmg(c: Dictionary) -> bool:
	if c.has("hp_max") and c.has("hp_cur"):
		var h_max = int(c.get("hp_max", 0))
		var h_cur = int(c.get("hp_cur", 0))
		return h_max > 0 and float(h_cur) < float(h_max) * 0.5
	return bool(c.get("bloodied", false))


func _format_hp_text(c: Dictionary) -> String:
	if not bool(c.get("show_hp", c.get("show_note", false))):
		return ""
	var h_cur = int(c.get("hp_cur", 0))
	var h_max = int(c.get("hp_max", 0))
	var h_temp = int(c.get("hp_temp", 0))
	if h_temp > 0:
		return "%d/%d + %d" % [h_cur, h_max, h_temp]
	return "%d/%d" % [h_cur, h_max]


func _on_initiative_updated(combatants: Array, turn: int, round_num: int) -> void:
	init_combatants = combatants
	init_current_turn = turn

	if init_is_active and combatants.size() > 0:
		var round_changed = (round_num != last_round_num and last_round_num != -1)
		var turn_changed = (turn != last_turn_index and last_turn_index != -1)
		if round_changed:
			_show_announcement("- РАУНД " + str(round_num) + " -")
		elif turn_changed:
			_show_announcement("Ход: " + combatants[turn].name)

	last_turn_index = turn
	last_round_num = round_num

	var valid_ids = []
	for c in combatants: valid_ids.append(c.id)
	var keys_to_remove = []
	for cid in init_nodes_dict.keys():
		if not cid in valid_ids:
			init_nodes_dict[cid].queue_free()
			keys_to_remove.append(cid)
	for k in keys_to_remove: init_nodes_dict.erase(k)

	for c in combatants:
		if init_nodes_dict.has(c.id):
			continue
		var u_color = c.get("color", Color.WHITE)
		var container_width = ov.portrait_width + 160

		var wrapper = Node2D.new()
		wrapper.modulate.a = 0.0

		var vbox = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", ov.text_spacing)
		vbox.custom_minimum_size = Vector2(container_width, ov.portrait_height + 90)
		vbox.size = vbox.custom_minimum_size
		vbox.position = -vbox.custom_minimum_size / 2.0
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER

		var base_control = Control.new()
		base_control.custom_minimum_size = Vector2(ov.portrait_width, ov.portrait_height)
		base_control.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

		var glow_panel = PanelContainer.new()
		glow_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		glow_panel.clip_contents = false
		var sb_glow = StyleBoxFlat.new()
		sb_glow.bg_color = Color.TRANSPARENT
		sb_glow.border_color = u_color
		sb_glow.border_width_bottom = ov.frame_border; sb_glow.border_width_top = ov.frame_border
		sb_glow.border_width_left = ov.frame_border; sb_glow.border_width_right = ov.frame_border
		sb_glow.shadow_color = u_color
		sb_glow.shadow_size = ov.glow_size
		glow_panel.add_theme_stylebox_override("panel", sb_glow)
		base_control.add_child(glow_panel)

		var img_panel = PanelContainer.new()
		img_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		img_panel.clip_contents = true
		var sb_bg = StyleBoxFlat.new()
		sb_bg.bg_color = Color.BLACK
		sb_bg.border_width_bottom = ov.frame_border; sb_bg.border_width_top = ov.frame_border
		sb_bg.border_width_left = ov.frame_border; sb_bg.border_width_right = ov.frame_border
		sb_bg.border_color = Color.TRANSPARENT
		img_panel.add_theme_stylebox_override("panel", sb_bg)

		var tex = TextureRect.new()
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var img = Image.new()
		if img.load(c.portrait) == OK:
			tex.texture = ImageTexture.create_from_image(img)
		img_panel.add_child(tex)

		var blood_tex = TextureRect.new()
		blood_tex.texture = ov.blood_mark_texture
		blood_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		blood_tex.stretch_mode = TextureRect.STRETCH_SCALE
		blood_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var init_dmg = _is_serious_dmg(c)
		blood_tex.modulate = Color(u_color.r, u_color.g, u_color.b, 1.0 if init_dmg else 0.0)
		img_panel.add_child(blood_tex)

		base_control.add_child(img_panel)
		vbox.add_child(base_control)

		var name_lbl = Label.new()
		name_lbl.text = c.name
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.custom_minimum_size = Vector2(container_width, 30)
		name_lbl.add_theme_font_size_override("font_size", 24)
		name_lbl.add_theme_color_override("font_outline_color", u_color)
		name_lbl.add_theme_constant_override("outline_size", 10)
		vbox.add_child(name_lbl)

		var hp_lbl = Label.new()
		hp_lbl.text = _format_hp_text(c)
		hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hp_lbl.custom_minimum_size = Vector2(container_width, 28)
		hp_lbl.add_theme_font_size_override("font_size", 22)
		hp_lbl.add_theme_color_override("font_outline_color", u_color)
		hp_lbl.add_theme_constant_override("outline_size", 10)
		vbox.add_child(hp_lbl)

		wrapper.set_meta("glow_panel", glow_panel)
		wrapper.set_meta("blood_tex", blood_tex)
		wrapper.set_meta("name_lbl", name_lbl)
		wrapper.set_meta("hp_lbl", hp_lbl)

		wrapper.add_child(vbox)
		init_canvas.add_child(wrapper)
		init_nodes_dict[c.id] = wrapper
