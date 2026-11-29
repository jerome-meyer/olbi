class_name ThermalTarget
extends Node2D

## Composant d'énigme environnementale : objet pris dans le givre (levier, brasero, verrou)
## qui fond progressivement quand le joueur garde sa lanterne proche pendant 2 à 3 secondes,
## puis déclenche un flag persistant dans GameState (zéro texte d'aide, feedback 100% visuel).

signal melt_progress_changed(progress: float)
signal melted(flag_id: String)

@export var flag_id: String = ""
@export var melt_duration: float = 2.6
@export var cool_rate: float = 0.28
@export var heat_radius: float = 105.0
@export var visual_kind: String = "brazier" # "brazier" | "lever" | "lock"

var melt_progress: float = 0.0
var is_melted: bool = false
var is_heating: bool = false
var _thaw_tick_timer: float = 0.0


func _ready() -> void:
	if not flag_id.is_empty() and GameState.has_flag(flag_id):
		is_melted = true
		melt_progress = 1.0


func update_thermal(dt: float, heat_source_world_pos: Vector2) -> void:
	if is_melted:
		is_heating = false
		return

	var dist: float = global_position.distance_to(heat_source_world_pos)
	if dist <= heat_radius:
		is_heating = true
		_thaw_tick_timer -= dt
		if _thaw_tick_timer <= 0.0:
			_thaw_tick_timer = 0.55
			AudioManager.play_sfx("sfx_thaw_tick", 0.08, -7.5)
		melt_progress = clampf(melt_progress + dt / maxf(0.2, melt_duration), 0.0, 1.0)
		melt_progress_changed.emit(melt_progress)
		if melt_progress >= 1.0:
			is_melted = true
			is_heating = false
			if not flag_id.is_empty():
				GameState.set_flag(flag_id, true)
			AudioManager.play_sfx("sfx_brazier_ignite", 0.04, -2.5)
			InputHelper.rumble_pulse()
			melted.emit(flag_id)
	else:
		is_heating = false
		_thaw_tick_timer = 0.15
		if melt_progress > 0.0:
			melt_progress = maxf(0.0, melt_progress - dt * cool_rate)
			melt_progress_changed.emit(melt_progress)


func draw_on_canvas(canvas: AsciiGridCanvas, origin_cx: int, origin_cy: int, sim_time: float) -> void:
	var cx: int = int(round(global_position.x / canvas.cell_w)) - origin_cx
	var base_y: int = int(round(global_position.y / canvas.cell_h)) - origin_cy

	var frost_col: Color = Color(0.64, 0.84, 1.0, 1.0)
	var thaw_col: Color = Color(0.92, 0.62, 0.28, 1.0)
	var fire_col: Color = Color(1.42, 0.96, 0.36, 1.0)
	var iron_col: Color = Color(0.42, 0.46, 0.56, 1.0).lerp(Color(0.86, 0.54, 0.24, 1.0), melt_progress)
	var crust_col: Color = frost_col.lerp(thaw_col, melt_progress)

	if visual_kind == "lever":
		var arm: String = "/" if is_melted else "\\"
		canvas.put_str_char(cx, base_y - 2, arm, fire_col if is_melted else crust_col)
		canvas.put_str_char(cx - 1, base_y - 1, "[", iron_col)
		canvas.put_str_char(cx, base_y - 1, "*" if (is_melted or is_heating) else "#", fire_col if is_melted else crust_col)
		canvas.put_str_char(cx + 1, base_y - 1, "]", iron_col)
		canvas.put_str_char(cx - 1, base_y, "_", iron_col)
		canvas.put_str_char(cx, base_y, "=", iron_col)
		canvas.put_str_char(cx + 1, base_y, "_", iron_col)
		return

	# Brasero ou mécanisme givré (par défaut)
	var top_glyph: String = "^" if (int(sim_time * 9.0) % 2 == 0) else "*"
	if is_melted:
		canvas.put_str_char(cx, base_y - 3, top_glyph, fire_col)
		canvas.put_str_char(cx - 1, base_y - 2, "*", thaw_col)
		canvas.put_str_char(cx, base_y - 2, "&", fire_col)
		canvas.put_str_char(cx + 1, base_y - 2, "*", thaw_col)
	else:
		var frost_ch: String = "~" if melt_progress > 0.5 else "*"
		canvas.put_str_char(cx - 1, base_y - 2, frost_ch, crust_col)
		canvas.put_str_char(cx, base_y - 2, ":" if melt_progress > 0.35 else "#", crust_col)
		canvas.put_str_char(cx + 1, base_y - 2, frost_ch, crust_col)

	canvas.put_str_char(cx - 2, base_y - 1, "\\", iron_col)
	canvas.put_str_char(cx - 1, base_y - 1, "=", iron_col)
	canvas.put_str_char(cx, base_y - 1, "=", iron_col)
	canvas.put_str_char(cx + 1, base_y - 1, "=", iron_col)
	canvas.put_str_char(cx + 2, base_y - 1, "/", iron_col)
	canvas.put_str_char(cx - 1, base_y, "/", iron_col)
	canvas.put_str_char(cx + 1, base_y, "\\", iron_col)
