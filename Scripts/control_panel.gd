extends Window

const CombatPanelScript = preload("res://Scripts/panel_combat.gd")
const AiWorkshopScript = preload("res://Scripts/panel_ai_workshop.gd")
const WeatherPanelScript = preload("res://Scripts/panel_weather.gd")

const MARKER_SIZES: Array[float] = [0.5, 1.0, 2.0, 3.0, 4.0, 5.0]
const MARKER_SIZE_LABELS: Array[String] = ["1/2x1/2", "1x1", "2x2", "3x3", "4x4", "5x5"]
const DEFAULT_GRID_COLOR := Color("0000005a")
const DEFAULT_MAP_COLOR := Color("afafaf")
const ACCENT_HOVER_COLOR := Color("9f6400")

var ui_theme: Theme

# --- УЗЛЫ ИЗ СЦЕНЫ control_panel.tscn ---
var screen_option: OptionButton
var map_check: CheckBox
var map_list_option: OptionButton
var save_cam_btn: Button
var load_cam_btn: Button

# --- ОКНА ПОДМЕНЮ И МОДУЛИ ---
var _subwindows: Array[Window] = []
var dice_window: Window
var map_window: Window
var fow_window: Window

var weather_panel
var combat_panel
var ai_workshop

# --- ЭЛЕМЕНТЫ ПОДМЕНЮ: КУБИКИ ---
var formula_input: LineEdit
var roll_button: Button
var advantage_check: CheckBox
var preset_name_input: LineEdit
var save_preset_button: Button
var preset_list_option: OptionButton
var dice_color_picker: ColorPickerButton
var label_color_picker: ColorPickerButton
var dice_metallic_slider: HSlider
var dice_roughness_slider: HSlider

# --- ЭЛЕМЕНТЫ ПОДМЕНЮ: КАРТА, МЕТКИ, ТЕКСТ И УКАЗКА ---
var grid_size_box: SpinBox
var grid_offset_x_box: SpinBox
var grid_offset_y_box: SpinBox
var grid_thickness_box: SpinBox
var grid_color_picker: ColorPickerButton
var map_color_picker: ColorPickerButton
var marker_size_option: OptionButton
var marker_folder_option: OptionButton
var marker_item_list: ItemList
var marker_preview_rect: TextureRect
var marker_selected_label: Label

var text_mode_check: CheckBox
var text_marker_input: LineEdit
var text_marker_color_picker: ColorPickerButton
var text_marker_size_box: SpinBox

var ping_ring_picker: ColorPickerButton
var ping_trail_picker: ColorPickerButton
var ping_intensity_slider: HSlider
var ping_size_box: SpinBox
var measure_line_color_picker: ColorPickerButton

# --- ЭЛЕМЕНТЫ ПОДМЕНЮ: ТУМАН ВОЙНЫ ---
var fow_check: CheckBox
var fow_edit_check: CheckBox
var fow_color_picker: ColorPickerButton
var fow_speed_slider: HSlider
var fow_tool_option: OptionButton
var fow_brush_box: SpinBox

# --- ДАННЫЕ И ПУТИ ---
var config = ConfigFile.new()
var config_path: String = ""
var current_map_path: String = ""
var current_map_name: String = ""
var current_marker_rel: String = ""
var is_loading_map: bool = false
var last_saved_cam: Dictionary = {}

var base_dir: String = ""
var maps_dir: String = ""
var markers_dir: String = ""
var portraits_dir: String = ""

var folder_refresh_timer: Timer
var _cached_maps: PackedStringArray = []
var _cached_markers: PackedStringArray = []
var _cached_marker_folders: PackedStringArray = []
var _cached_portraits: PackedStringArray = []
var _marker_thumb_cache: Dictionary = {}

var current_tool_mode: String = "brush" # "brush" или "rect"
var current_brush_size: int = 2


func _ready() -> void:
	always_on_top = true
	borderless = false
	min_size = Vector2i(240, 260)
	close_requested.connect(func(): get_tree().quit())

	ui_theme = _build_flat_theme()
	theme = ui_theme

	base_dir = OS.get_executable_path().get_base_dir()
	if OS.has_feature("editor"):
		base_dir = ProjectSettings.globalize_path("res://")
	base_dir = base_dir.replace("\\", "/").trim_suffix("/")
	maps_dir = base_dir + "/Maps"
	markers_dir = base_dir + "/Markers"
	portraits_dir = base_dir + "/Portraits"
	config_path = base_dir + "/dnd_presets.cfg"
	_migrate_legacy_config_if_needed()

	screen_option = find_child("ScreenOption", true, false)
	map_check = find_child("MapCheck", true, false)
	map_list_option = find_child("MapListOption", true, false)
	save_cam_btn = find_child("SaveCamBtn", true, false)
	load_cam_btn = find_child("LoadCamBtn", true, false)

	if screen_option:
		screen_option.clear()
		for i in range(DisplayServer.get_screen_count()):
			var sz = DisplayServer.screen_get_size(i)
			screen_option.add_item("Монитор %d (%dx%d)" % [i + 1, sz.x, sz.y])
		screen_option.item_selected.connect(func(index): Events.overlay_screen_changed.emit(index))

	if map_check:
		map_check.toggled.connect(_on_map_toggled)
	if map_list_option:
		map_list_option.clip_text = true
		map_list_option.item_selected.connect(_on_map_selected)
	if save_cam_btn:
		save_cam_btn.pressed.connect(_on_save_camera_pressed)
	if load_cam_btn:
		load_cam_btn.pressed.connect(_on_load_camera_pressed)

	var gm_btn = find_child("GmMapControl", true, false)
	if gm_btn and gm_btn is Button:
		gm_btn.pressed.connect(func(): Events.gm_map_toggled.emit())

	_build_dice_ui()
	_build_map_ui()
	_build_fow_ui()
	await get_tree().process_frame

	weather_panel = WeatherPanelScript.new(); add_child(weather_panel); weather_panel.setup(self)
	await get_tree().process_frame

	combat_panel = CombatPanelScript.new(); add_child(combat_panel); combat_panel.setup(self)
	await get_tree().process_frame

	ai_workshop = AiWorkshopScript.new(); add_child(ai_workshop); ai_workshop.setup(self)
	await get_tree().process_frame

	_bind_menu_button("DiceControl", dice_window)
	_bind_menu_button("MapControl", map_window)
	_bind_menu_button("WeatherControl", weather_panel.window)
	_bind_menu_button("FowControl", fow_window)
	_bind_menu_button("FightControl", combat_panel.window)
	_bind_menu_button("GenControl", ai_workshop.window)

	Events.markers_state_saved.connect(_on_markers_state_saved)
	Events.zones_state_saved.connect(_on_zones_state_saved)
	Events.fow_state_saved.connect(_on_fow_state_saved)
	Events.camera_saved.connect(_on_camera_saved)

	refresh_folders()
	_load_global_settings()
	ai_workshop.load_settings()
	ai_workshop.refresh_ref_list()

	folder_refresh_timer = Timer.new()
	folder_refresh_timer.wait_time = 2.0
	folder_refresh_timer.autostart = true
	folder_refresh_timer.timeout.connect(refresh_folders)
	add_child(folder_refresh_timer)


func _exit_tree() -> void:
	for w in _subwindows:
		if is_instance_valid(w) and not w.is_inside_tree():
			w.free()
	_subwindows.clear()


# ==========================================
# --- ПОРТАТИВНЫЕ ПУТИ И МИГРАЦИЯ КОНФИГА ---
# ==========================================
func _migrate_legacy_config_if_needed() -> void:
	if FileAccess.file_exists(config_path):
		return
	var legacy_path = ProjectSettings.globalize_path("user://dnd_presets.cfg")
	if FileAccess.file_exists(legacy_path):
		DirAccess.copy_absolute(legacy_path, config_path)


func to_relative_path(raw_path: String, root_dir: String, folder_marker: String) -> String:
	if raw_path == "":
		return ""
	var norm = raw_path.replace("\\", "/")
	while norm.contains("//"):
		norm = norm.replace("//", "/")
	var norm_root = root_dir.replace("\\", "/").trim_suffix("/") + "/"
	if norm.begins_with(norm_root):
		return norm.substr(norm_root.length())
	var token = "/" + folder_marker + "/"
	var idx = norm.rfind(token)
	if idx != -1:
		return norm.substr(idx + token.length())
	return norm


func resolve_asset_path(saved_path: String, root_dir: String, folder_marker: String) -> String:
	if saved_path == "":
		return ""
	var rel = to_relative_path(saved_path, root_dir, folder_marker)
	return root_dir.replace("\\", "/").trim_suffix("/") + "/" + rel


func _get_map_section() -> String:
	if current_map_name == "":
		return ""
	return "map_rel_" + current_map_name.md5_text()


func _find_existing_map_section(cfg: ConfigFile) -> String:
	var rel_sec = _get_map_section()
	if rel_sec != "" and cfg.has_section(rel_sec):
		return rel_sec
	if current_map_path != "":
		var abs_sec = "map_" + current_map_path.md5_text()
		if cfg.has_section(abs_sec):
			return abs_sec
		var dbl_sec = "map_" + (base_dir + "//Maps/" + current_map_name).md5_text()
		if cfg.has_section(dbl_sec):
			return dbl_sec
	return ""


# ==========================================
# --- ПЛОСКАЯ ТЕМА ИНТЕРФЕЙСА ---
# ==========================================
func _make_flat_style(bg_col: Color, border_col: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _build_flat_theme() -> Theme:
	var t := Theme.new()
	var sb_normal := _make_flat_style(Color(0.22, 0.22, 0.24, 1.0), Color(0.32, 0.32, 0.35, 1.0), 1)
	var sb_hover := _make_flat_style(ACCENT_HOVER_COLOR, ACCENT_HOVER_COLOR, 1)
	var sb_pressed := _make_flat_style(ACCENT_HOVER_COLOR.darkened(0.18), ACCENT_HOVER_COLOR, 1)
	var sb_disabled := _make_flat_style(Color(0.16, 0.16, 0.17, 0.7), Color(0.22, 0.22, 0.24, 0.7), 1)
	var sb_focus := StyleBoxEmpty.new()

	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, sb_normal)
		t.set_stylebox("hover", cls, sb_hover)
		t.set_stylebox("pressed", cls, sb_pressed)
		t.set_stylebox("hover_pressed", cls, sb_pressed)
		t.set_stylebox("disabled", cls, sb_disabled)
		t.set_stylebox("focus", cls, sb_focus)
		t.set_color("font_color", cls, Color(0.94, 0.94, 0.94, 1.0))
		t.set_color("font_hover_color", cls, Color.BLACK)
		t.set_color("font_pressed_color", cls, Color.BLACK)
		t.set_color("font_hover_pressed_color", cls, Color.BLACK)
		t.set_color("font_focus_color", cls, Color(0.94, 0.94, 0.94, 1.0))

	var sb_chk_normal := _make_flat_style(Color(0, 0, 0, 0))
	t.set_stylebox("normal", "CheckBox", sb_chk_normal)
	t.set_stylebox("hover", "CheckBox", sb_hover)
	t.set_stylebox("pressed", "CheckBox", sb_chk_normal)
	t.set_stylebox("hover_pressed", "CheckBox", sb_hover)
	t.set_stylebox("focus", "CheckBox", sb_focus)
	t.set_color("font_color", "CheckBox", Color(0.94, 0.94, 0.94, 1.0))
	t.set_color("font_hover_color", "CheckBox", Color.BLACK)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.BLACK)
	t.set_color("font_pressed_color", "CheckBox", Color(0.94, 0.94, 0.94, 1.0))

	return t


# ==========================================
# --- ОБЩИЕ ХЕЛПЕРЫ ДЛЯ ПОДМЕНЮ ---
# ==========================================
func _bind_menu_button(btn_name: String, target_win: Window) -> void:
	var btn = find_child(btn_name, true, false)
	if btn and btn is Button and target_win:
		btn.pressed.connect(func():
			if not target_win.is_inside_tree():
				add_child(target_win)
			if target_win.visible:
				target_win.hide()
			else:
				var scr = DisplayServer.window_get_current_screen(get_window_id())
				var scr_pos = DisplayServer.screen_get_position(scr)
				var scr_size = DisplayServer.screen_get_size(scr)
				target_win.size = Vector2i(
					min(target_win.size.x, scr_size.x - 60),
					min(target_win.size.y, scr_size.y - 80)
				)
				target_win.always_on_top = true
				target_win.position = scr_pos + (scr_size - target_win.size) / 2
				target_win.show()
				target_win.grab_focus()
		)


func create_subwindow(win_title: String, win_size: Vector2i) -> VBoxContainer:
	var w = Window.new()
	w.title = win_title
	w.size = win_size
	w.min_size = Vector2i(360, 260)
	w.visible = false
	w.transient = false
	w.exclusive = false
	w.always_on_top = false
	w.theme = ui_theme
	w.close_requested.connect(func(): w.hide())
	_subwindows.append(w)

	var bg = ColorRect.new()
	bg.color = Color(0.14, 0.14, 0.15, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.add_child(bg)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	w.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	vbox.set_meta("owner_window", w)
	return vbox


func make_labeled_row(parent: VBoxContainer, text: String, control: Control) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl = Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	row.add_child(control)
	parent.add_child(row)
	return row


# ==========================================
# --- 1. ПОДМЕНЮ: КУБИКИ ---
# ==========================================
func _build_dice_ui() -> void:
	var vbox = create_subwindow("🎲 Кубики", Vector2i(470, 460))
	dice_window = vbox.get_meta("owner_window")

	var roll_row = HBoxContainer.new()
	formula_input = LineEdit.new()
	formula_input.placeholder_text = "Напр: 2d6+3"
	formula_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_button = Button.new()
	roll_button.text = "🎲 Бросить"
	roll_button.pressed.connect(_on_roll_button_pressed)
	roll_row.add_child(formula_input)
	roll_row.add_child(roll_button)
	vbox.add_child(roll_row)

	advantage_check = CheckBox.new()
	advantage_check.text = "Бросок с преимуществом"
	vbox.add_child(advantage_check)

	vbox.add_child(HSeparator.new())

	var preset_save_row = HBoxContainer.new()
	preset_name_input = LineEdit.new()
	preset_name_input.placeholder_text = "Имя пресета"
	preset_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_preset_button = Button.new()
	save_preset_button.text = "💾 Сохранить"
	save_preset_button.pressed.connect(_on_save_preset_pressed)
	preset_save_row.add_child(preset_name_input)
	preset_save_row.add_child(save_preset_button)
	vbox.add_child(preset_save_row)

	preset_list_option = OptionButton.new()
	preset_list_option.clip_text = true
	preset_list_option.item_selected.connect(_on_preset_selected)
	make_labeled_row(vbox, "Пресет:", preset_list_option)

	vbox.add_child(HSeparator.new())

	dice_color_picker = ColorPickerButton.new()
	dice_color_picker.color = Color.WHITE
	dice_color_picker.color_changed.connect(func(c): Events.dice_color_changed.emit(c); _save_global_appearance())
	make_labeled_row(vbox, "Цвет кубов (общий):", dice_color_picker)

	label_color_picker = ColorPickerButton.new()
	label_color_picker.color = Color.BLACK
	label_color_picker.color_changed.connect(func(c): Events.label_color_changed.emit(c); _save_global_appearance())
	make_labeled_row(vbox, "Цвет цифр (общий):", label_color_picker)

	dice_metallic_slider = HSlider.new()
	dice_metallic_slider.min_value = 0.0; dice_metallic_slider.max_value = 1.0; dice_metallic_slider.step = 0.01; dice_metallic_slider.value = 0.0
	dice_metallic_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dice_metallic_slider.value_changed.connect(func(_v): _emit_and_save_dice_material())
	make_labeled_row(vbox, "Металличность:", dice_metallic_slider)

	dice_roughness_slider = HSlider.new()
	dice_roughness_slider.min_value = 0.0; dice_roughness_slider.max_value = 1.0; dice_roughness_slider.step = 0.01; dice_roughness_slider.value = 0.45
	dice_roughness_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dice_roughness_slider.value_changed.connect(func(_v): _emit_and_save_dice_material())
	make_labeled_row(vbox, "Шероховатость (мат):", dice_roughness_slider)


# ==========================================
# --- 2. ПОДМЕНЮ: КАРТА, МЕТКИ, ТЕКСТ И УКАЗКА ---
# ==========================================
func _build_map_ui() -> void:
	var outer_vbox = create_subwindow("🗺️ Карта, Метки, Текст и Указка", Vector2i(580, 860))
	map_window = outer_vbox.get_meta("owner_window")

	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(scroll)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	var lbl_grid = Label.new()
	lbl_grid.text = "Настройки сетки:"
	vbox.add_child(lbl_grid)

	grid_size_box = SpinBox.new()
	grid_size_box.min_value = 0.1; grid_size_box.max_value = 20.0; grid_size_box.step = 0.05; grid_size_box.value = 1.0
	grid_size_box.value_changed.connect(_on_map_setting_changed)
	make_labeled_row(vbox, "Размер клетки:", grid_size_box)

	grid_offset_x_box = SpinBox.new()
	grid_offset_x_box.min_value = -50.0; grid_offset_x_box.max_value = 50.0; grid_offset_x_box.step = 0.05; grid_offset_x_box.value = 0.0
	grid_offset_x_box.value_changed.connect(_on_map_setting_changed)
	make_labeled_row(vbox, "Смещение X:", grid_offset_x_box)

	grid_offset_y_box = SpinBox.new()
	grid_offset_y_box.min_value = -50.0; grid_offset_y_box.max_value = 50.0; grid_offset_y_box.step = 0.05; grid_offset_y_box.value = 0.0
	grid_offset_y_box.value_changed.connect(_on_map_setting_changed)
	make_labeled_row(vbox, "Смещение Y:", grid_offset_y_box)

	grid_thickness_box = SpinBox.new()
	grid_thickness_box.min_value = 0.005; grid_thickness_box.max_value = 0.5; grid_thickness_box.step = 0.005; grid_thickness_box.value = 0.03
	grid_thickness_box.value_changed.connect(func(v): Events.grid_thickness_changed.emit(v); save_map_settings())
	make_labeled_row(vbox, "Толщина линий:", grid_thickness_box)

	grid_color_picker = ColorPickerButton.new()
	grid_color_picker.color = DEFAULT_GRID_COLOR
	grid_color_picker.color_changed.connect(func(c): Events.grid_color_changed.emit(c); save_map_settings())
	make_labeled_row(vbox, "Цвет сетки:", grid_color_picker)

	map_color_picker = ColorPickerButton.new()
	map_color_picker.color = DEFAULT_MAP_COLOR
	map_color_picker.color_changed.connect(func(c): Events.map_color_changed.emit(c); save_map_settings())
	make_labeled_row(vbox, "Цвет мира (освещение):", map_color_picker)

	vbox.add_child(HSeparator.new())

	var lbl_markers = Label.new()
	lbl_markers.text = "Метки на карте (R при переносе — поворот на 45°):"
	lbl_markers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_markers)

	marker_size_option = OptionButton.new()
	for sz in MARKER_SIZE_LABELS:
		marker_size_option.add_item(sz)
	marker_size_option.selected = 1
	marker_size_option.item_selected.connect(func(idx):
		Events.marker_size_changed.emit(MARKER_SIZES[idx])
		save_map_settings()
	)
	make_labeled_row(vbox, "Размер метки:", marker_size_option)

	marker_folder_option = OptionButton.new()
	marker_folder_option.clip_text = true
	marker_folder_option.item_selected.connect(_on_marker_folder_selected)
	make_labeled_row(vbox, "Папка меток:", marker_folder_option)

	var preview_row = HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 10)

	var preview_bg = PanelContainer.new()
	preview_bg.custom_minimum_size = Vector2(54, 54)
	marker_preview_rect = TextureRect.new()
	marker_preview_rect.custom_minimum_size = Vector2(48, 48)
	marker_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	marker_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_bg.add_child(marker_preview_rect)

	marker_selected_label = Label.new()
	marker_selected_label.text = "Выбрано: Без значка"
	marker_selected_label.clip_text = true
	marker_selected_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	marker_selected_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marker_selected_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var clear_marker_btn = Button.new()
	clear_marker_btn.text = "✖ Без значка"
	clear_marker_btn.pressed.connect(func(): _apply_selected_marker(""))

	preview_row.add_child(preview_bg)
	preview_row.add_child(marker_selected_label)
	preview_row.add_child(clear_marker_btn)
	vbox.add_child(preview_row)

	marker_item_list = ItemList.new()
	marker_item_list.custom_minimum_size = Vector2(0, 220)
	marker_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	marker_item_list.icon_mode = ItemList.ICON_MODE_TOP
	marker_item_list.max_columns = 0
	marker_item_list.same_column_width = true
	marker_item_list.fixed_column_width = 92
	marker_item_list.fixed_icon_size = Vector2i(64, 64)
	marker_item_list.allow_reselect = true
	marker_item_list.item_selected.connect(_on_marker_item_selected)
	vbox.add_child(marker_item_list)

	vbox.add_child(HSeparator.new())

	var lbl_text = Label.new()
	lbl_text.text = "Текст на карте (как метки — двигать ЛКМ, крутить R, удалять ПКМ):"
	lbl_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_text)

	text_mode_check = CheckBox.new()
	text_mode_check.text = "📝 Режим нанесения текста на карту"
	text_mode_check.toggled.connect(func(_v): _emit_text_marker_mode())
	vbox.add_child(text_mode_check)

	text_marker_input = LineEdit.new()
	text_marker_input.placeholder_text = "Введи надпись..."
	text_marker_input.text_changed.connect(func(_t): _emit_text_marker_mode())
	make_labeled_row(vbox, "Надпись:", text_marker_input)

	text_marker_color_picker = ColorPickerButton.new()
	text_marker_color_picker.color = Color.WHITE
	text_marker_color_picker.color_changed.connect(func(_c): _emit_text_marker_mode())
	make_labeled_row(vbox, "Цвет текста:", text_marker_color_picker)

	text_marker_size_box = SpinBox.new()
	text_marker_size_box.min_value = 16; text_marker_size_box.max_value = 140; text_marker_size_box.step = 2; text_marker_size_box.value = 48
	text_marker_size_box.value_changed.connect(func(_v): _emit_text_marker_mode())
	make_labeled_row(vbox, "Размер текста:", text_marker_size_box)

	vbox.add_child(HSeparator.new())

	var lbl_ping = Label.new()
	lbl_ping.text = "Указка (Alt+ЛКМ), Линейка (Shift+ЛКМ) и Радиус (Shift+ПКМ):"
	lbl_ping.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_ping)

	measure_line_color_picker = ColorPickerButton.new()
	measure_line_color_picker.color = Color(0.2, 0.9, 1.0, 0.95)
	measure_line_color_picker.color_changed.connect(func(c):
		Events.measure_line_color_changed.emit(c)
		_save_global_appearance()
	)
	make_labeled_row(vbox, "Цвет линейки (общий):", measure_line_color_picker)

	ping_ring_picker = ColorPickerButton.new()
	ping_ring_picker.color = Color(1.0, 0.95, 0.8, 1.0)
	ping_ring_picker.color_changed.connect(func(_c): _emit_and_save_ping())
	make_labeled_row(vbox, "Цвет кольца:", ping_ring_picker)

	ping_trail_picker = ColorPickerButton.new()
	ping_trail_picker.color = Color(1.0, 0.45, 0.1, 1.0)
	ping_trail_picker.color_changed.connect(func(_c): _emit_and_save_ping())
	make_labeled_row(vbox, "Цвет шлейфа:", ping_trail_picker)

	ping_intensity_slider = HSlider.new()
	ping_intensity_slider.min_value = 0.5; ping_intensity_slider.max_value = 6.0; ping_intensity_slider.step = 0.1; ping_intensity_slider.value = 3.0
	ping_intensity_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ping_intensity_slider.value_changed.connect(func(_v): _emit_and_save_ping())
	make_labeled_row(vbox, "Яркость волны:", ping_intensity_slider)

	ping_size_box = SpinBox.new()
	ping_size_box.min_value = 1.0; ping_size_box.max_value = 15.0; ping_size_box.step = 0.5; ping_size_box.value = 4.5
	ping_size_box.value_changed.connect(func(_v): _emit_and_save_ping())
	make_labeled_row(vbox, "Размер указки (клеток):", ping_size_box)


# ==========================================
# --- 3. ПОДМЕНЮ: ТУМАН ВОЙНЫ ---
# ==========================================
func _build_fow_ui() -> void:
	var vbox = create_subwindow("🌫️ Туман Войны", Vector2i(560, 420))
	fow_window = vbox.get_meta("owner_window")

	fow_check = CheckBox.new()
	fow_check.text = "Включить Туман Войны"
	fow_check.set_pressed_no_signal(true)
	fow_check.toggled.connect(func(on): Events.fow_toggled.emit(on); save_map_settings())
	vbox.add_child(fow_check)

	fow_edit_check = CheckBox.new()
	fow_edit_check.text = "Редактировать (ЛКМ - открыть область, ПКМ - скрыть)"
	fow_edit_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fow_edit_check.toggled.connect(on_fow_edit_toggled)
	vbox.add_child(fow_edit_check)

	fow_color_picker = ColorPickerButton.new()
	fow_color_picker.color = Color(0.85, 0.85, 0.9, 1.0)
	fow_color_picker.color_changed.connect(func(c): Events.fow_color_changed.emit(c); _save_global_appearance())
	make_labeled_row(vbox, "Оттенок тумана (общий):", fow_color_picker)

	fow_speed_slider = HSlider.new()
	fow_speed_slider.min_value = 0.0; fow_speed_slider.max_value = 2.0; fow_speed_slider.step = 0.05; fow_speed_slider.value = 0.3
	fow_speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fow_speed_slider.value_changed.connect(func(v): Events.fow_speed_changed.emit(v); save_map_settings())
	make_labeled_row(vbox, "Скорость движения:", fow_speed_slider)

	vbox.add_child(HSeparator.new())

	fow_tool_option = OptionButton.new()
	fow_tool_option.add_item("🖌️ Кисть")
	fow_tool_option.add_item("⬜ Прямоугольник")
	fow_tool_option.item_selected.connect(on_tool_mode_selected)
	make_labeled_row(vbox, "Инструмент:", fow_tool_option)

	fow_brush_box = SpinBox.new()
	fow_brush_box.min_value = 1; fow_brush_box.max_value = 20; fow_brush_box.step = 1; fow_brush_box.value = current_brush_size
	fow_brush_box.value_changed.connect(on_brush_size_changed)
	make_labeled_row(vbox, "Размер кисти (клеток):", fow_brush_box)

	var btn_row = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	var hide_all_btn = Button.new()
	hide_all_btn.text = "🌑 Скрыть всю карту"
	hide_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hide_all_btn.pressed.connect(func(): Events.fow_fill_requested.emit(false))

	var reveal_all_btn = Button.new()
	reveal_all_btn.text = "☀️ Открыть всю карту"
	reveal_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reveal_all_btn.pressed.connect(func(): Events.fow_fill_requested.emit(true))

	btn_row.add_child(hide_all_btn)
	btn_row.add_child(reveal_all_btn)
	vbox.add_child(btn_row)


# ==========================================
# --- ГЛОБАЛЬНЫЕ НАСТРОЙКИ ВНЕШНЕГО ВИДА ---
# ==========================================
func _emit_text_marker_mode() -> void:
	Events.text_marker_mode_changed.emit(
		text_mode_check.button_pressed,
		text_marker_input.text,
		text_marker_color_picker.color,
		int(text_marker_size_box.value)
	)


func _emit_and_save_dice_material() -> void:
	Events.dice_material_changed.emit(dice_metallic_slider.value, dice_roughness_slider.value)
	_save_global_appearance()


func _emit_and_save_ping() -> void:
	Events.ping_settings_changed.emit(
		ping_ring_picker.color,
		ping_trail_picker.color,
		ping_intensity_slider.value,
		ping_size_box.value
	)
	_save_global_appearance()


func _save_global_appearance() -> void:
	config.load(config_path)
	config.set_value("global", "dice_col", dice_color_picker.color)
	config.set_value("global", "label_col", label_color_picker.color)
	config.set_value("global", "dice_metallic", dice_metallic_slider.value)
	config.set_value("global", "dice_roughness", dice_roughness_slider.value)
	config.set_value("global", "fow_col", fow_color_picker.color)
	config.set_value("global", "measure_line_col", measure_line_color_picker.color)
	config.set_value("global", "ping_ring_col", ping_ring_picker.color)
	config.set_value("global", "ping_trail_col", ping_trail_picker.color)
	config.set_value("global", "ping_intensity", ping_intensity_slider.value)
	config.set_value("global", "ping_size", ping_size_box.value)
	config.save(config_path)


# ==========================================
# --- ИНСТРУМЕНТЫ ЗОН, ТУМАНА ВОЙНЫ И КАМЕРЫ ---
# ==========================================
func on_edit_zones_toggled(is_on: bool) -> void:
	if is_on and fow_edit_check and fow_edit_check.button_pressed:
		fow_edit_check.set_pressed_no_signal(false)
		Events.fow_edit_toggled.emit(false)
	Events.edit_zones_toggled.emit(is_on)


func on_fow_edit_toggled(is_on: bool) -> void:
	if is_on and weather_panel and weather_panel.edit_zones_check and weather_panel.edit_zones_check.button_pressed:
		weather_panel.edit_zones_check.set_pressed_no_signal(false)
		Events.edit_zones_toggled.emit(false)
	Events.fow_edit_toggled.emit(is_on)


func on_tool_mode_selected(index: int) -> void:
	current_tool_mode = "brush" if index == 0 else "rect"
	if fow_tool_option: fow_tool_option.selected = index
	if weather_panel: weather_panel.sync_tool_ui(index, current_brush_size)
	Events.zone_tool_changed.emit(current_tool_mode, current_brush_size)


func on_brush_size_changed(val: float) -> void:
	current_brush_size = int(val)
	if fow_brush_box: fow_brush_box.set_value_no_signal(val)
	var mode_idx = 0 if current_tool_mode == "brush" else 1
	if weather_panel: weather_panel.sync_tool_ui(mode_idx, val)
	Events.zone_tool_changed.emit(current_tool_mode, current_brush_size)


func _on_save_camera_pressed() -> void:
	Events.camera_save_requested.emit()


func _on_camera_saved(cam_data: Dictionary) -> void:
	last_saved_cam = cam_data
	config.load(config_path)
	var sec = _get_map_section()
	if sec != "":
		config.set_value(sec, "cam_data", cam_data)
	else:
		config.set_value("global", "cam_data", cam_data)
	config.save(config_path)


func _on_load_camera_pressed() -> void:
	config.load(config_path)
	var data: Dictionary = {}
	var sec = _find_existing_map_section(config)
	if sec != "":
		data = config.get_value(sec, "cam_data", {})
	if data.is_empty():
		data = config.get_value("global", "cam_data", last_saved_cam)
	if not data.is_empty():
		Events.camera_load_requested.emit(data)


# ==========================================
# --- БРАУЗЕР МЕТОК (ПОДПАПКИ + ПРЕДПРОСМОТР) ---
# ==========================================
func scan_subfolders_recursive(root_path: String, prefix: String = "") -> PackedStringArray:
	var folders := PackedStringArray()
	if not DirAccess.dir_exists_absolute(root_path):
		DirAccess.make_dir_absolute(root_path)
		return folders
	var full_dir = root_path if prefix == "" else (root_path + "/" + prefix)
	var dir = DirAccess.open(full_dir)
	if not dir:
		return folders
	dir.list_dir_begin()
	var item = dir.get_next()
	var sub_names: Array[String] = []
	while item != "":
		if dir.current_is_dir() and not item.begins_with("."):
			sub_names.append(item)
		item = dir.get_next()
	sub_names.sort()
	for s in sub_names:
		var rel = s if prefix == "" else (prefix + "/" + s)
		folders.append(rel)
		var nested = scan_subfolders_recursive(root_path, rel)
		for n in nested:
			folders.append(n)
	return folders


func scan_image_files_recursive(root_path: String, prefix: String = "") -> PackedStringArray:
	var files := PackedStringArray()
	if not DirAccess.dir_exists_absolute(root_path):
		DirAccess.make_dir_absolute(root_path)
		return files
	var full_dir = root_path if prefix == "" else (root_path + "/" + prefix)
	var dir = DirAccess.open(full_dir)
	if not dir:
		return files
	dir.list_dir_begin()
	var item = dir.get_next()
	var local_files: Array[String] = []
	var sub_dirs: Array[String] = []
	while item != "":
		if dir.current_is_dir():
			if not item.begins_with("."):
				sub_dirs.append(item)
		else:
			var ext = item.get_extension().to_lower()
			if ext in ["png", "jpg", "jpeg", "webp"] and not item.ends_with(".import"):
				local_files.append(item if prefix == "" else (prefix + "/" + item))
		item = dir.get_next()
	local_files.sort()
	sub_dirs.sort()
	for f in local_files:
		files.append(f)
	for s in sub_dirs:
		var rel = s if prefix == "" else (prefix + "/" + s)
		var nested = scan_image_files_recursive(root_path, rel)
		for nf in nested:
			files.append(nf)
	return files


func _get_marker_thumbnail(rel_path: String) -> Texture2D:
	if rel_path == "":
		return null
	if _marker_thumb_cache.has(rel_path):
		return _marker_thumb_cache[rel_path]
	var full_path = markers_dir + "/" + rel_path
	var img = Image.new()
	if img.load(full_path) != OK:
		return null
	var w = img.get_width()
	var h = img.get_height()
	var max_side = max(w, h)
	if max_side > 64:
		var sc = 64.0 / float(max_side)
		img.resize(max(1, int(round(w * sc))), max(1, int(round(h * sc))), Image.INTERPOLATE_LANCZOS)
	var tex = ImageTexture.create_from_image(img)
	_marker_thumb_cache[rel_path] = tex
	return tex


func _sync_marker_browser() -> bool:
	if not marker_folder_option or not marker_item_list:
		return false
	if marker_folder_option.is_inside_tree() and marker_folder_option.get_popup().visible:
		return false

	var folders = scan_subfolders_recursive(markers_dir)
	var all_markers = scan_image_files_recursive(markers_dir)
	if folders == _cached_marker_folders and all_markers == _cached_markers and marker_folder_option.item_count >= 2:
		return false

	_cached_marker_folders = folders
	_cached_markers = all_markers

	# Очищаем кэш миниатюр для удалённых файлов
	var valid_set := {}
	for m in all_markers:
		valid_set[m] = true
	for k in _marker_thumb_cache.keys():
		if not valid_set.has(k):
			_marker_thumb_cache.erase(k)

	var prev_folder_key = "__ALL__"
	if marker_folder_option.selected >= 0 and marker_folder_option.selected < marker_folder_option.item_count:
		prev_folder_key = str(marker_folder_option.get_item_metadata(marker_folder_option.selected))

	marker_folder_option.clear()
	marker_folder_option.add_item("🌐 Все папки")
	marker_folder_option.set_item_metadata(0, "__ALL__")
	marker_folder_option.add_item("📁 Корень (Markers)")
	marker_folder_option.set_item_metadata(1, "__ROOT__")

	var idx = 2
	for f in folders:
		marker_folder_option.add_item("📁 " + f)
		marker_folder_option.set_item_metadata(idx, f)
		idx += 1

	var target_idx = 0
	for i in range(marker_folder_option.item_count):
		if str(marker_folder_option.get_item_metadata(i)) == prev_folder_key:
			target_idx = i
			break
	marker_folder_option.selected = target_idx
	_rebuild_marker_item_list()
	return true


func _rebuild_marker_item_list() -> void:
	if not marker_item_list or not marker_folder_option:
		return
	var folder_key = "__ALL__"
	if marker_folder_option.selected >= 0 and marker_folder_option.selected < marker_folder_option.item_count:
		folder_key = str(marker_folder_option.get_item_metadata(marker_folder_option.selected))

	marker_item_list.clear()
	var selected_item_idx = -1

	for rel in _cached_markers:
		var slash_idx = rel.rfind("/")
		var dir_part = "" if slash_idx == -1 else rel.substr(0, slash_idx)
		var include = false
		if folder_key == "__ALL__":
			include = true
		elif folder_key == "__ROOT__":
			include = (dir_part == "")
		else:
			include = (dir_part == folder_key)

		if not include:
			continue

		var display_name = rel.get_file().get_basename()
		var thumb = _get_marker_thumbnail(rel)
		var item_idx = marker_item_list.add_item(display_name, thumb)
		marker_item_list.set_item_metadata(item_idx, rel)
		marker_item_list.set_item_tooltip(item_idx, rel)
		if rel == current_marker_rel:
			selected_item_idx = item_idx

	if selected_item_idx != -1:
		marker_item_list.select(selected_item_idx)


func _on_marker_folder_selected(_index: int) -> void:
	_rebuild_marker_item_list()


func _on_marker_item_selected(index: int) -> void:
	var rel = str(marker_item_list.get_item_metadata(index))
	_apply_selected_marker(rel)


func _apply_selected_marker(rel_path: String, save_cfg: bool = true) -> void:
	current_marker_rel = rel_path
	if rel_path == "":
		if marker_preview_rect: marker_preview_rect.texture = null
		if marker_selected_label: marker_selected_label.text = "Выбрано: Без значка"
		if marker_item_list: marker_item_list.deselect_all()
		Events.marker_texture_changed.emit("")
	else:
		if marker_preview_rect: marker_preview_rect.texture = _get_marker_thumbnail(rel_path)
		if marker_selected_label: marker_selected_label.text = rel_path
		Events.marker_texture_changed.emit(markers_dir + "/" + rel_path)
		if marker_item_list:
			for i in range(marker_item_list.item_count):
				if str(marker_item_list.get_item_metadata(i)) == rel_path:
					marker_item_list.select(i)
					break
	if save_cfg:
		save_map_settings()


# ==========================================
# --- АВТООБНОВЛЕНИЕ ПАПОК И СОХРАНЕНИЯ КАРТ ---
# ==========================================
func refresh_folders() -> void:
	var old_maps = _cached_maps
	var old_portraits = _cached_portraits

	_cached_maps = _sync_dropdown(map_list_option, maps_dir, "--- Выберите Карту ---", _cached_maps)
	var markers_changed = _sync_marker_browser()
	_cached_portraits = _sync_dropdown(combat_panel.portrait_option, portraits_dir, "--- Портрет ---", _cached_portraits)

	if _cached_maps != old_maps or markers_changed or _cached_portraits != old_portraits:
		ai_workshop.refresh_ref_list()


func scan_image_files(path: String) -> PackedStringArray:
	var files := PackedStringArray()
	if not DirAccess.dir_exists_absolute(path):
		DirAccess.make_dir_absolute(path)
		return files
	var dir = DirAccess.open(path)
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir():
				var ext = file_name.get_extension().to_lower()
				if ext in ["png", "jpg", "jpeg", "webp"] and not file_name.ends_with(".import"):
					files.append(file_name)
			file_name = dir.get_next()
	files.sort()
	return files


func _sync_dropdown(dropdown: OptionButton, path: String, default_text: String, prev_files: PackedStringArray) -> PackedStringArray:
	if not dropdown:
		return prev_files
	if dropdown.is_inside_tree() and dropdown.get_popup().visible:
		return prev_files

	var files = scan_image_files(path)
	if files == prev_files and dropdown.item_count == files.size() + 1:
		return prev_files

	var selected_name = ""
	if dropdown.selected > 0 and dropdown.selected < dropdown.item_count:
		selected_name = dropdown.get_item_text(dropdown.selected)

	dropdown.clear()
	dropdown.add_item(default_text)
	for f in files:
		dropdown.add_item(f)

	if selected_name != "":
		for i in range(1, dropdown.item_count):
			if dropdown.get_item_text(i) == selected_name:
				dropdown.selected = i
				break

	return files


func select_map_by_name(file_name: String) -> void:
	if not map_list_option:
		return
	for i in range(1, map_list_option.item_count):
		if map_list_option.get_item_text(i) == file_name:
			map_list_option.selected = i
			_on_map_selected(i)
			break


func select_marker_by_name(file_name: String) -> void:
	if file_name == "":
		_apply_selected_marker("")
		return
	for rel in _cached_markers:
		if rel == file_name or rel.get_file() == file_name:
			_apply_selected_marker(rel)
			return


func _on_map_selected(index: int) -> void:
	if index == 0:
		return
	is_loading_map = true
	current_map_name = map_list_option.get_item_text(index)
	current_map_path = maps_dir + "/" + current_map_name
	Events.map_loaded.emit(current_map_path)
	if map_check:
		map_check.button_pressed = true
	_load_map_settings()
	is_loading_map = false
	if ai_workshop.active_category == "maps":
		ai_workshop.refresh_ref_list()


func _on_map_setting_changed(_val) -> void:
	if is_loading_map:
		return
	Events.grid_size_changed.emit(grid_size_box.value)
	Events.grid_offset_changed.emit(grid_offset_x_box.value, grid_offset_y_box.value)
	save_map_settings()


func _on_map_toggled(toggled_on: bool) -> void:
	Events.map_toggled.emit(toggled_on)


func _on_markers_state_saved(data: Array) -> void:
	var sec = _get_map_section()
	if sec == "" or is_loading_map:
		return
	config.load(config_path)
	config.set_value(sec, "markers", data)
	config.save(config_path)


func _on_zones_state_saved(data) -> void:
	var sec = _get_map_section()
	if sec == "" or is_loading_map:
		return
	config.load(config_path)
	config.set_value(sec, "zones", data)
	config.save(config_path)


func _on_fow_state_saved(data: String) -> void:
	var sec = _get_map_section()
	if sec == "" or is_loading_map:
		return
	config.load(config_path)
	config.set_value(sec, "fow_mask", data)
	config.save(config_path)


func save_map_settings() -> void:
	var section = _get_map_section()
	if section == "" or is_loading_map:
		return
	config.load(config_path)

	config.set_value(section, "grid_size", grid_size_box.value)
	config.set_value(section, "offset_x", grid_offset_x_box.value)
	config.set_value(section, "offset_y", grid_offset_y_box.value)

	config.set_value(section, "map_color", map_color_picker.color)
	config.set_value(section, "grid_color", grid_color_picker.color)
	config.set_value(section, "grid_thick", grid_thickness_box.value)

	weather_panel.save_to_config(config, section)

	config.set_value(section, "fow_on", fow_check.button_pressed)
	config.set_value(section, "fow_speed", fow_speed_slider.value)

	config.set_value(section, "marker_size_idx", marker_size_option.selected)
	config.set_value(section, "marker_tex_rel", current_marker_rel)

	combat_panel.save_to_config(config, section)

	config.save(config_path)


func _load_map_settings() -> void:
	if current_map_name == "":
		return
	config.load(config_path)
	var section = _find_existing_map_section(config)

	if section == "":
		grid_color_picker.color = DEFAULT_GRID_COLOR
		map_color_picker.color = DEFAULT_MAP_COLOR
		fow_check.set_pressed_no_signal(true)

		weather_panel.reset_for_new_map()
		combat_panel.reset_for_new_map()

		Events.grid_size_changed.emit(grid_size_box.value)
		Events.grid_offset_changed.emit(grid_offset_x_box.value, grid_offset_y_box.value)
		Events.grid_thickness_changed.emit(grid_thickness_box.value)
		Events.grid_color_changed.emit(grid_color_picker.color)
		Events.map_color_changed.emit(map_color_picker.color)

		Events.fow_toggled.emit(true)
		Events.fow_speed_changed.emit(fow_speed_slider.value)

		Events.markers_loaded.emit([])
		Events.zones_loaded.emit([])
		Events.fow_loaded.emit("")
		return

	grid_size_box.set_value_no_signal(config.get_value(section, "grid_size", grid_size_box.value))
	grid_offset_x_box.set_value_no_signal(config.get_value(section, "offset_x", grid_offset_x_box.value))
	grid_offset_y_box.set_value_no_signal(config.get_value(section, "offset_y", grid_offset_y_box.value))

	map_color_picker.color = config.get_value(section, "map_color", DEFAULT_MAP_COLOR)
	grid_color_picker.color = config.get_value(section, "grid_color", DEFAULT_GRID_COLOR)
	grid_thickness_box.set_value_no_signal(config.get_value(section, "grid_thick", grid_thickness_box.value))

	fow_check.set_pressed_no_signal(config.get_value(section, "fow_on", true))
	fow_speed_slider.set_value_no_signal(config.get_value(section, "fow_speed", fow_speed_slider.value))

	var m_size_idx = config.get_value(section, "marker_size_idx", 1)
	marker_size_option.selected = clamp(m_size_idx, 0, marker_size_option.item_count - 1)

	var saved_marker_rel = str(config.get_value(section, "marker_tex_rel", ""))
	if saved_marker_rel != "" and not FileAccess.file_exists(markers_dir + "/" + saved_marker_rel):
		saved_marker_rel = ""

	combat_panel.load_from_config(config, section)

	Events.grid_size_changed.emit(grid_size_box.value)
	Events.grid_offset_changed.emit(grid_offset_x_box.value, grid_offset_y_box.value)
	Events.map_color_changed.emit(map_color_picker.color)
	Events.grid_color_changed.emit(grid_color_picker.color)
	Events.grid_thickness_changed.emit(grid_thickness_box.value)

	weather_panel.load_from_config(config, section)

	Events.fow_toggled.emit(fow_check.button_pressed)
	Events.fow_speed_changed.emit(fow_speed_slider.value)

	Events.marker_size_changed.emit(MARKER_SIZES[marker_size_option.selected])
	_apply_selected_marker(saved_marker_rel, false)

	Events.markers_loaded.emit(config.get_value(section, "markers", []))
	Events.zones_loaded.emit(config.get_value(section, "zones", []))
	Events.fow_loaded.emit(config.get_value(section, "fow_mask", ""))


func _on_roll_button_pressed() -> void:
	var formula = formula_input.text.replace(" ", "")
	if formula != "":
		Events.dice_roll_requested.emit(formula, advantage_check.button_pressed)


func _on_save_preset_pressed() -> void:
	var p_name = preset_name_input.text.strip_edges()
	var formula = formula_input.text.strip_edges()
	if p_name != "" and formula != "":
		config.load(config_path)
		config.set_value("presets", p_name, formula)
		config.save(config_path)
		preset_name_input.text = ""
		_load_global_settings()


func _load_global_settings() -> void:
	preset_list_option.clear()
	combat_panel.load_enemy_presets()
	if config.load(config_path) == OK:
		if config.has_section("presets"):
			for key in config.get_section_keys("presets"):
				preset_list_option.add_item(key)

		dice_color_picker.color = config.get_value("global", "dice_col", Color.WHITE)
		label_color_picker.color = config.get_value("global", "label_col", Color.BLACK)
		dice_metallic_slider.set_value_no_signal(config.get_value("global", "dice_metallic", 0.0))
		dice_roughness_slider.set_value_no_signal(config.get_value("global", "dice_roughness", 0.45))
		fow_color_picker.color = config.get_value("global", "fow_col", Color(0.85, 0.85, 0.9, 1.0))
		measure_line_color_picker.color = config.get_value("global", "measure_line_col", Color(0.2, 0.9, 1.0, 0.95))

		ping_ring_picker.color = config.get_value("global", "ping_ring_col", Color(1.0, 0.95, 0.8, 1.0))
		ping_trail_picker.color = config.get_value("global", "ping_trail_col", Color(1.0, 0.45, 0.1, 1.0))
		ping_intensity_slider.set_value_no_signal(config.get_value("global", "ping_intensity", 3.0))
		ping_size_box.set_value_no_signal(config.get_value("global", "ping_size", 4.5))

	Events.dice_color_changed.emit(dice_color_picker.color)
	Events.label_color_changed.emit(label_color_picker.color)
	Events.dice_material_changed.emit(dice_metallic_slider.value, dice_roughness_slider.value)
	Events.fow_color_changed.emit(fow_color_picker.color)
	Events.measure_line_color_changed.emit(measure_line_color_picker.color)
	Events.ping_settings_changed.emit(
		ping_ring_picker.color,
		ping_trail_picker.color,
		ping_intensity_slider.value,
		ping_size_box.value
	)


func _on_preset_selected(index: int) -> void:
	var p_name = preset_list_option.get_item_text(index)
	config.load(config_path)
	if config.has_section_key("presets", p_name):
		formula_input.text = config.get_value("presets", p_name)
