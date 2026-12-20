extends Node

var cp
var window: Window

var combatants: Array = []
var current_turn: int = 0
var current_round: int = 1
var is_combat_active: bool = false
var next_combatant_id: int = 0

var cb_list_container: VBoxContainer
var portrait_option: OptionButton
var combat_name_input: LineEdit
var round_label: Label
var combat_toggle: CheckBox
var enemy_preset_option: OptionButton


func setup(panel_ref) -> void:
	cp = panel_ref
	_build_ui()


func _build_ui() -> void:
	var vbox = cp.create_subwindow("⚔️ Управление Боем", Vector2i(560, 740))
	window = vbox.get_meta("owner_window")

	var header = HBoxContainer.new()
	combat_toggle = CheckBox.new()
	combat_toggle.text = "Режим Боя (Показать Инициативу)"
	combat_toggle.toggled.connect(_on_combat_toggled)
	header.add_child(combat_toggle)
	vbox.add_child(header)

	var round_box = HBoxContainer.new()
	round_label = Label.new()
	round_label.text = "Раунд: 1"
	round_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var next_turn_btn = Button.new()
	next_turn_btn.text = "Следующий Ход ➡️"
	next_turn_btn.pressed.connect(_next_turn)
	round_box.add_child(round_label)
	round_box.add_child(next_turn_btn)
	vbox.add_child(round_box)

	vbox.add_child(HSeparator.new())

	var manual_add_label = Label.new()
	manual_add_label.text = "Добавить участника:"
	vbox.add_child(manual_add_label)

	var add_box = HBoxContainer.new()
	portrait_option = OptionButton.new()
	portrait_option.clip_text = true
	portrait_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	combat_name_input = LineEdit.new()
	combat_name_input.placeholder_text = "Имя (авто)"
	combat_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var add_btn = Button.new()
	add_btn.text = "➕"
	add_btn.pressed.connect(_add_combatant)
	add_box.add_child(portrait_option)
	add_box.add_child(combat_name_input)
	add_box.add_child(add_btn)
	vbox.add_child(add_box)

	var save_preset_btn = Button.new()
	save_preset_btn.text = "💾 Сохранить как пресет врага"
	save_preset_btn.pressed.connect(_on_save_enemy_preset)
	vbox.add_child(save_preset_btn)

	var preset_row = HBoxContainer.new()
	enemy_preset_option = OptionButton.new()
	enemy_preset_option.clip_text = true
	enemy_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var add_preset_btn = Button.new()
	add_preset_btn.text = "➕ Спавн"
	add_preset_btn.pressed.connect(_on_add_enemy_preset)
	var del_preset_btn = Button.new()
	del_preset_btn.text = "❌"
	del_preset_btn.pressed.connect(_on_del_enemy_preset)
	preset_row.add_child(enemy_preset_option)
	preset_row.add_child(add_preset_btn)
	preset_row.add_child(del_preset_btn)
	vbox.add_child(preset_row)

	vbox.add_child(HSeparator.new())

	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cb_list_container = VBoxContainer.new()
	cb_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(cb_list_container)
	vbox.add_child(scroll)

	var clear_btn = Button.new()
	clear_btn.text = "🗑️ Очистить инициативу"
	clear_btn.pressed.connect(func():
		combatants.clear()
		current_turn = 0
		current_round = 1
		sync_ui()
	)
	vbox.add_child(clear_btn)


func save_to_config(cfg: ConfigFile, section: String) -> void:
	var portable_list: Array = []
	for c in combatants:
		var copy = c.duplicate(true)
		if copy.has("portrait"):
			copy["portrait"] = cp.to_relative_path(str(copy["portrait"]), cp.portraits_dir, "Portraits")
		portable_list.append(copy)
	cfg.set_value(section, "combatants", portable_list)
	cfg.set_value(section, "c_turn", current_turn)
	cfg.set_value(section, "c_round", current_round)


func load_from_config(cfg: ConfigFile, section: String) -> void:
	combatants = cfg.get_value(section, "combatants", [])
	for c in combatants:
		next_combatant_id = max(next_combatant_id, int(c.get("id", 0)))
		if c.has("portrait") and str(c["portrait"]) != "":
			c["portrait"] = cp.resolve_asset_path(str(c["portrait"]), cp.portraits_dir, "Portraits")
		_normalize_combatant(c)
	current_turn = cfg.get_value(section, "c_turn", 0)
	current_round = cfg.get_value(section, "c_round", 1)
	sync_ui()


func reset_for_new_map() -> void:
	combatants.clear()
	current_turn = 0
	current_round = 1
	sync_ui()


func load_enemy_presets() -> void:
	if not enemy_preset_option:
		return
	enemy_preset_option.clear()
	enemy_preset_option.add_item("--- Выберите Врага ---")
	cp.config.load(cp.config_path)
	if cp.config.has_section("enemy_presets"):
		for key in cp.config.get_section_keys("enemy_presets"):
			enemy_preset_option.add_item(key)


func _is_serious_damage(c: Dictionary) -> bool:
	var h_max = int(c.get("hp_max", 0))
	var h_cur = int(c.get("hp_cur", 0))
	return h_max > 0 and float(h_cur) < float(h_max) * 0.5


func _normalize_combatant(c: Dictionary) -> void:
	if not c.has("hp_max"): c["hp_max"] = 10
	if not c.has("hp_cur"): c["hp_cur"] = int(c["hp_max"])
	if not c.has("hp_temp"): c["hp_temp"] = 0
	if not c.has("show_hp"): c["show_hp"] = bool(c.get("show_note", false))
	c["bloodied"] = _is_serious_damage(c)


func _update_serious_damage_label(lbl: Label, active: bool) -> void:
	if not is_instance_valid(lbl):
		return
	lbl.text = "Серьёзный урон"
	lbl.modulate = Color(1.0, 0.25, 0.25, 1.0) if active else Color(0.6, 0.6, 0.6, 0.35)


func _on_combat_toggled(is_on: bool) -> void:
	is_combat_active = is_on
	Events.combat_mode_toggled.emit(is_on)
	sync_ui()


func _next_turn() -> void:
	if combatants.size() == 0:
		return
	current_turn += 1
	if current_turn >= combatants.size():
		current_turn = 0
		current_round += 1
	sync_ui()


func _add_combatant() -> void:
	if portrait_option.selected <= 0:
		return
	var file = portrait_option.get_item_text(portrait_option.selected)
	var final_name = combat_name_input.text.strip_edges()
	if final_name == "":
		final_name = file.get_basename().capitalize()

	next_combatant_id += 1
	combatants.append({
		"id": next_combatant_id,
		"name": final_name,
		"portrait": cp.portraits_dir + "/" + file,
		"color": Color.WHITE,
		"hp_cur": 10,
		"hp_max": 10,
		"hp_temp": 0,
		"show_hp": false,
		"bloodied": false
	})
	combat_name_input.text = ""
	sync_ui()


func _on_save_enemy_preset() -> void:
	if portrait_option.selected <= 0:
		return
	var file = portrait_option.get_item_text(portrait_option.selected)
	var p_name = combat_name_input.text.strip_edges()
	if p_name == "":
		p_name = file.get_basename().capitalize()

	cp.config.load(cp.config_path)
	cp.config.set_value("enemy_presets", p_name, file)
	cp.config.save(cp.config_path)
	load_enemy_presets()

	for i in range(enemy_preset_option.item_count):
		if enemy_preset_option.get_item_text(i) == p_name:
			enemy_preset_option.selected = i
			break


func _on_add_enemy_preset() -> void:
	if enemy_preset_option.selected <= 0:
		return
	var p_name = enemy_preset_option.get_item_text(enemy_preset_option.selected)

	cp.config.load(cp.config_path)
	var file = cp.config.get_value("enemy_presets", p_name, "")
	if file == "":
		return

	next_combatant_id += 1
	combatants.append({
		"id": next_combatant_id,
		"name": p_name,
		"portrait": cp.portraits_dir + "/" + file,
		"color": Color.WHITE,
		"hp_cur": 10,
		"hp_max": 10,
		"hp_temp": 0,
		"show_hp": false,
		"bloodied": false
	})
	sync_ui()


func _on_del_enemy_preset() -> void:
	if enemy_preset_option.selected <= 0:
		return
	var p_name = enemy_preset_option.get_item_text(enemy_preset_option.selected)

	cp.config.load(cp.config_path)
	if cp.config.has_section_key("enemy_presets", p_name):
		cp.config.erase_section_key("enemy_presets", p_name)
		cp.config.save(cp.config_path)
	load_enemy_presets()


func _move_combatant(idx: int, dir: int) -> void:
	var new_idx = idx + dir
	if new_idx < 0 or new_idx >= combatants.size():
		return
	var temp = combatants[idx]
	combatants[idx] = combatants[new_idx]
	combatants[new_idx] = temp

	if current_turn == idx: current_turn = new_idx
	elif current_turn == new_idx: current_turn = idx

	sync_ui()


func _remove_combatant(idx: int) -> void:
	combatants.remove_at(idx)
	if current_turn >= combatants.size():
		current_turn = max(0, combatants.size() - 1)
	sync_ui()


func _on_combatant_color_changed(new_color: Color, idx: int) -> void:
	combatants[idx]["color"] = new_color
	cp.save_map_settings()
	Events.initiative_updated.emit(combatants, current_turn, current_round)


func _on_combatant_hp_changed(val: float, idx: int, field: String, status_lbl: Label) -> void:
	if idx < 0 or idx >= combatants.size():
		return
	combatants[idx][field] = int(val)
	var is_dmg = _is_serious_damage(combatants[idx])
	combatants[idx]["bloodied"] = is_dmg
	_update_serious_damage_label(status_lbl, is_dmg)
	cp.save_map_settings()
	Events.initiative_updated.emit(combatants, current_turn, current_round)


func _on_combatant_show_hp_toggled(pressed: bool, idx: int) -> void:
	if idx < 0 or idx >= combatants.size():
		return
	combatants[idx]["show_hp"] = pressed
	cp.save_map_settings()
	Events.initiative_updated.emit(combatants, current_turn, current_round)


func _make_hp_spinbox(val: int, tooltip: String) -> SpinBox:
	var sb = SpinBox.new()
	sb.min_value = 0
	sb.max_value = 9999
	sb.step = 1
	sb.value = val
	sb.allow_greater = true
	sb.update_on_text_changed = true
	sb.tooltip_text = tooltip
	sb.custom_minimum_size = Vector2(74, 0)
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sb


func sync_ui() -> void:
	round_label.text = "Раунд: " + str(current_round)
	for child in cb_list_container.get_children():
		child.queue_free()

	for i in range(combatants.size()):
		var c = combatants[i]
		_normalize_combatant(c)

		var item_vbox = VBoxContainer.new()
		item_vbox.add_theme_constant_override("separation", 4)

		var row1 = HBoxContainer.new()
		var indicator = Label.new()
		indicator.text = "▶ " if i == current_turn else "  "
		indicator.modulate = Color.GREEN if i == current_turn else Color.WHITE

		var color_picker = ColorPickerButton.new()
		color_picker.custom_minimum_size = Vector2(30, 0)
		color_picker.color = c.get("color", Color.WHITE)
		color_picker.color_changed.connect(_on_combatant_color_changed.bind(i))

		var n_label = Label.new()
		n_label.text = c.name
		n_label.clip_text = true
		n_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var btn_up = Button.new(); btn_up.text = "⬆️"; btn_up.pressed.connect(func(): _move_combatant(i, -1))
		var btn_down = Button.new(); btn_down.text = "⬇️"; btn_down.pressed.connect(func(): _move_combatant(i, 1))
		var btn_del = Button.new(); btn_del.text = "❌"; btn_del.pressed.connect(func(): _remove_combatant(i))

		row1.add_child(indicator); row1.add_child(color_picker); row1.add_child(n_label)
		row1.add_child(btn_up); row1.add_child(btn_down); row1.add_child(btn_del)

		var status_lbl = Label.new()
		status_lbl.tooltip_text = "Включается автоматически, когда текущие ХП меньше половины от максимальных"
		_update_serious_damage_label(status_lbl, c.get("bloodied", false))

		var row2 = HBoxContainer.new()
		row2.add_theme_constant_override("separation", 6)

		var lbl_hp = Label.new(); lbl_hp.text = "ХП:"
		var cur_sb = _make_hp_spinbox(int(c.get("hp_cur", 10)), "Текущие хиты")
		var lbl_slash = Label.new(); lbl_slash.text = "/"
		var max_sb = _make_hp_spinbox(int(c.get("hp_max", 10)), "Максимальные хиты")
		var lbl_plus = Label.new(); lbl_plus.text = "+ Врем:"
		var temp_sb = _make_hp_spinbox(int(c.get("hp_temp", 0)), "Временные хиты")

		cur_sb.value_changed.connect(_on_combatant_hp_changed.bind(i, "hp_cur", status_lbl))
		max_sb.value_changed.connect(_on_combatant_hp_changed.bind(i, "hp_max", status_lbl))
		temp_sb.value_changed.connect(_on_combatant_hp_changed.bind(i, "hp_temp", status_lbl))

		row2.add_child(lbl_hp); row2.add_child(cur_sb)
		row2.add_child(lbl_slash); row2.add_child(max_sb)
		row2.add_child(lbl_plus); row2.add_child(temp_sb)

		var row3 = HBoxContainer.new()
		var show_check = CheckBox.new()
		show_check.text = "Всем 👁️"
		show_check.button_pressed = c.get("show_hp", false)
		show_check.toggled.connect(_on_combatant_show_hp_toggled.bind(i))

		var spacer = Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		row3.add_child(show_check)
		row3.add_child(spacer)
		row3.add_child(status_lbl)

		item_vbox.add_child(row1)
		item_vbox.add_child(row2)
		item_vbox.add_child(row3)
		item_vbox.add_child(HSeparator.new())

		cb_list_container.add_child(item_vbox)

	Events.initiative_updated.emit(combatants, current_turn, current_round)
	cp.save_map_settings()
