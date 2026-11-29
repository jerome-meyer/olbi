extends CanvasLayer

## Gère les transitions douces (fondu au noir) entre les scènes et le repositionnement du joueur.

var is_transitioning: bool = false
var _fade_rect: ColorRect = null


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(0.016, 0.024, 0.043, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade_rect)


func transition_to(
	scene_path: String,
	target_zone: String = "",
	spawn_position: Variant = null,
	fade_duration: float = 0.45
) -> void:
	if is_transitioning:
		return
	is_transitioning = true
	get_tree().paused = false
	GameState.is_dialogue_open = false

	if spawn_position is Vector2:
		GameState.queue_spawn_position(spawn_position as Vector2)

	var fade_out: Tween = create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_property(_fade_rect, "color:a", 1.0, fade_duration)
	await fade_out.finished

	var err: Error = get_tree().change_scene_to_file(scene_path)
	if err != OK:
		push_error("SceneManager: impossible de charger la scène %s (code %d)" % [scene_path, err])
		is_transitioning = false
		_fade_rect.color.a = 0.0
		return

	if not target_zone.is_empty():
		GameState.set_current_zone(target_zone)

	await get_tree().process_frame

	var fade_in: Tween = create_tween()
	fade_in.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_in.tween_property(_fade_rect, "color:a", 0.0, fade_duration)
	await fade_in.finished

	is_transitioning = false
