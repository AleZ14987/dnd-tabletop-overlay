extends Node

const ZONE_TARGET_KEYS: Array[String] = ["all", "puddles", "wetness", "ripples", "rain", "snow", "leaves", "fog", "elec", "light"]
const ZONE_TARGET_LABELS: Array[String] = [
	"🌐 Общие (все эффекты)",
	"💧 Только Лужи",
	"🌑 Только Намокание",
	"⭕ Только Круги на воде",
	"🌧️ Только Дождь",
	"❄️ Только Снегопад",
	"🍂 Только Листопад",
	"🌫️ Только Туман / Дым",
	"⚡ Только Электричество",
	"🌩️ Только Молнии"
]

var cp
var window: Window

var rain_check: CheckBox
var rain_color: ColorPickerButton
var rain_slider: HSlider
var puddles_check: CheckBox
var puddles_color: ColorPickerButton
var puddles_slider: HSlider
var wetness_check: CheckBox
var wetness_color: ColorPickerButton
var wetness_slider: HSlider
var ripples_check: CheckBox
var ripples_color: ColorPickerButton
var ripples_slider: HSlider
var snow_check: CheckBox
var snow_color: ColorPickerButton
var snow_slider: HSlider
var leaves_check: CheckBox
var leaves_color: ColorPickerButton
var leaves_slider: HSlider
var leaves_variant_option: OptionButton
var fog_check: CheckBox
var fog_color: ColorPickerButton
var fog_slider: HSlider
var elec_check: CheckBox
var elec_color: ColorPickerButton
var elec_slider: HSlider
var light_check: CheckBox
var light_color: ColorPickerButton
var light_slider: HSlider
var light_impact_color: ColorPickerButton

var zone_target_option: OptionButton
var edit_zones_check: CheckBox
var weather_tool_option: OptionButton
var weather_brush_box: SpinBox


func setup(panel_ref) -> void:
	cp = panel_ref
	_build_ui()


func _build_ui() -> void:
	var outer_vbox = cp.create_subwindow("⛈️ Погода и Зоны Укрытий", Vector2i(580, 680))
	window = outer_vbox.get_meta("owner_window")

	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(scroll)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	var r = _add_weather_row(vbox, "Дождь", "rain", Color(0.8, 0.9, 1.0, 0.5))
	rain_check = r[0]; rain_color = r[1]; rain_slider = r[2]

	var p = _add_weather_row(vbox, "Лужи", "puddles", Color(0.35, 0.45, 0.6, 1.0))
	puddles_check = p[0]; puddles_color = p[1]; puddles_slider = p[2]

	var w = _add_weather_row(vbox, "Намокание (затемнение)", "wetness", Color(0.04, 0.06, 0.1, 0.65))
	wetness_check = w[0]; wetness_color = w[1]; wetness_slider = w[2]

	var rip = _add_weather_row(vbox, "Круги на воде", "ripples", Color(0.7, 0.85, 1.0, 1.0))
	ripples_check = rip[0]; ripples_color = rip[1]; ripples_slider = rip[2]

	var sn = _add_weather_row(vbox, "Снегопад", "snow", Color(0.95, 0.98, 1.0, 0.9))
	snow_check = sn[0]; snow_color = sn[1]; snow_slider = sn[2]

	var lv = _add_weather_row(vbox, "Листопад", "leaves", Color(1.0, 1.0, 1.0, 1.0))
	leaves_check = lv[0]; leaves_color = lv[1]; leaves_slider = lv[2]

	leaves_variant_option = OptionButton.new()
	leaves_variant_option.add_item("🍃 Лист 1 (leaf_1.png)")
	leaves_variant_option.add_item("🍁 Лист 2 (leaf_2.png)")
	leaves_variant_option.add_item("🍂 Оба варианта")
	leaves_variant_option.item_selected.connect(func(idx):
		Events.weather_variant_changed.emit("leaves", idx)
		cp.save_map_settings()
	)
	cp.make_labeled_row(vbox, "   Вариант листьев:", leaves_variant_option)

	var f = _add_weather_row(vbox, "Туман / Дым", "fog", Color(1.0, 1.0, 1.0, 0.5))
	fog_check = f[0]; fog_color = f[1]; fog_slider = f[2]

	var e = _add_weather_row(vbox, "Электричество", "elec", Color(0.6, 0.9, 1.0, 1.0))
	elec_check = e[0]; elec_color = e[1]; elec_slider = e[2]

	var l = _add_weather_row(vbox, "Молнии", "light", Color(0.8, 0.9, 1.0, 1.0))
	light_check = l[0]; light_color = l[1]; light_slider = l[2]

	light_impact_color = ColorPickerButton.new()
	light_impact_color.color = Color(0.12, 0.12, 0.15, 0.95)
	light_impact_color.color_changed.connect(func(c):
		Events.weather_color_changed.emit("light_impact", c)
		cp.save_map_settings()
	)
	cp.make_labeled_row(vbox, "   Цвет следа молнии:", light_impact_color)

	vbox.add_child(HSeparator.new())

	zone_target_option = OptionButton.new()
	for lbl in ZONE_TARGET_LABELS:
		zone_target_option.add_item(lbl)
	zone_target_option.item_selected.connect(func(idx):
		Events.zone_target_changed.emit(ZONE_TARGET_KEYS[idx])
	)
	cp.make_labeled_row(vbox, "Слой зоны укрытий:", zone_target_option)

	edit_zones_check = CheckBox.new()
	edit_zones_check.text = "Редактор зон укрытий (ЛКМ - рисовать, ПКМ - стереть)"
	edit_zones_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	edit_zones_check.toggled.connect(cp.on_edit_zones_toggled)
	vbox.add_child(edit_zones_check)

	weather_tool_option = OptionButton.new()
	weather_tool_option.add_item("🖌️ Кисть")
	weather_tool_option.add_item("⬜ Прямоугольник")
	weather_tool_option.item_selected.connect(cp.on_tool_mode_selected)
	cp.make_labeled_row(vbox, "Инструмент:", weather_tool_option)

	weather_brush_box = SpinBox.new()
	weather_brush_box.min_value = 1; weather_brush_box.max_value = 20; weather_brush_box.step = 1; weather_brush_box.value = cp.current_brush_size
	weather_brush_box.value_changed.connect(cp.on_brush_size_changed)
	cp.make_labeled_row(vbox, "Размер кисти (клеток):", weather_brush_box)

	var clear_row = HBoxContainer.new()
	clear_row.add_theme_constant_override("separation", 8)

	var clear_cur_btn = Button.new()
	clear_cur_btn.text = "🗑️ Очистить текущий слой"
	clear_cur_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_cur_btn.pressed.connect(func():
		var key = ZONE_TARGET_KEYS[clamp(zone_target_option.selected, 0, ZONE_TARGET_KEYS.size() - 1)]
		Events.zones_clear_requested.emit(key)
	)

	var clear_all_btn = Button.new()
	clear_all_btn.text = "💣 Очистить ВСЕ слои"
	clear_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_all_btn.pressed.connect(func(): Events.zones_clear_requested.emit("all_layers"))

	clear_row.add_child(clear_cur_btn)
	clear_row.add_child(clear_all_btn)
	vbox.add_child(clear_row)


func _add_weather_row(parent: VBoxContainer, label_text: String, effect_key: String, default_col: Color) -> Array:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var chk = CheckBox.new()
	chk.text = label_text
	chk.custom_minimum_size = Vector2(185, 0)
	chk.toggled.connect(func(on): Events.weather_toggled.emit(effect_key, on); cp.save_map_settings())

	var cp_btn = ColorPickerButton.new()
	cp_btn.color = default_col
	cp_btn.custom_minimum_size = Vector2(46, 0)
	cp_btn.color_changed.connect(func(c): Events.weather_color_changed.emit(effect_key, c); cp.save_map_settings())

	var sl = HSlider.new()
	sl.min_value = 0.0; sl.max_value = 1.0; sl.step = 0.01; sl.value = 0.5
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(func(v): Events.weather_intensity_changed.emit(effect_key, v); cp.save_map_settings())

	row.add_child(chk); row.add_child(cp_btn); row.add_child(sl)
	parent.add_child(row)
	return [chk, cp_btn, sl]


func sync_tool_ui(mode_idx: int, brush_val: float) -> void:
	if weather_tool_option:
		weather_tool_option.selected = mode_idx
	if weather_brush_box:
		weather_brush_box.set_value_no_signal(brush_val)


func save_to_config(cfg: ConfigFile, section: String) -> void:
	cfg.set_value(section, "rain_on", rain_check.button_pressed)
	cfg.set_value(section, "rain_col", rain_color.color)
	cfg.set_value(section, "rain_int", rain_slider.value)

	cfg.set_value(section, "puddles_on", puddles_check.button_pressed)
	cfg.set_value(section, "puddles_col", puddles_color.color)
	cfg.set_value(section, "puddles_int", puddles_slider.value)

	cfg.set_value(section, "wetness_on", wetness_check.button_pressed)
	cfg.set_value(section, "wetness_col", wetness_color.color)
	cfg.set_value(section, "wetness_int", wetness_slider.value)

	cfg.set_value(section, "ripples_on", ripples_check.button_pressed)
	cfg.set_value(section, "ripples_col", ripples_color.color)
	cfg.set_value(section, "ripples_int", ripples_slider.value)

	cfg.set_value(section, "snow_on", snow_check.button_pressed)
	cfg.set_value(section, "snow_col", snow_color.color)
	cfg.set_value(section, "snow_int", snow_slider.value)

	cfg.set_value(section, "leaves_on", leaves_check.button_pressed)
	cfg.set_value(section, "leaves_col", leaves_color.color)
	cfg.set_value(section, "leaves_int", leaves_slider.value)
	cfg.set_value(section, "leaves_var", leaves_variant_option.selected)

	cfg.set_value(section, "fog_on", fog_check.button_pressed)
	cfg.set_value(section, "fog_col", fog_color.color)
	cfg.set_value(section, "fog_int", fog_slider.value)

	cfg.set_value(section, "elec_on", elec_check.button_pressed)
	cfg.set_value(section, "elec_col", elec_color.color)
	cfg.set_value(section, "elec_int", elec_slider.value)

	cfg.set_value(section, "light_on", light_check.button_pressed)
	cfg.set_value(section, "light_col", light_color.color)
	cfg.set_value(section, "light_int", light_slider.value)
	cfg.set_value(section, "light_impact_col", light_impact_color.color)


func reset_for_new_map() -> void:
	rain_check.set_pressed_no_signal(false)
	puddles_check.set_pressed_no_signal(false)
	wetness_check.set_pressed_no_signal(false)
	ripples_check.set_pressed_no_signal(false)
	snow_check.set_pressed_no_signal(false)
	leaves_check.set_pressed_no_signal(false)
	fog_check.set_pressed_no_signal(false)
	elec_check.set_pressed_no_signal(false)
	light_check.set_pressed_no_signal(false)

	Events.weather_toggled.emit("rain", false)
	Events.weather_toggled.emit("puddles", false)
	Events.weather_toggled.emit("wetness", false)
	Events.weather_toggled.emit("ripples", false)
	Events.weather_toggled.emit("snow", false)
	Events.weather_toggled.emit("leaves", false)
	Events.weather_toggled.emit("fog", false)
	Events.weather_toggled.emit("elec", false)
	Events.weather_toggled.emit("light", false)


func load_from_config(cfg: ConfigFile, section: String) -> void:
	rain_check.set_pressed_no_signal(cfg.get_value(section, "rain_on", false))
	rain_color.color = cfg.get_value(section, "rain_col", rain_color.color)
	rain_slider.set_value_no_signal(cfg.get_value(section, "rain_int", rain_slider.value))

	puddles_check.set_pressed_no_signal(cfg.get_value(section, "puddles_on", false))
	puddles_color.color = cfg.get_value(section, "puddles_col", puddles_color.color)
	puddles_slider.set_value_no_signal(cfg.get_value(section, "puddles_int", puddles_slider.value))

	wetness_check.set_pressed_no_signal(cfg.get_value(section, "wetness_on", false))
	wetness_color.color = cfg.get_value(section, "wetness_col", wetness_color.color)
	wetness_slider.set_value_no_signal(cfg.get_value(section, "wetness_int", wetness_slider.value))

	ripples_check.set_pressed_no_signal(cfg.get_value(section, "ripples_on", false))
	ripples_color.color = cfg.get_value(section, "ripples_col", ripples_color.color)
	ripples_slider.set_value_no_signal(cfg.get_value(section, "ripples_int", ripples_slider.value))

	snow_check.set_pressed_no_signal(cfg.get_value(section, "snow_on", false))
	snow_color.color = cfg.get_value(section, "snow_col", snow_color.color)
	snow_slider.set_value_no_signal(cfg.get_value(section, "snow_int", snow_slider.value))

	leaves_check.set_pressed_no_signal(cfg.get_value(section, "leaves_on", false))
	leaves_color.color = cfg.get_value(section, "leaves_col", leaves_color.color)
	leaves_slider.set_value_no_signal(cfg.get_value(section, "leaves_int", leaves_slider.value))
	leaves_variant_option.selected = clamp(int(cfg.get_value(section, "leaves_var", 0)), 0, 2)

	fog_check.set_pressed_no_signal(cfg.get_value(section, "fog_on", false))
	fog_color.color = cfg.get_value(section, "fog_col", fog_color.color)
	fog_slider.set_value_no_signal(cfg.get_value(section, "fog_int", fog_slider.value))

	elec_check.set_pressed_no_signal(cfg.get_value(section, "elec_on", false))
	elec_color.color = cfg.get_value(section, "elec_col", elec_color.color)
	elec_slider.set_value_no_signal(cfg.get_value(section, "elec_int", elec_slider.value))

	light_check.set_pressed_no_signal(cfg.get_value(section, "light_on", false))
	light_color.color = cfg.get_value(section, "light_col", light_color.color)
	light_slider.set_value_no_signal(cfg.get_value(section, "light_int", light_slider.value))
	light_impact_color.color = cfg.get_value(section, "light_impact_col", light_impact_color.color)

	Events.weather_toggled.emit("rain", rain_check.button_pressed)
	Events.weather_color_changed.emit("rain", rain_color.color)
	Events.weather_intensity_changed.emit("rain", rain_slider.value)

	Events.weather_toggled.emit("puddles", puddles_check.button_pressed)
	Events.weather_color_changed.emit("puddles", puddles_color.color)
	Events.weather_intensity_changed.emit("puddles", puddles_slider.value)

	Events.weather_toggled.emit("wetness", wetness_check.button_pressed)
	Events.weather_color_changed.emit("wetness", wetness_color.color)
	Events.weather_intensity_changed.emit("wetness", wetness_slider.value)

	Events.weather_toggled.emit("ripples", ripples_check.button_pressed)
	Events.weather_color_changed.emit("ripples", ripples_color.color)
	Events.weather_intensity_changed.emit("ripples", ripples_slider.value)

	Events.weather_toggled.emit("snow", snow_check.button_pressed)
	Events.weather_color_changed.emit("snow", snow_color.color)
	Events.weather_intensity_changed.emit("snow", snow_slider.value)

	Events.weather_toggled.emit("leaves", leaves_check.button_pressed)
	Events.weather_color_changed.emit("leaves", leaves_color.color)
	Events.weather_intensity_changed.emit("leaves", leaves_slider.value)
	Events.weather_variant_changed.emit("leaves", leaves_variant_option.selected)

	Events.weather_toggled.emit("fog", fog_check.button_pressed)
	Events.weather_color_changed.emit("fog", fog_color.color)
	Events.weather_intensity_changed.emit("fog", fog_slider.value)

	Events.weather_toggled.emit("elec", elec_check.button_pressed)
	Events.weather_color_changed.emit("elec", elec_color.color)
	Events.weather_intensity_changed.emit("elec", elec_slider.value)

	Events.weather_toggled.emit("light", light_check.button_pressed)
	Events.weather_color_changed.emit("light", light_color.color)
	Events.weather_intensity_changed.emit("light", light_slider.value)
	Events.weather_color_changed.emit("light_impact", light_impact_color.color)
