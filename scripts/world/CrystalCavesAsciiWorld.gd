extends Node2D

## Biome 4 : Les Grottes de Cristal & Galerie en Pure-ASCII TrueColor (moteur AsciiGridCanvas natif, zéro HUD).
## Rupture visuelle totale : zéro ciel, zéro neige, voûte rocheuse organique + stalactites (~34% écran),
## pierre humide sombre (densité 15-20% 100% déterministe), rails de mine rouillés, cristaux bioluminescents
## (turquoise/émeraude/ambre), gouttes d'eau + ondes dans les flaques, spores lumineuses,
## cinématique d'arrivée, Écho près de la cascade, alcôve vers la Niche des Hermines,
## et énigme silencieuse des 3 cristaux harmoniques (I=EMERAUDE, II=AMBRE, III=CYAN) ouvrant la grille Est.

const DEFAULT_SPAWN: Vector2 = Vector2(-1815.0, 255.0)
const HORIZON_WORLD_Y: float = 30.0

const PLAYABLE_MIN: Vector2 = Vector2(-2040.0, 114.0)
const PLAYABLE_MAX: Vector2 = Vector2(2040.0, 420.0)
const WORLD_MIN: Vector2 = Vector2(-2240.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2240.0, 560.0)

const WEST_STAIRS_POS: Vector2 = Vector2(-1930.0, 224.0)
const CART_POS: Vector2 = Vector2(-1430.0, 294.0)
const CLUE_I_POS: Vector2 = Vector2(-1285.0, 146.0)

const WATERFALL_POS: Vector2 = Vector2(-185.0, 132.0)
const CLUE_III_POS: Vector2 = Vector2(-36.0, 152.0)
const CAVE_ECHO_POS: Vector2 = Vector2(-108.0, 258.0)

const ERMINE_ALCOVE_POS: Vector2 = Vector2(360.0, 134.0)

const GATE_STELE_POS: Vector2 = Vector2(1535.0, 198.0)
const EAST_GATE_X: float = 1715.0
const EAST_GATE_POS: Vector2 = Vector2(1715.0, 250.0)
const NORTH_STAIRS_POS: Vector2 = Vector2(1920.0, 226.0)

const INTRO_CINEMATIC_FLAG: String = "seen_caves_intro"
const CAVE_ECHO_FLAG: String = "seen_cave_echo"
const CRYSTALS_SOLVED_FLAG: String = "cave_crystals_solved"

const CART_CLUE_ID: String = "cave_cart_note"
const GATE_STELE_CLUE_ID: String = "cave_gate_stele"

const COL_TURQUOISE: Color = Color(0.180, 0.902, 0.839, 1.0) # #2ee6d6
const COL_CYAN: Color = Color(0.220, 0.741, 0.973, 1.0)      # #38bdf8
const COL_EMERALD: Color = Color(0.204, 0.827, 0.600, 1.0)   # #34d399
const COL_AMBER: Color = Color(0.961, 0.620, 0.043, 1.0)     # #f59e0b

const RELAY_DEFS: Array[Dictionary] = [
	{
		"name": "CrystalRelayI",
		"pos": Vector2(-880.0, 214.0),
		"roman": "I",
		"flag": "cave_crystal_0",
		"initial": CrystalRelay.CrystalState.CYAN,
		"solution": CrystalRelay.CrystalState.EMERALD
	},
	{
		"name": "CrystalRelayII",
		"pos": Vector2(640.0, 224.0),
		"roman": "II",
		"flag": "cave_crystal_1",
		"initial": CrystalRelay.CrystalState.CYAN,
		"solution": CrystalRelay.CrystalState.AMBER
	},
	{
		"name": "CrystalRelayIII",
		"pos": Vector2(1180.0, 218.0),
		"roman": "III",
		"flag": "cave_crystal_2",
		"initial": CrystalRelay.CrystalState.AMBER,
		"solution": CrystalRelay.CrystalState.CYAN
	}
]

const PUDDLE_DEFS: Array[Dictionary] = [
	{"pos": Vector2(-1240.0, 344.0), "rx": 122.0, "ry": 36.0, "tint": COL_TURQUOISE},
	{"pos": Vector2(-185.0, 198.0), "rx": 116.0, "ry": 44.0, "tint": COL_CYAN},
	{"pos": Vector2(210.0, 356.0), "rx": 106.0, "ry": 32.0, "tint": COL_EMERALD},
	{"pos": Vector2(960.0, 354.0), "rx": 114.0, "ry": 34.0, "tint": COL_TURQUOISE}
]

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _biome: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0

var _pillars: Array[Dictionary] = []
var _crystal_clusters: Array[Dictionary] = []
var _spores: Array[Dictionary] = []
var _water_drops: Array[Dictionary] = []
var _ripples: Array[Dictionary] = []
var _alcove_steam: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _fx_particles: Array[Dictionary] = []

var _relays: Array[CrystalRelay] = []
var _cave_echo: EchoSilhouette = null
var _echo_step_progress: float = 0.0

var _gate_open: bool = false
var _gate_shattering: bool = false
var _gate_crack_t: float = 0.0
var _gate_glow_boost: float = 0.0
var _gate_collider: StaticBody2D = null
var _gate_passage: LockablePassage = null

var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _thought_overlay: ThoughtOverlay = null
var _sfx_player: AudioStreamPlayer = null

# Cache statique précalculé du sol rocheux sombre, des flaques et des rails rouillés (100% déterministe)
var _ground_cache_min_x: int = 0
var _ground_cache_min_y: int = 0
var _ground_cache_w: int = 0
var _ground_cache_h: int = 0
var _ground_cache_cell_w: float = 0.0
var _ground_cache_cell_h: float = 0.0
var _ground_chars: PackedInt32Array = PackedInt32Array()
var _ground_colors: PackedColorArray = PackedColorArray()
var _ground_kind: PackedByteArray = PackedByteArray() # 0 = roche, 1 = rail, 2 = flaque


func _ready() -> void:
	GameState.set_current_zone("crystal_caves")
	GameState.set_flag("lake_caves_open", true)
	_rng.randomize()

	var spawn_pos: Vector2 = GameState.consume_pending_spawn(DEFAULT_SPAWN)
	_player.teleport_to(spawn_pos)
	_player.footprints_enabled = false

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -230
		_camera.limit_bottom = 510
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("crystal_caves")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "CavesSfxPlayer"
	add_child(_sfx_player)

	_gate_open = GameState.has_flag(CRYSTALS_SOLVED_FLAG)

	_rebuild_ground_cache()
	_populate_world()
	_init_particles()
	_create_portals_puzzles_and_colliders()
	_create_perimeter_walls()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")

	if not GameState.has_flag(INTRO_CINEMATIC_FLAG):
		call_deferred("_play_caves_intro_cinematic")


func _exit_tree() -> void:
	if _sfx_player != null:
		_sfx_player.stop()
		_sfx_player.stream = null


func _play_caves_intro_cinematic() -> void:
	await get_tree().create_timer(0.32).timeout
	if not is_inside_tree() or SceneManager.is_transitioning:
		return

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var pan_target: Vector2 = _clamp_camera_target(Vector2(-1240.0, 145.0))
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": pan_target, "duration": 2.1},
		{"type": "caption", "text": "« Sous la glace, la montagne respire encore d'une lueur qui ne doit rien au soleil. »", "duration": 2.4},
		{"type": "pan", "target": start_cam, "duration": 1.35}
	]
	CinematicManager.play_sequence("crystal_caves_intro", start_cam, steps, INTRO_CINEMATIC_FLAG)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_update_gate_shatter(dt)
	_update_echo(dt)
	_update_particles(dt)
	_update_contextual_thoughts()
	_render_frame()
	_canvas.present()


func _rail_y_at(world_x: float) -> float:
	# Anciens rails de mine suivant une courbe calme du wagonnet à l'Ouest jusqu'à la grille Est
	return 296.0 + sin(world_x * 0.0014 + 0.5) * 14.0 + cos(world_x * 0.0031) * 5.0


func _puddle_index_at(world_x: float, world_y: float) -> int:
	for i: int in range(PUDDLE_DEFS.size()):
		var pd: Dictionary = PUDDLE_DEFS[i]
		var pc: Vector2 = pd["pos"] as Vector2
		var rx: float = pd["rx"] as float
		var ry: float = pd["ry"] as float
		var dx: float = (world_x - pc.x) / rx
		var dy: float = (world_y - pc.y) / ry
		if dx * dx + dy * dy <= 1.0:
			return i
	return -1


func _rebuild_ground_cache() -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	_ground_cache_cell_w = cw
	_ground_cache_cell_h = ch_h

	var pad_x: float = 240.0
	_ground_cache_min_x = int(floor((WORLD_MIN.x - pad_x) / cw))
	_ground_cache_min_y = int(floor(HORIZON_WORLD_Y / ch_h))
	var max_x: int = int(ceil((WORLD_MAX.x + pad_x) / cw))
	var max_y: int = int(ceil((WORLD_MAX.y + 160.0) / ch_h))
	_ground_cache_w = max_x - _ground_cache_min_x + 1
	_ground_cache_h = max_y - _ground_cache_min_y + 1

	var total: int = _ground_cache_w * _ground_cache_h
	_ground_chars.resize(total)
	_ground_colors.resize(total)
	_ground_kind.resize(total)

	# Pierre humide très sombre (#050a14 -> #121e30), densité max 15-20%, 100% déterministe par (wx, wy)
	var stone_lo: Color = Color(0.035, 0.058, 0.105, 1.0) # très proche #050a14 tout en restant lisible
	var stone_hi: Color = Color(0.071, 0.118, 0.188, 1.0) # #121e30
	var stone_wall: Color = Color(0.055, 0.088, 0.148, 1.0)
	var rail_iron: Color = Color(0.220, 0.155, 0.125, 1.0) # fer rouillé discret
	var rail_tie: Color = Color(0.145, 0.105, 0.088, 1.0)  # traverses sombres
	var puddle_col: Color = Color(0.055, 0.115, 0.185, 1.0)
	var puddle_rim: Color = Color(0.088, 0.158, 0.235, 1.0)

	var idx: int = 0
	for gy: int in range(_ground_cache_h):
		var wy: int = _ground_cache_min_y + gy
		var world_y: float = float(wy) * ch_h
		for gx: int in range(_ground_cache_w):
			var wx: int = _ground_cache_min_x + gx
			var world_x: float = float(wx) * cw
			var hval: int = ((wx * 73856093) ^ (wy * 19349663)) & 255

			var code: int = 32
			var col: Color = stone_lo
			var kind: int = 0

			# Paroi rocheuse nord le long de la galerie (entre horizon et sol jouable)
			if world_y < 118.0:
				var wall_band: float = clampf((world_y - HORIZON_WORLD_Y) / 88.0, 0.0, 1.0)
				if world_y >= 104.0 and world_y <= 116.0:
					# Ligne de pied de paroi calme
					if (hval & 3) != 0:
						code = 95 if ((wx + wy) & 1) == 0 else 45 # _ ou -
						col = stone_hi
				elif hval < 62:
					code = 58 if hval < 24 else (47 if hval < 40 else 92) # : / \
					col = stone_lo.lerp(stone_wall, wall_band * 0.85)
				elif hval < 74:
					code = 46 # .
					col = stone_hi
			else:
				# 1. Flaques sombres et calmes
				var p_idx: int = _puddle_index_at(world_x, world_y)
				if p_idx >= 0:
					kind = 2
					var pd: Dictionary = PUDDLE_DEFS[p_idx]
					var pc: Vector2 = pd["pos"] as Vector2
					var rx: float = pd["rx"] as float
					var ry: float = pd["ry"] as float
					var r2: float = ((world_x - pc.x) / rx) ** 2 + ((world_y - pc.y) / ry) ** 2
					if r2 > 0.78:
						if (hval & 3) != 0:
							code = 95 if ((wx + wy) & 1) == 0 else 46
							col = puddle_rim
					elif hval < 28:
						code = 45 if hval < 18 else 46 # - ou . calme sur eau sombre
						col = puddle_col
				else:
					# 2. Anciens rails de mine rouillés (=== / --- discrets guidant le regard de -1500 à +1700)
					var on_rail_x: bool = world_x >= -1510.0 and world_x <= 1705.0
					if on_rail_x:
						var ry_c: float = _rail_y_at(world_x)
						var dy_rail: float = world_y - ry_c
						var is_rail_a: bool = absf(dy_rail + 11.0) <= ch_h * 0.52
						var is_rail_b: bool = absf(dy_rail - 11.0) <= ch_h * 0.52
						var is_between: bool = absf(dy_rail) < 10.0
						# Quelques coupures naturelles d'usure sur les vieux rails
						var broken_gap: bool = (absf(world_x - (-1430.0)) < 58.0) or ((absf(world_x - 320.0) < 34.0))
						if not broken_gap and (is_rail_a or is_rail_b):
							kind = 1
							code = 61 if ((wx % 3) != 0) else 45 # = ou -
							col = rail_iron
						elif not broken_gap and is_between and (posmod(wx, 5) == 0):
							kind = 1
							code = 124 # | traverse discrète
							col = rail_tie

					# 3. Sol de galerie pierre humide calme : densité max 15-20% (rares . , _)
					if kind == 0:
						if hval < 24:
							code = 46 # .
							col = stone_lo.lerp(stone_hi, float(hval) / 24.0)
						elif hval < 36:
							code = 44 # ,
							col = stone_lo.lerp(stone_hi, 0.55)
						elif hval < 44:
							code = 95 # _
							col = stone_hi

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			_ground_kind[idx] = kind
			idx += 1


func _populate_world() -> void:
	# 1. Piliers rocheux & étais de mine discrets (encadrent la profondeur sans gêner le passage)
	var pillar_spots: Array[Vector2] = [
		Vector2(-1680.0, 128.0), Vector2(-1080.0, 126.0), Vector2(-560.0, 128.0),
		Vector2(145.0, 128.0), Vector2(880.0, 126.0), Vector2(1400.0, 128.0),
		Vector2(-1620.0, 408.0), Vector2(-680.0, 412.0), Vector2(460.0, 410.0), Vector2(1320.0, 408.0)
	]
	for i: int in range(pillar_spots.size()):
		var p: Vector2 = pillar_spots[i]
		_pillars.append({"pos": p, "tall": p.y < 200.0, "seed": i})
		if p.y < 200.0:
			_add_circle_collider(p + Vector2(0.0, 4.0), 14.0)

	# 2. Amas de cristaux bioluminescents (turquoise #2ee6d6, émeraude #34d399, ambre pâle #f59e0b)
	# Inclut les 2 indices naturels silencieux : Veine Émeraude + 'I' (Ouest) et Spire Cyan + 'III' (Cascade)
	_crystal_clusters = [
		{"pos": Vector2(-1765.0, 148.0), "color": COL_TURQUOISE, "kind": "turquoise", "clue_roman": "", "radius": 24.0},
		{"pos": CLUE_I_POS, "color": COL_EMERALD, "kind": "emerald", "clue_roman": "I", "radius": 28.0},
		{"pos": Vector2(-1205.0, 384.0), "color": COL_TURQUOISE, "kind": "turquoise", "clue_roman": "", "radius": 24.0},
		{"pos": Vector2(-645.0, 148.0), "color": COL_TURQUOISE, "kind": "turquoise", "clue_roman": "", "radius": 22.0},
		{"pos": CLUE_III_POS, "color": COL_CYAN, "kind": "cyan", "clue_roman": "III", "radius": 28.0},
		{"pos": Vector2(175.0, 392.0), "color": COL_EMERALD, "kind": "emerald", "clue_roman": "", "radius": 22.0},
		{"pos": Vector2(495.0, 148.0), "color": COL_AMBER, "kind": "amber", "clue_roman": "", "radius": 20.0},
		{"pos": Vector2(930.0, 148.0), "color": COL_TURQUOISE, "kind": "turquoise", "clue_roman": "", "radius": 24.0},
		{"pos": Vector2(1025.0, 390.0), "color": COL_TURQUOISE, "kind": "turquoise", "clue_roman": "", "radius": 22.0},
		{"pos": Vector2(1465.0, 388.0), "color": COL_AMBER, "kind": "amber", "clue_roman": "", "radius": 20.0}
	]


func _init_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4092342

	# 1. Rares spores bioluminescentes flottant très lentement (zéro neige)
	var spore_codes: PackedInt32Array = PackedInt32Array([46, 46, 39, 42])
	for i: int in range(64):
		var col_idx: int = i % 3
		_spores.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(4.0, 66.0),
			"vx": rng.randf_range(-0.35, 0.35),
			"vy": rng.randf_range(-0.42, 0.28),
			"phase": rng.randf_range(0.0, TAU),
			"col_idx": col_idx,
			"code": spore_codes[rng.randi_range(0, spore_codes.size() - 1)]
		})

	# 2. Rares gouttes d'eau lentes tombant des stalactites vers les flaques sombres
	for i: int in range(PUDDLE_DEFS.size()):
		var pd: Dictionary = PUDDLE_DEFS[i]
		var pc: Vector2 = pd["pos"] as Vector2
		for k: int in range(2):
			_water_drops.append({
				"puddle_idx": i,
				"x": pc.x + rng.randf_range(-(pd["rx"] as float) * 0.55, (pd["rx"] as float) * 0.55),
				"y": rng.randf_range(-60.0, pc.y - 20.0),
				"target_y": pc.y + rng.randf_range(-(pd["ry"] as float) * 0.45, (pd["ry"] as float) * 0.45),
				"vy": rng.randf_range(120.0, 165.0),
				"wait": rng.randf_range(0.4, 3.8),
				"tint": pd["tint"] as Color
			})

	# 3. Volutes de vapeur tiède devant l'alcôve de la Niche des Hermines
	for i: int in range(12):
		_alcove_steam.append(_make_alcove_steam(rng, true))


func _make_alcove_steam(rng: RandomNumberGenerator, random_age: bool) -> Dictionary:
	var life: float = rng.randf_range(1.8, 3.4)
	var codes: PackedInt32Array = PackedInt32Array([126, 46, 39, 126])
	return {
		"x": ERMINE_ALCOVE_POS.x + rng.randf_range(-24.0, 24.0),
		"y": ERMINE_ALCOVE_POS.y + rng.randf_range(-8.0, 12.0),
		"vx": rng.randf_range(-4.0, 4.0),
		"vy": -rng.randf_range(12.0, 22.0),
		"age": rng.randf_range(0.0, life) if random_age else 0.0,
		"life": life,
		"phase": rng.randf_range(0.0, TAU),
		"code": codes[rng.randi_range(0, codes.size() - 1)]
	}


func _create_portals_puzzles_and_colliders() -> void:
	# 1. Escalier de pierre Ouest remontant vers l'îlot du Lac Miroir (retour exact)
	_add_rect_collider(WEST_STAIRS_POS + Vector2(-42.0, 0.0), Vector2(46.0, 96.0))
	var west_portal: Portal = Portal.new()
	west_portal.name = "WestMirrorLakePortal"
	west_portal.position = WEST_STAIRS_POS + Vector2(30.0, 22.0)
	west_portal.prompt_text = "[E] Remonter"
	west_portal.prompt_offset = Vector2(0.0, -92.0)
	west_portal.warm_theme = false
	west_portal.interaction_radius = 74.0
	west_portal.target_scene = "res://scenes/MirrorLake.tscn"
	west_portal.target_zone = "mirror_lake"
	west_portal.use_saved_return_position = true
	west_portal.fallback_spawn_position = Vector2(1795.0, 290.0)
	west_portal.fade_duration = 0.55
	add_child(west_portal)

	# 2. Vieux wagonnet rouillé déraillé (cave_cart_note)
	_add_rect_collider(CART_POS + Vector2(0.0, -6.0), Vector2(98.0, 38.0))
	var cart_interact: Interactable = Interactable.new()
	cart_interact.name = "DerailCartNote"
	cart_interact.position = CART_POS + Vector2(0.0, 12.0)
	cart_interact.prompt_text = "[E]"
	cart_interact.prompt_offset = Vector2(0.0, -64.0)
	cart_interact.warm_theme = false
	cart_interact.interaction_radius = 70.0
	cart_interact.interacted.connect(_on_cart_note_interacted)
	add_child(cart_interact)

	# 3. Écho souterrain près de la cascade (flag seen_cave_echo)
	_cave_echo = EchoSilhouette.new()
	_cave_echo.name = "CaveWaterfallEcho"
	_cave_echo.position = CAVE_ECHO_POS
	_cave_echo.echo_id = "cave_waterfall_echo"
	_cave_echo.one_shot_flag = CAVE_ECHO_FLAG
	_cave_echo.facing_right = true
	_cave_echo.trigger_radius = 285.0
	_cave_echo.dissolve_radius = 120.0
	_cave_echo.echo_triggered.connect(_on_cave_echo_triggered)
	add_child(_cave_echo)

	# 4. Alcôve tiède menant à la Niche des Hermines ([E] Entrer)
	_add_rect_collider(ERMINE_ALCOVE_POS + Vector2(0.0, -24.0), Vector2(120.0, 38.0))
	var ermine_portal: Portal = Portal.new()
	ermine_portal.name = "ErmineHollowPortal"
	ermine_portal.position = ERMINE_ALCOVE_POS + Vector2(0.0, 24.0)
	ermine_portal.prompt_text = "[E] Entrer"
	ermine_portal.prompt_offset = Vector2(0.0, -96.0)
	ermine_portal.warm_theme = true
	ermine_portal.interaction_radius = 70.0
	ermine_portal.target_scene = "res://scenes/ErmineHollow.tscn"
	ermine_portal.target_zone = "ermine_hollow"
	ermine_portal.save_current_zone = "crystal_caves"
	ermine_portal.return_position = ERMINE_ALCOVE_POS + Vector2(0.0, 68.0)
	ermine_portal.fade_duration = 0.50
	add_child(ermine_portal)

	# 5. Les 3 cristaux harmoniques interactifs (CrystalRelay : I, II, III)
	for i: int in range(RELAY_DEFS.size()):
		var rd: Dictionary = RELAY_DEFS[i]
		var rpos: Vector2 = rd["pos"] as Vector2
		var relay: CrystalRelay = CrystalRelay.new()
		relay.name = str(rd["name"])
		relay.position = rpos
		relay.relay_index = i
		relay.roman_label = str(rd["roman"])
		relay.state_flag_id = str(rd["flag"])
		relay.solved_flag_id = CRYSTALS_SOLVED_FLAG
		relay.initial_state = int(rd["initial"])
		relay.prompt_text = "[E]"
		relay.prompt_offset = Vector2(0.0, -92.0)
		relay.warm_theme = false
		relay.interaction_radius = 68.0
		relay.state_changed.connect(_on_crystal_relay_changed)
		relay.harmonic_pinged.connect(_on_crystal_relay_pinged)
		add_child(relay)
		_relays.append(relay)
		_add_circle_collider(rpos + Vector2(0.0, -6.0), 18.0)

	# Si déjà résolu dans la sauvegarde, garantir la cohérence visuelle des 3 cristaux
	if _gate_open:
		for i: int in range(mini(_relays.size(), RELAY_DEFS.size())):
			_relays[i].current_state = int(RELAY_DEFS[i]["solution"])

	# 6. Linteau / Stèle devant la grille Est (cave_gate_stele)
	_add_circle_collider(GATE_STELE_POS, 16.0)
	var stele_interact: Interactable = Interactable.new()
	stele_interact.name = "CaveGateStele"
	stele_interact.position = GATE_STELE_POS + Vector2(0.0, 14.0)
	stele_interact.prompt_text = "[E]"
	stele_interact.prompt_offset = Vector2(0.0, -90.0)
	stele_interact.warm_theme = false
	stele_interact.interaction_radius = 68.0
	stele_interact.interacted.connect(_on_gate_stele_interacted)
	add_child(stele_interact)

	# 7. Grande grille/arche Est scellée par des veines de cristal (LockablePassage, flag cave_crystals_solved)
	_gate_collider = StaticBody2D.new()
	_gate_collider.name = "EastCrystalGateCollider"
	_gate_collider.collision_layer = 1
	_gate_collider.collision_mask = 0
	_gate_collider.position = Vector2(EAST_GATE_X, 266.0)
	var g_cs: CollisionShape2D = CollisionShape2D.new()
	var g_rect: RectangleShape2D = RectangleShape2D.new()
	g_rect.size = Vector2(36.0, 340.0)
	g_cs.shape = g_rect
	_gate_collider.add_child(g_cs)
	_colliders_root.add_child(_gate_collider)

	_gate_passage = LockablePassage.new()
	_gate_passage.name = "EastCrystalGatePassage"
	_gate_passage.position = Vector2(EAST_GATE_X - 30.0, 262.0)
	_gate_passage.prompt_text = "[E]"
	_gate_passage.prompt_offset = Vector2(18.0, -96.0)
	_gate_passage.warm_theme = false
	_gate_passage.interaction_radius = 78.0
	_gate_passage.required_flag = CRYSTALS_SOLVED_FLAG
	_gate_passage.locked_dialogue_id = "cave_gate_locked"
	add_child(_gate_passage)

	if _gate_open:
		_disable_gate_blocking()

	# 8. Escalier Est au-delà de la grille menant au Biome 5 (Le Bois Mort & Vieux Clocher)
	_add_rect_collider(NORTH_STAIRS_POS + Vector2(40.0, 0.0), Vector2(44.0, 98.0))
	var north_stairs: Portal = Portal.new()
	north_stairs.name = "NorthDeadWoodsPortal"
	north_stairs.position = NORTH_STAIRS_POS + Vector2(-24.0, 20.0)
	north_stairs.prompt_text = "[E] Remonter"
	north_stairs.prompt_offset = Vector2(0.0, -90.0)
	north_stairs.warm_theme = false
	north_stairs.interaction_radius = 74.0
	north_stairs.target_scene = "res://scenes/DeadWoods.tscn"
	north_stairs.target_zone = "dead_woods"
	north_stairs.save_current_zone = "crystal_caves"
	north_stairs.return_position = NORTH_STAIRS_POS + Vector2(-42.0, 22.0)
	north_stairs.fallback_spawn_position = Vector2(-1820.0, 240.0)
	north_stairs.fade_duration = 0.55
	add_child(north_stairs)


func _disable_gate_blocking() -> void:
	if _gate_collider != null:
		_gate_collider.collision_layer = 0
		for child: Node in _gate_collider.get_children():
			if child is CollisionShape2D:
				(child as CollisionShape2D).set_deferred("disabled", true)
	if _gate_passage != null:
		_gate_passage.monitoring = false
		_gate_passage.monitorable = false
		_gate_passage.visible = false
		_gate_passage.set_deferred("position", Vector2(-9999.0, -9999.0))


func _create_perimeter_walls() -> void:
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "CrystalCavesPerimeterWalls"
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
# ÉNIGME DES 3 CRISTAUX HARMONIQUES (I = EMERAUDE, II = AMBRE, III = CYAN)
# =============================================================================
func _on_crystal_relay_changed(relay_idx: int, _new_state: int) -> void:
	if relay_idx >= 0 and relay_idx < _relays.size():
		var relay: CrystalRelay = _relays[relay_idx]
		var tone_hz: float = relay.get_state_tone_hz()
		_play_crystal_tone(tone_hz, tone_hz * 1.015, 0.38, -16.0)
		_spawn_crystal_burst(relay.global_position + Vector2(0.0, -34.0), relay.get_state_color(), 12)

	if _gate_open:
		return

	# Vérifie si les 3 relais correspondent exactement à EMERAUDE / AMBRE / CYAN
	var all_match: bool = true
	for i: int in range(mini(_relays.size(), RELAY_DEFS.size())):
		if _relays[i].current_state != int(RELAY_DEFS[i]["solution"]):
			all_match = false
			break

	if all_match:
		GameState.set_flag(CRYSTALS_SOLVED_FLAG, true)
		_play_gate_open_cinematic()


func _on_crystal_relay_pinged(relay_idx: int, _state: int) -> void:
	if relay_idx >= 0 and relay_idx < _relays.size():
		var relay: CrystalRelay = _relays[relay_idx]
		var tone_hz: float = relay.get_state_tone_hz()
		_play_crystal_tone(tone_hz, tone_hz * 1.25, 0.42, -18.0)
		_spawn_crystal_burst(relay.global_position + Vector2(0.0, -34.0), relay.get_state_color(), 8)


func _play_gate_open_cinematic() -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var gate_cam: Vector2 = _clamp_camera_target(Vector2(EAST_GATE_X - 40.0, 210.0))
	# Micro-feedback caméra 2-3s sans texte : glisse vers la grille Est, veines s'illuminent puis se brisent
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": gate_cam, "duration": 0.72},
		{"type": "call", "callable": Callable(self, "_flare_gate_veins")},
		{"type": "wait", "duration": 0.48},
		{"type": "call", "callable": Callable(self, "_shatter_crystal_gate")},
		{"type": "wait", "duration": 0.82},
		{"type": "pan", "target": start_cam, "duration": 0.72}
	]
	CinematicManager.play_sequence("cave_crystal_gate_open", start_cam, steps, "")


func _flare_gate_veins() -> void:
	_gate_glow_boost = 1.0
	_play_crystal_chord(0.75, -13.0)


func _shatter_crystal_gate() -> void:
	_gate_shattering = true
	_gate_crack_t = 0.0
	_play_crystal_tone(784.0, 196.0, 0.72, -13.0)

	var shard_cols: Array[Color] = [COL_EMERALD, COL_AMBER, COL_CYAN, COL_TURQUOISE]
	var shard_codes: PackedInt32Array = PackedInt32Array([47, 92, 42, 60, 62, 46])
	for i: int in range(46):
		_fx_particles.append({
			"x": EAST_GATE_X + randf_range(-24.0, 24.0),
			"y": randf_range(122.0, 412.0),
			"vx": randf_range(-46.0, 52.0),
			"vy": randf_range(-38.0, 24.0),
			"age": 0.0,
			"life": randf_range(0.75, 1.55),
			"code": shard_codes[randi_range(0, shard_codes.size() - 1)],
			"color": shard_cols[i % shard_cols.size()],
			"gravity": 46.0
		})


func _update_gate_shatter(dt: float) -> void:
	if _gate_glow_boost > 0.0:
		_gate_glow_boost = maxf(0.0, _gate_glow_boost - dt * 0.9)
	if not _gate_shattering:
		return
	_gate_crack_t += dt / 0.72
	if _gate_crack_t >= 1.0:
		_gate_crack_t = 1.0
		_gate_shattering = false
		_gate_open = true
		_disable_gate_blocking()


func _spawn_crystal_burst(origin: Vector2, col: Color, count: int) -> void:
	var codes: PackedInt32Array = PackedInt32Array([42, 46, 39, 43])
	for i: int in range(count):
		var ang: float = randf_range(0.0, TAU)
		var spd: float = randf_range(14.0, 38.0)
		_fx_particles.append({
			"x": origin.x + randf_range(-10.0, 10.0),
			"y": origin.y + randf_range(-12.0, 12.0),
			"vx": cos(ang) * spd,
			"vy": sin(ang) * spd - 12.0,
			"age": 0.0,
			"life": randf_range(0.45, 0.95),
			"code": codes[randi_range(0, codes.size() - 1)],
			"color": col,
			"gravity": 8.0
		})


func _play_crystal_tone(freq_start: float, freq_end: float, duration: float, volume_db: float) -> void:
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
		var env: float = sin(minf(1.0, t * 14.0) * PI * 0.5) * pow(1.0 - t, 1.85)
		var sample_f: float = (sin(phase) * 0.58 + sin(phase * 2.0) * 0.24 + sin(phase * 3.01) * 0.10) * env * 0.34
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


func _play_crystal_chord(duration: float, volume_db: float) -> void:
	if _sfx_player == null or GameState.ambient_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var freqs: PackedFloat32Array = PackedFloat32Array([523.25, 659.25, 783.99])
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var sec: float = float(i) / float(sample_rate)
		var env: float = sin(minf(1.0, t * 12.0) * PI * 0.5) * pow(1.0 - t, 1.4)
		var s: float = 0.0
		for f: float in freqs:
			s += sin(TAU * f * sec)
		var sample_f: float = (s / 3.0) * env * 0.38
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
# INTERACTIONS & ÉCHO SOUTERRAIN
# =============================================================================
func _update_echo(dt: float) -> void:
	if _cave_echo == null or SceneManager.is_transitioning or GameState.is_cinematic_active:
		return
	_cave_echo.update_echo(dt, _player.global_position)
	if _cave_echo._state == "appearing":
		# Geste lent de la silhouette qui s'élève de quelques pas vers le nord en tenant sa lanterne de verre
		_echo_step_progress = minf(1.0, _echo_step_progress + dt * 0.28)
		_cave_echo.position = CAVE_ECHO_POS + Vector2(_echo_step_progress * 26.0, -_echo_step_progress * 32.0)


func _on_cave_echo_triggered(_echo_id: String) -> void:
	_echo_step_progress = 0.0
	if _thought_overlay != null:
		_thought_overlay.show_thought(
			"« ...si la flamme tient jusqu'au Col, demain ne viendra pas... »",
			4.8
		)


func _on_cart_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(CART_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(CART_CLUE_ID),
		GameState.get_dialogue_tag(CART_CLUE_ID, is_new)
	)


func _on_gate_stele_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(GATE_STELE_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(GATE_STELE_CLUE_ID),
		GameState.get_dialogue_tag(GATE_STELE_CLUE_ID, is_new)
	)


func _on_north_stairs_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("cave_north_stairs"), "")


func _update_contextual_thoughts() -> void:
	if _thought_overlay == null or SceneManager.is_transitioning or GameState.is_cinematic_active:
		return
	if _thought_overlay.is_showing():
		return

	var p_pos: Vector2 = _player.global_position
	if p_pos.distance_to(ERMINE_ALCOVE_POS) < 175.0 and not GameState.has_seen_thought("cave_ermine_alcove_near"):
		if GameState.mark_thought_seen("cave_ermine_alcove_near"):
			_thought_overlay.show_thought(
				"« Une vapeur tiède s'échappe de cette alcôve rocheuse… Quelque chose y trouve refuge. »",
				4.6
			)


# =============================================================================
# PARTICULES SOUTERRAINES (GOUTTES D'EAU + ONDES, SPORES LUMINEUSES, VAPEUR)
# =============================================================================
func _torch_flicker() -> float:
	return clampf(0.92 + 0.08 * sin(_sim_time * 7.0) + 0.05 * cos(_sim_time * 12.1 + 0.6), 0.78, 1.12)


func _get_player_torch_world() -> Vector2:
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _update_particles(dt: float) -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	var base_cam: Vector2 = _camera.get_screen_center_position() if _camera != null else _player.visual_position
	var cam_center: Vector2 = CinematicManager.get_camera_position(base_cam)
	var cam_delta_cells: Vector2 = Vector2.ZERO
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

	# 1. Spores lumineuses lentes (micro-anomalie : ralentissent doucement près de la torche)
	for sp: Dictionary in _spores:
		var sx: float = sp["x"] as float
		var sy: float = sp["y"] as float
		var local_s: float = 1.0
		var dx_p: float = (sx - flame_screen_cells.x) * 0.55
		var dy_p: float = sy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 121.0:
			var prox: float = 1.0 - sqrt(dp2) / 11.0
			local_s *= lerpf(1.0, 0.65, prox * prox)
		var eff_dt: float = dt * local_s
		var swirl_x: float = sin(_sim_time * 0.55 + (sp["phase"] as float)) * 0.42
		var swirl_y: float = cos(_sim_time * 0.42 + (sp["phase"] as float)) * 0.28
		sx += ((sp["vx"] as float) + swirl_x) * eff_dt - cam_delta_cells.x * 0.58
		sy += ((sp["vy"] as float) + swirl_y) * eff_dt - cam_delta_cells.y * 0.58
		sp["x"] = wrapf(sx, 0.0, cw_f)
		sp["y"] = wrapf(sy, 2.0, rh_f)

	# 2. Gouttes d'eau lentes tombant des stalactites dans les flaques sombres
	for wd: Dictionary in _water_drops:
		var wait_t: float = wd["wait"] as float
		if wait_t > 0.0:
			wd["wait"] = wait_t - dt
			continue
		var ny: float = (wd["y"] as float) + (wd["vy"] as float) * dt
		var ty: float = wd["target_y"] as float
		if ny >= ty:
			# Crée une petite onde discrète (o -> ~) sur la flaque
			_ripples.append({
				"x": wd["x"] as float,
				"y": ty,
				"age": 0.0,
				"life": 1.35,
				"tint": wd["tint"] as Color
			})
			var p_idx: int = wd["puddle_idx"] as int
			var pd: Dictionary = PUDDLE_DEFS[p_idx]
			var pc: Vector2 = pd["pos"] as Vector2
			wd["x"] = pc.x + _rng.randf_range(-(pd["rx"] as float) * 0.55, (pd["rx"] as float) * 0.55)
			wd["y"] = -70.0 + _rng.randf_range(-20.0, 40.0)
			wd["target_y"] = pc.y + _rng.randf_range(-(pd["ry"] as float) * 0.42, (pd["ry"] as float) * 0.42)
			wd["wait"] = _rng.randf_range(1.6, 4.4)
		else:
			wd["y"] = ny

	# 3. Ondes de surface dans les flaques
	for i: int in range(_ripples.size() - 1, -1, -1):
		var rp: Dictionary = _ripples[i]
		rp["age"] = (rp["age"] as float) + dt
		if (rp["age"] as float) >= (rp["life"] as float):
			_ripples.remove_at(i)

	# 4. Volutes de vapeur tiède à l'entrée de la Niche des Hermines
	for st: Dictionary in _alcove_steam:
		st["age"] = (st["age"] as float) + dt
		if (st["age"] as float) >= (st["life"] as float):
			var fresh: Dictionary = _make_alcove_steam(_rng, false)
			for key: Variant in fresh.keys():
				st[key] = fresh[key]
		else:
			var drift: float = sin(_sim_time * 1.9 + (st["phase"] as float)) * 7.0
			st["x"] = (st["x"] as float) + ((st["vx"] as float) + drift) * dt
			st["y"] = (st["y"] as float) + (st["vy"] as float) * dt

	# 5. Étincelles de la torche du joueur
	if randf() < dt * 4.2:
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_w_p.x + randf_range(-4.0, 4.0),
			"y": torch_w_p.y - 6.0,
			"vx": randf_range(-5.0, 5.0),
			"vy": -randf_range(18.0, 34.0),
			"age": 0.0,
			"life": randf_range(0.45, 1.05),
			"code": spark_codes[randi_range(0, spark_codes.size() - 1)]
		})
	for i: int in range(_torch_sparks.size() - 1, -1, -1):
		var spk: Dictionary = _torch_sparks[i]
		spk["age"] = (spk["age"] as float) + dt
		if (spk["age"] as float) >= (spk["life"] as float):
			_torch_sparks.remove_at(i)
		else:
			spk["x"] = (spk["x"] as float) + (spk["vx"] as float) * dt
			spk["y"] = (spk["y"] as float) + (spk["vy"] as float) * dt

	# 6. Éclats FX (changement de cristal & ouverture de la grille)
	for i: int in range(_fx_particles.size() - 1, -1, -1):
		var fp: Dictionary = _fx_particles[i]
		fp["age"] = (fp["age"] as float) + dt
		if (fp["age"] as float) >= (fp["life"] as float):
			_fx_particles.remove_at(i)
		else:
			fp["x"] = (fp["x"] as float) + (fp["vx"] as float) * dt
			fp["y"] = (fp["y"] as float) + (fp["vy"] as float) * dt
			fp["vy"] = (fp["vy"] as float) + (fp["gravity"] as float) * dt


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
	var torch_w: Vector2 = _get_player_torch_world()
	var t_gx: float = torch_w.x / cw
	var p_gy: float = player_pos.y / ch_h

	# 1. VOÛTE ROCHEUSE & STALACTITES (sky_mode = "cave_ceiling", zéro ciel/étoiles/lune, ~34% supérieur)
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, [])

	# 2. SOL DE GALERIE SOMBRE, RAILS ROUILLÉS & FLAQUES (100% déterministe, densité 15-20%)
	_draw_ground_and_lighting(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	# 3. REFLETS DOUX DES CRISTAUX & ONDES DANS LES FLAQUES
	_draw_puddle_reflections_and_ripples(origin_cx, origin_cy)

	# 4. CASCADE SOUTERRAINE & ALCÔVE TIÈDE (fond de galerie)
	_draw_waterfall(origin_cx, origin_cy)
	_draw_ermine_alcove(origin_cx, origin_cy)
	_draw_west_stairs(origin_cx, origin_cy, t_gx, p_gy, t_flick)
	_draw_north_stairs(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	# 5. Y-SORT : piliers, amas de cristaux, wagonnet, relais I/II/III, stèle, grille Est, écho, joueur flottant
	var entities: Array[Dictionary] = []
	for i: int in range(_pillars.size()):
		entities.append({"y": (_pillars[i]["pos"] as Vector2).y, "type": 0, "idx": i})
	for i: int in range(_crystal_clusters.size()):
		entities.append({"y": (_crystal_clusters[i]["pos"] as Vector2).y, "type": 1, "idx": i})
	entities.append({"y": CART_POS.y, "type": 2, "idx": 0})
	for i: int in range(_relays.size()):
		entities.append({"y": _relays[i].global_position.y, "type": 3, "idx": i})
	entities.append({"y": GATE_STELE_POS.y, "type": 4, "idx": 0})
	if not _gate_open:
		entities.append({"y": EAST_GATE_POS.y + 42.0, "type": 5, "idx": 0})
	else:
		entities.append({"y": 152.0, "type": 6, "idx": 0}) # Arche ouverte (piliers latéraux)
	entities.append({"y": player_pos.y, "type": 7, "idx": 0})

	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		var ei: int = ent["idx"] as int
		if et == 7:
			_canvas.mark_foreground = false
			_draw_cave_echo_with_lantern(world_tl)
			_draw_player_walker(world_tl, player_pos, t_gx, torch_w.y / ch_h, t_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_rock_pillar(_pillars[ei], origin_cx, origin_cy, t_gx, p_gy, t_flick)
			1:
				_draw_crystal_cluster(_crystal_clusters[ei], origin_cx, origin_cy)
			2:
				_draw_mine_cart(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			3:
				_relays[ei].draw_on_canvas(_canvas, origin_cx, origin_cy, _sim_time)
			4:
				_draw_gate_stele(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			5:
				_draw_east_crystal_gate(origin_cx, origin_cy, false)
			6:
				_draw_east_crystal_gate(origin_cx, origin_cy, true)
	_canvas.mark_foreground = false

	# 6. PARTICULES SOUTERRAINES (gouttes d'eau, vapeur alcôve, spores lumineuses, étincelles, éclats)
	_draw_cave_particles(world_tl, vp_size)


func _draw_ground_and_lighting(
	origin_cx: int,
	origin_cy: int,
	t_gx: float,
	p_gy: float,
	t_flick: float
) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var c_count: int = _canvas.cols
	var r_count: int = _canvas.rows
	var horizon_row: int = int(floor(HORIZON_WORLD_Y / ch_h)) - origin_cy
	var y_start: int = maxi(0, horizon_row)
	if y_start >= r_count:
		return

	# Blit rapide du cache statique de la galerie (sol + rails + flaques)
	var src_ox: int = origin_cx - _ground_cache_min_x
	var src_oy: int = origin_cy - _ground_cache_min_y
	var bx_start: int = maxi(0, -src_ox)
	var bx_end: int = mini(c_count, _ground_cache_w - src_ox)
	var by_start: int = maxi(y_start, -src_oy)
	var by_end: int = mini(r_count, _ground_cache_h - src_oy)
	if bx_start < bx_end and by_start < by_end:
		_canvas.blit_grid_region(_ground_chars, _ground_colors, _ground_cache_w, bx_start, bx_end, by_start, by_end, src_ox, src_oy)

	# Sources lumineuses locales (toutes teintent UNIQUEMENT les glyphes déjà présents : zéro génération de bruit)
	var torch_warm_lo: Color = Color(0.86, 0.50, 0.18, 1.0)
	var torch_warm_hi: Color = Color(1.06, 0.80, 0.42, 1.0)
	var rail_warm: Color = Color(0.92, 0.62, 0.34, 1.0)
	var alcove_warm: Color = Color(0.95, 0.66, 0.34, 1.0)

	# 1. Halo chaud de la torche du joueur sur sol, rails et stalactites proches (obscurité plus marquée)
	var t_rx: int = 34
	var t_ry: int = 16
	var t_cx: int = int(round(t_gx)) - origin_cx
	var t_cy: int = int(round(p_gy)) - origin_cy
	for gy: int in range(maxi(0, t_cy - t_ry), mini(r_count, t_cy + t_ry + 1)):
		var wy: int = origin_cy + gy
		var dy_n: float = (float(wy) - p_gy) / 14.5
		var row_off: int = gy * c_count
		for gx: int in range(maxi(0, t_cx - t_rx), mini(c_count, t_cx + t_rx + 1)):
			var di: int = row_off + gx
			if _canvas.chars[di] == 32:
				continue
			var wx: int = origin_cx + gx
			var dx_n: float = (float(wx) - t_gx) / 28.0
			var d2: float = dx_n * dx_n + dy_n * dy_n
			if d2 < 2.2:
				var glow: float = exp(-d2 * 1.45) * t_flick
				if glow > 0.04:
					var base_c: Color = _canvas.fg[di]
					var is_rail: bool = (_canvas.chars[di] == 61 or _canvas.chars[di] == 124) and gy >= y_start
					var target_c: Color = rail_warm if is_rail else torch_warm_lo.lerp(torch_warm_hi, clampf(glow, 0.0, 1.0))
					_canvas.fg[di] = base_c.lerp(target_c, clampf(glow * 0.82, 0.0, 0.84))

	# 2. Halos doux des amas de cristaux bioluminescents sur la roche voisine
	var lights: Array[Dictionary] = []
	for cc: Dictionary in _crystal_clusters:
		lights.append({"pos": cc["pos"] as Vector2, "col": cc["color"] as Color, "rx": 24.0, "ry": 11.0, "str": 0.56})
	for r: CrystalRelay in _relays:
		var r_str: float = 0.64 + r.pulse_timer * 0.30
		lights.append({"pos": r.global_position + Vector2(0.0, -24.0), "col": r.get_state_color(), "rx": 28.0, "ry": 13.0, "str": r_str})
	lights.append({"pos": ERMINE_ALCOVE_POS + Vector2(0.0, 6.0), "col": alcove_warm, "rx": 22.0, "ry": 10.0, "str": 0.52})
	lights.append({"pos": WATERFALL_POS + Vector2(0.0, 44.0), "col": COL_CYAN, "rx": 24.0, "ry": 12.0, "str": 0.42})

	for ld: Dictionary in lights:
		var lpos: Vector2 = ld["pos"] as Vector2
		var lcol: Color = ld["col"] as Color
		var rx_f: float = ld["rx"] as float
		var ry_f: float = ld["ry"] as float
		var lstr: float = ld["str"] as float
		var lgx: float = lpos.x / cw
		var lgy: float = lpos.y / ch_h
		var lcx: int = int(round(lgx)) - origin_cx
		var lcy: int = int(round(lgy)) - origin_cy
		var rad_x: int = int(ceil(rx_f * 1.35))
		var rad_y: int = int(ceil(ry_f * 1.35))
		if lcx + rad_x < 0 or lcx - rad_x >= c_count:
			continue
		for gy: int in range(maxi(0, lcy - rad_y), mini(r_count, lcy + rad_y + 1)):
			var wy: int = origin_cy + gy
			var dy_n: float = (float(wy) - lgy) / ry_f
			var row_off: int = gy * c_count
			for gx: int in range(maxi(0, lcx - rad_x), mini(c_count, lcx + rad_x + 1)):
				var di: int = row_off + gx
				if _canvas.chars[di] == 32:
					continue
				var wx: int = origin_cx + gx
				var dx_n: float = (float(wx) - lgx) / rx_f
				var d2: float = dx_n * dx_n + dy_n * dy_n
				if d2 < 1.85:
					var g_amt: float = exp(-d2 * 1.75) * lstr
					if g_amt > 0.03:
						_canvas.fg[di] = _canvas.fg[di].lerp(lcol, clampf(g_amt, 0.0, 0.72))


func _draw_puddle_reflections_and_ripples(origin_cx: int, origin_cy: int) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h

	# Doux reflets cristallins tremblant lentement dans les flaques sombres
	for i: int in range(PUDDLE_DEFS.size()):
		var pd: Dictionary = PUDDLE_DEFS[i]
		var pc: Vector2 = pd["pos"] as Vector2
		var tint: Color = pd["tint"] as Color
		var cx: int = int(round(pc.x / cw)) - origin_cx
		var cy: int = int(round(pc.y / ch_h)) - origin_cy
		if cx < -18 or cx > _canvas.cols + 18:
			continue
		var shimmer: float = 0.42 + 0.24 * sin(_sim_time * 1.4 + float(i) * 1.9)
		var ref_col: Color = tint * shimmer
		var offsets: Array[Vector2i] = [
			Vector2i(-5, -1), Vector2i(-1, 0), Vector2i(3, -1), Vector2i(6, 1), Vector2i(-4, 1)
		]
		for k: int in range(offsets.size()):
			var ox: int = offsets[k].x + int(round(sin(_sim_time * 0.9 + float(k + i)) * 1.0))
			var oy: int = offsets[k].y
			var ch: String = "~" if ((k + i) % 2 == 0) else "-"
			_canvas.put_str_char(cx + ox, cy + oy, ch, ref_col)

	# Petites ondes discrètes (o -> ~) créées par les gouttes d'eau qui tombent
	for rp: Dictionary in _ripples:
		var frac: float = clampf((rp["age"] as float) / (rp["life"] as float), 0.0, 1.0)
		var rx: int = int(round((rp["x"] as float) / cw)) - origin_cx
		var ry: int = int(round((rp["y"] as float) / ch_h)) - origin_cy
		var rcol: Color = (rp["tint"] as Color).lerp(Color(0.08, 0.16, 0.26, 1.0), frac) * (1.0 - frac * 0.72)
		if frac < 0.34:
			_canvas.put_str_char(rx, ry, "o", rcol * 1.15)
		elif frac < 0.72:
			_canvas.put_str_char(rx - 1, ry, "~", rcol)
			_canvas.put_str_char(rx + 1, ry, "~", rcol)
		else:
			_canvas.put_str_char(rx - 2, ry, ".", rcol * 0.8)
			_canvas.put_str_char(rx + 2, ry, ".", rcol * 0.8)


func _draw_waterfall(origin_cx: int, origin_cy: int) -> void:
	# Petite cascade souterraine qui brille faiblement au centre de la galerie
	var cx: int = int(round(WATERFALL_POS.x / _canvas.cell_w)) - origin_cx
	var top_y: int = int(round((HORIZON_WORLD_Y - 12.0) / _canvas.cell_h)) - origin_cy
	var bot_y: int = int(round((WATERFALL_POS.y + 52.0) / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return

	var fall_lo: Color = Color(0.12, 0.34, 0.48, 1.0)
	var fall_hi: Color = Color(0.32, 0.76, 0.90, 1.0)
	var mist_col: Color = Color(0.24, 0.56, 0.70, 1.0)
	var step_t: int = int(_sim_time * 7.0)

	for gy: int in range(maxi(0, top_y), mini(_canvas.rows, bot_y)):
		for dx: int in range(-3, 4):
			var gx: int = cx + dx
			if gx < 0 or gx >= _canvas.cols:
				continue
			if absi(dx) == 3:
				if ((gy + dx) % 2) == 0:
					_canvas.put_str_char(gx, gy, ":", fall_lo)
				continue
			var phase: int = (gy - step_t + dx * 3) & 3
			var ch: String = "|" if phase < 2 else (":" if phase == 2 else ".")
			var col: Color = fall_hi if (absi(dx) <= 1 and phase == 0) else fall_lo.lerp(fall_hi, 0.45)
			_canvas.put_str_char(gx, gy, ch, col)

	# Écume / brume lumineuse à la base de la cascade
	for dx: int in range(-5, 6):
		var ch_m: String = "~" if ((dx + step_t) % 2 == 0) else "."
		_canvas.put_str_char(cx + dx, bot_y, ch_m, mist_col)


func _draw_ermine_alcove(origin_cx: int, origin_cy: int) -> void:
	# Entrée discrète d'une alcôve tiède menant à la Niche des Hermines
	var cx: int = int(round(ERMINE_ALCOVE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(ERMINE_ALCOVE_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -16 or cx > _canvas.cols + 16:
		return

	var pulse: float = 0.88 + 0.12 * sin(_sim_time * 2.1)
	var rock_lo: Color = Color(0.11, 0.15, 0.22, 1.0)
	var rock_hi: Color = Color(0.24, 0.26, 0.30, 1.0)
	var warm_lo: Color = Color(0.62, 0.40, 0.18, 1.0) * pulse
	var warm_hi: Color = Color(1.12, 0.78, 0.38, 1.0) * pulse

	var art: PackedStringArray = PackedStringArray([
		"    .---===---.    ",
		"  ./###/~~~\\###\\.  ",
		" /###/  .:.  \\###\\ ",
		"|###|  .~*~.  |###|",
		"|###|  .:::.  |###|",
		"|___|   ___   |___|"
	])
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 2
	for ry: int in range(sh):
		var line: String = art[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 1 and rx >= 5 and rx <= sw - 6:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ch == "*":
				col = warm_hi
			elif ch == "~" or ch == ":" or (ry >= 2 and ry <= 4 and ch == "."):
				col = warm_lo
			elif ch == "#":
				col = rock_lo
			else:
				col = rock_hi
			_canvas.put_str_char(px, py, ch, col)


func _draw_west_stairs(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Escalier de pierre à l'Ouest remontant vers l'îlot du Lac Miroir
	var cx: int = int(round(WEST_STAIRS_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WEST_STAIRS_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -16 or cx > _canvas.cols + 16:
		return

	var w_gx: float = WEST_STAIRS_POS.x / _canvas.cell_w
	var w_gy: float = WEST_STAIRS_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var stone: Color = Color(0.22, 0.28, 0.38, 1.0).lerp(Color(0.84, 0.56, 0.28, 1.0), warm)
	var cold_air: Color = Color(0.56, 0.80, 1.02, 1.0)

	var art: PackedStringArray = PackedStringArray([
		"  .-~*-.     ",
		" /  ::  \\    ",
		"|  ====  |   ",
		"|  =====  \\  ",
		"|   =====  \\ ",
		"|    ====== \\",
		"|___=======__\\"
	])
	var x0: int = cx - 6
	var y0: int = base_y - art.size() + 2
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = cold_air if (ry <= 1 and (ch == "~" or ch == "*" or ch == ":")) else stone
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_north_stairs(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Escalier glacé à l'Est/Nord remontant vers le futur Biome 5 (Le Bois Mort & Vieux Clocher)
	var cx: int = int(round(NORTH_STAIRS_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(NORTH_STAIRS_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -16 or cx > _canvas.cols + 16:
		return

	var w_gx: float = NORTH_STAIRS_POS.x / _canvas.cell_w
	var w_gy: float = NORTH_STAIRS_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var stone: Color = Color(0.24, 0.30, 0.40, 1.0).lerp(Color(0.84, 0.56, 0.28, 1.0), warm)
	var frost_hi: Color = Color(0.68, 0.84, 1.02, 1.0)

	var art: PackedStringArray = PackedStringArray([
		"     .-~*-.  ",
		"    /  ::  \\ ",
		"   |  ====  |",
		"  /  =====  |",
		" /  =====   |",
		"/ ======    |",
		"/__=======__|"
	])
	var x0: int = cx - 6
	var y0: int = base_y - art.size() + 2
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var col: Color = frost_hi if (ry <= 1 and (ch == "~" or ch == "*" or ch == ":")) else stone
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_rock_pillar(p_def: Dictionary, origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var pos: Vector2 = p_def["pos"] as Vector2
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	if cx < -6 or cx > _canvas.cols + 6:
		return

	var w_gx: float = pos.x / _canvas.cell_w
	var w_gy: float = pos.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 13.0) ** 2) * 1.4) * t_flick, 0.0, 0.70)
	var rock_lo: Color = Color(0.08, 0.12, 0.19, 1.0).lerp(Color(0.54, 0.36, 0.20, 1.0), warm)
	var rock_hi: Color = Color(0.15, 0.21, 0.31, 1.0).lerp(Color(0.84, 0.56, 0.30, 1.0), warm)

	var h: int = 8 if (p_def["tall"] as bool) else 4
	for ry: int in range(h):
		var py: int = base_y - ry
		_canvas.put_str_char(cx - 1, py, "/" if ry == h - 1 else "|", rock_hi)
		_canvas.put_str_char(cx, py, "#" if (ry % 2 == 0) else ":", rock_lo)
		_canvas.put_str_char(cx + 1, py, "\\" if ry == h - 1 else "|", rock_hi)


func _draw_crystal_cluster(c_def: Dictionary, origin_cx: int, origin_cy: int) -> void:
	var pos: Vector2 = c_def["pos"] as Vector2
	var base_col: Color = c_def["color"] as Color
	var kind: String = str(c_def["kind"])
	var clue_roman: String = str(c_def["clue_roman"])
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	if cx < -12 or cx > _canvas.cols + 12:
		return

	var pulse: float = 0.86 + 0.14 * sin(_sim_time * 1.8 + pos.x * 0.01)
	var col_core: Color = base_col * (pulse * 1.18)
	var col_hi: Color = base_col.lerp(Color(0.92, 0.98, 1.0, 1.0), 0.34) * pulse
	var rock_col: Color = Color(0.18, 0.24, 0.34, 1.0).lerp(base_col, 0.24)

	var art: PackedStringArray
	match kind:
		"emerald":
			art = PackedStringArray([
				"   .=.   ",
				"  /<*>\\  ",
				" /< * >\\ ",
				" \\_<*>_/ "
			])
		"cyan":
			art = PackedStringArray([
				"    ^    ",
				"   /|\\   ",
				"  / | \\  ",
				" /_/|\\_\\ "
			])
		"amber":
			art = PackedStringArray([
				"  \\ | /  ",
				" -\\*/*-  ",
				"  /*|*\\  ",
				"  `---'  "
			])
		_:
			art = PackedStringArray([
				"   /\\    ",
				"  /||\\/\\ ",
				" / || ||\\",
				" `-------'"
			])

	var x0: int = cx - art[0].length() / 2
	var y0: int = base_y - art.size() + 1
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var is_hi: bool = (ch == "*" or ch == "^" or ch == "|")
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col_hi if is_hi else col_core)

	# Gravure naturelle discrète (I ou III) sur la roche à côté des veines d'indice (aucun texte d'aide)
	if not clue_roman.is_empty():
		var gx0: int = cx + 6
		var gy0: int = base_y - 2
		var stone_box: PackedStringArray = PackedStringArray([
			".-----.",
			"| %s |" % clue_roman.rpad(3),
			"`-----'"
		])
		for ry: int in range(stone_box.size()):
			var line: String = stone_box[ry]
			for rx: int in range(line.length()):
				var ch: String = line.substr(rx, 1)
				if ch == " ":
					_canvas.clear_cell(gx0 + rx, gy0 + ry)
				else:
					var is_r: bool = (ch == "I")
					_canvas.put_str_char(gx0 + rx, gy0 + ry, ch, col_hi if is_r else rock_col)


func _draw_mine_cart(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Vieux wagonnet rouillé déraillé à l'Ouest (cave_cart_note)
	var cx: int = int(round(CART_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(CART_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -14 or cx > _canvas.cols + 14:
		return

	var found: bool = GameState.has_clue(CART_CLUE_ID)
	var w_gx: float = CART_POS.x / _canvas.cell_w
	var w_gy: float = CART_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 13.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)
	var rust_lo: Color = Color(0.28, 0.18, 0.14, 1.0).lerp(Color(0.84, 0.52, 0.24, 1.0), warm)
	var rust_hi: Color = Color(0.46, 0.30, 0.22, 1.0).lerp(Color(0.98, 0.70, 0.38, 1.0), warm)
	var note_pulse: float = 0.90 if found else (1.0 + 0.14 * sin(_sim_time * 2.6))
	var note_col: Color = Color(0.84, 0.80, 0.68, 1.0) if found else (Color(1.18, 1.08, 0.82, 1.0) * note_pulse)

	var art: PackedStringArray = PackedStringArray([
		"    .==.       ",
		"  \\|####|___   ",
		"   \\###[=]##\\  ",
		"    `=======-' ",
		"     (o)  (o)  "
	])
	var x0: int = cx - 7
	var y0: int = base_y - art.size() + 1
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var col: Color
			if ry == 0:
				col = note_col
			elif ch == "#":
				col = rust_lo
			else:
				col = rust_hi
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_gate_stele(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Linteau / stèle sombre devant la grille Est (cave_gate_stele)
	var cx: int = int(round(GATE_STELE_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(GATE_STELE_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return

	var found: bool = GameState.has_clue(GATE_STELE_CLUE_ID)
	var w_gx: float = GATE_STELE_POS.x / _canvas.cell_w
	var w_gy: float = GATE_STELE_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 13.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var stone: Color = Color(0.24, 0.30, 0.40, 1.0).lerp(Color(0.84, 0.56, 0.28, 1.0), warm)
	var rune_pulse: float = 0.85 if found else (0.98 + 0.14 * sin(_sim_time * 2.4))
	var rune_col: Color = COL_TURQUOISE * rune_pulse

	var lines: PackedStringArray = PackedStringArray([
		" .-------. ",
		"/  I II   \\",
		"|   III   |",
		"|  :...:  |",
		"/_________\\"
	])
	var x0: int = cx - 5
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 3 and rx >= 2 and rx <= 8:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var col: Color = rune_col if (ch == "I") else stone
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_east_crystal_gate(origin_cx: int, origin_cy: int, is_open_arch: bool) -> void:
	# Grande grille/arche Est scellée par 3 veines de cristal (Émeraude / Ambre / Cyan)
	var gx_c: int = int(round(EAST_GATE_X / _canvas.cell_w)) - origin_cx
	var y_top: int = int(round(112.0 / _canvas.cell_h)) - origin_cy
	var y_bot: int = int(round(426.0 / _canvas.cell_h)) - origin_cy
	if gx_c < -8 or gx_c > _canvas.cols + 8:
		return

	var iron_col: Color = Color(0.26, 0.30, 0.38, 1.0)
	var pillar_col: Color = Color(0.16, 0.22, 0.32, 1.0)

	# Piliers haut et bas de l'arche de pierre (toujours présents)
	for gy: int in range(maxi(0, y_top), mini(_canvas.rows, y_top + 4)):
		for dx: int in range(-3, 4):
			_canvas.put_str_char(gx_c + dx, gy, "#" if absi(dx) <= 2 else "|", pillar_col)
	for gy: int in range(maxi(0, y_bot - 3), mini(_canvas.rows, y_bot + 1)):
		for dx: int in range(-3, 4):
			_canvas.put_str_char(gx_c + dx, gy, "#" if absi(dx) <= 2 else "|", pillar_col)

	if is_open_arch:
		return

	var crack_amt: float = _gate_crack_t if _gate_shattering else 0.0
	var vein_cols: Array[Color] = [COL_EMERALD, COL_AMBER, COL_CYAN]
	var flare: float = 1.0 + _gate_glow_boost * 0.85

	for gy: int in range(maxi(0, y_top + 4), mini(_canvas.rows, y_bot - 3)):
		var wy: int = origin_cy + gy
		var vein_idx: int = clampi((gy - (y_top + 4)) * 3 / maxi(1, (y_bot - y_top - 7)), 0, 2)
		var vcol: Color = vein_cols[vein_idx] * (0.85 + 0.15 * sin(_sim_time * 2.2 + float(vein_idx) * 1.5)) * flare
		# Met en valeur la couleur de chaque relais déjà bien accordé
		if vein_idx < _relays.size() and _relays[vein_idx].current_state == int(RELAY_DEFS[vein_idx]["solution"]):
			vcol = vcol * 1.28

		for dx: int in range(-2, 3):
			var gx: int = gx_c + dx
			if gx < 0 or gx >= _canvas.cols:
				continue
			var h: int = ((wy * 41 + dx * 19) & 15)
			if crack_amt > 0.05 and float(h) / 16.0 < crack_amt * 1.2:
				continue
			var ch: String
			var col: Color
			if absi(dx) == 2:
				ch = "|"
				col = iron_col
			elif dx == 0:
				ch = "*" if ((wy % 3) == 0) else ("/" if ((wy & 1) == 0) else "\\")
				col = vcol
			else:
				ch = "=" if ((wy % 4) == 0) else (":" if h < 10 else "*")
				col = iron_col.lerp(vcol, 0.55)
			_canvas.put_str_char(gx, gy, ch, col)


func _draw_cave_echo_with_lantern(world_tl: Vector2) -> void:
	if _cave_echo == null:
		return
	_cave_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
	# Lanterne de verre soulevée par l'écho tant que la silhouette est visible
	if _cave_echo._alpha > 0.08:
		var a: float = _cave_echo._alpha
		var sx: float = (_cave_echo.global_position.x + 34.0) - world_tl.x
		var sy: float = (_cave_echo.global_position.y - 98.0) - world_tl.y
		var bg: Color = _canvas.get_effective_bg_color()
		var glass_col: Color = bg.lerp(Color(0.72, 0.94, 1.0, 1.0), a)
		var flame_col: Color = bg.lerp(Color(1.32, 0.96, 0.44, 1.0), a)
		var cw: float = _canvas.cell_w
		var ch_h: float = _canvas.cell_h
		_canvas.put_floating_str_char(sx, sy, "[", glass_col, true, false)
		_canvas.put_floating_str_char(sx + cw, sy, "*", flame_col, true, false)
		_canvas.put_floating_str_char(sx + cw * 2.0, sy, "]", glass_col, true, false)
		_canvas.put_floating_str_char(sx + cw, sy - ch_h, "^", glass_col, true, false)


func _draw_player_walker(
	world_tl: Vector2,
	p_pos: Vector2,
	t_gx: float,
	t_gy: float,
	t_flick: float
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

	var cave_shadow: Color = Color(0.075, 0.115, 0.190, 1.0)
	var torch_amber: Color = Color(1.0, 0.718, 0.012, 1.0)
	var torch_orange: Color = Color(0.984, 0.522, 0.0, 1.0)

	# Halo propre de 1 cellule vide autour du voyageur (confort visuel strict)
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
				col = torch_orange.lerp(torch_amber, ft) * 1.42
				if ry == 1:
					col = col.lerp(Color(1.48, 1.34, 0.84, 1.0), 0.36)
				_canvas.put_floating_str_char(px, py, ch, col, true, false)
				continue
			elif zone == "K":
				col = (palette["K"] as Color).lerp(Color(1.0, 0.78, 0.50, 1.0), 0.34 * t_flick)
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
				var facing_torch: float = clampf(0.5 + 0.62 * norm_x * tdir, 0.0, 1.0)
				var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
				var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
				var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
				if facing_torch > 0.36:
					var lit_amt: float = clampf(falloff * (0.28 + 0.68 * facing_torch), 0.0, 0.72)
					col = base_col.lerp(torch_orange.lerp(torch_amber, facing_torch * 0.65), lit_amt)
				else:
					col = base_col.lerp(cave_shadow, clampf((0.44 - facing_torch) * 0.60, 0.0, 0.28))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_cave_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw * 2.0
	var max_y: float = vp_size.y + ch_h

	# 1. Rares gouttes d'eau lentes tombant des stalactites
	for wd: Dictionary in _water_drops:
		if (wd["wait"] as float) > 0.0:
			continue
		var sx: float = (wd["x"] as float) - world_tl.x
		var sy: float = (wd["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var dcol: Color = (wd["tint"] as Color).lerp(Color(0.76, 0.92, 1.0, 1.0), 0.45)
		var ch_code: int = 124 if ((int(sy) & 1) == 0) else 46 # | ou .
		_canvas.put_floating_char(sx, sy, ch_code, dcol, false, false)

	# 2. Volutes de vapeur tiède à l'entrée de la Niche des Hermines
	for st: Dictionary in _alcove_steam:
		var sx: float = (st["x"] as float) - world_tl.x
		var sy: float = (st["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((st["age"] as float) / (st["life"] as float), 0.0, 1.0)
		var col: Color = Color(0.96, 0.80, 0.56, 0.78).lerp(Color(0.36, 0.30, 0.26, 0.0), frac)
		_canvas.put_floating_char(sx, sy, st["code"] as int, col, false, false)

	# 3. Spores bioluminescentes lentes (respecte l'option weather_density)
	var w_cfg: Dictionary = _biome["weather"] as Dictionary
	var base_count: float = float(w_cfg.get("count", 44))
	var draw_count: int = mini(_spores.size(), int(round(base_count * GameState.get_weather_density_multiplier())))
	var spore_cols: Array[Color] = [COL_TURQUOISE, COL_EMERALD, COL_AMBER]
	for i: int in range(draw_count):
		var sp: Dictionary = _spores[i]
		var sx: float = (sp["x"] as float) * cw
		var sy: float = (sp["y"] as float) * ch_h
		if sx > max_x or sy > max_y:
			continue
		var shimmer: float = 0.45 + 0.55 * sin(_sim_time * 1.4 + (sp["phase"] as float))
		var base_sc: Color = spore_cols[sp["col_idx"] as int]
		var col: Color = Color(base_sc.r, base_sc.g, base_sc.b, 0.72 * shimmer)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	# 4. Étincelles de la torche
	for spk: Dictionary in _torch_sparks:
		var sx: float = (spk["x"] as float) - world_tl.x
		var sy: float = (spk["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((spk["age"] as float) / (spk["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.42, 1.04, 0.36, 1.0).lerp(Color(0.66, 0.26, 0.08, 0.2), frac)
		_canvas.put_floating_char(sx, sy, spk["code"] as int, col, false, false)

	# 5. Éclats FX (changement de cristal & bris de la grille)
	for fp: Dictionary in _fx_particles:
		var sx: float = (fp["x"] as float) - world_tl.x
		var sy: float = (fp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((fp["age"] as float) / (fp["life"] as float), 0.0, 1.0)
		var base_f: Color = fp["color"] as Color
		var col: Color = (base_f * 1.25).lerp(Color(base_f.r * 0.3, base_f.g * 0.3, base_f.b * 0.3, 0.0), frac)
		_canvas.put_floating_char(sx, sy, fp["code"] as int, col, false, false)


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
