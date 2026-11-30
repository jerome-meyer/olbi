extends Node2D

## Zone 2 : La Lisière & le Premier Hameau en Pure-ASCII TrueColor (moteur AsciiGridCanvas natif, zéro HUD).
## Ouest : lisière boisée, 4 lapins d'hiver (snow/fawn) et talus de racines du Terrier des lapins.
## Est : 3 chalets enneigés (Chalet Silencieux + Ancien Atelier verrouillé par 2 braseros givrés), fumées calmes, lanternes, aurore boréale.

const DEFAULT_SPAWN: Vector2 = Vector2(-1740.0, 220.0)
const WARREN_WORLD_POS: Vector2 = Vector2(-780.0, 118.0)
const HORIZON_WORLD_Y: float = 56.0

const PLAYABLE_MIN: Vector2 = Vector2(-1860.0, 96.0)
const PLAYABLE_MAX: Vector2 = Vector2(1860.0, 440.0)
const WORLD_MIN: Vector2 = Vector2(-2060.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2060.0, 620.0)

const WORKSHOP_UNLOCK_FLAG: String = "hamlet_workshop_unlocked"

const CHALET_DEFS: Array[Dictionary] = [
	{"pos": Vector2(220.0, 108.0), "kind": "closed"},
	{"pos": Vector2(840.0, 122.0), "kind": "house"},
	{"pos": Vector2(1440.0, 104.0), "kind": "workshop"}
]

const BRAZIER_DEFS: Array[Dictionary] = [
	{"name": "BrazierWest", "pos": Vector2(380.0, 184.0), "flag_id": "hamlet_brazier_west"},
	{"name": "BrazierEast", "pos": Vector2(1305.0, 178.0), "flag_id": "hamlet_brazier_east"}
]

const LANTERN_POSITIONS: Array[Vector2] = [
	Vector2(-1420.0, 152.0),
	Vector2(-320.0, 166.0),
	Vector2(530.0, 158.0),
	Vector2(1140.0, 154.0)
]

const PINE_INNER_GLYPHS: PackedInt32Array = [94, 65, 35, 77, 118, 42]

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
var _rabbits: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _smoke_puffs: Array[Dictionary] = []
var _warren_embers: Array[Dictionary] = []
var _brazier_sparks: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _breath_puffs: Array[Dictionary] = []
var _footprints: Array[Dictionary] = []
var _braziers: Array[ThermalTarget] = []
var _workshop_passage: LockablePassage = null
var _workshop_visual_unlocked: bool = false
var _main_road: PackedVector2Array = PackedVector2Array()
var _warren_branch: PackedVector2Array = PackedVector2Array()

var _last_breath_t: float = -10.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _lantern_flicker_timers: PackedFloat32Array = PackedFloat32Array()
var _lantern_flicker_cooldowns: PackedFloat32Array = PackedFloat32Array()
var _warren_flicker_timer: float = 0.0
var _warren_flicker_cooldown: float = 5.5

var _thought_overlay: ThoughtOverlay = null
var _edge_thought_cooldown: float = 0.0

# Cache statique précalculé du sol neigeux et des sentiers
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
	GameState.set_current_zone("hamlet")

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -240
		_camera.limit_bottom = 520
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("hamlet")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_lantern_flicker_timers.resize(LANTERN_POSITIONS.size())
	_lantern_flicker_timers.fill(0.0)
	_lantern_flicker_cooldowns.resize(LANTERN_POSITIONS.size())
	for i: int in range(LANTERN_POSITIONS.size()):
		_lantern_flicker_cooldowns[i] = randf_range(2.2, 5.2)

	_build_roads()
	_rebuild_ground_cache()
	_populate_world()
	_init_rabbits()
	_init_stars_and_particles()
	_create_portals_and_colliders()
	_create_perimeter_walls()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_update_rabbits(dt)
	_update_braziers(dt)
	_update_particles(dt)
	_update_contextual_thoughts(dt)
	_check_west_zone_transition()
	_render_frame()
	_canvas.present()


func _check_west_zone_transition() -> void:
	if SceneManager.is_transitioning or GameState.is_dialogue_open:
		return
	var p: Vector2 = _player.global_position
	if p.x < PLAYABLE_MIN.x + 12.0:
		var ret_pos: Vector2 = Vector2(828.0, clampf(p.y - 15.0, 110.0, 230.0))
		SceneManager.transition_to("res://scenes/Forest.tscn", "forest", ret_pos, 0.55)


func _build_roads() -> void:
	_main_road = PackedVector2Array([
		Vector2(-1980.0, 218.0),
		Vector2(-1520.0, 206.0),
		Vector2(-1060.0, 224.0),
		Vector2(-620.0, 216.0),
		Vector2(-180.0, 210.0),
		Vector2(240.0, 204.0),
		Vector2(840.0, 220.0),
		Vector2(1440.0, 206.0),
		Vector2(1580.0, 204.0)
	])
	_warren_branch = PackedVector2Array([
		Vector2(-860.0, 222.0),
		Vector2(-815.0, 176.0),
		Vector2(-780.0, 140.0)
	])


func _rebuild_ground_cache() -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	_ground_cache_cell_w = cw
	_ground_cache_cell_h = ch_h

	var pad_x: float = 240.0
	_ground_cache_min_x = int(floor((WORLD_MIN.x - pad_x) / cw))
	_ground_cache_min_y = int(floor(HORIZON_WORLD_Y / ch_h))
	var max_x: int = int(ceil((WORLD_MAX.x + pad_x) / cw))
	var max_y: int = int(ceil((WORLD_MAX.y + 180.0) / ch_h))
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
			var on_road: bool = _is_on_road(Vector2(wx_f * cw, world_y))

			# Longues courbes de congères très espacées et strictement ancrées sur (wx, wy)
			var drift_wave: float = sin(wx_f * 0.030 + wy_f * 0.16) * 0.62 + cos(wx_f * 0.017 - wy_f * 0.11) * 0.38
			var on_drift_ridge: bool = absf(drift_wave - 0.52) < 0.095

			var code: int = 32
			if on_road:
				# Bande de chemin calme & dégagée (~12% de remplissage très fin)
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
			if on_road:
				col = trail_col
			else:
				var base_c: Color = valley_col.lerp(mid_col, depth_t * 0.85)
				col = base_c.lerp(crest_col, clampf((drift_wave * 0.5 + 0.5) * 0.65 + (0.35 if on_drift_ridge else 0.0), 0.0, 1.0))

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			idx += 1


func _populate_world() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 23122342

	var placed: Array[Vector2] = []

	# 1. Lisière boisée à l'Ouest (cimes découpées sur le ciel étoilé)
	var west_trees: Array[Vector2] = [
		Vector2(-1860.0, 88.0), Vector2(-1680.0, 78.0), Vector2(-1480.0, 84.0),
		Vector2(-1280.0, 76.0), Vector2(-1060.0, 80.0), Vector2(-560.0, 78.0),
		Vector2(-380.0, 84.0), Vector2(-160.0, 80.0),
		Vector2(-1760.0, 355.0), Vector2(-1500.0, 380.0), Vector2(-1220.0, 360.0),
		Vector2(-940.0, 392.0), Vector2(-620.0, 372.0), Vector2(-340.0, 398.0),
		Vector2(-1580.0, 128.0), Vector2(-1240.0, 118.0), Vector2(-520.0, 92.0)
	]
	for p: Vector2 in west_trees:
		placed.append(p)
		_add_tree(p, rng, 13, 18)

	# 2. Quelques grands sapins en toile de fond entre les 3 chalets du Hameau (sans jamais boucher les façades)
	var hamlet_backdrop: Array[Vector2] = [
		Vector2(18.0, 80.0), Vector2(465.0, 78.0), Vector2(615.0, 82.0),
		Vector2(1110.0, 76.0), Vector2(1240.0, 82.0), Vector2(1700.0, 86.0),
		Vector2(1820.0, 122.0), Vector2(1860.0, 320.0), Vector2(1680.0, 385.0),
		Vector2(1180.0, 405.0), Vector2(540.0, 412.0), Vector2(60.0, 395.0)
	]
	for p: Vector2 in hamlet_backdrop:
		placed.append(p)
		_add_tree(p, rng, 14, 19)

	# 3. Quelques sapins de fond au-delà de la bordure sud pour fermer doucement l'horizon bas
	var sx: float = -1820.0
	while sx <= 1820.0:
		_add_tree(Vector2(sx + rng.randf_range(-20.0, 20.0), PLAYABLE_MAX.y + rng.randf_range(58.0, 108.0)), rng, 13, 17)
		sx += 220.0

	# 4. Rochers & buissons givrés épars
	var rock_spots: Array[Vector2] = [
		Vector2(-1620.0, 295.0), Vector2(-1320.0, 320.0), Vector2(-1010.0, 152.0),
		Vector2(-460.0, 310.0), Vector2(-120.0, 330.0), Vector2(390.0, 318.0),
		Vector2(690.0, 345.0), Vector2(1060.0, 305.0), Vector2(1590.0, 298.0)
	]
	for i: int in range(rock_spots.size()):
		var kind: int = i % 2
		_rocks.append({"pos": rock_spots[i], "kind": kind})
		if kind == 0:
			_add_circle_collider(rock_spots[i], 18.0)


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
		"snow_load": rng.randf_range(0.65, 1.0),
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
	var cell_flags: PackedByteArray = PackedByteArray()

	var pal: Dictionary = _biome["palette"] as Dictionary
	var trunk_base_col: Color = Color(0.320, 0.215, 0.155, 1.0)
	var dark_pine: Color = pal["tree_dark"] as Color
	var mid_pine: Color = pal["tree_mid"] as Color
	var snow_pine: Color = pal["tree_snow"] as Color
	var moon_edge: Color = Color(0.680, 0.785, 0.915, 1.0)

	var half_tw: int = trunk_w / 2
	for dy: int in range(-trunk_h, 1):
		rows_dy.append(dy)
		rows_sway.append(0.0)
		rows_start.append(cell_codes.size())
		rows_len.append(half_tw * 2 + 1)
		rows_half_w.append(half_tw)
		rows_frac.append(-1.0)
		for dx: int in range(-half_tw, half_tw + 1):
			cell_codes.append(124 if (absi(dx) == half_tw and trunk_w > 1) else 35)
			cell_colors.append(trunk_base_col)
			cell_flags.append(0)

	var foliage_h: int = maxi(4, th - trunk_h)
	var tiers: int = clampi(foliage_h / 3, 3, 9)
	var snow_thresh: float = 0.16 + 0.12 * snow_load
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
			cell_codes.append(94)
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
			var has_snow: bool = (tier_has_snow and (ph < snow_ph_limit or is_edge)) or (dx > 0 and is_edge and frac < 0.42 and tier_pos < 0.35)

			var code: int
			if is_edge:
				code = 47 if dx < 0 else 92
			elif has_snow:
				code = 42 if ph < 8 else (94 if ph < 18 else 126)
			else:
				code = PINE_INNER_GLYPHS[ph % 6]

			cell_codes.append(code)
			if has_snow:
				cell_colors.append(moon_edge if (dx > 0 and edge_ratio > 0.65) else snow_pine)
				cell_flags.append(2)
			else:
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


func _init_rabbits() -> void:
	# 4 lapins d'hiver (2 snow, 2 fawn) autour du talus du Terrier des lapins (Ouest)
	var specs: Array[Dictionary] = [
		{"pos": Vector2(-990.0, 204.0), "home": Vector2(-970.0, 204.0), "variant": "snow", "right": true},
		{"pos": Vector2(-640.0, 255.0), "home": Vector2(-650.0, 245.0), "variant": "fawn", "right": false},
		{"pos": Vector2(-880.0, 315.0), "home": Vector2(-860.0, 305.0), "variant": "fawn", "right": true},
		{"pos": Vector2(-530.0, 174.0), "home": Vector2(-560.0, 178.0), "variant": "snow", "right": false}
	]
	for i: int in range(specs.size()):
		var s: Dictionary = specs[i]
		_rabbits.append({
			"pos": s["pos"] as Vector2,
			"home": s["home"] as Vector2,
			"variant": s["variant"] as String,
			"facing_right": s["right"] as bool,
			"hopping": (i % 2 == 0),
			"state_timer": randf_range(1.6, 3.8),
			"anim_t": randf_range(0.0, 4.0),
			"vel": Vector2.ZERO,
			"freeze_timer": 0.0,
			"freeze_cooldown": 0.0
		})


func _update_rabbits(dt: float) -> void:
	var p_pos: Vector2 = _player.global_position
	for rab: Dictionary in _rabbits:
		var pos: Vector2 = rab["pos"] as Vector2
		if (rab["freeze_cooldown"] as float) > 0.0:
			rab["freeze_cooldown"] = (rab["freeze_cooldown"] as float) - dt

		# Micro-anomalie discrète : un lapin se fige une seconde si tu t'approches très près avant de t'ignorer
		var dist_p: float = pos.distance_to(p_pos)
		if (rab["freeze_timer"] as float) > 0.0:
			rab["freeze_timer"] = (rab["freeze_timer"] as float) - dt
			rab["hopping"] = false
			continue
		elif dist_p < 130.0 and (rab["freeze_cooldown"] as float) <= 0.0:
			rab["freeze_timer"] = 0.90
			rab["freeze_cooldown"] = 8.5
			rab["hopping"] = false
			continue

		rab["anim_t"] = (rab["anim_t"] as float) + dt
		rab["state_timer"] = (rab["state_timer"] as float) - dt

		if rab["hopping"] as bool:
			var vel: Vector2 = rab["vel"] as Vector2
			pos += vel * dt
			var home: Vector2 = rab["home"] as Vector2
			if pos.distance_to(home) > 190.0 or pos.y < 132.0 or pos.y > 355.0:
				vel = (home - pos).normalized() * 54.0
				rab["vel"] = vel
				rab["facing_right"] = vel.x >= 0.0
			rab["pos"] = pos
			if (rab["state_timer"] as float) <= 0.0:
				rab["hopping"] = false
				rab["state_timer"] = randf_range(2.2, 4.6)
		else:
			if (rab["state_timer"] as float) <= 0.0:
				rab["hopping"] = true
				rab["state_timer"] = randf_range(1.4, 2.8)
				var home: Vector2 = rab["home"] as Vector2
				var target: Vector2 = home + Vector2(randf_range(-140.0, 140.0), randf_range(-65.0, 65.0))
				target.y = clampf(target.y, 136.0, 345.0)
				var dir: Vector2 = (target - pos).normalized()
				if dir.length_squared() < 0.01:
					dir = Vector2.RIGHT
				rab["vel"] = dir * randf_range(44.0, 62.0)
				rab["facing_right"] = dir.x >= 0.0


func _init_stars_and_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 234299

	# Étoiles scintillantes dans le ciel nocturne au-dessus de l'horizon
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 42, 43, 39]) # . . * + '
	for i: int in range(95):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.02, 0.78),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.7, 2.0),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	# Neige 3 couches de parallaxe plus lente et apaisante (pool 210 pour Faible / Normale ~125 / Dense)
	for i: int in range(210):
		var layer_idx: int = 0 if i < 95 else (1 if i < 168 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 44, 96]) if layer_idx == 0 else (PackedInt32Array([46, 42, 43, 44]) if layer_idx == 1 else PackedInt32Array([42, 46, 43, 111]))
		var vy: float = rng.randf_range(0.9, 1.7) if layer_idx == 0 else (rng.randf_range(1.8, 3.0) if layer_idx == 1 else rng.randf_range(3.0, 4.6))
		_flakes.append({
			"x": rng.randf_range(0.0, 180.0),
			"y": rng.randf_range(0.0, 60.0),
			"layer": layer_idx,
			"vy": vy,
			"drift": rng.randf_range(-0.4, 0.4),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	# Filets de fumée calmes montant des cheminées des 3 chalets
	for c_idx: int in range(CHALET_DEFS.size()):
		for k: int in range(11):
			_smoke_puffs.append(_make_smoke(c_idx, rng, true))

	# Petites lueurs/braises douces devant l'entrée du Terrier des lapins
	for i: int in range(14):
		_warren_embers.append(_make_warren_ember(rng, true))


func _make_smoke(chalet_idx: int, rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var c_pos: Vector2 = CHALET_DEFS[chalet_idx]["pos"] as Vector2
	var life: float = rng.randf_range(3.2, 5.4)
	return {
		"chalet": chalet_idx,
		"x": c_pos.x + 68.0 + rng.randf_range(-4.0, 4.0),
		"y": c_pos.y - 186.0,
		"vx": rng.randf_range(5.0, 12.0),
		"vy": -rng.randf_range(16.0, 26.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU)
	}


func _make_warren_ember(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.5, 3.0)
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	return {
		"x": WARREN_WORLD_POS.x + rng.randf_range(-20.0, 20.0),
		"y": WARREN_WORLD_POS.y - rng.randf_range(2.0, 16.0),
		"vx": rng.randf_range(-6.0, 6.0),
		"vy": -rng.randf_range(14.0, 28.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _create_portals_and_colliders() -> void:
	# 1. Talus du Terrier des lapins + Portail d'entrée
	var warren_body: StaticBody2D = StaticBody2D.new()
	warren_body.collision_layer = 1
	warren_body.collision_mask = 0
	warren_body.position = WARREN_WORLD_POS
	var w_cs: CollisionShape2D = CollisionShape2D.new()
	var w_rect: RectangleShape2D = RectangleShape2D.new()
	w_rect.size = Vector2(150.0, 44.0)
	w_cs.shape = w_rect
	w_cs.position = Vector2(0.0, -22.0)
	warren_body.add_child(w_cs)
	_colliders_root.add_child(warren_body)

	var warren_portal: Portal = Portal.new()
	warren_portal.name = "RabbitWarrenPortal"
	warren_portal.position = WARREN_WORLD_POS + Vector2(0.0, 26.0)
	warren_portal.prompt_text = "[E]"
	warren_portal.prompt_offset = Vector2(0.0, -112.0)
	warren_portal.warm_theme = true
	warren_portal.interaction_radius = 66.0
	warren_portal.target_scene = "res://scenes/RabbitWarren.tscn"
	warren_portal.target_zone = "rabbit_warren"
	warren_portal.save_current_zone = "hamlet"
	warren_portal.return_position = WARREN_WORLD_POS + Vector2(0.0, 74.0)
	warren_portal.fade_duration = 0.5
	add_child(warren_portal)

	# 2. Les 3 Chalets du Premier Hameau (Chalet Silencieux + Ancien Atelier verrouillé par givre)
	for i: int in range(CHALET_DEFS.size()):
		var c_def: Dictionary = CHALET_DEFS[i]
		var c_pos: Vector2 = c_def["pos"] as Vector2
		var c_kind: String = str(c_def["kind"])

		var body: StaticBody2D = StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = c_pos
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(196.0, 68.0)
		cs.shape = rect
		cs.position = Vector2(0.0, -34.0)
		body.add_child(cs)
		_colliders_root.add_child(body)

		if c_kind == "house":
			var house_portal: Portal = Portal.new()
			house_portal.name = "HamletHousePortal"
			house_portal.position = c_pos + Vector2(0.0, 24.0)
			house_portal.prompt_text = "[E] Entrer"
			house_portal.prompt_offset = Vector2(0.0, -152.0)
			house_portal.warm_theme = true
			house_portal.interaction_radius = 68.0
			house_portal.target_scene = "res://scenes/HamletHouse.tscn"
			house_portal.target_zone = "hamlet_house"
			house_portal.save_current_zone = "hamlet"
			house_portal.return_position = c_pos + Vector2(0.0, 76.0)
			house_portal.fade_duration = 0.5
			add_child(house_portal)
		elif c_kind == "workshop":
			var ws_unlocked: bool = _is_workshop_unlocked()
			var ws_portal: LockablePassage = LockablePassage.new()
			ws_portal.name = "HamletWorkshopPortal"
			ws_portal.position = c_pos + Vector2(0.0, 24.0)
			ws_portal.prompt_text = "[E] Entrer" if ws_unlocked else "[E]"
			ws_portal.prompt_offset = Vector2(0.0, -152.0)
			ws_portal.warm_theme = true
			ws_portal.interaction_radius = 68.0
			ws_portal.required_flag = WORKSHOP_UNLOCK_FLAG
			ws_portal.locked_dialogue_id = "hamlet_workshop_locked"
			ws_portal.target_scene = "res://scenes/HamletWorkshop.tscn"
			ws_portal.target_zone = "hamlet_workshop"
			ws_portal.save_current_zone = "hamlet"
			ws_portal.return_position = c_pos + Vector2(0.0, 76.0)
			ws_portal.fade_duration = 0.5
			add_child(ws_portal)
			_workshop_passage = ws_portal
		else:
			var closed_door: Interactable = Interactable.new()
			closed_door.name = "ClosedChalet_%d" % i
			closed_door.position = c_pos + Vector2(0.0, 24.0)
			closed_door.prompt_text = "[E]"
			closed_door.prompt_offset = Vector2(0.0, -142.0)
			closed_door.warm_theme = false
			closed_door.interaction_radius = 68.0
			closed_door.interacted.connect(_on_closed_door_interacted)
			add_child(closed_door)

	# 3. Colliders des 4 poteaux de lanternes
	for lp: Vector2 in LANTERN_POSITIONS:
		_add_circle_collider(lp, 10.0)

	# 4. Deux braseros givrés (ThermalTarget) déverrouillant la porte de l'Ancien Atelier
	for b_def: Dictionary in BRAZIER_DEFS:
		var b_pos: Vector2 = b_def["pos"] as Vector2
		var target: ThermalTarget = ThermalTarget.new()
		target.name = str(b_def["name"])
		target.position = b_pos
		target.flag_id = str(b_def["flag_id"])
		target.melt_duration = 2.4
		target.cool_rate = 0.25
		target.heat_radius = 115.0
		target.visual_kind = "brazier"
		target.melted.connect(_on_brazier_melted)
		add_child(target)
		_braziers.append(target)
		_add_circle_collider(b_pos, 12.0)

	_workshop_visual_unlocked = _is_workshop_unlocked()
	_sync_workshop_unlock_state(false)


func _is_workshop_unlocked() -> bool:
	return GameState.has_flag(WORKSHOP_UNLOCK_FLAG)


func _sync_workshop_unlock_state(show_feedback: bool) -> void:
	var melted_count: int = 0
	for b_def: Dictionary in BRAZIER_DEFS:
		if GameState.has_flag(str(b_def["flag_id"])):
			melted_count += 1

	var all_melted: bool = melted_count >= BRAZIER_DEFS.size()
	if all_melted and not GameState.has_flag(WORKSHOP_UNLOCK_FLAG):
		GameState.set_flag(WORKSHOP_UNLOCK_FLAG, true)
		if show_feedback and not GameState.has_flag("cinematic_hamlet_workshop_unlock_seen"):
			_play_workshop_unlock_cinematic()
		else:
			_reveal_workshop_thaw(false)
		return

	if _is_workshop_unlocked():
		_workshop_visual_unlocked = true
	if _workshop_passage != null:
		_workshop_passage.set_prompt_text("[E] Entrer" if _workshop_visual_unlocked else "[E]")

	if show_feedback and melted_count == 1 and _thought_overlay != null:
		_thought_overlay.show_thought(
			"« La flamme reprend dans le brasero… Une vieille conduite craque doucement sous la neige. »",
			4.6
		)


func _play_workshop_unlock_cinematic() -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()

	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var start_cam: Vector2 = _camera.get_screen_center_position() if _camera != null else _player.global_position
	var ws_pos: Vector2 = CHALET_DEFS[2]["pos"] as Vector2
	var cam_target: Vector2 = Vector2(ws_pos.x, ws_pos.y + 42.0)
	if _camera != null:
		var half_w: float = vp_size.x * 0.5
		var half_h: float = vp_size.y * 0.5
		cam_target.x = clampf(cam_target.x, float(_camera.limit_left) + half_w, float(_camera.limit_right) - half_w)
		cam_target.y = clampf(cam_target.y, float(_camera.limit_top) + half_h, float(_camera.limit_bottom) - half_h)

	var steps: Array[Dictionary] = [
		{"type": "pan", "target": cam_target, "duration": 0.70},
		{"type": "call", "callable": Callable(self, "_reveal_workshop_thaw").bind(true)},
		{"type": "wait", "duration": 0.65},
		{"type": "pan", "target": start_cam, "duration": 0.65}
	]
	CinematicManager.play_sequence("hamlet_workshop_unlock", start_cam, steps, "cinematic_hamlet_workshop_unlock_seen")


func _reveal_workshop_thaw(with_particles: bool) -> void:
	_workshop_visual_unlocked = true
	if _workshop_passage != null:
		_workshop_passage.set_prompt_text("[E] Entrer")
	if not with_particles:
		return
	AudioManager.play_sfx("sfx_passage_unlock", 0.02, -1.5)
	InputHelper.rumble_unlock()

	var ws_pos: Vector2 = CHALET_DEFS[2]["pos"] as Vector2
	var frost_codes: PackedInt32Array = PackedInt32Array([42, 126, 46, 39])
	for i: int in range(24):
		_brazier_sparks.append({
			"x": ws_pos.x + randf_range(-28.0, 28.0),
			"y": ws_pos.y - randf_range(4.0, 44.0),
			"vx": randf_range(-24.0, 24.0),
			"vy": randf_range(-28.0, 14.0),
			"age": 0.0,
			"life": randf_range(0.65, 1.35),
			"code": frost_codes[randi_range(0, frost_codes.size() - 1)],
			"is_thaw": true
		})


func _on_brazier_melted(_flag_id: String) -> void:
	_sync_workshop_unlock_state(true)


func _update_braziers(dt: float) -> void:
	var wind: float = _current_wind()
	var heat_pos: Vector2 = _player.global_position + Vector2(36.0 if _player.facing_right else -36.0, -16.0)
	var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	var thaw_codes: PackedInt32Array = PackedInt32Array([46, 126, 39])

	for b: ThermalTarget in _braziers:
		b.update_thermal(dt, heat_pos)
		if b.is_melted:
			if randf() < dt * 4.2:
				_brazier_sparks.append({
					"x": b.global_position.x + randf_range(-10.0, 10.0),
					"y": b.global_position.y - randf_range(20.0, 34.0),
					"vx": randf_range(-6.0, 6.0),
					"vy": -randf_range(16.0, 32.0),
					"age": 0.0,
					"life": randf_range(0.65, 1.35),
					"code": spark_codes[randi_range(0, spark_codes.size() - 1)],
					"is_thaw": false
				})
		elif b.is_heating:
			if randf() < dt * 7.5:
				_brazier_sparks.append({
					"x": b.global_position.x + randf_range(-12.0, 12.0),
					"y": b.global_position.y - randf_range(14.0, 28.0),
					"vx": randf_range(-8.0, 8.0),
					"vy": -randf_range(12.0, 24.0),
					"age": 0.0,
					"life": randf_range(0.55, 1.15),
					"code": thaw_codes[randi_range(0, thaw_codes.size() - 1)],
					"is_thaw": true
				})

	for i: int in range(_brazier_sparks.size() - 1, -1, -1):
		var bs: Dictionary = _brazier_sparks[i]
		bs["age"] = (bs["age"] as float) + dt
		if (bs["age"] as float) >= (bs["life"] as float):
			_brazier_sparks.remove_at(i)
		else:
			bs["x"] = (bs["x"] as float) + ((bs["vx"] as float) + wind * 3.0) * dt
			bs["y"] = (bs["y"] as float) + (bs["vy"] as float) * dt


func _create_perimeter_walls() -> void:
	# Murs nord, sud et est (l'Ouest reste ouvert pour revenir en fondu vers la Forêt de Givre)
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "HamletPerimeterWalls"
	border_body.collision_layer = 1
	border_body.collision_mask = 0
	_colliders_root.add_child(border_body)

	var thickness: float = 48.0
	var span_x: float = (PLAYABLE_MAX.x - PLAYABLE_MIN.x) + thickness * 2.0
	var span_y: float = (PLAYABLE_MAX.y - PLAYABLE_MIN.y) + thickness * 2.0
	var mid_x: float = (PLAYABLE_MIN.x + PLAYABLE_MAX.x) * 0.5
	var mid_y: float = (PLAYABLE_MIN.y + PLAYABLE_MAX.y) * 0.5

	var wall_defs: Array[Dictionary] = [
		{"pos": Vector2(mid_x, PLAYABLE_MIN.y - thickness * 0.5), "size": Vector2(span_x, thickness)},
		{"pos": Vector2(mid_x, PLAYABLE_MAX.y + thickness * 0.5), "size": Vector2(span_x, thickness)},
		{"pos": Vector2(PLAYABLE_MAX.x + thickness * 0.5, mid_y), "size": Vector2(thickness, span_y)}
	]
	for wd: Dictionary in wall_defs:
		var cs: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = wd["size"] as Vector2
		cs.shape = rect
		cs.position = wd["pos"] as Vector2
		border_body.add_child(cs)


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


func _current_wind() -> float:
	var t: float = _sim_time
	return 0.85 + sin(t * 0.22) * 0.45 + sin(t * 0.58 + 1.1) * 0.25


func _torch_flicker() -> float:
	var t: float = _sim_time
	return clampf(0.92 + 0.08 * sin(t * 7.2) + 0.05 * cos(t * 12.4 + 0.7), 0.74, 1.14)


func _warren_flicker() -> float:
	var t: float = _sim_time
	var base_f: float = 0.88 + 0.08 * sin(t * 2.9) + 0.04 * cos(t * 5.8)
	if _warren_flicker_timer > 0.0:
		return base_f * (0.52 + randf() * 0.20)
	return base_f


func _lantern_flicker_for(idx: int) -> float:
	var base_l: float = 0.88 + 0.12 * sin(_sim_time * 3.6 + float(idx) * 1.4)
	if _lantern_flicker_timers[idx] > 0.0:
		return base_l * (0.48 + randf() * 0.22)
	return base_l


func _get_player_torch_world() -> Vector2:
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _update_particles(dt: float) -> void:
	var wind: float = _current_wind()
	var p_pos: Vector2 = _player.global_position

	# Micro-anomalie lanternes & terrier : vacillement discret quand tu passes tout près
	if _warren_flicker_timer > 0.0:
		_warren_flicker_timer -= dt
	elif p_pos.distance_to(WARREN_WORLD_POS) < 150.0:
		_warren_flicker_cooldown -= dt
		if _warren_flicker_cooldown <= 0.0:
			_warren_flicker_timer = 0.15
			_warren_flicker_cooldown = randf_range(5.5, 9.5)

	for i: int in range(LANTERN_POSITIONS.size()):
		if _lantern_flicker_timers[i] > 0.0:
			_lantern_flicker_timers[i] -= dt
		elif p_pos.distance_to(LANTERN_POSITIONS[i]) < 125.0:
			_lantern_flicker_cooldowns[i] -= dt
			if _lantern_flicker_cooldowns[i] <= 0.0:
				_lantern_flicker_timers[i] = 0.16
				_lantern_flicker_cooldowns[i] = randf_range(4.5, 8.5)

	# Parallaxe caméra + ralentissement silencieux ~35% des flocons autour de la flamme du joueur
	var cam_delta_cells: Vector2 = Vector2.ZERO
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var cam_center: Vector2 = _player.visual_position
	if _camera != null:
		cam_center = CinematicManager.get_camera_position(_camera.get_screen_center_position())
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

		var local_s: float = 1.0
		var dx_p: float = (fx - flame_screen_cells.x) * 0.55
		var dy_p: float = fy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 132.25: # rayon ~11.5 cellules autour de la flamme
			var prox: float = 1.0 - sqrt(dp2) / 11.5
			local_s = lerpf(1.0, 0.65, prox * prox)

		var eff_dt: float = dt * local_s
		var swirl: float = sin(_sim_time * 0.85 + (fl["phase"] as float)) * (0.75 * depth_s)
		fx += (wind * depth_s + (fl["drift"] as float) + swirl) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	# Fumée des cheminées des 3 chalets
	for sp: Dictionary in _smoke_puffs:
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			var fresh_s: Dictionary = _make_smoke(sp["chalet"] as int, _rng, false)
			for key: Variant in fresh_s.keys():
				sp[key] = fresh_s[key]
		else:
			var sway_s: float = sin(_sim_time * 1.4 + (sp["phase"] as float)) * 8.0
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 6.0 + sway_s) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	# Lueurs douces du terrier des lapins
	for e: Dictionary in _warren_embers:
		e["age"] = (e["age"] as float) + dt
		if (e["age"] as float) >= (e["life"] as float):
			var fresh_e: Dictionary = _make_warren_ember(_rng, false)
			for key: Variant in fresh_e.keys():
				e[key] = fresh_e[key]
		else:
			e["x"] = (e["x"] as float) + ((e["vx"] as float) + sin(_sim_time * 3.0 + (e["phase"] as float)) * 10.0) * dt
			e["y"] = (e["y"] as float) + (e["vy"] as float) * dt

	# Étincelles de la torche
	if randf() < dt * 5.0:
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_w_p.x + randf_range(-4.0, 4.0),
			"y": torch_w_p.y - 6.0,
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

	# Buée froide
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

	# Empreintes de pas
	for i: int in range(_footprints.size() - 1, -1, -1):
		var fp: Dictionary = _footprints[i]
		fp["age"] = (fp["age"] as float) + dt
		if (fp["age"] as float) >= (fp["life"] as float):
			_footprints.remove_at(i)


func _update_contextual_thoughts(dt: float) -> void:
	if _thought_overlay == null or SceneManager.is_transitioning or GameState.is_dialogue_open:
		return
	if _edge_thought_cooldown > 0.0:
		_edge_thought_cooldown -= dt
	if _thought_overlay.is_showing():
		return

	var px: float = _player.global_position.x
	if px > -1550.0 and not GameState.has_seen_thought("hamlet_edge_arrive"):
		if GameState.mark_thought_seen("hamlet_edge_arrive"):
			_thought_overlay.show_thought(
				"« Le ciel s'ouvre enfin… Des lapins dans la neige, et plus loin, des toits éclairés. »",
				5.0
			)
		return

	if px > 40.0 and not GameState.has_seen_thought("hamlet_houses_near"):
		if GameState.mark_thought_seen("hamlet_houses_near"):
			_thought_overlay.show_thought(
				"« Les cheminées fument encore, les fenêtres brûlent… mais tout le hameau est immobile. »",
				5.0
			)
		return

	if px > 1100.0 and GameState.has_clue("workshop_plans") and not GameState.has_visited_zone("mirror_lake") and not GameState.has_seen_thought("hamlet_after_workshop_plans"):
		if GameState.mark_thought_seen("hamlet_after_workshop_plans"):
			_thought_overlay.show_thought(
				"« Les plans parlaient d'un passage sous le Lac Miroir, au sud de la forêt… Je devrais repasser par les pins à l'ouest. »",
				5.4
			)
		return

	if px > PLAYABLE_MAX.x - 140.0 and _edge_thought_cooldown <= 0.0:
		_thought_overlay.show_thought(
			"« La route est entièrement ensevelie sous les congères… Impossible de continuer vers l'est. »",
			4.6
		)
		_edge_thought_cooldown = 16.0


func _on_player_step_taken(world_pos: Vector2) -> void:
	_footprints.append({
		"pos": world_pos,
		"age": 0.0,
		"life": 6.8,
		"code": 44 if (_footprints.size() % 2 == 0) else 46
	})
	if _footprints.size() > 90:
		_footprints.pop_front()


func _on_closed_door_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("hamlet_boarded_house"), "")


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
	var w_flick: float = _warren_flicker()
	var wind: float = _current_wind()

	var p_gx: float = player_pos.x / cw
	var p_gy: float = player_pos.y / ch_h
	var torch_w: Vector2 = _get_player_torch_world()
	var t_gx: float = torch_w.x / cw
	var t_gy: float = torch_w.y / ch_h
	var w_gx: float = WARREN_WORLD_POS.x / cw
	var w_gy: float = WARREN_WORLD_POS.y / ch_h

	# 1. CIEL ÉTOILÉ, AURORE BORÉALE & CRÊTES ENNEIGÉES (exact winterfall.py)
	_draw_sky_and_aurora(origin_cx, origin_cy, world_tl)

	# 2. TAPIS DE NEIGE VELOUTÉ 2.5D + HALOS DES CHALETS, LANTERNES, TERRIER & TORCHE
	_draw_snow_ground(origin_cx, origin_cy, p_gx, p_gy, t_gx, t_flick, w_gx, w_gy, w_flick)

	# 3. EMPREINTES DANS LA NEIGE
	_draw_footprints(origin_cx, origin_cy)

	# 4. Y-SORT : sapins, rochers, terrier des lapins, 3 chalets, 4 lanternes, 4 lapins, joueur
	var draw_list: Array[Dictionary] = []
	var min_vis_x: float = world_tl.x - 240.0
	var max_vis_x: float = world_tl.x + vp_size.x + 240.0
	var min_vis_y: float = world_tl.y - 60.0
	var max_vis_y: float = world_tl.y + vp_size.y + 420.0

	for tree: Dictionary in _trees:
		var pos: Vector2 = tree["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 0, "data": tree})

	for rock: Dictionary in _rocks:
		var pos: Vector2 = rock["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 1, "data": rock})

	for i: int in range(LANTERN_POSITIONS.size()):
		var lp: Vector2 = LANTERN_POSITIONS[i]
		if lp.x >= min_vis_x and lp.x <= max_vis_x:
			draw_list.append({"y": lp.y, "x": lp.x, "type": 2, "data": i})

	if WARREN_WORLD_POS.x >= min_vis_x and WARREN_WORLD_POS.x <= max_vis_x:
		draw_list.append({"y": WARREN_WORLD_POS.y, "x": WARREN_WORLD_POS.x, "type": 3, "data": null})

	for i: int in range(CHALET_DEFS.size()):
		var c_pos: Vector2 = CHALET_DEFS[i]["pos"] as Vector2
		if c_pos.x >= min_vis_x - 120.0 and c_pos.x <= max_vis_x + 120.0:
			draw_list.append({"y": c_pos.y, "x": c_pos.x, "type": 4, "data": i})

	for rab: Dictionary in _rabbits:
		var r_pos: Vector2 = rab["pos"] as Vector2
		if r_pos.x >= min_vis_x and r_pos.x <= max_vis_x:
			draw_list.append({"y": r_pos.y, "x": r_pos.x, "type": 5, "data": rab})

	for b: ThermalTarget in _braziers:
		var b_pos: Vector2 = b.global_position
		if b_pos.x >= min_vis_x and b_pos.x <= max_vis_x:
			draw_list.append({"y": b_pos.y, "x": b_pos.x, "type": 7, "data": b})

	draw_list.append({"y": player_pos.y, "x": player_pos.x, "type": 6, "data": null})
	draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for item: Dictionary in draw_list:
		var item_type: int = item["type"] as int
		if item_type == 6:
			_canvas.mark_foreground = false
			_draw_player_walker(world_tl, player_pos, t_gx, t_gy, t_flick, w_gx, w_gy, w_flick)
			after_player = true
			continue
		if item_type == 5:
			_canvas.mark_foreground = false
			_draw_rabbit(item["data"] as Dictionary, world_tl, t_gx, t_gy, t_flick)
			continue

		_canvas.mark_foreground = after_player and absf((item["x"] as float) - player_pos.x) < 240.0
		match item_type:
			0:
				_draw_tree(item["data"] as Dictionary, origin_cx, origin_cy, wind, t_gx, t_gy, t_flick)
			1:
				_draw_rock(item["data"] as Dictionary, origin_cx, origin_cy, t_gx, p_gy, t_flick)
			2:
				var li: int = item["data"] as int
				_draw_lantern_post(LANTERN_POSITIONS[li], origin_cx, origin_cy, wind, _lantern_flicker_for(li))
			3:
				_draw_rabbit_warren_mound(origin_cx, origin_cy, w_flick)
			4:
				_draw_chalet(item["data"] as int, origin_cx, origin_cy)
			7:
				(item["data"] as ThermalTarget).draw_on_canvas(_canvas, origin_cx, origin_cy, _sim_time)

	_canvas.mark_foreground = false

	# 5. PARTICULES FLOTTANTES SOUS-PIXEL (fumées cheminées, braises terrier, étincelles, buée)
	_draw_world_particles(world_tl, vp_size)

	# 6. NEIGE 3 COUCHES FLOTTANTE SOUS-PIXEL
	_draw_snowflakes(vp_size)


func _draw_sky_and_aurora(origin_cx: int, origin_cy: int, world_tl: Vector2) -> void:
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)


func _draw_snow_ground(
	origin_cx: int,
	origin_cy: int,
	p_gx: float,
	p_gy: float,
	t_gx: float,
	t_flick: float,
	w_gx: float,
	w_gy: float,
	w_flick: float
) -> void:
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows
	var g_w: int = _ground_cache_w
	var g_h: int = _ground_cache_h
	var g_min_x: int = _ground_cache_min_x
	var g_min_y: int = _ground_cache_min_y

	var x_start: int = maxi(0, g_min_x - origin_cx)
	var x_end: int = mini(c_count, g_min_x + g_w - origin_cx)
	var y_start: int = maxi(0, g_min_y - origin_cy)
	var y_end: int = mini(r_count, g_min_y + g_h - origin_cy)
	if x_start >= x_end or y_start >= y_end:
		return

	var base_src_x: int = origin_cx - g_min_x
	_canvas.blit_grid_region(_ground_chars, _ground_colors, g_w, x_start, x_end, y_start, y_end, base_src_x, origin_cy - g_min_y)

	var warm_fire_lo: Color = Color(0.910, 0.525, 0.227, 1.0)
	var warm_fire_hi: Color = Color(1.000, 0.878, 0.541, 1.0)
	var warm_torch_lo: Color = Color(0.949, 0.573, 0.188, 1.0)
	var warm_torch_hi: Color = Color(1.000, 0.886, 0.447, 1.0)

	# Lueur chaude du Terrier des lapins
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
		w_gx, w_gy, 22.0, 9.0, 2.5, 0.72 * w_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
	)

	# Halos ambre des 4 lanternes sur poteaux
	for i: int in range(LANTERN_POSITIONS.size()):
		var lp: Vector2 = LANTERN_POSITIONS[i]
		var l_flick: float = _lantern_flicker_for(i)
		_apply_ground_radial_light(
			origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
			(lp.x + 16.0) / _canvas.cell_w, lp.y / _canvas.cell_h,
			17.0, 6.2, 2.4, 0.76 * l_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
		)

	# Halos chauds projetés devant les fenêtres allumées des 3 chalets
	for i: int in range(CHALET_DEFS.size()):
		var c_def: Dictionary = CHALET_DEFS[i]
		var c_pos: Vector2 = c_def["pos"] as Vector2
		var c_kind: String = str(c_def["kind"])
		var win_pulse: float = 0.88 + 0.12 * sin(_sim_time * 2.1 + float(i) * 1.5)
		var boost: float = 0.74
		if c_kind == "house":
			boost = 0.95
		elif c_kind == "workshop":
			boost = 0.92 if _workshop_visual_unlocked else 0.36
		_apply_ground_radial_light(
			origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
			c_pos.x / _canvas.cell_w, (c_pos.y + 18.0) / _canvas.cell_h,
			28.0, 9.5, 2.6, boost * win_pulse, 0.82, 0.86, 0.15, warm_fire_lo, warm_fire_hi
		)

	# Halos des 2 braseros thermiques (dégel progressif puis flamme chaude)
	for i: int in range(_braziers.size()):
		var b: ThermalTarget = _braziers[i]
		if b.is_melted:
			var b_flick: float = 0.88 + 0.12 * sin(_sim_time * 5.2 + float(i) * 1.9)
			_apply_ground_radial_light(
				origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
				b.global_position.x / _canvas.cell_w, b.global_position.y / _canvas.cell_h,
				17.0, 6.2, 2.5, 0.80 * b_flick, 0.84, 0.88, 0.16, warm_fire_lo, warm_fire_hi
			)
		elif b.melt_progress > 0.05:
			_apply_ground_radial_light(
				origin_cx, origin_cy, x_start, x_end, y_start, y_end, base_src_x,
				b.global_position.x / _canvas.cell_w, b.global_position.y / _canvas.cell_h,
				12.0, 4.6, 2.2, 0.50 * b.melt_progress, 0.76, 0.80, 0.16, warm_fire_lo, warm_fire_hi
			)

	# Halo + cône directionnel de la torche du joueur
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
	t_gx: float,
	t_gy: float,
	t_flick: float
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

	var dx_t: float = (w_gx - t_gx) / 28.0
	var dy_t: float = (w_gy - t_gy) / 16.0
	var dt2: float = dx_t * dx_t + dy_t * dy_t
	var torch_glow: float = exp(-dt2 * 1.4) * t_flick * 0.95 if dt2 < 2.6 else 0.0

	var rows_dy: PackedInt32Array = tree["rows_dy"] as PackedInt32Array
	var rows_sway: PackedFloat32Array = tree["rows_sway"] as PackedFloat32Array
	var rows_start: PackedInt32Array = tree["rows_start"] as PackedInt32Array
	var rows_len: PackedInt32Array = tree["rows_len"] as PackedInt32Array
	var cell_codes: PackedInt32Array = tree["cell_codes"] as PackedInt32Array
	var cell_colors: PackedColorArray = tree["cell_colors"] as PackedColorArray
	var row_count: int = rows_dy.size()
	var mark_fg: bool = _canvas.mark_foreground

	if torch_glow <= 0.03:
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
					var di: int = dst_base + k
					_canvas.chars[di] = cell_codes[src_base + k]
					_canvas.fg[di] = cell_colors[src_base + k]
					_canvas.fg_mask[di] = 1
			else:
				for k: int in range(k_min, k_max):
					var di: int = dst_base + k
					_canvas.chars[di] = cell_codes[src_base + k]
					_canvas.fg[di] = cell_colors[src_base + k]
		return

	var rows_half_w: PackedInt32Array = tree["rows_half_w"] as PackedInt32Array
	var rows_frac: PackedFloat32Array = tree["rows_frac"] as PackedFloat32Array
	var torch_dir: int = -1 if w_gx > t_gx else 1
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
		var inv_hw: float = 1.0 / float(maxi(1, half_w))
		var vert_t: float = torch_glow if frac < 0.0 else torch_glow * (0.25 + 0.90 * frac)
		for k: int in range(k_min, k_max):
			var src_i: int = src_base + k
			var col: Color = cell_colors[src_i]
			var dx: int = k - half_w
			var edge_r: float = float(absi(dx)) * inv_hw
			var facing_t: float = 0.60 if dx == 0 else ((0.82 + 0.25 * edge_r) if (dx * torch_dir > 0) else 0.12)
			var lit_t: float = clampf(vert_t * facing_t, 0.0, 1.0)
			if lit_t > 0.04:
				col = col.lerp(torch_warm_col, lit_t * 0.76)
			var di: int = dst_base + k
			_canvas.chars[di] = cell_codes[src_i]
			_canvas.fg[di] = col
			if mark_fg:
				_canvas.fg_mask[di] = 1


func _draw_rock(rock: Dictionary, origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var pos: Vector2 = rock["pos"] as Vector2
	var cx: int = int(round(pos.x / cw)) - origin_cx
	var base_y: int = int(round(pos.y / ch_h)) - origin_cy
	var dt_g: float = exp(-(((pos.x / cw - t_gx) / 22.0) ** 2 + ((pos.y / ch_h - p_gy) / 11.0) ** 2) * 1.4) * t_flick
	var warm: float = clampf(dt_g, 0.0, 0.85)

	var lines: PackedStringArray = PackedStringArray(["  _.-~-._  ", " /##:::##\\ ", "`---------'"]) if (rock["kind"] as int) == 0 else PackedStringArray(["  \\*/  ", " ~/*\\~ "])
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
	var lx: int = int(round(lantern_pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(lantern_pos.y / _canvas.cell_h)) - origin_cy
	var sway: int = int(round(sin(_sim_time * 1.15 + lantern_pos.x * 0.01) * 0.55 + clampf(wind * 0.08, -0.45, 0.45)))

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


func _draw_rabbit_warren_mound(origin_cx: int, origin_cy: int, w_flick: float) -> void:
	# Talus discret de racines enneigées abritant le Terrier des lapins (lueur ambre/ocre douce)
	var cx: int = int(round(WARREN_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WARREN_WORLD_POS.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = PackedStringArray([
		"       _.-~*~*~-._       ",
		"    .-'~*:*~-~*:*~'-.    ",
		"   /###/  .-----.  \\###\\ ",
		"  /###/  /  ~*~  \\  \\###\\",
		"  |##|  |  *::: * |  |##|",
		" /###/ /   ~***~   \\ \\###\\",
		" \\__/ /__  .~~~.  __\\ \\__/"
	])
	var mask: PackedStringArray = PackedStringArray([
		"       SSSSSSSSSSS       ",
		"    SSSSSSSSSSSSSSSSS    ",
		"   DRRR  RRRRRRRRR  RRRD ",
		"  DRRR  R  FFGFF  R  RRRD",
		"  DRR  R  FGGGGGGF R  RRD",
		" DRRR R   FFFFFFF   R RRRD",
		" RRRR RRR  FFFFF  RRR RRRR"
	])

	var snow_col: Color = Color(0.86, 0.93, 1.0, 1.0).lerp(Color(1.0, 0.80, 0.50, 1.0), 0.22 * w_flick)
	var root_col: Color = Color(0.42, 0.28, 0.18, 1.0).lerp(Color(0.82, 0.46, 0.20, 1.0), 0.30 * w_flick)
	var earth_col: Color = Color(0.28, 0.24, 0.26, 1.0).lerp(Color(0.62, 0.36, 0.18, 1.0), 0.25 * w_flick)
	var glow_outer: Color = Color(1.05, 0.56, 0.20, 1.0) * w_flick
	var glow_core: Color = Color(1.36, 0.96, 0.44, 1.0) * w_flick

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
			if mk == "G":
				_canvas.put_str_char(px, py, ch, glow_core)
			elif mk == "F":
				_canvas.put_str_char(px, py, ch, glow_outer)
			elif mk == "S":
				_canvas.put_str_char(px, py, ch, snow_col)
			elif mk == "R":
				_canvas.put_str_char(px, py, ch, root_col)
			else:
				_canvas.put_str_char(px, py, ch, earth_col)


func _draw_chalet(chalet_idx: int, origin_cx: int, origin_cy: int) -> void:
	# Chalet enneigé inspiré de _draw_cabin (winterfall.py) aux fenêtres givrées jaune-ambre chaud
	var c_def: Dictionary = CHALET_DEFS[chalet_idx]
	var c_pos: Vector2 = c_def["pos"] as Vector2
	var c_kind: String = str(c_def["kind"])
	var is_open: bool = (c_kind == "house") or (c_kind == "workshop" and _workshop_visual_unlocked)
	var is_frozen_workshop: bool = (c_kind == "workshop" and not is_open)
	var cx: int = int(round(c_pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(c_pos.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = WinterfallSprites.CHALET_OPEN_ART if is_open else WinterfallSprites.CHALET_CLOSED_ART
	var mask: PackedStringArray = WinterfallSprites.CHALET_OPEN_MASK if is_open else WinterfallSprites.CHALET_CLOSED_MASK

	var win_pulse: float = 0.86 + 0.14 * sin(_sim_time * 2.1 + float(chalet_idx) * 1.4) * cos(_sim_time * 3.4)
	var win_core: Color = Color(0.56, 0.74, 0.92, 1.0).lerp(Color(0.92, 0.78, 0.56, 1.0), 0.35 * win_pulse) if is_frozen_workshop else Color(0.95, 0.62, 0.22, 1.0).lerp(Color(1.32, 1.08, 0.56, 1.0), win_pulse)
	var open_door_glow: Color = Color(1.18, 0.72, 0.26, 1.0).lerp(Color(1.42, 1.08, 0.52, 1.0), win_pulse)
	var win_frame: Color = Color(0.541, 0.337, 0.173, 1.0).lerp(Color(1.0, 0.86, 0.48, 1.0), 0.52 * win_pulse)
	var roof_snow: Color = Color(0.933, 0.965, 1.000, 1.0)
	var roof_shade: Color = Color(0.714, 0.808, 0.933, 1.0)
	var eave_col: Color = Color(0.557, 0.439, 0.361, 1.0)
	var wall_col: Color = Color(0.416, 0.298, 0.220, 1.0)
	var wall_lit: Color = wall_col.lerp(Color(0.58, 0.72, 0.88, 1.0) if is_frozen_workshop else Color(0.839, 0.541, 0.259, 1.0), 0.42 * win_pulse)
	var door_col: Color = Color(0.58, 0.80, 0.98, 1.0) if is_frozen_workshop else Color(0.502, 0.345, 0.235, 1.0)
	var chimney_col: Color = Color(0.494, 0.533, 0.635, 1.0)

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
		if ry >= 3:
			for idx_c: int in range(line.length()):
				if line.substr(idx_c, 1) != " ":
					if first_ns < 0:
						first_ns = idx_c
					last_ns = idx_c
		for rx: int in range(mini(line.length(), mline.length())):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			if ch == " ":
				if ry >= 4 and first_ns < rx and rx < last_ns:
					_canvas.clear_cell(px, py)
				continue
			var mk: String = mline.substr(rx, 1)
			var col: Color
			match mk:
				"G":
					col = win_core
				"O":
					col = open_door_glow
				"F":
					col = win_frame
				"S":
					col = roof_snow if (ch == "*" or ch == "/" or ch == "\\") else roof_shade
				"R":
					col = roof_shade
				"E":
					col = eave_col
				"C":
					col = chimney_col
				"L":
					col = wall_lit
				"D":
					if is_frozen_workshop and ch == "." and ry == 10:
						ch = "*"
						col = Color(0.84, 0.94, 1.0, 1.0)
					else:
						col = Color(0.910, 0.729, 0.384, 1.0) if (ch == "." and ry == 10) else door_col
				_:
					col = wall_col
			_canvas.put_str_char(px, py, ch, col)


func _draw_rabbit(rab: Dictionary, world_tl: Vector2, t_gx: float, t_gy: float, t_flick: float) -> void:
	var hopping: bool = rab["hopping"] as bool
	var anim_t: float = rab["anim_t"] as float
	var f_idx: int = int(anim_t * 4.4) % 4 if hopping else (0 if (rab["freeze_timer"] as float) > 0.0 else int(anim_t * 1.4) % 2)
	var pair: Array = WinterfallSprites.get_rabbit_frame(rab["facing_right"] as bool, hopping, f_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var palette: Dictionary = WinterfallSprites.get_rabbit_palette(rab["variant"] as String)

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var r_pos: Vector2 = rab["pos"] as Vector2
	var screen_x0: float = (r_pos.x - world_tl.x) - float(sw) * cw * 0.5
	var screen_y0: float = (r_pos.y - world_tl.y) - float(sh - 1) * ch_h

	var r_gx: float = r_pos.x / cw
	var r_gy: float = r_pos.y / ch_h
	var dt2: float = ((r_gx - t_gx) / 24.0) ** 2 + ((r_gy - t_gy) / 14.0) ** 2
	var torch_lit: float = exp(-dt2 * 1.3) * t_flick if dt2 < 2.6 else 0.0

	for ry: int in range(sh):
		var py: float = screen_y0 + float(ry) * ch_h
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
			var px: float = screen_x0 + float(rx) * cw
			if ch == " ":
				if first_ns >= 0 and rx > first_ns and rx < last_ns:
					_canvas.put_floating_char(px, py, 32, _canvas.get_effective_bg_color(), true, true)
				continue
			var zone: String = mline.substr(rx, 1)
			var col: Color = palette.get(zone, palette["W"]) as Color
			if torch_lit > 0.04:
				col = col.lerp(Color(1.0, 0.78, 0.42, 1.0), torch_lit * 0.42)
			_canvas.put_floating_str_char(px, py, ch, col, true, true)


func _draw_player_walker(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float,
	w_gx: float,
	w_gy: float,
	w_flick: float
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

	var flame_pair: Array = WinterfallSprites.TORCH_FLAME_GLYPHS[int(_sim_time * 11.0) % WinterfallSprites.TORCH_FLAME_GLYPHS.size()] as Array
	var tdir: float = 1.0 if _player.facing_right else -1.0

	var p_gx: float = p_pos.x / cw
	var p_gy: float = p_pos.y / ch_h
	var dw2: float = ((p_gx - w_gx) / 28.0) ** 2 + ((p_gy - w_gy) / 14.0) ** 2
	var warm_env: float = exp(-dw2 * 1.25) * w_flick if dw2 < 2.6 else 0.0

	var night_back_shadow: Color = Color(0.110, 0.155, 0.255, 1.0)
	var torch_amber: Color = Color(1.0, 0.718, 0.012, 1.0)
	var torch_orange: Color = Color(0.984, 0.522, 0.0, 1.0)

	# Marge de propreté de 1 cellule vide autour de la silhouette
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
				col = torch_orange.lerp(torch_amber, ft) * 1.38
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
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick

				if facing_torch > 0.38:
					var lit_amt: float = clampf(falloff * (0.24 + 0.66 * facing_torch), 0.0, 0.68)
					col = base_col.lerp(torch_orange.lerp(torch_amber, facing_torch * 0.65), lit_amt)
				else:
					var cool_amt: float = clampf((0.42 - facing_torch) * 0.55, 0.0, 0.22)
					col = base_col.lerp(night_back_shadow, cool_amt)

				if warm_env > 0.05:
					col = col.lerp(Color(0.961, 0.541, 0.188, 1.0), warm_env * 0.28)

			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_world_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw
	var max_y: float = vp_size.y + ch_h

	# Fumées calmes des cheminées des chalets
	for sm: Dictionary in _smoke_puffs:
		var sx: float = (sm["x"] as float) - world_tl.x
		var sy: float = (sm["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sm["age"] as float) / (sm["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.28 else (126 if frac < 0.62 else (46 if frac < 0.85 else 39)) # o ~ . '
		var col: Color = Color(0.76, 0.82, 0.92, 0.78).lerp(Color(0.24, 0.32, 0.48, 0.22), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)

	# Lueurs douces du terrier des lapins
	for e: Dictionary in _warren_embers:
		var sx: float = (e["x"] as float) - world_tl.x
		var sy: float = (e["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((e["age"] as float) / (e["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.28, 0.88, 0.38, 1.0).lerp(Color(0.55, 0.28, 0.10, 0.35), frac)
		_canvas.put_floating_char(sx, sy, e["code"] as int, col, false, false)

	# Étincelles & vapeur de dégel des braseros
	for bs: Dictionary in _brazier_sparks:
		var sx: float = (bs["x"] as float) - world_tl.x
		var sy: float = (bs["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bs["age"] as float) / (bs["life"] as float), 0.0, 1.0)
		var col: Color
		if bs["is_thaw"] as bool:
			col = Color(0.76, 0.90, 1.0, 0.88).lerp(Color(0.32, 0.44, 0.62, 0.18), frac)
		else:
			col = Color(1.42, 0.98, 0.36, 1.0).lerp(Color(0.68, 0.24, 0.08, 0.30), frac)
		_canvas.put_floating_char(sx, sy, bs["code"] as int, col, false, false)

	# Étincelles torche
	for sp: Dictionary in _torch_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.45, 1.08, 0.38, 1.0).lerp(Color(0.70, 0.28, 0.08, 1.0), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	# Buée froide
	for bp: Dictionary in _breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.35 else (126 if frac < 0.72 else 46)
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


func _is_on_road(world_pos: Vector2) -> bool:
	for i: int in range(_main_road.size() - 1):
		if _distance_to_segment(world_pos, _main_road[i], _main_road[i + 1]) < 34.0:
			return true
	for i: int in range(_warren_branch.size() - 1):
		if _distance_to_segment(world_pos, _warren_branch[i], _warren_branch[i + 1]) < 22.0:
			return true
	return false


func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 0.001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)
