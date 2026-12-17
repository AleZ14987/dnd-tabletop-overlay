extends Node

signal dice_roll_requested(formula: String, advantage: bool)
signal die_settled(value: int)
signal overlay_screen_changed(screen_index: int)

signal dice_color_changed(new_color: Color)
signal label_color_changed(new_color: Color)
signal dice_material_changed(metallic: float, roughness: float)
signal map_loaded(file_path: String)

signal map_toggled(is_enabled: bool)

# СИГНАЛЫ ДЛЯ СЕТКИ
signal grid_size_changed(new_size: float)
signal grid_offset_changed(offset_x: float, offset_y: float)

# СИГНАЛЫ ДЛЯ МЕТОК И ТЕКСТА НА КАРТЕ
signal marker_size_changed(size: float)
signal markers_loaded(data: Array)
signal markers_state_saved(data: Array)
signal marker_texture_changed(texture_path: String)
signal text_marker_mode_changed(enabled: bool, text: String, color: Color, font_size: int)

# СИГНАЛЫ ДЛЯ ОФОРМЛЕНИЯ, УКАЗКИ, ЛИНЕЙКИ И ПОГОДЫ
signal grid_color_changed(color: Color)
signal grid_thickness_changed(thickness: float)
signal map_color_changed(color: Color)
signal map_light_changed(color: Color)
signal ping_settings_changed(ring_col: Color, trail_col: Color, intensity: float, size_cells: float)
signal measure_line_color_changed(color: Color)
signal weather_toggled(effect: String, is_on: bool)
signal weather_color_changed(effect: String, color: Color)
signal weather_variant_changed(effect: String, variant: int)

# СИГНАЛЫ ИНТЕНСИВНОСТИ И ЗОН
signal weather_intensity_changed(effect: String, val: float)
signal edit_zones_toggled(is_editing: bool)
signal zone_target_changed(target: String)
signal zones_state_saved(data)
signal zones_loaded(data)

signal combat_mode_toggled(is_active: bool)
signal initiative_updated(combatants: Array, current_turn: int, current_round: int)

# Камера
signal camera_save_requested()
signal camera_saved(cam_data: Dictionary)
signal camera_load_requested(cam_data: Dictionary)

# Инструменты рисования зон (общие для укрытий и тумана войны)
signal zone_tool_changed(tool_mode: String, brush_size: int)
signal zones_clear_requested(target: String)

# Туман войны
signal fow_toggled(is_on: bool)
signal fow_edit_toggled(is_editing: bool)
signal fow_color_changed(color: Color)
signal fow_speed_changed(speed: float)
signal fow_fill_requested(reveal_all: bool)
signal fow_state_saved(data: String)
signal fow_loaded(data: String)

signal gm_map_toggled()
