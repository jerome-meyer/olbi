class_name Portal
extends Interactable

## Portail d'entrée/sortie reliant deux zones avec fondu au noir et sauvegarde de la position de retour.

@export var target_scene: String = ""
@export var target_zone: String = ""
@export var save_current_zone: String = ""
@export var return_position: Vector2 = Vector2.ZERO
@export var use_saved_return_position: bool = false
@export var fallback_spawn_position: Vector2 = Vector2.ZERO
@export var fade_duration: float = 0.45


func interact(player: Node) -> void:
	super.interact(player)
	if target_scene.is_empty() or SceneManager.is_transitioning:
		return

	if not save_current_zone.is_empty():
		var saved_pos: Vector2 = return_position
		if saved_pos == Vector2.ZERO and player is Node2D:
			saved_pos = (player as Node2D).global_position
		GameState.save_return_position(save_current_zone, saved_pos)

	var spawn_pos: Variant = null
	if use_saved_return_position:
		spawn_pos = GameState.get_return_position(target_zone, fallback_spawn_position)
	elif fallback_spawn_position != Vector2.ZERO:
		spawn_pos = fallback_spawn_position

	SceneManager.transition_to(target_scene, target_zone, spawn_pos, fade_duration)
