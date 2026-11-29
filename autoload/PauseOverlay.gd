extends CanvasLayer

## Menu Pause + Options graphiques/audio en direct (style terminal minimaliste, user://settings.cfg).
## Accessible en jeu via Échap et depuis le menu principal via PauseOverlay.open_options_standalone().

const PAUSE_ACTIONS: Array[String] = ["REPRENDRE", "OPTIONS", "MENU PRINCIPAL", "QUITTER"]

const DENSITY_VALUES: Array[String] = ["fine", "standard", "retro"]
const DENSITY_LABELS: Array[String] = ["Fin", "Standard (180x54)", "Rétro"]
const BG_VALUES: Array[String] = ["polar", "amoled"]
const BG_LABELS: Array[String] = ["Nuit Polaire (#050916)", "AMOLED Noir Pur (#000000)"]
const GLOW_VALUES: Array[String] = ["off", "subtle", "intense"]
const GLOW_LABELS: Array[String] = ["Désactivé", "Subtil", "Intense"]
const WEATHER_VALUES: Array[String] = ["low", "normal", "dense"]
const WEATHER_LABELS: Array[String] = ["Faible", "Normale", "Dense"]
const MINIMAP_VALUES: Array[String] = ["off", "subtle"]
const MINIMAP_LABELS: Array[String] = ["Désactivée", "Discrète"]

var _is_open: bool = false
var _mode: String = "pause" # "pause" | "options"
var _standalone_options: bool = false
var _selected_index: int = 0
var _on_standalone_closed: Callable = Callable()

var _root: Control = null
var _title_label: Label = null
var _status_label: Label = null
var _pause_box: VBoxContainer = null
var _options_box: VBoxContainer = null
var _hint_label: Label = null
var _pause_buttons: Array[Button] = []
var _option_buttons: Array[Button] = []


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_hint_text()


func is_open() -> bool:
	return _is_open


func open_options_standalone(on_closed: Callable = Callable()) -> void:
	_standalone_options = true
	_on_standalone_closed = on_closed
	_is_open = true
	_mode = "options"
	_selected_index = 0
	_sync_mode_visibility()
	_refresh_options_ui()
	_root.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if SceneManager.is_transitioning:
		return

	if not _is_open:
		if GameState.current_zone == "menu":
			return
		if GameState.is_dialogue_open or GameState.is_cinematic_active or GameState.is_overlay_open:
			return
		if event.is_action_pressed("pause"):
			open_pause()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("pause"):
		if _mode == "options" and not _standalone_options:
			if InputHelper.is_using_gamepad:
				close_pause()
			else:
				_mode = "pause"
				_selected_index = 1
				_sync_mode_visibility()
				_refresh_pause_ui()
		else:
			close_pause()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		if _mode == "options" and not _standalone_options:
			_mode = "pause"
			_selected_index = 1
			_sync_mode_visibility()
			_refresh_pause_ui()
		else:
			close_pause()
		get_viewport().set_input_as_handled()
		return

	if _mode == "pause":
		if InputHelper.is_menu_nav_pressed(event, "move_up", "ui_up"):
			_selected_index = posmod(_selected_index - 1, PAUSE_ACTIONS.size())
			_refresh_pause_ui()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_down", "ui_down"):
			_selected_index = posmod(_selected_index + 1, PAUSE_ACTIONS.size())
			_refresh_pause_ui()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.5)
			_activate_pause_action(_selected_index)
			get_viewport().set_input_as_handled()
	else:
		var opt_count: int = _option_buttons.size()
		if InputHelper.is_menu_nav_pressed(event, "move_up", "ui_up"):
			_selected_index = posmod(_selected_index - 1, opt_count)
			_refresh_options_ui()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_down", "ui_down"):
			_selected_index = posmod(_selected_index + 1, opt_count)
			_refresh_options_ui()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_left", "ui_left"):
			_step_option(_selected_index, -1)
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_right", "ui_right"):
			_step_option(_selected_index, 1)
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			if _selected_index == opt_count - 1:
				AudioManager.play_sfx("sfx_ui_cancel", 0.02, -5.0)
				_exit_options()
			else:
				_step_option(_selected_index, 1)
				AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()


func open_pause() -> void:
	_standalone_options = false
	_is_open = true
	_mode = "pause"
	_selected_index = 0
	get_tree().paused = true
	_update_status_text()
	_sync_mode_visibility()
	_refresh_pause_ui()
	_root.visible = true


func close_pause() -> void:
	_is_open = false
	_root.visible = false
	if not _standalone_options:
		get_tree().paused = false
	else:
		_standalone_options = false
		if _on_standalone_closed.is_valid():
			_on_standalone_closed.call()


func _exit_options() -> void:
	if _standalone_options:
		close_pause()
	else:
		_mode = "pause"
		_selected_index = 1
		_sync_mode_visibility()
		_refresh_pause_ui()


func _sync_mode_visibility() -> void:
	var is_opt: bool = _mode == "options"
	_title_label.text = "──  O P T I O N S  ──" if is_opt else "──  P A U S E  ──"
	_status_label.visible = not is_opt
	_pause_box.visible = not is_opt
	_options_box.visible = is_opt
	_refresh_hint_text()


func _refresh_hint_text() -> void:
	if _hint_label == null:
		return
	var is_opt: bool = _mode == "options"
	if InputHelper.is_using_gamepad:
		_hint_label.text = "Stick / D-Pad ←→ : modifier   ·   [A] : basculer   ·   [B] : retour" if is_opt else "[A] : choisir   ·   [Y / View] : carte   ·   [X] : carnet   ·   [B / Start] : reprendre"
	else:
		_hint_label.text = "← / → ou clic : modifier en direct   ·   Échap : retour" if is_opt else "M : carte   ·   Tab : carnet   ·   Échap : reprendre"


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "PauseRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.color = Color(0.015, 0.022, 0.045, 0.78)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.032, 0.048, 0.088, 0.96)
	style.border_color = Color(0.45, 0.58, 0.74, 0.65)
	style.set_border_width_all(1)
	style.content_margin_left = 34
	style.content_margin_right = 34
	style.content_margin_top = 24
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_title_label, AsciiPalette.LARGE_FONT_SIZE, AsciiPalette.COLD_TEXT)
	vbox.add_child(_title_label)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_status_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)
	vbox.add_child(_status_label)

	var sp1: Control = Control.new()
	sp1.custom_minimum_size = Vector2(0, 6)
	vbox.add_child(sp1)

	# --- Sous-menu Pause ---
	_pause_box = VBoxContainer.new()
	_pause_box.add_theme_constant_override("separation", 10)
	vbox.add_child(_pause_box)

	for i: int in range(PAUSE_ACTIONS.size()):
		var btn: Button = _make_terminal_button(AsciiPalette.DEFAULT_FONT_SIZE, HORIZONTAL_ALIGNMENT_CENTER)
		btn.mouse_entered.connect(_on_pause_hovered.bind(i))
		btn.pressed.connect(_activate_pause_action.bind(i))
		_pause_box.add_child(btn)
		_pause_buttons.append(btn)

	# --- Sous-menu Options (8 paramètres + Retour) ---
	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_options_box)

	for i: int in range(9):
		var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER if i == 8 else HORIZONTAL_ALIGNMENT_LEFT
		var btn: Button = _make_terminal_button(AsciiPalette.SMALL_FONT_SIZE + 1, align)
		btn.mouse_entered.connect(_on_option_hovered.bind(i))
		btn.pressed.connect(_on_option_clicked.bind(i))
		_options_box.add_child(btn)
		_option_buttons.append(btn)

	var sp2: Control = Control.new()
	sp2.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(sp2)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_hint_label, AsciiPalette.SMALL_FONT_SIZE - 1, AsciiPalette.COLD_MUTED)
	vbox.add_child(_hint_label)


func _make_terminal_button(fsize: int, align: HorizontalAlignment) -> Button:
	var btn: Button = Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = align
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", AsciiPalette.get_font())
	btn.add_theme_font_size_override("font_size", fsize)
	return btn


func _update_status_text() -> void:
	var zone_label: String = BiomeProfiles.get_biome_display_name(GameState.current_zone)
	var clues_count: int = GameState.clues_found.size()
	var clue_word: String = "indice" if clues_count <= 1 else "indices"
	_status_label.text = "%s  ·  %d %s  ·  Sauvegarde auto active" % [zone_label, clues_count, clue_word]


func _refresh_pause_ui() -> void:
	for i: int in range(_pause_buttons.size()):
		var btn: Button = _pause_buttons[i]
		var active: bool = i == _selected_index
		btn.text = ("▸ [ %s ] ◂" if active else "  [ %s ]  ") % PAUSE_ACTIONS[i]
		var col: Color = AsciiPalette.COLD_TEXT if active else AsciiPalette.COLD_MUTED
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_TEXT)


func _refresh_options_ui() -> void:
	var vib_label: String = "Activées" if GameState.gamepad_vibration else "Désactivées"
	var rows: Array[String] = [
		"Densité ASCII       : < %s >" % _label_for(DENSITY_VALUES, DENSITY_LABELS, GameState.ascii_density),
		"Fond d'écran        : < %s >" % _label_for(BG_VALUES, BG_LABELS, GameState.bg_mode),
		"Effet Glow / Lueur  : < %s >" % _label_for(GLOW_VALUES, GLOW_LABELS, GameState.glow_mode),
		"Densité météo       : < %s >" % _label_for(WEATHER_VALUES, WEATHER_LABELS, GameState.weather_density),
		"Mini-carte en coin  : < %s >" % _label_for(MINIMAP_VALUES, MINIMAP_LABELS, GameState.minimap_mode),
		"Vibrations manette  : < %s >" % vib_label,
		"Volume Musique      : %s %3d%%" % [_vol_bar(GameState.music_volume), int(round(GameState.music_volume * 100.0))],
		"Volume Effets / SFX : %s %3d%%" % [_vol_bar(GameState.sfx_volume), int(round(GameState.sfx_volume * 100.0))],
		"[ RETOUR ]"
	]
	var last_idx: int = _option_buttons.size() - 1
	for i: int in range(_option_buttons.size()):
		var btn: Button = _option_buttons[i]
		var active: bool = i == _selected_index
		if i == last_idx:
			btn.text = "▸ [ RETOUR ] ◂" if active else "  [ RETOUR ]  "
		else:
			btn.text = ("▸ " if active else "  ") + rows[i]
		var col: Color = AsciiPalette.COLD_TEXT if active else AsciiPalette.COLD_MUTED
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_TEXT)


func _label_for(values: Array[String], labels: Array[String], current: String) -> String:
	var idx: int = values.find(current)
	if idx < 0:
		idx = 0
	return labels[idx]


func _vol_bar(v: float) -> String:
	var filled: int = clampi(int(round(v * 10.0)), 0, 10)
	return "[" + "#".repeat(filled) + "-".repeat(10 - filled) + "]"


func _step_option(index: int, dir: int) -> void:
	match index:
		0:
			var next_i: int = posmod(DENSITY_VALUES.find(GameState.ascii_density) + dir, DENSITY_VALUES.size())
			GameState.apply_setting("ascii_density", DENSITY_VALUES[next_i])
		1:
			var next_i: int = posmod(BG_VALUES.find(GameState.bg_mode) + dir, BG_VALUES.size())
			GameState.apply_setting("bg_mode", BG_VALUES[next_i])
		2:
			var next_i: int = posmod(GLOW_VALUES.find(GameState.glow_mode) + dir, GLOW_VALUES.size())
			GameState.apply_setting("glow_mode", GLOW_VALUES[next_i])
		3:
			var next_i: int = posmod(WEATHER_VALUES.find(GameState.weather_density) + dir, WEATHER_VALUES.size())
			GameState.apply_setting("weather_density", WEATHER_VALUES[next_i])
		4:
			var next_i: int = posmod(MINIMAP_VALUES.find(GameState.minimap_mode) + dir, MINIMAP_VALUES.size())
			GameState.apply_setting("minimap_mode", MINIMAP_VALUES[next_i])
		5:
			var next_vib: bool = not GameState.gamepad_vibration
			GameState.apply_setting("gamepad_vibration", next_vib)
			if next_vib:
				InputHelper.rumble_pulse()
		6:
			var nv: float = clampf(snappedf(GameState.music_volume + float(dir) * 0.1, 0.05), 0.0, 1.0)
			GameState.apply_setting("music_volume", nv)
		7:
			var nv: float = clampf(snappedf(GameState.sfx_volume + float(dir) * 0.1, 0.05), 0.0, 1.0)
			GameState.apply_setting("sfx_volume", nv)
			AudioManager.play_sfx("sfx_ui_move", 0.03, -4.0)
	_refresh_options_ui()


func _on_pause_hovered(index: int) -> void:
	if _mode == "pause":
		_selected_index = index
		_refresh_pause_ui()


func _on_option_hovered(index: int) -> void:
	if _mode == "options":
		_selected_index = index
		_refresh_options_ui()


func _on_option_clicked(index: int) -> void:
	_selected_index = index
	if index == _option_buttons.size() - 1:
		_exit_options()
	else:
		_step_option(index, 1)


func _activate_pause_action(index: int) -> void:
	match index:
		0:
			close_pause()
		1:
			_mode = "options"
			_selected_index = 0
			_sync_mode_visibility()
			_refresh_options_ui()
		2:
			GameState.save_game()
			close_pause()
			SceneManager.transition_to("res://scenes/MainMenu.tscn", "menu")
		3:
			GameState.save_game()
			get_tree().quit()
