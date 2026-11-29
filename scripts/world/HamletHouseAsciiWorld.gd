extends Node2D

## Intérieur Zone 2 : Le Chalet Silencieux en Pure-ASCII TrueColor (cheminée allumée, table tiède, carnet, horloge 23:42, fenêtre givrée, 0 HUD).

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 128.0)
const FIREPLACE_POS: Vector2 = Vector2(-132.0, -116.0)
const CLOCK_POS: Vector2 = Vector2(0.0, -118.0)
const WINDOW_POS: Vector2 = Vector2(142.0, -118.0)
const TABLE_POS: Vector2 = Vector2(-72.0, 18.0)
const DIARY_POS: Vector2 = Vector2(144.0, -24.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 174.0)

const TABLE_CLUE_ID: String = "hamlet_table"
const DIARY_CLUE_ID: String = "hamlet_diary"
const CLOCK_DIALOGUE_ID: String = "hamlet_clock"
const WINDOW_DIALOGUE_ID: String = "hamlet_window"

const ROOM_HALF_W: float = 264.0
const ROOM_TOP_Y: float = -124.0
const ROOM_BOT_Y: float = 166.0

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0
var _hearth_sparks: Array[Dictionary] = []
var _bowl_steam: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.25


func _ready() -> void:
	GameState.set_current_zone("hamlet_house")
	_rng.randomize()

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = -400
		_camera.limit_right = 400
		_camera.limit_top = -260
		_camera.limit_bottom = 260
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.050, 0.030, 0.018, 1.0) # #0d0805 bois sombre chaleureux
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_particles()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("hamlet_house_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("hamlet_house_enter"):
				_thought_overlay.show_thought(
					"« Le feu brûle encore… On dirait que la pièce entière retient son souffle. »",
					4.8
				)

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
		{"pos": Vector2(-160.0, ROOM_BOT_Y + 14.0), "size": Vector2(220.0, 28.0)},
		{"pos": Vector2(160.0, ROOM_BOT_Y + 14.0), "size": Vector2(220.0, 28.0)},
		{"pos": Vector2(0.0, ROOM_BOT_Y + 34.0), "size": Vector2(120.0, 24.0)},
		# Collision table en bois
		{"pos": TABLE_POS + Vector2(0.0, -8.0), "size": Vector2(104.0, 40.0)},
		# Collision petit bureau près de la fenêtre givrée
		{"pos": DIARY_POS + Vector2(0.0, -8.0), "size": Vector2(68.0, 34.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Indice 1 : table dressée encore tiède
	var table_interact: Interactable = Interactable.new()
	table_interact.name = "TableInteractable"
	table_interact.position = TABLE_POS + Vector2(0.0, 12.0)
	table_interact.prompt_text = "[E]"
	table_interact.prompt_offset = Vector2(0.0, -78.0)
	table_interact.warm_theme = true
	table_interact.interaction_radius = 68.0
	table_interact.interacted.connect(_on_table_interacted)
	add_child(table_interact)

	# Indice 2 : carnet ouvert près de la fenêtre givrée
	var diary_interact: Interactable = Interactable.new()
	diary_interact.name = "DiaryInteractable"
	diary_interact.position = DIARY_POS + Vector2(0.0, 14.0)
	diary_interact.prompt_text = "[E]"
	diary_interact.prompt_offset = Vector2(0.0, -72.0)
	diary_interact.warm_theme = true
	diary_interact.interaction_radius = 64.0
	diary_interact.interacted.connect(_on_diary_interacted)
	add_child(diary_interact)

	# Horloge murale silencieuse figée à 23:42
	var clock_interact: Interactable = Interactable.new()
	clock_interact.name = "ClockInteractable"
	clock_interact.position = Vector2(CLOCK_POS.x, ROOM_TOP_Y + 26.0)
	clock_interact.prompt_text = "[E]"
	clock_interact.prompt_offset = Vector2(0.0, -96.0)
	clock_interact.warm_theme = true
	clock_interact.interaction_radius = 56.0
	clock_interact.interacted.connect(_on_clock_interacted)
	add_child(clock_interact)

	# Fenêtre givrée opaque (règle zéro miroir intact)
	var win_interact: Interactable = Interactable.new()
	win_interact.name = "WindowInteractable"
	win_interact.position = Vector2(WINDOW_POS.x, ROOM_TOP_Y + 26.0)
	win_interact.prompt_text = "[E]"
	win_interact.prompt_offset = Vector2(0.0, -94.0)
	win_interact.warm_theme = false
	win_interact.interaction_radius = 54.0
	win_interact.interacted.connect(_on_window_interacted)
	add_child(win_interact)

	# Porte de sortie vers le Premier Hameau (retour exact devant la porte du chalet)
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
	exit_portal.fallback_spawn_position = Vector2(840.0, 198.0)
	exit_portal.fade_duration = 0.5
	add_child(exit_portal)


func _init_particles() -> void:
	for i: int in range(18):
		_hearth_sparks.append(_make_spark(_rng, true))
	for i: int in range(8):
		_bowl_steam.append(_make_steam(_rng, true))


func _make_spark(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(0.8, 1.8)
	var codes: PackedInt32Array = PackedInt32Array([42, 46, 39, 96])
	return {
		"x": FIREPLACE_POS.x + rng.randf_range(-24.0, 24.0),
		"y": FIREPLACE_POS.y - rng.randf_range(8.0, 26.0),
		"vx": rng.randf_range(-8.0, 8.0),
		"vy": -rng.randf_range(22.0, 44.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _make_steam(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.6, 2.8)
	var left_bowl: bool = rng.randf() < 0.5
	return {
		"x": TABLE_POS.x + (-18.0 if left_bowl else 18.0) + rng.randf_range(-4.0, 4.0),
		"y": TABLE_POS.y - 34.0,
		"vx": rng.randf_range(-3.0, 3.0),
		"vy": -rng.randf_range(10.0, 16.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU)
	}


func _update_particles(dt: float) -> void:
	for sp: Dictionary in _hearth_sparks:
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			var fresh: Dictionary = _make_spark(_rng, false)
			for key: Variant in fresh.keys():
				sp[key] = fresh[key]
		else:
			sp["x"] = (sp["x"] as float) + (sp["vx"] as float) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	for st: Dictionary in _bowl_steam:
		st["age"] = (st["age"] as float) + dt
		if (st["age"] as float) >= (st["life"] as float):
			var fresh_st: Dictionary = _make_steam(_rng, false)
			for key: Variant in fresh_st.keys():
				st[key] = fresh_st[key]
		else:
			st["x"] = (st["x"] as float) + ((st["vx"] as float) + sin(_sim_time * 2.4 + (st["phase"] as float)) * 5.0) * dt
			st["y"] = (st["y"] as float) + (st["vy"] as float) * dt


func _hearth_flicker() -> float:
	var t: float = _sim_time
	return 0.90 + 0.07 * sin(t * 4.2) + 0.05 * cos(t * 8.1 + 0.6)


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

	var f_flick: float = _hearth_flicker()
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var f_gx: float = FIREPLACE_POS.x / cw
	var f_gy: float = (FIREPLACE_POS.y + 32.0) / ch_h
	var w_gx: float = WINDOW_POS.x / cw
	var w_gy: float = (WINDOW_POS.y + 32.0) / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. PARQUET BOIS, MURS EN RONDINS, CHEMINÉE ANIMÉE, HORLOGE 23:42, FENÊTRE GIVRÉE
	_draw_chalet_room(origin_cx, origin_cy, f_gx, f_gy, f_flick, w_gx, w_gy, torch_x, torch_y, t_flick)
	_draw_fireplace(origin_cx, origin_cy, f_flick)
	_draw_wall_clock(origin_cx, origin_cy, f_flick)
	_draw_frosted_window(origin_cx, origin_cy)

	# 2. Y-SORT : Table dressée, Bureau/Carnet ouvert, Joueur flottant
	var entities: Array[Dictionary] = [
		{"y": TABLE_POS.y, "type": 0},
		{"y": DIARY_POS.y, "type": 1},
		{"y": player_pos.y, "type": 2}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 2:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, f_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_table_and_bowls(origin_cx, origin_cy, f_flick)
			1:
				_draw_diary_desk(origin_cx, origin_cy, f_flick)
	_canvas.mark_foreground = false

	# 3. ÉTINCELLES DE LA CHEMINÉE & VAPEUR TIÈDE DES BOLS (flottantes sous-pixel)
	for sp: Dictionary in _hearth_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.45, 0.96, 0.34, 1.0).lerp(Color(0.68, 0.24, 0.08, 0.35), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	for st: Dictionary in _bowl_steam:
		var sx: float = (st["x"] as float) - world_tl.x
		var sy: float = (st["y"] as float) - world_tl.y
		var frac: float = clampf((st["age"] as float) / (st["life"] as float), 0.0, 1.0)
		var code: int = 126 if frac < 0.55 else 46 # ~ -> .
		var col: Color = Color(0.95, 0.88, 0.76, 0.78).lerp(Color(0.45, 0.36, 0.28, 0.15), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)


func _draw_chalet_room(
	origin_cx: int,
	origin_cy: int,
	f_gx: float,
	f_gy: float,
	f_flick: float,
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

	var wood_wall_lo: Color = Color(0.28, 0.17, 0.10, 1.0)
	var wood_wall_hi: Color = Color(0.54, 0.34, 0.18, 1.0)
	var plank_col: Color = Color(0.36, 0.22, 0.12, 1.0)
	var rug_col: Color = Color(0.56, 0.23, 0.18, 1.0)
	var amber_lo: Color = Color(0.95, 0.52, 0.18, 1.0)
	var amber_hi: Color = Color(1.00, 0.86, 0.46, 1.0)
	var frost_blue: Color = Color(0.52, 0.70, 0.94, 1.0)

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

			var df2: float = ((float(wx) - f_gx) / 36.0) ** 2 + ((float(wy) - f_gy) / 18.0) ** 2
			var fire_g: float = exp(-df2 * 1.15) * f_flick if df2 < 3.4 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var torch_g: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var dw2: float = ((float(wx) - w_gx) / 18.0) ** 2 + ((float(wy) - w_gy) / 10.0) ** 2
			var frost_g: float = exp(-dw2 * 1.45) * 0.52 if dw2 < 2.4 else 0.0
			var warm: float = clampf(maxf(fire_g, torch_g * 0.75), 0.0, 0.95)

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
				else:
					code = 61 if ((wy & 1) == 0) else 45 # rondins bois = / -
				col = wood_wall_lo.lerp(wood_wall_hi, clampf(0.28 + warm * 0.78, 0.0, 1.0))
			elif is_side_wall or is_bot_wall:
				code = 124 if is_side_wall else 61 # | ou =
				col = wood_wall_lo.lerp(wood_wall_hi, clampf(0.24 + warm * 0.72, 0.0, 1.0))
			else:
				# Tapis tissé devant la cheminée
				var on_rug: bool = absf(world_x - FIREPLACE_POS.x) < 76.0 and world_y > ROOM_TOP_Y + 14.0 and world_y < ROOM_TOP_Y + 86.0
				if on_rug:
					var hval: int = ((wx * 31) ^ (wy * 17)) & 7
					code = 58 if hval < 5 else 42 # : ou *
					col = rug_col
				else:
					# Parquet en lattes horizontales avec joints décalés
					if ((wx + wy * 5) % 9) == 0:
						code = 124 # joint de latte |
					elif ((wx + wy) & 1) == 0:
						code = 45 # -
					else:
						code = 46 # .
					col = plank_col

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.72)
				if frost_g > 0.04:
					col = col.lerp(frost_blue, frost_g * 0.55)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Seuil de porte de sortie au sud (lueur froide du dehors sous la porte)
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	for dx: int in range(-4, 5):
		_canvas.put_str_char(ex_c + dx, ey_c, "=" if absi(dx) == 4 else "~", Color(0.60, 0.78, 0.98, 1.0))


func _draw_fireplace(origin_cx: int, origin_cy: int, f_flick: float) -> void:
	# Cheminée en pierre avec vrai feu ASCII animé
	var cx: int = int(round(FIREPLACE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(FIREPLACE_POS.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = PackedStringArray([
		"  .==============.  ",
		"  |##############|  ",
		"  |## .------. ##|  ",
		"  |## |  ^*^ | ##|  ",
		"  |## | *&#&*| ##|  ",
		"  |## | ==== | ##|  ",
		"  '---'------'---'  "
	])
	var mask: PackedStringArray = PackedStringArray([
		"  MMMMMMMMMMMMMMMM  ",
		"  SSSSSSSSSSSSSSSS  ",
		"  SSS SSSSSSSS SSS  ",
		"  SSS S  FFF S SSS  ",
		"  SSS S FGGGF S SSS ",
		"  SSS S LLLL S SSS  ",
		"  SSSSSSSSSSSSSSSS  "
	])

	var flame_pool: PackedStringArray = PackedStringArray(["^", "*", "&", "~", "#"])
	var mantle_col: Color = Color(0.62, 0.39, 0.21, 1.0)
	var stone_col: Color = Color(0.42, 0.39, 0.44, 1.0).lerp(Color(0.84, 0.50, 0.24, 1.0), 0.38 * f_flick)
	var log_col: Color = Color(0.45, 0.24, 0.12, 1.0).lerp(Color(1.0, 0.44, 0.14, 1.0), 0.55 * f_flick)
	var fire_outer: Color = Color(1.26, 0.52, 0.14, 1.0) * f_flick
	var fire_core: Color = Color(1.52, 1.08, 0.38, 1.0) * f_flick

	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1

	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry]
		var py: int = y0 + ry
		for rx: int in range(mini(line.length(), mline.length())):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			if ch == " ":
				if ry >= 2 and ry <= 5 and rx >= 5 and rx <= 14:
					_canvas.clear_cell(px, py)
				continue
			var mk: String = mline.substr(rx, 1)
			if mk == "G" or mk == "F":
				var a_idx: int = int(_sim_time * 10.0 + float(rx * 3 + ry * 5)) % flame_pool.size()
				_canvas.put_str_char(px, py, flame_pool[a_idx], fire_core if mk == "G" else fire_outer)
			elif mk == "M":
				_canvas.put_str_char(px, py, ch, mantle_col)
			elif mk == "L":
				_canvas.put_str_char(px, py, ch, log_col)
			else:
				_canvas.put_str_char(px, py, ch, stone_col)


func _draw_wall_clock(origin_cx: int, origin_cy: int, f_flick: float) -> void:
	# Horloge murale silencieuse arrêtée à 23:42 (balancier immobile)
	var cx: int = int(round(CLOCK_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(CLOCK_POS.y / _canvas.cell_h)) - origin_cy

	var wood: Color = Color(0.56, 0.36, 0.20, 1.0).lerp(Color(0.84, 0.56, 0.28, 1.0), 0.30 * f_flick)
	var dial: Color = Color(1.06, 0.94, 0.72, 1.0)
	var brass: Color = Color(0.86, 0.68, 0.30, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		" .-------. ",
		" | 23:42 | ",
		" |-------| ",
		" |   |   | ",
		" |   o   | ",
		" '-------' "
	])
	var x0: int = cx - 5
	var y0: int = base_y - 5
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 4 and rx >= 2 and rx <= 8:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var col: Color = dial if (ry == 1 and rx >= 3 and rx <= 7) else (brass if (ch == "o" or (ry == 3 and rx == 5)) else wood)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_frosted_window(origin_cx: int, origin_cy: int) -> void:
	# Fenêtre givrée opaque (zéro miroir intact : on distingue juste la neige qui tombe dehors)
	var cx: int = int(round(WINDOW_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WINDOW_POS.y / _canvas.cell_h)) - origin_cy

	var frame_col: Color = Color(0.52, 0.36, 0.22, 1.0)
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
					# Un flocon pâle qui glisse doucement derrière le givre
					if ((rx * 7 + ry + snow_step) % 11) == 0:
						_canvas.put_str_char(px, py, ".", snow_out)
					else:
						_canvas.clear_cell(px, py)
				else:
					_canvas.put_str_char(px, py, ch, frost_hi if (ch == "*" or ch == "~") else frost_lo)


func _draw_table_and_bowls(origin_cx: int, origin_cy: int, f_flick: float) -> void:
	# Table dressée : 2 bols encore tièdes + chaise poussée à la hâte
	var cx: int = int(round(TABLE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TABLE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(TABLE_CLUE_ID)

	var wood: Color = Color(0.58, 0.38, 0.22, 1.0).lerp(Color(0.90, 0.60, 0.30, 1.0), 0.38 * f_flick)
	var bowl_col: Color = Color(0.88, 0.80, 0.68, 1.0) if found else Color(1.16, 1.04, 0.82, 1.0)
	var chair_col: Color = Color(0.46, 0.30, 0.18, 1.0).lerp(Color(0.76, 0.48, 0.24, 1.0), 0.30 * f_flick)

	var lines: PackedStringArray = PackedStringArray([
		"  .----------.   | ",
		" / (__)  (__) \\ /| ",
		"|==============| | ",
		" |            |  ` ",
		" |            |    "
	])
	var x0: int = cx - 9
	var y0: int = base_y - 4
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 13:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if rx >= 15:
				col = chair_col
			elif ry == 1 and (ch == "(" or ch == ")" or ch == "_"):
				col = bowl_col
			else:
				col = wood
			_canvas.put_str_char(px, py, ch, col)


func _draw_diary_desk(origin_cx: int, origin_cy: int, f_flick: float) -> void:
	# Petit bureau près de la fenêtre givrée avec le carnet ouvert (hamlet_diary)
	var cx: int = int(round(DIARY_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(DIARY_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(DIARY_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.8) * 0.10)

	var desk: Color = Color(0.50, 0.33, 0.19, 1.0).lerp(Color(0.82, 0.54, 0.28, 1.0), 0.30 * f_flick)
	var page: Color = Color(0.88, 0.80, 0.64, 1.0) if found else (Color(1.24, 1.12, 0.82, 1.0) * pulse)

	var lines: PackedStringArray = PackedStringArray([
		" .__==/\\==__. ",
		" |  ~-||-~  | ",
		" |==========| ",
		"  |        |  "
	])
	var x0: int = cx - 7
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 11:
					_canvas.clear_cell(px, py)
				continue
			var is_book: bool = (ry <= 1 and rx >= 4 and rx <= 9)
			_canvas.put_str_char(px, py, ch, page if is_book else desk)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	f_flick: float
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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.30 * f_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.28 * f_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_table_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(TABLE_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(TABLE_CLUE_ID), GameState.get_dialogue_tag(TABLE_CLUE_ID, is_new))


func _on_diary_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(DIARY_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(DIARY_CLUE_ID), GameState.get_dialogue_tag(DIARY_CLUE_ID, is_new))


func _on_clock_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(CLOCK_DIALOGUE_ID), "")


func _on_window_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(WINDOW_DIALOGUE_ID), "")
