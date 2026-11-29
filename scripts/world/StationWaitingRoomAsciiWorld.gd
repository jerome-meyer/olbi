extends Node2D

## Intérieur Biome 6 : La Salle d'Attente de la Gare du Col en Pure-ASCII TrueColor (zéro HUD).
## Bancs en bois, guichet fermé, valises abandonnées, poêle presque éteint, tableau des départs
## (06:15 — VALLEE -> SUD — EN ATTENTE), horloge murale bloquée sur 23:42, dernier Écho
## (seen_station_echo) et 2 objets inspectables [E] : station_board & station_last_note (accordé H/F).

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 122.0)
const BOARD_WORLD_POS: Vector2 = Vector2(0.0, -92.0)
const BOOTH_WORLD_POS: Vector2 = Vector2(-170.0, -76.0)
const CLOCK_WORLD_POS: Vector2 = Vector2(174.0, -96.0)
const STOVE_WORLD_POS: Vector2 = Vector2(184.0, -24.0)
const BENCH_LEFT_POS: Vector2 = Vector2(-128.0, 18.0)
const BENCH_RIGHT_POS: Vector2 = Vector2(126.0, 20.0)
const SUITCASES_POS: Vector2 = Vector2(-132.0, 68.0)
const LAST_NOTE_POS: Vector2 = Vector2(96.0, 92.0)
const ECHO_START_POS: Vector2 = Vector2(-12.0, -24.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 168.0)

const BOARD_CLUE_ID: String = "station_board"
const LAST_NOTE_CLUE_ID: String = "station_last_note"
const STATION_ECHO_FLAG: String = "seen_station_echo"

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _station_echo: EchoSilhouette = null
var _echo_walk_t: float = 0.0
var _dust_motes: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.15


func _ready() -> void:
	GameState.set_current_zone("station_waiting_room")

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = -380
		_camera.limit_right = 380
		_camera.limit_top = -245
		_camera.limit_bottom = 255
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.031, 0.031, 0.047, 1.0) # salle d'attente sombre & mélancolique
	_dialogue_box.set_theme_mode("cold")

	_build_colliders_and_interactables()
	_init_dust_motes()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")
	_enter_thought_pending = not GameState.has_seen_thought("station_waiting_room_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("station_waiting_room_enter"):
				_thought_overlay.show_thought(
					"« Les valises sont encore là, alignées devant le guichet… Comme si le train allait entrer en gare. »",
					4.8
				)

	_update_echo_and_dust(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -112.0), "size": Vector2(540.0, 32.0)},
		{"pos": Vector2(-258.0, 10.0), "size": Vector2(36.0, 276.0)},
		{"pos": Vector2(258.0, 10.0), "size": Vector2(36.0, 276.0)},
		{"pos": Vector2(-156.0, 134.0), "size": Vector2(216.0, 30.0)},
		{"pos": Vector2(156.0, 134.0), "size": Vector2(216.0, 30.0)},
		{"pos": Vector2(-58.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(58.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 212.0), "size": Vector2(138.0, 24.0)},
		{"pos": STOVE_WORLD_POS, "size": Vector2(46.0, 44.0)},
		{"pos": BENCH_LEFT_POS, "size": Vector2(118.0, 32.0)},
		{"pos": BENCH_RIGHT_POS, "size": Vector2(118.0, 32.0)},
		{"pos": SUITCASES_POS, "size": Vector2(68.0, 28.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Dernier Écho près du tableau des départs (flag seen_station_echo)
	_station_echo = EchoSilhouette.new()
	_station_echo.name = "StationFinalEcho"
	_station_echo.position = ECHO_START_POS
	_station_echo.echo_id = "station_final_echo"
	_station_echo.one_shot_flag = STATION_ECHO_FLAG
	_station_echo.facing_right = true
	_station_echo.trigger_radius = 250.0
	_station_echo.dissolve_radius = 105.0
	_station_echo.echo_triggered.connect(_on_station_echo_triggered)
	add_child(_station_echo)

	# Objet inspectable 1 : tableau des départs (station_board)
	var board_interact: Interactable = Interactable.new()
	board_interact.name = "DepartureBoardInteractable"
	board_interact.position = BOARD_WORLD_POS + Vector2(0.0, 40.0)
	board_interact.prompt_text = "[E]"
	board_interact.prompt_offset = Vector2(0.0, -76.0)
	board_interact.warm_theme = false
	board_interact.interaction_radius = 74.0
	board_interact.interacted.connect(_on_board_interacted)
	add_child(board_interact)

	# Objet inspectable 2 : dernière page du carnet (station_last_note, accordé homme/femme)
	var note_interact: Interactable = Interactable.new()
	note_interact.name = "LastNoteInteractable"
	note_interact.position = LAST_NOTE_POS
	note_interact.prompt_text = "[E]"
	note_interact.prompt_offset = Vector2(0.0, -52.0)
	note_interact.warm_theme = true
	note_interact.interaction_radius = 64.0
	note_interact.interacted.connect(_on_last_note_interacted)
	add_child(note_interact)

	# Portail de sortie ramenant exactement sur le quai de la Gare du Col
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitToPlatformPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E] Sortir"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = false
	exit_portal.interaction_radius = 58.0
	exit_portal.target_scene = "res://scenes/SummitStation.tscn"
	exit_portal.target_zone = "summit_station"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(-80.0, 222.0)
	exit_portal.fade_duration = 0.50
	add_child(exit_portal)


func _init_dust_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 681223
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96])
	for i: int in range(18):
		_dust_motes.append({
			"x": rng.randf_range(-225.0, 225.0),
			"y": rng.randf_range(-90.0, 118.0),
			"vy": -rng.randf_range(3.0, 7.5),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_echo_and_dust(dt: float) -> void:
	if _station_echo != null and not SceneManager.is_transitioning:
		_station_echo.update_echo(dt, _player.global_position)
		if _station_echo._state == "appearing":
			# Hésite un instant puis s'avance vers la porte du quai
			_echo_walk_t = minf(1.0, _echo_walk_t + dt * 0.28)
			if _echo_walk_t > 0.35:
				var move_frac: float = (_echo_walk_t - 0.35) / 0.65
				_station_echo.position = ECHO_START_POS + Vector2(move_frac * 24.0, move_frac * 58.0)

	for m: Dictionary in _dust_motes:
		var my: float = (m["y"] as float) + (m["vy"] as float) * dt
		var mx: float = (m["x"] as float) + sin(_sim_time * 0.7 + (m["phase"] as float)) * 4.5 * dt
		if my < -96.0:
			my = 118.0
		m["x"] = mx
		m["y"] = my


func _render_frame() -> void:
	_canvas.clear()

	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var player_pos: Vector2 = _player.visual_position
	var cam_center: Vector2 = _camera.get_screen_center_position() if _camera != null else player_pos
	var world_tl: Vector2 = cam_center - vp_size * 0.5

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var origin_cx: int = int(floor(world_tl.x / cw))
	var origin_cy: int = int(floor(world_tl.y / ch_h))
	_canvas.subpixel_offset = Vector2(-(world_tl.x - float(origin_cx) * cw), -(world_tl.y - float(origin_cy) * ch_h))

	var s_flick: float = 0.72 + 0.12 * sin(_sim_time * 3.1)
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var s_gx: float = STOVE_WORLD_POS.x / cw
	var s_gy: float = STOVE_WORLD_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. SALLE D'ATTENTE : murs de planches, sol poussiéreux, guichet fermé, tableau des départs, horloge 23:42
	_draw_waiting_room_shell(origin_cx, origin_cy, s_gx, s_gy, s_flick, e_gx, e_gy, torch_x, torch_y, t_flick)
	_draw_ticket_booth(origin_cx, origin_cy)
	_draw_departure_board(origin_cx, origin_cy)
	_draw_wall_clock_2342(origin_cx, origin_cy)

	# 2. Y-SORT : poêle presque éteint, bancs en bois, valises abandonnées, dernière page, Écho, joueur
	var entities: Array[Dictionary] = [
		{"y": STOVE_WORLD_POS.y, "type": 0},
		{"y": BENCH_LEFT_POS.y, "type": 1},
		{"y": BENCH_RIGHT_POS.y, "type": 2},
		{"y": SUITCASES_POS.y, "type": 3},
		{"y": LAST_NOTE_POS.y, "type": 4},
		{"y": player_pos.y, "type": 5}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 5:
			_canvas.mark_foreground = false
			if _station_echo != null:
				_station_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, s_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_dying_stove(origin_cx, origin_cy, s_flick)
			1:
				_draw_wooden_bench(BENCH_LEFT_POS, origin_cx, origin_cy)
			2:
				_draw_wooden_bench(BENCH_RIGHT_POS, origin_cx, origin_cy)
			3:
				_draw_abandoned_suitcases(origin_cx, origin_cy)
			4:
				_draw_last_note_page(origin_cx, origin_cy)
	_canvas.mark_foreground = false

	# 3. POUSSIÈRE CALME EN SUSPENSION
	for m: Dictionary in _dust_motes:
		var sx: float = (m["x"] as float) - world_tl.x
		var sy: float = (m["y"] as float) - world_tl.y
		var shimmer: float = 0.45 + 0.55 * sin(_sim_time * 1.3 + (m["phase"] as float))
		var col: Color = Color(0.46, 0.52, 0.68, 0.65 * shimmer)
		_canvas.put_floating_char(sx, sy, m["code"] as int, col, false, false)


func _draw_waiting_room_shell(
	origin_cx: int,
	origin_cy: int,
	s_gx: float,
	s_gy: float,
	s_flick: float,
	e_gx: float,
	e_gy: float,
	t_gx: float,
	t_gy: float,
	t_flick: float
) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows

	var wall_lo: Color = Color(0.14, 0.16, 0.24, 1.0)
	var wall_hi: Color = Color(0.28, 0.30, 0.40, 1.0)
	var floor_lo: Color = Color(0.13, 0.15, 0.22, 1.0)
	var floor_hi: Color = Color(0.22, 0.25, 0.34, 1.0)
	var amber_lo: Color = Color(0.84, 0.48, 0.20, 1.0)
	var amber_hi: Color = Color(1.02, 0.78, 0.42, 1.0)
	var exit_cold: Color = Color(0.56, 0.74, 0.96, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var in_room: bool = absf(world_x) <= 248.0 and world_y >= -108.0 and world_y <= 128.0
			var in_tunnel: bool = absf(world_x) <= 50.0 and world_y > 128.0 and world_y <= 204.0
			var in_wall: bool = (
				(absf(world_x) > 248.0 and absf(world_x) <= 278.0 and world_y >= -134.0 and world_y <= 156.0)
				or (absf(world_x) <= 278.0 and world_y >= -134.0 and world_y < -108.0)
				or (absf(world_x) <= 278.0 and world_y > 128.0 and world_y <= 156.0 and not in_tunnel)
				or (absf(world_x) > 50.0 and absf(world_x) <= 78.0 and world_y > 128.0 and world_y <= 212.0)
			)
			if not in_room and not in_tunnel and not in_wall:
				continue

			var ds2: float = ((float(wx) - s_gx) / 22.0) ** 2 + ((float(wy) - s_gy) / 12.0) ** 2
			var glow_s: float = exp(-ds2 * 1.4) * s_flick * 0.45 if ds2 < 2.2 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 24.0) ** 2 + ((float(wy) - t_gy) / 13.0) ** 2
			var glow_t: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 11.0) ** 2 + ((float(wy) - e_gy) / 6.0) ** 2
			var cold_e: float = exp(-de2 * 1.4) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(glow_s, glow_t * 0.78), 0.0, 0.88)

			var code: int = 32
			var col: Color
			if in_wall:
				code = 35 if (hval % 3 == 0) else (61 if (hval % 3 == 1) else 124)
				col = wall_lo.lerp(wall_hi, clampf(0.28 + warm * 0.70, 0.0, 1.0))
			else:
				if ((wy % 4) == 0) and hval < 52:
					code = 45
					col = floor_lo
				elif hval < 36:
					code = 46 if hval < 24 else 44
					col = floor_lo.lerp(floor_hi, 0.5)
				else:
					continue

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.62)
				if cold_e > 0.05:
					col = col.lerp(exit_cold, cold_e * 0.72)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Seuil froid vers le quai
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	_canvas.put_str_char(ex_c - 2, ey_c + 1, ".", Color(0.56, 0.74, 0.96, 1.0))
	_canvas.put_str_char(ex_c, ey_c + 1, "~", Color(0.78, 0.88, 1.0, 1.0))
	_canvas.put_str_char(ex_c + 2, ey_c + 1, "*", Color(0.72, 0.86, 1.0, 1.0))


func _draw_ticket_booth(origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(BOOTH_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(BOOTH_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var wood: Color = Color(0.36, 0.34, 0.44, 1.0)
	var bars: Color = Color(0.52, 0.56, 0.68, 1.0)
	var art: PackedStringArray = PackedStringArray([
		".-------------.",
		"|  GUICHET    |",
		"| ||||||||||| |",
		"|___[FERME]___|"
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				_canvas.clear_cell(cx - 7 + rx, cy - 2 + ry)
			else:
				_canvas.put_str_char(cx - 7 + rx, cy - 2 + ry, ch, bars if (ry == 2 or ry == 1) else wood)


func _draw_departure_board(origin_cx: int, origin_cy: int) -> void:
	# Tableau des départs affichant 06:15 — VALLEE -> SUD — EN ATTENTE
	var cx: int = int(round(BOARD_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(BOARD_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var frame: Color = Color(0.42, 0.46, 0.60, 1.0)
	var txt: Color = Color(0.96, 0.84, 0.52, 1.0)
	var sub: Color = Color(0.72, 0.80, 0.94, 1.0)
	var art: PackedStringArray = PackedStringArray([
		".------------------------------------.",
		"| 06:15 - VALLEE -> SUD - EN ATTENTE |",
		"`------------------------------------'"
	])
	var x0: int = cx - art[0].length() / 2
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				_canvas.clear_cell(x0 + rx, cy - 1 + ry)
			else:
				var col: Color = frame if (ry != 1 or rx == 0 or rx == art[ry].length() - 1) else (txt if rx <= 7 or rx >= 26 else sub)
				_canvas.put_str_char(x0 + rx, cy - 1 + ry, ch, col)


func _draw_wall_clock_2342(origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(CLOCK_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(CLOCK_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var frame: Color = Color(0.46, 0.42, 0.48, 1.0)
	var face: Color = Color(1.06, 0.88, 0.52, 1.0)
	var art: PackedStringArray = PackedStringArray([
		".-------.",
		"| 23:42 |",
		"`-------'"
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				_canvas.clear_cell(cx - 4 + rx, cy - 1 + ry)
			else:
				_canvas.put_str_char(cx - 4 + rx, cy - 1 + ry, ch, face if (ry == 1 and rx >= 2 and rx <= 6) else frame)


func _draw_dying_stove(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	var cx: int = int(round(STOVE_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(STOVE_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var iron: Color = Color(0.30, 0.32, 0.40, 1.0)
	var ember: Color = Color(0.95, 0.42, 0.16, 1.0) * s_flick
	var art: PackedStringArray = PackedStringArray([
		"  ||  ",
		" .==. ",
		" |.*| ",
		" |__| "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 3 + rx, base_y - 3 + ry, ch, ember if (ch == "*" or ch == ".") else iron)


func _draw_wooden_bench(pos: Vector2, origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var wood: Color = Color(0.42, 0.34, 0.30, 1.0)
	var art: PackedStringArray = PackedStringArray([
		" .=============. ",
		" |=============| ",
		"  ||         ||  "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 8 + rx, base_y - 2 + ry, ch, wood)


func _draw_abandoned_suitcases(origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(SUITCASES_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SUITCASES_POS.y / _canvas.cell_h)) - origin_cy
	var leather: Color = Color(0.48, 0.34, 0.28, 1.0)
	var clasp: Color = Color(0.76, 0.66, 0.42, 1.0)
	var art: PackedStringArray = PackedStringArray([
		"  .-.     .-.  ",
		" [===]   [=o=] ",
		" `---'   `---' "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 7 + rx, base_y - 2 + ry, ch, clasp if ch == "o" else leather)


func _draw_last_note_page(origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(LAST_NOTE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(LAST_NOTE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(LAST_NOTE_CLUE_ID)
	var pulse: float = 0.92 if found else (1.0 + 0.12 * sin(_sim_time * 2.6))
	var paper: Color = Color(0.82, 0.80, 0.70, 1.0) if found else (Color(1.18, 1.10, 0.86, 1.0) * pulse)
	var pebble: Color = Color(0.46, 0.50, 0.60, 1.0)
	var art: PackedStringArray = PackedStringArray([
		" (o).---. ",
		" |~---~.| ",
		" `------' "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 5 + rx, base_y - 2 + ry, ch, pebble if (ry == 0 and rx <= 3) else paper)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	s_flick: float
) -> void:
	var pair: Array = WinterfallSprites.get_walker_frame(_player.facing_right, _player.is_moving, _player.walk_frame_idx, GameState.player_gender)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_walker_palette(GameState.player_gender)

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var screen_x0: float = (p_pos.x - world_tl.x) - float(sw) * cw * 0.5
	var screen_y0: float = (p_pos.y - world_tl.y) - float(sh - 1) * ch_h
	var p_gx: float = p_pos.x / cw

	var flame_pair: Array = WinterfallSprites.TORCH_FLAME_GLYPHS[int(_sim_time * 11.0) % WinterfallSprites.TORCH_FLAME_GLYPHS.size()] as Array
	var tdir: float = 1.0 if _player.facing_right else -1.0
	var torch_amber: Color = Color(1.0, 0.718, 0.012, 1.0)
	var torch_orange: Color = Color(0.984, 0.522, 0.0, 1.0)

	_canvas.emit_floating_sprite_halo(screen_x0, screen_y0, art, mask, "FT")

	for ry: int in range(sh):
		var py: float = screen_y0 + float(ry) * ch_h
		var wy_p: float = (p_pos.y - float(sh - 1 - ry) * ch_h) / ch_h
		var line: String = art[ry]
		var mline: String = mask[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var zone: String = mline.substr(rx, 1)
			var px: float = screen_x0 + float(rx) * cw
			if ch == " ":
				if zone == "I":
					_canvas.put_floating_char(px, py, 32, _canvas.get_effective_bg_color(), true, true)
				continue
			var col: Color
			if zone == "F":
				ch = flame_pair[0] as String if ry == 0 else flame_pair[1] as String
				col = torch_orange.lerp(torch_amber, 0.6) * 1.32
				_canvas.put_floating_str_char(px, py, ch, col, true, false)
				continue
			elif zone == "K":
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.28 * t_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.18 * s_flick + falloff * facing_torch * 0.52, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_station_echo_triggered(_echo_id: String) -> void:
	_echo_walk_t = 0.0
	if _thought_overlay != null:
		_thought_overlay.show_thought(
			"« ...juste une nuit de plus... personne ne doit partir... »",
			4.8
		)


func _on_board_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(BOARD_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(BOARD_CLUE_ID),
		GameState.get_dialogue_tag(BOARD_CLUE_ID, is_new)
	)


func _on_last_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(LAST_NOTE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(LAST_NOTE_CLUE_ID),
		GameState.get_dialogue_tag(LAST_NOTE_CLUE_ID, is_new)
	)
