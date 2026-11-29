extends Node2D

## Intérieur : Terrier du renard en Pure-ASCII TrueColor (méthode winterfall.py), palette chaude ambre/ocre et 0 HUD.

const INTERIOR_SPAWN: Vector2 = Vector2(0.0, 128.0)
const FOX_WORLD_POS: Vector2 = Vector2(-108.0, 4.0)
const SCARF_WORLD_POS: Vector2 = Vector2(-52.0, 46.0)
const NOTE_WORLD_POS: Vector2 = Vector2(118.0, -4.0)
const HEARTH_WORLD_POS: Vector2 = Vector2(0.0, -104.0)
const EXIT_WORLD_POS: Vector2 = Vector2(0.0, 172.0)

const SCARF_CLUE_ID: String = "fox_scarf"
const NOTE_CLUE_ID: String = "fox_note"
const FOX_DIALOGUE_ID: String = "fox_observe"

const FLOOR_GLYPHS: PackedInt32Array = [46, 44, 58, 126, 45, 46, 39, 44] # . , : ~ - . ' ,
const WALL_GLYPHS: PackedInt32Array = [35, 37, 64, 61, 35, 38]          # # % @ = # &

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _sim_time: float = 0.0
var _fox_breath_phase: float = 0.0
var _fox_hesitate_timer: float = 0.0
var _fox_hesitate_cooldown: float = 8.0
var _last_fox_breath_t: float = -10.0

var _dust_motes: Array[Dictionary] = []
var _fox_breath_puffs: Array[Dictionary] = []
var _thought_overlay: ThoughtOverlay = null
var _enter_thought_pending: bool = false
var _enter_thought_timer: float = 1.2


func _ready() -> void:
	GameState.set_current_zone("fox_burrow")

	_player.teleport_to(GameState.consume_pending_spawn(INTERIOR_SPAWN))
	_player.footprints_enabled = false

	var cam: Camera2D = _player.get_node("Camera2D") as Camera2D
	if cam != null:
		cam.limit_left = -380
		cam.limit_right = 380
		cam.limit_top = -260
		cam.limit_bottom = 270
		cam.reset_smoothing()

	_canvas.bg_color = Color(0.047, 0.027, 0.016, 1.0) # #0c0704 brun sombre chaleureux
	_dialogue_box.set_theme_mode("warm")

	_build_colliders_and_interactables()
	_init_dust_motes()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("warm")
	_enter_thought_pending = not GameState.has_seen_thought("burrow_enter")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()

	if _enter_thought_pending and not SceneManager.is_transitioning:
		_enter_thought_timer -= dt
		if _enter_thought_timer <= 0.0:
			_enter_thought_pending = false
			if GameState.mark_thought_seen("burrow_enter"):
				_thought_overlay.show_thought(
					"« Il fait si tiède ici... Comme un souvenir qui n'appartiendrait qu'aux autres. »",
					4.8
				)

	_update_fox_and_particles(dt)
	_render_frame()
	_canvas.present()


func _build_colliders_and_interactables() -> void:
	# Murs de la chambre ovale + tunnel sud
	var wall_body: StaticBody2D = StaticBody2D.new()
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	_colliders_root.add_child(wall_body)

	var segments: Array[Dictionary] = [
		{"pos": Vector2(0.0, -152.0), "size": Vector2(540.0, 32.0)},
		{"pos": Vector2(-260.0, -10.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(260.0, -10.0), "size": Vector2(36.0, 290.0)},
		{"pos": Vector2(-156.0, 134.0), "size": Vector2(220.0, 30.0)},
		{"pos": Vector2(156.0, 134.0), "size": Vector2(220.0, 30.0)},
		{"pos": Vector2(-60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(60.0, 174.0), "size": Vector2(26.0, 80.0)},
		{"pos": Vector2(0.0, 212.0), "size": Vector2(140.0, 24.0)},
		{"pos": Vector2(-216.0, -118.0), "size": Vector2(88.0, 58.0)},
		{"pos": Vector2(216.0, -118.0), "size": Vector2(88.0, 58.0)}
	]
	for seg: Dictionary in segments:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = seg["size"] as Vector2
		cs.shape = rect
		cs.position = seg["pos"] as Vector2
		wall_body.add_child(cs)

	# Collision + interaction du renard endormi
	var fox_body: StaticBody2D = StaticBody2D.new()
	fox_body.collision_layer = 1
	fox_body.collision_mask = 0
	fox_body.position = FOX_WORLD_POS
	var fox_cs: CollisionShape2D = CollisionShape2D.new()
	var fox_circle: CircleShape2D = CircleShape2D.new()
	fox_circle.radius = 36.0
	fox_cs.shape = fox_circle
	fox_cs.position = Vector2(0.0, -18.0)
	fox_body.add_child(fox_cs)
	_colliders_root.add_child(fox_body)

	var fox_interact: Interactable = Interactable.new()
	fox_interact.name = "FoxInteractable"
	fox_interact.position = FOX_WORLD_POS
	fox_interact.prompt_text = "[E]"
	fox_interact.prompt_offset = Vector2(0.0, -108.0)
	fox_interact.warm_theme = true
	fox_interact.interaction_radius = 68.0
	fox_interact.interacted.connect(_on_fox_interacted)
	add_child(fox_interact)

	# Indice 1a : l'écharpe en laine sombre roulée contre le flanc du renard
	var scarf_interact: Interactable = Interactable.new()
	scarf_interact.name = "ScarfInteractable"
	scarf_interact.position = SCARF_WORLD_POS
	scarf_interact.prompt_text = "[E]"
	scarf_interact.prompt_offset = Vector2(0.0, -44.0)
	scarf_interact.warm_theme = true
	scarf_interact.interaction_radius = 54.0
	scarf_interact.interacted.connect(_on_scarf_interacted)
	add_child(scarf_interact)

	# Indice 1b : la note du 23 décembre posée près des racines
	var note_interact: Interactable = Interactable.new()
	note_interact.name = "NoteInteractable"
	note_interact.position = NOTE_WORLD_POS
	note_interact.prompt_text = "[E]"
	note_interact.prompt_offset = Vector2(0.0, -52.0)
	note_interact.warm_theme = true
	note_interact.interaction_radius = 58.0
	note_interact.interacted.connect(_on_note_interacted)
	add_child(note_interact)

	# Portail de sortie vers la forêt (retour exact devant le terrier)
	var exit_portal: Portal = Portal.new()
	exit_portal.name = "ExitPortal"
	exit_portal.position = EXIT_WORLD_POS
	exit_portal.prompt_text = "[E]"
	exit_portal.prompt_offset = Vector2(0.0, -40.0)
	exit_portal.warm_theme = true
	exit_portal.interaction_radius = 52.0
	exit_portal.target_scene = "res://scenes/Forest.tscn"
	exit_portal.target_zone = "forest"
	exit_portal.use_saved_return_position = true
	exit_portal.fallback_spawn_position = Vector2(360.0, 98.0)
	exit_portal.fade_duration = 0.5
	add_child(exit_portal)


func _init_dust_motes() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 88421
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	for i: int in range(26):
		_dust_motes.append({
			"x": rng.randf_range(-225.0, 225.0),
			"y": rng.randf_range(-130.0, 120.0),
			"vy": -rng.randf_range(6.0, 14.0),
			"phase": rng.randf_range(0.0, TAU),
			"code": codes[rng.randi_range(0, codes.size() - 1)]
		})


func _update_fox_and_particles(dt: float) -> void:
	# Respiration paisible du renard + micro-hésitation subtile si le joueur est très proche
	var very_close: bool = _player.global_position.distance_to(FOX_WORLD_POS) < 105.0
	if _fox_hesitate_timer > 0.0:
		_fox_hesitate_timer -= dt
	else:
		_fox_breath_phase += dt * 1.65
		if very_close:
			_fox_hesitate_cooldown -= dt
			if _fox_hesitate_cooldown <= 0.0:
				_fox_hesitate_timer = 0.65
				_fox_hesitate_cooldown = randf_range(9.0, 14.0)

		# Petit souffle paisible du renard endormi (exact winterfall.py)
		if _sim_time - _last_fox_breath_t >= 2.8:
			_last_fox_breath_t = _sim_time
			_fox_breath_puffs.append({
				"x": FOX_WORLD_POS.x - 24.0,
				"y": FOX_WORLD_POS.y - 42.0,
				"vx": randf_range(-3.0, 3.0),
				"vy": -randf_range(9.0, 15.0),
				"age": 0.0,
				"life": randf_range(1.5, 2.2)
			})

	for i: int in range(_fox_breath_puffs.size() - 1, -1, -1):
		var bp: Dictionary = _fox_breath_puffs[i]
		bp["age"] = (bp["age"] as float) + dt
		if (bp["age"] as float) >= (bp["life"] as float):
			_fox_breath_puffs.remove_at(i)
		else:
			bp["x"] = (bp["x"] as float) + (bp["vx"] as float) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt

	for mote: Dictionary in _dust_motes:
		var my: float = (mote["y"] as float) + (mote["vy"] as float) * dt
		var mx: float = (mote["x"] as float) + sin(_sim_time * 0.8 + (mote["phase"] as float)) * 7.0 * dt
		if my < -135.0:
			my = 122.0
		mote["x"] = mx
		mote["y"] = my


func _hearth_flicker() -> float:
	var t: float = _sim_time
	return 0.90 + 0.07 * sin(t * 2.9) + 0.05 * sin(t * 6.4 + 0.8)


func _render_frame() -> void:
	_canvas.clear()

	var cam: Camera2D = _player.get_node("Camera2D") as Camera2D
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var player_pos: Vector2 = _player.visual_position
	var cam_center: Vector2 = cam.get_screen_center_position() if cam != null else player_pos
	var world_tl: Vector2 = cam_center - vp_size * 0.5

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var origin_cx: int = int(floor(world_tl.x / cw))
	var origin_cy: int = int(floor(world_tl.y / ch_h))
	_canvas.subpixel_offset = Vector2(-(world_tl.x - float(origin_cx) * cw), -(world_tl.y - float(origin_cy) * ch_h))

	var h_flick: float = _hearth_flicker()
	var t_flick: float = clampf(0.92 + 0.07 * sin(_sim_time * 7.0), 0.80, 1.08)

	var h_gx: float = HEARTH_WORLD_POS.x / cw
	var h_gy: float = HEARTH_WORLD_POS.y / ch_h
	var e_gx: float = EXIT_WORLD_POS.x / cw
	var e_gy: float = EXIT_WORLD_POS.y / ch_h
	var torch_x: float = (player_pos.x + (30.0 if _player.facing_right else -30.0)) / cw
	var torch_y: float = (player_pos.y - 110.0) / ch_h

	# 1. CHAMBRE SOUTERRAINE (sol ocre, tapis de mousse, nid de feuilles, parois terreuses & racines)
	_draw_burrow_chamber(origin_cx, origin_cy, h_gx, h_gy, h_flick, e_gx, e_gy, torch_x, torch_y, t_flick)

	# 2. Y-SORT : Renard endormi, Écharpe, Note du 23 déc. et Joueur flottant sous-pixel
	var entities: Array[Dictionary] = [
		{"y": FOX_WORLD_POS.y, "type": 0},
		{"y": SCARF_WORLD_POS.y, "type": 1},
		{"y": NOTE_WORLD_POS.y, "type": 2},
		{"y": player_pos.y, "type": 3}
	]
	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var ent_type: int = ent["type"] as int
		if ent_type == 3:
			_canvas.mark_foreground = false
			_draw_player_interior(world_tl, player_pos, torch_x, torch_y, t_flick, h_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match ent_type:
			0:
				_draw_sleeping_fox(origin_cx, origin_cy, h_flick)
			1:
				_draw_scarf_object(origin_cx, origin_cy, h_flick)
			2:
				_draw_note_object(origin_cx, origin_cy, h_flick)
	_canvas.mark_foreground = false

	# 3. POUSSIÈRES DORÉES & SOUFFLE DU RENARD (flottants au pixel près, zéro scintillement)
	_draw_interior_particles(world_tl)


func _draw_burrow_chamber(
	origin_cx: int,
	origin_cy: int,
	h_gx: float,
	h_gy: float,
	h_flick: float,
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

	var wall_deep: Color = Color(0.24, 0.14, 0.08, 1.0)
	var wall_ochre: Color = Color(0.48, 0.28, 0.14, 1.0)
	var floor_base: Color = Color(0.42, 0.25, 0.13, 1.0)
	var moss_col: Color = Color(0.40, 0.48, 0.21, 1.0)
	var leaf_col: Color = Color(0.76, 0.44, 0.17, 1.0)
	var amber_lo: Color = Color(0.92, 0.50, 0.18, 1.0)
	var amber_hi: Color = Color(1.00, 0.86, 0.48, 1.0)
	var moon_col: Color = Color(0.56, 0.74, 0.96, 1.0)

	for y: int in range(r_count):
		var wy: int = origin_cy + y
		var world_y: float = float(wy) * ch_h
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			# Forme organique ovale de la chambre + tunnel sud de sortie
			var oval_d: float = (world_x / 252.0) ** 2 + ((world_y + 12.0) / 146.0) ** 2
			var in_tunnel: bool = absf(world_x) < 52.0 and world_y >= 92.0 and world_y <= 204.0
			var inside: bool = oval_d < 1.0 or in_tunnel
			var wall_band: bool = (oval_d >= 1.0 and oval_d < 1.52) or (absf(world_x) >= 52.0 and absf(world_x) < 88.0 and world_y >= 92.0 and world_y <= 204.0)

			var dh2: float = ((float(wx) - h_gx) / 36.0) ** 2 + ((float(wy) - h_gy) / 17.0) ** 2
			var h_glow: float = exp(-dh2 * 1.15) * h_flick if dh2 < 3.2 else 0.0

			var dt2: float = ((float(wx) - t_gx) / 22.0) ** 2 + ((float(wy) - t_gy) / 11.0) ** 2
			var t_glow: float = exp(-dt2 * 1.45) * 0.55 * t_flick if dt2 < 2.5 else 0.0

			var de2: float = ((float(wx) - e_gx) / 11.0) ** 2 + ((float(wy) - e_gy) / 5.0) ** 2
			var moon_g: float = exp(-de2 * 1.35) * 0.85 if de2 < 2.2 else 0.0

			var warm: float = clampf(h_glow + t_glow * 0.55, 0.0, 1.0)

			if inside:
				# Nid de feuilles sèches sous le renard, mousse douce ou terre ocre
				var fox_nest_d: float = ((world_x - FOX_WORLD_POS.x) / 92.0) ** 2 + ((world_y - FOX_WORLD_POS.y) / 48.0) ** 2
				var moss_d: float = ((world_x - 86.0) / 88.0) ** 2 + ((world_y + 18.0) / 52.0) ** 2
				var code: int = 32
				var col: Color = floor_base

				if fox_nest_d < 1.0:
					if hval < 215:
						code = 126 if (hval % 3 == 0) else (44 if (hval % 3 == 1) else 46) # ~ , .
						col = leaf_col
				elif moss_d < 1.0:
					if hval < 190:
						code = 126 if (hval % 3 == 0) else (34 if (hval % 3 == 1) else 44) # ~ " ,
						col = moss_col
				else:
					if hval < 175:
						code = FLOOR_GLYPHS[hval % 8]
						col = floor_base

				if code == 32:
					continue

				if warm > 0.03:
					col = col.lerp(amber_lo.lerp(amber_hi, warm), clampf(warm * 0.72, 0.0, 0.82))
				if moon_g > 0.05:
					col = col.lerp(moon_col, clampf(moon_g * 0.82, 0.0, 0.88))
				_canvas.put(x, y, code, col)
			elif wall_band:
				var rim: bool = oval_d < 1.16
				var code_w: int = WALL_GLYPHS[hval % 6] if rim else (35 if (hval % 2 == 0) else 58)
				var col_w: Color = wall_ochre if rim else wall_deep
				if warm > 0.04:
					col_w = col_w.lerp(amber_lo, clampf(warm * 0.62, 0.0, 0.70))
				if moon_g > 0.05:
					col_w = col_w.lerp(moon_col, clampf(moon_g * 0.55, 0.0, 0.65))
				_canvas.put(x, y, code_w, col_w)

	# Alcôve de braises chaudes en haut à gauche (source lumineuse ambre HDR)
	var hx: int = int(round(HEARTH_WORLD_POS.x / cw)) - origin_cx
	var hy: int = int(round(HEARTH_WORLD_POS.y / ch_h)) - origin_cy
	var flame_pool: PackedStringArray = PackedStringArray(["^", "*", "~", "&"])
	var f0: String = flame_pool[int(_sim_time * 8.0) % 4]
	var f1: String = flame_pool[int(_sim_time * 10.0 + 2.0) % 4]
	var core_c: Color = Color(1.50, 1.02, 0.38, 1.0) * h_flick
	var outer_c: Color = Color(1.18, 0.48, 0.16, 1.0) * h_flick
	_canvas.put_str_char(hx, hy - 1, f0, core_c)
	_canvas.put_str_char(hx - 1, hy, f1, outer_c)
	_canvas.put_str_char(hx, hy, "*", core_c)
	_canvas.put_str_char(hx + 1, hy, f0, outer_c)
	_canvas.put_str_char(hx - 2, hy + 1, "(", Color(0.55, 0.34, 0.18, 1.0))
	_canvas.put_str_char(hx - 1, hy + 1, "=", Color(0.76, 0.42, 0.18, 1.0))
	_canvas.put_str_char(hx, hy + 1, "=", outer_c)
	_canvas.put_str_char(hx + 1, hy + 1, "=", Color(0.76, 0.42, 0.18, 1.0))
	_canvas.put_str_char(hx + 2, hy + 1, ")", Color(0.55, 0.34, 0.18, 1.0))

	# Racines arquées au plafond de la caverne
	var root_art: String = "  /~~~\\   .-~~~-.   /~~~\\  "
	var rx0: int = int(round(0.0 / cw)) - origin_cx - root_art.length() / 2
	var ry0: int = int(round(-136.0 / ch_h)) - origin_cy
	var root_col: Color = Color(0.62, 0.38, 0.19, 1.0)
	for i: int in range(root_art.length()):
		var ch: String = root_art.substr(i, 1)
		if ch != " ":
			_canvas.put_str_char(rx0 + i, ry0, ch, root_col)

	# Petit reflet neigeux au seuil du tunnel de sortie sud
	var ex: int = int(round(EXIT_WORLD_POS.x / cw)) - origin_cx
	var ey: int = int(round((EXIT_WORLD_POS.y + 18.0) / ch_h)) - origin_cy
	_canvas.put_str_char(ex - 2, ey, "~", moon_col)
	_canvas.put_str_char(ex, ey, "*", Color(0.84, 0.92, 1.0, 1.0))
	_canvas.put_str_char(ex + 2, ey, "~", moon_col)


func _draw_sleeping_fox(origin_cx: int, origin_cy: int, h_flick: float) -> void:
	# Exact renard endormi en boule de winterfall.py avec respiration douce visible
	var inhaling: bool = sin(_fox_breath_phase) > 0.25
	var art: PackedStringArray = WinterfallSprites.FOX_SLEEP_INHALE_ART if inhaling else WinterfallSprites.FOX_SLEEP_EXHALE_ART
	var mask: PackedStringArray = WinterfallSprites.FOX_SLEEP_INHALE_MASK if inhaling else WinterfallSprites.FOX_SLEEP_EXHALE_MASK
	var breath_shimmer: float = 0.05 * sin(_fox_breath_phase)

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var base_y: int = int(round(FOX_WORLD_POS.y / ch_h)) - origin_cy
	var x0: int = int(round(FOX_WORLD_POS.x / cw)) - origin_cx - sw / 2
	var y0: int = base_y - sh + 1

	for ry: int in range(sh):
		var py: int = y0 + ry
		var line: String = art[ry]
		var mline: String = mask[ry]
		var first_ns: int = -1
		var last_ns: int = -1
		if ry >= 2 and ry <= 5:
			for idx_c: int in range(sw):
				if line.substr(idx_c, 1) != " ":
					if first_ns < 0:
						first_ns = idx_c
					last_ns = idx_c
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			if ch == " ":
				if first_ns < rx and rx < last_ns:
					_canvas.clear_cell(px, py)
				continue
			var zone: String = mline.substr(rx, 1)
			var base_col: Color = WinterfallSprites.FOX_COLORS.get(zone, WinterfallSprites.FOX_COLORS["R"]) as Color
			var warm_lit: float = clampf(0.42 * h_flick + breath_shimmer, 0.0, 0.65)
			var col: Color
			if zone == "D":
				col = base_col.lerp(Color(0.569, 0.298, 0.141, 1.0), warm_lit * 0.45)
			elif zone == "W":
				col = base_col.lerp(Color(1.0, 0.831, 0.596, 1.0), warm_lit * 0.52)
			else:
				col = base_col.lerp(Color(1.0, 0.620, 0.212, 1.0), warm_lit * 0.55)
			_canvas.put_str_char(px, py, ch, col)


func _draw_scarf_object(origin_cx: int, origin_cy: int, h_flick: float) -> void:
	# Écharpe en laine sombre roulée contre le flanc du renard (en réalité la tienne, sans le dire)
	var cx: int = int(round(SCARF_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SCARF_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(SCARF_CLUE_ID)
	var pulse: float = 1.0 if found else (0.96 + sin(_sim_time * 2.4) * 0.08)

	var wool_dark: Color = Color(0.36, 0.42, 0.56, 1.0).lerp(Color(0.76, 0.54, 0.36, 1.0), 0.35 * h_flick) * pulse
	var wool_fringe: Color = Color(0.58, 0.64, 0.78, 1.0).lerp(Color(0.95, 0.72, 0.46, 1.0), 0.35 * h_flick) * pulse

	var lines: PackedStringArray = PackedStringArray([
		"  .-~~~-. ",
		"~=(#####)="
	])
	var masks: PackedStringArray = PackedStringArray([
		"  WWWWWWW ",
		"FFWWWWWWFF"
	])
	var x0: int = cx - 5
	var y0: int = base_y - 1
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				continue
			var mk: String = masks[ry].substr(rx, 1)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, wool_fringe if mk == "F" else wool_dark)


func _draw_note_object(origin_cx: int, origin_cy: int, h_flick: float) -> void:
	# Petite note manuscrite du 23 décembre posée sur les racines sèches
	var cx: int = int(round(NOTE_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NOTE_WORLD_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(NOTE_CLUE_ID)
	var pulse: float = 1.0 if found else (0.95 + sin(_sim_time * 2.8) * 0.10)

	var paper_col: Color = Color(0.86, 0.76, 0.58, 1.0) if found else (Color(1.22, 1.08, 0.78, 1.0) * pulse)
	var ink_col: Color = Color(0.56, 0.42, 0.28, 1.0).lerp(Color(0.85, 0.66, 0.42, 1.0), 0.25 * h_flick)

	var lines: PackedStringArray = PackedStringArray([
		" .-----. ",
		" | --- | ",
		" | --  | ",
		" '-----' "
	])
	var x0: int = cx - 4
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				if (ry == 1 or ry == 2) and rx >= 2 and rx <= 6:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var is_ink: bool = (ry == 1 or ry == 2) and ch == "-"
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, ink_col if is_ink else paper_col)


func _draw_player_interior(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	h_flick: float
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
				var skin_base: Color = palette["K"] as Color
				col = skin_base.lerp(Color(1.0, 0.78, 0.50, 1.0), 0.30 * h_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.6 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				col = base_col.lerp(Color(0.96, 0.58, 0.24, 1.0), clampf(0.28 * h_flick + falloff * facing_torch * 0.50, 0.0, 0.72))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_interior_particles(world_tl: Vector2) -> void:
	for mote: Dictionary in _dust_motes:
		var sx: float = (mote["x"] as float) - world_tl.x
		var sy: float = (mote["y"] as float) - world_tl.y
		var shimmer: float = 0.5 + 0.5 * sin(_sim_time * 1.8 + (mote["phase"] as float))
		var col: Color = Color(0.52, 0.34, 0.18, 0.85).lerp(Color(1.0, 0.80, 0.44, 0.95), shimmer)
		_canvas.put_floating_char(sx, sy, mote["code"] as int, col, false, false)

	for bp: Dictionary in _fox_breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 122 if frac < 0.55 else 46 # z -> .
		var col: Color = Color(0.96, 0.82, 0.56, 0.95).lerp(Color(0.35, 0.22, 0.12, 0.65), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)


func _on_fox_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(FOX_DIALOGUE_ID), "")


func _on_scarf_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(SCARF_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(SCARF_CLUE_ID), GameState.get_dialogue_tag(SCARF_CLUE_ID, is_new))


func _on_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(NOTE_CLUE_ID)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(NOTE_CLUE_ID), GameState.get_dialogue_tag(NOTE_CLUE_ID, is_new))
