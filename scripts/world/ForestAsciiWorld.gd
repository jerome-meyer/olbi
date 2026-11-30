extends Node2D

## Zone 1 : Forêt enneigée en Pure-ASCII TrueColor (méthode exacte winterfall.py) avec caméra fluide 2.5D et Y-Sort.

const DEFAULT_SPAWN: Vector2 = Vector2(0.0, 200.0)
const FIRST_PEBBLE_POS: Vector2 = Vector2(86.0, 218.0)
const FIRST_PEBBLE_DIALOGUE_ID: String = "first_pebble_gag"
const SOUTH_LOCKED_DIALOGUE_ID: String = "forest_south_locked"
const SOUTH_LAKE_REQUIRED_FLAG: String = "hamlet_workshop_unlocked"
const BURROW_WORLD_POS: Vector2 = Vector2(360.0, 24.0)
const LANTERN_WORLD_POS: Vector2 = Vector2(148.0, 128.0)
const EAST_LANTERN_WORLD_POS: Vector2 = Vector2(785.0, 122.0)
const SOUTH_LANTERN_WORLD_POS: Vector2 = Vector2(106.0, 336.0)
const HORIZON_WORLD_Y: float = -34.0
const EAST_EXIT_Y_MIN: float = 82.0
const EAST_EXIT_Y_MAX: float = 258.0
const SOUTH_EXIT_X_MIN: float = -105.0
const SOUTH_EXIT_X_MAX: float = 105.0
const PLAYABLE_MIN: Vector2 = Vector2(-920.0, 8.0)
const PLAYABLE_MAX: Vector2 = Vector2(920.0, 390.0)
const PLAYABLE_HALF: Vector2 = Vector2(920.0, 390.0)
const WORLD_LIMIT: Vector2 = Vector2(1140.0, 560.0)

const PINE_INNER_GLYPHS: PackedInt32Array = [94, 65, 35, 77, 118, 42] # ^ A # M v *

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _biome: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0
var _trees: Array[Dictionary] = []
var _rocks: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _breath_puffs: Array[Dictionary] = []
var _footprints: Array[Dictionary] = []
var _main_trail: PackedVector2Array = PackedVector2Array()
var _side_trails: Array[PackedVector2Array] = []

var _last_breath_t: float = -10.0
var _burrow_flicker_timer: float = 0.0
var _burrow_flicker_cooldown: float = 6.5
var _lantern_flicker_timer: float = 0.0
var _lantern_flicker_cooldown: float = 3.2
var _snow_anomaly_timer: float = 0.0
var _snow_anomaly_cooldown: float = 16.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false

# Silhouette sombre silencieuse (apparitions très rares et lointaines, mélancoliques, jamais effrayantes)
var _shadow_active: bool = false
var _shadow_pos: Vector2 = Vector2.ZERO
var _shadow_dir: float = 1.0
var _shadow_age: float = 0.0
var _shadow_life: float = 7.5
var _shadow_alpha: float = 0.0
var _shadow_dissolving: bool = false
var _shadow_cooldown: float = 32.0

# Pensées intérieures contextuelles (éphémères, couche 20)
var _thought_overlay: ThoughtOverlay = null
var _edge_thought_cooldown: float = 0.0
var _edge_thought_index: int = 0
var _intro_thought_pending: bool = false
var _intro_thought_timer: float = 1.65

# Cache statique précalculé du terrain enneigé et du sentier (zéro sin/cos/trail par frame -> 120+ FPS)
var _ground_cache_min_x: int = 0
var _ground_cache_min_y: int = 0
var _ground_cache_w: int = 0
var _ground_cache_h: int = 0
var _ground_cache_cell_w: float = 0.0
var _ground_cache_cell_h: float = 0.0
var _ground_chars: PackedInt32Array = PackedInt32Array()
var _ground_colors: PackedColorArray = PackedColorArray()


func _ready() -> void:
	_rng.randomize()

	var spawn_pos: Vector2 = GameState.consume_pending_spawn(DEFAULT_SPAWN)
	_player.teleport_to(spawn_pos)
	_player.footprints_enabled = true
	_player.step_taken.connect(_on_player_step_taken)
	GameState.set_current_zone("forest")

	if _camera != null:
		_camera.limit_left = -int(WORLD_LIMIT.x)
		_camera.limit_right = int(WORLD_LIMIT.x)
		_camera.limit_top = -310
		_camera.limit_bottom = 440
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("forest")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")
	_shadow_cooldown = randf_range(26.0, 40.0)
	_build_trails()
	_rebuild_ground_cache()
	_populate_world()
	_init_particles()
	_create_burrow_portal_and_colliders()
	_create_perimeter_walls()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")
	_intro_thought_pending = false

	# Première micro-cinématique d'introduction (5s) au réveil lors d'une nouvelle partie
	if not GameState.has_flag("cinematic_forest_wake_seen"):
		call_deferred("_play_wake_micro_cinematic")


func _play_wake_micro_cinematic() -> void:
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree() or SceneManager.is_transitioning:
		return
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": Vector2(235.0, 56.0), "duration": 1.4},
		{"type": "caption", "text": "« Le froid… et ce silence blanc, partout entre les pins. »", "duration": 1.6},
		{"type": "return_to_player", "duration": 1.2},
		{"type": "caption", "text": "« Là-bas, une lueur brûle encore sous les racines. »", "duration": 1.5}
	]
	CinematicManager.play_sequence("forest_wake", _player.global_position, steps, "cinematic_forest_wake_seen")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_update_particles(dt)
	_update_shadow_apparition(dt)
	_update_contextual_thoughts(dt)
	_check_east_zone_transition()
	_check_south_zone_transition()
	_render_frame()
	_canvas.present()


func _check_east_zone_transition() -> void:
	if SceneManager.is_transitioning or GameState.is_dialogue_open:
		return
	var p: Vector2 = _player.global_position
	if p.x > PLAYABLE_MAX.x - 10.0 and p.y >= EAST_EXIT_Y_MIN and p.y <= EAST_EXIT_Y_MAX:
		var ret_y: float = clampf(p.y, 110.0, 230.0)
		GameState.save_return_position("forest", Vector2(PLAYABLE_MAX.x - 92.0, ret_y))
		SceneManager.transition_to(
			"res://scenes/Hamlet.tscn",
			"hamlet",
			Vector2(-1750.0, clampf(p.y + 15.0, 120.0, 280.0)),
			0.55
		)


func is_south_lake_unlocked() -> bool:
	return GameState.has_flag(SOUTH_LAKE_REQUIRED_FLAG) or GameState.has_visited_zone("mirror_lake")


func _check_south_zone_transition() -> void:
	if SceneManager.is_transitioning or GameState.is_dialogue_open or GameState.is_cinematic_active:
		return
	if not is_south_lake_unlocked():
		return
	var p: Vector2 = _player.global_position
	if p.y > PLAYABLE_MAX.y - 10.0 and p.x >= SOUTH_EXIT_X_MIN and p.x <= SOUTH_EXIT_X_MAX:
		var ret_x: float = clampf(p.x, -72.0, 72.0)
		GameState.save_return_position("forest", Vector2(ret_x, PLAYABLE_MAX.y - 64.0))
		SceneManager.transition_to(
			"res://scenes/MirrorLake.tscn",
			"mirror_lake",
			Vector2(-1835.0 + clampf(p.x * 0.45, -48.0, 48.0), 148.0),
			0.55
		)


func _rebuild_ground_cache() -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	_ground_cache_cell_w = cw
	_ground_cache_cell_h = ch_h

	var pad_x: float = WORLD_LIMIT.x + 260.0
	var pad_y_bot: float = WORLD_LIMIT.y + 220.0
	_ground_cache_min_x = int(floor(-pad_x / cw))
	_ground_cache_min_y = int(floor(HORIZON_WORLD_Y / ch_h))
	var max_x: int = int(ceil(pad_x / cw))
	var max_y: int = int(ceil(pad_y_bot / ch_h))
	_ground_cache_w = max_x - _ground_cache_min_x + 1
	_ground_cache_h = max_y - _ground_cache_min_y + 1

	var total: int = _ground_cache_w * _ground_cache_h
	_ground_chars.resize(total)
	_ground_colors.resize(total)

	# Palette nuit reposante (#1e2d47 au loin -> #3b5278 au premier plan) + ~22-26% de remplissage max (zéro effet static)
	var pal: Dictionary = _biome["palette"] as Dictionary
	var valley_col: Color = pal["ground_valley"] as Color
	var mid_col: Color = pal["ground_mid"] as Color
	var crest_col: Color = pal["ground_crest"] as Color
	var trail_col: Color = pal["trail"] as Color

	var idx: int = 0
	for gy: int in range(_ground_cache_h):
		var wy: int = _ground_cache_min_y + gy
		var wy_f: float = float(wy)
		var world_y: float = wy_f * ch_h
		var depth_t: float = clampf((world_y - HORIZON_WORLD_Y) / 460.0, 0.0, 1.0)
		for gx: int in range(_ground_cache_w):
			var wx: int = _ground_cache_min_x + gx
			var wx_f: float = float(wx)
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255
			var on_trail: bool = _is_on_trail(Vector2(wx_f * cw, world_y))

			# Longues courbes de congères très espacées et calmes (strictement ancrées sur (wx, wy))
			var drift_wave: float = sin(wx_f * 0.032 + wy_f * 0.16) * 0.62 + cos(wx_f * 0.018 - wy_f * 0.11) * 0.38
			var on_drift_ridge: bool = absf(drift_wave - 0.52) < 0.095

			var code: int = 32
			if on_trail:
				# Bande de sentier calme & dégagée (~12% de remplissage très fin)
				if hval < 28:
					code = 46 if (hval & 1) == 0 else 44 # . ou ,
			elif on_drift_ridge:
				# Courbe de congère douce : rares '-' et '~' alignés
				if hval < 96:
					code = 45 if hval < 58 else 126 # - ou ~
				elif hval < 126:
					code = 46 # .
			else:
				# Neige ouverte très calme (~20% de fins points/virgules)
				if hval < 40:
					code = 46 # .
				elif hval < 54:
					code = 44 # ,

			var col: Color
			if on_trail:
				col = trail_col
			else:
				var base_c: Color = valley_col.lerp(mid_col, depth_t * 0.85)
				col = base_c.lerp(crest_col, clampf((drift_wave * 0.5 + 0.5) * 0.65 + (0.35 if on_drift_ridge else 0.0), 0.0, 1.0))

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			idx += 1


func _build_trails() -> void:
	_main_trail = PackedVector2Array([
		Vector2(-12.0, 218.0),
		Vector2(48.0, 186.0),
		Vector2(118.0, 152.0),
		Vector2(190.0, 118.0),
		Vector2(268.0, 88.0),
		Vector2(342.0, 62.0)
	])
	_side_trails = [
		PackedVector2Array([
			Vector2(48.0, 186.0),
			Vector2(-140.0, 198.0),
			Vector2(-380.0, 178.0),
			Vector2(-660.0, 195.0)
		]),
		PackedVector2Array([
			Vector2(190.0, 118.0),
			Vector2(420.0, 146.0),
			Vector2(660.0, 162.0),
			Vector2(980.0, 164.0)
		]),
		PackedVector2Array([
			Vector2(-12.0, 218.0),
			Vector2(-8.0, 288.0),
			Vector2(0.0, 360.0),
			Vector2(0.0, 440.0)
		])
	]


func _populate_world() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261225

	var placed: Array[Vector2] = []

	# 1. Lisière boisée nord (cimes découpées sur le ciel étoilé), ouest et sud
	var bx_n: float = -WORLD_LIMIT.x
	while bx_n <= WORLD_LIMIT.x:
		if absf(bx_n - BURROW_WORLD_POS.x) > 195.0:
			_add_tree(Vector2(bx_n + rng.randf_range(-16.0, 16.0), PLAYABLE_MIN.y - rng.randf_range(10.0, 28.0)), rng, 15, 20)
		bx_n += 118.0

	var bx_s: float = -WORLD_LIMIT.x + 54.0
	while bx_s <= WORLD_LIMIT.x:
		if bx_s > SOUTH_EXIT_X_MIN - 68.0 and bx_s < SOUTH_EXIT_X_MAX + 68.0:
			bx_s += 135.0
			continue
		_add_tree(Vector2(bx_s + rng.randf_range(-18.0, 18.0), PLAYABLE_MAX.y + rng.randf_range(44.0, 96.0)), rng, 14, 18)
		bx_s += 135.0

	var by_w: float = PLAYABLE_MIN.y
	while by_w <= PLAYABLE_MAX.y:
		_add_tree(Vector2(PLAYABLE_MIN.x - rng.randf_range(34.0, 98.0), by_w + rng.randf_range(-12.0, 12.0)), rng, 15, 20)
		by_w += 96.0

	var by_e: float = PLAYABLE_MIN.y
	while by_e <= PLAYABLE_MAX.y:
		if by_e > EAST_EXIT_Y_MIN - 45.0 and by_e < EAST_EXIT_Y_MAX + 55.0:
			by_e += 96.0
			continue
		_add_tree(Vector2(PLAYABLE_MAX.x + rng.randf_range(34.0, 98.0), by_e + rng.randf_range(-12.0, 12.0)), rng, 15, 20)
		by_e += 96.0

	# 2. Bosquets aérés à l'intérieur : de vraies clairières calmes et lisibles
	var groves: Array[Vector2] = [
		Vector2(-560.0, 86.0), Vector2(-420.0, 295.0),
		Vector2(-190.0, 65.0), Vector2(560.0, 290.0),
		Vector2(690.0, 48.0)
	]
	for center: Vector2 in groves:
		var count: int = rng.randi_range(2, 3)
		for i: int in range(count):
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = sqrt(rng.randf()) * rng.randf_range(95.0, 175.0)
			var pos: Vector2 = center + Vector2(cos(ang) * dist, sin(ang) * dist)
			if pos.x < PLAYABLE_MIN.x + 80.0 or pos.x > PLAYABLE_MAX.x - 80.0 or pos.y < PLAYABLE_MIN.y + 32.0 or pos.y > PLAYABLE_MAX.y - 45.0:
				continue
			if _is_in_clear_zone(pos) or _is_too_close(pos, placed, 175.0):
				continue
			placed.append(pos)
			_add_tree(pos, rng, 12, 16)

	# Encadrement majestueux derrière et sur les côtés lointains du terrier
	var burrow_pines: Array[Vector2] = [
		BURROW_WORLD_POS + Vector2(-198.0, -18.0),
		BURROW_WORLD_POS + Vector2(202.0, -16.0)
	]
	for p: Vector2 in burrow_pines:
		_add_tree(p, rng, 16, 20)

	# 3. Premier caillou givré près du départ (Easter egg interactif) + rochers/buissons épars
	_rocks.append({"pos": FIRST_PEBBLE_POS, "kind": 0})
	_add_circle_collider(FIRST_PEBBLE_POS, 16.0)

	var rock_placed: int = 0
	var attempts: int = 0
	while rock_placed < 12 and attempts < 240:
		attempts += 1
		var pos: Vector2 = Vector2(
			rng.randf_range(PLAYABLE_MIN.x + 95.0, PLAYABLE_MAX.x - 95.0),
			rng.randf_range(PLAYABLE_MIN.y + 40.0, PLAYABLE_MAX.y - 40.0)
		)
		if _is_in_clear_zone(pos) or _is_too_close(pos, placed, 110.0):
			continue
		placed.append(pos)
		rock_placed += 1
		var kind: int = rng.randi_range(0, 1)
		_rocks.append({"pos": pos, "kind": kind})
		if kind == 0:
			_add_circle_collider(pos, 18.0)


func _add_tree(pos: Vector2, rng: RandomNumberGenerator, min_h: int, max_h: int) -> void:
	var th: int = rng.randi_range(min_h, max_h)
	var tw: int = maxi(4, int(round(float(th) * rng.randf_range(0.45, 0.56))))
	var trunk_h: int = maxi(2, int(round(float(th) * rng.randf_range(0.14, 0.20))))
	var trunk_w: int = 3 if th >= 16 else 2
	var tree: Dictionary = {
		"pos": pos,
		"h": th,
		"w": tw,
		"trunk_h": trunk_h,
		"trunk_w": trunk_w,
		"snow_load": rng.randf_range(0.62, 1.0),
		"sway_phase": rng.randf_range(0.0, TAU),
		"tier_seed": rng.randi_range(0, 9999)
	}
	_build_tree_cache(tree)
	_trees.append(tree)
	_add_circle_collider(pos, 13.0)


func _build_tree_cache(tree: Dictionary) -> void:
	var th: int = tree["h"] as int
	var tw: int = tree["w"] as int
	var trunk_h: int = tree["trunk_h"] as int
	var trunk_w: int = tree["trunk_w"] as int
	var snow_load: float = tree["snow_load"] as float
	var tier_seed: int = tree["tier_seed"] as int

	var rows_dy: PackedInt32Array = PackedInt32Array()
	var rows_sway: PackedFloat32Array = PackedFloat32Array()
	var rows_start: PackedInt32Array = PackedInt32Array()
	var rows_len: PackedInt32Array = PackedInt32Array()
	var rows_half_w: PackedInt32Array = PackedInt32Array()
	var rows_frac: PackedFloat32Array = PackedFloat32Array()
	var cell_codes: PackedInt32Array = PackedInt32Array()
	var cell_colors: PackedColorArray = PackedColorArray()
	var cell_flags: PackedByteArray = PackedByteArray() # 0=tronc, 1=aiguilles, 2=neige

	var trunk_base_col: Color = Color(0.245, 0.165, 0.125, 1.0)
	var dark_pine: Color = Color(0.055, 0.155, 0.145, 1.0)
	var mid_pine: Color = Color(0.105, 0.245, 0.215, 1.0)
	var snow_pine: Color = Color(0.490, 0.588, 0.729, 1.0)
	var moon_edge: Color = Color(0.620, 0.715, 0.855, 1.0)

	# 1. Tronc (dessiné avant la couronne)
	var half_tw: int = trunk_w / 2
	for dy: int in range(-trunk_h, 1):
		rows_dy.append(dy)
		rows_sway.append(0.0)
		rows_start.append(cell_codes.size())
		rows_len.append(half_tw * 2 + 1)
		rows_half_w.append(half_tw)
		rows_frac.append(-1.0)
		for dx: int in range(-half_tw, half_tw + 1):
			var code: int = 124 if (absi(dx) == half_tw and trunk_w > 1) else 35 # | ou #
			cell_codes.append(code)
			cell_colors.append(trunk_base_col)
			cell_flags.append(0)

	# 2. Couronne & étages de branches : verts-bleus nuit profonds et reposants + légères touches de neige en bord supérieur
	var foliage_h: int = maxi(4, th - trunk_h)
	var tiers: int = clampi(foliage_h / 3, 3, 9)
	var snow_thresh: float = 0.17 + 0.08 * snow_load
	var snow_ph_limit: int = int(11.0 * snow_load)

	for i: int in range(foliage_h):
		var dy: int = -th + i
		var frac: float = float(i) / float(maxi(1, foliage_h - 1))
		var sway_w: float = pow(1.0 - frac, 1.4)

		if i == 0:
			rows_dy.append(dy)
			rows_sway.append(sway_w)
			rows_start.append(cell_codes.size())
			rows_len.append(1)
			rows_half_w.append(0)
			rows_frac.append(0.0)
			cell_codes.append(94) # ^
			cell_colors.append(snow_pine)
			cell_flags.append(2)
			continue

		var tier_pos: float = fmod(frac * float(tiers), 1.0)
		var tier_flare: float = 0.58 + 0.42 * tier_pos
		var half_w: int = int(round(float(tw) * (0.08 + 0.92 * frac) * tier_flare))

		rows_dy.append(dy)
		rows_sway.append(sway_w)
		rows_start.append(cell_codes.size())
		rows_len.append(half_w * 2 + 1)
		rows_half_w.append(half_w)
		rows_frac.append(frac)

		var inv_hw: float = 1.0 / float(maxi(1, half_w))
		var tier_has_snow: bool = tier_pos < snow_thresh

		for dx: int in range(-half_w, half_w + 1):
			var abs_dx: int = absi(dx)
			var edge_ratio: float = float(abs_dx) * inv_hw
			var is_edge: bool = abs_dx == half_w
			var ph: int = ((dx * 37 + dy * 91 + tier_seed) ^ (i * 17)) & 31
			var has_snow: bool = (tier_has_snow and (ph < snow_ph_limit or is_edge)) or (dx > 0 and is_edge and frac < 0.72)

			var code: int
			if is_edge:
				code = 47 if dx < 0 else 92 # / ou \
			elif has_snow:
				code = 42 if ph < 8 else (94 if ph < 18 else 126) # * ^ ~
			else:
				code = PINE_INNER_GLYPHS[ph % 6]

			if has_snow:
				cell_codes.append(code)
				cell_colors.append(moon_edge if (dx > 0 and edge_ratio > 0.65) else snow_pine)
				cell_flags.append(2)
			else:
				cell_codes.append(code)
				cell_colors.append(dark_pine.lerp(mid_pine, 0.35 + 0.65 * edge_ratio))
				cell_flags.append(1)

	tree["rows_dy"] = rows_dy
	tree["rows_sway"] = rows_sway
	tree["rows_start"] = rows_start
	tree["rows_len"] = rows_len
	tree["rows_half_w"] = rows_half_w
	tree["rows_frac"] = rows_frac
	tree["cell_codes"] = cell_codes
	tree["cell_colors"] = cell_colors
	tree["cell_flags"] = cell_flags


func _add_circle_collider(pos: Vector2, radius: float) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var cs: CollisionShape2D = CollisionShape2D.new()
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = radius
	cs.shape = shape
	body.add_child(cs)
	_colliders_root.add_child(body)


func _create_burrow_portal_and_colliders() -> void:
	# Collision de la grande butte du terrier + poteau de lanterne
	var burrow_body: StaticBody2D = StaticBody2D.new()
	burrow_body.collision_layer = 1
	burrow_body.collision_mask = 0
	burrow_body.position = BURROW_WORLD_POS
	var cs: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(214.0, 56.0)
	cs.shape = rect
	cs.position = Vector2(0.0, -24.0)
	burrow_body.add_child(cs)
	_colliders_root.add_child(burrow_body)

	_add_circle_collider(LANTERN_WORLD_POS, 10.0)
	_add_circle_collider(EAST_LANTERN_WORLD_POS, 10.0)
	_add_circle_collider(SOUTH_LANTERN_WORLD_POS, 10.0)

	# Portail d'entrée vers FoxBurrow (prompt discret [E] sur couche 20)
	var portal: Portal = Portal.new()
	portal.name = "BurrowPortal"
	portal.position = BURROW_WORLD_POS + Vector2(0.0, 32.0)
	portal.prompt_text = "[E]"
	portal.prompt_offset = Vector2(0.0, -168.0)
	portal.warm_theme = true
	portal.interaction_radius = 74.0
	portal.target_scene = "res://scenes/FoxBurrow.tscn"
	portal.target_zone = "fox_burrow"
	portal.save_current_zone = "forest"
	portal.return_position = BURROW_WORLD_POS + Vector2(0.0, 74.0)
	portal.fade_duration = 0.5
	add_child(portal)

	# Easter egg discret sur le tout premier caillou givré près du départ
	var first_pebble: Interactable = Interactable.new()
	first_pebble.name = "FirstPebbleInteractable"
	first_pebble.position = FIRST_PEBBLE_POS + Vector2(0.0, 6.0)
	first_pebble.prompt_text = "[E]"
	first_pebble.prompt_offset = Vector2(0.0, -48.0)
	first_pebble.warm_theme = false
	first_pebble.interaction_radius = 52.0
	first_pebble.interacted.connect(_on_first_pebble_interacted)
	add_child(first_pebble)

	# Barrière physique & interaction sur le sentier Sud vers le Lac Miroir tant que le Hameau n'est pas terminé
	if not is_south_lake_unlocked():
		var south_barrier_body: StaticBody2D = StaticBody2D.new()
		south_barrier_body.name = "SouthLakeBarrierCollider"
		south_barrier_body.collision_layer = 1
		south_barrier_body.collision_mask = 0
		south_barrier_body.position = Vector2(0.0, PLAYABLE_MAX.y - 4.0)
		var sb_cs: CollisionShape2D = CollisionShape2D.new()
		var sb_rect: RectangleShape2D = RectangleShape2D.new()
		sb_rect.size = Vector2((SOUTH_EXIT_X_MAX - SOUTH_EXIT_X_MIN) + 32.0, 36.0)
		sb_cs.shape = sb_rect
		south_barrier_body.add_child(sb_cs)
		_colliders_root.add_child(south_barrier_body)

		var south_barrier_interact: Interactable = Interactable.new()
		south_barrier_interact.name = "SouthLakeBarrierInteractable"
		south_barrier_interact.position = Vector2(0.0, PLAYABLE_MAX.y - 26.0)
		south_barrier_interact.prompt_text = "[E]"
		south_barrier_interact.prompt_offset = Vector2(0.0, -70.0)
		south_barrier_interact.warm_theme = false
		south_barrier_interact.interaction_radius = 86.0
		south_barrier_interact.interacted.connect(_on_south_barrier_interacted)
		add_child(south_barrier_interact)


func _create_perimeter_walls() -> void:
	# 4 murs physiques continus contre la lisière dense : impossible de passer entre les sapins et de sortir de la carte
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "ForestPerimeterWalls"
	border_body.collision_layer = 1
	border_body.collision_mask = 0
	_colliders_root.add_child(border_body)

	var thickness: float = 48.0
	var span_x: float = (PLAYABLE_MAX.x - PLAYABLE_MIN.x) + thickness * 2.0
	var span_y: float = (PLAYABLE_MAX.y - PLAYABLE_MIN.y) + thickness * 2.0
	var mid_x: float = (PLAYABLE_MIN.x + PLAYABLE_MAX.x) * 0.5
	var mid_y: float = (PLAYABLE_MIN.y + PLAYABLE_MAX.y) * 0.5
	var east_top_h: float = maxf(16.0, EAST_EXIT_Y_MIN - (PLAYABLE_MIN.y - thickness))
	var east_top_cy: float = (PLAYABLE_MIN.y - thickness) + east_top_h * 0.5
	var east_bot_h: float = maxf(16.0, (PLAYABLE_MAX.y + thickness) - EAST_EXIT_Y_MAX)
	var east_bot_cy: float = EAST_EXIT_Y_MAX + east_bot_h * 0.5
	var south_left_w: float = maxf(16.0, SOUTH_EXIT_X_MIN - (PLAYABLE_MIN.x - thickness))
	var south_left_cx: float = (PLAYABLE_MIN.x - thickness) + south_left_w * 0.5
	var south_right_w: float = maxf(16.0, (PLAYABLE_MAX.x + thickness) - SOUTH_EXIT_X_MAX)
	var south_right_cx: float = SOUTH_EXIT_X_MAX + south_right_w * 0.5
	var wall_defs: Array[Dictionary] = [
		{"pos": Vector2(mid_x, PLAYABLE_MIN.y - thickness * 0.5), "size": Vector2(span_x, thickness)},
		{"pos": Vector2(south_left_cx, PLAYABLE_MAX.y + thickness * 0.5), "size": Vector2(south_left_w, thickness)},
		{"pos": Vector2(south_right_cx, PLAYABLE_MAX.y + thickness * 0.5), "size": Vector2(south_right_w, thickness)},
		{"pos": Vector2(PLAYABLE_MIN.x - thickness * 0.5, mid_y), "size": Vector2(thickness, span_y)},
		{"pos": Vector2(PLAYABLE_MAX.x + thickness * 0.5, east_top_cy), "size": Vector2(thickness, east_top_h)},
		{"pos": Vector2(PLAYABLE_MAX.x + thickness * 0.5, east_bot_cy), "size": Vector2(thickness, east_bot_h)}
	]
	for wd: Dictionary in wall_defs:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = wd["size"] as Vector2
		cs.shape = rect
		cs.position = wd["pos"] as Vector2
		border_body.add_child(cs)


func _init_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 40721

	# Étoiles fines dans le ciel nocturne calme
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 46, 39, 42])
	for i: int in range(68):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.04, 0.80),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.5, 1.4),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	# Neige 3 couches apaisante (plus lente et ~30% moins dense en mode Normal)
	for i: int in range(210):
		var layer_idx: int = 0 if i < 95 else (1 if i < 165 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 44, 96]) if layer_idx == 0 else (PackedInt32Array([46, 42, 43, 46]) if layer_idx == 1 else PackedInt32Array([42, 46, 43, 42]))
		var vy: float = rng.randf_range(1.1, 1.9) if layer_idx == 0 else (rng.randf_range(2.1, 3.3) if layer_idx == 1 else rng.randf_range(3.5, 5.1))
		_flakes.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(0.0, 70.0),
			"layer": layer_idx,
			"vy": vy,
			"drift": rng.randf_range(-0.25, 0.25),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	# Braises montantes du terrier
	for i: int in range(28):
		_embers.append(_make_ember(rng, true))


func _make_ember(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.6, 3.6)
	var codes: PackedInt32Array = PackedInt32Array([42, 46, 39, 96, 43]) # * . ' ` +
	return {
		"x": BURROW_WORLD_POS.x + rng.randf_range(-28.0, 28.0),
		"y": BURROW_WORLD_POS.y - rng.randf_range(4.0, 32.0),
		"vx": rng.randf_range(-10.0, 10.0),
		"vy": -rng.randf_range(24.0, 52.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _current_wind() -> float:
	var t: float = _sim_time
	return 0.9 + sin(t * 0.24) * 0.55 + sin(t * 0.62 + 1.4) * 0.30


func _burrow_flicker() -> float:
	var t: float = _sim_time
	var base_f: float = 0.90 + 0.07 * sin(t * 3.2) + 0.05 * sin(t * 6.1 + 1.1) + 0.03 * cos(t * 9.4)
	if _burrow_flicker_timer > 0.0:
		return base_f * (0.55 + randf() * 0.22)
	return base_f


func _lantern_flicker() -> float:
	var base_l: float = 0.88 + 0.12 * sin(_sim_time * 3.8 + 1.3)
	if _lantern_flicker_timer > 0.0:
		return base_l * (0.48 + randf() * 0.20)
	return base_l


func _torch_flicker() -> float:
	var t: float = _sim_time
	return clampf(0.92 + 0.08 * sin(t * 7.2) + 0.05 * cos(t * 12.4 + 0.7), 0.74, 1.14)


func _update_particles(dt: float) -> void:
	var wind: float = _current_wind()

	# Micro-anomalie terrier : léger grésillement à l'approche du joueur
	var dist_burrow: float = _player.global_position.distance_to(BURROW_WORLD_POS)
	if _burrow_flicker_timer > 0.0:
		_burrow_flicker_timer -= dt
	elif dist_burrow < 180.0:
		_burrow_flicker_cooldown -= dt
		if _burrow_flicker_cooldown <= 0.0:
			_burrow_flicker_timer = 0.14
			_burrow_flicker_cooldown = randf_range(5.5, 10.5)

	# Micro-anomalie lanterne : léger vacillement discret quand le joueur passe tout près (indice déguisé en DA)
	var dist_lantern: float = _player.global_position.distance_to(LANTERN_WORLD_POS)
	if _lantern_flicker_timer > 0.0:
		_lantern_flicker_timer -= dt
	elif dist_lantern < 125.0:
		_lantern_flicker_cooldown -= dt
		if _lantern_flicker_cooldown <= 0.0:
			_lantern_flicker_timer = 0.16
			_lantern_flicker_cooldown = randf_range(4.5, 8.5)

	# Micro-anomalie neige : léger ralentissement bref occasionnel
	var snow_global_scale: float = 1.0
	if _snow_anomaly_timer > 0.0:
		_snow_anomaly_timer -= dt
		var p: float = 1.0 - clampf(_snow_anomaly_timer / 0.85, 0.0, 1.0)
		snow_global_scale = lerpf(1.0, 0.30, sin(p * PI))
	else:
		_snow_anomaly_cooldown -= dt
		if _snow_anomaly_cooldown <= 0.0:
			_snow_anomaly_timer = 0.85
			_snow_anomaly_cooldown = randf_range(16.0, 26.0)

	# Parallaxe caméra pour la neige + position écran exacte de la flamme du joueur (micro-anomalie -35%)
	var cam_delta_cells: Vector2 = Vector2.ZERO
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var cam_center: Vector2 = _player.visual_position
	if _camera != null:
		cam_center = _camera.get_screen_center_position()
		if _has_last_cam:
			var diff: Vector2 = cam_center - _last_cam_pos
			cam_delta_cells = Vector2(diff.x / _canvas.cell_w, diff.y / _canvas.cell_h)
		_last_cam_pos = cam_center
		_has_last_cam = true

	var cw_f: float = float(_canvas.cols)
	var rh_f: float = float(_canvas.rows)
	var world_tl_p: Vector2 = cam_center - vp_size * 0.5
	var torch_w_p: Vector2 = _get_player_torch_world()
	var flame_screen_cells: Vector2 = Vector2(
		(torch_w_p.x - world_tl_p.x) / _canvas.cell_w,
		(torch_w_p.y - world_tl_p.y) / _canvas.cell_h
	)

	for fl: Dictionary in _flakes:
		var layer_i: int = fl["layer"] as int
		var depth_s: float = 0.34 if layer_i == 0 else (0.65 if layer_i == 1 else 1.0)
		var fx: float = fl["x"] as float
		var fy: float = fl["y"] as float

		# Micro-anomalie silencieuse : les flocons tombent ~35% plus lentement autour de la flamme du joueur
		var local_s: float = snow_global_scale
		var dx_p: float = (fx - flame_screen_cells.x) * 0.55
		var dy_p: float = fy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 132.25: # rayon ~11.5 cellules
			var prox: float = 1.0 - sqrt(dp2) / 11.5
			local_s *= lerpf(1.0, 0.65, prox * prox)

		var eff_dt: float = dt * local_s
		var swirl: float = sin(_sim_time * 0.85 + (fl["phase"] as float)) * (0.75 * depth_s)
		fx += (wind * depth_s + (fl["drift"] as float) + swirl) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	# Étincelles de la torche du joueur
	if randf() < dt * 5.2:
		var torch_world: Vector2 = _get_player_torch_world()
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_world.x + randf_range(-4.0, 4.0),
			"y": torch_world.y - 6.0,
			"vx": randf_range(-8.0, 8.0),
			"vy": -randf_range(22.0, 42.0),
			"age": 0.0,
			"life": randf_range(0.55, 1.25),
			"code": spark_codes[randi_range(0, spark_codes.size() - 1)]
		})

	for i: int in range(_torch_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _torch_sparks[i]
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			_torch_sparks.remove_at(i)
		else:
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 4.0) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	# Buée froide périodique devant le visage (ajustée aux nouveaux personnages 9 lignes)
	if _sim_time - _last_breath_t >= 2.9:
		_last_breath_t = _sim_time
		var dir_x: float = 1.0 if _player.facing_right else -1.0
		for k: int in range(2):
			_breath_puffs.append({
				"x": _player.global_position.x + dir_x * (16.0 + float(k) * 5.0),
				"y": _player.global_position.y - 114.0 - float(k) * 4.0,
				"vx": dir_x * randf_range(6.0, 12.0),
				"vy": -randf_range(10.0, 18.0),
				"age": 0.0,
				"life": randf_range(1.4, 2.1)
			})

	for i: int in range(_breath_puffs.size() - 1, -1, -1):
		var bp: Dictionary = _breath_puffs[i]
		bp["age"] = (bp["age"] as float) + dt
		if (bp["age"] as float) >= (bp["life"] as float):
			_breath_puffs.remove_at(i)
		else:
			bp["x"] = (bp["x"] as float) + ((bp["vx"] as float) + wind * 2.4) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt

	# Braises du terrier
	for e: Dictionary in _embers:
		e["age"] = (e["age"] as float) + dt
		if (e["age"] as float) >= (e["life"] as float):
			var fresh: Dictionary = _make_ember(_rng, false)
			for key: Variant in fresh.keys():
				e[key] = fresh[key]
		else:
			var swirl_e: float = sin(_sim_time * 4.0 + (e["phase"] as float)) * 18.0
			e["x"] = (e["x"] as float) + ((e["vx"] as float) + swirl_e + wind * 4.5) * dt
			e["y"] = (e["y"] as float) + (e["vy"] as float) * dt

	# Empreintes dans la neige
	for i: int in range(_footprints.size() - 1, -1, -1):
		var fp: Dictionary = _footprints[i]
		fp["age"] = (fp["age"] as float) + dt
		if (fp["age"] as float) >= (fp["life"] as float):
			_footprints.remove_at(i)


func _update_shadow_apparition(dt: float) -> void:
	if _shadow_active:
		_shadow_age += dt
		_shadow_pos.x += _shadow_dir * 34.0 * dt

		# Si le joueur s'approche, la silhouette ne fait jamais peur : elle se dissout simplement en silence
		if not _shadow_dissolving and _player.global_position.distance_to(_shadow_pos) < 225.0:
			_shadow_dissolving = true

		if _shadow_dissolving:
			_shadow_alpha = maxf(0.0, _shadow_alpha - dt * 0.95)
			if _shadow_alpha <= 0.01:
				_shadow_active = false
				_shadow_cooldown = randf_range(65.0, 100.0)
				return
		else:
			var fade_in: float = clampf(_shadow_age / 1.7, 0.0, 1.0)
			var fade_out: float = clampf((_shadow_life - _shadow_age) / 2.0, 0.0, 1.0)
			_shadow_alpha = minf(fade_in, fade_out)

		if _shadow_age >= _shadow_life or absf(_shadow_pos.x) > PLAYABLE_HALF.x + 60.0:
			_shadow_active = false
			_shadow_cooldown = randf_range(60.0, 95.0)
	else:
		_shadow_cooldown -= dt
		if _shadow_cooldown <= 0.0:
			_spawn_shadow_apparition()


func _spawn_shadow_apparition() -> void:
	var center: Vector2 = _camera.get_screen_center_position() if _camera != null else _player.global_position
	var side: float = -1.0 if randf() < 0.5 else 1.0
	var spawn_x: float = clampf(center.x + side * randf_range(330.0, 440.0), PLAYABLE_MIN.x + 80.0, PLAYABLE_MAX.x - 80.0)
	var spawn_y: float = clampf(center.y + randf_range(-110.0, 90.0), PLAYABLE_MIN.y + 42.0, PLAYABLE_MAX.y - 50.0)

	# Ne jamais apparaître trop près du joueur
	if Vector2(spawn_x, spawn_y).distance_to(_player.global_position) < 290.0:
		_shadow_cooldown = 12.0
		return

	_shadow_active = true
	_shadow_dissolving = false
	_shadow_pos = Vector2(spawn_x, spawn_y)
	_shadow_dir = -side
	_shadow_age = 0.0
	_shadow_life = randf_range(6.8, 9.2)
	_shadow_alpha = 0.0


func _on_first_pebble_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(FIRST_PEBBLE_DIALOGUE_ID), "")


func _on_south_barrier_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	AudioManager.play_sfx("sfx_ui_cancel", 0.03, -6.0)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(SOUTH_LOCKED_DIALOGUE_ID), "")


func _update_contextual_thoughts(dt: float) -> void:
	if _thought_overlay == null or SceneManager.is_transitioning or GameState.is_dialogue_open:
		return
	if _edge_thought_cooldown > 0.0:
		_edge_thought_cooldown -= dt

	# 1. Pensée au tout premier réveil dans la forêt (guide doucement vers la lueur au nord-est)
	if _intro_thought_pending:
		_intro_thought_timer -= dt
		if _intro_thought_timer <= 0.0:
			_intro_thought_pending = false
			if GameState.mark_thought_seen("forest_wake"):
				_thought_overlay.show_thought(
					"« Une lueur, là-bas entre les pins... Je ne pensais pas que quelque chose pouvait encore brûler ici. »",
					5.0
				)
		return

	if _thought_overlay.is_showing():
		return

	var p_pos: Vector2 = _player.global_position

	# 2. En approchant la grande tanière lumineuse pour la première fois
	if p_pos.distance_to(BURROW_WORLD_POS) < 240.0 and not GameState.has_seen_thought("forest_burrow_near"):
		if GameState.mark_thought_seen("forest_burrow_near"):
			_thought_overlay.show_thought(
				"« De la chaleur, sous les racines... Si je m'approche trop, j'ai peur qu'elle s'éteigne aussi. »",
				5.0
			)
		return

	# 3. En passant près de la lanterne solitaire sur le sentier
	if p_pos.distance_to(LANTERN_WORLD_POS) < 125.0 and not GameState.has_seen_thought("forest_lantern"):
		if GameState.mark_thought_seen("forest_lantern"):
			_thought_overlay.show_thought(
				"« Quelqu'un a suspendu cette lanterne avant le silence. Elle attend encore. »",
				4.5
			)
		return

	# 4. Première fois que la silhouette sombre passe au loin
	if _shadow_active and _shadow_alpha > 0.65 and not GameState.has_seen_thought("forest_shadow_seen"):
		if GameState.mark_thought_seen("forest_shadow_seen"):
			_thought_overlay.show_thought(
				"« ... Une autre ombre dans ce froid. Pourquoi est-ce qu'elle ne s'arrête jamais ? »",
				4.8
			)
		return

	# 5. Si le joueur s'éloigne trop vers la lisière fermée (hors passages Est vers le Hameau et Sud vers le Lac Miroir)
	var in_east_passage: bool = p_pos.x > PLAYABLE_MAX.x - 180.0 and p_pos.y > EAST_EXIT_Y_MIN - 20.0 and p_pos.y < EAST_EXIT_Y_MAX + 20.0
	var in_south_passage: bool = p_pos.y > PLAYABLE_MAX.y - 120.0 and p_pos.x > SOUTH_EXIT_X_MIN - 30.0 and p_pos.x < SOUTH_EXIT_X_MAX + 30.0
	var near_edge: bool = (p_pos.x < PLAYABLE_MIN.x + 145.0 or p_pos.x > PLAYABLE_MAX.x - 145.0 or p_pos.y < PLAYABLE_MIN.y + 52.0 or p_pos.y > PLAYABLE_MAX.y - 68.0) and not in_east_passage and not in_south_passage
	if near_edge and _edge_thought_cooldown <= 0.0:
		var edge_lines: PackedStringArray = PackedStringArray([
			"« Plus loin, il n'y a que le froid et des arbres sans fin... Je ne devrais pas m'y perdre. »",
			"« La forêt se referme ici. Il n'y a rien qui m'attende par là. »",
			"« Le vent efface déjà mes pas... Mieux vaut rester près de la lueur. »"
		])
		_thought_overlay.show_thought(edge_lines[_edge_thought_index % edge_lines.size()], 4.2)
		_edge_thought_index += 1
		_edge_thought_cooldown = 14.0


func _on_player_step_taken(world_pos: Vector2) -> void:
	_footprints.append({
		"pos": world_pos,
		"age": 0.0,
		"life": 6.8,
		"code": 44 if (_footprints.size() % 2 == 0) else 46 # , ou .
	})
	if _footprints.size() > 90:
		_footprints.pop_front()


func _get_player_torch_world() -> Vector2:
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _render_frame() -> void:
	_canvas.clear()

	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var player_pos: Vector2 = _player.visual_position
	var base_cam: Vector2 = _camera.get_screen_center_position() if _camera != null else player_pos
	var cam_center: Vector2 = CinematicManager.get_camera_position(base_cam)
	var world_tl: Vector2 = cam_center - vp_size * 0.5

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var origin_cx: int = int(floor(world_tl.x / cw))
	var origin_cy: int = int(floor(world_tl.y / ch_h))
	_canvas.subpixel_offset = Vector2(-(world_tl.x - float(origin_cx) * cw), -(world_tl.y - float(origin_cy) * ch_h))

	var t_flick: float = _torch_flicker()
	var b_flick: float = _burrow_flicker()
	var l_flick: float = _lantern_flicker()
	var wind: float = _current_wind()

	# Coordonnées grille des sources lumineuses (torche joueur, terrier, lanterne)
	var p_gx: float = player_pos.x / cw
	var p_gy: float = player_pos.y / ch_h
	var torch_w: Vector2 = player_pos + Vector2(36.0 if _player.facing_right else -36.0, -124.0)
	var t_gx: float = torch_w.x / cw
	var t_gy: float = torch_w.y / ch_h
	var b_gx: float = BURROW_WORLD_POS.x / cw
	var b_gy: float = BURROW_WORLD_POS.y / ch_h
	var l_gx: float = (LANTERN_WORLD_POS.x + 16.0) / cw
	var l_gy: float = LANTERN_WORLD_POS.y / ch_h

	# 0. CIEL NOCTURNE CALME (36-40% haut écran : lune, étoiles fines, aurore douce & crêtes)
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)

	# 1. SOL NEIGEUX CALME + ÉCLAIRAGE ANALYTIQUE (teinte uniquement les glyphes existants, zéro static)
	_draw_snow_ground(origin_cx, origin_cy, p_gx, p_gy, t_gx, t_flick, b_gx, b_gy, b_flick, l_gx, l_gy, l_flick)

	# 2. EMPREINTES DE PAS DANS LA NEIGE
	_draw_footprints(origin_cx, origin_cy)

	# 3. ENTITÉS TRIÉES EN Y (Y-Sort strict : sapins, rochers, lanterne, terrier, joueur flottant sous-pixel)
	var draw_list: Array[Dictionary] = []
	var min_vis_x: float = world_tl.x - 160.0
	var max_vis_x: float = world_tl.x + vp_size.x + 160.0
	var min_vis_y: float = world_tl.y - 48.0
	var max_vis_y: float = world_tl.y + vp_size.y + 448.0

	for tree: Dictionary in _trees:
		var pos: Vector2 = tree["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 0, "data": tree})

	for rock: Dictionary in _rocks:
		var pos: Vector2 = rock["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 1, "data": rock})

	draw_list.append({"y": LANTERN_WORLD_POS.y, "x": LANTERN_WORLD_POS.x, "type": 2, "data": LANTERN_WORLD_POS})
	draw_list.append({"y": EAST_LANTERN_WORLD_POS.y, "x": EAST_LANTERN_WORLD_POS.x, "type": 2, "data": EAST_LANTERN_WORLD_POS})
	if is_south_lake_unlocked():
		draw_list.append({"y": SOUTH_LANTERN_WORLD_POS.y, "x": SOUTH_LANTERN_WORLD_POS.x, "type": 2, "data": SOUTH_LANTERN_WORLD_POS})
	else:
		draw_list.append({"y": PLAYABLE_MAX.y - 6.0, "x": 0.0, "type": 6, "data": null})
	draw_list.append({"y": BURROW_WORLD_POS.y, "x": BURROW_WORLD_POS.x, "type": 3, "data": null})
	draw_list.append({"y": player_pos.y, "x": player_pos.x, "type": 4, "data": null})
	if _shadow_active and _shadow_alpha > 0.02:
		draw_list.append({"y": _shadow_pos.y, "x": _shadow_pos.x, "type": 5, "data": null})

	draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for item: Dictionary in draw_list:
		var item_type: int = item["type"] as int
		if item_type == 4:
			_canvas.mark_foreground = false
			_draw_player_walker(world_tl, player_pos, t_gx, t_gy, t_flick, b_gx, b_gy, b_flick)
			after_player = true
			continue
		if item_type == 5:
			_canvas.mark_foreground = false
			_draw_shadow_apparition(world_tl)
			continue

		# Seuls les éléments devant le joueur et proches horizontalement marquent le masque d'occlusion
		_canvas.mark_foreground = after_player and absf((item["x"] as float) - player_pos.x) < 220.0
		match item_type:
			0:
				_draw_tree(item["data"] as Dictionary, origin_cx, origin_cy, wind, b_gx, b_gy, b_flick, t_gx, t_gy, t_flick, l_gx, l_gy, l_flick)
			1:
				_draw_rock(item["data"] as Dictionary, origin_cx, origin_cy, b_gx, b_gy, b_flick, t_gx, p_gy, t_flick)
			2:
				_draw_lantern_post(item["data"] as Vector2, origin_cx, origin_cy, wind, l_flick)
			3:
				_draw_burrow_mound(origin_cx, origin_cy, b_flick)
			6:
				_draw_south_lake_barrier(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	_canvas.mark_foreground = false

	# 4. PARTICULES FLOTTANTES SOUS-PIXEL (braises, étincelles, buée : zéro scintillement ni saut de cellule)
	_draw_world_particles(world_tl, vp_size)

	# 5. NEIGE 3 COUCHES DE PARALLAXE FLOTTANTE SOUS-PIXEL (glisse au pixel près sans écraser le décor)
	_draw_snowflakes(vp_size)


func _draw_snow_ground(
	origin_cx: int,
	origin_cy: int,
	p_gx: float,
	p_gy: float,
	t_gx: float,
	t_flick: float,
	b_gx: float,
	b_gy: float,
	b_flick: float,
	l_gx: float,
	l_gy: float,
	l_flick: float
) -> void:
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows
	var g_w: int = _ground_cache_w
	var g_h: int = _ground_cache_h
	var g_min_x: int = _ground_cache_min_x
	var g_min_y: int = _ground_cache_min_y

	# Passe 1 : copie rapide du terrain statique précalculé (zéro calcul de lumière sur les 85%+ de l'écran non éclairés)
	var x_start: int = maxi(0, g_min_x - origin_cx)
	var x_end: int = mini(c_count, g_min_x + g_w - origin_cx)
	var y_start: int = maxi(0, g_min_y - origin_cy)
	var y_end: int = mini(r_count, g_min_y + g_h - origin_cy)
	if x_start >= x_end or y_start >= y_end:
		return

	var base_src_x: int = origin_cx - g_min_x
	_canvas.blit_grid_region(_ground_chars, _ground_colors, g_w, x_start, x_end, y_start, y_end, base_src_x, origin_cy - g_min_y)

	# Passe 2 : éclairage analytique uniquement dans les boîtes englobantes serrées des 3 sources
	var warm_fire_lo: Color = Color(0.910, 0.525, 0.227, 1.0)
	var warm_fire_hi: Color = Color(1.000, 0.878, 0.541, 1.0)
	var warm_torch_lo: Color = Color(0.949, 0.573, 0.188, 1.0)
	var warm_torch_hi: Color = Color(1.000, 0.886, 0.447, 1.0)

	# 2a. Lueur du terrier
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
		b_gx, b_gy, 36.0, 14.5, 2.9, 1.45, b_flick, 0.88, 0.94, 0.14, warm_fire_lo, warm_fire_hi
	)

	# 2b. Lueur des lanternes sur le sentier (centrale + passage Est vers le Hameau)
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
		l_gx, l_gy, 17.0, 6.0, 2.4, 1.6, 0.78 * l_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
	)
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
		(EAST_LANTERN_WORLD_POS.x + 16.0) / _canvas.cell_w, EAST_LANTERN_WORLD_POS.y / _canvas.cell_h,
		17.0, 6.0, 2.4, 1.6, 0.78 * l_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
	)
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
		(SOUTH_LANTERN_WORLD_POS.x + 16.0) / _canvas.cell_w, SOUTH_LANTERN_WORLD_POS.y / _canvas.cell_h,
		17.0, 6.0, 2.4, 1.6, 0.78 * l_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
	)

	# 2c. Halo + cône directionnel de la torche du joueur
	var p_min_x: int = maxi(x_start, int(floor(minf(t_gx - 36.0, p_gx - 37.0))) - origin_cx)
	var p_max_x: int = mini(x_end, int(ceil(maxf(t_gx + 36.0, p_gx + 37.0))) - origin_cx + 1)
	var p_min_y: int = maxi(y_start, int(floor(p_gy - 21.0)) - origin_cy)
	var p_max_y: int = mini(y_end, int(ceil(p_gy + 21.0)) - origin_cy + 1)
	if p_min_x < p_max_x and p_min_y < p_max_y:
		var aim_x: float = _player.aim_dir.x
		var aim_y: float = _player.aim_dir.y * 2.0
		var inv_rx: float = 1.0 / 21.0
		var inv_ry: float = 1.0 / 9.5
		for y: int in range(p_min_y, p_max_y):
			var wy: int = origin_cy + y
			var wy_f: float = float(wy)
			var dy_p: float = (wy_f - p_gy) * inv_ry
			var dy_p2: float = dy_p * dy_p
			var rel_y: float = (wy_f - p_gy) * 2.0
			var rel_y2: float = rel_y * rel_y
			var row_dst: int = y * c_count
			var row_src: int = (wy - g_min_y) * g_w + base_src_x
			for x: int in range(p_min_x, p_max_x):
				var wx: int = origin_cx + x
				var wx_f: float = float(wx)
				var torch_g: float = 0.0

				var dx_p: float = (wx_f - t_gx) * inv_rx
				var dist_p2: float = dx_p * dx_p + dy_p2
				if dist_p2 < 2.8:
					var f_p: float = 1.0 - dist_p2 * 0.35714
					torch_g = f_p * f_p * f_p * t_flick

				var rel_x: float = wx_f - p_gx
				var rel_len2: float = rel_x * rel_x + rel_y2
				if rel_len2 > 0.25 and rel_len2 < 1296.0:
					var dot_raw: float = rel_x * aim_x + rel_y * aim_y
					if dot_raw > 0.0 and dot_raw * dot_raw > 0.1764 * rel_len2:
						var rel_len: float = sqrt(rel_len2)
						var dot_dir: float = dot_raw / rel_len
						var cone_ang: float = (dot_dir - 0.42) / 0.58
						var cone_dist: float = 1.0 - (rel_len / 36.0)
						var cone_g: float = cone_ang * cone_ang * cone_dist * 1.08 * t_flick
						if cone_g > torch_g:
							torch_g = cone_g

				if torch_g <= 0.03:
					continue

				var dst_i: int = row_dst + x
				if _canvas.chars[dst_i] == 32:
					continue
				var col: Color = _canvas.fg[dst_i]
				var t_hi: float = clampf(torch_g, 0.0, 1.0)
				_canvas.fg[dst_i] = col.lerp(warm_torch_lo.lerp(warm_torch_hi, t_hi), clampf(torch_g * 0.90, 0.0, 0.94))


func _apply_ground_radial_light(
	origin_cx: int,
	origin_cy: int,
	x_start: int,
	x_end: int,
	y_start: int,
	y_end: int,
	base_src_x: int,
	lx: float,
	ly: float,
	rx: float,
	ry: float,
	max_d2: float,
	falloff_k: float,
	intensity: float,
	mix_scale: float,
	mix_cap: float,
	sparkle_min: float,
	col_lo: Color,
	col_hi: Color
) -> void:
	var bound_rad: float = sqrt(max_d2)
	var min_x: int = maxi(x_start, int(floor(lx - rx * bound_rad)) - origin_cx)
	var max_x: int = mini(x_end, int(ceil(lx + rx * bound_rad)) - origin_cx + 1)
	var min_y: int = maxi(y_start, int(floor(ly - ry * bound_rad)) - origin_cy)
	var max_y: int = mini(y_end, int(ceil(ly + ry * bound_rad)) - origin_cy + 1)
	if min_x >= max_x or min_y >= max_y:
		return

	var c_count: int = _canvas.cols
	var g_w: int = _ground_cache_w
	var g_min_y: int = _ground_cache_min_y
	var inv_rx: float = 1.0 / rx
	var inv_ry: float = 1.0 / ry
	var inv_max_d2: float = 1.0 / max_d2

	for y: int in range(min_y, max_y):
		var wy: int = origin_cy + y
		var dy: float = (float(wy) - ly) * inv_ry
		var dy2: float = dy * dy
		if dy2 >= max_d2:
			continue
		var row_dst: int = y * c_count
		var row_src: int = (wy - g_min_y) * g_w + base_src_x
		for x: int in range(min_x, max_x):
			var wx: int = origin_cx + x
			var dx: float = (float(wx) - lx) * inv_rx
			var d2: float = dx * dx + dy2
			if d2 >= max_d2:
				continue
			var f_d: float = 1.0 - d2 * inv_max_d2
			var g: float = f_d * f_d * f_d * intensity
			if g <= 0.03:
				continue

			var dst_i: int = row_dst + x
			if _canvas.chars[dst_i] == 32:
				continue
			var col: Color = _canvas.fg[dst_i]
			_canvas.fg[dst_i] = col.lerp(col_lo.lerp(col_hi, clampf(g, 0.0, 1.0)), clampf(g * mix_scale, 0.0, mix_cap))


func _draw_footprints(origin_cx: int, origin_cy: int) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	for fp: Dictionary in _footprints:
		var pos: Vector2 = fp["pos"] as Vector2
		var gx: int = int(round(pos.x / cw)) - origin_cx
		var gy: int = int(round(pos.y / ch_h)) - origin_cy
		var fade: float = 1.0 - clampf((fp["age"] as float) / (fp["life"] as float), 0.0, 1.0)
		var col: Color = Color(0.18, 0.27, 0.44, 1.0).lerp(Color(0.55, 0.68, 0.86, 1.0), 1.0 - fade)
		_canvas.put(gx, gy, fp["code"] as int, col)


func _draw_tree(
	tree: Dictionary,
	origin_cx: int,
	origin_cy: int,
	wind: float,
	b_gx: float,
	b_gy: float,
	b_flick: float,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	l_gx: float,
	l_gy: float,
	l_flick: float
) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows

	var pos: Vector2 = tree["pos"] as Vector2
	var cx: int = int(round(pos.x / cw)) - origin_cx
	var base_y: int = int(round(pos.y / ch_h)) - origin_cy
	var w_gx: float = pos.x / cw
	var w_gy: float = pos.y / ch_h
	var sway_amt: float = wind * 0.09 + sin(_sim_time * 1.15 + (tree["sway_phase"] as float)) * 0.24

	# Lueur du terrier sur ce sapin
	var dx_b: float = (w_gx - b_gx) / 38.0
	var dy_b: float = (w_gy - b_gy) / 18.0
	var db2: float = dx_b * dx_b + dy_b * dy_b
	var fire_glow: float = exp(-db2 * 1.45) * b_flick if db2 < 2.8 else 0.0

	# Lueur de la torche du joueur sur ce sapin
	var dx_t: float = (w_gx - t_gx) / 28.0
	var dy_t: float = (w_gy - t_gy) / 16.0
	var dt2: float = dx_t * dx_t + dy_t * dy_t
	var torch_glow: float = exp(-dt2 * 1.4) * t_flick * 0.95 if dt2 < 2.6 else 0.0

	# Lueur de la lanterne sur poteau
	var dx_l: float = (w_gx - l_gx) / 20.0
	var dy_l: float = (w_gy - l_gy) / 12.0
	var dl2: float = dx_l * dx_l + dy_l * dy_l
	var lan_glow: float = exp(-dl2 * 1.5) * l_flick * 0.65 if dl2 < 2.2 else 0.0

	var rows_dy: PackedInt32Array = tree["rows_dy"] as PackedInt32Array
	var rows_sway: PackedFloat32Array = tree["rows_sway"] as PackedFloat32Array
	var rows_start: PackedInt32Array = tree["rows_start"] as PackedInt32Array
	var rows_len: PackedInt32Array = tree["rows_len"] as PackedInt32Array
	var cell_codes: PackedInt32Array = tree["cell_codes"] as PackedInt32Array
	var cell_colors: PackedColorArray = tree["cell_colors"] as PackedColorArray
	var row_count: int = rows_dy.size()

	# Chemin ultra-rapide (~85-90% des sapins : hors portée de toute lumière chaude)
	var mark_fg: bool = _canvas.mark_foreground
	if fire_glow <= 0.025 and torch_glow <= 0.03 and lan_glow <= 0.03:
		for r: int in range(row_count):
			var py: int = base_y + rows_dy[r]
			if py < 0 or py >= r_count:
				continue
			var r_len: int = rows_len[r]
			var half_w: int = r_len >> 1
			var sway_w: float = rows_sway[r]
			var row_x0: int = cx + (int(round(sway_amt * sway_w)) if sway_w > 0.0 else 0) - half_w
			var k_min: int = maxi(0, -row_x0)
			var k_max: int = mini(r_len, c_count - row_x0)
			if k_min >= k_max:
				continue
			var dst_base: int = py * c_count + row_x0
			var src_base: int = rows_start[r]
			if mark_fg:
				for k: int in range(k_min, k_max):
					var dst_i: int = dst_base + k
					var src_i: int = src_base + k
					_canvas.chars[dst_i] = cell_codes[src_i]
					_canvas.fg[dst_i] = cell_colors[src_i]
					_canvas.fg_mask[dst_i] = 1
			else:
				for k: int in range(k_min, k_max):
					var dst_i: int = dst_base + k
					var src_i: int = src_base + k
					_canvas.chars[dst_i] = cell_codes[src_i]
					_canvas.fg[dst_i] = cell_colors[src_i]
		return

	# Chemin éclairé (uniquement les quelques sapins proches du joueur, du terrier ou de la lanterne)
	var rows_half_w: PackedInt32Array = tree["rows_half_w"] as PackedInt32Array
	var rows_frac: PackedFloat32Array = tree["rows_frac"] as PackedFloat32Array
	var cell_flags: PackedByteArray = tree["cell_flags"] as PackedByteArray

	var fire_dir: int = -1 if w_gx > b_gx else 1
	var torch_dir: int = -1 if w_gx > t_gx else 1
	var lan_dir: int = -1 if w_gx > l_gx else 1
	var has_fire: bool = fire_glow > 0.025
	var has_torch: bool = torch_glow > 0.03
	var has_lan: bool = lan_glow > 0.03

	var trunk_fire_col: Color = Color(0.949, 0.525, 0.188, 1.0)
	var trunk_torch_col: Color = Color(1.0, 0.718, 0.149, 1.0)
	var snow_fire_col: Color = Color(1.0, 0.725, 0.439, 1.0)
	var pine_fire_col: Color = Color(0.882, 0.439, 0.141, 1.0)
	var lan_warm_col: Color = Color(1.0, 0.72, 0.24, 1.0)
	var torch_warm_col: Color = Color(1.0, 0.718, 0.165, 1.0)

	for r: int in range(row_count):
		var py: int = base_y + rows_dy[r]
		if py < 0 or py >= r_count:
			continue
		var r_len: int = rows_len[r]
		var half_w: int = rows_half_w[r]
		var sway_w: float = rows_sway[r]
		var row_x0: int = cx + (int(round(sway_amt * sway_w)) if sway_w > 0.0 else 0) - half_w
		var k_min: int = maxi(0, -row_x0)
		var k_max: int = mini(r_len, c_count - row_x0)
		if k_min >= k_max:
			continue

		var dst_base: int = py * c_count + row_x0
		var src_base: int = rows_start[r]
		var frac: float = rows_frac[r]
		var is_trunk: bool = frac < 0.0
		var inv_hw: float = 1.0 / float(maxi(1, half_w))
		var vert_fire: float = fire_glow * (0.30 + 0.85 * frac) if (has_fire and not is_trunk) else 0.0
		var vert_torch: float = torch_glow * (0.25 + 0.90 * frac) if (has_torch and not is_trunk) else 0.0
		var vert_lan: float = lan_glow * (0.25 + 0.85 * frac) if (has_lan and not is_trunk) else 0.0

		for k: int in range(k_min, k_max):
			var src_i: int = src_base + k
			var col: Color = cell_colors[src_i]
			var dx: int = k - half_w

			if is_trunk:
				if has_fire:
					var lit_f: float = clampf(fire_glow * (1.0 if (dx * fire_dir >= 0) else 0.42) * 1.15, 0.0, 1.0)
					col = col.lerp(trunk_fire_col, lit_f * 0.85)
				if has_torch:
					var lit_t: float = clampf(torch_glow * (1.0 if (dx * torch_dir >= 0) else 0.28), 0.0, 1.0)
					if lit_t > 0.04:
						col = col.lerp(trunk_torch_col, lit_t * 0.75)
			else:
				var edge_ratio: float = float(absi(dx)) * inv_hw
				if vert_fire > 0.025:
					var facing_f: float = 0.65 if dx == 0 else ((0.72 + 0.35 * edge_ratio) if (dx * fire_dir > 0) else 0.18)
					var lit_f: float = clampf(vert_fire * facing_f, 0.0, 1.0)
					if cell_flags[src_i] == 2:
						col = col.lerp(snow_fire_col, lit_f * 0.78)
					else:
						col = col.lerp(pine_fire_col, lit_f * 0.82)
				if vert_lan > 0.03:
					var facing_l: float = 0.60 if dx == 0 else (0.85 if (dx * lan_dir > 0) else 0.15)
					var lit_l: float = clampf(vert_lan * facing_l, 0.0, 1.0)
					if lit_l > 0.04:
						col = col.lerp(lan_warm_col, lit_l * 0.65)
				if vert_torch > 0.03:
					var facing_t: float = 0.60 if dx == 0 else ((0.82 + 0.25 * edge_ratio) if (dx * torch_dir > 0) else 0.12)
					var lit_t: float = clampf(vert_torch * facing_t, 0.0, 1.0)
					if lit_t > 0.04:
						col = col.lerp(torch_warm_col, lit_t * 0.76)

			var dst_i: int = dst_base + k
			_canvas.chars[dst_i] = cell_codes[src_i]
			_canvas.fg[dst_i] = col
			if mark_fg:
				_canvas.fg_mask[dst_i] = 1


func _draw_rock(
	rock: Dictionary,
	origin_cx: int,
	origin_cy: int,
	b_gx: float,
	b_gy: float,
	b_flick: float,
	t_gx: float,
	p_gy: float,
	t_flick: float
) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var pos: Vector2 = rock["pos"] as Vector2
	var cx: int = int(round(pos.x / cw)) - origin_cx
	var base_y: int = int(round(pos.y / ch_h)) - origin_cy
	var w_gx: float = pos.x / cw
	var w_gy: float = pos.y / ch_h

	var dt_g: float = exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((w_gy - p_gy) / 11.0) ** 2) * 1.4) * t_flick
	var db_g: float = exp(-(((w_gx - b_gx) / 32.0) ** 2 + ((w_gy - b_gy) / 14.0) ** 2) * 1.4) * b_flick
	var warm: float = clampf(maxf(dt_g, db_g), 0.0, 0.85)

	var lines: PackedStringArray
	if (rock["kind"] as int) == 0:
		lines = PackedStringArray(["  _.-~-._  ", " /##:::##\\ ", "`---------'"])
	else:
		lines = PackedStringArray(["  \\*/  ", " ~/*\\~ "])

	var snow_c: Color = Color(0.84, 0.91, 0.98, 1.0).lerp(Color(1.0, 0.76, 0.42, 1.0), warm)
	var rock_c: Color = Color(0.28, 0.36, 0.49, 1.0).lerp(Color(0.88, 0.49, 0.22, 1.0), warm)

	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		var x0: int = cx - line.length() / 2
		var py: int = base_y - (lines.size() - 1 - ry)
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			_canvas.put_str_char(x0 + rx, py, ch, snow_c if ry == 0 else rock_c)


func _draw_lantern_post(lantern_pos: Vector2, origin_cx: int, origin_cy: int, wind: float, l_flick: float) -> void:
	# Exact poteau de lanterne hivernal de winterfall.py (_draw_lantern)
	var lx: int = int(round(lantern_pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(lantern_pos.y / _canvas.cell_h)) - origin_cy
	var sway: int = int(round(sin(_sim_time * 1.15) * 0.55 + clampf(wind * 0.08, -0.45, 0.45)))

	var post_col: Color = Color(0.424, 0.337, 0.282, 1.0)
	var snow_cap: Color = Color(0.878, 0.925, 0.988, 1.0)
	var iron_col: Color = Color(0.329, 0.369, 0.447, 1.0)
	var amber_core: Color = Color(1.15, 0.82, 0.32, 1.0).lerp(Color(1.42, 1.12, 0.58, 1.0), l_flick)
	var amber_frame: Color = Color(0.659, 0.361, 0.141, 1.0).lerp(Color(0.925, 0.620, 0.243, 1.0), l_flick)

	var post_rows: Array = [
		[-6, 0, "_", snow_cap], [-6, 1, "_", snow_cap], [-6, 2, "_", snow_cap],
		[-5, 0, "|", post_col], [-5, 1, "-", iron_col], [-5, 2, "+", iron_col],
		[-4, 0, "|", post_col], [-3, 0, "|", post_col], [-2, 0, "|", post_col],
		[-1, 0, "|", post_col],
		[0, -1, "_", Color(0.698, 0.776, 0.886, 1.0)], [0, 0, "|", post_col], [0, 1, "_", Color(0.698, 0.776, 0.886, 1.0)]
	]
	for entry: Variant in post_rows:
		var e: Array = entry as Array
		_canvas.put_str_char(lx + (e[1] as int), base_y + (e[0] as int), e[2] as String, e[3] as Color)

	var hx: int = lx + 2 + sway
	var hy_l: int = base_y - 4
	_canvas.put_str_char(hx - 1, hy_l, "[", amber_frame)
	_canvas.put_str_char(hx, hy_l, "*", amber_core)
	_canvas.put_str_char(hx + 1, hy_l, "]", amber_frame)
	_canvas.put_str_char(hx, hy_l + 1, "'", amber_frame)


func _draw_south_lake_barrier(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Congères gelées et troncs givrés barrant le sentier Sud vers le Lac Miroir tant que le Hameau n'est pas terminé
	var x_left: int = int(floor((SOUTH_EXIT_X_MIN - 14.0) / _canvas.cell_w)) - origin_cx
	var x_right: int = int(ceil((SOUTH_EXIT_X_MAX + 14.0) / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round((PLAYABLE_MAX.y - 4.0) / _canvas.cell_h)) - origin_cy
	if x_right < 0 or x_left >= _canvas.cols or base_y < -4 or base_y > _canvas.rows + 4:
		return

	var w_gx: float = 0.0
	var w_gy: float = (PLAYABLE_MAX.y - 4.0) / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.35) * t_flick, 0.0, 0.58)
	var wood_col: Color = Color(0.24, 0.20, 0.22, 1.0).lerp(Color(0.76, 0.52, 0.28, 1.0), warm)
	var frost_col: Color = Color(0.62, 0.74, 0.90, 1.0).lerp(Color(0.95, 0.80, 0.58, 1.0), warm * 0.45)
	var drift_col: Color = Color(0.42, 0.54, 0.72, 1.0).lerp(Color(0.84, 0.66, 0.46, 1.0), warm * 0.40)

	var span: int = maxi(1, x_right - x_left)
	for i: int in range(span + 1):
		var gx: int = x_left + i
		if gx < 0 or gx >= _canvas.cols:
			continue
		var top_ch: String = "~" if (i % 3 == 0) else ("*" if (i % 5 == 0) else "_")
		var mid_ch: String = "/" if (i % 4 == 0) else ("\\" if (i % 4 == 2) else "=")
		var bot_ch: String = "#" if (i % 3 == 1) else "="
		_canvas.put_str_char(gx, base_y - 2, top_ch, frost_col)
		_canvas.put_str_char(gx, base_y - 1, mid_ch, wood_col if (mid_ch == "/" or mid_ch == "\\") else drift_col)
		_canvas.put_str_char(gx, base_y, bot_ch, wood_col)
		if i % 6 == 3:
			_canvas.put_str_char(gx, base_y - 3, "^", frost_col * 0.88)


func _draw_burrow_mound(origin_cx: int, origin_cy: int, b_flick: float) -> void:
	# Grande tanière imposante (35 cols x 10 lignes, ~280x160 px) : butte enneigée, racines et haute ouverture chaude
	var cx: int = int(round(BURROW_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BURROW_WORLD_POS.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = PackedStringArray([
		"          _..-~*~*~-~.._           ",
		"      .-'~*:*~-~*~*~-~*:*~'-.      ",
		"    .'~*~  / ~~~~~~~~~ \\  ~*~'.    ",
		"   /###/  /  .-------.  \\  \\###\\   ",
		"  /###/  /  /   ^*^   \\  \\  \\###\\  ",
		" /###/  /  |  *#&#&#*  |  \\  \\###\\ ",
		" |###|  |  | *&#&#&#&* |  |  |###| ",
		" /###/  /  |  ~*&#&*~  |  \\  \\###\\ ",
		"/###/  /__/   ~~***~~   \\__\\  \\###\\",
		"\\__/  /___/   .~~~~~ .   \\___\\  \\__/"
	])
	var mask: PackedStringArray = PackedStringArray([
		"          SSSSSSSSSSSSSS           ",
		"      SSSSSSSSSSSSSSSSSSSSSSS      ",
		"    SSSSS  R RRRRRRRRR R  SSSSS    ",
		"   DRRR  R  RRRRRRRRRRR  R  RRRD   ",
		"  DRRR  R  R   FFGFG   R  R  RRRD  ",
		" DRRR  R  R  FFGGGGGFF  R  R  RRRD ",
		" DRRR  R  R FGGGGGGGGGF R  R  RRRD ",
		" DRRR  R  R  FFGGGGGFF  R  R  RRRD ",
		"DRRR  RRRR   FFFFFFFFF   RRRR  RRRD",
		"RRRR  RRRRR   FFFFFFFF   RRRRR  RRRR"
	])

	var flame_chars: PackedStringArray = PackedStringArray(["^", "*", "~", "&", "#"])
	var snow_col: Color = Color(0.86, 0.93, 1.0, 1.0).lerp(Color(1.0, 0.80, 0.50, 1.0), 0.25 * b_flick)
	var root_col: Color = Color(0.42, 0.27, 0.17, 1.0).lerp(Color(0.86, 0.45, 0.18, 1.0), 0.35 * b_flick)
	var rock_col: Color = Color(0.24, 0.28, 0.38, 1.0).lerp(Color(0.68, 0.34, 0.15, 1.0), 0.28 * b_flick)
	var fire_outer: Color = Color(1.22, 0.48, 0.14, 1.0) * b_flick
	var fire_core: Color = Color(1.52, 1.02, 0.38, 1.0) * b_flick

	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1

	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry]
		var py: int = y0 + ry
		var first_ns: int = -1
		var last_ns: int = -1
		for idx_c: int in range(line.length()):
			if line.substr(idx_c, 1) != " ":
				if first_ns < 0:
					first_ns = idx_c
				last_ns = idx_c
		for rx: int in range(mini(line.length(), mline.length())):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			if ch == " ":
				if ry >= 2 and first_ns < rx and rx < last_ns:
					_canvas.clear_cell(px, py)
				continue
			var mk: String = mline.substr(rx, 1)
			if mk == "G" or mk == "F":
				var anim_idx: int = int(_sim_time * 9.0 + float(rx * 3 + ry * 5)) % flame_chars.size()
				var fch: String = flame_chars[anim_idx]
				_canvas.put_str_char(px, py, fch, fire_core if mk == "G" else fire_outer)
			elif mk == "S":
				_canvas.put_str_char(px, py, ch, snow_col)
			elif mk == "R":
				_canvas.put_str_char(px, py, ch, root_col)
			else:
				_canvas.put_str_char(px, py, ch, rock_col)


func _draw_player_walker(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	b_gx: float,
	b_gy: float,
	b_flick: float
) -> void:
	# Personnage réaliste distinct (Homme / Femme, 9 lignes) avec torche vacillante
	# Rendu sur la couche flottante sous-pixel pour une fluidité absolue au pixel près (165+ FPS)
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

	var flame_pair: Array = WinterfallSprites.TORCH_FLAME_GLYPHS[int(_sim_time * 11.0) % WinterfallSprites.TORCH_FLAME_GLYPHS.size()] as Array
	var tdir: float = 1.0 if _player.facing_right else -1.0

	var p_gx: float = p_pos.x / cw
	var p_gy: float = p_pos.y / ch_h
	var db2: float = ((p_gx - b_gx) / 36.0) ** 2 + ((p_gy - b_gy) / 16.0) ** 2
	var fire_lit: float = exp(-db2 * 1.25) * b_flick if db2 < 2.8 else 0.0

	var night_back_shadow: Color = Color(0.110, 0.155, 0.255, 1.0)
	var torch_amber: Color = Color(1.0, 0.718, 0.012, 1.0)
	var torch_orange: Color = Color(0.984, 0.522, 0.0, 1.0)

	# Marge de propreté de 1 cellule vide autour de la silhouette (détachement figure/fond immédiat)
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
				var ft: float = clampf(0.45 + 0.55 * (t_flick - 0.65) / 0.55, 0.0, 1.0)
				col = torch_orange.lerp(torch_amber, ft) * 1.38 # Léger HDR pour Glow doux
				if ry == 1:
					col = col.lerp(Color(1.45, 1.32, 0.82, 1.0), 0.35)
				_canvas.put_floating_str_char(px, py, ch, col, true, false)
				continue
			elif zone == "K":
				var skin_base: Color = palette["K"] as Color
				col = skin_base.lerp(Color(1.0, 0.78, 0.52, 1.0), 0.28 * t_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.62 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = hypot((wx_p - t_gx) * 0.75, (wy_p - t_gy) * 1.1)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick

				if facing_torch > 0.38:
					var lit_amt: float = clampf(falloff * (0.24 + 0.66 * facing_torch), 0.0, 0.68)
					var warm_target: Color = torch_orange.lerp(torch_amber, facing_torch * 0.65)
					col = base_col.lerp(warm_target, lit_amt)
				else:
					var cool_amt: float = clampf((0.42 - facing_torch) * 0.55, 0.0, 0.22)
					col = base_col.lerp(night_back_shadow, cool_amt)

				if fire_lit > 0.05:
					col = col.lerp(Color(0.961, 0.541, 0.188, 1.0), fire_lit * 0.32)

			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_shadow_apparition(world_tl: Vector2) -> void:
	# Silhouette sombre et silencieuse au loin entre les sapins (mélancolique, se fond dans la nuit)
	var frame_idx: int = int(_shadow_age * 2.8) % 4
	var art: PackedStringArray = WinterfallSprites.get_shadow_figure_frame(_shadow_dir > 0.0, frame_idx)
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var screen_x0: float = (_shadow_pos.x - world_tl.x) - float(sw) * cw * 0.5
	var screen_y0: float = (_shadow_pos.y - world_tl.y) - float(sh - 1) * ch_h

	var bg_col: Color = _canvas.bg_color
	var body_dark: Color = Color(0.085, 0.125, 0.215, 1.0)
	var rim_cool: Color = Color(0.215, 0.300, 0.455, 1.0)

	for ry: int in range(sh):
		var py: float = screen_y0 + float(ry) * ch_h
		var line: String = art[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var px: float = screen_x0 + float(rx) * cw
			# Dissout progressivement en fins points/brume lors du fondu
			if _shadow_alpha < 0.55:
				var h_fade: int = ((rx * 31 + ry * 17) & 15)
				if float(h_fade) / 16.0 > _shadow_alpha * 1.8:
					continue
			var is_rim: bool = (rx <= 2 or rx >= sw - 3 or ry <= 1)
			var base_c: Color = rim_cool if is_rim else body_dark
			var col: Color = bg_col.lerp(base_c, _shadow_alpha)
			var glyph: String = "." if _shadow_alpha < 0.32 else ch
			_canvas.put_floating_str_char(px, py, glyph, col, true)


func _draw_world_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw
	var max_y: float = vp_size.y + ch_h

	# Braises chaudes du terrier (flottantes au pixel près, sans écraser ni faire scintiller le décor)
	for e: Dictionary in _embers:
		var sx: float = (e["x"] as float) - world_tl.x
		var sy: float = (e["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((e["age"] as float) / (e["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.42, 0.92, 0.34, 1.0).lerp(Color(0.62, 0.22, 0.08, 1.0), frac)
		_canvas.put_floating_char(sx, sy, e["code"] as int, col, false, false)

	# Étincelles de la torche
	for sp: Dictionary in _torch_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.45, 1.08, 0.38, 1.0).lerp(Color(0.70, 0.28, 0.08, 1.0), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	# Buée froide dans l'air nocturne
	for bp: Dictionary in _breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.35 else (126 if frac < 0.72 else 46) # o ~ .
		var col: Color = Color(0.78, 0.88, 0.98, 1.0).lerp(Color(0.20, 0.28, 0.44, 1.0), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)


func _draw_snowflakes(vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var c0: Color = Color(0.45, 0.58, 0.78, 0.82)
	var c1: Color = Color(0.72, 0.84, 0.96, 0.90)
	var c2: Color = Color(0.94, 0.97, 1.0, 0.96)
	var max_x: float = vp_size.x + cw
	var max_y: float = vp_size.y + ch_h
	var draw_count: int = mini(_flakes.size(), int(round(125.0 * GameState.get_weather_density_multiplier())))
	for i: int in range(draw_count):
		var fl: Dictionary = _flakes[i]
		var sx: float = (fl["x"] as float) * cw
		var sy: float = (fl["y"] as float) * ch_h
		if sx > max_x or sy > max_y:
			continue
		var l_idx: int = fl["layer"] as int
		var col: Color = c0 if l_idx == 0 else (c1 if l_idx == 1 else c2)
		_canvas.put_floating_char(sx, sy, fl["code"] as int, col, false, false)


func _is_on_trail(world_pos: Vector2) -> bool:
	for i: int in range(_main_trail.size() - 1):
		if _distance_to_segment(world_pos, _main_trail[i], _main_trail[i + 1]) < 32.0:
			return true
	for branch: PackedVector2Array in _side_trails:
		for i: int in range(branch.size() - 1):
			if _distance_to_segment(world_pos, branch[i], branch[i + 1]) < 22.0:
				return true
	return false


func _is_in_clear_zone(pos: Vector2) -> bool:
	if pos.distance_to(DEFAULT_SPAWN) < 255.0:
		return true
	if pos.distance_to(BURROW_WORLD_POS) < 220.0:
		return true
	# Dégage complètement toute la ligne de vue DEVANT la tanière (sud & sud-ouest)
	if pos.y > BURROW_WORLD_POS.y - 24.0 and pos.y < BURROW_WORLD_POS.y + 275.0 and absf(pos.x - BURROW_WORLD_POS.x) < 210.0:
		return true
	if pos.distance_to(LANTERN_WORLD_POS) < 130.0:
		return true
	for i: int in range(_main_trail.size() - 1):
		if _distance_to_segment(pos, _main_trail[i], _main_trail[i + 1]) < 110.0:
			return true
	for branch: PackedVector2Array in _side_trails:
		for i: int in range(branch.size() - 1):
			if _distance_to_segment(pos, branch[i], branch[i + 1]) < 72.0:
				return true
	return false


func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _is_too_close(candidate: Vector2, others: Array[Vector2], min_dist: float) -> bool:
	var min_sq: float = min_dist * min_dist
	for p: Vector2 in others:
		if candidate.distance_squared_to(p) < min_sq:
			return true
	return false


func hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)
