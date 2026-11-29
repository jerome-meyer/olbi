class_name LockablePassage
extends Portal

## Transition de zone ou porte conditionnée par un flag d'énigme ou un objet d'inventaire.
## Si bloqué : feedback purement immersif (serrure gelée / passage obstrué), zéro texte tutoriel.

signal locked_attempted(passage_name: String)

@export var required_flag: String = ""
@export var required_item: String = ""
@export var locked_thought: String = "« Le mécanisme est pris dans la glace. Rien ne bouge. »"
@export var locked_dialogue_id: String = ""


func is_unlocked() -> bool:
	var flag_ok: bool = required_flag.is_empty() or GameState.has_flag(required_flag)
	var item_ok: bool = required_item.is_empty() or GameState.has_item(required_item)
	return flag_ok and item_ok


func interact(player: Node) -> void:
	if is_unlocked():
		super.interact(player)
		return

	locked_attempted.emit(name)
	AudioManager.play_sfx("sfx_ui_cancel", 0.04, -5.5)
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return

	if not locked_dialogue_id.is_empty():
		var dlg: DialogueBox = scene_root.get_node_or_null("DialogueBox") as DialogueBox
		if dlg != null:
			dlg.open_dialogue(GameState.get_dialogue_lines(locked_dialogue_id), "")
			return

	var thought: ThoughtOverlay = scene_root.get_node_or_null("ThoughtOverlay") as ThoughtOverlay
	if thought != null and not locked_thought.is_empty():
		thought.show_thought(locked_thought, 3.8)
