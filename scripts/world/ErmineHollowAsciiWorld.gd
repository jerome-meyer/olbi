extends Node2D

## Intérieur Biome 4 : La Niche des Hermines en Pure-ASCII TrueColor (cocon souterrain chaleureux, zéro HUD).
## Petite grotte ronde aux parois rocheuses sombres, source chaude souterraine dégageant de fines volutes
## de vapeur calmes, tapis de mousse sèche tiède, 2 hermines Pure-ASCII (une allongée respirant lentement,
## l'autre redressée et curieuse), indice visuel silencieux Ambre + gravure 'II' au-dessus de la source
## (sans aucun texte d'aide), et 2 objets inspectables [E] : ermine_tablet & ermine_note.

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 122.0)
const SPRING_WORLD_POS: Vector2 = Vector2(0.0, -76.0)
const AMBER_CLUE_POS: Vector2 = Vector2(0.0, -130.0)
const ERMINE_REST_POS: Vector2 = Vector2(-102.0, -24.0)
const ERMINE_CURIOUS_POS: Vector2 = Vector2(104.0, -18.0)
const TABLET_WORLD_POS: Vector2 = Vector2(-128.0, 62.0)
const NOTE_WORLD_POS: Vector2 = Vector2(124.0, 56.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 168.0)

const TABLET_CLUE_ID: String = "ermine_tablet"
const NOTE_CLUE_ID: String = "ermine_note"
const ERMINE_DIALOGUE_ID: String = "ermine_observe"

const COL_AMBER: Color = Color(0.961, 0.620, 0.043, 1.0) # #f59e0b
const ROCK_GLYPHS: PackedInt32Array = [35, 79, 58, 47, 92, 35]
const MOSS_GLYPHS: PackedInt32Array = [46, 44, 39, 126, 46, 44]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _ermine_freeze_timer: float = 0.0
var _ermine_freeze_cooldown: float = 6.5
var _steam_wisps: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.10


func _ready() -> void:
	GameState.set_current_zone("ermine_hollow")

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = -360
		_camera.limit_right = 360
		_camera.limit_top = -245
		_camera.limit_bottom = 255
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.039, 0.027, 0.024, 1.0) # #0a0706 roche sombre & chaleur souterraine
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_steam_wisps()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("ermine_hollow_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("ermine_hollow_enter"):
				_thought_overlay.show_thought(
					"« Une source chaude enfouie sous la roche… La vapeur adoucit même le silence de la montagne. »",
					4.8
				)

	_update_ermines_and_steam(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -142.0), "size": Vector2(520.0, 32.0)},
		{"pos": Vector2(-248.0, -6.0), "size": Vector2(36.0, 286.0)},
		{"pos": Vector2(248.0, -6.0), "size": Vector2(36.0, 286.0)},
		{"pos": Vector2(-150.0, 132.0), "size": Vector2(210.0, 30.0)},
		{"pos": Vector2(150.0, 132.0), "size": Vector2(210.0, 30.0)},
		{"pos": Vector2(-58.0, 172.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(58.0, 172.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 210.0), "size": Vector2(138.0, 24.0)},
		{"pos": Vector2(-206.0, -106.0), "size": Vector2(90.0, 56.0)},
		{"pos": Vector2(206.0, -106.0), "size": Vector2(90.0, 56.0)},
		# Source chaude au fond + 2 hermines
		{"pos": SPRING_WORLD_POS, "size": Vector2(136.0, 52.0)},
		{"pos": ERMINE_REST_POS + Vector2(0.0, -10.0), "size": Vector2(78.0, 34.0)},
		{"pos": ERMINE_CURIOUS_POS + Vector2(0.0, -12.0), "size": Vector2(76.0, 36.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Observation silencieuse des 2 hermines
	var ermines_interact: Interactable = Interactable.new()
	ermines_interact.name = "ErminesInteractable"
	ermines_interact.position = ERMINE_CURIOUS_POS + Vector2(-8.0, 20.0)
	ermines_interact.prompt_text = "[E]"
	ermines_interact.prompt_offset = Vector2(0.0, -88.0)
	ermines_interact.warm_theme = true
	ermines_interact.interaction_radius = 64.0
	ermines_interact.interacted.connect(_on_ermines_interacted)
	add_child(ermines_interact)

	# Objet inspectable 1 : dalle ancienne tiédie par la vapeur (ermine_tablet)
	var tablet_interact: Interactable = Interactable.new()
	tablet_interact.name = "ErmineTabletInteractable"
	tablet_interact.position = TABLET_WORLD_POS
	tablet_interact.prompt_text = "[E]"
	tablet_interact.prompt_offset = Vector2(0.0, -54.0)
	tablet_interact.warm_theme = true
	tablet_interact.interaction_radius = 62.0
	tablet_interact.interacted.connect(_on_tablet_interacted)
	add_child(tablet_interact)

	# Objet inspectable 2 : fragment de lettre glissé sous un galet (ermine_note)
	var note_interact: Interactable = Interactable.new()
	note_interact.name = "ErmineNoteInteractable"
	note_interact.position = NOTE_WORLD_POS
	note_interact.prompt_text = "[E]"
	note_interact.prompt_offset = Vector2(0.0, -52.0)
	note_interact.warm_theme = true
	note_interact.interaction_radius = 62.0
	note_interact.interacted.connect(_on_note_interacted)
	add_child(note_interact)

	# Portail de sortie ramenant devant l'alcôve dans CrystalCaves.tscn
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E] Sortir"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 56.0
	exit_portal.target_scene = "res://scenes/CrystalCaves.tscn"
	exit_portal.target_zone = "crystal_caves"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(360.0, 202.0)
	exit_portal.fade_duration = 0.50
	add_child(exit_portal)


func _init_steam_wisps() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 481223
	var codes: PackedInt32Array = PackedInt32Array([126, 46, 39, 126, 46])
	for i: int in range(22):
		var life: float = rng.randf_range(2.2, 4.2)
		_steam_wisps.append({
			"x": SPRING_WORLD_POS.x + rng.randf_range(-62.0, 62.0),
			"y": SPRING_WORLD_POS.y + rng.randf_range(-34.0, 14.0),
			"vy": -rng.randf_range(7.0, 14.5),
			"age": rng.randf_range(0.0, life),
			"life": life,
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_ermines_and_steam(dt: float) -> void:
	var close_to_ermines: bool = _player.global_position.distance_to(Vector2(0.0, -22.0)) < 130.0
	if _ermine_freeze_timer > 0.0:
		_ermine_freeze_timer -= dt
	elif close_to_ermines:
		_ermine_freeze_cooldown -= dt
		if _ermine_freeze_cooldown <= 0.0:
			_ermine_freeze_timer = 0.85
			_ermine_freeze_cooldown = randf_range(8.0, 13.5)

	for w: Dictionary in _steam_wisps:
		var age: float = (w["age"] as float) + dt
		var life: float = w["life"] as float
		if age >= life:
			w["age"] = 0.0
			w["x"] = SPRING_WORLD_POS.x + randf_range(-56.0, 56.0)
			w["y"] = SPRING_WORLD_POS.y + randf_range(-8.0, 14.0)
		else:
			w["age"] = age
			w["x"] = (w["x"] as float) + sin(_sim_time * 1.1 + (w["phase"] as float)) * 6.5 * dt
			w["y"] = (w["y"] as float) + (w["vy"] as float) * dt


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

	var g_flick: float = 0.90 + 0.06 * sin(_sim_time * 2.1) + 0.04 * cos(_sim_time * 4.5)
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var a_gx: float = AMBER_CLUE_POS.x / cw
	var a_gy: float = AMBER_CLUE_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. GROTTE RONDE : parois rocheuses sombres, source chaude tiède & tapis de mousse sèche
	_draw_hollow_chamber(origin_cx, origin_cy, a_gx, a_gy, g_flick, e_gx, e_gy, torch_x, torch_y, t_flick)

	# 2. INDICE VISUEL SILENCIEUX AU-DESSUS DE LA SOURCE : amas de cristal Ambre + gravure discrète 'II'
	_draw_amber_clue_wall(origin_cx, origin_cy, g_flick)

	# 3. Y-SORT : 2 hermines, dalle ancienne (ermine_tablet), galet & lettre (ermine_note), joueur flottant
	var entities: Array[Dictionary] = [
		{"y": ERMINE_REST_POS.y, "type": 0},
		{"y": ERMINE_CURIOUS_POS.y, "type": 1},
		{"y": TABLET_WORLD_POS.y, "type": 2},
		{"y": NOTE_WORLD_POS.y, "type": 3},
		{"y": player_pos.y, "type": 4}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 4:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, g_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_resting_ermine(origin_cx, origin_cy, g_flick)
			1:
				_draw_curious_ermine(origin_cx, origin_cy, g_flick)
			2:
				_draw_ancient_tablet(origin_cx, origin_cy, g_flick)
			3:
				_draw_pebble_note(origin_cx, origin_cy, g_flick)
	_canvas.mark_foreground = false

	# 4. FINES VOLUTES DE VAPEUR CALMES AU-DESSUS DE LA SOURCE CHAUDE
	for w: Dictionary in _steam_wisps:
		var sx: float = (w["x"] as float) - world_tl.x
		var sy: float = (w["y"] as float) - world_tl.y
		var frac: float = clampf((w["age"] as float) / (w["life"] as float), 0.0, 1.0)
		var alpha: float = sin(frac * PI) * 0.72
		var col: Color = Color(0.84, 0.92, 0.96, alpha).lerp(Color(1.00, 0.78, 0.42, alpha), 0.42)
		_canvas.put_floating_char(sx, sy, w["code"] as int, col, false, false)


func _draw_hollow_chamber(
	origin_cx: int,
	origin_cy: int,
	a_gx: float,
	a_gy: float,
	g_flick: float,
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

	var rock_dark: Color = Color(0.11, 0.14, 0.20, 1.0)
	var rock_warm: Color = Color(0.32, 0.27, 0.24, 1.0)
	var moss_lo: Color = Color(0.24, 0.30, 0.18, 1.0)
	var moss_hi: Color = Color(0.46, 0.44, 0.22, 1.0)
	var spring_deep: Color = Color(0.08, 0.26, 0.32, 1.0)
	var spring_hi: Color = Color(0.24, 0.56, 0.62, 1.0)
	var spring_rim: Color = Color(0.28, 0.30, 0.36, 1.0)
	var amber_lo: Color = Color(0.88, 0.54, 0.16, 1.0)
	var amber_hi: Color = Color(1.04, 0.80, 0.40, 1.0)
	var exit_cool: Color = Color(0.22, 0.72, 0.76, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var ex: float = world_x / 244.0
			var ey: float = (world_y + 4.0) / 146.0
			var ell: float = ex * ex + ey * ey
			var in_tunnel: bool = absf(world_x) < 52.0 and world_y > 108.0 and world_y < 208.0
			var in_wall_ring: bool = ell >= 1.0 and ell < 1.38
			var in_tunnel_wall: bool = absf(world_x) >= 52.0 and absf(world_x) < 82.0 and world_y > 116.0 and world_y < 212.0

			if ell >= 1.38 and not in_tunnel and not in_tunnel_wall:
				continue

			var da2: float = ((float(wx) - a_gx) / 36.0) ** 2 + ((float(wy) - a_gy) / 18.0) ** 2
			var glow_a: float = exp(-da2 * 1.05) * g_flick if da2 < 3.5 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var glow_t: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 10.0) ** 2 + ((float(wy) - e_gy) / 5.5) ** 2
			var cool_e: float = exp(-de2 * 1.4) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(glow_a * 0.85, glow_t * 0.72), 0.0, 0.92)

			var code: int = 32
			var col: Color
			if in_wall_ring or in_tunnel_wall:
				# Parois rocheuses sombres et calmes
				if hval < 185:
					code = ROCK_GLYPHS[hval % ROCK_GLYPHS.size()]
					col = rock_dark.lerp(rock_warm, clampf(0.24 + warm * 0.78, 0.0, 1.0))
				else:
					continue
			else:
				# Source chaude souterraine au fond
				var px_s: float = (world_x - SPRING_WORLD_POS.x) / 68.0
				var py_s: float = (world_y - SPRING_WORLD_POS.y) / 32.0
				var spr_r: float = px_s * px_s + py_s * py_s
				if spr_r < 1.0:
					var wave: float = sin(sqrt(spr_r) * 11.0 - _sim_time * 1.6 + float(wx) * 0.14)
					if wave > 0.42 and ((wx + wy) % 2) == 0:
						code = 126 # ~
						col = spring_hi.lerp(amber_hi, warm * 0.44)
					elif hval < 52:
						code = 45 if hval < 28 else 46
						col = spring_deep.lerp(spring_hi, 0.45 + warm * 0.30)
					else:
						continue
				elif spr_r < 1.24:
					code = 111 if ((wx + wy) % 3 == 0) else 95 # galets bordant la source
					col = spring_rim.lerp(amber_lo, warm * 0.40)
				else:
					# Tapis de mousse sèche tiède (calme, faible bruit)
					var d_nest: float = Vector2(world_x - ERMINE_REST_POS.x, (world_y - ERMINE_REST_POS.y) * 1.3).length()
					if d_nest < 80.0 and hval < 130:
						code = 126 if (hval % 3 == 0) else (44 if (hval % 3 == 1) else 39)
						col = moss_hi
					elif hval < 64:
						code = MOSS_GLYPHS[hval % MOSS_GLYPHS.size()]
						col = moss_lo.lerp(moss_hi, 0.45 if (hval % 3 != 0) else 0.85)
					else:
						continue

					if warm > 0.04:
						col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.56)
					if cool_e > 0.05:
						col = col.lerp(exit_cool, cool_e * 0.68)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Seuil cristallin vers la galerie principale
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	_canvas.put_str_char(ex_c - 2, ey_c + 1, ".", Color(0.22, 0.80, 0.82, 1.0))
	_canvas.put_str_char(ex_c, ey_c + 1, "~", Color(0.32, 0.92, 0.88, 1.0))
	_canvas.put_str_char(ex_c + 2, ey_c + 1, "*", Color(0.28, 0.88, 0.84, 1.0))


func _draw_amber_clue_wall(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Indice visuel silencieux (zéro texte) sur la paroi au-dessus de la source : Ambre (\*/*) + gravure 'II'
	var cx: int = int(round(AMBER_CLUE_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(AMBER_CLUE_POS.y / _canvas.cell_h)) - origin_cy
	var pulse: float = (0.88 + 0.12 * sin(_sim_time * 2.0)) * g_flick
	var amb_core: Color = COL_AMBER * (pulse * 1.24)
	var amb_hi: Color = COL_AMBER.lerp(Color(1.0, 0.96, 0.82, 1.0), 0.36) * pulse
	var stone_col: Color = Color(0.32, 0.28, 0.26, 1.0).lerp(COL_AMBER, 0.28)

	# Dégagement net sur la paroi rocheuse
	for gy: int in range(cy - 3, cy + 3):
		for gx: int in range(cx - 10, cx + 11):
			_canvas.clear_cell(gx, gy)

	var crystal_art: PackedStringArray = PackedStringArray([
		"  \\ | /  ",
		" -\\*/*-  ",
		"  \\*O*/  ",
		"  /*|*\\  "
	])
	var x0: int = cx - 9
	var y0: int = cy - 2
	for ry: int in range(crystal_art.size()):
		var line: String = crystal_art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var is_hi: bool = (ch == "*" or ch == "O" or ch == "|")
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, amb_hi if is_hi else amb_core)

	# Gravure discrète 'II' à côté de l'amas Ambre
	var plaque: PackedStringArray = PackedStringArray([
		".------.",
		"|  II  |",
		"`------'"
	])
	var px0: int = cx + 2
	var py0: int = cy - 1
	for ry: int in range(plaque.size()):
		var line: String = plaque[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			_canvas.put_str_char(px0 + rx, py0 + ry, ch, amb_hi if ch == "I" else stone_col)


func _draw_resting_ermine(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Hermine 1 : allongée près de la vapeur, respirant lentement
	var frozen: bool = _ermine_freeze_timer > 0.0
	var f_idx: int = 0 if frozen else (1 if sin(_sim_time * 1.15) > 0.12 else 0)
	_draw_ermine_sprite(ERMINE_REST_POS, true, true, f_idx, origin_cx, origin_cy, g_flick)


func _draw_curious_ermine(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Hermine 2 : redressée et curieuse, jetant des coups d'œil vers le voyageur ou la source
	var frozen: bool = _ermine_freeze_timer > 0.0
	var glance_cycle: float = fmod(_sim_time, 6.4)
	var facing_right: bool = false if frozen else (glance_cycle > 4.2)
	var f_idx: int = 0 if frozen else (int(_sim_time * 0.95) % 2)
	_draw_ermine_sprite(ERMINE_CURIOUS_POS, facing_right, false, f_idx, origin_cx, origin_cy, g_flick)


func _draw_ermine_sprite(
	pos: Vector2,
	facing_right: bool,
	resting: bool,
	f_idx: int,
	origin_cx: int,
	origin_cy: int,
	g_flick: float
) -> void:
	var pair: Array = WinterfallSprites.get_ermine_frame(facing_right, resting, f_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_ermine_palette()

	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1

	for ry: int in range(sh):
		var py: int = y0 + ry
		var line: String = art[ry]
		var mline: String = mask[ry]
		var first_ns: int = -1
		var last_ns: int = -1
		for idx_c: int in range(sw):
			if line.substr(idx_c, 1) != " ":
				if first_ns < 0:
					first_ns = idx_c
				last_ns = idx_c
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				if first_ns >= 0 and rx > first_ns and rx < last_ns:
					_canvas.clear_cell(x0 + rx, py)
				continue
			var zone: String = mline.substr(rx, 1)
			var base_c: Color = palette.get(zone, palette["W"]) as Color
			# Conserve la pureté du pelage blanc (#eef4ff) et le contraste net du bout de queue noir (#1b212e)
			var tint_amt: float = 0.04 if (zone == "K" or zone == "E" or zone == "D") else (0.14 * g_flick)
			var col: Color = base_c.lerp(Color(1.0, 0.82, 0.52, 1.0), tint_amt)
			_canvas.put_str_char(x0 + rx, py, ch, col)


func _draw_ancient_tablet(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Dalle ancienne tiédie par la vapeur (ermine_tablet)
	var cx: int = int(round(TABLET_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TABLET_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(TABLET_CLUE_ID)
	var pulse: float = 0.92 if found else (1.0 + 0.12 * sin(_sim_time * 2.4))

	var stone: Color = Color(0.42, 0.44, 0.50, 1.0).lerp(Color(0.84, 0.66, 0.44, 1.0), 0.34 * g_flick)
	var glyph: Color = Color(0.86, 0.72, 0.44, 1.0) if found else (Color(1.22, 0.94, 0.46, 1.0) * pulse)

	var lines: PackedStringArray = PackedStringArray([
		" .-------. ",
		" | ~:*:~ | ",
		" | ===== | ",
		" `-------' "
	])
	var x0: int = cx - 5
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 2 and rx >= 2 and rx <= 8:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var is_sym: bool = (ry == 1 and (ch == "~" or ch == "*" or ch == ":"))
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, glyph if is_sym else stone)


func _draw_pebble_note(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Fragment de lettre glissé sous un galet près de l'eau (ermine_note)
	var cx: int = int(round(NOTE_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NOTE_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(NOTE_CLUE_ID)
	var pulse: float = 0.92 if found else (1.0 + 0.12 * sin(_sim_time * 2.7))

	var pebble: Color = Color(0.46, 0.50, 0.58, 1.0).lerp(Color(0.82, 0.68, 0.48, 1.0), 0.30 * g_flick)
	var paper: Color = Color(0.82, 0.78, 0.66, 1.0) if found else (Color(1.16, 1.06, 0.84, 1.0) * pulse)

	var lines: PackedStringArray = PackedStringArray([
		"  (o).---. ",
		"  /--~--.| ",
		"  `------' "
	])
	var x0: int = cx - 5
	var y0: int = base_y - 2
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var is_pebble: bool = (ry == 0 and rx <= 4)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, pebble if is_pebble else paper)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	g_flick: float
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

	# Halo propre de 1 cellule vide autour du voyageur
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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.30 * g_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.26 * g_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_ermines_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(ERMINE_DIALOGUE_ID), "")


func _on_tablet_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(TABLET_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(TABLET_CLUE_ID),
		GameState.get_dialogue_tag(TABLET_CLUE_ID, is_new)
	)


func _on_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(NOTE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(NOTE_CLUE_ID),
		GameState.get_dialogue_tag(NOTE_CLUE_ID, is_new)
	)
