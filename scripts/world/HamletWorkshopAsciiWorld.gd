extends Node2D

## Intérieur Zone 2 : L'Ancien Atelier du Hameau en Pure-ASCII TrueColor.
## Ambiance chaleureuse et poussiéreuse : poêle en fonte, râtelier d'outils, établi avec plans
## du passage sous le Lac Miroir, registre d'atelier sur la piste du « Veilleur », horloge 23:42,
## fenêtre givrée opaque et premier Écho discret (EchoSilhouette) près du carreau.

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 128.0)
const STOVE_POS: Vector2 = Vector2(-176.0, -112.0)
const TOOL_RACK_POS: Vector2 = Vector2(-28.0, -116.0)
const CLOCK_POS: Vector2 = Vector2(68.0, -116.0)
const WINDOW_POS: Vector2 = Vector2(168.0, -116.0)
const WORKBENCH_POS: Vector2 = Vector2(-88.0, 16.0)
const LEDGER_BENCH_POS: Vector2 = Vector2(126.0, 26.0)
const ECHO_POS: Vector2 = Vector2(158.0, -64.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 174.0)

const PLANS_CLUE_ID: String = "workshop_plans"
const LEDGER_CLUE_ID: String = "workshop_ledger"
const TOOLS_DIALOGUE_ID: String = "workshop_tools"
const WINDOW_DIALOGUE_ID: String = "workshop_window"
const CLOCK_DIALOGUE_ID: String = "hamlet_clock"

const ROOM_HALF_W: float = 276.0
const ROOM_TOP_Y: float = -124.0
const ROOM_BOT_Y: float = 166.0

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0
var _stove_sparks: Array[Dictionary] = []
var _dust_motes: Array[Dictionary] = []
var _echo: EchoSilhouette = null
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.15


func _ready() -> void:
	_rng.randomize()

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false
	GameState.set_current_zone("hamlet_workshop")

	if _camera != null:
		_camera.limit_left = -410
		_camera.limit_right = 410
		_camera.limit_top = -260
		_camera.limit_bottom = 260
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.044, 0.028, 0.018, 1.0) # #0b0705 bois ancien & poussière tiède
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_echo_and_particles()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("hamlet_workshop_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("hamlet_workshop_enter"):
				_thought_overlay.show_thought(
					"« L'odeur du bois sec, de l'huile et du laiton froid… Tout semble posé là depuis hier soir. »",
					4.8
				)

	if _echo != null and not SceneManager.is_transitioning:
		_echo.update_echo(dt, _player.global_position)

	_update_particles(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, ROOM_TOP_Y - 12.0), "size": Vector2(ROOM_HALF_W * 2.0 + 48.0, 28.0)},
		{"pos": Vector2(-ROOM_HALF_W - 14.0, 22.0), "size": Vector2(28.0, 320.0)},
		{"pos": Vector2(ROOM_HALF_W + 14.0, 22.0), "size": Vector2(28.0, 320.0)},
		{"pos": Vector2(-166.0, ROOM_BOT_Y + 14.0), "size": Vector2(232.0, 28.0)},
		{"pos": Vector2(166.0, ROOM_BOT_Y + 14.0), "size": Vector2(232.0, 28.0)},
		{"pos": Vector2(0.0, ROOM_BOT_Y + 34.0), "size": Vector2(120.0, 24.0)},
		# Collision établi principal (plans & outils)
		{"pos": WORKBENCH_POS + Vector2(0.0, -8.0), "size": Vector2(138.0, 42.0)},
		# Collision table d'entretien (registre & pièces de lanterne)
		{"pos": LEDGER_BENCH_POS + Vector2(0.0, -8.0), "size": Vector2(84.0, 36.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Indice 1 : plans d'entretien sur l'établi (mentionne l'ancien passage sous le Lac Miroir au Sud)
	var plans_interact: Interactable = Interactable.new()
	plans_interact.name = "PlansInteractable"
	plans_interact.position = WORKBENCH_POS + Vector2(0.0, 14.0)
	plans_interact.prompt_text = "[E]"
	plans_interact.prompt_offset = Vector2(0.0, -78.0)
	plans_interact.warm_theme = true
	plans_interact.interaction_radius = 74.0
	plans_interact.interacted.connect(_on_plans_interacted)
	add_child(plans_interact)

	# Indice 2 : registre d'atelier & pièces de lanterne (piste du « Veilleur » sans spoil)
	var ledger_interact: Interactable = Interactable.new()
	ledger_interact.name = "LedgerInteractable"
	ledger_interact.position = LEDGER_BENCH_POS + Vector2(0.0, 14.0)
	ledger_interact.prompt_text = "[E]"
	ledger_interact.prompt_offset = Vector2(0.0, -74.0)
	ledger_interact.warm_theme = true
	ledger_interact.interaction_radius = 66.0
	ledger_interact.interacted.connect(_on_ledger_interacted)
	add_child(ledger_interact)

	# Râtelier d'outils mural
	var tools_interact: Interactable = Interactable.new()
	tools_interact.name = "ToolsInteractable"
	tools_interact.position = Vector2(TOOL_RACK_POS.x, ROOM_TOP_Y + 28.0)
	tools_interact.prompt_text = "[E]"
	tools_interact.prompt_offset = Vector2(0.0, -96.0)
	tools_interact.warm_theme = true
	tools_interact.interaction_radius = 58.0
	tools_interact.interacted.connect(_on_tools_interacted)
	add_child(tools_interact)

	# Horloge d'atelier figée à 23:42
	var clock_interact: Interactable = Interactable.new()
	clock_interact.name = "ClockInteractable"
	clock_interact.position = Vector2(CLOCK_POS.x, ROOM_TOP_Y + 28.0)
	clock_interact.prompt_text = "[E]"
	clock_interact.prompt_offset = Vector2(0.0, -94.0)
	clock_interact.warm_theme = true
	clock_interact.interaction_radius = 50.0
	clock_interact.interacted.connect(_on_clock_interacted)
	add_child(clock_interact)

	# Fenêtre givrée opaque (règle zéro miroir intact)
	var win_interact: Interactable = Interactable.new()
	win_interact.name = "WindowInteractable"
	win_interact.position = Vector2(WINDOW_POS.x, ROOM_TOP_Y + 28.0)
	win_interact.prompt_text = "[E]"
	win_interact.prompt_offset = Vector2(0.0, -94.0)
	win_interact.warm_theme = false
	win_interact.interaction_radius = 56.0
	win_interact.interacted.connect(_on_window_interacted)
	add_child(win_interact)

	# Porte de sortie vers le Hameau
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E]"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 56.0
	exit_portal.target_scene = "res://scenes/Hamlet.tscn"
	exit_portal.target_zone = "hamlet"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(1440.0, 180.0)
	exit_portal.fade_duration = 0.5
	add_child(exit_portal)


func _init_echo_and_particles() -> void:
	# Premier Écho discret près de la fenêtre givrée (se dissipe silencieusement en givre)
	_echo = EchoSilhouette.new()
	_echo.name = "WorkshopWindowEcho"
	_echo.position = ECHO_POS
	_echo.echo_id = "hamlet_workshop_echo"
	_echo.one_shot_flag = "echo_workshop_seen"
	_echo.facing_right = false
	_echo.trigger_radius = 270.0
	_echo.dissolve_radius = 165.0
	_echo.echo_dissolved.connect(_on_echo_dissolved)
	add_child(_echo)

	for i: int in range(12):
		_stove_sparks.append(_make_stove_spark(_rng, true))

	for i: int in range(28):
		_dust_motes.append(_make_dust_mote(_rng, true))


func _make_stove_spark(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(0.9, 1.8)
	var codes: PackedInt32Array = PackedInt32Array([42, 46, 39, 96])
	return {
		"x": STOVE_POS.x + rng.randf_range(-14.0, 14.0),
		"y": STOVE_POS.y - rng.randf_range(12.0, 26.0),
		"vx": rng.randf_range(-6.0, 6.0),
		"vy": -rng.randf_range(16.0, 30.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _make_dust_mote(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(3.5, 6.8)
	var codes: PackedInt32Array = PackedInt32Array([46, 46, 39, 96])
	return {
		"x": rng.randf_range(-ROOM_HALF_W + 24.0, ROOM_HALF_W - 24.0),
		"y": rng.randf_range(ROOM_TOP_Y - 56.0, ROOM_BOT_Y - 12.0),
		"vx": rng.randf_range(-5.0, 6.0),
		"vy": rng.randf_range(-4.0, 4.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _update_particles(dt: float) -> void:
	for sp: Dictionary in _stove_sparks:
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			var fresh: Dictionary = _make_stove_spark(_rng, false)
			for key: Variant in fresh.keys():
				sp[key] = fresh[key]
		else:
			sp["x"] = (sp["x"] as float) + (sp["vx"] as float) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	for dm: Dictionary in _dust_motes:
		dm["age"] = (dm["age"] as float) + dt
		if (dm["age"] as float) >= (dm["life"] as float):
			var fresh_d: Dictionary = _make_dust_mote(_rng, false)
			for key: Variant in fresh_d.keys():
				dm[key] = fresh_d[key]
		else:
			var sway: float = sin(_sim_time * 1.1 + (dm["phase"] as float)) * 4.0
			dm["x"] = (dm["x"] as float) + ((dm["vx"] as float) + sway) * dt
			dm["y"] = (dm["y"] as float) + (dm["vy"] as float) * dt


func _stove_flicker() -> float:
	var t: float = _sim_time
	return 0.88 + 0.07 * sin(t * 3.8) + 0.05 * cos(t * 7.4 + 0.9)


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

	var s_flick: float = _stove_flicker()
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var s_gx: float = STOVE_POS.x / cw
	var s_gy: float = (STOVE_POS.y + 34.0) / ch_h
	var w_gx: float = WINDOW_POS.x / cw
	var w_gy: float = (WINDOW_POS.y + 30.0) / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. PLANCHER POUSSIÉREUX, MURS EN PLANCHES, POÊLE, RÂTELIER D'OUTILS, HORLOGE 23:42, FENÊTRE GIVRÉE
	_draw_workshop_room(origin_cx, origin_cy, s_gx, s_gy, s_flick, w_gx, w_gy, torch_x, torch_y, t_flick)
	_draw_iron_stove(origin_cx, origin_cy, s_flick)
	_draw_tool_rack(origin_cx, origin_cy, s_flick)
	_draw_wall_clock(origin_cx, origin_cy, s_flick)
	_draw_frosted_window(origin_cx, origin_cy)

	# 2. Y-SORT : Écho près de la fenêtre, Établi aux plans, Table du registre, Joueur flottant
	var entities: Array[Dictionary] = [
		{"y": ECHO_POS.y, "type": 3},
		{"y": WORKBENCH_POS.y, "type": 0},
		{"y": LEDGER_BENCH_POS.y, "type": 1},
		{"y": player_pos.y, "type": 2}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 2:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, s_flick)
			after_player = true
			continue
		if et == 3:
			_canvas.mark_foreground = false
			if _echo != null:
				_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_workbench(origin_cx, origin_cy, s_flick)
			1:
				_draw_ledger_bench(origin_cx, origin_cy, s_flick)
	_canvas.mark_foreground = false

	# 3. BRAISES DU POÊLE & GRAINS DE POUSSIÈRE DORÉE FLOTTANTS
	for sp: Dictionary in _stove_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.38, 0.88, 0.30, 1.0).lerp(Color(0.58, 0.22, 0.08, 0.25), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	for dm: Dictionary in _dust_motes:
		var dx_w: float = (dm["x"] as float)
		var dy_w: float = (dm["y"] as float)
		var sx: float = dx_w - world_tl.x
		var sy: float = dy_w - world_tl.y
		var frac: float = clampf((dm["age"] as float) / (dm["life"] as float), 0.0, 1.0)
		var alpha: float = sin(frac * PI) * 0.62
		var near_win: bool = dx_w > 60.0 and dy_w < -20.0
		var col: Color = Color(0.72, 0.84, 0.96, alpha) if near_win else Color(0.92, 0.78, 0.54, alpha)
		_canvas.put_floating_char(sx, sy, dm["code"] as int, col, false, false)


func _draw_workshop_room(
	origin_cx: int,
	origin_cy: int,
	s_gx: float,
	s_gy: float,
	s_flick: float,
	w_gx: float,
	w_gy: float,
	t_gx: float,
	t_gy: float,
	t_flick: float
) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows

	var wall_lo: Color = Color(0.24, 0.16, 0.10, 1.0)
	var wall_hi: Color = Color(0.48, 0.32, 0.19, 1.0)
	var plank_col: Color = Color(0.30, 0.20, 0.13, 1.0)
	var sawdust_col: Color = Color(0.44, 0.32, 0.19, 1.0)
	var amber_lo: Color = Color(0.88, 0.50, 0.18, 1.0)
	var amber_hi: Color = Color(1.00, 0.84, 0.44, 1.0)
	var frost_blue: Color = Color(0.50, 0.68, 0.92, 1.0)

	var min_x: float = -ROOM_HALF_W - 18.0
	var max_x: float = ROOM_HALF_W + 18.0
	var min_y: float = ROOM_TOP_Y - 102.0
	var max_y: float = ROOM_BOT_Y + 28.0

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

			var ds2: float = ((float(wx) - s_gx) / 34.0) ** 2 + ((float(wy) - s_gy) / 18.0) ** 2
			var stove_g: float = exp(-ds2 * 1.15) * s_flick * 0.88 if ds2 < 3.4 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var torch_g: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var dw2: float = ((float(wx) - w_gx) / 20.0) ** 2 + ((float(wy) - w_gy) / 11.0) ** 2
			var frost_g: float = exp(-dw2 * 1.35) * 0.60 if dw2 < 2.5 else 0.0
			var warm: float = clampf(maxf(stove_g, torch_g * 0.82), 0.0, 0.92)

			var code: int = 32
			var col: Color
			var is_back_wall: bool = world_y < ROOM_TOP_Y
			var is_side_wall: bool = absf(world_x) >= ROOM_HALF_W
			var is_bot_wall: bool = world_y >= ROOM_BOT_Y and absf(world_x) > 46.0

			if is_back_wall:
				if world_y < min_y + 18.0:
					code = 61 # = poutre haute
				elif absf(world_y - (ROOM_TOP_Y - 12.0)) < 10.0:
					code = 95 # _ plinthe
				elif ((wx % 11) == 0):
					code = 124 # | montants bois verticaux
				else:
					code = 45 if ((wy & 1) == 0) else 46 # planches anciennes
				col = wall_lo.lerp(wall_hi, clampf(0.24 + warm * 0.74, 0.0, 1.0))
				if frost_g > 0.05:
					col = col.lerp(frost_blue, frost_g * 0.45)
			elif is_side_wall or is_bot_wall:
				code = 124 if is_side_wall else 61
				col = wall_lo.lerp(wall_hi, clampf(0.22 + warm * 0.70, 0.0, 1.0))
			else:
				var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 63
				var near_bench: bool = absf(world_x - WORKBENCH_POS.x) < 105.0 and absf(world_y - WORKBENCH_POS.y) < 62.0
				if near_bench and hval < 18:
					# Sciure de bois éparse autour de l'établi
					code = 44 if (hval & 1) == 0 else 46 # , ou .
					col = sawdust_col
				elif ((wx + wy * 6) % 10) == 0:
					code = 124 # joint de planche |
					col = plank_col
				elif hval < 22:
					code = 45 if (hval < 10) else 46 # - ou .
					col = plank_col
				else:
					code = 32
					col = plank_col

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.70)
				if frost_g > 0.04:
					col = col.lerp(frost_blue, frost_g * 0.56)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Seuil de porte au sud
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	for dx: int in range(-4, 5):
		_canvas.put_str_char(ex_c + dx, ey_c, "=" if absi(dx) == 4 else "~", Color(0.60, 0.78, 0.98, 1.0))


func _draw_iron_stove(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	# Poêle en fonte d'atelier avec tuyau et grille de braises douces
	var cx: int = int(round(STOVE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(STOVE_POS.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = PackedStringArray([
		"    ||    ",
		"    ||    ",
		" .======. ",
		" | .--. | ",
		" | |*#| | ",
		" | '==' | ",
		" '=/==\\=' "
	])
	var iron_col: Color = Color(0.32, 0.34, 0.39, 1.0).lerp(Color(0.68, 0.40, 0.22, 1.0), 0.35 * s_flick)
	var pipe_col: Color = Color(0.28, 0.30, 0.36, 1.0)
	var ember_col: Color = Color(1.36, 0.78, 0.24, 1.0) * s_flick
	var ember_hi: Color = Color(1.50, 1.06, 0.40, 1.0) * s_flick

	var x0: int = cx - 5
	var y0: int = base_y - art.size() + 1
	var glow_ch: String = "*" if (int(_sim_time * 6.0) % 2 == 0) else "&"
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 3 and ry <= 5 and rx >= 2 and rx <= 7:
					_canvas.clear_cell(px, py)
				continue
			if ry <= 1:
				_canvas.put_str_char(px, py, ch, pipe_col)
			elif ry == 4 and (ch == "*" or ch == "#"):
				_canvas.put_str_char(px, py, glow_ch if ch == "*" else "#", ember_hi if ch == "*" else ember_col)
			else:
				_canvas.put_str_char(px, py, ch, iron_col)


func _draw_tool_rack(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	# Râtelier d'outils & mèches de lanterne au mur
	var cx: int = int(round(TOOL_RACK_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TOOL_RACK_POS.y / _canvas.cell_h)) - origin_cy

	var wood: Color = Color(0.50, 0.33, 0.19, 1.0).lerp(Color(0.80, 0.52, 0.26, 1.0), 0.28 * s_flick)
	var steel: Color = Color(0.62, 0.68, 0.78, 1.0)
	var brass: Color = Color(0.88, 0.68, 0.30, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		".================.",
		"| /|  T  o  []   |",
		"| /|  |  |  ||   |",
		"| \\|  | / \\ ''   |",
		"'----------------'"
	])
	var x0: int = cx - 9
	var y0: int = base_y - 4
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 1 and ry <= 3 and rx >= 1 and rx <= 16:
					_canvas.clear_cell(px, py)
				continue
			var is_border: bool = (ry == 0 or ry == 4 or rx == 0 or rx == 17)
			var col: Color = wood if is_border else (brass if rx >= 11 else steel)
			_canvas.put_str_char(px, py, ch, col)


func _draw_wall_clock(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	var cx: int = int(round(CLOCK_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(CLOCK_POS.y / _canvas.cell_h)) - origin_cy

	var brass: Color = Color(0.76, 0.58, 0.26, 1.0).lerp(Color(0.96, 0.76, 0.38, 1.0), 0.25 * s_flick)
	var dial: Color = Color(1.02, 0.90, 0.68, 1.0)
	var lines: PackedStringArray = PackedStringArray([
		" .-------. ",
		" | 23:42 | ",
		" '-------' "
	])
	var x0: int = cx - 5
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 8:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var is_time: bool = (ry == 1 and rx >= 3 and rx <= 7)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, dial if is_time else brass)


func _draw_frosted_window(origin_cx: int, origin_cy: int) -> void:
	# Fenêtre givrée opaque (zéro miroir intact)
	var cx: int = int(round(WINDOW_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WINDOW_POS.y / _canvas.cell_h)) - origin_cy

	var frame_col: Color = Color(0.46, 0.32, 0.20, 1.0)
	var frost_hi: Color = Color(0.84, 0.92, 1.0, 1.0)
	var frost_lo: Color = Color(0.46, 0.62, 0.84, 1.0)
	var snow_out: Color = Color(0.92, 0.97, 1.0, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		".-----------.",
		"|~* : | : *~|",
		"| : . | . : |",
		"|-----+-----|",
		"| . : | : ~ |",
		"|~* . | . *~|",
		"'-----------'"
	])
	var x0: int = cx - 6
	var y0: int = base_y - 6
	var snow_step: int = int(_sim_time * 3.0)
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			var is_frame: bool = (ry == 0 or ry == 6 or ry == 3 or rx == 0 or rx == 12 or rx == 6)
			if is_frame:
				_canvas.put_str_char(px, py, ch, frame_col)
			else:
				if ch == " ":
					if ((rx * 7 + ry + snow_step) % 11) == 0:
						_canvas.put_str_char(px, py, ".", snow_out)
					else:
						_canvas.clear_cell(px, py)
				else:
					_canvas.put_str_char(px, py, ch, frost_hi if (ch == "*" or ch == "~") else frost_lo)


func _draw_workbench(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	# Grand établi en bois poussiéreux : plans déroulés (workshop_plans) + compas / outils
	var cx: int = int(round(WORKBENCH_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WORKBENCH_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(PLANS_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.6) * 0.10)

	var wood: Color = Color(0.54, 0.35, 0.20, 1.0).lerp(Color(0.84, 0.56, 0.28, 1.0), 0.34 * s_flick)
	var paper: Color = Color(0.84, 0.78, 0.64, 1.0) if found else (Color(1.20, 1.10, 0.82, 1.0) * pulse)
	var brass: Color = Color(0.86, 0.68, 0.32, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		"  .------------------.  ",
		" / [~-~=~-~]  /\\  ()  \\ ",
		"|======================|",
		" |  |______________|  | ",
		" |                    | "
	])
	var x0: int = cx - 12
	var y0: int = base_y - 4
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 21:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry == 1 and rx >= 3 and rx <= 11:
				col = paper
			elif ry == 1 and rx >= 14 and rx <= 19:
				col = brass
			else:
				col = wood
			_canvas.put_str_char(px, py, ch, col)


func _draw_ledger_bench(origin_cx: int, origin_cy: int, s_flick: float) -> void:
	# Table d'entretien à droite : pièces de lanterne démontées + registre ouvert (workshop_ledger)
	var cx: int = int(round(LEDGER_BENCH_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(LEDGER_BENCH_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(LEDGER_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.9 + 0.8) * 0.10)

	var wood: Color = Color(0.48, 0.32, 0.19, 1.0).lerp(Color(0.76, 0.50, 0.26, 1.0), 0.28 * s_flick)
	var page: Color = Color(0.86, 0.78, 0.64, 1.0) if found else (Color(1.22, 1.08, 0.78, 1.0) * pulse)
	var lantern_brass: Color = Color(0.92, 0.70, 0.30, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		" .__==/\\==___ [o]. ",
		" |  ~-||-~   |*| | ",
		" |===============| ",
		"  |             |  "
	])
	var x0: int = cx - 9
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 16:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry <= 1 and rx >= 4 and rx <= 9:
				col = page
			elif ry <= 1 and rx >= 13 and rx <= 15:
				col = lantern_brass
			else:
				col = wood
			_canvas.put_str_char(px, py, ch, col)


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
					_canvas.put_floating_char(px, py, 32, _canvas.bg_color, true, true)
				continue
			var col: Color
			if zone == "F":
				ch = flame_pair[0] as String if ry == 0 else flame_pair[1] as String
				col = torch_orange.lerp(torch_amber, 0.6) * 1.32
				_canvas.put_floating_str_char(px, py, ch, col, true, false)
				continue
			elif zone == "K":
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.28 * s_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.24 * s_flick + falloff * facing_torch * 0.50, 0.0, 0.70))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_echo_dissolved(_echo_id: String) -> void:
	if _thought_overlay != null and GameState.mark_thought_seen("hamlet_workshop_echo_thought"):
		_thought_overlay.show_thought(
			"« Quelqu'un se tenait près du carreau… Puis rien, qu'un peu de givre qui retombe dans la poussière. »",
			5.2
		)


func _on_plans_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(PLANS_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(PLANS_CLUE_ID), GameState.get_dialogue_tag(PLANS_CLUE_ID, is_new))


func _on_ledger_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(LEDGER_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(LEDGER_CLUE_ID), GameState.get_dialogue_tag(LEDGER_CLUE_ID, is_new))


func _on_tools_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(TOOLS_DIALOGUE_ID), "")


func _on_clock_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(CLOCK_DIALOGUE_ID), "")


func _on_window_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(WINDOW_DIALOGUE_ID), "")
