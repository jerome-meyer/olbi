extends Control

## Cinématique d'introduction minimaliste : écran noir, texte blanc monospace, ton mélancolique sans spoil.

const FADE_IN_DURATION: float = 1.25
const HOLD_DURATION: float = 4.6
const FADE_OUT_DURATION: float = 1.05
const PAUSE_BETWEEN: float = 0.45

var _beats: Array[String] = []
var _current_index: int = -1
var _active_tween: Tween = null
var _finished: bool = false
var _can_advance: bool = false

@onready var _story_label: Label = $CenterContainer/StoryLabel
@onready var _hint_label: Label = $BottomHint


func _ready() -> void:
	GameState.set_current_zone("menu")
	_build_story_beats()

	AsciiPalette.style_label(_story_label, AsciiPalette.LARGE_FONT_SIZE, Color(0.92, 0.95, 1.0, 1.0))
	_story_label.add_theme_constant_override("line_spacing", 10)
	_story_label.modulate.a = 0.0

	_refresh_hint_label()
	AsciiPalette.style_label(_hint_label, AsciiPalette.SMALL_FONT_SIZE, Color(0.42, 0.50, 0.64, 0.72))
	_hint_label.modulate.a = 0.0
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)

	var hint_tween: Tween = create_tween()
	hint_tween.tween_interval(1.6)
	hint_tween.tween_property(_hint_label, "modulate:a", 1.0, 1.2)

	_advance_beat()


func _exit_tree() -> void:
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_hint_label()


func _refresh_hint_label() -> void:
	if _hint_label == null:
		return
	_hint_label.text = "%s Continuer   ·   %s Passer" % [
		InputHelper.get_prompt_label("interact"),
		InputHelper.get_prompt_label("ui_cancel")
	]


func _unhandled_input(event: InputEvent) -> void:
	if _finished or SceneManager.is_transitioning:
		return

	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_finish_intro()
		return

	var pressed_advance: bool = (
		event.is_action_pressed("interact")
		or event.is_action_pressed("ui_accept")
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	)
	if pressed_advance and _can_advance:
		get_viewport().set_input_as_handled()
		_fade_out_and_next()


func _build_story_beats() -> void:
	var is_femme: bool = GameState.player_gender == "femme"
	var mene: String = "menée" if is_femme else "mené"
	var seul: String = "seule" if is_femme else "seul"

	_beats = [
		"Tu ne te souviens pas de la veille.\nNi du chemin qui t'a %s jusqu'ici." % mene,
		"Seulement du froid, du blanc sans fin,\net de cette certitude tranquille d'avoir toujours été %s." % seul,
		"Pourtant, au loin entre les sapins,\nune ombre sombre traverse parfois la neige sans un bruit.",
		"Les maisons se sont tues. Le vent ne porte plus aucune voix.\nIl ne reste que ta torche... et ce qui demeure encore tiède sous la neige."
	]


func _advance_beat() -> void:
	if _finished:
		return
	_current_index += 1
	if _current_index >= _beats.size():
		_finish_intro()
		return

	_can_advance = false
	_story_label.text = _beats[_current_index]
	_story_label.modulate.a = 0.0

	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_interval(PAUSE_BETWEEN)
	_active_tween.tween_property(_story_label, "modulate:a", 1.0, FADE_IN_DURATION)
	_active_tween.tween_callback(func() -> void: _can_advance = true)
	_active_tween.tween_interval(HOLD_DURATION)
	_active_tween.tween_callback(func() -> void: _can_advance = false)
	_active_tween.tween_property(_story_label, "modulate:a", 0.0, FADE_OUT_DURATION)
	_active_tween.tween_callback(_advance_beat)


func _fade_out_and_next() -> void:
	_can_advance = false
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()

	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_active_tween.tween_property(_story_label, "modulate:a", 0.0, 0.45)
	_active_tween.tween_callback(_advance_beat)


func _finish_intro() -> void:
	if _finished:
		return
	_finished = true
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	SceneManager.transition_to("res://scenes/Forest.tscn", "forest", null, 0.75)
