extends Node2D

## Intérieur visitable : Le Wagon de Voyageurs (Voie de Triage, 23h42) en Pure-ASCII TrueColor (zéro HUD).
## Cohérence temporelle stricte : à 23h42 le wagon est totalement vide de voyageurs (tout le monde est
## encore au repas de Noël dans le Hameau ; le départ n'est qu'à 06h15 le 24 décembre).
## Décor : couloir central boisé, banquettes en vis-à-vis, fenêtres givrées donnant sur la nuit enneigée
## (zéro miroir intact), porte-bagages chargés, petite lampe de plafond qui vacille doucement,
## tablette de contrôle du chef de train & 4 éléments interactifs [E] / [A] + discret Écho.

const INTERIOR_SPAWN: Vector2 = Vector2(-240.0, 12.0)
const EXIT_WORLD_POS: Vector2 = Vector2(-304.0, 12.0)

const ROOM_HALF_W: float = 336.0
const ROOM_TOP_Y: float = -96.0
const ROOM_BOT_Y: float = 96.0

const CEILING_LAMP_POS: Vector2 = Vector2(-10.0, -108.0)
const WINDOW_XS: Array[float] = [-210.0, -68.0, 74.0, 204.0]

const LUGGAGE_POS: Vector2 = Vector2(-132.0, -48.0)
const TICKETS_POS: Vector2 = Vector2(54.0, 56.0)
const CONDUCTOR_DESK_POS: Vector2 = Vector2(276.0, -14.0)
const MEMORY_WINDOW_POS: Vector2 = Vector2(204.0, -92.0)
const ECHO_POS: Vector2 = Vector2(118.0, 4.0)

const NORTH_BENCH_POSITIONS: Array[Vector2] = [
	Vector2(-196.0, -56.0),
	Vector2(-48.0, -56.0),
	Vector2(98.0, -56.0)
]
const SOUTH_BENCH_POSITIONS: Array[Vector2] = [
	Vector2(-196.0, 62.0),
	Vector2(-48.0, 62.0),
	Vector2(98.0, 62.0)
]

const LUGGAGE_CLUE_ID: String = "train_luggage"
const TICKETS_CLUE_ID: String = "train_tickets"
const CONDUCTOR_CLUE_ID: String = "train_conductor_log"
const WINDOW_MEMORY_ID: String = "train_window_memory"
const CAR_ECHO_FLAG: String = "seen_train_car_echo"

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _car_echo: EchoSilhouette = null
var _dust_motes: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.15


func _ready() -> void:
	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false
	_player.facing_right = true
	GameState.set_current_zone("train_car_interior")

	if _camera != null:
		_camera.limit_left = -450
		_camera.limit_right = 450
		_camera.limit_top = -240
		_camera.limit_bottom = 240
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.043, 0.027, 0.020, 1.0) # #0b0705 boiserie nocturne feutrée
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_dust_motes()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("train_car_interior_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("train_car_interior_enter"):
				_thought_overlay.show_thought(
					"« Le wagon est vide et déjà prêt pour le matin... Il n'est encore que 23h42. »",
					4.8
				)

	_update_echo_and_dust(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.name = "TrainCarWalls"
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		# Parois du wagon (Nord, Sud, Est, Ouest avec vestibule)
		{"pos": Vector2(0.0, ROOM_TOP_Y - 12.0), "size": Vector2(ROOM_HALF_W * 2.0 + 48.0, 28.0)},
		{"pos": Vector2(0.0, ROOM_BOT_Y + 12.0), "size": Vector2(ROOM_HALF_W * 2.0 + 48.0, 28.0)},
		{"pos": Vector2(ROOM_HALF_W + 14.0, 0.0), "size": Vector2(28.0, 232.0)},
		{"pos": Vector2(-ROOM_HALF_W - 14.0, 0.0), "size": Vector2(28.0, 232.0)},
		# Tablette de contrôle du Chef de Train au fond Est
		{"pos": CONDUCTOR_DESK_POS + Vector2(12.0, 0.0), "size": Vector2(64.0, 44.0)}
	]
	# Collisions des banquettes en vis-à-vis (laissent un couloir central large et fluide)
	for nb: Vector2 in NORTH_BENCH_POSITIONS:
		segments.append({"pos": nb + Vector2(0.0, -10.0), "size": Vector2(96.0, 26.0)})
	for sb: Vector2 in SOUTH_BENCH_POSITIONS:
		segments.append({"pos": sb + Vector2(0.0, 10.0), "size": Vector2(96.0, 26.0)})

	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# 1. Écho mélancolique discret dans le couloir vide (flag seen_train_car_echo)
	_car_echo = EchoSilhouette.new()
	_car_echo.name = "TrainCarEcho"
	_car_echo.position = ECHO_POS
	_car_echo.echo_id = "train_car_echo"
	_car_echo.one_shot_flag = CAR_ECHO_FLAG
	_car_echo.facing_right = true
	_car_echo.trigger_radius = 230.0
	_car_echo.dissolve_radius = 96.0
	_car_echo.echo_triggered.connect(_on_car_echo_triggered)
	add_child(_car_echo)

	# 2. Bagages étiquetés & cadeaux ficelés (train_luggage)
	var luggage_interact: Interactable = Interactable.new()
	luggage_interact.name = "LuggageInteractable"
	luggage_interact.position = LUGGAGE_POS + Vector2(0.0, 22.0)
	luggage_interact.prompt_text = "[E]"
	luggage_interact.prompt_offset = Vector2(0.0, -86.0)
	luggage_interact.warm_theme = true
	luggage_interact.interaction_radius = 68.0
	luggage_interact.interacted.connect(_on_luggage_interacted)
	add_child(luggage_interact)

	# 3. Billets de train posés sur une banquette réservée (train_tickets)
	var tickets_interact: Interactable = Interactable.new()
	tickets_interact.name = "TicketsInteractable"
	tickets_interact.position = TICKETS_POS + Vector2(0.0, -18.0)
	tickets_interact.prompt_text = "[E]"
	tickets_interact.prompt_offset = Vector2(0.0, -64.0)
	tickets_interact.warm_theme = true
	tickets_interact.interaction_radius = 66.0
	tickets_interact.interacted.connect(_on_tickets_interacted)
	add_child(tickets_interact)

	# 4. La Feuille de Service du Chef de Train sur la tablette de contrôle (train_conductor_log)
	var log_interact: Interactable = Interactable.new()
	log_interact.name = "ConductorLogInteractable"
	log_interact.position = CONDUCTOR_DESK_POS + Vector2(-24.0, 12.0)
	log_interact.prompt_text = "[E]"
	log_interact.prompt_offset = Vector2(18.0, -82.0)
	log_interact.warm_theme = true
	log_interact.interaction_radius = 74.0
	log_interact.interacted.connect(_on_conductor_log_interacted)
	add_child(log_interact)

	# 5. Fenêtre givrée ouvrant sur la nuit enneigée vers le Col (train_window_memory, accordé H/F)
	var win_interact: Interactable = Interactable.new()
	win_interact.name = "WindowMemoryInteractable"
	win_interact.position = Vector2(MEMORY_WINDOW_POS.x, ROOM_TOP_Y + 32.0)
	win_interact.prompt_text = "[E]"
	win_interact.prompt_offset = Vector2(0.0, -96.0)
	win_interact.warm_theme = false
	win_interact.interaction_radius = 60.0
	win_interact.interacted.connect(_on_window_memory_interacted)
	add_child(win_interact)

	# 6. Porte de sortie vers la voie de triage (ViaductApproach.tscn)
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitToViaductPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E] Descendre"
	exit_portal.prompt_offset = Vector2(12.0, -78.0)
	exit_portal.warm_theme = false
	exit_portal.interaction_radius = 64.0
	exit_portal.target_scene = "res://scenes/ViaductApproach.tscn"
	exit_portal.target_zone = "viaduct_approach"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(1240.0, 274.0)
	exit_portal.fade_duration = 0.50
	add_child(exit_portal)


func _init_dust_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6152342
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96])
	for i: int in range(16):
		_dust_motes.append({
			"x": rng.randf_range(-290.0, 290.0),
			"y": rng.randf_range(-78.0, 78.0),
			"vy": -rng.randf_range(2.5, 6.0),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_echo_and_dust(dt: float) -> void:
	if _car_echo != null and not SceneManager.is_transitioning:
		_car_echo.update_echo(dt, _player.global_position)

	for m: Dictionary in _dust_motes:
		var my: float = (m["y"] as float) + (m["vy"] as float) * dt
		var mx: float = (m["x"] as float) + sin(_sim_time * 0.8 + (m["phase"] as float)) * 4.0 * dt
		if my < -84.0:
			my = 84.0
		m["x"] = mx
		m["y"] = my


func _ceiling_lamp_flicker() -> float:
	# Petite lampe de plafond qui vacille doucement dans le wagon vide
	var slow_wave: float = 0.86 + 0.08 * sin(_sim_time * 2.7) + 0.05 * cos(_sim_time * 6.3 + 0.4)
	var dip: float = 0.14 if fmod(_sim_time, 6.4) > 6.18 else 0.0
	return clampf(slow_wave - dip, 0.58, 1.04)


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

	var lamp_flick: float = _ceiling_lamp_flicker()
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var l_gx: float = CEILING_LAMP_POS.x / cw
	var l_gy: float = 0.0
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. COQUE DU WAGON, COULOIR CENTRAL, FENÊTRES GIVRÉES, PORTE-BAGAGES & LAMPE DE PLAFOND
	_draw_carriage_shell(origin_cx, origin_cy, l_gx, l_gy, lamp_flick, e_gx, e_gy, torch_x, torch_y, t_flick)
	for wx: float in WINDOW_XS:
		_draw_carriage_frosted_window(wx, origin_cx, origin_cy)
	_draw_overhead_luggage_racks(origin_cx, origin_cy, lamp_flick)
	_draw_ceiling_lamp(origin_cx, origin_cy, lamp_flick)

	# 2. Y-SORT : banquettes nord/sud, bagages & cadeaux, billets, tablette chef de train, Écho, joueur
	var entities: Array[Dictionary] = [
		{"y": LUGGAGE_POS.y + 4.0, "type": 2},
		{"y": TICKETS_POS.y + 6.0, "type": 3},
		{"y": CONDUCTOR_DESK_POS.y, "type": 4},
		{"y": player_pos.y, "type": 5}
	]
	for i: int in range(NORTH_BENCH_POSITIONS.size()):
		entities.append({"y": NORTH_BENCH_POSITIONS[i].y, "type": 0, "idx": i})
	for i: int in range(SOUTH_BENCH_POSITIONS.size()):
		entities.append({"y": SOUTH_BENCH_POSITIONS[i].y, "type": 1, "idx": i})

	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 5:
			_canvas.mark_foreground = false
			if _car_echo != null:
				_car_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, lamp_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_carriage_bench(NORTH_BENCH_POSITIONS[ent["idx"] as int], true, origin_cx, origin_cy, lamp_flick)
			1:
				_draw_carriage_bench(SOUTH_BENCH_POSITIONS[ent["idx"] as int], false, origin_cx, origin_cy, lamp_flick)
			2:
				_draw_tagged_luggage_and_gifts(origin_cx, origin_cy, lamp_flick)
			3:
				_draw_reserved_tickets(origin_cx, origin_cy)
			4:
				_draw_conductor_desk(origin_cx, origin_cy, lamp_flick)
	_canvas.mark_foreground = false

	# 3. POUSSIÈRE CALME EN SUSPENSION DANS LA LUEUR DE LA LAMPE
	for m: Dictionary in _dust_motes:
		var sx: float = (m["x"] as float) - world_tl.x
		var sy: float = (m["y"] as float) - world_tl.y
		var shimmer: float = 0.45 + 0.55 * sin(_sim_time * 1.4 + (m["phase"] as float))
		var col: Color = Color(0.74, 0.64, 0.48, 0.60 * shimmer * lamp_flick)
		_canvas.put_floating_char(sx, sy, m["code"] as int, col, false, false)


func _draw_carriage_shell(
	origin_cx: int,
	origin_cy: int,
	l_gx: float,
	l_gy: float,
	lamp_flick: float,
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

	var wall_lo: Color = Color(0.22, 0.14, 0.10, 1.0)
	var wall_hi: Color = Color(0.46, 0.30, 0.18, 1.0)
	var floor_wood: Color = Color(0.26, 0.17, 0.12, 1.0)
	var runner_col: Color = Color(0.44, 0.18, 0.16, 1.0)
	var amber_lo: Color = Color(0.92, 0.56, 0.22, 1.0)
	var amber_hi: Color = Color(1.04, 0.84, 0.44, 1.0)
	var cold_door: Color = Color(0.56, 0.76, 0.98, 1.0)

	var min_x: float = -ROOM_HALF_W - 22.0
	var max_x: float = ROOM_HALF_W + 22.0
	var min_y: float = ROOM_TOP_Y - 96.0
	var max_y: float = ROOM_BOT_Y + 26.0

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		if world_y < min_y or world_y > max_y:
			continue
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			if world_x < min_x or world_x > max_x:
				continue

			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255
			var dl2: float = ((float(wx) - l_gx) / 34.0) ** 2 + ((float(wy) - l_gy) / 14.0) ** 2
			var lamp_g: float = exp(-dl2 * 1.15) * lamp_flick * 0.65 if dl2 < 3.0 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var torch_g: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 11.0) ** 2 + ((float(wy) - e_gy) / 7.0) ** 2
			var cold_e: float = exp(-de2 * 1.45) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(lamp_g, torch_g * 0.80), 0.0, 0.92)

			var is_back_wall: bool = world_y < ROOM_TOP_Y
			var is_bot_wall: bool = world_y >= ROOM_BOT_Y
			var is_side_wall: bool = absf(world_x) >= ROOM_HALF_W

			var code: int = 32
			var col: Color
			if is_back_wall:
				if world_y < min_y + 18.0:
					code = 61 # = plafond boisé
				elif absf(world_y - (ROOM_TOP_Y - 12.0)) < 10.0:
					code = 95 # _ lambris bas
				else:
					code = 124 if (posmod(wx, 8) == 0) else (45 if ((wy & 1) == 0) else 32)
				col = wall_lo.lerp(wall_hi, clampf(0.26 + warm * 0.72, 0.0, 1.0))
			elif is_side_wall or is_bot_wall:
				code = 124 if is_side_wall else 61
				col = wall_lo.lerp(wall_hi, clampf(0.24 + warm * 0.68, 0.0, 1.0))
			else:
				# Couloir central avec tapis usé bordeaux (y ∈ [-26, 26]) et plancher bois sous les banquettes
				var on_runner: bool = absf(world_y) <= 26.0 and world_x > -288.0 and world_x < 252.0
				if on_runner:
					if absf(absf(world_y) - 24.0) < ch_h * 0.6:
						code = 45
						col = runner_col.lerp(amber_lo, 0.22)
					elif hval < 42:
						code = 58 if hval < 22 else 46
						col = runner_col
					else:
						continue
				else:
					if ((wy % 3) == 0) and hval < 46:
						code = 45
						col = floor_wood
					elif hval < 26:
						code = 46
						col = floor_wood
					else:
						continue

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.66)
				if cold_e > 0.05:
					col = col.lerp(cold_door, cold_e * 0.72)

			if code != 32:
				var di: int = row_dst + x
				_canvas.chars[di] = code
				_canvas.fg[di] = col

	# Portière coulissante de sortie au bout Ouest (lueur froide du givre dehors)
	var ex_c: int = int(round((EXIT_WORLD_POS.x - 18.0) / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	for dy: int in range(-2, 3):
		_canvas.put_str_char(ex_c, ey_c + dy, "|" if absi(dy) == 2 else "~", Color(0.62, 0.80, 1.0, 1.0))
	_canvas.put_str_char(ex_c + 1, ey_c, "*", Color(0.78, 0.90, 1.0, 1.0))


func _draw_carriage_frosted_window(world_x: float, origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(world_x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round((ROOM_TOP_Y - 12.0) / _canvas.cell_h)) - origin_cy

	var frame_col: Color = Color(0.48, 0.34, 0.22, 1.0)
	var frost_hi: Color = Color(0.82, 0.90, 1.0, 1.0)
	var frost_lo: Color = Color(0.44, 0.60, 0.82, 1.0)
	var snow_out: Color = Color(0.92, 0.97, 1.0, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		".---------.",
		"|~* : : *~|",
		"| : . . : |",
		"|~* . . *~|",
		"'---------'"
	])
	var x0: int = cx - 5
	var y0: int = base_y - 4
	var snow_step: int = int(_sim_time * 3.0 + absf(world_x) * 0.05)
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			var is_frame: bool = (ry == 0 or ry == 4 or rx == 0 or rx == 10)
			if is_frame:
				_canvas.put_str_char(px, py, ch, frame_col)
			elif ch == " ":
				if ((rx * 7 + ry + snow_step) % 11) == 0:
					_canvas.put_str_char(px, py, ".", snow_out)
				else:
					_canvas.clear_cell(px, py)
			else:
				_canvas.put_str_char(px, py, ch, frost_hi if (ch == "*" or ch == "~") else frost_lo)


func _draw_overhead_luggage_racks(origin_cx: int, origin_cy: int, lamp_flick: float) -> void:
	# Porte-bagages métalliques en hauteur chargés de valises et paquets cadeaux pour le départ de 06h15
	var brass: Color = Color(0.68, 0.56, 0.34, 1.0) * (0.85 + 0.15 * lamp_flick)
	var bag: Color = Color(0.54, 0.36, 0.24, 1.0)
	var gift: Color = Color(0.76, 0.32, 0.28, 1.0)
	var ribbon: Color = Color(0.98, 0.84, 0.44, 1.0)

	var rack_xs: PackedFloat32Array = PackedFloat32Array([-155.0, 20.0, 155.0])
	var rack_y: int = int(round((ROOM_TOP_Y - 72.0) / _canvas.cell_h)) - origin_cy
	for rx_w: float in rack_xs:
		var cx: int = int(round(rx_w / _canvas.cell_w)) - origin_cx
		var art: PackedStringArray = PackedStringArray([
			"  [===] [+] [===]  ",
			"|=================|"
		])
		var x0: int = cx - art[0].length() / 2
		for ry: int in range(art.size()):
			for rx: int in range(art[ry].length()):
				var ch: String = art[ry].substr(rx, 1)
				if ch == " ":
					continue
				var col: Color = brass
				if ry == 0:
					if ch == "+":
						col = ribbon
					elif rx >= 8 and rx <= 10:
						col = gift
					else:
						col = bag
				_canvas.put_str_char(x0 + rx, rack_y + ry, ch, col)


func _draw_ceiling_lamp(origin_cx: int, origin_cy: int, lamp_flick: float) -> void:
	var cx: int = int(round(CEILING_LAMP_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round((ROOM_TOP_Y - 82.0) / _canvas.cell_h)) - origin_cy
	var brass: Color = Color(0.68, 0.56, 0.34, 1.0)
	var glow: Color = Color(1.38, 1.04, 0.46, 1.0) * lamp_flick
	_canvas.put_str_char(cx, cy - 1, "|", brass)
	_canvas.put_str_char(cx - 2, cy, "(", brass)
	_canvas.put_str_char(cx - 1, cy, "-", brass)
	_canvas.put_str_char(cx, cy, "*", glow)
	_canvas.put_str_char(cx + 1, cy, "-", brass)
	_canvas.put_str_char(cx + 2, cy, ")", brass)


func _draw_carriage_bench(pos: Vector2, is_north: bool, origin_cx: int, origin_cy: int, lamp_flick: float) -> void:
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var wood: Color = Color(0.46, 0.30, 0.18, 1.0).lerp(Color(0.76, 0.50, 0.28, 1.0), 0.25 * lamp_flick)
	var cushion: Color = Color(0.56, 0.24, 0.22, 1.0)
	var art: PackedStringArray
	if is_north:
		art = PackedStringArray([
			".===========.",
			"|:::::::::::|",
			"`---=====---'"
		])
	else:
		art = PackedStringArray([
			".---=====---.",
			"|:::::::::::|",
			"`==========='"
		])
	var x0: int = cx - art[0].length() / 2
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(x0 + rx, base_y - 2 + ry, ch, cushion if ch == ":" else wood)


func _draw_tagged_luggage_and_gifts(origin_cx: int, origin_cy: int, lamp_flick: float) -> void:
	var cx: int = int(round(LUGGAGE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(LUGGAGE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(LUGGAGE_CLUE_ID)
	var pulse: float = 1.0 if found else (0.94 + 0.12 * sin(_sim_time * 2.6))

	var leather: Color = Color(0.56, 0.36, 0.24, 1.0).lerp(Color(0.84, 0.56, 0.32, 1.0), 0.24 * lamp_flick)
	var tag_col: Color = Color(0.86, 0.80, 0.66, 1.0) if found else (Color(1.22, 1.08, 0.78, 1.0) * pulse)
	var gift_col: Color = Color(0.78, 0.34, 0.30, 1.0)
	var ribbon_col: Color = Color(1.04, 0.86, 0.44, 1.0)

	var art: PackedStringArray = PackedStringArray([
		"  .-.    .+-.  ",
		" [=o=]  [|+|]  ",
		" `---'~ `---'  "
	])
	var x0: int = cx - art[0].length() / 2
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = leather
			if ch == "~" or ch == "o":
				col = tag_col
			elif ch == "+":
				col = ribbon_col
			elif rx >= 8:
				col = gift_col
			_canvas.put_str_char(x0 + rx, base_y - 2 + ry, ch, col)


func _draw_reserved_tickets(origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(TICKETS_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TICKETS_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(TICKETS_CLUE_ID)
	var pulse: float = 0.94 if found else (1.0 + 0.14 * sin(_sim_time * 2.8))
	var paper: Color = Color(0.84, 0.80, 0.68, 1.0) if found else (Color(1.24, 1.12, 0.80, 1.0) * pulse)
	var ink: Color = Color(0.62, 0.38, 0.24, 1.0)

	var art: PackedStringArray = PackedStringArray([
		" .-----. ",
		" |06:15| ",
		" `-----' "
	])
	var x0: int = cx - 4
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(x0 + rx, base_y - 2 + ry, ch, ink if (ry == 1 and rx >= 2 and rx <= 6) else paper)


func _draw_conductor_desk(origin_cx: int, origin_cy: int, lamp_flick: float) -> void:
	# Tablette de contrôle du chef de train : Feuille de Service + montre arrêtée à 23:42
	var cx: int = int(round(CONDUCTOR_DESK_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(CONDUCTOR_DESK_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(CONDUCTOR_CLUE_ID)
	var pulse: float = 0.96 if found else (1.0 + 0.14 * sin(_sim_time * 2.5))

	var wood: Color = Color(0.48, 0.32, 0.20, 1.0).lerp(Color(0.80, 0.54, 0.28, 1.0), 0.28 * lamp_flick)
	var page: Color = Color(0.88, 0.84, 0.72, 1.0) if found else (Color(1.28, 1.14, 0.82, 1.0) * pulse)
	var dial: Color = Color(1.06, 0.90, 0.54, 1.0)

	var art: PackedStringArray = PackedStringArray([
		" .--23:42--. ",
		" | .-----. | ",
		" | |~---~| | ",
		" |=========| ",
		"  |       |  "
	])
	var x0: int = cx - 6
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 2 and rx >= 2 and rx <= 10:
					_canvas.clear_cell(x0 + rx, base_y - 4 + ry)
				continue
			var col: Color = wood
			if ry == 0 and rx >= 4 and rx <= 8:
				col = dial
			elif (ry == 1 or ry == 2) and rx >= 3 and rx <= 9:
				col = page
			_canvas.put_str_char(x0 + rx, base_y - 4 + ry, ch, col)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	lamp_flick: float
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
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.22 * lamp_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


# =============================================================================
# INTERACTIONS [E] / [A] & ÉCHO DU WAGON
# =============================================================================
func _on_car_echo_triggered(_echo_id: String) -> void:
	if _thought_overlay != null:
		_thought_overlay.show_thought(
			"« ...tout est déjà chargé pour demain matin... ils ne se retourneront même pas... »",
			4.8
		)


func _on_luggage_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(LUGGAGE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(LUGGAGE_CLUE_ID),
		GameState.get_dialogue_tag(LUGGAGE_CLUE_ID, is_new)
	)


func _on_tickets_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(TICKETS_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(TICKETS_CLUE_ID),
		GameState.get_dialogue_tag(TICKETS_CLUE_ID, is_new)
	)


func _on_conductor_log_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(CONDUCTOR_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(CONDUCTOR_CLUE_ID),
		GameState.get_dialogue_tag(CONDUCTOR_CLUE_ID, is_new)
	)


func _on_window_memory_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(WINDOW_MEMORY_ID), "")
