class_name SnowParallax
extends Node2D

## Neige dense en 3 couches de parallaxe : mode particules volumétriques (pour le shader ASCII) ou mode texte direct (Menu).

@export var enable_anomalies: bool = false
@export var draw_as_shapes: bool = true
@export var density_scale: float = 1.0

var _layers: Array[Dictionary] = []
var _viewport_size: Vector2 = Vector2(1280.0, 720.0)
var _last_camera_pos: Vector2 = Vector2.ZERO
var _has_camera_pos: bool = false
var _elapsed: float = 0.0

var _anomaly_cooldown: float = 15.0
var _anomaly_timer: float = 0.0
var _anomaly_duration: float = 0.90
var _global_time_scale: float = 1.0


func _ready() -> void:
	_viewport_size = get_viewport_rect().size
	if _viewport_size.x <= 0.0 or _viewport_size.y <= 0.0:
		_viewport_size = Vector2(1280.0, 720.0)
	_init_layers()


func _init_layers() -> void:
	_layers.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 40721

	var configs: Array[Dictionary] = [
		{
			"glyph": ".",
			"radius": 1.6,
			"count": int(round(110.0 * density_scale)),
			"font_size": 12,
			"color": Color(0.76, 0.86, 0.98, 0.36),
			"parallax": 0.24,
			"speed_x": Vector2(-18.0, -9.0),
			"speed_y": Vector2(24.0, 40.0),
			"sway_amp": 6.0
		},
		{
			"glyph": "*",
			"radius": 2.4,
			"count": int(round(64.0 * density_scale)),
			"font_size": 13,
			"color": Color(0.84, 0.92, 1.0, 0.54),
			"parallax": 0.56,
			"speed_x": Vector2(-30.0, -16.0),
			"speed_y": Vector2(46.0, 72.0),
			"sway_amp": 10.0
		},
		{
			"glyph": "+",
			"radius": 3.4,
			"count": int(round(32.0 * density_scale)),
			"font_size": 14,
			"color": Color(0.92, 0.96, 1.0, 0.72),
			"parallax": 0.95,
			"speed_x": Vector2(-46.0, -28.0),
			"speed_y": Vector2(78.0, 112.0),
			"sway_amp": 15.0
		}
	]

	for cfg: Dictionary in configs:
		var particles: Array[Dictionary] = []
		var count: int = cfg["count"] as int
		var sx: Vector2 = cfg["speed_x"] as Vector2
		var sy: Vector2 = cfg["speed_y"] as Vector2
		for i: int in range(count):
			particles.append({
				"pos": Vector2(rng.randf_range(0.0, _viewport_size.x), rng.randf_range(0.0, _viewport_size.y)),
				"vx": rng.randf_range(sx.x, sx.y),
				"vy": rng.randf_range(sy.x, sy.y),
				"phase": rng.randf_range(0.0, TAU),
				"sway_speed": rng.randf_range(0.7, 1.5)
			})
		cfg["particles"] = particles
		_layers.append(cfg)


func _process(delta: float) -> void:
	var current_size: Vector2 = get_viewport_rect().size
	if current_size.x > 0.0 and current_size.y > 0.0:
		_viewport_size = current_size

	_update_anomaly(delta)
	_elapsed += delta * _global_time_scale

	var cam_delta: Vector2 = Vector2.ZERO
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam != null:
		var cam_pos: Vector2 = cam.get_screen_center_position()
		if _has_camera_pos:
			cam_delta = cam_pos - _last_camera_pos
		_last_camera_pos = cam_pos
		_has_camera_pos = true
	else:
		_has_camera_pos = false

	# Position écran du joueur pour la micro-anomalie locale (neige qui ralentit légèrement tout près de lui)
	var player_screen_pos: Vector2 = _viewport_size * 0.5
	var has_player: bool = false
	if enable_anomalies:
		var player_node: Node2D = get_tree().get_first_node_in_group("player") as Node2D
		if player_node != null:
			player_screen_pos = get_viewport().get_canvas_transform() * player_node.global_position
			has_player = true

	var margin: float = 28.0
	for layer_data: Dictionary in _layers:
		var parallax: float = layer_data["parallax"] as float
		var sway_amp: float = layer_data["sway_amp"] as float
		var particles: Array = layer_data["particles"] as Array
		for p: Dictionary in particles:
			var pos: Vector2 = p["pos"] as Vector2
			var vx: float = p["vx"] as float
			var vy: float = p["vy"] as float
			var phase: float = p["phase"] as float
			var sway_speed: float = p["sway_speed"] as float

			var local_scale: float = _global_time_scale
			if has_player:
				var dist_to_player: float = pos.distance_to(player_screen_pos)
				if dist_to_player < 165.0:
					var proximity: float = 1.0 - (dist_to_player / 165.0)
					local_scale *= lerpf(1.0, 0.45, proximity * proximity)

			var eff_delta: float = delta * local_scale
			var sway: float = sin(_elapsed * sway_speed + phase) * sway_amp
			pos.x += (vx + sway) * eff_delta - cam_delta.x * parallax
			pos.y += vy * eff_delta - cam_delta.y * parallax

			pos.x = wrapf(pos.x, -margin, _viewport_size.x + margin)
			pos.y = wrapf(pos.y, -margin, _viewport_size.y + margin)
			p["pos"] = pos

	queue_redraw()


func _update_anomaly(delta: float) -> void:
	if not enable_anomalies:
		_global_time_scale = 1.0
		return

	if _anomaly_timer > 0.0:
		_anomaly_timer -= delta
		var progress: float = 1.0 - clampf(_anomaly_timer / _anomaly_duration, 0.0, 1.0)
		var dip: float = sin(progress * PI)
		_global_time_scale = lerpf(1.0, 0.25, dip)
		if _anomaly_timer <= 0.0:
			_global_time_scale = 1.0
	else:
		_anomaly_cooldown -= delta
		if _anomaly_cooldown <= 0.0:
			_anomaly_timer = _anomaly_duration
			_anomaly_cooldown = randf_range(15.0, 24.0)


func _draw() -> void:
	if draw_as_shapes:
		for layer_data: Dictionary in _layers:
			var radius: float = layer_data["radius"] as float
			var color: Color = layer_data["color"] as Color
			var particles: Array = layer_data["particles"] as Array
			for p: Dictionary in particles:
				draw_circle(p["pos"] as Vector2, radius, color)
		return

	var font: Font = AsciiPalette.get_font()
	if font == null:
		return

	for layer_data: Dictionary in _layers:
		var glyph: String = layer_data["glyph"] as String
		var font_size: int = layer_data["font_size"] as int
		var color: Color = layer_data["color"] as Color
		var particles: Array = layer_data["particles"] as Array
		for p: Dictionary in particles:
			draw_string(font, p["pos"] as Vector2, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
