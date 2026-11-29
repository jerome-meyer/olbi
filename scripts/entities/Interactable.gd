class_name Interactable
extends Area2D

## Base modulaire pour tout objet, portail ou indice interactif via E (prompt sur couche 20).

signal interacted(player: Node)

@export var prompt_text: String = "[E]"
@export var prompt_offset: Vector2 = Vector2(0.0, -52.0)
@export var warm_theme: bool = false
@export var interaction_radius: float = 52.0

var _prompt: InteractPrompt = null
var _prompt_active: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false

	if get_node_or_null("CollisionShape2D") == null:
		var shape_node: CollisionShape2D = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = interaction_radius
		shape_node.shape = circle
		add_child(shape_node)

	_prompt = InteractPrompt.new()
	_prompt.name = "InteractPrompt"
	_prompt.prompt_text = prompt_text
	_prompt.warm_theme = warm_theme
	add_child(_prompt)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _process(_delta: float) -> void:
	if _prompt_active and _prompt != null:
		var world_pos: Vector2 = global_position + prompt_offset
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
		_prompt.set_screen_position(screen_pos)


func set_prompt_text(new_text: String) -> void:
	prompt_text = new_text
	if _prompt != null:
		_prompt.set_prompt_text(new_text)


func set_prompt_visible(show_prompt: bool) -> void:
	_prompt_active = show_prompt
	if _prompt != null:
		if show_prompt:
			var world_pos: Vector2 = global_position + prompt_offset
			_prompt.set_screen_position(get_viewport().get_canvas_transform() * world_pos)
		_prompt.set_shown(show_prompt)


func interact(player: Node) -> void:
	interacted.emit(player)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player") and body.has_method("register_interactable"):
		body.call("register_interactable", self)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player") and body.has_method("unregister_interactable"):
		body.call("unregister_interactable", self)
