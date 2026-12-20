extends Node

var cp
var window: Window

var gen_cat_option: OptionButton
var gen_ref_option: OptionButton
var gen_name_input: LineEdit
var gen_watch_check: CheckBox
var gen_autostop_check: CheckBox
var gen_delete_src_check: CheckBox
var gen_map_autoload_check: CheckBox
var gen_remove_bg_check: CheckBox
var gen_bg_tol_box: SpinBox
var gen_portrait_circle_check: CheckBox
var gen_token_border_picker: ColorPickerButton
var gen_url_maps_input: LineEdit
var gen_url_objects_input: LineEdit
var gen_url_portraits_input: LineEdit
var gen_downloads_input: LineEdit
var gen_browser_input: LineEdit
var gen_status_label: Label
var gen_settings_box: VBoxContainer

var gen_watch_timer: Timer
var active_category: String = "maps" # "maps", "objects", "portraits"
var gen_known_downloads: Dictionary = {}
var gen_pending_sizes: Dictionary = {}
var gen_last_ref_basename: String = ""


func setup(panel_ref) -> void:
	cp = panel_ref
	_build_ui()

	gen_watch_timer = Timer.new()
	gen_watch_timer.wait_time = 1.0
	gen_watch_timer.autostart = true
	gen_watch_timer.timeout.connect(_poll_downloads_folder)
	add_child(gen_watch_timer)


func _build_ui() -> void:
	var outer_vbox = cp.create_subwindow("🎨 ИИ-Мастерская (3 чата)", Vector2i(580, 620))
	window = outer_vbox.get_meta("owner_window")

	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_vbox.add_child(scroll)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	# 1. Выбор категории чата
	gen_cat_option = OptionButton.new()
	gen_cat_option.add_item("🗺️ Карты (→ Maps)")
	gen_cat_option.add_item("📦 Объекты / Метки (→ Markers)")
	gen_cat_option.add_item("👤 Портреты (→ Portraits + кружок в Markers)")
	gen_cat_option.item_selected.connect(_on_gen_category_changed)
	cp.make_labeled_row(vbox, "Чат / Тип:", gen_cat_option)

	# 2. Имя нового файла
	gen_name_input = LineEdit.new()
	gen_name_input.placeholder_text = "Имя нового файла (пусто = авто)"
	cp.make_labeled_row(vbox, "Имя файла:", gen_name_input)

	# 3. Основа для вариации
	var ref_row = HBoxContainer.new()
	ref_row.add_theme_constant_override("separation", 6)
	gen_ref_option = OptionButton.new()
	gen_ref_option.clip_text = true
	gen_ref_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var copy_ref_btn = Button.new()
	copy_ref_btn.text = "📋 В буфер"
	copy_ref_btn.tooltip_text = "Скопировать выбранный файл в буфер обмена"
	copy_ref_btn.pressed.connect(_on_gen_copy_ref_only)
	ref_row.add_child(gen_ref_option)
	ref_row.add_child(copy_ref_btn)
	cp.make_labeled_row(vbox, "Основа вариации:", ref_row)

	# 4. Две главные кнопки запуска
	var launch_row = HBoxContainer.new()
	launch_row.add_theme_constant_override("separation", 8)

	var btn_new = Button.new()
	btn_new.text = "✨ Создать с нуля"
	btn_new.custom_minimum_size = Vector2(0, 38)
	btn_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_new.pressed.connect(func(): _launch_gen_chat(false))

	var btn_var = Button.new()
	btn_var.text = "🔄 Вариация выбранного"
	btn_var.tooltip_text = "Копирует выбранную картинку в буфер и открывает чат — останется нажать Ctrl+V"
	btn_var.custom_minimum_size = Vector2(0, 38)
	btn_var.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_var.pressed.connect(func(): _launch_gen_chat(true))

	launch_row.add_child(btn_new)
	launch_row.add_child(btn_var)
	vbox.add_child(launch_row)

	vbox.add_child(HSeparator.new())

	# 5. Перехват скачиваний и автообработка
	gen_watch_check = CheckBox.new()
	gen_watch_check.text = "📥 Ловить скачивания из Загрузок в активную папку"
	gen_watch_check.toggled.connect(_on_gen_watch_toggled)
	vbox.add_child(gen_watch_check)

	var watch_opts_row = HBoxContainer.new()
	watch_opts_row.add_theme_constant_override("separation", 12)
	gen_autostop_check = CheckBox.new()
	gen_autostop_check.text = "Выкл. после 1 файла"
	gen_autostop_check.button_pressed = false
	gen_autostop_check.toggled.connect(func(_v): save_settings())

	gen_delete_src_check = CheckBox.new()
	gen_delete_src_check.text = "Убирать исходник из Загрузок"
	gen_delete_src_check.button_pressed = true
	gen_delete_src_check.toggled.connect(func(_v): save_settings())

	watch_opts_row.add_child(gen_autostop_check)
	watch_opts_row.add_child(gen_delete_src_check)
	vbox.add_child(watch_opts_row)

	gen_map_autoload_check = CheckBox.new()
	gen_map_autoload_check.text = "🗺️ Карты: сразу открывать новую карту на столе"
	gen_map_autoload_check.button_pressed = true
	gen_map_autoload_check.toggled.connect(func(_v): save_settings())
	vbox.add_child(gen_map_autoload_check)

	var obj_row = HBoxContainer.new()
	obj_row.add_theme_constant_override("separation", 8)
	gen_remove_bg_check = CheckBox.new()
	gen_remove_bg_check.text = "📦 Объекты: убрать однотонный фон"
	gen_remove_bg_check.button_pressed = true
	gen_remove_bg_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_remove_bg_check.toggled.connect(func(_v): save_settings())

	var tol_lbl = Label.new()
	tol_lbl.text = "Порог:"
	gen_bg_tol_box = SpinBox.new()
	gen_bg_tol_box.min_value = 5; gen_bg_tol_box.max_value = 120; gen_bg_tol_box.step = 1; gen_bg_tol_box.value = 32
	gen_bg_tol_box.tooltip_text = "Допуск цвета фона при заливке от краёв (обычно 25–45)"
	gen_bg_tol_box.value_changed.connect(func(_v): save_settings())

	obj_row.add_child(gen_remove_bg_check)
	obj_row.add_child(tol_lbl)
	obj_row.add_child(gen_bg_tol_box)
	vbox.add_child(obj_row)

	var port_row = HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 8)
	gen_portrait_circle_check = CheckBox.new()
	gen_portrait_circle_check.text = "👤 Портреты: вырезать кружок в Markers"
	gen_portrait_circle_check.button_pressed = true
	gen_portrait_circle_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_portrait_circle_check.toggled.connect(func(_v): save_settings())

	var brd_lbl = Label.new()
	brd_lbl.text = "Рамка:"
	gen_token_border_picker = ColorPickerButton.new()
	gen_token_border_picker.color = Color(0.82, 0.68, 0.35, 1.0)
	gen_token_border_picker.custom_minimum_size = Vector2(46, 0)
	gen_token_border_picker.tooltip_text = "Цвет рамки круглой фишки (альфа 0 = без рамки)"
	gen_token_border_picker.color_changed.connect(func(_c): save_settings())

	port_row.add_child(gen_portrait_circle_check)
	port_row.add_child(brd_lbl)
	port_row.add_child(gen_token_border_picker)
	vbox.add_child(port_row)

	vbox.add_child(HSeparator.new())

	# 6. Сворачиваемые настройки ссылок на 3 чата и браузера
	var toggle_cfg_btn = Button.new()
	toggle_cfg_btn.text = "⚙️ Настройки 3 чатов и браузера ▾"
	toggle_cfg_btn.pressed.connect(func():
		gen_settings_box.visible = not gen_settings_box.visible
		toggle_cfg_btn.text = "⚙️ Настройки 3 чатов и браузера ▴" if gen_settings_box.visible else "⚙️ Настройки 3 чатов и браузера ▾"
	)
	vbox.add_child(toggle_cfg_btn)

	gen_settings_box = VBoxContainer.new()
	gen_settings_box.visible = false
	gen_settings_box.add_theme_constant_override("separation", 6)
	vbox.add_child(gen_settings_box)

	gen_url_maps_input = LineEdit.new()
	gen_url_maps_input.placeholder_text = "https://gemini.google.com/app/..."
	gen_url_maps_input.text = "https://gemini.google.com/app"
	gen_url_maps_input.text_changed.connect(func(_t): save_settings())
	cp.make_labeled_row(gen_settings_box, "URL чата Карт:", gen_url_maps_input)

	gen_url_objects_input = LineEdit.new()
	gen_url_objects_input.placeholder_text = "https://gemini.google.com/app/..."
	gen_url_objects_input.text = "https://gemini.google.com/app"
	gen_url_objects_input.text_changed.connect(func(_t): save_settings())
	cp.make_labeled_row(gen_settings_box, "URL чата Объектов:", gen_url_objects_input)

	gen_url_portraits_input = LineEdit.new()
	gen_url_portraits_input.placeholder_text = "https://gemini.google.com/app/..."
	gen_url_portraits_input.text = "https://gemini.google.com/app"
	gen_url_portraits_input.text_changed.connect(func(_t): save_settings())
	cp.make_labeled_row(gen_settings_box, "URL чата Портретов:", gen_url_portraits_input)

	gen_downloads_input = LineEdit.new()
	gen_downloads_input.text = _get_default_downloads_dir()
	gen_downloads_input.text_changed.connect(func(_t): save_settings())
	cp.make_labeled_row(gen_settings_box, "Папка Загрузок:", gen_downloads_input)

	gen_browser_input = LineEdit.new()
	gen_browser_input.placeholder_text = "Автопоиск Chrome / Edge"
	gen_browser_input.text = _detect_chromium_browser()
	gen_browser_input.text_changed.connect(func(_t): save_settings())
	cp.make_labeled_row(gen_settings_box, "Путь к браузеру:", gen_browser_input)

	# 7. Строка статуса внизу окна
	outer_vbox.add_child(HSeparator.new())
	gen_status_label = Label.new()
	gen_status_label.text = "Готово. Выбери чат и нажми «Создать с нуля» или «Вариация»."
	gen_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gen_status_label.modulate = Color(0.8, 0.9, 1.0, 1.0)
	outer_vbox.add_child(gen_status_label)


func _set_gen_status(msg: String, col: Color = Color(0.8, 0.9, 1.0, 1.0)) -> void:
	if gen_status_label:
		gen_status_label.text = msg
		gen_status_label.modulate = col


func _get_default_downloads_dir() -> String:
	var d = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if d != "":
		return d
	return OS.get_environment("USERPROFILE").replace("\\", "/") + "/Downloads"


func _detect_chromium_browser() -> String:
	var local_app = OS.get_environment("LOCALAPPDATA").replace("\\", "/")
	var candidates = [
		"C:/Program Files/Google/Chrome/Application/chrome.exe",
		"C:/Program Files (x86)/Google/Chrome/Application/chrome.exe",
		local_app + "/Google/Chrome/Application/chrome.exe",
		"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Microsoft/Edge/Application/msedge.exe",
		local_app + "/Yandex/YandexBrowser/Application/browser.exe",
		"C:/Program Files/BraveSoftware/Brave-Browser/Application/brave.exe"
	]
	for p in candidates:
		if FileAccess.file_exists(p):
			return p
	return ""


func _get_category_dir(cat: String) -> String:
	match cat:
		"maps": return cp.maps_dir
		"objects": return cp.markers_dir
		"portraits": return cp.portraits_dir
	return cp.maps_dir


func _get_category_url(cat: String) -> String:
	var url = ""
	match cat:
		"maps": url = gen_url_maps_input.text.strip_edges()
		"objects": url = gen_url_objects_input.text.strip_edges()
		"portraits": url = gen_url_portraits_input.text.strip_edges()
	return url if url != "" else "https://gemini.google.com/app"


func _on_gen_category_changed(index: int) -> void:
	var cats = ["maps", "objects", "portraits"]
	active_category = cats[clamp(index, 0, 2)]
	gen_last_ref_basename = ""
	refresh_ref_list()
	if gen_watch_check and gen_watch_check.button_pressed:
		_set_gen_status("🟢 Жду скачивание из Загрузок → " + _get_category_dir(active_category).get_file(), Color(0.5, 1.0, 0.6, 1.0))


func refresh_ref_list() -> void:
	if not gen_ref_option or gen_ref_option.get_popup().visible:
		return
	var folder = _get_category_dir(active_category)
	var files = cp.scan_image_files_recursive(folder) if active_category == "objects" else cp.scan_image_files(folder)

	var prev_sel = ""
	if gen_ref_option.selected > 0 and gen_ref_option.selected < gen_ref_option.item_count:
		prev_sel = gen_ref_option.get_item_text(gen_ref_option.selected)

	gen_ref_option.clear()
	gen_ref_option.add_item("--- Выбери файл для вариации ---")
	for f in files:
		gen_ref_option.add_item(f)

	var target_sel = prev_sel
	if target_sel == "" and active_category == "maps" and cp.current_map_path != "":
		target_sel = cp.current_map_path.get_file()

	if target_sel != "":
		for i in range(1, gen_ref_option.item_count):
			if gen_ref_option.get_item_text(i) == target_sel:
				gen_ref_option.selected = i
				break


func _on_gen_copy_ref_only() -> void:
	if not gen_ref_option or gen_ref_option.selected <= 0:
		_set_gen_status("⚠️ Сначала выбери файл в списке «Основа вариации».", Color(1.0, 0.85, 0.4, 1.0))
		return
	var file_name = gen_ref_option.get_item_text(gen_ref_option.selected)
	var full_path = _get_category_dir(active_category) + "/" + file_name
	_copy_file_to_clipboard(full_path)
	_set_gen_status("📋 Скопировано в буфер: " + file_name + " — нажми Ctrl+V в чате.", Color(0.5, 1.0, 0.85, 1.0))


func _get_gm_screen_index() -> int:
	var ref_win: Window = window if (window and window.visible) else cp
	var center = ref_win.position + ref_win.size / 2
	for i in range(DisplayServer.get_screen_count()):
		var rect = Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i))
		if rect.has_point(center):
			return i
	return DisplayServer.window_get_current_screen(ref_win.get_window_id())


func _launch_gen_chat(is_variation: bool) -> void:
	var ref_msg = ""
	if is_variation:
		if not gen_ref_option or gen_ref_option.selected <= 0:
			_set_gen_status("⚠️ Для вариации сначала выбери исходный файл из списка выше.", Color(1.0, 0.75, 0.3, 1.0))
			return
		var file_name = gen_ref_option.get_item_text(gen_ref_option.selected)
		var full_path = _get_category_dir(active_category) + "/" + file_name
		_copy_file_to_clipboard(full_path)
		gen_last_ref_basename = file_name.get_file().get_basename()
		ref_msg = "📋 «%s» в буфере (жми Ctrl+V в чате) • " % file_name
	else:
		gen_last_ref_basename = ""

	_snapshot_downloads()
	if gen_watch_check and not gen_watch_check.button_pressed:
		gen_watch_check.set_pressed_no_signal(true)

	var url = _get_category_url(active_category)
	var browser = gen_browser_input.text.strip_edges() if gen_browser_input else ""
	if browser == "" or not FileAccess.file_exists(browser):
		browser = _detect_chromium_browser()
		if gen_browser_input and browser != "":
			gen_browser_input.text = browser
			save_settings()

	var gm_scr = _get_gm_screen_index()
	if browser != "" and FileAccess.file_exists(browser):
		_open_mini_browser_on_gm_screen(browser, url, gm_scr)
	else:
		OS.shell_open(url)

	var target_folder_name = _get_category_dir(active_category).get_file()
	_set_gen_status(ref_msg + "🟢 Монитор %d • Жду скачивание → %s/" % [gm_scr + 1, target_folder_name], Color(0.5, 1.0, 0.6, 1.0))


func _open_mini_browser_on_gm_screen(browser: String, url: String, _scr: int) -> void:
	var ps_path = ProjectSettings.globalize_path("user://gm_browser_launch.ps1")
	var log_path = ProjectSettings.globalize_path("user://gm_browser_log.txt")

	var win_browser = browser.replace("/", "\\").replace("'", "''")
	var safe_url = url.replace("'", "''")
	var win_log = log_path.replace("/", "\\").replace("'", "''")
	var godot_pid = OS.get_process_id()

	var ps_script = """$ErrorActionPreference = 'Continue'
$logFile = '%s'
function Write-Log($m) { Add-Content -Path $logFile -Value $m -Encoding UTF8 }
Set-Content -Path $logFile -Value ('Start: ' + (Get-Date -Format 'HH:mm:ss')) -Encoding UTF8

try {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public class GmWinHelper {
	public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
	[StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
	[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
	[StructLayout(LayoutKind.Sequential)] public struct MONITORINFO {
		public int cbSize;
		public RECT rcMonitor;
		public RECT rcWork;
		public uint dwFlags;
	}

	[DllImport("user32.dll")] public static extern IntPtr SetProcessDpiAwarenessContext(IntPtr value);
	[DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT lpPoint);
	[DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT pt, uint dwFlags);
	[DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint dwFlags);
	[DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);
	[DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
	[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
	[DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hWnd);
	[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
	[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hWnd, uint uCmd);
	[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
	[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
	[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int maxCount);
	[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
	[DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int X, int Y, int nWidth, int nHeight, bool bRepaint);
	[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
	[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);

	private static List<long> beforeList = new List<long>();

	public static void InitDpi() {
		try { SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch {}
	}

	public static string GetTitle(IntPtr h) {
		StringBuilder sb = new StringBuilder(256);
		GetWindowText(h, sb, 256);
		return sb.ToString();
	}

	public static RECT GetGmMonitorWorkArea(int godotPid) {
		IntPtr gmWin = IntPtr.Zero;
		string targetWord = new string(new char[] {
			(char)0x041C, (char)0x0430, (char)0x0441, (char)0x0442, (char)0x0435,
			(char)0x0440, (char)0x0441, (char)0x043A, (char)0x0430, (char)0x044F
		});
		EnumWindows(delegate(IntPtr h, IntPtr l) {
			if (!IsWindowVisible(h)) return true;
			uint pid;
			GetWindowThreadProcessId(h, out pid);
			if ((int)pid != godotPid) return true;
			string t = GetTitle(h);
			if (t.Contains(targetWord)) {
				gmWin = h;
				return false;
			}
			return true;
		}, IntPtr.Zero);

		IntPtr mon = IntPtr.Zero;
		if (gmWin != IntPtr.Zero) {
			mon = MonitorFromWindow(gmWin, 2);
		} else {
			POINT pt;
			GetCursorPos(out pt);
			mon = MonitorFromPoint(pt, 2);
		}
		MONITORINFO mi = new MONITORINFO();
		mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
		GetMonitorInfo(mon, ref mi);
		return mi.rcWork;
	}

	private static List<long> CollectVisible(int ignorePid) {
		List<long> list = new List<long>();
		EnumWindows(delegate(IntPtr h, IntPtr l) {
			if (!IsWindowVisible(h)) return true;
			if (GetWindow(h, 4) != IntPtr.Zero) return true;
			if ((GetWindowLong(h, -20) & 0x00000080) != 0) return true;
			RECT r;
			if (!GetWindowRect(h, out r)) return true;
			if ((r.Right - r.Left) < 250 || (r.Bottom - r.Top) < 200) return true;
			uint pid;
			GetWindowThreadProcessId(h, out pid);
			if (ignorePid > 0 && (int)pid == ignorePid) return true;
			list.Add(h.ToInt64());
			return true;
		}, IntPtr.Zero);
		return list;
	}

	public static int TakeSnapshot(int ignorePid) {
		beforeList = CollectVisible(ignorePid);
		return beforeList.Count;
	}

	public static string WaitAndMove(int x, int y, int w, int h, int ignorePid) {
		IntPtr found = IntPtr.Zero;
		string mode = "new";
		for (int i = 0; i < 140; i++) {
			Thread.Sleep(50);
			List<long> now = CollectVisible(ignorePid);
			for (int j = 0; j < now.Count; j++) {
				if (!beforeList.Contains(now[j])) {
					found = new IntPtr(now[j]);
					break;
				}
			}
			if (found != IntPtr.Zero) break;

			if (i == 60) {
				IntPtr fg = GetForegroundWindow();
				if (fg != IntPtr.Zero) {
					uint fpid;
					GetWindowThreadProcessId(fg, out fpid);
					if ((int)fpid != ignorePid) {
						found = fg;
						mode = "foreground";
						break;
					}
				}
			}
		}

		if (found == IntPtr.Zero) {
			return "NOT_FOUND";
		}

		for (int attempt = 0; attempt < 8; attempt++) {
			if (IsZoomed(found) || IsIconic(found)) {
				ShowWindow(found, 9);
			}
			MoveWindow(found, x, y, w, h, true);
			SetWindowPos(found, IntPtr.Zero, x, y, w, h, 0x0044);
			SetForegroundWindow(found);
			Thread.Sleep(250);
		}
		RECT fin;
		GetWindowRect(found, out fin);
		return mode + " | title=" + GetTitle(found) + " | rect=" + fin.Left + "," + fin.Top + " " + (fin.Right - fin.Left) + "x" + (fin.Bottom - fin.Top);
	}
}
"@
} catch {
	Write-Log ('Add-Type error: ' + $_.Exception.Message)
}

[GmWinHelper]::InitDpi()
$work = [GmWinHelper]::GetGmMonitorWorkArea(%d)
$mw = $work.Right - $work.Left
$mh = $work.Bottom - $work.Top
$w = [Math]::Min(940, [Math]::Max(520, $mw - 60))
$h = [Math]::Min(880, [Math]::Max(520, $mh - 60))
$x = $work.Left + [int](($mw - $w) / 2)
$y = $work.Top + [int](($mh - $h) / 2)
Write-Log ("Monitor work=$($work.Left),$($work.Top) ${mw}x${mh} -> target=$x,$y ${w}x${h}")

$cnt = [GmWinHelper]::TakeSnapshot(%d)
$exe = '%s'
$url = '%s'
Write-Log ("Snapshot=$cnt | Exe=$exe")
Start-Process -FilePath $exe -ArgumentList @("--app=$url", '--new-window', "--window-position=$x,$y", "--window-size=$w,$h")
$res = [GmWinHelper]::WaitAndMove($x, $y, $w, $h, %d)
Write-Log ("Result: $res")
""" % [win_log, godot_pid, godot_pid, win_browser, safe_url, godot_pid]

	var fa = FileAccess.open(ps_path, FileAccess.WRITE)
	if fa:
		fa.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))
		fa.store_buffer(ps_script.to_utf8_buffer())
		fa.close()

	OS.create_process("powershell.exe", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", ps_path])
	get_tree().create_timer(4.5).timeout.connect(func(): _print_browser_move_log(log_path))


func _print_browser_move_log(log_path: String) -> void:
	if FileAccess.file_exists(log_path):
		var fa = FileAccess.open(log_path, FileAccess.READ)
		if fa:
			print("[AI Browser]\n" + fa.get_as_text().strip_edges())
			fa.close()


func _copy_file_to_clipboard(file_path: String) -> void:
	if not FileAccess.file_exists(file_path):
		return
	var win_path = file_path.replace("/", "\\").replace("'", "''")
	var ps_script = "Add-Type -AssemblyName System.Windows.Forms; $f = New-Object System.Collections.Specialized.StringCollection; [void]$f.Add('%s'); [System.Windows.Forms.Clipboard]::SetFileDropList($f)" % win_path
	var encoded = Marshalls.raw_to_base64(ps_script.to_utf16_buffer())
	OS.create_process("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-STA", "-EncodedCommand", encoded])


func _on_gen_watch_toggled(is_on: bool) -> void:
	if is_on:
		_snapshot_downloads()
		_set_gen_status("🟢 Жду скачивание из Загрузок → " + _get_category_dir(active_category).get_file() + "/", Color(0.5, 1.0, 0.6, 1.0))
	else:
		gen_pending_sizes.clear()
		_set_gen_status("⏸️ Перехват скачиваний приостановлен.", Color(0.8, 0.8, 0.8, 1.0))


func _snapshot_downloads() -> void:
	gen_known_downloads.clear()
	gen_pending_sizes.clear()
	var dl_dir = gen_downloads_input.text.strip_edges() if gen_downloads_input else _get_default_downloads_dir()
	var dir = DirAccess.open(dl_dir)
	if not dir:
		return
	dir.list_dir_begin()
	var fn = dir.get_next()
	while fn != "":
		if not dir.current_is_dir():
			gen_known_downloads[fn] = true
		fn = dir.get_next()


func _poll_downloads_folder() -> void:
	if not gen_watch_check or not gen_watch_check.button_pressed:
		return
	var dl_dir = gen_downloads_input.text.strip_edges() if gen_downloads_input else _get_default_downloads_dir()
	var dir = DirAccess.open(dl_dir)
	if not dir:
		return

	dir.list_dir_begin()
	var fn = dir.get_next()
	var ready_files: Array[String] = []

	while fn != "":
		if not dir.current_is_dir() and not gen_known_downloads.has(fn):
			var ext = fn.get_extension().to_lower()
			if ext in ["png", "jpg", "jpeg", "webp"]:
				var full_p = dl_dir + "/" + fn
				var fa = FileAccess.open(full_p, FileAccess.READ)
				if fa:
					var sz = fa.get_length()
					fa.close()
					if sz > 0:
						if gen_pending_sizes.has(fn) and gen_pending_sizes[fn] == sz:
							ready_files.append(fn)
						else:
							gen_pending_sizes[fn] = sz
		fn = dir.get_next()

	for f in ready_files:
		gen_known_downloads[f] = true
		gen_pending_sizes.erase(f)
		_process_downloaded_image(dl_dir + "/" + f)


func _sanitize_filename(raw_name: String) -> String:
	var s = raw_name.strip_edges()
	for ch in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|"]:
		s = s.replace(ch, "_")
	return s


func _make_unique_path(folder: String, base_name: String, ext: String) -> String:
	if not DirAccess.dir_exists_absolute(folder):
		DirAccess.make_dir_absolute(folder)
	var candidate = folder + "/" + base_name + "." + ext
	var idx = 2
	while FileAccess.file_exists(candidate):
		candidate = folder + "/" + base_name + "_" + str(idx) + "." + ext
		idx += 1
	return candidate


func _process_downloaded_image(src_path: String) -> void:
	var img = Image.new()
	if img.load(src_path) != OK:
		_set_gen_status("⚠️ Не удалось прочитать скачанный файл: " + src_path.get_file(), Color(1.0, 0.5, 0.4, 1.0))
		return

	var custom_name = _sanitize_filename(gen_name_input.text) if gen_name_input else ""
	var dt = Time.get_datetime_dict_from_system()
	var stamp = "%02d%02d_%02d%02d%02d" % [dt.month, dt.day, dt.hour, dt.minute, dt.second]

	var base_name = custom_name
	if base_name == "":
		if gen_last_ref_basename != "":
			base_name = gen_last_ref_basename + "_var"
		else:
			var pref = "map" if active_category == "maps" else ("obj" if active_category == "objects" else "char")
			base_name = pref + "_" + stamp

	var saved_ok = false
	var status_msg = ""

	if active_category == "maps":
		var out_path = _make_unique_path(cp.maps_dir, base_name, "png")
		if img.save_png(out_path) == OK:
			saved_ok = true
			var out_name = out_path.get_file()
			status_msg = "✅ Карта сохранена: " + out_name
			cp.refresh_folders()
			if gen_map_autoload_check and gen_map_autoload_check.button_pressed:
				cp.select_map_by_name(out_name)

	elif active_category == "objects":
		var out_img = img
		if gen_remove_bg_check and gen_remove_bg_check.button_pressed:
			var tol = int(gen_bg_tol_box.value) if gen_bg_tol_box else 32
			out_img = _remove_background_floodfill(img, tol)
		var out_path = _make_unique_path(cp.markers_dir, base_name, "png")
		if out_img.save_png(out_path) == OK:
			saved_ok = true
			var out_name = out_path.get_file()
			status_msg = "✅ Объект сохранён в Markers: " + out_name
			cp.refresh_folders()
			cp.select_marker_by_name(out_name)

	elif active_category == "portraits":
		var out_portrait = _make_unique_path(cp.portraits_dir, base_name, "png")
		if img.save_png(out_portrait) == OK:
			saved_ok = true
			status_msg = "✅ Портрет: " + out_portrait.get_file()
			if gen_portrait_circle_check and gen_portrait_circle_check.button_pressed:
				var border_col = gen_token_border_picker.color if gen_token_border_picker else Color(0.82, 0.68, 0.35, 1.0)
				var token_img = _make_circular_token(img, border_col)
				var out_token = _make_unique_path(cp.markers_dir, base_name + "_token", "png")
				if token_img.save_png(out_token) == OK:
					status_msg += " + фишка: " + out_token.get_file()
			cp.refresh_folders()

	if saved_ok:
		if gen_name_input: gen_name_input.text = ""
		if gen_delete_src_check and gen_delete_src_check.button_pressed:
			DirAccess.remove_absolute(src_path)
		if gen_autostop_check and gen_autostop_check.button_pressed and gen_watch_check:
			gen_watch_check.set_pressed_no_signal(false)
			status_msg += " (перехват выкл.)"
		refresh_ref_list()
		_set_gen_status(status_msg, Color(0.45, 1.0, 0.55, 1.0))


func _remove_background_floodfill(src: Image, tol: int) -> Image:
	var img = src.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var w = img.get_width()
	var h = img.get_height()
	if max(w, h) > 768:
		var scale_f = 768.0 / float(max(w, h))
		w = max(1, int(round(w * scale_f)))
		h = max(1, int(round(h * scale_f)))
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)

	var data: PackedByteArray = img.get_data()
	var total = w * h

	var corners = [
		0,
		(w - 1) * 4,
		((h - 1) * w) * 4,
		((h - 1) * w + (w - 1)) * 4
	]
	var bg_r = data[0]; var bg_g = data[1]; var bg_b = data[2]
	var best_votes = -1
	for c_off in corners:
		var cr = data[c_off]; var cg = data[c_off + 1]; var cb = data[c_off + 2]
		var votes = 0
		for o_off in corners:
			if abs(cr - data[o_off]) + abs(cg - data[o_off + 1]) + abs(cb - data[o_off + 2]) <= tol * 3:
				votes += 1
		if votes > best_votes:
			best_votes = votes
			bg_r = cr; bg_g = cg; bg_b = cb

	var tol3 = tol * 3
	var visited := PackedByteArray()
	visited.resize(total)

	var queue := PackedInt32Array()
	queue.resize(total)
	var head = 0
	var tail = 0

	for x in range(w):
		for y in [0, h - 1]:
			var idx = y * w + x
			if visited[idx] == 0:
				var off = idx * 4
				if data[off + 3] < 20 or abs(data[off] - bg_r) + abs(data[off + 1] - bg_g) + abs(data[off + 2] - bg_b) <= tol3:
					visited[idx] = 1
					queue[tail] = idx
					tail += 1
	for y in range(1, h - 1):
		for x in [0, w - 1]:
			var idx = y * w + x
			if visited[idx] == 0:
				var off = idx * 4
				if data[off + 3] < 20 or abs(data[off] - bg_r) + abs(data[off + 1] - bg_g) + abs(data[off + 2] - bg_b) <= tol3:
					visited[idx] = 1
					queue[tail] = idx
					tail += 1

	while head < tail:
		var idx = queue[head]
		head += 1
		data[idx * 4 + 3] = 0

		var px = idx % w
		var py = idx / w

		if px > 0:
			var n = idx - 1
			if visited[n] == 0:
				var o = n * 4
				if data[o + 3] < 20 or abs(data[o] - bg_r) + abs(data[o + 1] - bg_g) + abs(data[o + 2] - bg_b) <= tol3:
					visited[n] = 1; queue[tail] = n; tail += 1
		if px < w - 1:
			var n = idx + 1
			if visited[n] == 0:
				var o = n * 4
				if data[o + 3] < 20 or abs(data[o] - bg_r) + abs(data[o + 1] - bg_g) + abs(data[o + 2] - bg_b) <= tol3:
					visited[n] = 1; queue[tail] = n; tail += 1
		if py > 0:
			var n = idx - w
			if visited[n] == 0:
				var o = n * 4
				if data[o + 3] < 20 or abs(data[o] - bg_r) + abs(data[o + 1] - bg_g) + abs(data[o + 2] - bg_b) <= tol3:
					visited[n] = 1; queue[tail] = n; tail += 1
		if py < h - 1:
			var n = idx + w
			if visited[n] == 0:
				var o = n * 4
				if data[o + 3] < 20 or abs(data[o] - bg_r) + abs(data[o + 1] - bg_g) + abs(data[o + 2] - bg_b) <= tol3:
					visited[n] = 1; queue[tail] = n; tail += 1

	var halo_tol = tol3 + 75
	for y in range(1, h - 1):
		var row_off = y * w
		for x in range(1, w - 1):
			var idx = row_off + x
			if visited[idx] == 0:
				if visited[idx - 1] == 1 or visited[idx + 1] == 1 or visited[idx - w] == 1 or visited[idx + w] == 1:
					var o = idx * 4
					var diff = abs(data[o] - bg_r) + abs(data[o + 1] - bg_g) + abs(data[o + 2] - bg_b)
					if diff < halo_tol:
						var factor = clamp(float(diff - tol3) / 75.0, 0.0, 1.0)
						data[o + 3] = int(float(data[o + 3]) * factor)

	var result = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	return _trim_and_pad_square(result)


func _trim_and_pad_square(img: Image) -> Image:
	var w = img.get_width()
	var h = img.get_height()
	var data: PackedByteArray = img.get_data()

	var min_x = w; var max_x = -1
	var min_y = h; var max_y = -1
	for y in range(h):
		var row_off = y * w
		for x in range(w):
			if data[(row_off + x) * 4 + 3] > 18:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y

	if max_x < min_x or max_y < min_y:
		return img

	var cw = max_x - min_x + 1
	var ch = max_y - min_y + 1
	var crop = img.get_region(Rect2i(min_x, min_y, cw, ch))
	var pad = max(4, int(round(max(cw, ch) * 0.04)))
	var side = max(cw, ch) + pad * 2
	var out = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	out.blit_rect(crop, Rect2i(0, 0, cw, ch), Vector2i((side - cw) / 2, (side - ch) / 2))
	return out


func _make_circular_token(src: Image, border_col: Color) -> Image:
	var img = src.duplicate() as Image
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)

	var w = img.get_width()
	var h = img.get_height()
	var side = min(w, h)
	var x0 = int((w - side) * 0.5)
	var y0 = int((h - side) * 0.18)

	var token = img.get_region(Rect2i(x0, y0, side, side))
	token.resize(512, 512, Image.INTERPOLATE_LANCZOS)

	var data: PackedByteArray = token.get_data()
	var cx = 255.5
	var cy = 255.5
	var outer_r = 252.0
	var border_w = 14.0
	var inner_r = outer_r - border_w
	var has_border = border_col.a > 0.05

	var br = int(round(border_col.r * 255.0))
	var bg = int(round(border_col.g * 255.0))
	var bb = int(round(border_col.b * 255.0))

	for y in range(512):
		var dy = float(y) - cy
		var dy2 = dy * dy
		var row_off = y * 512
		for x in range(512):
			var dx = float(x) - cx
			var dist = sqrt(dx * dx + dy2)
			var off = (row_off + x) * 4

			if dist >= outer_r + 1.0:
				data[off + 3] = 0
			elif has_border and dist >= inner_r - 1.0:
				var aa_out = clamp(outer_r + 1.0 - dist, 0.0, 1.0)
				var t_in = clamp(dist - (inner_r - 1.0), 0.0, 1.0)
				var rim_shade = 1.0
				if dist < inner_r + 2.0 or dist > outer_r - 2.5:
					rim_shade = 0.45
				var tr = float(br) * rim_shade
				var tg = float(bg) * rim_shade
				var tb = float(bb) * rim_shade
				var blend = t_in * border_col.a
				data[off] = int(lerp(float(data[off]), tr, blend))
				data[off + 1] = int(lerp(float(data[off + 1]), tg, blend))
				data[off + 2] = int(lerp(float(data[off + 2]), tb, blend))
				data[off + 3] = int(255.0 * aa_out)
			elif dist > outer_r - 1.0:
				var aa = clamp(outer_r + 1.0 - dist, 0.0, 1.0)
				data[off + 3] = int(float(data[off + 3]) * aa)

	return Image.create_from_data(512, 512, false, Image.FORMAT_RGBA8, data)


func save_settings() -> void:
	if not gen_url_maps_input:
		return
	cp.config.load(cp.config_path)
	cp.config.set_value("ai_workshop", "url_maps", gen_url_maps_input.text.strip_edges())
	cp.config.set_value("ai_workshop", "url_objects", gen_url_objects_input.text.strip_edges())
	cp.config.set_value("ai_workshop", "url_portraits", gen_url_portraits_input.text.strip_edges())
	cp.config.set_value("ai_workshop", "downloads_dir", gen_downloads_input.text.strip_edges())
	cp.config.set_value("ai_workshop", "browser_path", gen_browser_input.text.strip_edges())
	cp.config.set_value("ai_workshop", "autostop", gen_autostop_check.button_pressed)
	cp.config.set_value("ai_workshop", "delete_src", gen_delete_src_check.button_pressed)
	cp.config.set_value("ai_workshop", "map_autoload", gen_map_autoload_check.button_pressed)
	cp.config.set_value("ai_workshop", "remove_bg", gen_remove_bg_check.button_pressed)
	cp.config.set_value("ai_workshop", "bg_tol", int(gen_bg_tol_box.value))
	cp.config.set_value("ai_workshop", "portrait_circle", gen_portrait_circle_check.button_pressed)
	cp.config.set_value("ai_workshop", "token_border_col", gen_token_border_picker.color)
	cp.config.save(cp.config_path)


func load_settings() -> void:
	if not gen_url_maps_input:
		return
	if cp.config.load(cp.config_path) != OK or not cp.config.has_section("ai_workshop"):
		return
	gen_url_maps_input.text = cp.config.get_value("ai_workshop", "url_maps", "https://gemini.google.com/app")
	gen_url_objects_input.text = cp.config.get_value("ai_workshop", "url_objects", "https://gemini.google.com/app")
	gen_url_portraits_input.text = cp.config.get_value("ai_workshop", "url_portraits", "https://gemini.google.com/app")

	var saved_dl = cp.config.get_value("ai_workshop", "downloads_dir", "")
	if saved_dl != "" and DirAccess.dir_exists_absolute(saved_dl):
		gen_downloads_input.text = saved_dl
	else:
		gen_downloads_input.text = _get_default_downloads_dir()

	var saved_br = cp.config.get_value("ai_workshop", "browser_path", "")
	if saved_br != "" and FileAccess.file_exists(saved_br):
		gen_browser_input.text = saved_br
	else:
		gen_browser_input.text = _detect_chromium_browser()

	gen_autostop_check.set_pressed_no_signal(cp.config.get_value("ai_workshop", "autostop", false))
	gen_delete_src_check.set_pressed_no_signal(cp.config.get_value("ai_workshop", "delete_src", true))
	gen_map_autoload_check.set_pressed_no_signal(cp.config.get_value("ai_workshop", "map_autoload", true))
	gen_remove_bg_check.set_pressed_no_signal(cp.config.get_value("ai_workshop", "remove_bg", true))
	gen_bg_tol_box.set_value_no_signal(cp.config.get_value("ai_workshop", "bg_tol", 32))
	gen_portrait_circle_check.set_pressed_no_signal(cp.config.get_value("ai_workshop", "portrait_circle", true))
	gen_token_border_picker.color = cp.config.get_value("ai_workshop", "token_border_col", Color(0.82, 0.68, 0.35, 1.0))
