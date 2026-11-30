extends Control

## Menu principal Neo-ASCII : [ CONTINUER ] (si sauvegarde), [ NOUVELLE PARTIE ] (Homme/Femme),
## [ SOUVENIRS ] (dès qu'au moins une fin est débloquée), [ OPTIONS ], [ QUITTER ].

const TITLE_ART: String = """   ██████╗ ██╗     ██████╗ ██╗
  ██╔═══██╗██║     ██╔══██╗██║
  ██║   ██║██║     ██████╔╝██║
  ██║   ██║██║     ██╔══██╗██║
  ╚██████╔╝███████╗██████╔╝██║
   ╚═════╝ ╚══════╝╚═════╝ ╚═╝"""

const GENDERS: Array[String] = ["homme", "femme"]
const GENDER_LABELS: Array[String] = ["HOMME", "FEMME"]

var _mode: String = "main" # "main" | "gender" | "souvenirs"
var _main_actions: Array[Dictionary] = []
var _souvenirs_actions: Array[Dictionary] = []
var _unlocked_endings: Array[String] = []
var _selected_index: int = 0
var _gender_index: int = 0
var _souvenirs_index: int = 0
var _pulse_time: float = 0.0
var _launched: bool = false

var _prompt_label: Label = null
var _hint_label: Label = null
var _main_menu_box: VBoxContainer = null
var _souvenirs_box: VBoxContainer = null
var _choice_row: HBoxContainer = null
var _main_buttons: Array[Button] = []
var _souvenirs_buttons: Array[Button] = []
var _gender_buttons: Array[Button] = []
var _diary_overlay: CompleteDiaryOverlay = null


func _ready() -> void:
	GameState.set_current_zone("menu")
	_gender_index = 0 if GameState.player_gender == "homme" else 1
	_setup_ui()
	_apply_live_settings()
	if not GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.connect(_apply_live_settings)
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)
	_refresh_view()


func _exit_tree() -> void:
	if GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.disconnect(_apply_live_settings)
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_view()


func _apply_live_settings() -> void:
	var bg: ColorRect = $Background
	if bg != null:
		bg.color = GameState.resolve_bg_color(Color(0.024, 0.039, 0.075, 1.0))
	var we: WorldEnvironment = $WorldEnvironment
	if we != null and we.environment != null:
		GameState.apply_glow_to_environment(we.environment)


func _process(delta: float) -> void:
	_pulse_time += delta
	var pulse: float = 1.0 + sin(_pulse_time * 2.8) * 0.07
	if _mode == "main":
		for i: int in range(_main_buttons.size()):
			var b: Button = _main_buttons[i]
			b.modulate = Color(1.16 * pulse, 1.30 * pulse, 1.52 * pulse, 1.0) if i == _selected_index else Color.WHITE
	elif _mode == "souvenirs":
		for i: int in range(_souvenirs_buttons.size()):
			var b: Button = _souvenirs_buttons[i]
			b.modulate = Color(1.18 * pulse, 1.32 * pulse, 1.56 * pulse, 1.0) if i == _souvenirs_index else Color.WHITE
	else:
		for i: int in range(_gender_buttons.size()):
			var b: Button = _gender_buttons[i]
			b.modulate = Color(1.18 * pulse, 1.32 * pulse, 1.56 * pulse, 1.0) if i == _gender_index else Color.WHITE


func _unhandled_input(event: InputEvent) -> void:
	if _launched or SceneManager.is_transitioning or PauseOverlay.is_open():
		return
	if _diary_overlay != null and _diary_overlay.is_open():
		return

	if _mode == "main":
		if InputHelper.is_menu_nav_pressed(event, "move_up", "ui_up"):
			_selected_index = posmod(_selected_index - 1, _main_actions.size())
			_refresh_main_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_down", "ui_down"):
			_selected_index = posmod(_selected_index + 1, _main_actions.size())
			_refresh_main_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.0)
			_activate_main_action(_selected_index)
			get_viewport().set_input_as_handled()
	elif _mode == "souvenirs":
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			_mode = "main"
			_refresh_view()
			AudioManager.play_sfx("sfx_ui_cancel", 0.02, -5.0)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_up", "ui_up"):
			_souvenirs_index = posmod(_souvenirs_index - 1, _souvenirs_actions.size())
			_refresh_souvenirs_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_down", "ui_down"):
			_souvenirs_index = posmod(_souvenirs_index + 1, _souvenirs_actions.size())
			_refresh_souvenirs_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.0)
			_activate_souvenirs_action(_souvenirs_index)
			get_viewport().set_input_as_handled()
	else:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			_mode = "main"
			_refresh_view()
			AudioManager.play_sfx("sfx_ui_cancel", 0.02, -5.0)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_left", "ui_left"):
			_gender_index = 0
			_refresh_gender_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif InputHelper.is_menu_nav_pressed(event, "move_right", "ui_right"):
			_gender_index = 1
			_refresh_gender_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_focus_next"):
			_gender_index = 1 - _gender_index
			_refresh_gender_buttons()
			AudioManager.play_sfx("sfx_ui_move", 0.03, -5.5)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.0)
			_start_new_game(_gender_index)
			get_viewport().set_input_as_handled()


func _setup_ui() -> void:
	var vbox: VBoxContainer = $CenterContainer/VBoxContainer

	var title_label: Label = $CenterContainer/VBoxContainer/TitleLabel
	title_label.text = TITLE_ART
	AsciiPalette.style_label(title_label, AsciiPalette.LARGE_FONT_SIZE, AsciiPalette.COLD_GLOW_ACCENT)

	var subtitle_label: Label = $CenterContainer/VBoxContainer/SubtitleLabel
	subtitle_label.text = "·   l a   n u i t   d e   2 3 h 4 2   ·"
	AsciiPalette.style_label(subtitle_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)

	_prompt_label = $CenterContainer/VBoxContainer/PromptLabel
	AsciiPalette.style_label(_prompt_label, AsciiPalette.DEFAULT_FONT_SIZE, AsciiPalette.COLD_TEXT)

	# Construction de la liste d'actions du menu principal
	_unlocked_endings = GameState.get_saved_unlocked_endings()
	_main_actions.clear()
	if GameState.has_save_file():
		_main_actions.append({"id": "continue", "label": "CONTINUER"})
	_main_actions.append({"id": "new_game", "label": "NOUVELLE PARTIE"})
	if not _unlocked_endings.is_empty():
		_main_actions.append({"id": "souvenirs", "label": "SOUVENIRS"})
	_main_actions.append({"id": "options", "label": "OPTIONS"})
	_main_actions.append({"id": "quit", "label": "QUITTER"})

	_main_menu_box = VBoxContainer.new()
	_main_menu_box.name = "MainActionsBox"
	_main_menu_box.add_theme_constant_override("separation", 12)
	_main_menu_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(_main_menu_box)

	for i: int in range(_main_actions.size()):
		var btn: Button = Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", AsciiPalette.get_font())
		btn.add_theme_font_size_override("font_size", AsciiPalette.DEFAULT_FONT_SIZE + 2)
		btn.mouse_entered.connect(_on_main_hovered.bind(i))
		btn.pressed.connect(_activate_main_action.bind(i))
		_main_menu_box.add_child(btn)
		_main_buttons.append(btn)

	# Sous-menu SOUVENIRS (mini-films débloqués + Journal Intime complet)
	_souvenirs_actions.clear()
	if _unlocked_endings.has("dawn"):
		_souvenirs_actions.append({"id": "film_dawn", "label": "FIN I — L'AUBE DU 24 DÉCEMBRE (Film)"})
	if _unlocked_endings.has("eternal_night"):
		_souvenirs_actions.append({"id": "film_eternal_night", "label": "FIN II — LA NUIT DE 23h42 (Film)"})
	if not _unlocked_endings.is_empty():
		_souvenirs_actions.append({"id": "complete_diary", "label": "LIRE LE JOURNAL INTIME COMPLET (6 pages)"})
		_souvenirs_actions.append({"id": "back", "label": "RETOUR"})

	_souvenirs_box = VBoxContainer.new()
	_souvenirs_box.name = "SouvenirsActionsBox"
	_souvenirs_box.add_theme_constant_override("separation", 12)
	_souvenirs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_souvenirs_box.visible = false
	vbox.add_child(_souvenirs_box)

	for i: int in range(_souvenirs_actions.size()):
		var btn: Button = Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", AsciiPalette.get_font())
		btn.add_theme_font_size_override("font_size", AsciiPalette.DEFAULT_FONT_SIZE + 1)
		btn.mouse_entered.connect(_on_souvenirs_hovered.bind(i))
		btn.pressed.connect(_activate_souvenirs_action.bind(i))
		_souvenirs_box.add_child(btn)
		_souvenirs_buttons.append(btn)

	_diary_overlay = CompleteDiaryOverlay.new()
	_diary_overlay.name = "CompleteDiaryOverlay"
	add_child(_diary_overlay)

	_choice_row = $CenterContainer/VBoxContainer/ChoiceRow
	var btn_homme: Button = $CenterContainer/VBoxContainer/ChoiceRow/HommeButton
	var btn_femme: Button = $CenterContainer/VBoxContainer/ChoiceRow/FemmeButton
	_gender_buttons = [btn_homme, btn_femme]

	for i: int in range(_gender_buttons.size()):
		var btn: Button = _gender_buttons[i]
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_override("font", AsciiPalette.get_font())
		btn.add_theme_font_size_override("font_size", AsciiPalette.LARGE_FONT_SIZE)
		btn.mouse_entered.connect(_on_gender_hovered.bind(i))
		btn.pressed.connect(_start_new_game.bind(i))

	_hint_label = $BottomHint
	AsciiPalette.style_label(_hint_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)
	_refresh_hints()


func _refresh_hints() -> void:
	if _hint_label == null:
		return
	if InputHelper.is_using_gamepad:
		_hint_label.text = "Stick / D-Pad : naviguer   ·   [A] : confirmer   ·   [Y / View] : carte   ·   [X] : carnet   ·   [Start] : options"
	else:
		_hint_label.text = "ZQSD / Flèches : naviguer   ·   E : confirmer   ·   M : carte   ·   Tab : carnet   ·   Échap : options"


func _refresh_view() -> void:
	var is_main: bool = _mode == "main"
	var is_souvenirs: bool = _mode == "souvenirs"
	_main_menu_box.visible = is_main
	_souvenirs_box.visible = is_souvenirs
	_choice_row.visible = _mode == "gender"
	if is_main:
		_prompt_label.text = ""
		_prompt_label.visible = false
		_refresh_main_buttons()
	elif is_souvenirs:
		_prompt_label.text = "Souvenirs de la vallée (%d / 2 fins débloquées)   ·   %s : retour" % [
			_unlocked_endings.size(),
			InputHelper.get_prompt_label("ui_cancel")
		]
		_prompt_label.visible = true
		_refresh_souvenirs_buttons()
	else:
		_prompt_label.text = "Qui s'éveille dans la neige ?   (%s : retour)" % InputHelper.get_prompt_label("ui_cancel")
		_prompt_label.visible = true
		_refresh_gender_buttons()
	_refresh_hints()


func _refresh_main_buttons() -> void:
	for i: int in range(_main_buttons.size()):
		var btn: Button = _main_buttons[i]
		var active: bool = i == _selected_index
		btn.text = ("▸ [  %s  ] ◂" if active else "  [  %s  ]  ") % (_main_actions[i]["label"] as String)
		var col: Color = AsciiPalette.COLD_TEXT if active else AsciiPalette.COLD_MUTED
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_TEXT)


func _refresh_souvenirs_buttons() -> void:
	for i: int in range(_souvenirs_buttons.size()):
		var btn: Button = _souvenirs_buttons[i]
		var active: bool = i == _souvenirs_index
		btn.text = ("▸ [  %s  ] ◂" if active else "  [  %s  ]  ") % (_souvenirs_actions[i]["label"] as String)
		var col: Color = Color(1.0, 0.88, 0.62, 1.0) if active else AsciiPalette.COLD_MUTED
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_TEXT)


func _refresh_gender_buttons() -> void:
	for i: int in range(_gender_buttons.size()):
		var btn: Button = _gender_buttons[i]
		var active: bool = i == _gender_index
		btn.text = ("▸ [  %s  ] ◂" if active else "  [  %s  ]  ") % GENDER_LABELS[i]
		var col: Color = AsciiPalette.COLD_TEXT if active else AsciiPalette.COLD_MUTED
		btn.add_theme_color_override("font_color", col)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_TEXT)


func _on_main_hovered(index: int) -> void:
	if _launched or _mode != "main":
		return
	_selected_index = index
	_refresh_main_buttons()


func _on_souvenirs_hovered(index: int) -> void:
	if _launched or _mode != "souvenirs":
		return
	_souvenirs_index = index
	_refresh_souvenirs_buttons()


func _on_gender_hovered(index: int) -> void:
	if _launched or _mode != "gender":
		return
	_gender_index = index
	_refresh_gender_buttons()


func _activate_main_action(index: int) -> void:
	if _launched or SceneManager.is_transitioning:
		return
	var action_id: String = _main_actions[index]["id"] as String
	match action_id:
		"continue":
			_launched = true
			if not GameState.continue_saved_game():
				_launched = false
		"new_game":
			_mode = "gender"
			_refresh_view()
		"souvenirs":
			_mode = "souvenirs"
			_souvenirs_index = 0
			_refresh_view()
		"options":
			PauseOverlay.open_options_standalone()
		"quit":
			get_tree().quit()


func _activate_souvenirs_action(index: int) -> void:
	if _launched or SceneManager.is_transitioning:
		return
	if index < 0 or index >= _souvenirs_actions.size():
		return
	var action_id: String = _souvenirs_actions[index]["id"] as String
	match action_id:
		"film_dawn":
			_launch_souvenirs_film("dawn")
		"film_eternal_night":
			_launch_souvenirs_film("eternal_night")
		"complete_diary":
			GameState.sync_gender_from_save()
			if _diary_overlay != null:
				_diary_overlay.open_diary(0)
		"back":
			_mode = "main"
			_refresh_view()


func _launch_souvenirs_film(ending_type: String) -> void:
	_launched = true
	GameState.sync_gender_from_save()
	GameState.last_ending_type = ending_type
	GameState.ending_film_return_scene = "res://scenes/MainMenu.tscn"
	SceneManager.transition_to("res://scenes/EndingFilm.tscn", "", null, 0.70)


func _start_new_game(index: int) -> void:
	if _launched or SceneManager.is_transitioning:
		return
	_launched = true
	var preserved_endings: Array[String] = GameState.get_saved_unlocked_endings()
	GameState.reset_run()
	GameState.unlocked_endings = preserved_endings
	GameState.set_player_gender(GENDERS[index])
	SceneManager.transition_to("res://scenes/IntroCutscene.tscn", "menu", null, 0.6)
