extends Node2D

## Biome 5 : Le Bois Mort & Le Vieux Clocher en Pure-ASCII TrueColor (moteur AsciiGridCanvas natif, zéro HUD).
## Rupture d'ambiance : ciel crépusculaire violet/ardoise (#090714-#181329, horizon ~38%, lune voilée),
## bouleaux blancs/argentés dénudés, neige sèche gris-argenté calme (densité 15-20% 100% déterministe),
## vent oblique soutenu (ralentissant toujours de ~35% autour de la lanterne), vieille scierie gelée & Écho,
## base du Vieux Clocher vers le Sanctuaire des Oiseaux, énigme silencieuse des 3 carillons
## (Grande -> Petite -> Moyenne) brisant le givre résonnant du Pont Suspendu vers la Gare du Col.

const DEFAULT_SPAWN: Vector2 = Vector2(-1820.0, 240.0)
const HORIZON_WORLD_Y: float = 54.0

const PLAYABLE_MIN: Vector2 = Vector2(-2040.0, 108.0)
const PLAYABLE_MAX: Vector2 = Vector2(2040.0, 430.0)
const WORLD_MIN: Vector2 = Vector2(-2240.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2240.0, 560.0)

const WEST_STAIRS_POS: Vector2 = Vector2(-1935.0, 224.0)
const SMALL_CHIME_POS: Vector2 = Vector2(-1460.0, 228.0)

const LOGS_POS: Vector2 = Vector2(-945.0, 222.0)
const SAWMILL_POS: Vector2 = Vector2(-720.0, 148.0)
const SAWMILL_NOTE_POS: Vector2 = Vector2(-615.0, 212.0)
const SAWMILL_ECHO_POS: Vector2 = Vector2(-695.0, 260.0)
const TUNING_PLANK_POS: Vector2 = Vector2(-490.0, 232.0)
const LARGE_CHIME_POS: Vector2 = Vector2(-270.0, 228.0)

const BELL_TOWER_POS: Vector2 = Vector2(520.0, 144.0)
const MEDIUM_CHIME_POS: Vector2 = Vector2(790.0, 224.0)

const BRIDGE_SIGN_POS: Vector2 = Vector2(1515.0, 214.0)
const BRIDGE_GATE_X: float = 1695.0
const BRIDGE_POS: Vector2 = Vector2(1695.0, 252.0)
const BRIDGE_DECK_POS: Vector2 = Vector2(1915.0, 250.0)

const INTRO_CINEMATIC_FLAG: String = "seen_dead_woods_intro"
const SAWMILL_ECHO_FLAG: String = "seen_sawmill_echo"
const CHIMES_SOLVED_FLAG: String = "dead_woods_chimes_solved"

const SAWMILL_CLUE_ID: String = "sawmill_note"
const BRIDGE_SIGN_CLUE_ID: String = "bridge_sign"

const CHIME_DEFS: Array[Dictionary] = [
	{"name": "SmallResonanceChime", "pos": SMALL_CHIME_POS, "size": "small"},
	{"name": "LargeResonanceChime", "pos": LARGE_CHIME_POS, "size": "large"},
	{"name": "MediumResonanceChime", "pos": MEDIUM_CHIME_POS, "size": "medium"}
]
const CHIME_SOLUTION: PackedStringArray = ["large", "small", "medium"]
const CHIME_FAIL_HOLD_DURATION: float = 0.6
const CHIME_INACTIVITY_TIMEOUT: float = 45.0 # Large marge (> 12.2s de marche Petite -> Moyenne) pour ne jamais réinitialiser en marchant

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _biome: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0

var _birches: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _wind_wisps: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _breath_puffs: Array[Dictionary] = []
var _fx_particles: Array[Dictionary] = []

var _chimes: Array[ResonanceChime] = []
var _chime_sequence: Array[String] = []
var _chime_inactivity_timer: float = 0.0
var _chime_fail_hold_timer: float = 0.0
var _sawmill_echo: EchoSilhouette = null

var _bridge_open: bool = false
var _bridge_shattering: bool = false
var _bridge_crack_t: float = 0.0
var _bridge_pulse_t: float = 0.0
var _bridge_collider: StaticBody2D = null
var _bridge_passage: LockablePassage = null

# Oiseau silencieux volant vers le sommet du clocher durant la cinématique d'arrivée
var _bird_active: bool = false
var _bird_pos: Vector2 = Vector2.ZERO
var _bird_vel: Vector2 = Vector2.ZERO
var _bird_age: float = 0.0
var _bird_life: float = 5.2

var _last_breath_t: float = -10.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _thought_overlay: ThoughtOverlay = null
var _sfx_player: AudioStreamPlayer = null

# Cache statique précalculé de la neige sèche gris-argenté, feuilles figées & planches (100% déterministe)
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
	_player.footprints_enabled = false
	GameState.set_current_zone("dead_woods")

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -240
		_camera.limit_bottom = 520
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("dead_woods")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "DeadWoodsSfxPlayer"
	_sfx_player.bus = &"SFX"
	add_child(_sfx_player)

	_bridge_open = GameState.has_flag(CHIMES_SOLVED_FLAG)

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
		call_deferred("_play_dead_woods_intro_cinematic")


func _exit_tree() -> void:
	if _sfx_player != null:
		_sfx_player.stop()
		_sfx_player.stream = null


func _play_dead_woods_intro_cinematic() -> void:
	await get_tree().create_timer(0.32).timeout
	if not is_inside_tree() or SceneManager.is_transitioning:
		return

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var pan_target: Vector2 = _clamp_camera_target(Vector2(380.0, 130.0))
	var steps: Array[Dictionary] = [
		{"type": "call", "callable": Callable(self, "_trigger_intro_bird")},
		{"type": "pan", "target": pan_target, "duration": 2.2},
		{"type": "caption", "text": "« Le vent balaie les troncs pâles... mais la roue de la scierie ne tourne plus. »", "duration": 2.3},
		{"type": "pan", "target": start_cam, "duration": 1.35}
	]
	CinematicManager.play_sequence("dead_woods_intro", start_cam, steps, INTRO_CINEMATIC_FLAG)


func _trigger_intro_bird() -> void:
	_bird_active = true
	_bird_age = 0.0
	_bird_life = 5.2
	_bird_pos = Vector2(-560.0, -45.0)
	_bird_vel = Vector2(215.0, -18.0)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_update_chime_sequence(dt)
	_update_bridge_shatter(dt)
	_update_echo_and_bird(dt)
	_update_particles(dt)
	_update_contextual_thoughts()
	_render_frame()
	_canvas.present()


func _trail_y_at(world_x: float) -> float:
	return 276.0 + sin(world_x * 0.0017 + 0.4) * 22.0 + cos(world_x * 0.0042) * 8.0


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

	# Neige sèche gris-argenté très calme (#1d2233 -> #3d455e), densité max 15-20%, 100% déterministe
	var snow_lo: Color = Color(0.114, 0.133, 0.200, 1.0) # #1d2233
	var snow_mid: Color = Color(0.176, 0.204, 0.294, 1.0)
	var snow_hi: Color = Color(0.239, 0.271, 0.369, 1.0) # #3d455e
	var leaf_col: Color = Color(0.320, 0.225, 0.215, 1.0) # rares feuilles mortes figées
	var plank_col: Color = Color(0.255, 0.210, 0.220, 1.0) # planches ensevelies près de la scierie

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

			var code: int = 32
			var col: Color = snow_lo

			var on_trail: bool = absf(world_y - _trail_y_at(world_x)) < 32.0
			var near_sawmill: bool = (world_x > -1020.0 and world_x < -420.0 and world_y > 180.0 and world_y < 365.0)

			# Planches à moitié ensevelies près de la scierie (100% déterministes)
			if near_sawmill and ((wy % 7) == 0) and ((wx % 11) >= 2 and (wx % 11) <= 5) and hval < 130:
				code = 61 if ((wx + wy) & 1) == 0 else 45 # = ou -
				col = plank_col
			elif on_trail:
				# Sentier dégagé (~11% densité)
				if hval < 18:
					code = 46 # .
					col = snow_lo.lerp(snow_mid, depth_t * 0.7)
				elif hval < 27:
					code = 44 # ,
					col = snow_lo
			else:
				# Longues crêtes de neige sèche balayées par le vent + rares feuilles figées (15-20% max)
				var drift_wave: float = sin(wy_f * 0.36 + sin(wx_f * 0.018) * 1.9)
				if absf(drift_wave) > 0.90 and hval < 86:
					code = 45 if hval < 52 else 126 # - ou ~
					col = snow_mid.lerp(snow_hi, 0.45 + 0.55 * depth_t)
				elif hval < 22:
					code = 46 # .
					col = snow_lo.lerp(snow_mid, depth_t)
				elif hval < 34:
					code = 44 # ,
					col = snow_lo.lerp(snow_mid, 0.6)
				elif hval < 39:
					code = 39 # ' rare feuille morte figée
					col = leaf_col
				elif hval < 44:
					code = 95 # _
					col = snow_hi

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			idx += 1


func _populate_world() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5092342

	# Bouleaux morts dénudés : troncs blancs/argentés élancés, branches fines sans feuillage
	var birch_spots: Array[Vector2] = [
		Vector2(-1990.0, 128.0), Vector2(-1710.0, 118.0), Vector2(-1565.0, 134.0),
		Vector2(-1320.0, 122.0), Vector2(-1145.0, 138.0), Vector2(-1040.0, 116.0),
		Vector2(-385.0, 122.0), Vector2(-135.0, 126.0), Vector2(80.0, 118.0),
		Vector2(255.0, 132.0), Vector2(960.0, 124.0), Vector2(1140.0, 118.0),
		Vector2(1345.0, 130.0), Vector2(1595.0, 122.0),
		# Premier plan aéré au sud (sans bloquer la lecture du sentier)
		Vector2(-1680.0, 404.0), Vector2(-1240.0, 412.0), Vector2(-420.0, 408.0),
		Vector2(140.0, 410.0), Vector2(980.0, 406.0), Vector2(1410.0, 412.0)
	]
	for bp: Vector2 in birch_spots:
		var tall: bool = bp.y < 200.0
		_birches.append({
			"pos": bp,
			"h": rng.randi_range(13, 17) if tall else rng.randi_range(10, 13),
			"lean": rng.randi_range(-1, 1),
			"seed": rng.randi_range(0, 999)
		})
		if tall:
			_add_circle_collider(bp, 11.0)


func _init_stars_and_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 532342

	# Étoiles discrètes dans le ciel violet-ardoise
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 46, 39, 42])
	for i: int in range(62):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.04, 0.78),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.40, 1.05),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	# Neige/givre oblique poussée par un vent plus vif (nombre modéré pour le confort visuel)
	for i: int in range(160):
		var layer_idx: int = 0 if i < 72 else (1 if i < 126 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 45]) if layer_idx == 0 else PackedInt32Array([46, 47, 42, 46])
		var vy: float = rng.randf_range(1.2, 2.0) if layer_idx == 0 else (rng.randf_range(2.2, 3.2) if layer_idx == 1 else rng.randf_range(3.2, 4.4))
		_flakes.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(0.0, 70.0),
			"layer": layer_idx,
			"vy": vy,
			"drift": rng.randf_range(0.4, 1.1),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	# Fines traînées de vent froid glissant au ras des troncs
	for i: int in range(16):
		_wind_wisps.append({
			"x": rng.randf_range(PLAYABLE_MIN.x, PLAYABLE_MAX.x),
			"y": rng.randf_range(130.0, 410.0),
			"vx": rng.randf_range(42.0, 76.0),
			"len": rng.randi_range(4, 8),
			"phase": rng.randf_range(0.0, TAU)
		})


func _create_portals_puzzles_and_colliders() -> void:
	# 1. Escalier de pierre Ouest redescendant vers les Grottes de Cristal (retour exact)
	_add_rect_collider(WEST_STAIRS_POS + Vector2(-42.0, 0.0), Vector2(46.0, 96.0))
	var west_portal: Portal = Portal.new()
	west_portal.name = "WestCrystalCavesPortal"
	west_portal.position = WEST_STAIRS_POS + Vector2(30.0, 22.0)
	west_portal.prompt_text = "[E] Descendre"
	west_portal.prompt_offset = Vector2(0.0, -92.0)
	west_portal.warm_theme = false
	west_portal.interaction_radius = 74.0
	west_portal.target_scene = "res://scenes/CrystalCaves.tscn"
	west_portal.target_zone = "crystal_caves"
	west_portal.use_saved_return_position = true
	west_portal.fallback_spawn_position = Vector2(1878.0, 248.0)
	west_portal.fade_duration = 0.55
	add_child(west_portal)

	# 2. Vieille scierie gelée, pile de grumes & note (sawmill_note)
	_add_rect_collider(SAWMILL_POS + Vector2(0.0, -18.0), Vector2(228.0, 62.0))
	_add_rect_collider(LOGS_POS, Vector2(96.0, 34.0))
	var sawmill_note: Interactable = Interactable.new()
	sawmill_note.name = "SawmillNoteInteractable"
	sawmill_note.position = SAWMILL_NOTE_POS
	sawmill_note.prompt_text = "[E]"
	sawmill_note.prompt_offset = Vector2(0.0, -64.0)
	sawmill_note.warm_theme = false
	sawmill_note.interaction_radius = 66.0
	sawmill_note.interacted.connect(_on_sawmill_note_interacted)
	add_child(sawmill_note)

	# 3. Écho de la scierie (flag seen_sawmill_echo)
	_sawmill_echo = EchoSilhouette.new()
	_sawmill_echo.name = "SawmillEcho"
	_sawmill_echo.position = SAWMILL_ECHO_POS
	_sawmill_echo.echo_id = "sawmill_echo"
	_sawmill_echo.one_shot_flag = SAWMILL_ECHO_FLAG
	_sawmill_echo.facing_right = true
	_sawmill_echo.trigger_radius = 280.0
	_sawmill_echo.dissolve_radius = 124.0
	_sawmill_echo.echo_triggered.connect(_on_sawmill_echo_triggered)
	add_child(_sawmill_echo)

	# 4. Base du Vieux Clocher en bois (incl. socle gravé extérieur à gauche) -> Sanctuaire des Oiseaux ([E] Monter)
	_add_rect_collider(BELL_TOWER_POS + Vector2(-28.0, -24.0), Vector2(224.0, 56.0))
	var tower_portal: Portal = Portal.new()
	tower_portal.name = "BellTowerSanctuaryPortal"
	tower_portal.position = BELL_TOWER_POS + Vector2(0.0, 28.0)
	tower_portal.prompt_text = "[E] Monter"
	tower_portal.prompt_offset = Vector2(0.0, -124.0)
	tower_portal.warm_theme = true
	tower_portal.interaction_radius = 74.0
	tower_portal.target_scene = "res://scenes/BellTowerSanctuary.tscn"
	tower_portal.target_zone = "bell_tower_sanctuary"
	tower_portal.save_current_zone = "dead_woods"
	tower_portal.return_position = BELL_TOWER_POS + Vector2(0.0, 74.0)
	tower_portal.fade_duration = 0.50
	add_child(tower_portal)

	# 5. Les 3 carillons de résonance suspendus (ResonanceChime : Petite, Grande, Moyenne — zéro lettre)
	for i: int in range(CHIME_DEFS.size()):
		var cd: Dictionary = CHIME_DEFS[i]
		var cpos: Vector2 = cd["pos"] as Vector2
		var csize: String = str(cd["size"])
		var chime: ResonanceChime = ResonanceChime.new()
		chime.name = str(cd["name"])
		chime.position = cpos
		chime.chime_size = csize
		chime.chime_index = i
		chime.solved_flag_id = CHIMES_SOLVED_FLAG
		chime.prompt_text = "[E]"
		chime.prompt_offset = Vector2(0.0, -174.0 if csize == "large" else (-82.0 if csize == "small" else -118.0))
		chime.warm_theme = false
		chime.interaction_radius = 72.0
		chime.chime_rung.connect(_on_chime_rung)
		add_child(chime)
		_chimes.append(chime)
		var post_off_x: float = -54.0 if csize == "large" else (-22.0 if csize == "small" else -35.0)
		_add_circle_collider(cpos + Vector2(post_off_x, 0.0), 12.0)

	# 6. Panneau de bois fendu devant le pont suspendu à l'Est (bridge_sign)
	_add_circle_collider(BRIDGE_SIGN_POS, 12.0)
	var bridge_sign: Interactable = Interactable.new()
	bridge_sign.name = "BridgeSignInteractable"
	bridge_sign.position = BRIDGE_SIGN_POS + Vector2(0.0, 12.0)
	bridge_sign.prompt_text = "[E]"
	bridge_sign.prompt_offset = Vector2(0.0, -78.0)
	bridge_sign.warm_theme = false
	bridge_sign.interaction_radius = 66.0
	bridge_sign.interacted.connect(_on_bridge_sign_interacted)
	add_child(bridge_sign)

	# 7. Pont Suspendu vers le Col (StaticBody2D + LockablePassage, flag dead_woods_chimes_solved)
	_bridge_collider = StaticBody2D.new()
	_bridge_collider.name = "BridgeFrostGateCollider"
	_bridge_collider.collision_layer = 1
	_bridge_collider.collision_mask = 0
	_bridge_collider.position = Vector2(BRIDGE_GATE_X, 266.0)
	var b_cs: CollisionShape2D = CollisionShape2D.new()
	var b_rect: RectangleShape2D = RectangleShape2D.new()
	b_rect.size = Vector2(36.0, 350.0)
	b_cs.shape = b_rect
	_bridge_collider.add_child(b_cs)
	_colliders_root.add_child(_bridge_collider)

	_bridge_passage = LockablePassage.new()
	_bridge_passage.name = "SuspensionBridgeGatePassage"
	_bridge_passage.position = Vector2(BRIDGE_GATE_X - 30.0, 262.0)
	_bridge_passage.prompt_text = "[E]"
	_bridge_passage.prompt_offset = Vector2(18.0, -96.0)
	_bridge_passage.warm_theme = false
	_bridge_passage.interaction_radius = 78.0
	_bridge_passage.required_flag = CHIMES_SOLVED_FLAG
	_bridge_passage.locked_dialogue_id = "dead_woods_bridge_locked"
	add_child(_bridge_passage)

	if _bridge_open:
		_disable_bridge_blocking()

	# 8. Tablier du pont suspendu au-delà du portail -> Approche du Viaduc & Voie de Triage (Renard Guide + Wagon)
	var bridge_deck: Portal = Portal.new()
	bridge_deck.name = "ColSuspensionBridgePortal"
	bridge_deck.position = BRIDGE_DECK_POS
	bridge_deck.prompt_text = "[E] Traverser"
	bridge_deck.prompt_offset = Vector2(0.0, -82.0)
	bridge_deck.warm_theme = false
	bridge_deck.interaction_radius = 78.0
	bridge_deck.target_scene = "res://scenes/ViaductApproach.tscn"
	bridge_deck.target_zone = "viaduct_approach"
	bridge_deck.save_current_zone = "dead_woods"
	bridge_deck.return_position = Vector2(1840.0, 250.0)
	bridge_deck.fallback_spawn_position = Vector2(-1940.0, 255.0)
	bridge_deck.fade_duration = 0.55
	add_child(bridge_deck)


func _disable_bridge_blocking() -> void:
	if _bridge_collider != null:
		_bridge_collider.collision_layer = 0
		for child: Node in _bridge_collider.get_children():
			if child is CollisionShape2D:
				(child as CollisionShape2D).set_deferred("disabled", true)
	if _bridge_passage != null:
		_bridge_passage.monitoring = false
		_bridge_passage.monitorable = false
		_bridge_passage.visible = false
		_bridge_passage.set_deferred("position", Vector2(-9999.0, -9999.0))


func _create_perimeter_walls() -> void:
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "DeadWoodsPerimeterWalls"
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
# ÉNIGME SILENCIEUSE DES 3 CARILLONS (Grande -> Petite -> Moyenne)
# =============================================================================
func get_chime_indicator_count() -> int:
	if _bridge_open:
		return 0
	return mini(_chime_sequence.size(), CHIME_SOLUTION.size())


func _update_chime_sequence(dt: float) -> void:
	if _bridge_open:
		_chime_inactivity_timer = 0.0
		_chime_fail_hold_timer = 0.0
		return

	if _chime_fail_hold_timer > 0.0:
		_chime_fail_hold_timer -= dt
		if _chime_fail_hold_timer <= 0.0:
			_chime_fail_hold_timer = 0.0
			_execute_chime_reset()
		return

	if not _chime_sequence.is_empty():
		_chime_inactivity_timer += dt
		if _chime_inactivity_timer >= CHIME_INACTIVITY_TIMEOUT:
			_execute_chime_reset()


func _on_chime_rung(chime_size: String, _chime_idx: int) -> void:
	if _bridge_open:
		return

	# Si une mauvaise séquence de 3 coups attendait encore son effacement, repartir proprement à 0
	if _chime_fail_hold_timer > 0.0:
		_chime_fail_hold_timer = 0.0
		_chime_sequence.clear()
		_chime_inactivity_timer = 0.0

	_chime_sequence.append(chime_size)
	_chime_inactivity_timer = 0.0
	if _chime_sequence.size() < CHIME_SOLUTION.size():
		return

	var matched: bool = true
	for k: int in range(CHIME_SOLUTION.size()):
		if _chime_sequence[k] != CHIME_SOLUTION[k]:
			matched = false
			break

	if matched:
		GameState.set_flag(CHIMES_SOLVED_FLAG, true)
		GameState.set_flag("bell_tower_solved", true)
		_chime_sequence.clear()
		_chime_inactivity_timer = 0.0
		_chime_fail_hold_timer = 0.0
		_play_bridge_unlock_cinematic()
	else:
		# Maintient les 3 points neutres 0.6s puis les fait tous disparaître d'un coup avec un bruit sourd/grave
		_chime_fail_hold_timer = CHIME_FAIL_HOLD_DURATION


func _execute_chime_reset() -> void:
	if _bridge_open:
		return
	_chime_sequence.clear()
	_chime_inactivity_timer = 0.0
	_chime_fail_hold_timer = 0.0
	for ch: ResonanceChime in _chimes:
		ch.trigger_dull_reset()
	_play_chime_reset_thud()
	AudioManager.play_sfx("sfx_brazier_fail", 0.02, -6.5)


func _play_chime_reset_thud() -> void:
	if _sfx_player == null or GameState.sfx_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var duration: float = 0.48
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var phase: float = 0.0
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var freq: float = lerpf(132.0, 68.0, t)
		phase += TAU * freq / float(sample_rate)
		var attack: float = sin(minf(1.0, t * 22.0) * PI * 0.5)
		var env: float = attack * pow(1.0 - t, 1.95)
		# Coup sourd/grave de bronze étouffé signalant le retour du compteur à 0
		var sample_f: float = (sin(phase) * 0.72 + sin(phase * 1.49) * 0.20) * env * 0.44
		var s16: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	_sfx_player.stream = wav
	_sfx_player.volume_db = -5.0
	_sfx_player.play()


func _play_bridge_unlock_cinematic() -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()

	var start_cam: Vector2 = _clamp_camera_target(_camera.get_screen_center_position() if _camera != null else _player.global_position)
	var bridge_cam: Vector2 = _clamp_camera_target(Vector2(BRIDGE_GATE_X - 40.0, 215.0))
	# Micro-feedback caméra 2-3s sans texte : vibration brisant la gangue de givre du pont Est
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": bridge_cam, "duration": 0.72},
		{"type": "call", "callable": Callable(self, "_pulse_bridge_frost")},
		{"type": "wait", "duration": 0.42},
		{"type": "call", "callable": Callable(self, "_shatter_bridge_frost")},
		{"type": "wait", "duration": 0.85},
		{"type": "pan", "target": start_cam, "duration": 0.72}
	]
	CinematicManager.play_sequence("dead_woods_bridge_open", start_cam, steps, "")


func _pulse_bridge_frost() -> void:
	_bridge_pulse_t = 1.0
	_play_bell_chord(0.90, -13.0)


func _shatter_bridge_frost() -> void:
	_bridge_shattering = true
	_bridge_crack_t = 0.0
	AudioManager.play_sfx("sfx_passage_unlock", 0.02, -1.5)
	InputHelper.rumble_unlock()

	var shard_codes: PackedInt32Array = PackedInt32Array([47, 92, 42, 46, 126, 39])
	for i: int in range(48):
		_fx_particles.append({
			"x": BRIDGE_GATE_X + randf_range(-24.0, 28.0),
			"y": randf_range(120.0, 412.0),
			"vx": randf_range(-32.0, 68.0),
			"vy": randf_range(-38.0, 22.0),
			"age": 0.0,
			"life": randf_range(0.75, 1.55),
			"code": shard_codes[randi_range(0, shard_codes.size() - 1)],
			"color": Color(0.78, 0.86, 1.04, 1.0) if (i % 3 != 0) else Color(0.96, 0.80, 0.44, 1.0),
			"gravity": 48.0
		})


func _update_bridge_shatter(dt: float) -> void:
	if _bridge_pulse_t > 0.0:
		_bridge_pulse_t = maxf(0.0, _bridge_pulse_t - dt * 1.1)
	if not _bridge_shattering:
		return
	_bridge_crack_t += dt / 0.72
	if _bridge_crack_t >= 1.0:
		_bridge_crack_t = 1.0
		_bridge_shattering = false
		_bridge_open = true
		_disable_bridge_blocking()


func _play_bell_tone(base_freq: float, duration: float, volume_db: float) -> void:
	if _sfx_player == null or GameState.sfx_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var sec: float = float(i) / float(sample_rate)
		var attack: float = sin(minf(1.0, t * 28.0) * PI * 0.5)
		var env1: float = attack * pow(1.0 - t, 1.8)
		var env2: float = attack * pow(1.0 - t, 3.2)
		# Partiels métalliques doux d'une cloche de bronze
		var sample_f: float = (
			sin(TAU * base_freq * sec) * 0.56 * env1
			+ sin(TAU * base_freq * 2.0 * sec) * 0.24 * env1
			+ sin(TAU * base_freq * 2.756 * sec) * 0.14 * env2
		) * 0.36
		var s16: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	_sfx_player.stream = wav
	_sfx_player.volume_db = volume_db
	_sfx_player.play()


func _play_bell_chord(duration: float, volume_db: float) -> void:
	if _sfx_player == null or GameState.sfx_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var freqs: PackedFloat32Array = PackedFloat32Array([220.0, 329.63, 523.25])
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var sec: float = float(i) / float(sample_rate)
		var env: float = sin(minf(1.0, t * 18.0) * PI * 0.5) * pow(1.0 - t, 1.55)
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
	_sfx_player.volume_db = volume_db
	_sfx_player.play()


# =============================================================================
# INTERACTIONS & ÉCHO DE LA SCIERIE
# =============================================================================
func _update_echo_and_bird(dt: float) -> void:
	if _sawmill_echo != null and not SceneManager.is_transitioning and not GameState.is_cinematic_active:
		_sawmill_echo.update_echo(dt, _player.global_position)

	if _bird_active:
		_bird_age += dt
		_bird_pos += _bird_vel * dt
		if _bird_age >= _bird_life:
			_bird_active = false


func _on_sawmill_echo_triggered(_echo_id: String) -> void:
	if _thought_overlay != null:
		_thought_overlay.show_thought(
			"« ...regarde la neige autour de sa flamme... elle tombe moins vite... »",
			4.8
		)


func _on_sawmill_note_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(SAWMILL_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(SAWMILL_CLUE_ID),
		GameState.get_dialogue_tag(SAWMILL_CLUE_ID, is_new)
	)


func _on_bridge_sign_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(BRIDGE_SIGN_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(BRIDGE_SIGN_CLUE_ID),
		GameState.get_dialogue_tag(BRIDGE_SIGN_CLUE_ID, is_new)
	)


func _update_contextual_thoughts() -> void:
	if _thought_overlay == null or SceneManager.is_transitioning or GameState.is_cinematic_active:
		return
	if _thought_overlay.is_showing():
		return

	var p_pos: Vector2 = _player.global_position
	if p_pos.distance_to(BELL_TOWER_POS) < 190.0 and not GameState.has_seen_thought("dead_woods_tower_near"):
		if GameState.mark_thought_seen("dead_woods_tower_near"):
			_thought_overlay.show_thought(
				"« Une lueur douce filtre tout en haut du Vieux Clocher… On y entend presque des battements d'ailes. »",
				4.8
			)


# =============================================================================
# PARTICULES & MÉTÉO (VENT OBLIQUE + MICRO-ANOMALIE -35% AUTOUR DE LA LANTERNE)
# =============================================================================
func _current_wind() -> float:
	return 2.25 + sin(_sim_time * 0.42) * 0.75 + cos(_sim_time * 0.95 + 0.6) * 0.38


func _torch_flicker() -> float:
	return clampf(0.92 + 0.08 * sin(_sim_time * 7.4) + 0.05 * cos(_sim_time * 12.6 + 0.5), 0.76, 1.12)


func _get_player_torch_world() -> Vector2:
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _update_particles(dt: float) -> void:
	var wind: float = _current_wind()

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

	# 1. Neige/givre tombant légèrement en biais (ralentit toujours de ~35% dans le rayon de la lanterne)
	for fl: Dictionary in _flakes:
		var layer_i: int = fl["layer"] as int
		var depth_s: float = 0.38 if layer_i == 0 else (0.68 if layer_i == 1 else 1.00)
		var fx: float = fl["x"] as float
		var fy: float = fl["y"] as float

		var local_s: float = 1.0
		var dx_p: float = (fx - flame_screen_cells.x) * 0.55
		var dy_p: float = fy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 132.25:
			var prox: float = 1.0 - sqrt(dp2) / 11.5
			local_s *= lerpf(1.0, 0.65, prox * prox)

		var eff_dt: float = dt * local_s
		var gust: float = sin(_sim_time * 0.85 + (fl["phase"] as float)) * (0.55 * depth_s)
		fx += (wind * 1.18 * depth_s + (fl["drift"] as float) + gust) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	# 2. Rafales basses très discrètes
	for ww: Dictionary in _wind_wisps:
		var wx: float = (ww["x"] as float) + ((ww["vx"] as float) * (0.75 + wind * 0.16)) * dt
		if wx > PLAYABLE_MAX.x + 140.0:
			wx = PLAYABLE_MIN.x - 140.0
		ww["x"] = wx

	# 3. Étincelles de la torche emportées légèrement par le vent
	if randf() < dt * 4.6:
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_w_p.x + randf_range(-4.0, 4.0),
			"y": torch_w_p.y - 6.0,
			"vx": randf_range(-4.0, 8.0),
			"vy": -randf_range(18.0, 34.0),
			"age": 0.0,
			"life": randf_range(0.45, 1.05),
			"code": spark_codes[randi_range(0, spark_codes.size() - 1)]
		})
	for i: int in range(_torch_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _torch_sparks[i]
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			_torch_sparks.remove_at(i)
		else:
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 7.0) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	# 4. Buée froide devant le voyageur
	if _sim_time - _last_breath_t >= 3.0:
		_last_breath_t = _sim_time
		var dir_x: float = 1.0 if _player.facing_right else -1.0
		for k: int in range(2):
			_breath_puffs.append({
				"x": _player.global_position.x + dir_x * (16.0 + float(k) * 5.0),
				"y": _player.global_position.y - 114.0 - float(k) * 4.0,
				"vx": dir_x * randf_range(5.0, 10.0),
				"vy": -randf_range(8.0, 14.0),
				"age": 0.0,
				"life": randf_range(1.2, 1.8)
			})
	for i: int in range(_breath_puffs.size() - 1, -1, -1):
		var bp: Dictionary = _breath_puffs[i]
		bp["age"] = (bp["age"] as float) + dt
		if (bp["age"] as float) >= (bp["life"] as float):
			_breath_puffs.remove_at(i)
		else:
			bp["x"] = (bp["x"] as float) + ((bp["vx"] as float) + wind * 5.0) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt

	# 5. Éclats FX (bris du givre sur le pont suspendu)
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

	# 1. CIEL CRÉPUSCULAIRE VIOLET/ARDOISE (~38%), LUNE VOILÉE, ÉTOILES & NUAGES FINS
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)

	# 2. SOL DE NEIGE SÈCHE GRIS-ARGENTÉ CALME + ÉCLAIRAGE TORCHE & CLOCHER
	_draw_ground_and_lighting(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	# 3. ESCALIER DES GROTTES (OUEST) & TABLIER DU PONT SUSPENDU (EST)
	_draw_west_cave_stairs(origin_cx, origin_cy, t_gx, p_gy, t_flick)
	_draw_suspension_bridge_cables(origin_cx, origin_cy)

	# 4. Y-SORT : bouleaux nus, scierie gelée, grumes, planche de réglage, Vieux Clocher, 3 carillons, panneau, portail pont, écho, joueur
	var entities: Array[Dictionary] = []
	for i: int in range(_birches.size()):
		entities.append({"y": (_birches[i]["pos"] as Vector2).y, "type": 0, "idx": i})
	entities.append({"y": SAWMILL_POS.y, "type": 1, "idx": 0})
	entities.append({"y": LOGS_POS.y, "type": 2, "idx": 0})
	entities.append({"y": TUNING_PLANK_POS.y, "type": 3, "idx": 0})
	entities.append({"y": BELL_TOWER_POS.y, "type": 4, "idx": 0})
	for i: int in range(_chimes.size()):
		entities.append({"y": _chimes[i].global_position.y, "type": 5, "idx": i})
	entities.append({"y": BRIDGE_SIGN_POS.y, "type": 6, "idx": 0})
	if not _bridge_open:
		entities.append({"y": BRIDGE_POS.y + 42.0, "type": 7, "idx": 0})
	else:
		entities.append({"y": 152.0, "type": 8, "idx": 0})
	entities.append({"y": player_pos.y, "type": 9, "idx": 0})

	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		var ei: int = ent["idx"] as int
		if et == 9:
			_canvas.mark_foreground = false
			if _sawmill_echo != null:
				_sawmill_echo.draw_on_canvas(_canvas, world_tl, _sim_time)
			_draw_player_walker(world_tl, player_pos, t_gx, torch_w.y / ch_h, t_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_dead_birch(_birches[ei], origin_cx, origin_cy, t_gx, p_gy, t_flick)
			1:
				_draw_frozen_sawmill(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			2:
				_draw_log_pile(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			3:
				_draw_bell_tuning_plank(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			4:
				_draw_old_bell_tower(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			5:
				var ch: ResonanceChime = _chimes[ei]
				var w_gx: float = ch.global_position.x / cw
				var w_gy: float = ch.global_position.y / ch_h
				var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.80)
				ch.draw_on_canvas(_canvas, origin_cx, origin_cy, _sim_time, warm)
			6:
				_draw_bridge_signpost(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			7:
				_draw_bridge_frost_gate(origin_cx, origin_cy, false)
			8:
				_draw_bridge_frost_gate(origin_cx, origin_cy, true)
	_canvas.mark_foreground = false

	# 5. INDICATEUR DISCRET DE SÉQUENCE AU-DESSUS DU CLOCHER (0 texte, 0 code couleur), OISEAU & MÉTÉO
	_draw_bell_tower_sequence_dots(origin_cx, origin_cy)
	if _bird_active:
		_draw_intro_bird(world_tl)
	_draw_weather_and_particles(world_tl, vp_size)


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

	var src_ox: int = origin_cx - _ground_cache_min_x
	var src_oy: int = origin_cy - _ground_cache_min_y
	var bx_start: int = maxi(0, -src_ox)
	var bx_end: int = mini(c_count, _ground_cache_w - src_ox)
	var by_start: int = maxi(y_start, -src_oy)
	var by_end: int = mini(r_count, _ground_cache_h - src_oy)
	if bx_start < bx_end and by_start < by_end:
		_canvas.blit_grid_region(_ground_chars, _ground_colors, _ground_cache_w, bx_start, bx_end, by_start, by_end, src_ox, src_oy)

	# Halos chauds (teintent UNIQUEMENT les glyphes existants : zéro scintillement)
	var amber_lo: Color = Color(0.86, 0.54, 0.24, 1.0)
	var amber_hi: Color = Color(1.04, 0.80, 0.44, 1.0)

	# 1. Torche du joueur
	var t_cx: int = int(round(t_gx)) - origin_cx
	var t_cy: int = int(round(p_gy)) - origin_cy
	for gy: int in range(maxi(y_start, t_cy - 15), mini(r_count, t_cy + 16)):
		var wy: int = origin_cy + gy
		var dy_n: float = (float(wy) - p_gy) / 13.5
		var row_off: int = gy * c_count
		for gx: int in range(maxi(0, t_cx - 32), mini(c_count, t_cx + 33)):
			var di: int = row_off + gx
			if _canvas.chars[di] == 32:
				continue
			var wx: int = origin_cx + gx
			var dx_n: float = (float(wx) - t_gx) / 26.0
			var d2: float = dx_n * dx_n + dy_n * dy_n
			if d2 < 2.2:
				var glow: float = exp(-d2 * 1.45) * t_flick
				if glow > 0.04:
					_canvas.fg[di] = _canvas.fg[di].lerp(amber_lo.lerp(amber_hi, clampf(glow, 0.0, 1.0)), clampf(glow * 0.74, 0.0, 0.78))

	# 2. Lueur douce de la porte du Vieux Clocher
	var bt_gx: float = BELL_TOWER_POS.x / cw
	var bt_gy: float = (BELL_TOWER_POS.y + 18.0) / ch_h
	var bt_cx: int = int(round(bt_gx)) - origin_cx
	var bt_cy: int = int(round(bt_gy)) - origin_cy
	if bt_cx + 24 >= 0 and bt_cx - 24 < c_count:
		for gy: int in range(maxi(y_start, bt_cy - 10), mini(r_count, bt_cy + 12)):
			var wy: int = origin_cy + gy
			var dy_n: float = (float(wy) - bt_gy) / 9.5
			var row_off: int = gy * c_count
			for gx: int in range(maxi(0, bt_cx - 24), mini(c_count, bt_cx + 25)):
				var di: int = row_off + gx
				if _canvas.chars[di] == 32:
					continue
				var wx: int = origin_cx + gx
				var dx_n: float = (float(wx) - bt_gx) / 19.0
				var d2: float = dx_n * dx_n + dy_n * dy_n
				if d2 < 1.9:
					var glow: float = exp(-d2 * 1.6) * 0.65
					if glow > 0.04:
						_canvas.fg[di] = _canvas.fg[di].lerp(amber_lo, glow)


func _draw_dead_birch(b_def: Dictionary, origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Bouleau mort dénudé : tronc blanc/argenté élancé + marques horizontales '-' d'écorce + branches fines nues
	var pos: Vector2 = b_def["pos"] as Vector2
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return

	var w_gx: float = pos.x / _canvas.cell_w
	var w_gy: float = pos.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.58)
	var bark_white: Color = Color(0.75, 0.78, 0.86, 1.0).lerp(Color(0.98, 0.78, 0.52, 1.0), warm)
	var bark_mark: Color = Color(0.30, 0.31, 0.42, 1.0).lerp(Color(0.62, 0.44, 0.30, 1.0), warm)
	var branch_col: Color = Color(0.58, 0.60, 0.72, 1.0).lerp(Color(0.92, 0.70, 0.46, 1.0), warm * 0.7)

	var h: int = b_def["h"] as int
	var lean: int = b_def["lean"] as int
	var bseed: int = b_def["seed"] as int

	for ry: int in range(h):
		var py: int = base_y - ry
		var x_off: int = int(round(float(ry) / float(maxi(1, h)) * float(lean)))
		var tx: int = cx + x_off

		if ry == 0:
			_canvas.put_str_char(tx - 1, py, "/", bark_mark)
			_canvas.put_str_char(tx, py, "|", bark_white)
			_canvas.put_str_char(tx + 1, py, "\\", bark_mark)
		elif ry < h - 3:
			var is_mark: bool = ((ry + bseed) % 3) == 0
			_canvas.put_str_char(tx, py, "|" if not is_mark else ":", bark_white)
			_canvas.put_str_char(tx + 1, py, "-" if is_mark else "|", bark_mark if is_mark else bark_white)

			# Branches fines nues se découpant nettement sur le ciel violet
			if ry >= h / 2 and ((ry + bseed) % 3) == 1:
				_canvas.put_str_char(tx - 1, py, "\\", branch_col)
				_canvas.put_str_char(tx - 2, py - 1, "\\", branch_col)
				if ry >= h - 6:
					_canvas.put_str_char(tx - 3, py - 2, "`", branch_col)
			if ry >= h / 2 + 1 and ((ry + bseed) % 3) == 2:
				_canvas.put_str_char(tx + 2, py, "/", branch_col)
				_canvas.put_str_char(tx + 3, py - 1, "/", branch_col)
				if ry >= h - 6:
					_canvas.put_str_char(tx + 4, py - 2, "'", branch_col)
		else:
			# Cime fine ramifiée
			var top_step: int = ry - (h - 3)
			_canvas.put_str_char(tx - top_step, py, "\\", branch_col)
			_canvas.put_str_char(tx + 1 + top_step, py, "/", branch_col)
			if top_step == 0:
				_canvas.put_str_char(tx, py, "|", bark_white)


func _draw_west_cave_stairs(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Escalier de pierre à l'Ouest sortant des Grottes de Cristal
	var cx: int = int(round(WEST_STAIRS_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(WEST_STAIRS_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -16 or cx > _canvas.cols + 16:
		return

	var w_gx: float = WEST_STAIRS_POS.x / _canvas.cell_w
	var w_gy: float = WEST_STAIRS_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.65)
	var stone: Color = Color(0.28, 0.30, 0.40, 1.0).lerp(Color(0.84, 0.58, 0.32, 1.0), warm)
	var cave_glow: Color = Color(0.22, 0.80, 0.78, 1.0) * (0.85 + 0.15 * sin(_sim_time * 2.0))

	var art: PackedStringArray = PackedStringArray([
		"  .-------.  ",
		" /###.*.###\\ ",
		"|##/=====\\##|",
		"|#| ===== |#|",
		"|#|  ===  |#|",
		"|_| .:::. |_|"
	])
	var x0: int = cx - 6
	var y0: int = base_y - art.size() + 2
	for ry: int in range(art.size()):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var is_glow: bool = (ch == "*" or ch == ":" or (ry >= 2 and ch == "="))
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, cave_glow if is_glow else stone)


func _draw_frozen_sawmill(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Vieille scierie gelée avec sa grande roue à aubes prise dans des stalactites de glace immobile
	var cx: int = int(round(SAWMILL_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SAWMILL_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -24 or cx > _canvas.cols + 24:
		return

	var w_gx: float = SAWMILL_POS.x / _canvas.cell_w
	var w_gy: float = SAWMILL_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 30.0) ** 2 + ((w_gy - p_gy) / 16.0) ** 2) * 1.3) * t_flick, 0.0, 0.65)
	var wood_lo: Color = Color(0.22, 0.18, 0.24, 1.0).lerp(Color(0.68, 0.44, 0.24, 1.0), warm)
	var wood_hi: Color = Color(0.36, 0.30, 0.36, 1.0).lerp(Color(0.88, 0.62, 0.34, 1.0), warm)
	var snow_roof: Color = Color(0.66, 0.70, 0.84, 1.0)
	var ice_col: Color = Color(0.54, 0.80, 0.98, 1.0)
	var found: bool = GameState.has_clue(SAWMILL_CLUE_ID)
	var note_col: Color = Color(0.82, 0.80, 0.70, 1.0) if found else (Color(1.16, 1.08, 0.84, 1.0) * (0.95 + 0.10 * sin(_sim_time * 2.5)))

	var art: PackedStringArray = PackedStringArray([
		"        _.-~*~-._              ",
		"     .-'~~~~~~~~~`-.           ",
		"   ./===============\\.   .---. ",
		"  /===================\\ / \\|/ \\",
		"  | == [###]  [###] == ||--O--|",
		"  | ==  ___    ___  == | \\/|\\/ ",
		"  |    | . |  |===|    |  |||  ",
		"  |____|___|__|___|____|  VVV  "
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
				if ry >= 2 and rx >= 3 and rx <= 22:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry <= 1:
				col = snow_roof
			elif rx >= 24:
				# Grande roue à aubes gelée + stalactites de glace immobile
				col = ice_col if (ry >= 6 or ch == "|" or ch == "/" or ch == "\\") else wood_hi
			elif ch == "#":
				col = wood_lo
			else:
				col = wood_hi
			_canvas.put_str_char(px, py, ch, col)

	# Petite feuille épinglée sur le levier bloqué devant la scierie (sawmill_note)
	var nx: int = int(round(SAWMILL_NOTE_POS.x / _canvas.cell_w)) - origin_cx
	var ny: int = int(round(SAWMILL_NOTE_POS.y / _canvas.cell_h)) - origin_cy
	_canvas.put_str_char(nx, ny - 1, "/", wood_hi)
	_canvas.put_str_char(nx + 1, ny - 1, "[", note_col)
	_canvas.put_str_char(nx + 2, ny - 1, "=", note_col)
	_canvas.put_str_char(nx + 3, ny - 1, "]", note_col)
	_canvas.put_str_char(nx, ny, "|", wood_lo)


func _draw_log_pile(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cx: int = int(round(LOGS_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(LOGS_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -12 or cx > _canvas.cols + 12:
		return
	var w_gx: float = LOGS_POS.x / _canvas.cell_w
	var w_gy: float = LOGS_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.65)
	var wood: Color = Color(0.32, 0.25, 0.28, 1.0).lerp(Color(0.84, 0.56, 0.30, 1.0), warm)
	var snow: Color = Color(0.66, 0.70, 0.84, 1.0)
	var art: PackedStringArray = PackedStringArray([
		"  .-~~~-.  ",
		" (o)====(o)",
		"(o)======(o)"
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 6 + rx, base_y - 2 + ry, ch, snow if ry == 0 else wood)


func _draw_bell_tuning_plank(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Indice visuel silencieux : panneau gravé dessinant directement les 3 silhouettes/tailles de cloches
	# dans l'ordre attendu : Grande -> Petite -> Moyenne (fidèle aux cloches réelles, zéro texte d'aide)
	var cx: int = int(round(TUNING_PLANK_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TUNING_PLANK_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -18 or cx > _canvas.cols + 18:
		return

	var w_gx: float = TUNING_PLANK_POS.x / _canvas.cell_w
	var w_gy: float = TUNING_PLANK_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 26.0) ** 2 + ((w_gy - p_gy) / 15.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var board_col: Color = Color(0.30, 0.25, 0.30, 1.0).lerp(Color(0.82, 0.56, 0.30, 1.0), warm)
	var glyph_col: Color = Color(0.80, 0.82, 0.92, 1.0).lerp(Color(1.06, 0.88, 0.52, 1.0), 0.35 + warm * 0.55)
	var fill_col: Color = Color(0.62, 0.64, 0.76, 1.0).lerp(Color(0.90, 0.72, 0.42, 1.0), 0.35 + warm * 0.55)

	var lines: PackedStringArray = PackedStringArray([
		".--------------------------.",
		"|   .---.                  |",
		"|  / ::: \\           .-.   |",
		"|  | ::# |    ._.   / : \\  |",
		"|  `=(O)='    (*)   ==o==  |",
		"`------------||------------'",
		"             ||             "
	])
	var sh: int = lines.size()
	var sw: int = lines[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1
	for ry: int in range(sh):
		var line: String = lines[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 4 and rx >= 1 and rx <= sw - 2:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			var is_bell: bool = (ry >= 1 and ry <= 4) and rx >= 2 and rx <= sw - 3
			var col: Color = board_col
			if is_bell:
				col = fill_col if (ch == ":" or ch == "#") else glyph_col
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, col)


func _draw_old_bell_tower(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Haute tour sombre du Vieux Clocher s'élevant dans le ciel violet + porte éclairée d'une lueur douce
	# + 3 encoches de tailles distinctes gravées sur la pierre au pied extérieur (Grande -> Petite -> Moyenne)
	var cx: int = int(round(BELL_TOWER_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BELL_TOWER_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -26 or cx > _canvas.cols + 22:
		return

	var pulse: float = 0.88 + 0.12 * sin(_sim_time * 2.2)
	var wood_dark: Color = Color(0.15, 0.13, 0.22, 1.0)
	var wood_mid: Color = Color(0.28, 0.24, 0.34, 1.0)
	var snow_col: Color = Color(0.70, 0.73, 0.86, 1.0)
	var warm_lo: Color = Color(0.84, 0.54, 0.22, 1.0) * pulse
	var warm_hi: Color = Color(1.26, 0.92, 0.44, 1.0) * pulse

	var art: PackedStringArray = PackedStringArray([
		"          ^          ",
		"         / \\         ",
		"        /~*~\\        ",
		"       /=====\\       ",
		"      |  .-.  |      ",
		"      | ( * ) |      ",
		"      |  `-'  |      ",
		"     /|=======|\\     ",
		"    / | # | # | \\    ",
		"   /==| # | # |==\\   ",
		"   |  | # | # |  |   ",
		"   |  |=======|  |   ",
		"   |  |  .-.  |  |   ",
		"   |  | |*:*| |  |   ",
		"   |__|_|*:*|_|__|   "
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
				if ry >= 4 and rx >= 6 and rx <= 14:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry <= 2:
				col = snow_col
			elif (ry == 5 and ch == "*") or (ry >= 13 and (ch == "*" or ch == ":")):
				col = warm_hi if ch == "*" else warm_lo
			elif ch == "#":
				col = wood_dark
			else:
				col = wood_mid
			_canvas.put_str_char(px, py, ch, col)

	# Socle extérieur gravé au pied gauche du Vieux Clocher : 3 encoches de tailles distinctes (Grande -> Petite -> Moyenne)
	var plinth_gx: float = (BELL_TOWER_POS.x - 84.0) / _canvas.cell_w
	var plinth_gy: float = BELL_TOWER_POS.y / _canvas.cell_h
	var plinth_warm: float = clampf(exp(-(((plinth_gx - t_gx) / 24.0) ** 2 + ((plinth_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var stone_col: Color = Color(0.28, 0.25, 0.35, 1.0).lerp(Color(0.76, 0.54, 0.32, 1.0), plinth_warm * 0.7)
	var notch_col: Color = Color(0.84, 0.85, 0.94, 1.0).lerp(Color(1.06, 0.88, 0.54, 1.0), 0.30 + plinth_warm * 0.55)
	var plinth_art: PackedStringArray = PackedStringArray([
		".-------------.",
		"| |||         |",
		"| |||     ||  |",
		"| |||  |  ||  |",
		"`-------------'"
	])
	var px0: int = x0 - 11
	var py0: int = y0 + 10
	for ry: int in range(plinth_art.size()):
		var pline: String = plinth_art[ry]
		for rx: int in range(pline.length()):
			var pch: String = pline.substr(rx, 1)
			var gx: int = px0 + rx
			var gy: int = py0 + ry
			if pch == " ":
				if ry >= 1 and ry <= 3 and rx >= 1 and rx <= pline.length() - 2:
					_canvas.clear_cell(gx, gy)
				continue
			var is_notch: bool = (ry >= 1 and ry <= 3) and (rx >= 2 and rx <= pline.length() - 3)
			_canvas.put_str_char(gx, gy, pch, notch_col if is_notch else stone_col)


func _draw_bell_tower_sequence_dots(origin_cx: int, origin_cy: int) -> void:
	# Indicateur discret de séquence au-dessus du clocher : rien à 0, puis · / · · / · · · en blanc/givre neutre
	# (zéro texte, zéro code couleur, Pure-ASCII '.' centré verticalement sur la couche flottante)
	var count: int = get_chime_indicator_count()
	if count <= 0:
		return

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var cx: int = int(round(BELL_TOWER_POS.x / cw)) - origin_cx
	var base_y: int = int(round(BELL_TOWER_POS.y / ch_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return

	var dot_row: int = base_y - 15
	if dot_row < 0 or dot_row >= _canvas.rows:
		return

	# Dégage les étoiles juste derrière les points pour une lecture calme et nette
	for oy: int in range(-1, 2):
		for ox: int in range(-4, 5):
			_canvas.clear_cell(cx + ox, dot_row + oy)

	var offsets: PackedInt32Array
	match count:
		1:
			offsets = PackedInt32Array([0])
		2:
			offsets = PackedInt32Array([-1, 1])
		_:
			offsets = PackedInt32Array([-2, 0, 2])

	var dot_col: Color = Color(1.04, 1.10, 1.22, 1.0)
	var base_sy: float = float(dot_row) * ch_h + _canvas.subpixel_offset.y - ch_h * 0.28
	for ox: int in offsets:
		var sx: float = float(cx + ox) * cw + _canvas.subpixel_offset.x
		_canvas.put_floating_char(sx, base_sy, 46, dot_col, false, false)


func _draw_bridge_signpost(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cx: int = int(round(BRIDGE_SIGN_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(BRIDGE_SIGN_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return
	var found: bool = GameState.has_clue(BRIDGE_SIGN_CLUE_ID)
	var w_gx: float = BRIDGE_SIGN_POS.x / _canvas.cell_w
	var w_gy: float = BRIDGE_SIGN_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var wood: Color = Color(0.32, 0.28, 0.36, 1.0).lerp(Color(0.86, 0.60, 0.34, 1.0), warm)
	var arrow_col: Color = Color(0.76, 0.80, 0.94, 1.0) if found else (Color(1.12, 0.98, 0.72, 1.0) * (0.95 + 0.10 * sin(_sim_time * 2.4)))

	var lines: PackedStringArray = PackedStringArray([
		" .-------. ",
		" | COL ->| ",
		" `---||--' ",
		"     ||    "
	])
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch == " ":
				continue
			var is_txt: bool = (ry == 1 and rx >= 3 and rx <= 8)
			_canvas.put_str_char(cx - 5 + rx, base_y - 3 + ry, ch, arrow_col if is_txt else wood)


func _draw_suspension_bridge_cables(origin_cx: int, origin_cy: int) -> void:
	# Câbles et planches du Pont Suspendu filant vers l'Est (vers le futur Biome 6 : La Gare du Col)
	var x_start: int = int(round(BRIDGE_GATE_X / _canvas.cell_w)) - origin_cx
	var x_end: int = int(round((PLAYABLE_MAX.x + 120.0) / _canvas.cell_w)) - origin_cx
	if x_end < 0 or x_start >= _canvas.cols:
		return

	var y_top_deck: int = int(round(212.0 / _canvas.cell_h)) - origin_cy
	var y_bot_deck: int = int(round(288.0 / _canvas.cell_h)) - origin_cy
	var cable_col: Color = Color(0.42, 0.44, 0.58, 1.0) if _bridge_open else Color(0.56, 0.78, 0.96, 1.0)
	var plank_col: Color = Color(0.32, 0.26, 0.30, 1.0)

	for gx: int in range(maxi(0, x_start), mini(_canvas.cols, x_end)):
		var dist_g: int = gx - x_start
		var sag: int = int(round(sin(minf(PI, float(dist_g) * 0.08)) * 2.0))
		_canvas.put_str_char(gx, y_top_deck - 2 + sag, "~" if (dist_g % 2 == 0) else "-", cable_col)
		_canvas.put_str_char(gx, y_bot_deck + 2 + sag, "~" if (dist_g % 2 == 0) else "-", cable_col)
		if (dist_g % 3) == 0:
			for py: int in range(y_top_deck, y_bot_deck + 1):
				_canvas.put_str_char(gx, py, "|" if (py == y_top_deck or py == y_bot_deck) else "=", plank_col)


func _draw_bridge_frost_gate(origin_cx: int, origin_cy: int, is_open_posts: bool) -> void:
	# Portail & câbles du pont pris dans une gangue de givre résonnant
	var bx: int = int(round(BRIDGE_GATE_X / _canvas.cell_w)) - origin_cx
	var y_top: int = int(round(112.0 / _canvas.cell_h)) - origin_cy
	var y_bot: int = int(round(432.0 / _canvas.cell_h)) - origin_cy
	if bx < -8 or bx > _canvas.cols + 8:
		return

	var post_col: Color = Color(0.30, 0.26, 0.34, 1.0)
	for gy: int in range(maxi(0, y_top), mini(_canvas.rows, y_top + 4)):
		for dx: int in range(-2, 3):
			_canvas.put_str_char(bx + dx, gy, "#" if absi(dx) <= 1 else "|", post_col)
	for gy: int in range(maxi(0, y_bot - 3), mini(_canvas.rows, y_bot + 1)):
		for dx: int in range(-2, 3):
			_canvas.put_str_char(bx + dx, gy, "#" if absi(dx) <= 1 else "|", post_col)

	if is_open_posts:
		return

	var crack_amt: float = _bridge_crack_t if _bridge_shattering else 0.0
	var flare: float = 1.0 + _bridge_pulse_t * 0.85
	var frost_lo: Color = Color(0.36, 0.56, 0.82, 1.0) * flare
	var frost_hi: Color = Color(0.78, 0.90, 1.12, 1.0).lerp(Color(1.06, 0.86, 0.48, 1.0), _bridge_pulse_t * 0.65)

	for gy: int in range(maxi(0, y_top + 4), mini(_canvas.rows, y_bot - 3)):
		var wy: int = origin_cy + gy
		for dx: int in range(-2, 3):
			var gx: int = bx + dx
			if gx < 0 or gx >= _canvas.cols:
				continue
			var h: int = ((wy * 37 + dx * 17) & 15)
			if crack_amt > 0.05 and float(h) / 16.0 < crack_amt * 1.2:
				continue
			var ch: String
			var col: Color
			if absi(dx) == 2:
				ch = "/" if ((wy + dx) & 1) == 0 else "\\"
				col = frost_hi
			elif dx == 0:
				ch = "|" if crack_amt < 0.2 else "*"
				col = frost_hi
			else:
				ch = "#" if (h < 7 and crack_amt < 0.35) else ":"
				col = frost_lo.lerp(frost_hi, 0.35 + 0.15 * sin(_sim_time * 2.0 + float(wy) * 0.3))
			_canvas.put_str_char(gx, gy, ch, col)


func _draw_intro_bird(world_tl: Vector2) -> void:
	var f_idx: int = int(_bird_age * 4.8) % 3
	var art: PackedStringArray = WinterfallSprites.get_owl_frame(f_idx)
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var fade_in: float = clampf(_bird_age / 0.7, 0.0, 1.0)
	var fade_out: float = clampf((_bird_life - _bird_age) / 1.0, 0.0, 1.0)
	var alpha: float = minf(fade_in, fade_out) * 0.88
	if alpha <= 0.02:
		return
	var col: Color = _canvas.get_effective_bg_color().lerp(Color(0.86, 0.88, 0.98, 1.0), alpha)
	var x0: float = (_bird_pos.x - world_tl.x) - float(art[0].length()) * cw * 0.5
	var y0: float = (_bird_pos.y - world_tl.y) - float(art.size()) * ch_h * 0.5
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

	var night_shadow: Color = Color(0.11, 0.11, 0.20, 1.0)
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
					col = base_col.lerp(night_shadow, clampf((0.42 - facing_torch) * 0.55, 0.0, 0.24))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_weather_and_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw * 2.0
	var max_y: float = vp_size.y + ch_h

	# 1. Fines traînées de vent
	for ww: Dictionary in _wind_wisps:
		var sx0: float = (ww["x"] as float) - world_tl.x
		var sy: float = (ww["y"] as float) - world_tl.y
		if sx0 < -cw * 10.0 or sx0 > max_x or sy < -ch_h or sy > max_y:
			continue
		var wlen: int = ww["len"] as int
		var alpha: float = 0.20 + 0.14 * sin(_sim_time * 1.2 + (ww["phase"] as float))
		var col: Color = Color(0.50, 0.50, 0.68, alpha)
		for k: int in range(wlen):
			if (k % 2) == 1:
				continue
			_canvas.put_floating_char(sx0 + float(k) * cw, sy, 45 if (k % 4 == 0) else 126, col, false, false)

	# 2. Étincelles de torche
	for sp: Dictionary in _torch_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.42, 1.04, 0.36, 1.0).lerp(Color(0.66, 0.26, 0.08, 0.2), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	# 3. Buée froide
	for bp: Dictionary in _breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.35 else (126 if frac < 0.72 else 46)
		var col: Color = Color(0.74, 0.78, 0.92, 0.85).lerp(Color(0.22, 0.24, 0.38, 0.0), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)

	# 4. Éclats FX (bris du givre du pont)
	for fp: Dictionary in _fx_particles:
		var sx: float = (fp["x"] as float) - world_tl.x
		var sy: float = (fp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((fp["age"] as float) / (fp["life"] as float), 0.0, 1.0)
		var base_f: Color = fp["color"] as Color
		var col: Color = base_f.lerp(Color(0.26, 0.32, 0.48, 0.0), frac)
		_canvas.put_floating_char(sx, sy, fp["code"] as int, col, false, false)

	# 5. Neige/givre oblique modérée (respecte l'option weather_density)
	var w_cfg: Dictionary = _biome["weather"] as Dictionary
	var c0: Color = w_cfg["c0"] as Color
	var c1: Color = w_cfg["c1"] as Color
	var c2: Color = w_cfg["c2"] as Color
	var base_count: float = float(w_cfg.get("count", 105))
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
