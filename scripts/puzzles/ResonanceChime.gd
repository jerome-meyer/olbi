class_name ResonanceChime
extends Interactable

## Composant réutilisable de carillon / cloche en bronze suspendue à une potence en bois.
## Reconnaissable uniquement par sa taille visuelle en Pure-ASCII ("small", "medium", "large") — zéro lettre.
## À l'interaction [E] : la cloche se balance et projette 2-3 ondes sonores concentriques (( )) / ( ).

signal chime_rung(chime_size: String, chime_index: int)

@export var chime_size: String = "medium" # "small" | "medium" | "large"
@export var chime_index: int = 0
@export var solved_flag_id: String = "dead_woods_chimes_solved"

var swing_timer: float = 0.0
var _waves: Array[Dictionary] = []


func _process(delta: float) -> void:
	super._process(delta)
	var dt: float = minf(delta, 0.08)
	if swing_timer > 0.0:
		swing_timer = maxf(0.0, swing_timer - dt)

	for i: int in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		w["age"] = (w["age"] as float) + dt
		if (w["age"] as float) >= (w["life"] as float):
			_waves.remove_at(i)


func get_chime_sfx_name() -> String:
	match chime_size:
		"large":
			return "sfx_chime_large"
		"small":
			return "sfx_chime_small"
		_:
			return "sfx_chime_medium"


func interact(player: Node) -> void:
	super.interact(player)
	swing_timer = 1.65
	_spawn_resonance_waves(false)
	AudioManager.play_sfx(get_chime_sfx_name(), 0.015, -2.0)
	InputHelper.rumble_pulse()
	chime_rung.emit(chime_size, chime_index)


func trigger_dull_reset() -> void:
	swing_timer = 0.45
	_spawn_resonance_waves(true)


func get_tone_hz() -> float:
	match chime_size:
		"large":
			return 220.00 # Grave ample (La3)
		"small":
			return 523.25 # Aigu clair (Do5)
		_:
			return 329.63 # Médium chaleureux (Mi4)


func get_wave_color() -> Color:
	match chime_size:
		"large":
			return Color(0.95, 0.74, 0.36, 1.0) # Or bronze grave
		"small":
			return Color(0.78, 0.90, 1.00, 1.0) # Argent clair aigu
		_:
			return Color(0.86, 0.82, 0.66, 1.0) # Laiton doux médium


func _spawn_resonance_waves(is_dull: bool) -> void:
	var wave_count: int = 2 if is_dull else 3
	var base_col: Color = Color(0.42, 0.48, 0.58, 1.0) if is_dull else get_wave_color()
	var max_r: float = 13.5 if chime_size == "large" else (7.0 if chime_size == "small" else 9.5)
	for k: int in range(wave_count):
		_waves.append({
			"age": -float(k) * (0.16 if not is_dull else 0.12),
			"life": 1.15 if not is_dull else 0.85,
			"max_r": max_r + float(k) * 1.4,
			"color": base_col,
			"dull": is_dull
		})


func draw_on_canvas(canvas: AsciiGridCanvas, origin_cx: int, origin_cy: int, sim_time: float, torch_warm: float = 0.0) -> void:
	var cx: int = int(round(global_position.x / canvas.cell_w)) - origin_cx
	var base_y: int = int(round(global_position.y / canvas.cell_h)) - origin_cy
	if cx < -20 or cx > canvas.cols + 20:
		return

	var solved: bool = (not solved_flag_id.is_empty()) and GameState.has_flag(solved_flag_id)
	var wood_lo: Color = Color(0.24, 0.20, 0.22, 1.0).lerp(Color(0.72, 0.48, 0.26, 1.0), torch_warm * 0.65)
	var wood_hi: Color = Color(0.38, 0.32, 0.34, 1.0).lerp(Color(0.92, 0.66, 0.36, 1.0), torch_warm * 0.65)
	var bell_base: Color = Color(0.68, 0.56, 0.36, 1.0) if chime_size != "small" else Color(0.76, 0.74, 0.62, 1.0)
	if solved:
		bell_base = bell_base.lerp(get_wave_color(), 0.32 + 0.10 * sin(sim_time * 2.2 + float(chime_index)))
	var bell_lit: Color = bell_base.lerp(Color(1.06, 0.88, 0.52, 1.0), clampf(torch_warm * 0.65 + (swing_timer / 1.65) * 0.55, 0.0, 0.92))
	var frost_hi: Color = Color(0.64, 0.68, 0.82, 1.0)

	# Proportions fortement contrastées entre Petite (5/3x2), Moyenne (8/5x4) et Grande (12/11x6)
	var post_h: int = 12 if chime_size == "large" else (5 if chime_size == "small" else 8)
	var arm_len: int = 8 if chime_size == "large" else (3 if chime_size == "small" else 5)
	var bell_half_w: int = 5 if chime_size == "large" else (1 if chime_size == "small" else 2)
	var post_x: int = cx - arm_len
	var top_y: int = base_y - post_h

	# Dégage proprement la zone de la potence et de la cloche
	for gy: int in range(top_y - 1, base_y + 1):
		for gx: int in range(post_x - 2, cx + bell_half_w + 3):
			canvas.clear_cell(gx, gy)

	# Potence en bois proportionnée au poids de la cloche (double montant massif pour la Grande)
	var is_large: bool = chime_size == "large"
	for ry: int in range(post_h + 1):
		var py: int = base_y - ry
		canvas.put_str_char(post_x, py, "|" if ry < post_h else ".", wood_hi if ry > 1 else wood_lo)
		if is_large and ry < post_h:
			canvas.put_str_char(post_x + 1, py, "|", wood_lo if ry <= 2 else wood_hi)
	canvas.put_str_char(post_x - 1, base_y, "/", wood_lo)
	canvas.put_str_char(post_x + (2 if is_large else 1), base_y, "\\", wood_lo)

	var beam_end: int = arm_len + (3 if is_large else (1 if chime_size == "small" else 2))
	for ax: int in range(1, beam_end + 1):
		var is_cap: bool = ax == beam_end
		canvas.put_str_char(post_x + ax, top_y, "." if is_cap else "=", frost_hi if (not is_cap and (ax % 3 == 0)) else wood_hi)
	if is_large:
		canvas.put_str_char(post_x + 2, top_y + 1, "/", wood_lo)
		canvas.put_str_char(post_x + 3, top_y + 1, "/", wood_lo)
	else:
		canvas.put_str_char(post_x + 1, top_y + 1, "/", wood_lo)

	# Balancement doux de la cloche lorsqu'elle sonne
	var swing_off: int = 0
	if swing_timer > 0.0:
		swing_off = int(round(sin(swing_timer * 15.0) * minf(1.0, swing_timer * 1.1)))

	var bx: int = cx + swing_off
	var bell_center_y: int = top_y + 3

	# Corde/chaîne de suspension (double chaîne pour la Grande cloche)
	canvas.put_str_char(cx, top_y + 1, "|", wood_lo)
	if is_large:
		canvas.put_str_char(cx - 1, top_y + 1, "|", wood_lo)
		canvas.put_str_char(cx + 1, top_y + 1, "|", wood_lo)

	match chime_size:
		"small":
			# Petite cloche minuscule & délicate (3 cols x 2 lignes sur potence basse)
			bell_center_y = top_y + 2
			canvas.put_str_char(bx - 1, top_y + 2, ".", bell_lit)
			canvas.put_str_char(bx, top_y + 2, "_", bell_lit)
			canvas.put_str_char(bx + 1, top_y + 2, ".", bell_lit)
			canvas.put_str_char(bx - 1, top_y + 3, "(", bell_lit)
			canvas.put_str_char(bx, top_y + 3, "*", bell_lit * 1.18)
			canvas.put_str_char(bx + 1, top_y + 3, ")", bell_lit)
		"large":
			# Grande cloche monumentale (11 cols x 6 lignes sur haute potence massive)
			bell_center_y = top_y + 5
			var art_l: PackedStringArray = PackedStringArray([
				"   .---.   ",
				"  / ::: \\  ",
				" / ::#:: \\ ",
				" | ::#:: | ",
				"/==:::::==\\",
				"`===(O)==='"
			])
			for ry: int in range(art_l.size()):
				var line: String = art_l[ry]
				for rx: int in range(line.length()):
					var ch: String = line.substr(rx, 1)
					if ch == " ":
						continue
					var col: Color
					if ch == "O" or ch == "=":
						col = bell_lit * 1.18
					elif ch == "#" or ch == ":":
						col = bell_base
					else:
						col = bell_lit
					canvas.put_str_char(bx - 5 + rx, top_y + 2 + ry, ch, col)
		_:
			# Cloche moyenne bien équilibrée (5 cols x 4 lignes sur potence intermédiaire)
			bell_center_y = top_y + 3
			var art_m: PackedStringArray = PackedStringArray([
				" .-. ",
				"/ : \\",
				"| : |",
				"==o=="
			])
			for ry: int in range(art_m.size()):
				var line: String = art_m[ry]
				for rx: int in range(line.length()):
					var ch: String = line.substr(rx, 1)
					if ch == " ":
						continue
					var col: Color = bell_lit * 1.16 if (ch == "o" or ch == "=") else (bell_base if ch == ":" else bell_lit)
					canvas.put_str_char(bx - 2 + rx, top_y + 2 + ry, ch, col)

	# Ondes sonores concentriques Pure-ASCII ( ( ) / (( )) ) partant hors du bord de la cloche
	var min_rad: float = float(bell_half_w) + 1.8
	for w: Dictionary in _waves:
		var age: float = w["age"] as float
		if age < 0.0:
			continue
		var frac: float = clampf(age / (w["life"] as float), 0.0, 1.0)
		var rad: int = maxi(bell_half_w + 2, int(round(lerpf(min_rad, w["max_r"] as float, frac))))
		var wcol: Color = (w["color"] as Color) * ((1.0 - frac) * (0.90 if not (w["dull"] as bool) else 0.72))
		var left_ch: String = "(" if frac < 0.65 else "."
		var right_ch: String = ")" if frac < 0.65 else "."
		canvas.put_str_char(cx - rad, bell_center_y, left_ch, wcol)
		canvas.put_str_char(cx + rad, bell_center_y, right_ch, wcol)
		if rad >= bell_half_w + 3 and frac < 0.78:
			canvas.put_str_char(cx - rad + 1, bell_center_y - 1, "/" if not (w["dull"] as bool) else ".", wcol * 0.85)
			canvas.put_str_char(cx + rad - 1, bell_center_y - 1, "\\" if not (w["dull"] as bool) else ".", wcol * 0.85)
			canvas.put_str_char(cx - rad + 1, bell_center_y + 1, "\\" if not (w["dull"] as bool) else ".", wcol * 0.85)
			canvas.put_str_char(cx + rad - 1, bell_center_y + 1, "/" if not (w["dull"] as bool) else ".", wcol * 0.85)
