extends Node2D

## Intérieur Zone 2 : Le Terrier des lapins en Pure-ASCII TrueColor (terre douce, racines courbes, mousse/paille chaude, 0 HUD).
## 2 lapins blottis (snow & fawn) qui remuent doucement les oreilles + 2 indices : rabbit_watch (23h42) & rabbit_ticket (24 déc. 06h15).

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 126.0)
const RABBITS_WORLD_POS: Vector2 = Vector2(-6.0, -36.0)
const WATCH_WORLD_POS: Vector2 = Vector2(-128.0, 32.0)
const TICKET_WORLD_POS: Vector2 = Vector2(126.0, 22.0)
const LANTERN_GLOW_POS: Vector2 = Vector2(0.0, -96.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 170.0)

const WATCH_CLUE_ID: String = "rabbit_watch"
const TICKET_CLUE_ID: String = "rabbit_ticket"
const RABBIT_DIALOGUE_ID: String = "rabbit_observe"

const FLOOR_GLYPHS: PackedInt32Array = [46, 44, 58, 126, 45, 39, 44, 46]
const WALL_GLYPHS: PackedInt32Array = [35, 37, 64, 61, 35, 38]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _rabbit_freeze_timer: float = 0.0
var _rabbit_freeze_cooldown: float = 6.0
var _dust_motes: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.2


func _ready() -> void:
	GameState.set_current_zone("rabbit_warren")

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = -380
		_camera.limit_right = 380
		_camera.limit_top = -250
		_camera.limit_bottom = 260
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.043, 0.027, 0.018, 1.0) # #0b0705 terre sombre chaleureuse
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_dust_motes()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("warren_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("warren_enter"):
				_thought_overlay.show_thought(
					"« Un nid de paille et de mousse sous les racines… Ils ont rapporté de petits objets du dehors. »",
					4.8
				)

	_update_rabbits_and_particles(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -142.0), "size": Vector2(540.0, 32.0)},
		{"pos": Vector2(-258.0, -6.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(258.0, -6.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(-156.0, 134.0), "size": Vector2(220.0, 30.0)},
		{"pos": Vector2(156.0, 134.0), "size": Vector2(220.0, 30.0)},
		{"pos": Vector2(-60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 212.0), "size": Vector2(140.0, 24.0)},
		{"pos": Vector2(-212.0, -108.0), "size": Vector2(92.0, 56.0)},
		{"pos": Vector2(212.0, -108.0), "size": Vector2(92.0, 56.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Collision + interaction des 2 lapins blottis au fond
	var rab_body: StaticBody2D = StaticBody2D.new()
	rab_body.collision_layer = 1
	rab_body.collision_mask = 0
	rab_body.position = RABBITS_WORLD_POS
	var r_cs: CollisionShape2D = CollisionShape2D.new()
	var r_rect: RectangleShape2D = RectangleShape2D.new()
	r_rect.size = Vector2(128.0, 44.0)
	r_cs.shape = r_rect
	r_cs.position = Vector2(0.0, -16.0)
	rab_body.add_child(r_cs)
	_colliders_root.add_child(rab_body)

	var rab_interact: Interactable = Interactable.new()
	rab_interact.name = "RabbitsInteractable"
	rab_interact.position = RABBITS_WORLD_POS + Vector2(0.0, 18.0)
	rab_interact.prompt_text = "[E]"
	rab_interact.prompt_offset = Vector2(0.0, -124.0)
	rab_interact.warm_theme = true
	rab_interact.interaction_radius = 66.0
	rab_interact.interacted.connect(_on_rabbits_interacted)
	add_child(rab_interact)

	# Indice 1 : montre à gousset figée à 23h42
	var watch_interact: Interactable = Interactable.new()
	watch_interact.name = "WatchInteractable"
	watch_interact.position = WATCH_WORLD_POS
	watch_interact.prompt_text = "[E]"
	watch_interact.prompt_offset = Vector2(0.0, -48.0)
	watch_interact.warm_theme = true
	watch_interact.interaction_radius = 58.0
	watch_interact.interacted.connect(_on_watch_interacted)
	add_child(watch_interact)

	# Indice 2 : billet de train froissé du 24 décembre 06h15
	var ticket_interact: Interactable = Interactable.new()
	ticket_interact.name = "TicketInteractable"
	ticket_interact.position = TICKET_WORLD_POS
	ticket_interact.prompt_text = "[E]"
	ticket_interact.prompt_offset = Vector2(0.0, -52.0)
	ticket_interact.warm_theme = true
	ticket_interact.interaction_radius = 58.0
	ticket_interact.interacted.connect(_on_ticket_interacted)
	add_child(ticket_interact)

	# Portail de sortie ramenant exactement devant le terrier dans Hamlet
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E]"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 52.0
	exit_portal.target_scene = "res://scenes/Hamlet.tscn"
	exit_portal.target_zone = "hamlet"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(-780.0, 192.0)
	exit_portal.fade_duration = 0.5
	add_child(exit_portal)


func _init_dust_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 94213
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	for i: int in range(24):
		_dust_motes.append({
			"x": rng.randf_range(-215.0, 215.0),
			"y": rng.randf_range(-125.0, 118.0),
			"vy": -rng.randf_range(5.0, 12.0),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_rabbits_and_particles(dt: float) -> void:
	var close_to_rabbits: bool = _player.global_position.distance_to(RABBITS_WORLD_POS) < 120.0
	if _rabbit_freeze_timer > 0.0:
		_rabbit_freeze_timer -= dt
	elif close_to_rabbits:
		_rabbit_freeze_cooldown -= dt
		if _rabbit_freeze_cooldown <= 0.0:
			_rabbit_freeze_timer = 0.85
			_rabbit_freeze_cooldown = randf_range(8.0, 13.0)

	for mote: Dictionary in _dust_motes:
		var my: float = (mote["y"] as float) + (mote["vy"] as float) * dt
		var mx: float = (mote["x"] as float) + sin(_sim_time * 0.85 + (mote["phase"] as float)) * 6.5 * dt
		if my < -128.0:
			my = 120.0
		mote["x"] = mx
		mote["y"] = my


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

	var g_flick: float = 0.90 + 0.06 * sin(_sim_time * 2.5) + 0.04 * cos(_sim_time * 5.2)
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var l_gx: float = LANTERN_GLOW_POS.x / cw
	var l_gy: float = LANTERN_GLOW_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. CHAMBRE DU TERRIER (terre douce, racines courbes, tapis mousse/paille)
	_draw_warren_chamber(origin_cx, origin_cy, l_gx, l_gy, g_flick, e_gx, e_gy, torch_x, torch_y, t_flick)

	# 2. Y-SORT : 2 lapins blottis, montre à gousset, billet de train et joueur flottant
	var entities: Array[Dictionary] = [
		{"y": RABBITS_WORLD_POS.y, "type": 0},
		{"y": WATCH_WORLD_POS.y, "type": 1},
		{"y": TICKET_WORLD_POS.y, "type": 2},
		{"y": player_pos.y, "type": 3}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 3:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, g_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_nestled_rabbits(origin_cx, origin_cy, g_flick)
			1:
				_draw_pocket_watch(origin_cx, origin_cy, g_flick)
			2:
				_draw_train_ticket(origin_cx, origin_cy, g_flick)
	_canvas.mark_foreground = false

	# 3. POUSSIÈRES DE PAILLE FLOTTANTES SOUS-PIXEL
	for mote: Dictionary in _dust_motes:
		var sx: float = (mote["x"] as float) - world_tl.x
		var sy: float = (mote["y"] as float) - world_tl.y
		var shimmer: float = 0.5 + 0.5 * sin(_sim_time * 1.6 + (mote["phase"] as float))
		var col: Color = Color(0.50, 0.36, 0.18, 0.80).lerp(Color(0.98, 0.82, 0.46, 0.92), shimmer)
		_canvas.put_floating_char(sx, sy, mote["code"] as int, col, false, false)


func _draw_warren_chamber(
	origin_cx: int,
	origin_cy: int,
	l_gx: float,
	l_gy: float,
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

	var wall_deep: Color = Color(0.22, 0.15, 0.09, 1.0)
	var wall_earth: Color = Color(0.44, 0.29, 0.16, 1.0)
	var floor_earth: Color = Color(0.38, 0.25, 0.14, 1.0)
	var moss_col: Color = Color(0.36, 0.49, 0.24, 1.0)
	var straw_col: Color = Color(0.78, 0.62, 0.28, 1.0)
	var amber_lo: Color = Color(0.88, 0.54, 0.22, 1.0)
	var amber_hi: Color = Color(1.00, 0.86, 0.50, 1.0)
	var exit_cold: Color = Color(0.56, 0.72, 0.94, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var ex: float = world_x / 252.0
			var ey: float = (world_y + 6.0) / 146.0
			var ell: float = ex * ex + ey * ey
			var in_tunnel: bool = absf(world_x) < 54.0 and world_y > 110.0 and world_y < 210.0
			var in_wall_ring: bool = ell >= 1.0 and ell < 1.38
			var in_tunnel_wall: bool = absf(world_x) >= 54.0 and absf(world_x) < 84.0 and world_y > 118.0 and world_y < 214.0

			if ell >= 1.38 and not in_tunnel and not in_tunnel_wall:
				continue

			var dl2: float = ((float(wx) - l_gx) / 34.0) ** 2 + ((float(wy) - l_gy) / 18.0) ** 2
			var glow_l: float = exp(-dl2 * 1.1) * g_flick if dl2 < 3.4 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var glow_t: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 10.0) ** 2 + ((float(wy) - e_gy) / 5.5) ** 2
			var cold_e: float = exp(-de2 * 1.4) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(glow_l * 0.85, glow_t * 0.72), 0.0, 0.92)

			var code: int = 32
			var col: Color
			if in_wall_ring or in_tunnel_wall:
				code = WALL_GLYPHS[hval % WALL_GLYPHS.size()] if hval < 210 else 58
				col = wall_deep.lerp(wall_earth, clampf(0.35 + warm * 0.85, 0.0, 1.0))
			else:
				# Nid de paille chaude autour des lapins + tapis de mousse autour de la montre
				var d_nest: float = Vector2(world_x - RABBITS_WORLD_POS.x, (world_y - RABBITS_WORLD_POS.y) * 1.4).length()
				var d_moss: float = Vector2(world_x - WATCH_WORLD_POS.x, (world_y - WATCH_WORLD_POS.y) * 1.3).length()
				if d_nest < 92.0 and hval < 205:
					code = 126 if (hval % 3 == 0) else (39 if (hval % 3 == 1) else 44) # ~ ' ,
					col = straw_col
				elif d_moss < 78.0 and hval < 195:
					code = 126 if (hval % 2 == 0) else 34 # ~ "
					col = moss_col
				elif hval < 168:
					code = FLOOR_GLYPHS[hval % FLOOR_GLYPHS.size()]
					col = floor_earth
				else:
					continue

				if warm > 0.04:
					col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.62)
				if cold_e > 0.05:
					col = col.lerp(exit_cold, cold_e * 0.72)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Racines courbes au plafond & douce lueur tamisée au fond du terrier
	var gx: int = int(round(LANTERN_GLOW_POS.x / cw)) - origin_cx
	var gy: int = int(round(LANTERN_GLOW_POS.y / ch_h)) - origin_cy
	var root_arch: String = "/~~~\\  .-~~~-.  /~~~\\"
	var root_col: Color = Color(0.54, 0.36, 0.21, 1.0).lerp(Color(0.88, 0.58, 0.28, 1.0), 0.35 * g_flick)
	for i: int in range(root_arch.length()):
		var ch: String = root_arch.substr(i, 1)
		if ch != " ":
			_canvas.put_str_char(gx - 10 + i, gy - 1, ch, root_col)
	var warm_core: Color = Color(1.28, 0.92, 0.44, 1.0) * g_flick
	_canvas.put_str_char(gx - 1, gy, "(", root_col)
	_canvas.put_str_char(gx, gy, "*", warm_core)
	_canvas.put_str_char(gx + 1, gy, ")", root_col)

	# Lueur froide discrète de la sortie sud
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	_canvas.put_str_char(ex_c - 2, ey_c + 1, ".", Color(0.62, 0.78, 0.98, 1.0))
	_canvas.put_str_char(ex_c, ey_c + 1, "~", Color(0.84, 0.92, 1.0, 1.0))
	_canvas.put_str_char(ex_c + 2, ey_c + 1, "*", Color(0.78, 0.88, 1.0, 1.0))


func _draw_nestled_rabbits(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# 2 lapins blottis (un snow à gauche tourné à droite, un fawn à droite tourné à gauche) qui remuent les oreilles
	var frozen: bool = _rabbit_freeze_timer > 0.0
	var f_snow: int = 0 if frozen else (int(_sim_time * 1.15) % 2)
	var f_fawn: int = 0 if frozen else (int(_sim_time * 0.95 + 1.0) % 2)
	_draw_sit_rabbit(RABBITS_WORLD_POS + Vector2(-58.0, 6.0), true, "snow", f_snow, origin_cx, origin_cy, g_flick)
	_draw_sit_rabbit(RABBITS_WORLD_POS + Vector2(58.0, 10.0), false, "fawn", f_fawn, origin_cx, origin_cy, g_flick)


func _draw_sit_rabbit(pos: Vector2, facing_right: bool, variant: String, f_idx: int, origin_cx: int, origin_cy: int, g_flick: float) -> void:
	var pair: Array = WinterfallSprites.get_rabbit_frame(facing_right, false, f_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_rabbit_palette(variant)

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
			var col: Color = (palette.get(zone, palette["W"]) as Color).lerp(Color(1.0, 0.78, 0.44, 1.0), 0.24 * g_flick)
			_canvas.put_str_char(x0 + rx, py, ch, col)


func _draw_pocket_watch(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Montre à gousset figée sur 23h42 dans la mousse tiède (avec un petit éclat doré subtil)
	var cx: int = int(round(WATCH_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WATCH_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(WATCH_CLUE_ID)
	var glint: float = 0.5 + 0.5 * sin(_sim_time * 3.4)

	var brass: Color = Color(0.88, 0.68, 0.28, 1.0).lerp(Color(1.18, 0.94, 0.46, 1.0), 0.45 * g_flick)
	var face: Color = Color(0.92, 0.88, 0.78, 1.0)
	var sparkle: Color = Color(1.42, 1.18, 0.58, 1.0) if (not found and glint > 0.65) else brass

	var lines: PackedStringArray = PackedStringArray([
		"  .-o-. ",
		" ( 12* )",
		"  `---' "
	])
	var x0: int = cx - 4
	var y0: int = base_y - 2
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 6:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var col: Color = sparkle if ch == "*" else (face if (ch == "1" or ch == "2") else brass)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_train_ticket(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Billet de train froissé à moitié grignoté sur les bords
	var cx: int = int(round(TICKET_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TICKET_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(TICKET_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.6) * 0.09)

	var paper: Color = Color(0.86, 0.78, 0.62, 1.0) if found else (Color(1.18, 1.06, 0.80, 1.0) * pulse)
	var ink: Color = Color(0.62, 0.34, 0.24, 1.0).lerp(Color(0.86, 0.52, 0.32, 1.0), 0.25 * g_flick)

	var lines: PackedStringArray = PackedStringArray([
		" .----~ ",
		" | 24 | ",
		" ~----' "
	])
	var x0: int = cx - 4
	var y0: int = base_y - 2
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 5:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var col: Color = ink if (ch == "2" or ch == "4") else paper
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.30 * g_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.28 * g_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_rabbits_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(RABBIT_DIALOGUE_ID), "")


func _on_watch_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(WATCH_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(WATCH_CLUE_ID), GameState.get_dialogue_tag(WATCH_CLUE_ID, is_new))


func _on_ticket_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(TICKET_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(TICKET_CLUE_ID), GameState.get_dialogue_tag(TICKET_CLUE_ID, is_new))
