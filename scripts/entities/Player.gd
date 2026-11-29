class_name Player
extends CharacterBody2D

## Pilote physique et interactif du joueur : déplacement 8 directions fluide, caméra douce, cycle 6 frames et torche.

signal step_taken(world_pos: Vector2)

@export var move_speed: float = 185.0
@export var acceleration: float = 2400.0
@export var friction: float = 2200.0
@export var footprints_enabled: bool = true
@export var step_distance_threshold: float = 26.0

@onready var _camera: Camera2D = $Camera2D

var facing_right: bool = true
var is_moving: bool = false
var walk_frame_idx: int = 0
var aim_dir: Vector2 = Vector2.RIGHT
var visual_position: Vector2 = Vector2.ZERO

var _prev_physics_pos: Vector2 = Vector2.ZERO
var _curr_physics_pos: Vector2 = Vector2.ZERO
var _step_accumulator: float = 0.0
var _walk_timer: float = 0.0
var _mouse_aim_timer: float = 0.0
var _left_foot_next: bool = true
var _nearby_interactables: Array[Node] = []
var _active_interactable: Node = null


func _ready() -> void:
	add_to_group("player")
	_prev_physics_pos = global_position
	_curr_physics_pos = global_position
	visual_position = global_position


func teleport_to(pos: Vector2) -> void:
	global_position = pos
	_prev_physics_pos = pos
	_curr_physics_pos = pos
	visual_position = pos
	if _camera != null:
		_camera.position = Vector2.ZERO
		_camera.reset_smoothing()


func _process(_delta: float) -> void:
	var frac: float = Engine.get_physics_interpolation_fraction()
	visual_position = _prev_physics_pos.lerp(_curr_physics_pos, frac)
	if _camera != null:
		_camera.position = visual_position - global_position


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not GameState.is_gameplay_locked() and not InputHelper.is_using_gamepad:
			_mouse_aim_timer = 3.0


func _physics_process(delta: float) -> void:
	var input_vec: Vector2 = Vector2.ZERO
	if not GameState.is_gameplay_locked():
		input_vec = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if input_vec.length() > 1.0:
			input_vec = input_vec.normalized()

	var input_mag: float = input_vec.length()
	if input_mag > 0.01:
		velocity = velocity.move_toward(input_vec * move_speed, acceleration * delta)
		if absf(input_vec.x) > 0.12:
			facing_right = input_vec.x > 0.0
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)

	_prev_physics_pos = global_position
	move_and_slide()
	_curr_physics_pos = global_position
	var moved_vec: Vector2 = _curr_physics_pos - _prev_physics_pos
	var moved_dist: float = moved_vec.length()

	is_moving = moved_dist > 0.12 and (input_mag > 0.01 or velocity.length() > 14.0)
	if is_moving:
		# Cadence fluide à 6 frames proportionnelle à la vitesse (marche lente analogique au stick)
		var speed_ratio: float = clampf(velocity.length() / maxf(1.0, move_speed), 0.0, 1.0)
		var cadence: float = lerpf(3.0, 6.5, speed_ratio)
		_walk_timer += delta * cadence
		walk_frame_idx = int(_walk_timer) % 6
		_handle_steps(moved_vec, moved_dist)
	else:
		_walk_timer = 0.0
		walk_frame_idx = 0

	_update_aim(delta, input_vec)
	_update_active_interactable()


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_gameplay_locked():
		return
	if event.is_action_pressed("interact") and _active_interactable != null:
		if _active_interactable.has_method("interact"):
			_active_interactable.call("interact", self)
			get_viewport().set_input_as_handled()


func register_interactable(node: Node) -> void:
	if not _nearby_interactables.has(node):
		_nearby_interactables.append(node)
	_update_active_interactable()


func unregister_interactable(node: Node) -> void:
	_nearby_interactables.erase(node)
	if node.has_method("set_prompt_visible"):
		node.call("set_prompt_visible", false)
	if _active_interactable == node:
		_active_interactable = null
	_update_active_interactable()


func _update_aim(delta: float, input_vec: Vector2) -> void:
	var target_dir: Vector2 = aim_dir
	if InputHelper.is_using_gamepad:
		_mouse_aim_timer = 0.0
	if _mouse_aim_timer > 0.0:
		_mouse_aim_timer = maxf(0.0, _mouse_aim_timer - delta)
		var to_mouse: Vector2 = get_global_mouse_position() - (global_position + Vector2(0.0, -48.0))
		if to_mouse.length_squared() > 64.0:
			target_dir = to_mouse.normalized()
			if not is_moving and absf(target_dir.x) > 0.2:
				facing_right = target_dir.x > 0.0
	elif input_vec.length_squared() > 0.01:
		target_dir = input_vec.normalized()

	aim_dir = aim_dir.lerp(target_dir, clampf(delta * 9.0, 0.0, 1.0)).normalized()


func _handle_steps(moved_vec: Vector2, moved_dist: float) -> void:
	_step_accumulator += moved_dist
	if _step_accumulator < step_distance_threshold:
		return
	_step_accumulator = 0.0

	var speed_ratio: float = clampf(velocity.length() / maxf(1.0, move_speed), 0.0, 1.0)
	AudioManager.play_footstep_for_zone(GameState.current_zone, speed_ratio)

	if not footprints_enabled:
		return
	var dir: Vector2 = moved_vec.normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var side: float = 5.5 if _left_foot_next else -5.5
	_left_foot_next = not _left_foot_next
	step_taken.emit(global_position + perp * side)


func _update_active_interactable() -> void:
	var closest: Node = null
	var best_dist_sq: float = INF

	for i: int in range(_nearby_interactables.size() - 1, -1, -1):
		var item: Node = _nearby_interactables[i]
		if not is_instance_valid(item) or not (item is Node2D):
			_nearby_interactables.remove_at(i)
			continue
		var dist_sq: float = global_position.distance_squared_to((item as Node2D).global_position)
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			closest = item

	if GameState.is_gameplay_locked():
		closest = null

	if closest != _active_interactable:
		if is_instance_valid(_active_interactable) and _active_interactable.has_method("set_prompt_visible"):
			_active_interactable.call("set_prompt_visible", false)
		_active_interactable = closest
		if is_instance_valid(_active_interactable) and _active_interactable.has_method("set_prompt_visible"):
			_active_interactable.call("set_prompt_visible", true)
