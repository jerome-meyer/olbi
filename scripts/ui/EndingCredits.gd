extends Control

## Générique de fin Pure-ASCII sur fond nuit polaire et neige lente.
## Affiche la fin atteinte (FIN I — L'AUBE DU 24 DÉCEMBRE ou FIN II — LA NUIT DE 23:42),
## le logo Pure-ASCII OLBI — LA NUIT DE 23:42, un bref récapitulatif discret, et ramène au Menu Principal
## sans jamais écraser la sauvegarde devant le socle.

const PURE_ASCII_LOGO: String = """  .----.  .      .----.  .---.
 /      \\ |      |    |    |
|   ()   ||      |====<    |
 \\      / |      |    |    |
  `----'  `-----'`----'  `---'"""

var _can_return: bool = false
var _returning: bool = false
var _pulse_t: float = 0.0
var _diary_overlay: CompleteDiaryOverlay = null
var _extra_actions_label: Label = null

@onready var _bg: ColorRect = $Background
@onready var _ending_label: Label = $CenterContainer/VBoxContainer/EndingLabel
@onready var _logo_label: Label = $CenterContainer/VBoxContainer/LogoLabel
@onready var _subtitle_label: Label = $CenterContainer/VBoxContainer/SubtitleLabel
@onready var _quote_label: Label = $CenterContainer/VBoxContainer/QuoteLabel
@onready var _stats_label: Label = $CenterContainer/VBoxContainer/StatsLabel
@onready var _credits_label: Label = $CenterContainer/VBoxContainer/CreditsLabel
@onready var _prompt_label: Label = $CenterContainer/VBoxContainer/PromptLabel


func _ready() -> void:
	# Empêche les overlays (M / Tab / Mini-carte) pendant le générique sans écraser current_zone / save.json
	GameState.is_cinematic_active = true
	_diary_overlay = CompleteDiaryOverlay.new()
	_diary_overlay.name = "CompleteDiaryOverlay"
	add_child(_diary_overlay)
	_setup_content()
	_apply_live_settings()
	if not GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.connect(_apply_live_settings)
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)

	# Apparition douce
	var vbox: Control = $CenterContainer/VBoxContainer
	vbox.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(vbox, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(1.2).timeout
	_can_return = true


func _exit_tree() -> void:
	GameState.is_cinematic_active = false
	if GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.disconnect(_apply_live_settings)
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_prompt_text()


func _refresh_prompt_text() -> void:
	if _prompt_label == null:
		return
	if InputHelper.is_using_gamepad:
		if _extra_actions_label != null:
			_extra_actions_label.text = "[Y] Revoir le film de fin   ·   [X] Lire le Journal Intime complet"
		_prompt_label.text = "[ Appuyez sur A pour revenir au menu ]"
	else:
		if _extra_actions_label != null:
			_extra_actions_label.text = "[R] Revoir le film de fin   ·   [J] Lire le Journal Intime complet"
		_prompt_label.text = "[ Appuyez sur Entrée pour revenir au menu ]"


func _apply_live_settings() -> void:
	var is_dawn: bool = _is_dawn_ending()
	var base_bg: Color = Color(0.036, 0.042, 0.098, 1.0) if is_dawn else Color(0.020, 0.035, 0.086, 1.0)
	if _bg != null:
		_bg.color = GameState.resolve_bg_color(base_bg)
	var we: WorldEnvironment = $WorldEnvironment
	if we != null and we.environment != null:
		GameState.apply_glow_to_environment(we.environment)


func _is_dawn_ending() -> bool:
	var et: String = GameState.last_ending_type if not GameState.last_ending_type.is_empty() else GameState.active_ending_id
	return et == "dawn"


func _process(delta: float) -> void:
	_pulse_t += delta
	if _can_return and _prompt_label != null:
		var pulse: float = 0.72 + 0.28 * sin(_pulse_t * 2.4)
		_prompt_label.modulate.a = pulse


func _unhandled_input(event: InputEvent) -> void:
	if not _can_return or _returning or SceneManager.is_transitioning:
		return
	if _diary_overlay != null and _diary_overlay.is_open():
		return

	# [R] / [Y] : Revoir le mini-film de fin
	if event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo:
			if ek.keycode == KEY_R:
				replay_ending_film()
				get_viewport().set_input_as_handled()
				return
			elif ek.keycode == KEY_J:
				open_complete_diary()
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_Y:
				replay_ending_film()
				get_viewport().set_input_as_handled()
				return
			elif jb.button_index == JOY_BUTTON_X:
				open_complete_diary()
				get_viewport().set_input_as_handled()
				return

	if (
		event.is_action_pressed("ui_accept")
		or event.is_action_pressed("interact")
		or event.is_action_pressed("ui_cancel")
		or event.is_action_pressed("pause")
	):
		_return_to_main_menu()
		get_viewport().set_input_as_handled()


func replay_ending_film() -> void:
	if _returning or SceneManager.is_transitioning:
		return
	_returning = true
	AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.0)
	GameState.ending_film_return_scene = "res://scenes/EndingCredits.tscn"
	SceneManager.transition_to("res://scenes/EndingFilm.tscn", "", null, 0.70)


func open_complete_diary() -> void:
	if _diary_overlay != null and not _diary_overlay.is_open():
		_diary_overlay.open_diary(0)


func _return_to_main_menu() -> void:
	if _returning:
		return
	_returning = true
	AudioManager.play_sfx("sfx_ui_confirm", 0.02, -4.0)
	GameState.is_cinematic_active = false
	SceneManager.transition_to("res://scenes/MainMenu.tscn", "menu", null, 0.70)


func _setup_content() -> void:
	var is_dawn: bool = _is_dawn_ending()

	if is_dawn:
		_ending_label.text = "--  FIN I : L'AUBE DU 24 DÉCEMBRE  --"
		AsciiPalette.style_label(_ending_label, AsciiPalette.LARGE_FONT_SIZE - 2, Color(1.00, 0.84, 0.54, 1.0))
		_quote_label.text = "« Le train de 06h15 emporte les voix au-delà du col ; la vallée retrouve le matin. »"
	else:
		_ending_label.text = "--  FIN II : LA NUIT DE 23h42  --"
		AsciiPalette.style_label(_ending_label, AsciiPalette.LARGE_FONT_SIZE - 2, AsciiPalette.COLD_GLOW_ACCENT)
		_quote_label.text = "« La neige tombe lentement autour de ta flamme ; ici, cette nuit ne finira jamais. »"

	_logo_label.text = PURE_ASCII_LOGO
	AsciiPalette.style_label(_logo_label, AsciiPalette.DEFAULT_FONT_SIZE, AsciiPalette.COLD_TEXT)

	_subtitle_label.text = "OLBI  --  LA NUIT DE 23h42"
	AsciiPalette.style_label(_subtitle_label, AsciiPalette.SMALL_FONT_SIZE + 1, AsciiPalette.COLD_MUTED)

	AsciiPalette.style_label(_quote_label, AsciiPalette.SMALL_FONT_SIZE + 1, AsciiPalette.COLD_TEXT)

	# Récapitulatif discret (indices découverts / régions explorées / fins débloquées)
	var visited_biomes: int = 0
	for b: String in BiomeProfiles.BIOME_ORDER:
		if GameState.has_visited_zone(b):
			visited_biomes += 1
	var endings_count: int = GameState.get_unlocked_endings().size()
	var total_clues: int = GameState.CLUE_TITLES.size()
	_stats_label.text = "Souvenirs & notes : %d / %d   |   Régions explorées : %d / 6   |   Fins : %d / 2" % [
		GameState.clues_found.size(),
		total_clues,
		visited_biomes,
		endings_count
	]
	AsciiPalette.style_label(_stats_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)

	_credits_label.text = "\nMoteur Pure-ASCII TrueColor  ·  Godot 4\nMerci d'avoir traversé le silence de la vallée.\n"
	AsciiPalette.style_label(_credits_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)

	var vbox: VBoxContainer = $CenterContainer/VBoxContainer
	_extra_actions_label = Label.new()
	_extra_actions_label.name = "ExtraActionsLabel"
	_extra_actions_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_extra_actions_label, AsciiPalette.SMALL_FONT_SIZE + 1, Color(0.98, 0.86, 0.60, 1.0))
	vbox.add_child(_extra_actions_label)
	vbox.move_child(_extra_actions_label, _prompt_label.get_index())

	_refresh_prompt_text()
	AsciiPalette.style_label(_prompt_label, AsciiPalette.DEFAULT_FONT_SIZE, AsciiPalette.COLD_TEXT)
	_prompt_label.modulate.a = 0.0
