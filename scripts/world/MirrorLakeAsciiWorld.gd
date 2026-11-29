extends Node2D

## Biome 3 : Le Lac Miroir & Marais Gelés en Pure-ASCII TrueColor (moteur AsciiGridCanvas natif, zéro HUD).
## Rupture visuelle complète avec la forêt : glace sombre et lisse (densité 15-20%), reflets lune/étoiles/braseros,
## reflet joueur strictement brouillé/givré (anti-spoil), roseaux givrés, saules nus, ponton brisé & barque,
## Hutte des castors, énigme silencieuse des 3 braseros (~ -> ^ -> o) et îlot rocheux vers les Grottes de Cristal.

const DEFAULT_SPAWN: Vector2 = Vector2(-1835.0, 148.0)
const HORIZON_WORLD_Y: float = 54.0

const PLAYABLE_MIN: Vector2 = Vector2(-2100.0, 92.0)
const PLAYABLE_MAX: Vector2 = Vector2(2100.0, 440.0)
const WORLD_MIN: Vector2 = Vector2(-2320.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2320.0, 620.0)

const NORTH_EXIT_X_MIN: float = -1940.0
const NORTH_EXIT_X_MAX: float = -1730.0
const NORTH_LANTERN_POS: Vector2 = Vector2(-1722.0, 118.0)
const ARRIVAL_SIGN_POS: Vector2 = Vector2(-1686.0, 152.0)

const SIGNPOST_POS: Vector2 = Vector2(-1755.0, 214.0)
const PIER_X_MIN: float = -1920.0
const PIER_X_MAX: float = -1345.0
const PIER_Y_CENTER: float = 262.0
const PIER_NOTE_POS: Vector2 = Vector2(-1535.0, 260.0)
const PIER_ECHO_POS: Vector2 = Vector2(-1395.0, 258.0)
const BOAT_POS: Vector2 = Vector2(-1285.0, 330.0)

const LODGE_WORLD_POS: Vector2 = Vector2(-40.0, 122.0)

const BARRIER_X: float = 1040.0
const BARRIER_CENTER: Vector2 = Vector2(1040.0, 270.0)
const BARRIER_SIGN_POS: Vector2 = Vector2(972.0, 204.0)
const ISLET_CENTER: Vector2 = Vector2(1590.0, 268.0)
const ISLET_RX: float = 410.0
const ISLET_RY: float = 148.0
const STELE_POS: Vector2 = Vector2(1425.0, 250.0)
const CAVES_ARCH_POS: Vector2 = Vector2(1795.0, 234.0)

const BRAZIERS_SOLVED_FLAG: String = "lake_braziers_solved"
const ISLET_SPOTTED_FLAG: String = "lake_islet_spotted"
const INTRO_CINEMATIC_FLAG: String = "seen_lake_intro"
const PIER_ECHO_FLAG: String = "seen_lake_pier_echo"

const PIER_NOTE_CLUE_ID: String = "lake_pier_note"
const ISLET_STELE_CLUE_ID: String = "islet_stele"

const BRAZIER_DEFS: Array[Dictionary] = [
	{"name": "BrazierWave", "pos": Vector2(-1210.0, 206.0), "symbol": "~", "order": 0},
	{"name": "BrazierPeak", "pos": Vector2(290.0, 214.0), "symbol": "^", "order": 1},
	{"name": "BrazierMoon", "pos": Vector2(860.0, 252.0), "symbol": "o", "order": 2}
]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _biome: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0

var _willows: Array[Dictionary] = []
var _reeds: Array[Dictionary] = []
var _rocks: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _mist_wisps: Array[Dictionary] = []
var _lodge_embers: Array[Dictionary] = []
var _fx_particles: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _breath_puffs: Array[Dictionary] = []
var _cave_motes: Array[Dictionary] = []

var _braziers: Array[ThermalTarget] = []
var _lit_sequence: Array[int] = []
var _brazier_fail_timer: float = 0.0
var _brazier_fail_extinguished: bool = false
var _brazier_reheat_cooldown: float = 0.0

var _barrier_open: bool = false
var _barrier_shattering: bool = false
var _barrier_crack_t: float = 0.0
var _barrier_collider: StaticBody2D = null
var _barrier_passage: LockablePassage = null
var _pier_echo: EchoSilhouette = null

# Hibou lointain durant la cinématique d'arrivée
var _owl_active: bool = false
var _owl_pos: Vector2 = Vector2.ZERO
var _owl_vel: Vector2 = Vector2.ZERO
var _owl_age: float = 0.0
var _owl_life: float = 5.4

var _last_breath_t: float = -10.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _thought_overlay: ThoughtOverlay = null
var _edge_thought_cooldown: float = 0.0
var _sfx_player: AudioStreamPlayer = null

# Cache statique précalculé de la glace, des berges et de l'îlot (100% déterministe par (int(wx), int(wy)))
var _ground_cache_min_x: int = 0
var _ground_cache_min_y: int = 0
var _ground_cache_w: int = 0
var _ground_cache_h: int = 0
var _ground_cache_cell_w: float = 0.0
var _ground_cache_cell_h: float = 0.0
var _ground_chars: PackedInt32Array = PackedInt32Array()
var _ground_colors: PackedColorArray = PackedColorArray()
var _ground_surface: PackedByteArray = PackedByteArray() # 0 = glace libre, 1 = berge/marais, 2 = îlot rocheux


func _ready() -> void:
	_rng.randomize()

	var spawn_pos: Vector2 = GameState.consume_pending_spawn(DEFAULT_SPAWN)
	_player.teleport_to(spawn_pos)
	_player.footprints_enabled = false
	GameState.set_current_zone("mirror_lake")
	GameState.set_flag("south_trail_open", true)

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -240
		_camera.limit_bottom = 520
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("mirror_lake")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "LakeSfxPlayer"
	add_child(_sfx_player)

	_barrier_open = GameState.has_flag(BRAZIERS_SOLVED_FLAG)

	_rebuild_ground_cache()
	_populate_world()
	_init_stars_and_particles()
	_create_portals_puzzles_and_colliders()
	_create_perimeter_walls()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")

	if not GameState.has_flag(INTRO_CINEMATIC_FLAG):
		call_deferred("_play_lake_intro_cinematic")


func _exit_tree() -> void:
	if _sfx_player != null:
		_sfx_player.stop()
		_sfx_player.stream = null


func _play_lake_intro_cinematic() -> void:
	await get_tree().create_timer(0.32).timeout
	if not is_inside_tree() or SceneManager.is_transitioning:
		return

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var pan_target: Vector2 = _clamp_camera_target(Vector2(-1180.0, 165.0))
	var steps: Array[Dictionary] = [
		{"type": "call", "callable": Callable(self, "_trigger_intro_owl")},
		{"type": "pan", "target": pan_target, "duration": 2.2},
		{"type": "caption", "text": "« La glace retient encore la lueur des étoiles... comme si la nuit refusait de tourner. »", "duration": 2.1},
		{"type": "pan", "target": start_cam, "duration": 1.35}
	]
	CinematicManager.play_sequence("mirror_lake_intro", start_cam, steps, INTRO_CINEMATIC_FLAG)


func _trigger_intro_owl() -> void:
	_owl_active = true
	_owl_age = 0.0
	_owl_life = 5.4
	_owl_pos = Vector2(-2020.0, -98.0)
	_owl_vel = Vector2(185.0, -7.5)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_update_braziers(dt)
	_update_barrier_shatter(dt)
	_update_echo_and_owl(dt)
	_update_particles(dt)
	_update_contextual_thoughts(dt)
	_check_north_zone_transition()
	_render_frame()
	_canvas.present()


func _check_north_zone_transition() -> void:
	if SceneManager.is_transitioning or GameState.is_dialogue_open or GameState.is_cinematic_active:
		return
	var p: Vector2 = _player.global_position
	if p.y < PLAYABLE_MIN.y + 12.0 and p.x >= NORTH_EXIT_X_MIN and p.x <= NORTH_EXIT_X_MAX:
		var ret_pos: Vector2 = Vector2(clampf((p.x + 1835.0) * 0.6, -72.0, 72.0), 326.0)
		SceneManager.transition_to("res://scenes/Forest.tscn", "forest", ret_pos, 0.55)


func _shoreline_y_at(world_x: float) -> float:
	# Berge nord ondulante laissant place à la vaste étendue de glace au sud
	var base_y: float = 154.0 + sin(world_x * 0.0024) * 16.0 + cos(world_x * 0.0061 + 0.8) * 9.0
	# Avancée de la berge autour de l'entrée du ponton ouest
	if world_x < -1780.0:
		base_y += clampf((-1780.0 - world_x) * 0.38, 0.0, 128.0)
	# Avancée douce autour de la hutte des castors
	var d_lodge: float = absf(world_x - LODGE_WORLD_POS.x)
	if d_lodge < 220.0:
		base_y += (1.0 - d_lodge / 220.0) * 18.0
	return base_y


func _is_on_islet(world_pos: Vector2) -> bool:
	var dx: float = (world_pos.x - ISLET_CENTER.x) / ISLET_RX
	var dy: float = (world_pos.y - ISLET_CENTER.y) / ISLET_RY
	var wobble: float = sin(world_pos.x * 0.017) * 0.06 + cos(world_pos.y * 0.023) * 0.05
	return (dx * dx + dy * dy + wobble) < 1.0


func _is_on_pier(world_pos: Vector2) -> bool:
	return (
		world_pos.x >= PIER_X_MIN
		and world_pos.x <= PIER_X_MAX
		and absf(world_pos.y - PIER_Y_CENTER) <= 26.0
	)


func _is_on_open_ice(world_pos: Vector2) -> bool:
	if world_pos.y < _shoreline_y_at(world_pos.x) + 6.0:
		return false
	if _is_on_islet(world_pos):
		return false
	if _is_on_pier(world_pos):
		return false
	return true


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
	_ground_surface.resize(total)

	# Glace sombre et calme (#071324 -> #122842), densité max 15-20%, 100% déterministe par (wx, wy)
	var ice_deep: Color = Color(0.045, 0.105, 0.195, 1.0)     # proche #0b1b32
	var ice_smooth: Color = Color(0.071, 0.157, 0.259, 1.0)   # #122842
	var ice_crack: Color = Color(0.145, 0.278, 0.425, 1.0)    # fine fissure lisible mais douce
	var ice_glint: Color = Color(0.115, 0.235, 0.375, 1.0)    # discret reflet vertical
	var shore_lo: Color = Color(0.095, 0.165, 0.265, 1.0)
	var shore_hi: Color = Color(0.175, 0.275, 0.405, 1.0)
	var islet_stone: Color = Color(0.145, 0.200, 0.285, 1.0)
	var islet_frost: Color = Color(0.245, 0.345, 0.475, 1.0)

	var idx: int = 0
	for gy: int in range(_ground_cache_h):
		var wy: int = _ground_cache_min_y + gy
		var wy_f: float = float(wy)
		var world_y: float = wy_f * ch_h
		var depth_t: float = clampf((world_y - HORIZON_WORLD_Y) / 480.0, 0.0, 1.0)
		for gx: int in range(_ground_cache_w):
			var wx: int = _ground_cache_min_x + gx
			var wx_f: float = float(wx)
			var world_x: float = wx_f * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var shore_y: float = _shoreline_y_at(world_x)
			var on_shore: bool = world_y <= shore_y
			var on_islet: bool = (not on_shore) and _is_on_islet(Vector2(world_x, world_y))

			var code: int = 32
			var col: Color = ice_deep
			var surf_type: int = 0

			if on_shore:
				surf_type = 1
				var near_water_edge: bool = absf(world_y - shore_y) < ch_h * 1.15
				if near_water_edge:
					code = 95 if ((wx + wy) & 1) == 0 else 126 # _ ou ~ bord de glace
					col = shore_hi
				else:
					# Berge marécageuse enneigée sobre (~18% densité)
					if hval < 30:
						code = 46 # .
					elif hval < 44:
						code = 44 # ,
					elif hval < 50:
						code = 45 # -
					col = shore_lo.lerp(shore_hi, depth_t * 0.65)
			elif on_islet:
				surf_type = 2
				var dx_i: float = (world_x - ISLET_CENTER.x) / ISLET_RX
				var dy_i: float = (world_y - ISLET_CENTER.y) / ISLET_RY
				var rim: float = dx_i * dx_i + dy_i * dy_i
				if rim > 0.84:
					code = 95 if (hval & 1) == 0 else 45 # bord rocheux de l'îlot
					col = islet_frost
				elif hval < 38:
					code = 46 if hval < 24 else 58 # . ou :
					col = islet_stone
				elif hval < 52:
					code = 45 if hval < 46 else 44 # - ou ,
					col = islet_frost
			else:
				surf_type = 0
				# Surface glacée calme et lisse : densité cible 15-20% max
				# 1. Longues stries horizontales calmes '-' et '_'
				var streak_band: float = sin(wy_f * 0.42 + sin(wx_f * 0.015) * 1.8)
				var on_streak: bool = absf(streak_band) > 0.88 and ((wx + wy * 5) % 3) != 0
				# 2. Rares fines fissures diagonales '/' et '\'
				var crack_a: float = sin(wx_f * 0.022 + wy_f * 0.085) + cos(wx_f * 0.011 - wy_f * 0.06) * 0.5
				var crack_b: float = sin(wx_f * 0.019 - wy_f * 0.092 + 1.7)
				var on_crack_a: bool = absf(crack_a - 1.18) < 0.026 and hval < 155
				var on_crack_b: bool = absf(crack_b - 0.96) < 0.016 and hval < 145

				if on_crack_a:
					code = 47 # /
					col = ice_crack
				elif on_crack_b:
					code = 92 # \
					col = ice_crack
				elif on_streak and hval < 96:
					code = 45 if hval < 56 else 95 # - ou _
					col = ice_deep.lerp(ice_smooth, 0.45 + 0.55 * depth_t)
				elif hval < 20:
					code = 46 # . reflet vertical discret
					col = ice_glint
				elif hval < 25 and ((wx * 3 + wy) % 7) == 0:
					code = 124 # | fin reflet vertical espacé
					col = ice_glint
				elif hval < 36:
					code = 45 # - micro-strie lisse
					col = ice_deep.lerp(ice_smooth, depth_t * 0.8)

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			_ground_surface[idx] = surf_type
			idx += 1


func _populate_world() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3092342

	# 1. Saules nus givrés le long des berges nord et ouest (jamais sur le passage nord-ouest ni devant la hutte)
	var willow_spots: Array[Vector2] = [
		Vector2(-2040.0, 126.0), Vector2(-1560.0, 104.0),
		Vector2(-1240.0, 106.0), Vector2(-920.0, 102.0), Vector2(-620.0, 104.0), Vector2(-340.0, 106.0),
		Vector2(210.0, 106.0), Vector2(560.0, 104.0), Vector2(880.0, 108.0),
		Vector2(1380.0, 102.0), Vector2(1820.0, 106.0), Vector2(2040.0, 134.0),
		Vector2(-1980.0, 368.0)
	]
	for wp: Vector2 in willow_spots:
		_willows.append({
			"pos": wp,
			"h": rng.randi_range(11, 15),
			"w": rng.randi_range(6, 9),
			"phase": rng.randf_range(0.0, TAU),
			"seed": rng.randi_range(0, 999)
		})
		_add_circle_collider(wp, 12.0)

	# 2. Massifs de roseaux givrés (|, /, i, ') oscillant lentement sur les berges et le pourtour de l'îlot
	var reed_clusters: Array[Vector2] = [
		Vector2(-1790.0, 162.0), Vector2(-1640.0, 156.0), Vector2(-1410.0, 154.0),
		Vector2(-1080.0, 158.0), Vector2(-810.0, 154.0), Vector2(-540.0, 158.0),
		Vector2(-180.0, 162.0), Vector2(115.0, 164.0), Vector2(360.0, 158.0),
		Vector2(480.0, 168.0), Vector2(690.0, 156.0), Vector2(930.0, 160.0),
		Vector2(1240.0, 210.0), Vector2(1280.0, 342.0), Vector2(1640.0, 392.0),
		Vector2(1910.0, 326.0), Vector2(-1860.0, 322.0), Vector2(-940.0, 412.0),
		Vector2(-240.0, 416.0), Vector2(460.0, 410.0)
	]
	for rc: Vector2 in reed_clusters:
		var count: int = rng.randi_range(5, 8)
		for k: int in range(count):
			var offset: Vector2 = Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-10.0, 12.0))
			_reeds.append({
				"pos": rc + offset,
				"h": rng.randi_range(3, 5),
				"phase": rng.randf_range(0.0, TAU),
				"tip_type": rng.randi_range(0, 2)
			})

	# 3. Rochers givrés sur les berges et autour de l'îlot central
	var rock_spots: Array[Vector2] = [
		Vector2(-1940.0, 186.0), Vector2(-1020.0, 134.0), Vector2(-690.0, 132.0),
		Vector2(420.0, 136.0), Vector2(760.0, 134.0),
		Vector2(1295.0, 184.0), Vector2(1540.0, 146.0), Vector2(1920.0, 210.0),
		Vector2(1345.0, 358.0), Vector2(1740.0, 368.0)
	]
	for i: int in range(rock_spots.size()):
		var kind: int = i % 2
		_rocks.append({"pos": rock_spots[i], "kind": kind})
		if kind == 0:
			_add_circle_collider(rock_spots[i], 16.0)


func _init_stars_and_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 332342

	# Étoiles fines dans la nuit pure
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 46, 39, 42])
	for i: int in range(74):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.04, 0.80),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.45, 1.2),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	# Neige/brume très légère et calme
	for i: int in range(135):
		var layer_idx: int = 0 if i < 65 else (1 if i < 110 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 96]) if layer_idx == 0 else PackedInt32Array([46, 42, 46])
		var vy: float = rng.randf_range(0.85, 1.45) if layer_idx == 0 else (rng.randf_range(1.6, 2.5) if layer_idx == 1 else rng.randf_range(2.6, 3.8))
		_flakes.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(0.0, 70.0),
			"layer": layer_idx,
			"vy": vy,
			"drift": rng.randf_range(-0.18, 0.18),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	# Nappes de brume basse très calmes sur la glace
	for i: int in range(28):
		_mist_wisps.append({
			"x": rng.randf_range(PLAYABLE_MIN.x, PLAYABLE_MAX.x),
			"y": rng.randf_range(172.0, 428.0),
			"vx": rng.randf_range(4.5, 10.5) * (1.0 if (i % 2 == 0) else -0.65),
			"len": rng.randi_range(5, 11),
			"phase": rng.randf_range(0.0, TAU)
		})

	# Douces étincelles ocre au-dessus de la hutte des castors
	for i: int in range(12):
		_lodge_embers.append(_make_lodge_ember(rng, true))

	# Lueurs cristallines montant de l'arche souterraine sur l'îlot
	for i: int in range(14):
		_cave_motes.append(_make_cave_mote(rng, true))


func _make_lodge_ember(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.6, 3.2)
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	return {
		"x": LODGE_WORLD_POS.x + rng.randf_range(-20.0, 20.0),
		"y": LODGE_WORLD_POS.y - rng.randf_range(4.0, 20.0),
		"vx": rng.randf_range(-5.0, 5.0),
		"vy": -rng.randf_range(12.0, 24.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _make_cave_mote(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.8, 3.6)
	var codes: PackedInt32Array = PackedInt32Array([46, 39, 42, 126])
	return {
		"x": CAVES_ARCH_POS.x + rng.randf_range(-24.0, 24.0),
		"y": CAVES_ARCH_POS.y - rng.randf_range(0.0, 32.0),
		"vx": rng.randf_range(-4.0, 4.0),
		"vy": -rng.randf_range(10.0, 22.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _create_portals_puzzles_and_colliders() -> void:
	# 1. Lanterne du retour nord-ouest, panneau d'orientation, poteau gravé (~ = 1) et plaque de la barrière
	_add_circle_collider(NORTH_LANTERN_POS, 10.0)
	_add_circle_collider(ARRIVAL_SIGN_POS, 10.0)
	_add_circle_collider(SIGNPOST_POS, 11.0)
	_add_circle_collider(BARRIER_SIGN_POS, 11.0)
	_add_rect_collider(BOAT_POS, Vector2(96.0, 34.0))

	var dir_sign: Interactable = Interactable.new()
	dir_sign.name = "LakeDirectionSign"
	dir_sign.position = ARRIVAL_SIGN_POS + Vector2(0.0, 10.0)
	dir_sign.prompt_text = "[E]"
	dir_sign.prompt_offset = Vector2(0.0, -78.0)
	dir_sign.warm_theme = false
	dir_sign.interaction_radius = 62.0
	dir_sign.interacted.connect(_on_direction_sign_interacted)
	add_child(dir_sign)

	var pier_post: Interactable = Interactable.new()
	pier_post.name = "LakePierPost"
	pier_post.position = SIGNPOST_POS + Vector2(0.0, 10.0)
	pier_post.prompt_text = "[E]"
	pier_post.prompt_offset = Vector2(0.0, -78.0)
	pier_post.warm_theme = false
	pier_post.interaction_radius = 62.0
	pier_post.interacted.connect(_on_pier_post_interacted)
	add_child(pier_post)

	var barrier_sign: Interactable = Interactable.new()
	barrier_sign.name = "LakeBarrierSign"
	barrier_sign.position = BARRIER_SIGN_POS + Vector2(0.0, 12.0)
	barrier_sign.prompt_text = "[E]"
	barrier_sign.prompt_offset = Vector2(0.0, -80.0)
	barrier_sign.warm_theme = false
	barrier_sign.interaction_radius = 66.0
	barrier_sign.interacted.connect(_on_barrier_sign_interacted)
	add_child(barrier_sign)

	# 2. Note du 23 décembre au soir sur le ponton
	var pier_note: Interactable = Interactable.new()
	pier_note.name = "LakePierNote"
	pier_note.position = PIER_NOTE_POS
	pier_note.prompt_text = "[E]"
	pier_note.prompt_offset = Vector2(0.0, -54.0)
	pier_note.warm_theme = false
	pier_note.interaction_radius = 60.0
	pier_note.interacted.connect(_on_pier_note_interacted)
	add_child(pier_note)

	# 3. Écho sur le bout du ponton brisé (geste d'attente/valise + bribe)
	_pier_echo = EchoSilhouette.new()
	_pier_echo.name = "LakePierEcho"
	_pier_echo.position = PIER_ECHO_POS
	_pier_echo.echo_id = "lake_pier_echo"
	_pier_echo.one_shot_flag = PIER_ECHO_FLAG
	_pier_echo.facing_right = true
	_pier_echo.trigger_radius = 270.0
	_pier_echo.dissolve_radius = 128.0
	_pier_echo.echo_triggered.connect(_on_pier_echo_triggered)
	add_child(_pier_echo)

	# 4. Hutte des castors (dôme branches/pierres + Portail [E])
	_add_rect_collider(LODGE_WORLD_POS + Vector2(0.0, -24.0), Vector2(164.0, 48.0))
	var lodge_portal: Portal = Portal.new()
	lodge_portal.name = "BeaverLodgePortal"
	lodge_portal.position = LODGE_WORLD_POS + Vector2(0.0, 26.0)
	lodge_portal.prompt_text = "[E]"
	lodge_portal.prompt_offset = Vector2(0.0, -118.0)
	lodge_portal.warm_theme = true
	lodge_portal.interaction_radius = 70.0
	lodge_portal.target_scene = "res://scenes/BeaverLodge.tscn"
	lodge_portal.target_zone = "beaver_lodge"
	lodge_portal.save_current_zone = "mirror_lake"
	lodge_portal.return_position = LODGE_WORLD_POS + Vector2(0.0, 74.0)
	lodge_portal.fade_duration = 0.5
	add_child(lodge_portal)

	# 5. Les 3 braseros givrés du lac (ordre silencieux ~ -> ^ -> o, 2s avec la torche)
	for i: int in range(BRAZIER_DEFS.size()):
		var b_def: Dictionary = BRAZIER_DEFS[i]
		var b_pos: Vector2 = b_def["pos"] as Vector2
		var target: ThermalTarget = ThermalTarget.new()
		target.name = str(b_def["name"])
		target.position = b_pos
		target.flag_id = "" # Géré par la séquence d'ordre silencieuse
		target.melt_duration = 2.0
		target.cool_rate = 0.30
		target.heat_radius = 112.0
		target.visual_kind = "brazier"
		if _barrier_open:
			target.is_melted = true
			target.melt_progress = 1.0
		target.melted.connect(_on_lake_brazier_melted.bind(i))
		add_child(target)
		_braziers.append(target)
		_add_circle_collider(b_pos, 13.0)

	# 6. Barrière de givre bloquant l'îlot central (StaticBody2D + LockablePassage)
	_barrier_collider = StaticBody2D.new()
	_barrier_collider.name = "FrostBarrierCollider"
	_barrier_collider.collision_layer = 1
	_barrier_collider.collision_mask = 0
	_barrier_collider.position = Vector2(BARRIER_X, 266.0)
	var b_cs: CollisionShape2D = CollisionShape2D.new()
	var b_rect: RectangleShape2D = RectangleShape2D.new()
	b_rect.size = Vector2(36.0, 420.0)
	b_cs.shape = b_rect
	_barrier_collider.add_child(b_cs)
	_colliders_root.add_child(_barrier_collider)

	_barrier_passage = LockablePassage.new()
	_barrier_passage.name = "IsletFrostBarrierPassage"
	_barrier_passage.position = Vector2(BARRIER_X - 30.0, 268.0)
	_barrier_passage.prompt_text = "[E]"
	_barrier_passage.prompt_offset = Vector2(18.0, -94.0)
	_barrier_passage.warm_theme = false
	_barrier_passage.interaction_radius = 78.0
	_barrier_passage.required_flag = BRAZIERS_SOLVED_FLAG
	_barrier_passage.locked_thought = "« Une haute paroi de givre barre la glace vers l'îlot. Trois veines pâles courent dessous vers les rives. »"
	_barrier_passage.locked_attempted.connect(_on_barrier_locked_attempted)
	add_child(_barrier_passage)

	if _barrier_open:
		_disable_barrier_blocking()

	# 7. Sur l'îlot central : Stèle rongée par le givre (islet_stele)
	_add_circle_collider(STELE_POS, 16.0)
	var stele_interact: Interactable = Interactable.new()
	stele_interact.name = "IsletStele"
	stele_interact.position = STELE_POS + Vector2(0.0, 12.0)
	stele_interact.prompt_text = "[E]"
	stele_interact.prompt_offset = Vector2(0.0, -98.0)
	stele_interact.warm_theme = false
	stele_interact.interaction_radius = 66.0
	stele_interact.interacted.connect(_on_stele_interacted)
	add_child(stele_interact)

	# 8. Arche en pierre descendant vers le Biome 4 (Les Grottes de Cristal & Galerie)
	_add_rect_collider(CAVES_ARCH_POS + Vector2(0.0, -26.0), Vector2(146.0, 46.0))
	var caves_arch: Portal = Portal.new()
	caves_arch.name = "CrystalCavesArchPortal"
	caves_arch.position = CAVES_ARCH_POS + Vector2(0.0, 22.0)
	caves_arch.prompt_text = "[E] Descendre"
	caves_arch.prompt_offset = Vector2(0.0, -138.0)
	caves_arch.warm_theme = false
	caves_arch.interaction_radius = 78.0
	caves_arch.target_scene = "res://scenes/CrystalCaves.tscn"
	caves_arch.target_zone = "crystal_caves"
	caves_arch.save_current_zone = "mirror_lake"
	caves_arch.return_position = CAVES_ARCH_POS + Vector2(0.0, 56.0)
	caves_arch.fallback_spawn_position = Vector2(-1815.0, 255.0)
	caves_arch.fade_duration = 0.55
	caves_arch.interacted.connect(_on_caves_arch_entered)
	add_child(caves_arch)


func _disable_barrier_blocking() -> void:
	if _barrier_collider != null:
		_barrier_collider.collision_layer = 0
		for child: Node in _barrier_collider.get_children():
			if child is CollisionShape2D:
				(child as CollisionShape2D).set_deferred("disabled", true)
	if _barrier_passage != null:
		_barrier_passage.monitoring = false
		_barrier_passage.monitorable = false
		_barrier_passage.visible = false
		_barrier_passage.set_deferred("position", Vector2(-9999.0, -9999.0))


func _create_perimeter_walls() -> void:
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "MirrorLakePerimeterWalls"
	border_body.collision_layer = 1
	border_body.collision_mask = 0
	_colliders_root.add_child(border_body)

	var thickness: float = 48.0
	var span_x: float = (PLAYABLE_MAX.x - PLAYABLE_MIN.x) + thickness * 2.0
	var span_y: float = (PLAYABLE_MAX.y - PLAYABLE_MIN.y) + thickness * 2.0
	var mid_x: float = (PLAYABLE_MIN.x + PLAYABLE_MAX.x) * 0.5
	var mid_y: float = (PLAYABLE_MIN.y + PLAYABLE_MAX.y) * 0.5

	var north_left_w: float = maxf(16.0, NORTH_EXIT_X_MIN - (PLAYABLE_MIN.x - thickness))
	var north_left_cx: float = (PLAYABLE_MIN.x - thickness) + north_left_w * 0.5
	var north_right_w: float = maxf(16.0, (PLAYABLE_MAX.x + thickness) - NORTH_EXIT_X_MAX)
	var north_right_cx: float = NORTH_EXIT_X_MAX + north_right_w * 0.5

	var wall_defs: Array[Dictionary] = [
		{"pos": Vector2(north_left_cx, PLAYABLE_MIN.y - thickness * 0.5), "size": Vector2(north_left_w, thickness)},
		{"pos": Vector2(north_right_cx, PLAYABLE_MIN.y - thickness * 0.5), "size": Vector2(north_right_w, thickness)},
		{"pos": Vector2(mid_x, PLAYABLE_MAX.y + thickness * 0.5), "size": Vector2(span_x, thickness)},
		{"pos": Vector2(PLAYABLE_MIN.x - thickness * 0.5, mid_y), "size": Vector2(thickness, span_y)},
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


func _add_rect_collider(pos: Vector2, size: Vector2) -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var cs: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	cs.shape = rect
	body.add_child(cs)
	_colliders_root.add_child(body)


# =============================================================================
# ÉNIGME SILENCIEUSE DES 3 BRASEROS (~ -> ^ -> o) & BARRIÈRE DE GIVRE
# =============================================================================
func _on_lake_brazier_melted(_flag_id: String, brazier_idx: int) -> void:
	if _barrier_open or _brazier_fail_timer > 0.0:
		return

	if not _lit_sequence.has(brazier_idx):
		_lit_sequence.append(brazier_idx)

	var expected_order: PackedInt32Array = PackedInt32Array([0, 1, 2])
	var prefix_ok: bool = true
	for k: int in range(_lit_sequence.size()):
		if k >= expected_order.size() or _lit_sequence[k] != expected_order[k]:
			prefix_ok = false
			break

	if not prefix_ok:
		# Mauvais ordre : flamme bleu glacial puis extinction en nuage gris (0 texte UI)
		_brazier_fail_timer = 0.95
		_brazier_fail_extinguished = false
		AudioManager.play_sfx("sfx_brazier_fail", 0.03, -2.0)
		return

	# Bon ordre partiel ou complet
	var step_freq: float = 290.0 + float(_lit_sequence.size()) * 62.0
	_play_synth_tone(step_freq, step_freq * 1.12, 0.32, -18.0)

	if _lit_sequence.size() == expected_order.size():
		GameState.set_flag(BRAZIERS_SOLVED_FLAG, true)
		GameState.set_flag(ISLET_SPOTTED_FLAG, true)
		_play_barrier_shatter_cinematic()


func _play_barrier_shatter_cinematic() -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var barrier_cam: Vector2 = _clamp_camera_target(Vector2(BARRIER_X + 60.0, 240.0))
	# Micro-feedback caméra 2-3s sans aucun texte
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": barrier_cam, "duration": 0.72},
		{"type": "call", "callable": Callable(self, "_shatter_frost_barrier")},
		{"type": "wait", "duration": 0.90},
		{"type": "pan", "target": start_cam, "duration": 0.72}
	]
	CinematicManager.play_sequence("lake_barrier_open", start_cam, steps, "")


func _shatter_frost_barrier() -> void:
	_barrier_shattering = true
	_barrier_crack_t = 0.0
	AudioManager.play_sfx("sfx_passage_unlock", 0.02, -1.5)
	InputHelper.rumble_unlock()

	var shard_codes: PackedInt32Array = PackedInt32Array([47, 92, 42, 46, 126, 39])
	for i: int in range(44):
		_fx_particles.append({
			"x": BARRIER_X + randf_range(-24.0, 24.0),
			"y": randf_range(128.0, 424.0),
			"vx": randf_range(-42.0, 46.0),
			"vy": randf_range(-34.0, 26.0),
			"age": 0.0,
			"life": randf_range(0.75, 1.55),
			"code": shard_codes[randi_range(0, shard_codes.size() - 1)],
			"kind": "shard"
		})


func _update_barrier_shatter(dt: float) -> void:
	if not _barrier_shattering:
		return
	_barrier_crack_t += dt / 0.72
	if _barrier_crack_t >= 1.0:
		_barrier_crack_t = 1.0
		_barrier_shattering = false
		_barrier_open = true
		_disable_barrier_blocking()


func _update_braziers(dt: float) -> void:
	if _brazier_reheat_cooldown > 0.0:
		_brazier_reheat_cooldown -= dt

	if _brazier_fail_timer > 0.0:
		_brazier_fail_timer -= dt
		if _brazier_fail_timer <= 0.40 and not _brazier_fail_extinguished:
			_brazier_fail_extinguished = true
			var smoke_codes: PackedInt32Array = PackedInt32Array([126, 111, 46, 44, 39])
			for b: ThermalTarget in _braziers:
				if b.is_melted:
					for k: int in range(14):
						_fx_particles.append({
							"x": b.global_position.x + randf_range(-16.0, 16.0),
							"y": b.global_position.y - randf_range(16.0, 34.0),
							"vx": randf_range(-14.0, 14.0),
							"vy": -randf_range(14.0, 30.0),
							"age": 0.0,
							"life": randf_range(0.85, 1.45),
							"code": smoke_codes[randi_range(0, smoke_codes.size() - 1)],
							"kind": "smoke"
						})
				b.is_melted = false
				b.melt_progress = 0.0
				b.is_heating = false
			_lit_sequence.clear()
			_brazier_reheat_cooldown = 1.5
		return

	var heat_pos: Vector2 = _player.global_position + Vector2(36.0 if _player.facing_right else -36.0, -16.0)
	var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
	var thaw_codes: PackedInt32Array = PackedInt32Array([46, 126, 39])

	for b: ThermalTarget in _braziers:
		if _brazier_reheat_cooldown <= 0.0 and not GameState.is_cinematic_active:
			b.update_thermal(dt, heat_pos)
		if b.is_melted:
			if randf() < dt * 3.8:
				_fx_particles.append({
					"x": b.global_position.x + randf_range(-9.0, 9.0),
					"y": b.global_position.y - randf_range(22.0, 36.0),
					"vx": randf_range(-5.0, 5.0),
					"vy": -randf_range(16.0, 28.0),
					"age": 0.0,
					"life": randf_range(0.60, 1.20),
					"code": spark_codes[randi_range(0, spark_codes.size() - 1)],
					"kind": "fire"
				})
		elif b.is_heating:
			if randf() < dt * 7.0:
				_fx_particles.append({
					"x": b.global_position.x + randf_range(-11.0, 11.0),
					"y": b.global_position.y - randf_range(14.0, 28.0),
					"vx": randf_range(-10.0, 10.0),
					"vy": -randf_range(8.0, 18.0),
					"age": 0.0,
					"life": randf_range(0.40, 0.85),
					"code": thaw_codes[randi_range(0, thaw_codes.size() - 1)],
					"kind": "thaw"
				})


func _update_echo_and_owl(dt: float) -> void:
	if _pier_echo != null and not SceneManager.is_transitioning and not GameState.is_cinematic_active:
		_pier_echo.update_echo(dt, _player.global_position)

	if _owl_active:
		_owl_age += dt
		_owl_pos += _owl_vel * dt
		if _owl_age >= _owl_life:
			_owl_active = false


func _on_pier_echo_triggered(_echo_id: String) -> void:
	if _thought_overlay != null:
		_thought_overlay.show_thought(
			"« ...la glace a pris d'un coup, il faut remonter avant le matin... »",
			4.6
		)


func _on_pier_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(PIER_NOTE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(PIER_NOTE_CLUE_ID),
		GameState.get_dialogue_tag(PIER_NOTE_CLUE_ID, is_new)
	)


func _on_stele_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	GameState.set_flag(ISLET_SPOTTED_FLAG, true)
	var is_new: bool = GameState.register_clue(ISLET_STELE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(ISLET_STELE_CLUE_ID),
		GameState.get_dialogue_tag(ISLET_STELE_CLUE_ID, is_new)
	)


func _on_barrier_locked_attempted(_passage_name: String) -> void:
	GameState.set_flag(ISLET_SPOTTED_FLAG, true)


func _on_caves_arch_entered(_player_node: Node) -> void:
	GameState.set_flag(ISLET_SPOTTED_FLAG, true)
	GameState.set_flag("lake_caves_open", true)


func _on_direction_sign_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("lake_direction_sign"), "")


func _on_pier_post_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("lake_pier_post"), "")


func _on_barrier_sign_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	GameState.set_flag(ISLET_SPOTTED_FLAG, true)
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("lake_barrier_sign"), "")


func _play_synth_tone(freq_start: float, freq_end: float, duration: float, volume_db: float) -> void:
	if _sfx_player == null or GameState.ambient_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var phase: float = 0.0
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(sample_rate)
		var env: float = sin(minf(1.0, t * 10.0) * PI * 0.5) * pow(1.0 - t, 1.65)
		var sample_f: float = (sin(phase) * 0.65 + sin(phase * 2.02) * 0.22) * env * 0.35
		var s16: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	_sfx_player.stream = wav
	_sfx_player.volume_db = volume_db + linear_to_db(clampf(GameState.ambient_volume, 0.05, 1.0))
	_sfx_player.play()


# =============================================================================
# MISE À JOUR PARTICULES & PENSÉES CONTEXTUELLES
# =============================================================================
func _current_wind() -> float:
	return 0.38 + sin(_sim_time * 0.20) * 0.28 + cos(_sim_time * 0.48 + 0.9) * 0.16


func _torch_flicker() -> float:
	return clampf(0.92 + 0.08 * sin(_sim_time * 7.0) + 0.05 * cos(_sim_time * 12.1 + 0.6), 0.76, 1.12)


func _lodge_flicker() -> float:
	return 0.90 + 0.06 * sin(_sim_time * 2.8) + 0.04 * cos(_sim_time * 5.6 + 0.8)


func _get_player_torch_world() -> Vector2:
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _update_particles(dt: float) -> void:
	var wind: float = _current_wind()

	var cam_delta_cells: Vector2 = Vector2.ZERO
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var base_cam: Vector2 = _camera.get_screen_center_position() if _camera != null else _player.visual_position
	var cam_center: Vector2 = CinematicManager.get_camera_position(base_cam)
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
		var depth_s: float = 0.32 if layer_i == 0 else (0.62 if layer_i == 1 else 0.95)
		var fx: float = fl["x"] as float
		var fy: float = fl["y"] as float

		# Micro-anomalie silencieuse cohérente avec le reste du monde : ralentissement doux autour de la flamme
		var local_s: float = 1.0
		var dx_p: float = (fx - flame_screen_cells.x) * 0.55
		var dy_p: float = fy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 132.25:
			var prox: float = 1.0 - sqrt(dp2) / 11.5
			local_s *= lerpf(1.0, 0.65, prox * prox)

		var eff_dt: float = dt * local_s
		var swirl: float = sin(_sim_time * 0.65 + (fl["phase"] as float)) * (0.45 * depth_s)
		fx += (wind * depth_s + (fl["drift"] as float) + swirl) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	# Nappes de brume basse très calmes
	for mw: Dictionary in _mist_wisps:
		var mx: float = (mw["x"] as float) + (mw["vx"] as float) * dt
		if mx > PLAYABLE_MAX.x + 120.0:
			mx = PLAYABLE_MIN.x - 120.0
		elif mx < PLAYABLE_MIN.x - 120.0:
			mx = PLAYABLE_MAX.x + 120.0
		mw["x"] = mx

	# Étincelles de la torche
	if randf() < dt * 4.5:
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_w_p.x + randf_range(-4.0, 4.0),
			"y": torch_w_p.y - 6.0,
			"vx": randf_range(-6.0, 6.0),
			"vy": -randf_range(20.0, 38.0),
			"age": 0.0,
			"life": randf_range(0.50, 1.15),
			"code": spark_codes[randi_range(0, spark_codes.size() - 1)]
		})
	for i: int in range(_torch_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _torch_sparks[i]
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			_torch_sparks.remove_at(i)
		else:
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 3.0) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	# Buée froide devant le voyageur
	if _sim_time - _last_breath_t >= 3.2:
		_last_breath_t = _sim_time
		var dir_x: float = 1.0 if _player.facing_right else -1.0
		for k: int in range(2):
			_breath_puffs.append({
				"x": _player.global_position.x + dir_x * (16.0 + float(k) * 5.0),
				"y": _player.global_position.y - 114.0 - float(k) * 4.0,
				"vx": dir_x * randf_range(5.0, 10.0),
				"vy": -randf_range(9.0, 16.0),
				"age": 0.0,
				"life": randf_range(1.4, 2.0)
			})
	for i: int in range(_breath_puffs.size() - 1, -1, -1):
		var bp: Dictionary = _breath_puffs[i]
		bp["age"] = (bp["age"] as float) + dt
		if (bp["age"] as float) >= (bp["life"] as float):
			_breath_puffs.remove_at(i)
		else:
			bp["x"] = (bp["x"] as float) + ((bp["vx"] as float) + wind * 2.0) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt

	# Braises de la hutte des castors
	for e: Dictionary in _lodge_embers:
		e["age"] = (e["age"] as float) + dt
		if (e["age"] as float) >= (e["life"] as float):
			var fresh: Dictionary = _make_lodge_ember(_rng, false)
			for key: Variant in fresh.keys():
				e[key] = fresh[key]
		else:
			var swirl_e: float = sin(_sim_time * 3.2 + (e["phase"] as float)) * 10.0
			e["x"] = (e["x"] as float) + ((e["vx"] as float) + swirl_e) * dt
			e["y"] = (e["y"] as float) + (e["vy"] as float) * dt

	# Lueurs cristallines de l'arche souterraine
	for cm: Dictionary in _cave_motes:
		cm["age"] = (cm["age"] as float) + dt
		if (cm["age"] as float) >= (cm["life"] as float):
			var fresh_c: Dictionary = _make_cave_mote(_rng, false)
			for key: Variant in fresh_c.keys():
				cm[key] = fresh_c[key]
		else:
			var swirl_c: float = sin(_sim_time * 2.1 + (cm["phase"] as float)) * 8.0
			cm["x"] = (cm["x"] as float) + ((cm["vx"] as float) + swirl_c) * dt
			cm["y"] = (cm["y"] as float) + (cm["vy"] as float) * dt

	# Particules FX (étincelles braseros, fumée grise mauvais ordre, éclats de givre)
	for i: int in range(_fx_particles.size() - 1, -1, -1):
		var fp: Dictionary = _fx_particles[i]
		fp["age"] = (fp["age"] as float) + dt
		if (fp["age"] as float) >= (fp["life"] as float):
			_fx_particles.remove_at(i)
		else:
			fp["x"] = (fp["x"] as float) + (fp["vx"] as float) * dt
			fp["y"] = (fp["y"] as float) + (fp["vy"] as float) * dt
			if str(fp["kind"]) == "shard":
				fp["vy"] = (fp["vy"] as float) + 52.0 * dt


func _update_contextual_thoughts(dt: float) -> void:
	if _thought_overlay == null or SceneManager.is_transitioning or GameState.is_cinematic_active:
		return
	if _edge_thought_cooldown > 0.0:
		_edge_thought_cooldown -= dt

	var p_pos: Vector2 = _player.global_position
	if p_pos.x > 740.0 and not GameState.has_flag(ISLET_SPOTTED_FLAG):
		GameState.set_flag(ISLET_SPOTTED_FLAG, true)

	if _thought_overlay.is_showing():
		return

	if p_pos.distance_to(LODGE_WORLD_POS) < 200.0 and not GameState.has_seen_thought("lake_lodge_near"):
		if GameState.mark_thought_seen("lake_lodge_near"):
			_thought_overlay.show_thought(
				"« Une lueur tiède sous ce dôme de branches… Quelque chose respire encore au bord du marais. »",
				4.8
			)
		return

	if p_pos.x > 1200.0 and not GameState.has_seen_thought("lake_islet_reached"):
		if GameState.mark_thought_seen("lake_islet_reached"):
			_thought_overlay.show_thought(
				"« L'îlot au milieu du lac… Des marches de pierre s'enfoncent sous la glace. »",
				4.8
			)
		return


# =============================================================================
# RENDU PURE-ASCII TRUECOLOR
# =============================================================================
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
	var l_flick: float = _lodge_flicker()
	var wind: float = _current_wind()

	var p_gx: float = player_pos.x / cw
	var p_gy: float = player_pos.y / ch_h
	var torch_w: Vector2 = _get_player_torch_world()
	var t_gx: float = torch_w.x / cw
	var t_gy: float = torch_w.y / ch_h

	# 0. CIEL NOCTURNE PUR (horizon ~38%, étoiles fines, croissant de lune net, douce aurore cyan/émeraude)
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)

	# 0b. HIBOU LOINTAIN PENDANT LA CINÉMATIQUE D'ARRIVÉE
	if _owl_active:
		_draw_intro_owl(world_tl)

	# 1. SURFACE GLACÉE SOMBRE ET LISSE + REFLETS (lune, étoiles, braseros, lueur brouillée joueur) + ÉCLAIRAGE
	_draw_ice_ground_and_reflections(origin_cx, origin_cy, world_tl, player_pos, p_gx, p_gy, t_gx, t_flick, l_flick)

	# 2. VIEUX PONTON EN BOIS BRISÉ À L'OUEST (dessiné sur la glace avant le Y-Sort)
	_draw_broken_pier(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	# 3. Y-SORT STRICT : saules, roseaux, rochers, poteau gravé, note, barque, hutte, braseros, barrière, stèle, arche, écho, joueur
	var draw_list: Array[Dictionary] = []
	var min_vis_x: float = world_tl.x - 200.0
	var max_vis_x: float = world_tl.x + vp_size.x + 200.0
	var min_vis_y: float = world_tl.y - 64.0
	var max_vis_y: float = world_tl.y + vp_size.y + 420.0

	for wl: Dictionary in _willows:
		var pos: Vector2 = wl["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 0, "data": wl})

	for rd: Dictionary in _reeds:
		var pos: Vector2 = rd["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 1, "data": rd})

	for rk: Dictionary in _rocks:
		var pos: Vector2 = rk["pos"] as Vector2
		if pos.x >= min_vis_x and pos.x <= max_vis_x and pos.y >= min_vis_y and pos.y <= max_vis_y:
			draw_list.append({"y": pos.y, "x": pos.x, "type": 2, "data": rk})

	draw_list.append({"y": NORTH_LANTERN_POS.y, "x": NORTH_LANTERN_POS.x, "type": 3, "data": null})
	draw_list.append({"y": ARRIVAL_SIGN_POS.y, "x": ARRIVAL_SIGN_POS.x, "type": 14, "data": null})
	draw_list.append({"y": SIGNPOST_POS.y, "x": SIGNPOST_POS.x, "type": 4, "data": null})
	draw_list.append({"y": BARRIER_SIGN_POS.y, "x": BARRIER_SIGN_POS.x, "type": 15, "data": null})
	draw_list.append({"y": PIER_NOTE_POS.y - 2.0, "x": PIER_NOTE_POS.x, "type": 5, "data": null})
	draw_list.append({"y": BOAT_POS.y, "x": BOAT_POS.x, "type": 6, "data": null})
	draw_list.append({"y": LODGE_WORLD_POS.y, "x": LODGE_WORLD_POS.x, "type": 7, "data": null})
	draw_list.append({"y": STELE_POS.y, "x": STELE_POS.x, "type": 8, "data": null})
	draw_list.append({"y": CAVES_ARCH_POS.y, "x": CAVES_ARCH_POS.x, "type": 9, "data": null})

	for i: int in range(_braziers.size()):
		var b: ThermalTarget = _braziers[i]
		draw_list.append({"y": b.global_position.y, "x": b.global_position.x, "type": 10, "data": i})

	if not _barrier_open:
		draw_list.append({"y": player_pos.y + 4.0 if player_pos.x > BARRIER_X else BARRIER_CENTER.y, "x": BARRIER_X, "type": 11, "data": null})

	if _pier_echo != null:
		draw_list.append({"y": PIER_ECHO_POS.y, "x": PIER_ECHO_POS.x, "type": 12, "data": null})

	draw_list.append({"y": player_pos.y, "x": player_pos.x, "type": 13, "data": null})

	draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for item: Dictionary in draw_list:
		var item_type: int = item["type"] as int
		if item_type == 13:
			_canvas.mark_foreground = false
			_draw_player_walker(world_tl, player_pos, t_gx, t_gy, t_flick, l_flick)
			after_player = true
			continue
		if item_type == 12:
			_canvas.mark_foreground = false
			_draw_pier_echo_with_suitcase(world_tl)
			continue

		_canvas.mark_foreground = after_player and absf((item["x"] as float) - player_pos.x) < 240.0
		match item_type:
			0:
				_draw_frosted_willow(item["data"] as Dictionary, origin_cx, origin_cy, wind, t_gx, p_gy, t_flick)
			1:
				_draw_frosted_reed(item["data"] as Dictionary, origin_cx, origin_cy, wind, t_gx, p_gy, t_flick)
			2:
				_draw_rock(item["data"] as Dictionary, origin_cx, origin_cy, t_gx, p_gy, t_flick)
			3:
				_draw_lantern_post(NORTH_LANTERN_POS, origin_cx, origin_cy, wind, l_flick)
			4:
				_draw_carved_signpost(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			5:
				_draw_pier_note(origin_cx, origin_cy, t_flick)
			6:
				_draw_frozen_boat(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			7:
				_draw_beaver_lodge_exterior(origin_cx, origin_cy, l_flick)
			8:
				_draw_islet_stele(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			9:
				_draw_caves_archway(origin_cx, origin_cy)
			10:
				_draw_lake_brazier(item["data"] as int, origin_cx, origin_cy)
			11:
				_draw_frost_barrier(origin_cx, origin_cy)
			14:
				_draw_direction_sign(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			15:
				_draw_barrier_sign(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	_canvas.mark_foreground = false

	# 4. NAPPES DE BRUME BASSE & PARTICULES FLOTTANTES SOUS-PIXEL
	_draw_mist_and_particles(world_tl, vp_size)

	# 5. LÉGÈRE NEIGE / BRUME DE PARALLAXE
	_draw_snowflakes(vp_size)


func _draw_ice_ground_and_reflections(
	origin_cx: int,
	origin_cy: int,
	world_tl: Vector2,
	player_pos: Vector2,
	p_gx: float,
	p_gy: float,
	t_gx: float,
	t_flick: float,
	l_flick: float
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
	var base_src_y: int = origin_cy - g_min_y
	_canvas.blit_grid_region(_ground_chars, _ground_colors, g_w, x_start, x_end, y_start, y_end, base_src_x, base_src_y)

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var horizon_row: int = int(floor(HORIZON_WORLD_Y / ch_h)) - origin_cy
	var sky_rows: int = mini(r_count, horizon_row)
	var par_x: float = world_tl.x * 0.018

	# 1. Reflet vertical adouci des étoiles sur la glace libre
	if sky_rows > 4:
		for i: int in range(0, _stars.size(), 3):
			var st: Dictionary = _stars[i]
			var sx: int = int(posmod((st["x"] as float) * float(c_count) - par_x * 0.25, float(c_count)))
			var sky_sy: int = int((st["y"] as float) * float(maxi(1, sky_rows - 3)))
			var ref_y: int = horizon_row + (horizon_row - sky_sy)
			if sx < x_start or sx >= x_end or ref_y < y_start or ref_y >= y_end:
				continue
			var src_i: int = (ref_y + base_src_y) * g_w + (sx + base_src_x)
			if _ground_surface[src_i] != 0:
				continue
			var wx_px: float = float(origin_cx + sx) * cw
			var wy_px: float = float(origin_cy + ref_y) * ch_h
			if _is_on_pier(Vector2(wx_px, wy_px)):
				continue
			var tw: float = 0.35 + 0.65 * sin(_sim_time * (st["speed"] as float) * 0.55 + (st["phase"] as float))
			var col: Color = Color(0.08, 0.16, 0.28, 1.0).lerp(Color(0.24, 0.40, 0.58, 1.0), tw)
			var di: int = ref_y * c_count + sx
			if _canvas.chars[di] == 32:
				_canvas.chars[di] = 46 # .
				_canvas.fg[di] = col

	# 2. Reflet vertical adouci du croissant de lune dans la glace
	if sky_rows >= 8:
		var moon_x: int = clampi(int(round(float(c_count) * 0.76 - par_x * 0.12)), 8, c_count - 12)
		var ref_start_y: int = maxi(y_start, horizon_row + 5)
		var ref_end_y: int = mini(y_end, r_count - 2)
		for ry: int in range(ref_start_y, ref_end_y):
			var depth_row: int = ry - ref_start_y
			var spread: int = 2 if depth_row < 6 else (3 if depth_row < 16 else 4)
			var fade: float = clampf(1.0 - float(depth_row) / 28.0, 0.18, 0.92)
			var drift: int = int(round(sin(_sim_time * 0.75 + float(ry) * 0.45) * 0.6))
			for dx: int in range(-spread, spread + 1):
				var gx: int = moon_x + dx + drift
				if gx < x_start or gx >= x_end:
					continue
				if ((origin_cx + gx + ry * 3) % 2) != 0 and absi(dx) > 1:
					continue
				var src_i: int = (ry + base_src_y) * g_w + (gx + base_src_x)
				if _ground_surface[src_i] != 0:
					continue
				var wx_px: float = float(origin_cx + gx) * cw
				var wy_px: float = float(origin_cy + ry) * ch_h
				if _is_on_pier(Vector2(wx_px, wy_px)):
					continue
				var center_w: float = 1.0 - float(absi(dx)) / float(spread + 1)
				var shimmer: float = 0.72 + 0.28 * sin(_sim_time * 1.15 + float(ry) * 0.6 + float(dx))
				var intensity: float = fade * center_w * shimmer
				var code: int = 124 if (absi(dx) == 0 and (ry % 3 == 0)) else (45 if (ry % 2 == 0 and absi(dx) <= 1) else 46)
				var col: Color = Color(0.11, 0.22, 0.36, 1.0).lerp(Color(0.46, 0.66, 0.86, 1.0), intensity)
				var di: int = ry * c_count + gx
				_canvas.chars[di] = code
				_canvas.fg[di] = col

	# 3. Reflets verticaux des braseros allumés (ou flash bleu glacial en mauvais ordre) sur la glace
	for i: int in range(_braziers.size()):
		var b: ThermalTarget = _braziers[i]
		if not b.is_melted:
			continue
		var bx: int = int(round(b.global_position.x / cw)) - origin_cx
		var by: int = int(round(b.global_position.y / ch_h)) - origin_cy
		var is_blue_fail: bool = _brazier_fail_timer > 0.40
		var ref_lo: Color = Color(0.14, 0.38, 0.62, 1.0) if is_blue_fail else Color(0.42, 0.22, 0.08, 1.0)
		var ref_hi: Color = Color(0.42, 0.86, 1.15, 1.0) if is_blue_fail else Color(0.95, 0.62, 0.24, 1.0)
		for row_off: int in range(1, 8):
			var ry: int = by + row_off
			if ry < y_start or ry >= y_end:
				continue
			var half_span: int = 1 if row_off <= 3 else 2
			var f_r: float = clampf(1.0 - float(row_off) / 8.5, 0.15, 0.90)
			for dx: int in range(-half_span, half_span + 1):
				var gx: int = bx + dx
				if gx < x_start or gx >= x_end:
					continue
				if absi(dx) == 2 and ((row_off + int(_sim_time * 3.0)) % 2) != 0:
					continue
				var src_i: int = (ry + base_src_y) * g_w + (gx + base_src_x)
				if _ground_surface[src_i] != 0:
					continue
				var col: Color = ref_lo.lerp(ref_hi, f_r * (1.0 - float(absi(dx)) * 0.28))
				var code: int = 124 if (dx == 0 and row_off <= 4) else (58 if absi(dx) <= 1 else 46)
				var di: int = ry * c_count + gx
				_canvas.chars[di] = code
				_canvas.fg[di] = col

	# 4. RÈGLE NARRATIVE STRICTE (ANTI-SPOIL) : sous les pieds du joueur sur la glace,
	#    UNIQUEMENT une lueur ambre brouillée/givrée (jamais de silhouette nette)
	if _is_on_open_ice(player_pos):
		var pgx_i: int = int(round(p_gx)) - origin_cx
		var pgy_i: int = int(round(p_gy)) - origin_cy
		var frost_amber_lo: Color = Color(0.24, 0.17, 0.11, 1.0)
		var frost_amber_hi: Color = Color(0.68, 0.44, 0.20, 1.0)
		for row_off: int in range(1, 4):
			var ry: int = pgy_i + row_off
			if ry < y_start or ry >= y_end:
				continue
			var span: int = 3 if row_off <= 2 else 2
			for dx: int in range(-span, span + 1):
				var gx: int = pgx_i + dx
				if gx < x_start or gx >= x_end:
					continue
				var src_i: int = (ry + base_src_y) * g_w + (gx + base_src_x)
				if _ground_surface[src_i] != 0:
					continue
				var dist_n: float = sqrt(float(dx * dx) / 10.0 + float(row_off * row_off) / 9.0)
				if dist_n > 1.05:
					continue
				var h_m: int = ((origin_cx + gx) * 19 + (origin_cy + ry) * 37) & 3
				if h_m == 0 and dist_n > 0.55:
					continue
				var glow_amt: float = clampf((1.0 - dist_n) * 0.85 * t_flick, 0.15, 0.88)
				var code: int = 126 if (row_off == 1 and absi(dx) <= 1) else (58 if dist_n < 0.62 else 46)
				var col: Color = frost_amber_lo.lerp(frost_amber_hi, glow_amt)
				var di: int = ry * c_count + gx
				_canvas.chars[di] = code
				_canvas.fg[di] = col

	# 5. Éclairage analytique (teinte uniquement les glyphes existants, zéro clignotement)
	var warm_fire_lo: Color = Color(0.86, 0.48, 0.18, 1.0)
	var warm_fire_hi: Color = Color(1.00, 0.84, 0.46, 1.0)
	var warm_torch_lo: Color = Color(0.92, 0.54, 0.18, 1.0)
	var warm_torch_hi: Color = Color(1.00, 0.86, 0.42, 1.0)
	var cave_cyan_lo: Color = Color(0.10, 0.44, 0.48, 1.0)
	var cave_cyan_hi: Color = Color(0.28, 0.86, 0.82, 1.0)

	# Lueur chaude de la hutte des castors
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end,
		LODGE_WORLD_POS.x / cw, (LODGE_WORLD_POS.y + 8.0) / ch_h,
		26.0, 11.0, 2.5, 0.84 * l_flick, 0.82, 0.88, warm_fire_lo, warm_fire_hi
	)
	# Lueur de la lanterne nord
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end,
		(NORTH_LANTERN_POS.x + 14.0) / cw, NORTH_LANTERN_POS.y / ch_h,
		16.0, 6.0, 2.3, 0.72 * l_flick, 0.80, 0.84, warm_fire_lo, warm_fire_hi
	)
	# Lueur des braseros allumés
	for b: ThermalTarget in _braziers:
		if b.is_melted:
			var is_blue: bool = _brazier_fail_timer > 0.40
			_apply_ground_radial_light(
				origin_cx, origin_cy, x_start, x_end, y_start, y_end,
				b.global_position.x / cw, b.global_position.y / ch_h,
				22.0, 9.5, 2.4, 0.90, 0.82, 0.88,
				Color(0.18, 0.52, 0.85, 1.0) if is_blue else warm_fire_lo,
				Color(0.55, 0.92, 1.10, 1.0) if is_blue else warm_fire_hi
			)
	# Lueur cyan mystérieuse de l'arche vers les Grottes de Cristal
	_apply_ground_radial_light(
		origin_cx, origin_cy, x_start, x_end, y_start, y_end,
		CAVES_ARCH_POS.x / cw, (CAVES_ARCH_POS.y + 10.0) / ch_h,
		22.0, 9.0, 2.4, 0.68 + 0.12 * sin(_sim_time * 1.9), 0.76, 0.82, cave_cyan_lo, cave_cyan_hi
	)

	# Halo & cône de la torche du joueur (teinte uniquement les glyphes existants)
	var p_min_x: int = maxi(x_start, int(floor(minf(t_gx - 34.0, p_gx - 35.0))) - origin_cx)
	var p_max_x: int = mini(x_end, int(ceil(maxf(t_gx + 34.0, p_gx + 35.0))) - origin_cx + 1)
	var p_min_y: int = maxi(y_start, int(floor(p_gy - 20.0)) - origin_cy)
	var p_max_y: int = mini(y_end, int(ceil(p_gy + 20.0)) - origin_cy + 1)
	if p_min_x < p_max_x and p_min_y < p_max_y:
		var aim_x: float = _player.aim_dir.x
		var aim_y: float = _player.aim_dir.y * 2.0
		var inv_rx: float = 1.0 / 20.0
		var inv_ry: float = 1.0 / 9.2
		for y: int in range(p_min_y, p_max_y):
			var wy: int = origin_cy + y
			var dy_p: float = (float(wy) - p_gy) * inv_ry
			var dy_p2: float = dy_p * dy_p
			var rel_y: float = (float(wy) - p_gy) * 2.0
			var rel_y2: float = rel_y * rel_y
			var row_dst: int = y * c_count
			for x: int in range(p_min_x, p_max_x):
				var dst_i: int = row_dst + x
				if _canvas.chars[dst_i] == 32:
					continue
				var wx: int = origin_cx + x
				var torch_g: float = 0.0
				var dx_p: float = (float(wx) - t_gx) * inv_rx
				var dist_p2: float = dx_p * dx_p + dy_p2
				if dist_p2 < 2.6:
					var f_p: float = 1.0 - dist_p2 * 0.3846
					torch_g = f_p * f_p * f_p * t_flick

				var rel_x: float = float(wx) - p_gx
				var rel_len2: float = rel_x * rel_x + rel_y2
				if rel_len2 > 0.25 and rel_len2 < 1225.0:
					var dot_raw: float = rel_x * aim_x + rel_y * aim_y
					if dot_raw > 0.0 and dot_raw * dot_raw > 0.1764 * rel_len2:
						var rel_len: float = sqrt(rel_len2)
						var cone_ang: float = ((dot_raw / rel_len) - 0.42) / 0.58
						var cone_dist: float = 1.0 - (rel_len / 35.0)
						var cone_g: float = cone_ang * cone_ang * cone_dist * 1.04 * t_flick
						if cone_g > torch_g:
							torch_g = cone_g

				if torch_g <= 0.03:
					continue
				var col: Color = _canvas.fg[dst_i]
				_canvas.fg[dst_i] = col.lerp(warm_torch_lo.lerp(warm_torch_hi, clampf(torch_g, 0.0, 1.0)), clampf(torch_g * 0.85, 0.0, 0.90))


func _apply_ground_radial_light(
	origin_cx: int,
	origin_cy: int,
	x_start: int,
	x_end: int,
	y_start: int,
	y_end: int,
	lx: float,
	ly: float,
	rx: float,
	ry: float,
	max_d2: float,
	intensity: float,
	mix_scale: float,
	mix_cap: float,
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
		for x: int in range(min_x, max_x):
			var dst_i: int = row_dst + x
			if _canvas.chars[dst_i] == 32:
				continue
			var wx: int = origin_cx + x
			var dx: float = (float(wx) - lx) * inv_rx
			var d2: float = dx * dx + dy2
			if d2 >= max_d2:
				continue
			var f_d: float = 1.0 - d2 * inv_max_d2
			var g: float = f_d * f_d * f_d * intensity
			if g <= 0.03:
				continue
			var col: Color = _canvas.fg[dst_i]
			_canvas.fg[dst_i] = col.lerp(col_lo.lerp(col_hi, clampf(g, 0.0, 1.0)), clampf(g * mix_scale, 0.0, mix_cap))


func _draw_broken_pier(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var x0: int = int(round(PIER_X_MIN / cw)) - origin_cx
	var x1: int = int(round(PIER_X_MAX / cw)) - origin_cx
	var cy: int = int(round(PIER_Y_CENTER / ch_h)) - origin_cy
	if x1 < 0 or x0 >= _canvas.cols:
		return

	var wood_dark: Color = Color(0.26, 0.21, 0.17, 1.0)
	var wood_mid: Color = Color(0.38, 0.30, 0.23, 1.0)
	var frost_rim: Color = Color(0.46, 0.62, 0.80, 1.0)
	var warm_col: Color = Color(0.92, 0.58, 0.24, 1.0)

	var cx_min: int = maxi(0, x0)
	var cx_max: int = mini(_canvas.cols - 1, x1)
	for gx: int in range(cx_min, cx_max + 1):
		var rel_x: int = gx - x0
		var span: int = maxi(1, x1 - x0)
		var end_frac: float = float(rel_x) / float(span)
		var w_gx: float = float(origin_cx + gx)
		var warm: float = clampf(exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((PIER_Y_CENTER / ch_h - p_gy) / 10.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)

		# Extrémité Est brisée avec planches manquantes
		var is_broken_gap: bool = end_frac > 0.84 and ((rel_x % 4 == 1) or (rel_x % 5 == 0))
		if is_broken_gap:
			continue

		var is_post: bool = (rel_x % 11 == 0)
		var c_top: Color = frost_rim.lerp(warm_col, warm * 0.65)
		var c_wood: Color = wood_mid.lerp(warm_col, warm * 0.72)
		var c_dark: Color = wood_dark.lerp(warm_col, warm * 0.60)

		# Nettoyage intérieur du tablier du ponton pour un rendu propre
		for dy: int in range(-2, 3):
			_canvas.clear_cell(gx, cy + dy)

		_canvas.put_str_char(gx, cy - 2, "+" if is_post else "=", c_top)
		var plank_ch: String = "|" if (rel_x % 3 == 0) else ("-" if (rel_x % 2 == 0) else " ")
		if plank_ch != " ":
			_canvas.put_str_char(gx, cy - 1, plank_ch, c_wood)
			_canvas.put_str_char(gx, cy, plank_ch, c_wood)
			_canvas.put_str_char(gx, cy + 1, plank_ch, c_dark)
		_canvas.put_str_char(gx, cy + 2, "+" if is_post else "=", c_dark)
		if is_post:
			_canvas.put_str_char(gx, cy + 3, "|", c_dark)
			_canvas.put_str_char(gx, cy - 3, ".", c_top)


func _draw_direction_sign(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Panneau d'orientation à l'arrivée Ouest du Lac Miroir (Nord: Forêt / Sud: Ponton / Est: Marais & Îlot)
	var cx: int = int(round(ARRIVAL_SIGN_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(ARRIVAL_SIGN_POS.y / _canvas.cell_h)) - origin_cy
	var w_gx: float = ARRIVAL_SIGN_POS.x / _canvas.cell_w
	var w_gy: float = ARRIVAL_SIGN_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((w_gy - p_gy) / 11.0) ** 2) * 1.4) * t_flick, 0.0, 0.85)

	var wood: Color = Color(0.42, 0.32, 0.24, 1.0).lerp(Color(0.88, 0.58, 0.28, 1.0), warm)
	var snow: Color = Color(0.76, 0.88, 0.98, 1.0).lerp(Color(1.0, 0.86, 0.58, 1.0), warm * 0.65)
	var arrow_c: Color = Color(0.68, 0.88, 1.0, 1.0).lerp(Color(1.22, 0.96, 0.54, 1.0), warm)

	var lines: PackedStringArray = PackedStringArray([
		"    .---.    ",
		"  <-- | -->  ",
		"    '---'    ",
		"      |      ",
		"     _|_     "
	])
	var x0: int = cx - 6
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				continue
			var is_arrow: bool = (ry == 1 and (ch == "<" or ch == ">" or ch == "-"))
			_canvas.put_str_char(px, py, ch, snow if ry == 0 else (arrow_c if is_arrow else wood))


func _draw_carved_signpost(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Vieux poteau d'amarrage gravé près du ponton : ~ = 1 (indice 1/2)
	var cx: int = int(round(SIGNPOST_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SIGNPOST_POS.y / _canvas.cell_h)) - origin_cy
	var w_gx: float = SIGNPOST_POS.x / _canvas.cell_w
	var w_gy: float = SIGNPOST_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((w_gy - p_gy) / 11.0) ** 2) * 1.4) * t_flick, 0.0, 0.88)

	var wood: Color = Color(0.40, 0.31, 0.23, 1.0).lerp(Color(0.86, 0.56, 0.26, 1.0), warm)
	var snow: Color = Color(0.76, 0.88, 0.98, 1.0).lerp(Color(1.0, 0.86, 0.58, 1.0), warm * 0.65)
	var rune: Color = Color(0.68, 0.94, 1.12, 1.0).lerp(Color(1.28, 0.98, 0.54, 1.0), warm)

	var lines: PackedStringArray = PackedStringArray([
		" .---------. ",
		" |  ~ = 1  | ",
		" '----+----' ",
		"      |      ",
		"     _|_     "
	])
	var x0: int = cx - 6
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 2 and rx <= 10:
					_canvas.clear_cell(px, py)
				continue
			var is_rune: bool = (ry == 1 and (ch == "~" or ch == "=" or ch == "1"))
			var col: Color = snow if ry == 0 else (rune if is_rune else wood)
			_canvas.put_str_char(px, py, ch, col)


func _draw_barrier_sign(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Plaque de fer scellée devant la paroi de givre expliquant poétiquement l'ordre des 3 feux
	var cx: int = int(round(BARRIER_SIGN_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BARRIER_SIGN_POS.y / _canvas.cell_h)) - origin_cy
	var w_gx: float = BARRIER_SIGN_POS.x / _canvas.cell_w
	var w_gy: float = BARRIER_SIGN_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((w_gy - p_gy) / 11.0) ** 2) * 1.4) * t_flick, 0.0, 0.88)

	var iron: Color = Color(0.38, 0.46, 0.58, 1.0).lerp(Color(0.86, 0.62, 0.34, 1.0), warm)
	var frost: Color = Color(0.74, 0.88, 1.0, 1.0).lerp(Color(1.0, 0.86, 0.58, 1.0), warm * 0.6)
	var text_c: Color = Color(0.64, 0.90, 1.08, 1.0).lerp(Color(1.24, 0.96, 0.52, 1.0), warm)

	var lines: PackedStringArray = PackedStringArray([
		" .---------. ",
		" | *  *  * | ",
		" |  1 2 3  | ",
		" '----+----' ",
		"     _|_     "
	])
	var x0: int = cx - 6
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if (ry == 1 or ry == 2) and rx >= 2 and rx <= 10:
					_canvas.clear_cell(px, py)
				continue
			var is_glyph: bool = ((ry == 1 and ch == "*") or (ry == 2 and (ch == "1" or ch == "2" or ch == "3")))
			_canvas.put_str_char(px, py, ch, frost if ry == 0 else (text_c if is_glyph else iron))


func _draw_pier_note(origin_cx: int, origin_cy: int, t_flick: float) -> void:
	var cx: int = int(round(PIER_NOTE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(PIER_NOTE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(PIER_NOTE_CLUE_ID)
	var pulse: float = 1.0 if found else (0.94 + 0.10 * sin(_sim_time * 2.5))
	var paper: Color = Color(0.76, 0.82, 0.90, 1.0) if found else (Color(1.08, 1.02, 0.84, 1.0) * pulse * lerpf(0.92, 1.05, t_flick - 0.75))
	var lines: PackedStringArray = PackedStringArray([
		".---.",
		"|~-~|",
		"'---'"
	])
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			_canvas.put_str_char(cx - 2 + rx, base_y - 2 + ry, ch, paper)


func _draw_frozen_boat(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Vieille barque prise de travers dans la glace près du ponton
	var cx: int = int(round(BOAT_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BOAT_POS.y / _canvas.cell_h)) - origin_cy
	var w_gx: float = BOAT_POS.x / _canvas.cell_w
	var w_gy: float = BOAT_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 12.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)

	var wood: Color = Color(0.32, 0.24, 0.19, 1.0).lerp(Color(0.84, 0.52, 0.24, 1.0), warm)
	var frost: Color = Color(0.56, 0.74, 0.92, 1.0).lerp(Color(1.0, 0.82, 0.54, 1.0), warm * 0.6)
	var lines: PackedStringArray = PackedStringArray([
		"    ..---~~---..   ",
		"  ./   |    |   \\. ",
		"  \\____|____|____/ ",
		"   ~  `------'  ~  "
	])
	var x0: int = cx - 9
	var y0: int = base_y - 3
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry == 1 and rx >= 4 and rx <= 15:
					_canvas.clear_cell(px, py)
				continue
			var col: Color = frost if (ch == "~" or ry == 0) else wood
			_canvas.put_str_char(px, py, ch, col)


func _draw_frosted_willow(wl: Dictionary, origin_cx: int, origin_cy: int, wind: float, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Saule nu givré aux rameaux fins et pendants (silhouette distincte des sapins de la forêt)
	var pos: Vector2 = wl["pos"] as Vector2
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var h: int = wl["h"] as int
	var w: int = wl["w"] as int
	var phase: float = wl["phase"] as float
	var sway: int = int(round(sin(_sim_time * 0.85 + phase) * 0.75 + wind * 0.25))

	var w_gx: float = pos.x / _canvas.cell_w
	var w_gy: float = pos.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 13.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)

	var bark: Color = Color(0.24, 0.22, 0.26, 1.0).lerp(Color(0.76, 0.46, 0.22, 1.0), warm)
	var twig: Color = Color(0.32, 0.44, 0.58, 1.0).lerp(Color(0.88, 0.66, 0.36, 1.0), warm * 0.75)
	var frost: Color = Color(0.58, 0.74, 0.90, 1.0).lerp(Color(1.0, 0.84, 0.56, 1.0), warm * 0.65)

	# Tronc noueux
	var trunk_h: int = maxi(4, h / 2)
	for dy: int in range(0, trunk_h + 1):
		var py: int = base_y - dy
		var bend: int = 0 if dy < 3 else (1 if (int(wl["seed"]) & 1) == 0 else -1)
		_canvas.put_str_char(cx + bend, py, "|", bark)
		if dy <= 2:
			_canvas.put_str_char(cx + bend + 1, py, "|", bark)
	_canvas.put_str_char(cx - 1, base_y, "/", bark)
	_canvas.put_str_char(cx + 2, base_y, "\\", bark)

	# Couronne courbée et lianes nues givrées tombantes
	var crown_y: int = base_y - trunk_h
	for dx: int in range(-w, w + 1):
		var norm: float = absf(float(dx)) / float(maxi(1, w))
		var arch_y: int = crown_y - int(round((1.0 - norm * norm) * float(h - trunk_h)))
		var arch_ch: String = "_" if absi(dx) <= 1 else ("/" if dx < 0 else "\\")
		_canvas.put_str_char(cx + dx, arch_y, arch_ch, frost if norm < 0.6 else twig)

		if absi(dx) >= 2 and ((dx + int(wl["seed"])) % 2) == 0:
			var hang_len: int = maxi(2, int(round((1.0 - norm * 0.55) * 6.0)))
			for hy: int in range(1, hang_len + 1):
				var sw_off: int = sway if hy >= hang_len - 1 else 0
				var hch: String = "'" if hy == hang_len else ("|" if hy % 2 == 1 else ".")
				_canvas.put_str_char(cx + dx + sw_off, arch_y + hy, hch, frost if hy == 1 else twig)


func _draw_frosted_reed(rd: Dictionary, origin_cx: int, origin_cy: int, wind: float, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Roseaux givrés (|, /, i, ') oscillant lentement
	var pos: Vector2 = rd["pos"] as Vector2
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var h: int = rd["h"] as int
	var phase: float = rd["phase"] as float
	var tip_type: int = rd["tip_type"] as int

	var sway_f: float = sin(_sim_time * 1.15 + phase) + wind * 0.45
	var bend: int = 1 if sway_f > 0.52 else (-1 if sway_f < -0.58 else 0)

	var w_gx: float = pos.x / _canvas.cell_w
	var w_gy: float = pos.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 18.0) ** 2 + ((w_gy - p_gy) / 10.0) ** 2) * 1.4) * t_flick, 0.0, 0.80)

	var stalk: Color = Color(0.24, 0.34, 0.42, 1.0).lerp(Color(0.84, 0.58, 0.28, 1.0), warm)
	var tip_col: Color = Color(0.56, 0.72, 0.84, 1.0).lerp(Color(1.0, 0.82, 0.48, 1.0), warm)

	for dy: int in range(0, h):
		var py: int = base_y - dy
		if dy == h - 1:
			var tip_ch: String = "i" if tip_type == 0 else ("'" if tip_type == 1 else "/")
			_canvas.put_str_char(cx + bend, py, tip_ch, tip_col)
		else:
			var ch: String = "/" if (bend > 0 and dy >= h - 2) else ("|" if bend == 0 else "\\")
			_canvas.put_str_char(cx + (bend if dy >= h - 2 else 0), py, ch, stalk)


func _draw_rock(rock: Dictionary, origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var pos: Vector2 = rock["pos"] as Vector2
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	var w_gx: float = pos.x / _canvas.cell_w
	var w_gy: float = pos.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 20.0) ** 2 + ((w_gy - p_gy) / 10.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)

	var lines: PackedStringArray = PackedStringArray(["  _.-~-._  ", " /##:::##\\ ", "`---------'"]) if (rock["kind"] as int) == 0 else PackedStringArray([" .-~-. ", " /:::\\ "])
	var frost_c: Color = Color(0.60, 0.74, 0.88, 1.0).lerp(Color(1.0, 0.78, 0.46, 1.0), warm)
	var stone_c: Color = Color(0.22, 0.29, 0.40, 1.0).lerp(Color(0.84, 0.50, 0.24, 1.0), warm)
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		var x0: int = cx - line.length() / 2
		var py: int = base_y - (lines.size() - 1 - ry)
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(x0 + rx, py, ch, frost_c if ry == 0 else stone_c)


func _draw_lantern_post(lantern_pos: Vector2, origin_cx: int, origin_cy: int, wind: float, l_flick: float) -> void:
	var lx: int = int(round(lantern_pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(lantern_pos.y / _canvas.cell_h)) - origin_cy
	var sway: int = int(round(sin(_sim_time * 1.1) * 0.45 + clampf(wind * 0.1, -0.35, 0.35)))

	var post_col: Color = Color(0.40, 0.32, 0.26, 1.0)
	var frost_cap: Color = Color(0.76, 0.86, 0.96, 1.0)
	var iron_col: Color = Color(0.32, 0.36, 0.44, 1.0)
	var amber_core: Color = Color(1.12, 0.80, 0.32, 1.0).lerp(Color(1.38, 1.08, 0.56, 1.0), l_flick)
	var amber_frame: Color = Color(0.64, 0.36, 0.14, 1.0).lerp(Color(0.90, 0.60, 0.24, 1.0), l_flick)

	var post_rows: Array = [
		[-6, 0, "_", frost_cap], [-6, 1, "_", frost_cap], [-6, 2, "_", frost_cap],
		[-5, 0, "|", post_col], [-5, 1, "-", iron_col], [-5, 2, "+", iron_col],
		[-4, 0, "|", post_col], [-3, 0, "|", post_col], [-2, 0, "|", post_col],
		[-1, 0, "|", post_col],
		[0, -1, "_", frost_cap], [0, 0, "|", post_col], [0, 1, "_", frost_cap]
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


func _draw_beaver_lodge_exterior(origin_cx: int, origin_cy: int, l_flick: float) -> void:
	# Dôme de branches givrées et de pierres sur la berge avec lueur chaude ocre
	var cx: int = int(round(LODGE_WORLD_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(LODGE_WORLD_POS.y / _canvas.cell_h)) - origin_cy

	var art: PackedStringArray = PackedStringArray([
		"        _..-~*~-~.._        ",
		"     .-'\\=/~*~~*~\\=/'-.     ",
		"   ./=/\\==/------\\==/\\=\\.   ",
		"  /O==\\==/  .--.  \\==/==O\\  ",
		" /##/==\\/  /*&&*\\  \\/==\\##\\ ",
		"|O#/===/| |*#&&#*| |\\===\\#O|",
		"|##\\===/|  ~*&&*~  |\\===/##|",
		"\\OO/===/___~~~~~~___\\===\\OO/"
	])
	var mask: PackedStringArray = PackedStringArray([
		"        SSSSSSSSSSSS        ",
		"     SSSRRRSSSSSSRRRSSS     ",
		"   SRRRRRRRRRRRRRRRRRRRRS   ",
		"  SRRRRRRR  RRRR  RRRRRRRS  ",
		" DRRRRRRR  FGGGGF  RRRRRRRD ",
		"DRRRRRRRR FGGGGGGF RRRRRRRRD",
		"DRRRRRRRR  FFGGFF  RRRRRRRRD",
		"DRRRRRRRRRRFFFFFFRRRRRRRRRRD"
	])

	var snow_col: Color = Color(0.76, 0.88, 0.98, 1.0).lerp(Color(0.98, 0.78, 0.48, 1.0), 0.22 * l_flick)
	var branch_col: Color = Color(0.46, 0.31, 0.19, 1.0).lerp(Color(0.84, 0.52, 0.24, 1.0), 0.34 * l_flick)
	var stone_col: Color = Color(0.26, 0.30, 0.38, 1.0).lerp(Color(0.64, 0.40, 0.22, 1.0), 0.25 * l_flick)
	var glow_outer: Color = Color(1.16, 0.56, 0.18, 1.0) * l_flick
	var glow_core: Color = Color(1.42, 0.94, 0.38, 1.0) * l_flick
	var glow_chars: PackedStringArray = PackedStringArray(["*", "&", "~", "#"])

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
				var gch: String = glow_chars[int(_sim_time * 6.5 + float(rx * 3 + ry * 5)) % glow_chars.size()]
				_canvas.put_str_char(px, py, gch, glow_core if mk == "G" else glow_outer)
			elif mk == "S":
				_canvas.put_str_char(px, py, ch, snow_col)
			elif mk == "R":
				_canvas.put_str_char(px, py, ch, branch_col)
			else:
				_canvas.put_str_char(px, py, ch, stone_col)


func _draw_lake_brazier(brazier_idx: int, origin_cx: int, origin_cy: int) -> void:
	# Brasero en pierre givré (ThermalTarget) avec symbole gravé discret sur son socle : ~, ^, ou o
	var b: ThermalTarget = _braziers[brazier_idx]
	var sym: String = str(BRAZIER_DEFS[brazier_idx]["symbol"])
	var cx: int = int(round(b.global_position.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(b.global_position.y / _canvas.cell_h)) - origin_cy

	var is_blue_fail: bool = b.is_melted and _brazier_fail_timer > 0.40
	var frost_col: Color = Color(0.58, 0.80, 0.98, 1.0)
	var thaw_col: Color = Color(0.92, 0.60, 0.26, 1.0)
	var fire_col: Color = Color(0.45, 0.92, 1.48, 1.0) if is_blue_fail else Color(1.42, 0.96, 0.36, 1.0)
	var flame_edge: Color = Color(0.24, 0.64, 1.15, 1.0) if is_blue_fail else thaw_col
	var stone_col: Color = Color(0.34, 0.40, 0.50, 1.0).lerp(Color(0.76, 0.50, 0.28, 1.0), b.melt_progress * (0.2 if is_blue_fail else 0.7))
	var crust_col: Color = frost_col.lerp(thaw_col, b.melt_progress)

	# Vasque & flamme ou givre
	if b.is_melted:
		var top_glyph: String = "^" if (int(_sim_time * 9.0 + float(brazier_idx)) % 2 == 0) else "*"
		_canvas.put_str_char(cx, base_y - 4, top_glyph, fire_col)
		_canvas.put_str_char(cx - 1, base_y - 3, "*", flame_edge)
		_canvas.put_str_char(cx, base_y - 3, "&", fire_col)
		_canvas.put_str_char(cx + 1, base_y - 3, "*", flame_edge)
	else:
		var frost_ch: String = "~" if b.melt_progress > 0.5 else "*"
		_canvas.put_str_char(cx - 1, base_y - 3, frost_ch, crust_col)
		_canvas.put_str_char(cx, base_y - 3, ":" if b.melt_progress > 0.35 else "#", crust_col)
		_canvas.put_str_char(cx + 1, base_y - 3, frost_ch, crust_col)

	# Coupe & socle en pierre gravé du symbole ( ~ ) / ( ^ ) / ( o ) bien lisible
	_canvas.put_str_char(cx - 2, base_y - 2, "\\", stone_col)
	_canvas.put_str_char(cx - 1, base_y - 2, "=", stone_col)
	_canvas.put_str_char(cx, base_y - 2, "=", stone_col)
	_canvas.put_str_char(cx + 1, base_y - 2, "=", stone_col)
	_canvas.put_str_char(cx + 2, base_y - 2, "/", stone_col)

	var sym_hi: Color = Color(0.76, 0.98, 1.18, 1.0).lerp(Color(1.36, 1.04, 0.50, 1.0), b.melt_progress) if not is_blue_fail else Color(0.45, 0.92, 1.38, 1.0)
	_canvas.put_str_char(cx - 2, base_y - 1, "(", stone_col)
	_canvas.clear_cell(cx - 1, base_y - 1)
	_canvas.put_str_char(cx, base_y - 1, sym, sym_hi)
	_canvas.clear_cell(cx + 1, base_y - 1)
	_canvas.put_str_char(cx + 2, base_y - 1, ")", stone_col)

	_canvas.put_str_char(cx - 2, base_y, "/", stone_col)
	_canvas.put_str_char(cx - 1, base_y, "_", stone_col)
	_canvas.put_str_char(cx, base_y, "_", stone_col)
	_canvas.put_str_char(cx + 1, base_y, "_", stone_col)
	_canvas.put_str_char(cx + 2, base_y, "\\", stone_col)


func _draw_frost_barrier(origin_cx: int, origin_cy: int) -> void:
	# Haute barrière de givre translucide bloquant le passage vers l'îlot central
	var bx: int = int(round(BARRIER_X / _canvas.cell_w)) - origin_cx
	var y_top: int = int(round(108.0 / _canvas.cell_h)) - origin_cy
	var y_bot: int = int(round(444.0 / _canvas.cell_h)) - origin_cy
	if bx < -4 or bx > _canvas.cols + 4:
		return

	var ice_edge: Color = Color(0.56, 0.82, 1.02, 1.0)
	var ice_core: Color = Color(0.28, 0.56, 0.84, 1.0)
	var ice_hi: Color = Color(0.86, 0.96, 1.18, 1.0)

	var crack_amt: float = _barrier_crack_t if _barrier_shattering else 0.0
	for gy: int in range(maxi(0, y_top), mini(_canvas.rows, y_bot)):
		var wy: int = origin_cy + gy
		for dx: int in range(-2, 3):
			var gx: int = bx + dx
			if gx < 0 or gx >= _canvas.cols:
				continue
			var h: int = ((wy * 37 + dx * 17) & 15)
			if crack_amt > 0.05 and float(h) / 16.0 < crack_amt * 1.15:
				continue
			var ch: String
			var col: Color
			if absi(dx) == 2:
				ch = "/" if ((wy + dx) & 1) == 0 else "\\"
				col = ice_edge
			elif dx == 0:
				ch = "|" if crack_amt < 0.2 else ("/" if (wy & 1) == 0 else "\\")
				col = ice_hi if ((wy % 4) == 0) else ice_edge
			else:
				ch = "#" if (h < 7 and crack_amt < 0.35) else (":" if h < 12 else "*")
				col = ice_core.lerp(ice_hi, 0.25 + 0.15 * sin(_sim_time * 1.6 + float(wy) * 0.4))
			_canvas.put_str_char(gx, gy, ch, col)


func _draw_islet_stele(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Stèle rongée par le givre sur l'îlot central
	var cx: int = int(round(STELE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(STELE_POS.y / _canvas.cell_h)) - origin_cy
	var found: bool = GameState.has_clue(ISLET_STELE_CLUE_ID)
	var w_gx: float = STELE_POS.x / _canvas.cell_w
	var w_gy: float = STELE_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 22.0) ** 2 + ((w_gy - p_gy) / 12.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)

	var stone: Color = Color(0.32, 0.40, 0.52, 1.0).lerp(Color(0.84, 0.58, 0.32, 1.0), warm)
	var frost: Color = Color(0.72, 0.86, 1.0, 1.0).lerp(Color(1.0, 0.84, 0.54, 1.0), warm * 0.6)
	var rune_pulse: float = 0.85 if found else (0.95 + 0.15 * sin(_sim_time * 2.4))
	var rune: Color = Color(0.42, 0.88, 0.90, 1.0) * rune_pulse

	var lines: PackedStringArray = PackedStringArray([
		"  .-~*-.  ",
		" /  ::  \\ ",
		" | ~^o  | ",
		" | :..: | ",
		" |  ::  | ",
		"/________\\"
	])
	var x0: int = cx - 5
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 1 and ry <= 4 and rx >= 2 and rx <= 7:
					_canvas.clear_cell(px, py)
				continue
			var col: Color = frost if ry == 0 else (rune if (ry == 2 and (ch == "~" or ch == "^" or ch == "o")) else stone)
			_canvas.put_str_char(px, py, ch, col)


func _draw_caves_archway(origin_cx: int, origin_cy: int) -> void:
	# Arche en pierre descendant sous terre vers le futur Biome 4 (Les Grottes de Cristal)
	var cx: int = int(round(CAVES_ARCH_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(CAVES_ARCH_POS.y / _canvas.cell_h)) - origin_cy
	var pulse: float = 0.85 + 0.15 * sin(_sim_time * 2.0)

	var stone_lo: Color = Color(0.24, 0.30, 0.40, 1.0)
	var stone_hi: Color = Color(0.46, 0.56, 0.70, 1.0)
	var frost_col: Color = Color(0.72, 0.86, 0.98, 1.0)
	var crystal_lo: Color = Color(0.14, 0.56, 0.62, 1.0) * pulse
	var crystal_hi: Color = Color(0.36, 0.96, 0.90, 1.0) * pulse

	var art: PackedStringArray = PackedStringArray([
		"      _.-~*~-._      ",
		"   .-'#########`-.   ",
		"  /###/.-----.\\###\\  ",
		" /###/   .*.   \\###\\ ",
		"|###|  =======  |###|",
		"|###|   =====   |###|",
		"|###|  * === *  |###|",
		"|###|    ===    |###|",
		"|___|   .:::.   |___|"
	])
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1

	for ry: int in range(sh):
		var line: String = art[ry]
		var py: int = y0 + ry
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			if ch == " ":
				if ry >= 2 and rx >= 5 and rx <= sw - 6:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry == 0:
				col = frost_col
			elif ch == "*":
				col = crystal_hi
			elif ch == "=" or (ry >= 7 and (ch == ":" or ch == ".")):
				col = crystal_lo
			elif ch == "#":
				col = stone_lo
			else:
				col = stone_hi
			_canvas.put_str_char(px, py, ch, col)


func _draw_pier_echo_with_suitcase(world_tl: Vector2) -> void:
	if _pier_echo == null:
		return
	_pier_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
	# Petite valise d'attente discrète à côté de la silhouette tant que l'écho est visible
	if _pier_echo._alpha > 0.08:
		var a: float = _pier_echo._alpha
		var sx: float = (PIER_ECHO_POS.x + 36.0) - world_tl.x
		var sy: float = (PIER_ECHO_POS.y - 22.0) - world_tl.y
		var col: Color = _canvas.get_effective_bg_color().lerp(Color(0.62, 0.80, 0.98, 1.0), a)
		var cw: float = _canvas.cell_w
		var ch_h: float = _canvas.cell_h
		_canvas.put_floating_str_char(sx, sy, ".", col, true, false)
		_canvas.put_floating_str_char(sx + cw, sy, "-", col, true, false)
		_canvas.put_floating_str_char(sx + cw * 2.0, sy, ".", col, true, false)
		_canvas.put_floating_str_char(sx, sy + ch_h, "[", col, true, false)
		_canvas.put_floating_str_char(sx + cw, sy + ch_h, "=", col, true, false)
		_canvas.put_floating_str_char(sx + cw * 2.0, sy + ch_h, "]", col, true, false)


func _draw_intro_owl(world_tl: Vector2) -> void:
	var f_idx: int = int(_owl_age * 4.5) % 3
	var art: PackedStringArray = WinterfallSprites.get_owl_frame(f_idx)
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var fade_in: float = clampf(_owl_age / 0.8, 0.0, 1.0)
	var fade_out: float = clampf((_owl_life - _owl_age) / 1.1, 0.0, 1.0)
	var alpha: float = minf(fade_in, fade_out) * 0.85
	if alpha <= 0.02:
		return
	var col: Color = _canvas.get_effective_bg_color().lerp(Color(0.76, 0.86, 0.98, 1.0), alpha)
	var x0: float = (_owl_pos.x - world_tl.x) - float(art[0].length()) * cw * 0.5
	var y0: float = (_owl_pos.y - world_tl.y) - float(art.size()) * ch_h * 0.5
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch != " ":
				_canvas.put_floating_str_char(x0 + float(rx) * cw, y0 + float(ry) * ch_h, ch, col, false, false)


func _draw_player_walker(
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

	var flame_pair: Array = WinterfallSprites.TORCH_FLAME_GLYPHS[int(_sim_time * 11.0) % WinterfallSprites.TORCH_FLAME_GLYPHS.size()] as Array
	var tdir: float = 1.0 if _player.facing_right else -1.0
	var p_gx: float = p_pos.x / cw

	var night_back_shadow: Color = Color(0.095, 0.145, 0.240, 1.0)
	var torch_amber: Color = Color(1.0, 0.718, 0.012, 1.0)
	var torch_orange: Color = Color(0.984, 0.522, 0.0, 1.0)

	# Halo propre de 1 cellule vide autour du voyageur (passe confort visuel)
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
				var ft: float = clampf(0.45 + 0.55 * (t_flick - 0.65) / 0.55, 0.0, 1.0)
				col = torch_orange.lerp(torch_amber, ft) * 1.38
				if ry == 1:
					col = col.lerp(Color(1.45, 1.32, 0.82, 1.0), 0.35)
				_canvas.put_floating_str_char(px, py, ch, col, true, false)
				continue
			elif zone == "K":
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.52, 1.0), 0.28 * t_flick)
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
					col = base_col.lerp(night_back_shadow, clampf((0.42 - facing_torch) * 0.55, 0.0, 0.22))
				if p_pos.distance_to(LODGE_WORLD_POS) < 220.0:
					col = col.lerp(Color(0.95, 0.58, 0.22, 1.0), 0.20 * l_flick)
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_mist_and_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw * 2.0
	var max_y: float = vp_size.y + ch_h

	# Nappes de brume basse très calmes
	for mw: Dictionary in _mist_wisps:
		var sx0: float = (mw["x"] as float) - world_tl.x
		var sy: float = (mw["y"] as float) - world_tl.y
		if sx0 < -cw * 12.0 or sx0 > max_x or sy < -ch_h or sy > max_y:
			continue
		var wlen: int = mw["len"] as int
		var alpha: float = 0.22 + 0.14 * sin(_sim_time * 0.55 + (mw["phase"] as float))
		var col: Color = Color(0.28, 0.44, 0.62, alpha)
		for k: int in range(wlen):
			if (k % 2) == 1:
				continue
			var code: int = 126 if (k % 4 == 0) else 45 # ~ ou -
			_canvas.put_floating_char(sx0 + float(k) * cw, sy, code, col, false, false)

	# Braises de la hutte des castors
	for e: Dictionary in _lodge_embers:
		var sx: float = (e["x"] as float) - world_tl.x
		var sy: float = (e["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((e["age"] as float) / (e["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.32, 0.86, 0.34, 1.0).lerp(Color(0.54, 0.24, 0.10, 0.25), frac)
		_canvas.put_floating_char(sx, sy, e["code"] as int, col, false, false)

	# Lueurs cristallines de l'arche souterraine
	for cm: Dictionary in _cave_motes:
		var sx: float = (cm["x"] as float) - world_tl.x
		var sy: float = (cm["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((cm["age"] as float) / (cm["life"] as float), 0.0, 1.0)
		var col: Color = Color(0.32, 0.94, 0.90, 0.88).lerp(Color(0.10, 0.32, 0.44, 0.0), frac)
		_canvas.put_floating_char(sx, sy, cm["code"] as int, col, false, false)

	# Particules FX (braseros, fumée grise d'extinction, éclats de barrière)
	for fp: Dictionary in _fx_particles:
		var sx: float = (fp["x"] as float) - world_tl.x
		var sy: float = (fp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((fp["age"] as float) / (fp["life"] as float), 0.0, 1.0)
		var kind: String = str(fp["kind"])
		var col: Color
		match kind:
			"smoke":
				col = Color(0.56, 0.62, 0.70, 0.86).lerp(Color(0.24, 0.28, 0.34, 0.0), frac)
			"shard":
				col = Color(0.78, 0.94, 1.15, 0.96).lerp(Color(0.22, 0.44, 0.66, 0.0), frac)
			"thaw":
				col = Color(0.66, 0.86, 1.0, 0.90).lerp(Color(0.95, 0.68, 0.34, 0.15), frac)
			_:
				col = Color(1.40, 0.96, 0.36, 1.0).lerp(Color(0.68, 0.26, 0.08, 0.15), frac)
		_canvas.put_floating_char(sx, sy, fp["code"] as int, col, false, false)

	# Étincelles de torche
	for sp: Dictionary in _torch_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.42, 1.04, 0.36, 1.0).lerp(Color(0.66, 0.26, 0.08, 0.2), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	# Buée froide
	for bp: Dictionary in _breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.35 else (126 if frac < 0.72 else 46)
		var col: Color = Color(0.72, 0.84, 0.96, 0.88).lerp(Color(0.18, 0.28, 0.44, 0.0), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)


func _draw_snowflakes(vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var w_cfg: Dictionary = _biome["weather"] as Dictionary
	var c0: Color = w_cfg["c0"] as Color
	var c1: Color = w_cfg["c1"] as Color
	var c2: Color = w_cfg["c2"] as Color
	var max_x: float = vp_size.x + cw
	var max_y: float = vp_size.y + ch_h
	var base_count: float = float(w_cfg.get("count", 82))
	var draw_count: int = mini(_flakes.size(), int(round(base_count * GameState.get_weather_density_multiplier())))
	for i: int in range(draw_count):
		var fl: Dictionary = _flakes[i]
		var sx: float = (fl["x"] as float) * cw
		var sy: float = (fl["y"] as float) * ch_h
		if sx > max_x or sy > max_y:
			continue
		var l_idx: int = fl["layer"] as int
		var col: Color = c0 if l_idx == 0 else (c1 if l_idx == 1 else c2)
		_canvas.put_floating_char(sx, sy, fl["code"] as int, col, false, false)


func _clamp_camera_target(target: Vector2) -> Vector2:
	if _camera == null:
		return target
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var half_w: float = vp_size.x * 0.5
	var half_h: float = vp_size.y * 0.5
	return Vector2(
		clampf(target.x, float(_camera.limit_left) + half_w, float(_camera.limit_right) - half_w),
		clampf(target.y, float(_camera.limit_top) + half_h, float(_camera.limit_bottom) - half_h)
	)
