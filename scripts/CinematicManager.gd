extends CanvasLayer

## Moteur de micro-cinématiques in-engine dans la grille Pure-ASCII (couche 40) :
## Bandes noires lettrebox haut/bas, verrouillage doux des contrôles, glissement caméra vers un point d'intérêt,
## déclenchement d'animations décor/animaux, 1 à 2 phrases calmes en bas, puis retour fluide au joueur.

signal cinematic_started(cinematic_id: String)
signal cinematic_finished(cinematic_id: String)

const BAR_HEIGHT: float = 68.0

var is_playing: bool = false
var has_camera_override: bool = false
var camera_override_pos: Vector2 = Vector2.ZERO

var _top_bar: ColorRect = null
var _bot_bar: ColorRect = null
var _caption_label: Label = null
var _active_id: String = ""
var _tween: Tween = null
var _sequence_token: int = 0


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_ui()


func _build_ui() -> void:
	_top_bar = ColorRect.new()
	_top_bar.name = "TopLetterbox"
	_top_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_top = 0.0
	_top_bar.offset_bottom = 0.0
	add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.name = "BottomLetterbox"
	_bot_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bar.offset_top = 0.0
	_bot_bar.offset_bottom = 0.0
	add_child(_bot_bar)

	_caption_label = Label.new()
	_caption_label.name = "CinematicCaption"
	_caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_label.modulate.a = 0.0
	AsciiPalette.style_label(_caption_label, AsciiPalette.DEFAULT_FONT_SIZE, AsciiPalette.COLD_TEXT)
	_bot_bar.add_child(_caption_label)


func get_camera_position(fallback_pos: Vector2) -> Vector2:
	if has_camera_override:
		return camera_override_pos
	return fallback_pos


func cancel() -> void:
	_sequence_token += 1
	is_playing = false
	has_camera_override = false
	_active_id = ""
	GameState.is_cinematic_active = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_tween = null
	if _top_bar != null:
		_top_bar.offset_bottom = 0.0
	if _bot_bar != null:
		_bot_bar.offset_top = 0.0
	if _caption_label != null:
		_caption_label.modulate.a = 0.0
		_caption_label.text = ""


func play_sequence(cinematic_id: String, start_cam_pos: Vector2, steps: Array[Dictionary], mark_flag: String = "") -> void:
	if is_playing:
		return
	if not mark_flag.is_empty() and GameState.has_flag(mark_flag):
		return

	_sequence_token += 1
	var my_token: int = _sequence_token
	is_playing = true
	_active_id = cinematic_id
	GameState.is_cinematic_active = true
	has_camera_override = true
	camera_override_pos = start_cam_pos
	cinematic_started.emit(cinematic_id)

	# Ouverture douce des bandes noires lettrebox
	await _animate_bars(BAR_HEIGHT, 0.48)
	if my_token != _sequence_token:
		return

	for step: Dictionary in steps:
		if not is_playing or my_token != _sequence_token:
			break
		var stype: String = str(step.get("type", "wait"))
		match stype:
			"pan":
				var target: Vector2 = step.get("target", camera_override_pos) as Vector2
				var dur: float = float(step.get("duration", 1.4))
				var tw: Tween = create_tween()
				tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				tw.tween_property(self, "camera_override_pos", target, dur)
				await tw.finished
			"caption":
				var txt: String = str(step.get("text", ""))
				var dur: float = float(step.get("duration", 2.2))
				await _show_caption(txt, dur)
			"call":
				var cb: Variant = step.get("callable", Callable())
				if cb is Callable and (cb as Callable).is_valid():
					(cb as Callable).call()
			"wait":
				var dur: float = float(step.get("duration", 0.5))
				await get_tree().create_timer(dur).timeout
			"return_to_player":
				var dur: float = float(step.get("duration", 1.2))
				var p_node: Node = get_tree().get_first_node_in_group("player")
				var target_p: Vector2 = (p_node as Node2D).global_position if (p_node is Node2D) else start_cam_pos
				var tw: Tween = create_tween()
				tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				tw.tween_property(self, "camera_override_pos", target_p, dur)
				await tw.finished
		if my_token != _sequence_token:
			return

	await _hide_caption()
	if my_token != _sequence_token:
		return
	await _animate_bars(0.0, 0.45)
	if my_token != _sequence_token:
		return

	has_camera_override = false
	is_playing = false
	GameState.is_cinematic_active = false
	if not mark_flag.is_empty():
		GameState.set_flag(mark_flag, true)
	cinematic_finished.emit(_active_id)


func _animate_bars(target_h: float, dur: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_top_bar, "offset_bottom", target_h, dur)
	_tween.tween_property(_bot_bar, "offset_top", -target_h, dur)
	await _tween.finished


func _show_caption(text: String, hold_sec: float) -> void:
	_caption_label.text = text
	var tw_in: Tween = create_tween()
	tw_in.tween_property(_caption_label, "modulate:a", 1.0, 0.35)
	await tw_in.finished
	if hold_sec > 0.0:
		await get_tree().create_timer(hold_sec).timeout


func _hide_caption() -> void:
	if _caption_label.modulate.a <= 0.01:
		return
	var tw_out: Tween = create_tween()
	tw_out.tween_property(_caption_label, "modulate:a", 0.0, 0.30)
	await tw_out.finished
	_caption_label.text = ""
