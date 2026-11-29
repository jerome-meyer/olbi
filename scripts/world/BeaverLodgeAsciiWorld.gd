extends Node2D

## Intérieur Biome 3 : La Hutte des Castors en Pure-ASCII TrueColor (zéro HUD).
## Parois de bois entrelacé et pierres sombres, tapis de mousse/copeaux ocre, petit bassin d'eau sombre
## libre de glace au fond, 2 castors animés (un assis près de l'eau, l'autre assoupi),
## 3 galets gravés (~ ^ o) en indice purement visuel sans texte, et 2 objets inspectables (beaver_compass, beaver_note).

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 124.0)
const POOL_WORLD_POS: Vector2 = Vector2(-10.0, -78.0)
const BEAVER_SIT_POS: Vector2 = Vector2(-94.0, -32.0)
const BEAVER_SLEEP_POS: Vector2 = Vector2(96.0, -26.0)
const PEBBLES_WORLD_POS: Vector2 = Vector2(0.0, 2.0)
const COMPASS_WORLD_POS: Vector2 = Vector2(128.0, 32.0)
const NOTE_WORLD_POS: Vector2 = Vector2(-128.0, 88.0)
const HEARTH_GLOW_POS: Vector2 = Vector2(0.0, -104.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 170.0)

const COMPASS_CLUE_ID: String = "beaver_compass"
const NOTE_CLUE_ID: String = "beaver_note"
const BEAVER_DIALOGUE_ID: String = "beaver_observe"

const FLOOR_GLYPHS: PackedInt32Array = [46, 44, 39, 126, 45, 46, 44]
const BRANCH_GLYPHS: PackedInt32Array = [61, 47, 92, 35, 45, 61]
const STONE_GLYPHS: PackedInt32Array = [79, 111, 64, 58, 79]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _beaver_freeze_timer: float = 0.0
var _beaver_freeze_cooldown: float = 7.0
var _dust_motes: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.15


func _ready() -> void:
	GameState.set_current_zone("beaver_lodge")

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = -380
		_camera.limit_right = 380
		_camera.limit_top = -250
		_camera.limit_bottom = 260
		_camera.reset_smoothing()

	_canvas.bg_color = Color(0.043, 0.027, 0.018, 1.0) # #0b0705 bois sombre & mousse tiède
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_dust_motes()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("beaver_lodge_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("beaver_lodge_enter"):
				_thought_overlay.show_thought(
					"« L'odeur du bois humide et de la mousse tiède… Ici, même l'eau du bassin n'a pas gelé. »",
					4.8
				)

	_update_beavers_and_particles(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -142.0), "size": Vector2(540.0, 32.0)},
		{"pos": Vector2(-262.0, -6.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(262.0, -6.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(-158.0, 134.0), "size": Vector2(224.0, 30.0)},
		{"pos": Vector2(158.0, 134.0), "size": Vector2(224.0, 30.0)},
		{"pos": Vector2(-60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 212.0), "size": Vector2(140.0, 24.0)},
		{"pos": Vector2(-216.0, -108.0), "size": Vector2(92.0, 56.0)},
		{"pos": Vector2(216.0, -108.0), "size": Vector2(92.0, 56.0)},
		# Bassin d'eau sombre au fond + 2 castors
		{"pos": POOL_WORLD_POS, "size": Vector2(138.0, 54.0)},
		{"pos": BEAVER_SIT_POS + Vector2(0.0, -12.0), "size": Vector2(82.0, 38.0)},
		{"pos": BEAVER_SLEEP_POS + Vector2(0.0, -10.0), "size": Vector2(84.0, 36.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Observation discrète des 2 castors (côté gauche près du bassin)
	var beavers_interact: Interactable = Interactable.new()
	beavers_interact.name = "BeaversInteractable"
	beavers_interact.position = BEAVER_SIT_POS + Vector2(6.0, 22.0)
	beavers_interact.prompt_text = "[E]"
	beavers_interact.prompt_offset = Vector2(0.0, -96.0)
	beavers_interact.warm_theme = true
	beavers_interact.interaction_radius = 64.0
	beavers_interact.interacted.connect(_on_beavers_interacted)
	add_child(beavers_interact)

	# Indice 2/2 : pierre gravée & galets devant le bassin (^ = 2)
	var pebbles_interact: Interactable = Interactable.new()
	pebbles_interact.name = "PebblesInteractable"
	pebbles_interact.position = PEBBLES_WORLD_POS + Vector2(0.0, 10.0)
	pebbles_interact.prompt_text = "[E]"
	pebbles_interact.prompt_offset = Vector2(0.0, -52.0)
	pebbles_interact.warm_theme = true
	pebbles_interact.interaction_radius = 58.0
	pebbles_interact.interacted.connect(_on_pebbles_interacted)
	add_child(pebbles_interact)

	# Objet inspectable 1 : boussole en laiton figée vers le Col (beaver_compass)
	var compass_interact: Interactable = Interactable.new()
	compass_interact.name = "CompassInteractable"
	compass_interact.position = COMPASS_WORLD_POS
	compass_interact.prompt_text = "[E]"
	compass_interact.prompt_offset = Vector2(0.0, -52.0)
	compass_interact.warm_theme = true
	compass_interact.interaction_radius = 60.0
	compass_interact.interacted.connect(_on_compass_interacted)
	add_child(compass_interact)

	# Objet inspectable 2 : page humide pliée sous la mousse (beaver_note)
	var note_interact: Interactable = Interactable.new()
	note_interact.name = "NoteInteractable"
	note_interact.position = NOTE_WORLD_POS
	note_interact.prompt_text = "[E]"
	note_interact.prompt_offset = Vector2(0.0, -50.0)
	note_interact.warm_theme = true
	note_interact.interaction_radius = 60.0
	note_interact.interacted.connect(_on_note_interacted)
	add_child(note_interact)

	# Portail de sortie ramenant devant la hutte sur les berges du Lac Miroir
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E]"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 54.0
	exit_portal.target_scene = "res://scenes/MirrorLake.tscn"
	exit_portal.target_zone = "mirror_lake"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(-40.0, 196.0)
	exit_portal.fade_duration = 0.5
	add_child(exit_portal)


func _init_dust_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 381223
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	for i: int in range(22):
		_dust_motes.append({
			"x": rng.randf_range(-215.0, 215.0),
			"y": rng.randf_range(-120.0, 118.0),
			"vy": -rng.randf_range(4.5, 10.5),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_beavers_and_particles(dt: float) -> void:
	var close_to_beavers: bool = _player.global_position.distance_to(Vector2(0.0, -28.0)) < 130.0
	if _beaver_freeze_timer > 0.0:
		_beaver_freeze_timer -= dt
	elif close_to_beavers:
		_beaver_freeze_cooldown -= dt
		if _beaver_freeze_cooldown <= 0.0:
			_beaver_freeze_timer = 0.90
			_beaver_freeze_cooldown = randf_range(8.5, 14.0)

	for mote: Dictionary in _dust_motes:
		var my: float = (mote["y"] as float) + (mote["vy"] as float) * dt
		var mx: float = (mote["x"] as float) + sin(_sim_time * 0.8 + (mote["phase"] as float)) * 5.5 * dt
		if my < -126.0:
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

	var g_flick: float = 0.90 + 0.06 * sin(_sim_time * 2.3) + 0.04 * cos(_sim_time * 4.9)
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var h_gx: float = HEARTH_GLOW_POS.x / cw
	var h_gy: float = HEARTH_GLOW_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (36.0 if _player.facing_right else -36.0)) / cw
	var torch_y: float = (player_pos.y - 124.0) / ch_h

	# 1. CHAMBRE DE LA HUTTE : parois bois entrelacé & pierres sombres, tapis mousse/copeaux ocre, bassin d'eau sombre
	_draw_lodge_chamber(origin_cx, origin_cy, h_gx, h_gy, g_flick, e_gx, e_gy, torch_x, torch_y, t_flick)

	# 2. Y-SORT : 2 castors, 3 galets gravés (~ ^ o), boussole laiton, page humide, joueur flottant
	var entities: Array[Dictionary] = [
		{"y": BEAVER_SIT_POS.y, "type": 0},
		{"y": BEAVER_SLEEP_POS.y, "type": 1},
		{"y": PEBBLES_WORLD_POS.y, "type": 2},
		{"y": COMPASS_WORLD_POS.y, "type": 3},
		{"y": NOTE_WORLD_POS.y, "type": 4},
		{"y": player_pos.y, "type": 5}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 5:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, g_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_sitting_beaver(origin_cx, origin_cy, g_flick)
			1:
				_draw_sleeping_beaver(origin_cx, origin_cy, g_flick)
			2:
				_draw_engraved_pebbles(origin_cx, origin_cy, g_flick)
			3:
				_draw_brass_compass(origin_cx, origin_cy, g_flick)
			4:
				_draw_damp_note(origin_cx, origin_cy, g_flick)
	_canvas.mark_foreground = false

	# 3. POUSSIÈRES DE COPEAUX & VAPEUR TIÈDE FLOTTANTES SOUS-PIXEL
	for mote: Dictionary in _dust_motes:
		var sx: float = (mote["x"] as float) - world_tl.x
		var sy: float = (mote["y"] as float) - world_tl.y
		var shimmer: float = 0.5 + 0.5 * sin(_sim_time * 1.5 + (mote["phase"] as float))
		var col: Color = Color(0.54, 0.38, 0.18, 0.78).lerp(Color(0.96, 0.78, 0.42, 0.90), shimmer)
		_canvas.put_floating_char(sx, sy, mote["code"] as int, col, false, false)


func _draw_lodge_chamber(
	origin_cx: int,
	origin_cy: int,
	h_gx: float,
	h_gy: float,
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

	var wood_deep: Color = Color(0.24, 0.15, 0.09, 1.0)
	var wood_warm: Color = Color(0.50, 0.33, 0.18, 1.0)
	var stone_dark: Color = Color(0.22, 0.24, 0.30, 1.0)
	var stone_lit: Color = Color(0.42, 0.38, 0.34, 1.0)
	var chip_ochre: Color = Color(0.64, 0.44, 0.21, 1.0)
	var moss_ochre: Color = Color(0.44, 0.48, 0.22, 1.0)
	var water_deep: Color = Color(0.06, 0.14, 0.24, 1.0)
	var water_ripple: Color = Color(0.18, 0.34, 0.48, 1.0)
	var water_rim: Color = Color(0.32, 0.34, 0.38, 1.0)
	var amber_lo: Color = Color(0.88, 0.54, 0.20, 1.0)
	var amber_hi: Color = Color(1.00, 0.84, 0.46, 1.0)
	var exit_cold: Color = Color(0.48, 0.68, 0.90, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		var row_dst: int = y * c_count
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var ex: float = world_x / 256.0
			var ey: float = (world_y + 6.0) / 148.0
			var ell: float = ex * ex + ey * ey
			var in_tunnel: bool = absf(world_x) < 54.0 and world_y > 110.0 and world_y < 210.0
			var in_wall_ring: bool = ell >= 1.0 and ell < 1.38
			var in_tunnel_wall: bool = absf(world_x) >= 54.0 and absf(world_x) < 84.0 and world_y > 118.0 and world_y < 214.0

			if ell >= 1.38 and not in_tunnel and not in_tunnel_wall:
				continue

			var dh2: float = ((float(wx) - h_gx) / 36.0) ** 2 + ((float(wy) - h_gy) / 18.0) ** 2
			var glow_h: float = exp(-dh2 * 1.1) * g_flick if dh2 < 3.4 else 0.0
			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 12.0) ** 2
			var glow_t: float = exp(-dt2 * 1.35) * t_flick if dt2 < 2.6 else 0.0
			var de2: float = ((float(wx) - e_gx) / 10.0) ** 2 + ((float(wy) - e_gy) / 5.5) ** 2
			var cold_e: float = exp(-de2 * 1.4) if de2 < 2.2 else 0.0
			var warm: float = clampf(maxf(glow_h * 0.85, glow_t * 0.72), 0.0, 0.92)

			var code: int = 32
			var col: Color
			if in_wall_ring or in_tunnel_wall:
				# Parois de bois entrelacé et pierres sombres
				var is_stone: bool = ((wx + wy * 2) % 5) == 0 or (hval > 180)
				if is_stone:
					code = STONE_GLYPHS[hval % STONE_GLYPHS.size()]
					col = stone_dark.lerp(stone_lit, clampf(0.28 + warm * 0.75, 0.0, 1.0))
				else:
					code = BRANCH_GLYPHS[hval % BRANCH_GLYPHS.size()]
					col = wood_deep.lerp(wood_warm, clampf(0.32 + warm * 0.80, 0.0, 1.0))
			else:
				# Petit bassin d'eau sombre libre de glace au fond de la hutte
				var px_p: float = (world_x - POOL_WORLD_POS.x) / 68.0
				var py_p: float = (world_y - POOL_WORLD_POS.y) / 34.0
				var pool_r: float = px_p * px_p + py_p * py_p
				if pool_r < 1.0:
					var wave: float = sin(sqrt(pool_r) * 10.0 - _sim_time * 1.4 + float(wx) * 0.15)
					if wave > 0.45 and ((wx + wy) % 2) == 0:
						code = 126 # ~
						col = water_ripple.lerp(amber_hi, warm * 0.34)
					elif hval < 52:
						code = 45 if hval < 28 else 46 # - ou .
						col = water_deep.lerp(water_ripple, 0.45 + warm * 0.25)
					else:
						continue
				elif pool_r < 1.24:
					code = 111 if ((wx + wy) % 3 == 0) else 95 # galets / bord du bassin
					col = water_rim.lerp(amber_lo, warm * 0.35)
				else:
					# Tapis de mousse et copeaux ocre doux
					var d_bed: float = Vector2(world_x - BEAVER_SLEEP_POS.x, (world_y - BEAVER_SLEEP_POS.y) * 1.35).length()
					if d_bed < 86.0 and hval < 185:
						code = 126 if (hval % 3 == 0) else (39 if (hval % 3 == 1) else 44) # ~ ' ,
						col = moss_ochre
					elif hval < 128:
						code = FLOOR_GLYPHS[hval % FLOOR_GLYPHS.size()]
						col = chip_ochre if (hval % 4 != 0) else moss_ochre
					else:
						continue

					if warm > 0.04:
						col = col.lerp(amber_lo.lerp(amber_hi, clampf(warm, 0.0, 1.0)), warm * 0.58)
					if cold_e > 0.05:
						col = col.lerp(exit_cold, cold_e * 0.72)

			var di: int = row_dst + x
			_canvas.chars[di] = code
			_canvas.fg[di] = col

	# Voûte de branches entrelacées & douce lueur chaude au fond
	var gx: int = int(round(HEARTH_GLOW_POS.x / cw)) - origin_cx
	var gy: int = int(round(HEARTH_GLOW_POS.y / ch_h)) - origin_cy
	var arch_str: String = "/===\\  .-=~=-.  /===\\"
	var branch_hi: Color = Color(0.58, 0.38, 0.21, 1.0).lerp(Color(0.92, 0.62, 0.28, 1.0), 0.35 * g_flick)
	for i: int in range(arch_str.length()):
		var ch: String = arch_str.substr(i, 1)
		if ch != " ":
			_canvas.put_str_char(gx - 10 + i, gy - 1, ch, branch_hi)
	var warm_core: Color = Color(1.26, 0.90, 0.42, 1.0) * g_flick
	_canvas.put_str_char(gx - 1, gy, "(", branch_hi)
	_canvas.put_str_char(gx, gy, "*", warm_core)
	_canvas.put_str_char(gx + 1, gy, ")", branch_hi)

	# Seuil froid vers la berge du lac
	var ex_c: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey_c: int = int(round(EXIT_WORLD_POS.y / ch_h)) - origin_cy
	_canvas.put_str_char(ex_c - 2, ey_c + 1, ".", Color(0.54, 0.74, 0.96, 1.0))
	_canvas.put_str_char(ex_c, ey_c + 1, "~", Color(0.76, 0.88, 1.0, 1.0))
	_canvas.put_str_char(ex_c + 2, ey_c + 1, "*", Color(0.72, 0.86, 1.0, 1.0))


func _draw_sitting_beaver(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Castor 1 : assis près du bassin d'eau sombre, bougeant doucement
	var frozen: bool = _beaver_freeze_timer > 0.0
	var f_idx: int = 0 if frozen else (int(_sim_time * 0.72) % 2)
	_draw_beaver_sprite(BEAVER_SIT_POS, true, false, f_idx, origin_cx, origin_cy, g_flick)


func _draw_sleeping_beaver(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Castor 2 : assoupi dans la mousse ocre (respiration lente et paisible)
	var frozen: bool = _beaver_freeze_timer > 0.0
	var f_idx: int = 0 if frozen else (1 if sin(_sim_time * 1.15) > 0.15 else 0)
	_draw_beaver_sprite(BEAVER_SLEEP_POS, false, true, f_idx, origin_cx, origin_cy, g_flick)


func _draw_beaver_sprite(
	pos: Vector2,
	facing_right: bool,
	sleeping: bool,
	f_idx: int,
	origin_cx: int,
	origin_cy: int,
	g_flick: float
) -> void:
	var pair: Array = WinterfallSprites.get_beaver_frame(facing_right, sleeping, f_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_beaver_palette()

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
			var base_c: Color = palette.get(zone, palette["B"]) as Color
			var col: Color = base_c.lerp(Color(1.0, 0.78, 0.44, 1.0), 0.22 * g_flick)
			_canvas.put_str_char(x0 + rx, py, ch, col)


func _draw_engraved_pebbles(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Indice 2/2 bien dégagé au centre devant le bassin : galets & pierre plate gravée « ^ = 2 »
	var cx: int = int(round(PEBBLES_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(PEBBLES_WORLD_POS.y / _canvas.cell_h)) - origin_cy

	var pebble_col: Color = Color(0.60, 0.64, 0.72, 1.0).lerp(Color(0.90, 0.72, 0.46, 1.0), 0.34 * g_flick)
	var glyph_col: Color = Color(0.84, 1.02, 1.18, 1.0).lerp(Color(1.30, 1.02, 0.56, 1.0), 0.36 * g_flick)

	var lines: PackedStringArray = PackedStringArray([
		"  .---------.  ",
		" o|  ^ = 2  |o ",
		"  `---------'  "
	])
	var x0: int = cx - lines[0].length() / 2
	var y0: int = base_y - 2
	# Dégage proprement 1 cellule autour de la pierre pour qu'elle ressorte nettement sur la mousse
	for cy_clr: int in range(y0 - 1, y0 + 4):
		for cx_clr: int in range(x0 - 1, x0 + lines[0].length() + 1):
			_canvas.clear_cell(cx_clr, cy_clr)

	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				continue
			var is_sym: bool = (ry == 1 and (ch == "^" or ch == "=" or ch == "2"))
			_canvas.put_str_char(px, py, ch, glyph_col if is_sym else pebble_col)


func _draw_brass_compass(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Boussole en laiton figée vers le Col (beaver_compass)
	var cx: int = int(round(COMPASS_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(COMPASS_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(COMPASS_CLUE_ID)
	var glint: float = 0.5 + 0.5 * sin(_sim_time * 3.1)

	var brass: Color = Color(0.88, 0.68, 0.28, 1.0).lerp(Color(1.18, 0.94, 0.46, 1.0), 0.42 * g_flick)
	var needle: Color = Color(1.38, 0.56, 0.36, 1.0) if (not found and glint > 0.55) else Color(0.96, 0.46, 0.30, 1.0)
	var face: Color = Color(0.92, 0.88, 0.78, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		"  .-o-. ",
		" (  ^  )",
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
			var col: Color = needle if ch == "^" else (face if ch == "o" else brass)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_damp_note(origin_cx: int, origin_cy: int, g_flick: float) -> void:
	# Page humide pliée à l'abri sous la mousse (beaver_note)
	var cx: int = int(round(NOTE_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NOTE_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(NOTE_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.5) * 0.09)

	var paper: Color = Color(0.82, 0.78, 0.66, 1.0) if found else (Color(1.14, 1.06, 0.84, 1.0) * pulse)
	var ink: Color = Color(0.46, 0.56, 0.64, 1.0).lerp(Color(0.76, 0.68, 0.52, 1.0), 0.35 * g_flick)

	var lines: PackedStringArray = PackedStringArray([
		" .----. ",
		" |~--~| ",
		" `----' "
	])
	var x0: int = cx - 4
	var y0: int = base_y - 2
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = ink if (ry == 1 and (ch == "~" or ch == "-")) else paper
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
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.28 * g_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _on_beavers_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(BEAVER_DIALOGUE_ID), "")


func _on_pebbles_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("beaver_pebbles"), "")


func _on_compass_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(COMPASS_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(COMPASS_CLUE_ID),
		GameState.get_dialogue_tag(COMPASS_CLUE_ID, is_new)
	)


func _on_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(NOTE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(NOTE_CLUE_ID),
		GameState.get_dialogue_tag(NOTE_CLUE_ID, is_new)
	)
