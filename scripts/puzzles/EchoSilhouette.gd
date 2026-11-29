class_name EchoSilhouette
extends Node2D

## Silhouette ASCII instable (Écho) qui apparaît brièvement à l'approche de la torche
## puis se dissipe silencieusement en flocons de neige (sans violence ni jumpscare).

signal echo_triggered(echo_id: String)
signal echo_dissolved(echo_id: String)

@export var echo_id: String = ""
@export var trigger_radius: float = 260.0
@export var dissolve_radius: float = 135.0
@export var facing_right: bool = true
@export var one_shot_flag: String = ""

var _state: String = "idle" # "idle" | "appearing" | "dissolving" | "gone"
var _alpha: float = 0.0
var _age: float = 0.0
var _dissolve_flakes: Array[Dictionary] = []


func _ready() -> void:
	if not one_shot_flag.is_empty() and GameState.has_flag(one_shot_flag):
		_state = "gone"


func update_echo(dt: float, player_world_pos: Vector2) -> void:
	# Particules de neige issues de la dissipation
	for i: int in range(_dissolve_flakes.size() - 1, -1, -1):
		var fl: Dictionary = _dissolve_flakes[i]
		fl["age"] = (fl["age"] as float) + dt
		if (fl["age"] as float) >= (fl["life"] as float):
			_dissolve_flakes.remove_at(i)
		else:
			fl["x"] = (fl["x"] as float) + (fl["vx"] as float) * dt
			fl["y"] = (fl["y"] as float) + (fl["vy"] as float) * dt

	if _state == "gone":
		return

	var dist: float = global_position.distance_to(player_world_pos)
	match _state:
		"idle":
			if dist <= trigger_radius:
				_state = "appearing"
				_age = 0.0
				_alpha = 0.0
				AudioManager.play_sfx("sfx_echo_whisper", 0.04, -3.5)
				echo_triggered.emit(echo_id)
		"appearing":
			_age += dt
			_alpha = minf(0.88, _alpha + dt * 0.95)
			if dist <= dissolve_radius or _age >= 4.2:
				_begin_dissolve()
		"dissolving":
			_alpha = maxf(0.0, _alpha - dt * 1.35)
			if _alpha <= 0.01:
				_state = "gone"
				if not one_shot_flag.is_empty():
					GameState.set_flag(one_shot_flag, true)
				echo_dissolved.emit(echo_id)


func _begin_dissolve() -> void:
	_state = "dissolving"
	var codes: PackedInt32Array = PackedInt32Array([46, 42, 44, 39, 126])
	for i: int in range(24):
		_dissolve_flakes.append({
			"x": global_position.x + randf_range(-28.0, 28.0),
			"y": global_position.y - randf_range(8.0, 128.0),
			"vx": randf_range(-18.0, 24.0),
			"vy": randf_range(-12.0, 22.0),
			"age": 0.0,
			"life": randf_range(0.8, 1.8),
			"code": codes[randi_range(0, codes.size() - 1)]
		})


func draw_on_canvas(canvas: AsciiGridCanvas, world_tl: Vector2, sim_time: float) -> void:
	# Particules de dissipation flottantes
	for fl: Dictionary in _dissolve_flakes:
		var sx: float = (fl["x"] as float) - world_tl.x
		var sy: float = (fl["y"] as float) - world_tl.y
		var frac: float = clampf((fl["age"] as float) / (fl["life"] as float), 0.0, 1.0)
		var col: Color = Color(0.76, 0.88, 1.0, 0.92).lerp(Color(0.24, 0.34, 0.52, 0.0), frac)
		canvas.put_floating_char(sx, sy, fl["code"] as int, col, false, false)

	if _alpha <= 0.02:
		return

	var art: PackedStringArray = WinterfallSprites.get_shadow_figure_frame(facing_right, 1)
	var cw: float = canvas.cell_w
	var ch_h: float = canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var jitter_x: float = sin(sim_time * 18.0) * (1.0 - _alpha) * 4.0
	var screen_x0: float = (global_position.x - world_tl.x) - float(sw) * cw * 0.5 + jitter_x
	var screen_y0: float = (global_position.y - world_tl.y) - float(sh - 1) * ch_h

	var bg_col: Color = canvas.get_effective_bg_color()
	var echo_core: Color = Color(0.32, 0.48, 0.72, 1.0)
	var echo_rim: Color = Color(0.68, 0.84, 1.0, 1.0)

	for ry: int in range(sh):
		var py: float = screen_y0 + float(ry) * ch_h
		var line: String = art[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			if _alpha < 0.65:
				var h: int = ((rx * 31 + ry * 17 + int(sim_time * 8.0)) & 15)
				if float(h) / 16.0 > _alpha * 1.55:
					continue
			var px: float = screen_x0 + float(rx) * cw
			var is_rim: bool = (rx <= 2 or rx >= sw - 3 or ry <= 1)
			var col: Color = bg_col.lerp(echo_rim if is_rim else echo_core, _alpha)
			var glyph: String = "." if _alpha < 0.35 else ch
			canvas.put_floating_str_char(px, py, glyph, col, true, false)
