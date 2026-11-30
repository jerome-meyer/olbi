extends Node2D

## Intérieur Biome 5 : Le Sanctuaire des Oiseaux (sommet du Vieux Clocher) en Pure-ASCII TrueColor (zéro HUD).
## Charpente sombre en bois, poutres massives, grande ouverture donnant sur le ciel violet et les cimes
## lointaines du Col, lueur douce d'une lanterne oubliée, tapis de plumes/brindilles/vieux tissus,
## grand harfang des neiges perché + 2 petits oiseaux d'hiver blottis dans un nid tissé de papier,
## indice visuel silencieux sur la poutre principale (Grande -> Petite -> Moyenne, zéro texte d'aide),
## et 2 objets inspectables [E] : sanctuary_nest_pages & sanctuary_bellkeeper_note.

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 122.0)
const LANTERN_POS: Vector2 = Vector2(-156.0, -76.0)
const BEAM_CLUE_POS: Vector2 = Vector2(0.0, -78.0)
const OWL_PERCH_POS: Vector2 = Vector2(114.0, -34.0)
const NEST_WORLD_POS: Vector2 = Vector2(-16.0, -14.0)
const FINCH_LEFT_POS: Vector2 = Vector2(-58.0, -18.0)
const FINCH_RIGHT_POS: Vector2 = Vector2(26.0, -16.0)
const NEST_PAGES_POS: Vector2 = Vector2(-12.0, 26.0)
const BELLKEEPER_NOTE_POS: Vector2 = Vector2(118.0, 88.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 168.0)

const NEST_PAGES_CLUE_ID: String = "sanctuary_nest_pages"
const BELLKEEPER_CLUE_ID: String = "sanctuary_bellkeeper_note"
const BIRDS_DIALOGUE_ID: String = "sanctuary_birds_observe"

const WOOD_GLYPHS: PackedInt32Array = [61, 35, 124, 45, 61]
const FLOOR_GLYPHS: PackedInt32Array = [46, 44, 39, 126, 45, 46]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _bird_freeze_timer: float = 0.0
var _bird_freeze_cooldown: float = 7.0
var _feathers: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.15


func _ready() -> void:
	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false
	GameState.set_current_zone("bell_tower_sanctuary")

	if _camera != null:
		_camera.limit_left = -360
		_camera.limit_right = 360
		_camera.limit_top = -255
		_camera.limit_bottom = 255
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.039, 0.029, 0.026, 1.0) # charpente bois sombre chaleureuse
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_floating_feathers()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("bell_tower_sanctuary_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("bell_tower_sanctuary_enter"):
				_thought_overlay.show_thought(
					"« Tout en haut du clocher, à l'abri du vent… Les cimes du Col semblent presque à portée de main. »",
					4.8
				)

	_update_birds_and_feathers(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -104.0), "size": Vector2(520.0, 32.0)},
		{"pos": Vector2(-248.0, 12.0), "size": Vector2(36.0, 270.0)},
		{"pos": Vector2(248.0, 12.0), "size": Vector2(36.0, 270.0)},
		{"pos": Vector2(-150.0, 134.0), "size": Vector2(210.0, 30.0)},
		{"pos": Vector2(150.0, 134.0), "size": Vector2(210.0, 30.0)},
		{"pos": Vector2(-58.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(58.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 212.0), "size": Vector2(138.0, 24.0)},
		# Grand nid + perchoir du harfang
		{"pos": NEST_WORLD_POS, "size": Vector2(142.0, 48.0)},
		{"pos": OWL_PERCH_POS + Vector2(0.0, -6.0), "size": Vector2(84.0, 46.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Observation silencieuse du harfang et des 2 petits oiseaux
	var birds_interact: Interactable = Interactable.new()
	birds_interact.name = "SanctuaryBirdsInteractable"
	birds_interact.position = OWL_PERCH_POS + Vector2(-8.0, 32.0)
	birds_interact.prompt_text = "[E]"
	birds_interact.prompt_offset = Vector2(0.0, -102.0)
	birds_interact.warm_theme = true
	birds_interact.interaction_radius = 68.0
	birds_interact.interacted.connect(_on_birds_interacted)
	add_child(birds_interact)

	# Objet inspectable 1 : pages de carnet tissées dans le nid (sanctuary_nest_pages)
	var pages_interact: Interactable = Interactable.new()
	pages_interact.name = "NestPagesInteractable"
	pages_interact.position = NEST_PAGES_POS
	pages_interact.prompt_text = "[E]"
	pages_interact.prompt_offset = Vector2(0.0, -56.0)
	pages_interact.warm_theme = true
	pages_interact.interaction_radius = 66.0
	pages_interact.interacted.connect(_on_nest_pages_interacted)
	add_child(pages_interact)

	# Objet inspectable 2 : journal du sonneur de cloches près de la trappe (sanctuary_bellkeeper_note)
	var keeper_interact: Interactable = Interactable.new()
	keeper_interact.name = "BellkeeperNoteInteractable"
	keeper_interact.position = BELLKEEPER_NOTE_POS
	keeper_interact.prompt_text = "[E]"
	keeper_interact.prompt_offset = Vector2(0.0, -52.0)
	keeper_interact.warm_theme = true
	keeper_interact.interaction_radius = 62.0
	keeper_interact.interacted.connect(_on_bellkeeper_note_interacted)
	add_child(keeper_interact)

	# Trappe / échelle de sortie ramenant au pied du Vieux Clocher dans DeadWoods.tscn
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitTrapdoorPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E] Descendre"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 58.0
	exit_portal.target_scene = "res://scenes/DeadWoods.tscn"
	exit_portal.target_zone = "dead_woods"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(520.0, 218.0)
	exit_portal.fade_duration = 0.50
	add_child(exit_portal)


func _init_floating_feathers() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 581223
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 126])
	for i: int in range(18):
		_feathers.append({
			"x": rng.randf_range(-210.0, 210.0),
			"y": rng.randf_range(-90.0, 118.0),
			"vy": -rng.randf_range(3.5, 8.5),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_birds_and_feathers(dt: float) -> void:
	var close_to_birds: bool = _player.global_position.distance_to(Vector2(30.0, -18.0)) < 135.0
	if _bird_freeze_timer > 0.0:
		_bird_freeze_timer -= dt
	elif close_to_birds:
		_bird_freeze_cooldown -= dt
		if _bird_freeze_cooldown <= 0.0:
			_bird_freeze_timer = 0.85
			_bird_freeze_cooldown = randf_range(8.0, 13.5)

	for f: Dictionary in _feathers:
		var fy: float = (f["y"] as float) + (f["vy"] as float) * dt
		var fx: float = (f["x"] as float) + sin(_sim_time * 0.85 + (f["phase"] as float)) * 5.0 * dt
		if fy < -98.0:
			fy = 118.0
		f["x"] = fx
		f["y"] = fy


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

	var l_flick: float = 0.90 + 0.06 * sin(_sim_time * 2.5) + 0.04 * cos(_sim_time * 5.1)
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var l_gx: float = LANTERN_POS.x / cw
	var l_gy: float = LANTERN_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. CHARPENTE DU CLOCHER, GRANDE OUVERTURE SUR LE CIEL VIOLET & CIMES DU COL, TAPIS DE PLUMES
	_draw_belfry_loft(origin_cx, origin_cy, l_gx, l_gy, l_flick, e_gx, e_gy, torch_x, torch_y, t_flick)

	# 2. POUTRE PRINCIPALE AVEC INDICE VISUEL SILENCIEUX (Grande -> Petite -> Moyenne, zéro texte)
	_draw_beam_chime_carving(origin_cx, origin_cy, l_flick)
	_draw_hanging_lantern(origin_cx, origin_cy, l_flick)

	# 3. Y-SORT : grand nid + 2 petits oiseaux, harfang perché, pages dans le nid, cahier du sonneur, joueur
	var entities: Array[Dictionary] = [
		{"y": OWL_PERCH_POS.y, "type": 0},
		{"y": NEST_WORLD_POS.y, "type": 1},
		{"y": NEST_PAGES_POS.y, "type": 2},
		{"y": BELLKEEPER_NOTE_POS.y, "type": 3},
		{"y": player_pos.y, "type": 4}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 4:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, l_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_snowy_owl(origin_cx, origin_cy, l_flick)
			1:
				_draw_nest_and_finches(origin_cx, origin_cy, l_flick)
			2:
				_draw_nest_pages(origin_cx, origin_cy, l_flick)
			3:
				_draw_bellkeeper_notebook(origin_cx, origin_cy, l_flick)
	_canvas.mark_foreground = false

	# 4. DUVER & POUSSIÈRES TIÈDES FLOTTANT LENTEMENT SOUS LA CHARPENTE
	for f: Dictionary in _feathers:
		var sx: float = (f["x"] as float) - world_tl.x
		var sy: float = (f["y"] as float) - world_tl.y
		var shimmer: float = 0.5 + 0.5 * sin(_sim_time * 1.4 + (f["phase"] as float))
		var col: Color = Color(0.58, 0.44, 0.28, 0.72).lerp(Color(0.96, 0.82, 0.54, 0.88), shimmer)
		_canvas.put_floating_char(sx, sy, f["code"] as int, col, false, false)


func _draw_belfry_loft(
	origin_cx: int,
	origin_cy: int,
	l_gx: float,
	l_gy: float,
	l_flick: float,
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

	var timber_dark: Color = Color(0.20, 0.14, 0.11, 1.0)
	var timber_warm: Color = Color(0.48, 0.33, 0.20, 1.0)
	var floor_lo: Color = Color(0.24, 0.18, 0.14, 1.0)
	var floor_hi: Color = Color(0.46, 0.36, 0.26, 1.0)
	var feather_col: Color = Color(0.70, 0.66, 0.62, 1.0)
	var cloth_col: Color = Color(0.56, 0.30, 0.28, 1.0)
	var amber_lo: Color = Color(0.88, 0.56, 0.22, 1.0)
	var amber_hi: Color = Color(1.02, 0.82, 0.46, 1.0)
	var sky_violet: Color = Color(0.18, 0.15, 0.30, 1.0)
	var peak_col: Color = Color(0.36, 0.35, 0.52, 1.0)
	var exit_cool: Color = Color(0.58, 0.56, 0.78, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			# Grande ouverture du beffroi donnant sur le ciel violet et les cimes lointaines du Col
			var in_window: bool = absf(world_x) <= 176.0 and world_y >= -206.0 and world_y <= -104.0
			var in_win_frame: bool = (
				absf(world_x) <= 198.0 and world_y >= -222.0 and world_y <= -96.0 and not in_window
			)

			var in_room: bool = absf(world_x) <= 238.0 and world_y >= -96.0 and world_y <= 128.0
			var in_tunnel: bool = absf(world_x) <= 50.0 and world_y > 128.0 and world_y <= 204.0
			var in_wall: bool = (
				(absf(world_x) > 238.0 and absf(world_x) <= 272.0 and world_y >= -118.0 and world_y <= 156.0)
				or (absf(world_x) <= 272.0 and world_y > 128.0 and world_y <= 156.0 and not in_tunnel)
				or (absf(world_x) > 50.0 and absf(world_x) <= 78.0 and world_y > 128.0 and world_y <= 212.0)
				or (absf(world_x) <= 272.0 and world_y >= -118.0 and world_y < -96.0 and not in_window)
			)

			if not in_window and not in_win_frame and not in_room and not in_tunnel and not in_wall:
				continue

			var dl2: float = ((float(wx) - l_gx) / 38.0) ** 2 + ((float(wy) - l_gy) / 20.0) ** 2
			var glow_l: float = exp(-dl2 * 1.05) * l_flick if dl2 < 3.6 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 24.0) ** 2 + ((float(wy) - t_gy) / 13.0) ** 2
			var glow_t: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 10.0) ** 2 + ((float(wy) - e_gy) / 5.5) ** 2
			var cool_e: float = exp(-de2 * 1.4) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(glow_l * 0.85, glow_t * 0.72), 0.0, 0.90)

			var code: int = 32
			var col: Color
			if in_window:
				# Panorama nocturne sur le ciel violet & les cimes lointaines du Col
				var peak_y: float = -124.0 - absf(sin(world_x * 0.018 + 0.5)) * 34.0 - cos(world_x * 0.042) * 10.0
				if absf(world_y - peak_y) < ch_h * 0.7:
					code = 47 if sin(world_x * 0.018 + 0.5) > 0.0 else 92
					col = peak_col
				elif world_y > peak_y:
					if hval < 34:
						code = 46 if hval < 22 else 45
						col = sky_violet.lerp(peak_col, 0.55)
					else:
						continue
				elif hval < 12:
					code = 46 if hval < 9 else 42 # étoiles discrètes
					col = Color(0.68, 0.70, 0.88, 1.0)
				elif hval < 22 and ((wy % 3) == 0):
					code = 126 # léger nuage violet
					col = sky_violet
				else:
					continue
			elif in_win_frame or in_wall:
				code = WOOD_GLYPHS[hval % WOOD_GLYPHS.size()]
				col = timber_dark.lerp(timber_warm, clampf(0.28 + warm * 0.74, 0.0, 1.0))
			else:
				# Plancher de bois ancien, tapis de plumes, brindilles et vieux tissus (faible bruit)
				var near_nest: bool = Vector2(world_x - NEST_WORLD_POS.x, (world_y - NEST_WORLD_POS.y) * 1.25).length() < 118.0
				if near_nest and hval < 110:
					code = 126 if (hval % 3 == 0) else (39 if (hval % 3 == 1) else 44)
					col = feather_col if (hval % 4 == 0) else (cloth_col if (hval % 5 == 0) else floor_hi)
				elif ((wy % 4) == 0) and hval < 56:
					code = 45 # jointure de planche discrète
					col = floor_lo
				elif hval < 44:
					code = FLOOR_GLYPHS[hval % FLOOR_GLYPHS.size()]
					col = feather_col if (hval < 10) else floor_lo.lerp(floor_hi, 0.55)
				else:
					continue

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.54)
				if cool_e > 0.05:
					col = col.lerp(exit_cool, cool_e * 0.65)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Lune pâle voilée aperçue dans l'ouverture du beffroi
	var mx: int = int(round(88.0 / cw)) - origin_cx
	var my: int = int(round(-178.0 / ch_h)) - origin_cy
	var moon_col: Color = Color(0.82, 0.82, 0.94, 1.0)
	_canvas.put_str_char(mx - 1, my - 1, ".", moon_col)
	_canvas.put_str_char(mx, my - 1, "-", moon_col)
	_canvas.put_str_char(mx + 1, my - 1, ".", moon_col)
	_canvas.put_str_char(mx - 2, my, "(", moon_col)
	_canvas.put_str_char(mx, my, "~", Color(0.46, 0.44, 0.66, 1.0))
	_canvas.put_str_char(mx + 2, my, ")", moon_col)
	_canvas.put_str_char(mx - 1, my + 1, "`", moon_col)
	_canvas.put_str_char(mx, my + 1, "-", moon_col)
	_canvas.put_str_char(mx + 1, my + 1, "'", moon_col)

	# Échelle de descente au seuil Sud
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	var ladder_col: Color = Color(0.54, 0.42, 0.30, 1.0)
	for ry: int in range(-1, 2):
		_canvas.put_str_char(ex_c - 2, ey_c + ry, "|", ladder_col)
		_canvas.put_str_char(ex_c - 1, ey_c + ry, "=", ladder_col)
		_canvas.put_str_char(ex_c, ey_c + ry, "=", ladder_col)
		_canvas.put_str_char(ex_c + 1, ey_c + ry, "=", ladder_col)
		_canvas.put_str_char(ex_c + 2, ey_c + ry, "|", ladder_col)


func _draw_beam_chime_carving(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Poutre principale au-dessus du nid : 3 silhouettes/encoches de cloches gravées dans l'ordre de taille
	# Grande -> Petite -> Moyenne (indice purement visuel, zéro texte d'aide)
	var cx: int = int(round(BEAM_CLUE_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(BEAM_CLUE_POS.y / _canvas.cell_h)) - origin_cy

	var beam_lo: Color = Color(0.32, 0.22, 0.14, 1.0).lerp(Color(0.68, 0.46, 0.24, 1.0), 0.34 * l_flick)
	var carve_hi: Color = Color(0.96, 0.80, 0.46, 1.0) * (0.92 + 0.08 * l_flick)

	var lines: PackedStringArray = PackedStringArray([
		"========================================",
		"|    .---.                             |",
		"|   / ::: \\                  .-.       |",
		"|   | ::# |       ._.       / : \\      |",
		"|   `=(O)='       (*)       ==o==      |",
		"========================================"
	])
	var sh: int = lines.size()
	var sw: int = lines[0].length()
	var x0: int = cx - sw / 2
	var y0: int = cy - 2

	for ry: int in range(sh):
		var line: String = lines[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				_canvas.clear_cell(px, py)
				continue
			var is_carving: bool = (ry >= 1 and ry <= 4 and rx >= 2 and rx <= sw - 3)
			_canvas.put_str_char(px, py, ch, carve_hi if is_carving else beam_lo)


func _draw_hanging_lantern(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	var cx: int = int(round(LANTERN_POS.x / _canvas.cell_w)) - origin_cx
	var cy: int = int(round(LANTERN_POS.y / _canvas.cell_h)) - origin_cy
	var iron: Color = Color(0.46, 0.42, 0.44, 1.0)
	var flame: Color = Color(1.36, 0.96, 0.42, 1.0) * l_flick
	_canvas.put_str_char(cx, cy - 2, "|", iron)
	_canvas.put_str_char(cx - 1, cy - 1, ".", iron)
	_canvas.put_str_char(cx, cy - 1, "^", iron)
	_canvas.put_str_char(cx + 1, cy - 1, ".", iron)
	_canvas.put_str_char(cx - 1, cy, "[", iron)
	_canvas.put_str_char(cx, cy, "*", flame)
	_canvas.put_str_char(cx + 1, cy, "]", iron)
	_canvas.put_str_char(cx - 1, cy + 1, "`", iron)
	_canvas.put_str_char(cx, cy + 1, "-", iron)
	_canvas.put_str_char(cx + 1, cy + 1, "'", iron)


func _draw_snowy_owl(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Grand harfang des neiges perché sur une poutre (cligne doucement des yeux & tourne légèrement la tête)
	var frozen: bool = _bird_freeze_timer > 0.0
	var cycle: float = fmod(_sim_time, 6.2)
	var f_idx: int = 0
	if not frozen:
		if cycle > 2.6 and cycle < 2.95:
			f_idx = 1 # clignement doux
		elif cycle > 4.2 and cycle < 5.6:
			f_idx = 2 # léger tour de tête
	var facing_right: bool = (fmod(_sim_time, 12.4) > 8.6) if not frozen else false
	var pair: Array = WinterfallSprites.get_snowy_owl_frame(facing_right, f_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_snowy_owl_palette()

	var cx: int = int(round(OWL_PERCH_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(OWL_PERCH_POS.y / _canvas.cell_h)) - origin_cy

	# Poutre-perchoir sous le harfang
	var perch_col: Color = Color(0.36, 0.25, 0.16, 1.0)
	for px: int in range(cx - 10, cx + 11):
		_canvas.put_str_char(px, base_y + 1, "=", perch_col)

	_blit_masked_sprite(art, mask, palette, cx, base_y, l_flick, 0.14)


func _draw_nest_and_finches(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Grand nid tissé de brindilles, plumes et bouts de papier + 2 petits oiseaux d'hiver
	var cx: int = int(round(NEST_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NEST_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var twig_lo: Color = Color(0.38, 0.26, 0.16, 1.0).lerp(Color(0.76, 0.54, 0.30, 1.0), 0.25 * l_flick)
	var twig_hi: Color = Color(0.56, 0.40, 0.24, 1.0).lerp(Color(0.92, 0.68, 0.38, 1.0), 0.25 * l_flick)
	var paper_col: Color = Color(0.88, 0.84, 0.72, 1.0)

	var nest_art: PackedStringArray = PackedStringArray([
		"  .-~\\/~~\\/~-~\\/~~\\/~-.  ",
		" (###/=[=]\\####/=[=]\\##) ",
		"  \\~~\\####/~~~~\\####/~/  ",
		"   `------------------'  "
	])
	var x0: int = cx - nest_art[0].length() / 2
	var y0: int = base_y - 1
	for ry: int in range(nest_art.size()):
		var line: String = nest_art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = paper_col if (ch == "[" or ch == "]" or ch == "=") else (twig_lo if ch == "#" else twig_hi)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)

	# 2 petits oiseaux d'hiver blottis dans le nid (un bouvreuil rouge doux, une mésange ambre doux)
	var frozen: bool = _bird_freeze_timer > 0.0
	var f1: int = 0 if frozen else (int(_sim_time * 0.95) % 2)
	var f2: int = 0 if frozen else (int(_sim_time * 0.75 + 1.0) % 2)

	var p1: Array = WinterfallSprites.get_finch_frame(true, f1)
	var cx1: int = int(round(FINCH_LEFT_POS.x / _canvas.cell_w)) - origin_cx
	var by1: int = int(round(FINCH_LEFT_POS.y / _canvas.cell_h)) - origin_cy
	_blit_masked_sprite(p1[0] as PackedStringArray, p1[1] as PackedStringArray, WinterfallSprites.get_finch_palette(false), cx1, by1, l_flick, 0.16)

	var p2: Array = WinterfallSprites.get_finch_frame(false, f2)
	var cx2: int = int(round(FINCH_RIGHT_POS.x / _canvas.cell_w)) - origin_cx
	var by2: int = int(round(FINCH_RIGHT_POS.y / _canvas.cell_h)) - origin_cy
	_blit_masked_sprite(p2[0] as PackedStringArray, p2[1] as PackedStringArray, WinterfallSprites.get_finch_palette(true), cx2, by2, l_flick, 0.16)


func _blit_masked_sprite(
	art: PackedStringArray,
	mask: PackedStringArray,
	palette: Dictionary,
	cx: int,
	base_y: int,
	l_flick: float,
	warm_mix: float
) -> void:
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
			var base_c: Color = palette.get(zone, Color.WHITE) as Color
			var col: Color = base_c.lerp(Color(1.0, 0.80, 0.46, 1.0), warm_mix * l_flick)
			_canvas.put_str_char(x0 + rx, py, ch, col)


func _draw_nest_pages(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Pages arrachées d'un carnet dépassant du bord du nid (sanctuary_nest_pages)
	var cx: int = int(round(NEST_PAGES_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NEST_PAGES_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(NEST_PAGES_CLUE_ID)
	var pulse: float = 0.92 if found else (1.0 + 0.12 * sin(_sim_time * 2.5))
	var paper: Color = Color(0.82, 0.78, 0.68, 1.0) if found else (Color(1.16, 1.08, 0.86, 1.0) * pulse)
	var ink: Color = Color(0.46, 0.44, 0.56, 1.0).lerp(Color(0.76, 0.64, 0.44, 1.0), 0.35 * l_flick)

	var lines: PackedStringArray = PackedStringArray([
		" .-----. ",
		" |~---~| ",
		" `-----' "
	])
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = ink if (ry == 1 and (ch == "~" or ch == "-")) else paper
			_canvas.put_str_char(cx - 4 + rx, base_y - 2 + ry, ch, col)


func _draw_bellkeeper_notebook(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Petit cahier du sonneur posé près de la trappe (sanctuary_bellkeeper_note)
	var cx: int = int(round(BELLKEEPER_NOTE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BELLKEEPER_NOTE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(BELLKEEPER_CLUE_ID)
	var pulse: float = 0.92 if found else (1.0 + 0.12 * sin(_sim_time * 2.8))
	var cover: Color = Color(0.54, 0.34, 0.24, 1.0).lerp(Color(0.92, 0.68, 0.38, 1.0), 0.34 * l_flick)
	var pages: Color = Color(0.84, 0.80, 0.70, 1.0) if found else (Color(1.16, 1.08, 0.86, 1.0) * pulse)

	var lines: PackedStringArray = PackedStringArray([
		" .====-. ",
		" |[===]| ",
		" `====-' "
	])
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = pages if (ch == "=" or ch == "-") else cover
			_canvas.put_str_char(cx - 4 + rx, base_y - 2 + ry, ch, col)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	l_flick: float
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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.30 * l_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.26 * l_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_birds_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(BIRDS_DIALOGUE_ID), "")


func _on_nest_pages_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(NEST_PAGES_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(NEST_PAGES_CLUE_ID),
		GameState.get_dialogue_tag(NEST_PAGES_CLUE_ID, is_new)
	)


func _on_bellkeeper_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(BELLKEEPER_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(BELLKEEPER_CLUE_ID),
		GameState.get_dialogue_tag(BELLKEEPER_CLUE_ID, is_new)
	)
