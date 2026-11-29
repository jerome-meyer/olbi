class_name CrystalRelay
extends Interactable

## Composant réutilisable d'énigme harmonique : grand cristal interactif [E] basculant
## entre 3 accords visuels très lisibles (CYAN /|\, EMERAUDE <*>, AMBRE \*/*) avec
## persistance automatique dans GameState.flags (user://save.json) et pulse visuel.

enum CrystalState {
	CYAN = 0,
	EMERALD = 1,
	AMBER = 2
}

signal state_changed(relay_index: int, new_state: int)
signal harmonic_pinged(relay_index: int, current_state: int)

const STATE_COLORS: Dictionary = {
	CrystalState.CYAN: Color(0.220, 0.741, 0.973, 1.0),    # #38bdf8
	CrystalState.EMERALD: Color(0.204, 0.827, 0.600, 1.0), # #34d399
	CrystalState.AMBER: Color(0.961, 0.620, 0.043, 1.0)    # #f59e0b
}

@export var relay_index: int = 0
@export var roman_label: String = "I"
@export var state_flag_id: String = ""
@export var solved_flag_id: String = ""
@export var initial_state: int = CrystalState.CYAN

var current_state: int = CrystalState.CYAN
var pulse_timer: float = 0.0


func _ready() -> void:
	super._ready()
	if not state_flag_id.is_empty():
		var saved: Variant = GameState.get_flag(state_flag_id, initial_state)
		if saved is int or saved is float:
			current_state = clampi(int(saved), CrystalState.CYAN, CrystalState.AMBER)
		else:
			current_state = clampi(initial_state, CrystalState.CYAN, CrystalState.AMBER)
	else:
		current_state = clampi(initial_state, CrystalState.CYAN, CrystalState.AMBER)


func _process(delta: float) -> void:
	super._process(delta)
	if pulse_timer > 0.0:
		pulse_timer = maxf(0.0, pulse_timer - delta * 1.45)


func is_locked_solved() -> bool:
	return (not solved_flag_id.is_empty()) and GameState.has_flag(solved_flag_id)


func set_crystal_state(new_state: int, save_to_state: bool = true) -> void:
	current_state = posmod(new_state, 3)
	pulse_timer = 1.0
	if save_to_state and not state_flag_id.is_empty():
		GameState.set_flag(state_flag_id, current_state)


func get_state_sfx_name() -> String:
	match current_state:
		CrystalState.CYAN:
			return "sfx_crystal_cyan"
		CrystalState.EMERALD:
			return "sfx_crystal_emerald"
		_:
			return "sfx_crystal_amber"


func interact(player: Node) -> void:
	super.interact(player)
	if is_locked_solved():
		pulse_timer = 0.85
		AudioManager.play_sfx(get_state_sfx_name(), 0.015, -3.5)
		InputHelper.rumble_pulse()
		harmonic_pinged.emit(relay_index, current_state)
		return
	var next_state: int = (current_state + 1) % 3
	set_crystal_state(next_state, true)
	AudioManager.play_sfx(get_state_sfx_name(), 0.015, -2.5)
	InputHelper.rumble_pulse()
	state_changed.emit(relay_index, current_state)


func get_state_color() -> Color:
	return STATE_COLORS.get(current_state, STATE_COLORS[CrystalState.CYAN]) as Color


func get_state_tone_hz() -> float:
	match current_state:
		CrystalState.CYAN:
			return 523.25 # Do5 cristallin
		CrystalState.EMERALD:
			return 659.25 # Mi5 harmonique
		_:
			return 783.99 # Sol5 chaleureux


func draw_on_canvas(canvas: AsciiGridCanvas, origin_cx: int, origin_cy: int, sim_time: float) -> void:
	var cx: int = int(round(global_position.x / canvas.cell_w)) - origin_cx
	var base_y: int = int(round(global_position.y / canvas.cell_h)) - origin_cy
	if cx < -10 or cx > canvas.cols + 10:
		return

	var base_col: Color = get_state_color()
	var solved: bool = is_locked_solved()
	var breath: float = 0.86 + 0.14 * sin(sim_time * (2.6 if solved else 1.9) + float(relay_index) * 1.3)
	var boost: float = 1.0 + pulse_timer * 0.58 + (0.18 if solved else 0.0)
	var core_col: Color = base_col * (breath * boost * 1.24)
	var edge_col: Color = base_col.lerp(Color(0.92, 0.98, 1.0, 1.0), 0.32 + pulse_timer * 0.35) * (breath * boost)
	var dim_col: Color = base_col * 0.62
	var stone_col: Color = Color(0.24, 0.30, 0.40, 1.0).lerp(base_col, 0.24 + pulse_timer * 0.22)
	var label_col: Color = Color(0.76, 0.84, 0.94, 1.0).lerp(edge_col, 0.48)

	# Dégagement propre autour du cristal et du socle
	for gy: int in range(base_y - 6, base_y + 1):
		for gx: int in range(cx - 4, cx + 5):
			canvas.clear_cell(gx, gy)

	# Silhouette distincte par état : CYAN (/|\), EMERAUDE (<*>), AMBRE (\*/*)
	var crystal_art: PackedStringArray
	match current_state:
		CrystalState.CYAN:
			crystal_art = PackedStringArray([
				"    ^    ",
				"   /|\\   ",
				"  / | \\  ",
				"  |/|\\|  ",
				"   \\|/   "
			])
		CrystalState.EMERALD:
			crystal_art = PackedStringArray([
				"   .=.   ",
				"  /<*>\\  ",
				" << * >> ",
				"  \\<*>/  ",
				"   `-'   "
			])
		_:
			crystal_art = PackedStringArray([
				"  \\ | /  ",
				" -\\*/*-  ",
				"  \\*O*/  ",
				"  /*|*\\  ",
				"   \\|/   "
			])

	var y0: int = base_y - 6
	var x0: int = cx - 4
	for ry: int in range(crystal_art.size()):
		var line: String = crystal_art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var is_core: bool = (ch == "*" or ch == "O" or ch == "|" or ch == "^")
			var col: Color = edge_col if is_core else core_col
			canvas.put_str_char(x0 + rx, y0 + ry, ch, col)

	# Onde de pulse discrète lors d'un changement d'accord
	if pulse_timer > 0.12:
		var ring_r: int = 3 + int(round((1.0 - pulse_timer) * 3.0))
		var ring_col: Color = dim_col * (pulse_timer * 1.4)
		canvas.put_str_char(cx - ring_r, base_y - 4, "(" if pulse_timer > 0.45 else ".", ring_col)
		canvas.put_str_char(cx + ring_r, base_y - 4, ")" if pulse_timer > 0.45 else ".", ring_col)
		if pulse_timer > 0.35:
			canvas.put_str_char(cx, base_y - 7, ".", ring_col)

	# Socle de pierre gravé du chiffre romain discret (I, II, III)
	var pad_label: String = roman_label
	var left_pad: int = (5 - pad_label.length()) / 2
	var label_row: String = "["
	for i: int in range(left_pad):
		label_row += " "
	label_row += pad_label
	while label_row.length() < 6:
		label_row += " "
	label_row += "]"

	var sx0: int = cx - 3
	for rx: int in range(label_row.length()):
		var ch: String = label_row.substr(rx, 1)
		if ch == " ":
			canvas.clear_cell(sx0 + rx, base_y - 1)
		else:
			var is_roman: bool = (ch == "I" or ch == "V")
			canvas.put_str_char(sx0 + rx, base_y - 1, ch, label_col if is_roman else stone_col)

	var base_row: String = "/_____\\"
	for rx: int in range(base_row.length()):
		canvas.put_str_char(sx0 + rx, base_y, base_row.substr(rx, 1), stone_col)
