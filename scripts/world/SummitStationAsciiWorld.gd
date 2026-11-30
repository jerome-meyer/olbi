extends Node2D

## Biome 6 : L'Ascension & La Gare du Col en Pure-ASCII TrueColor (climax final, zéro HUD).
## 4 écrans de large : haute montagne nocturne bleu-ardoise (#060a16 -> #141c30, horizon ~38%, pics alpins),
## blizzard oblique maîtrisé (anomalie amplifiée à -50% dans le halo de la lanterne), rails ferrés droits,
## Gare du Col (horloge lumineuse 23:42, wagon figé, Salle d'Attente), Terrasse du Socle à l'Est avec
## traces en boucle, Bassin d'eau calme (UNIQUE reflet net du jeu), cinématique de révélation (~12s),
## choix minimaliste final et 2 fins jouables (Aube du 24 Décembre / Nuit de 23:42) -> EndingCredits.tscn.

const DEFAULT_SPAWN: Vector2 = Vector2(-2160.0, 260.0)
const HORIZON_WORLD_Y: float = 54.0

const PLAYABLE_MIN: Vector2 = Vector2(-2360.0, 114.0)
const PLAYABLE_MAX: Vector2 = Vector2(2260.0, 430.0)
const WORLD_MIN: Vector2 = Vector2(-2540.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2460.0, 560.0)

const WEST_BRIDGE_POS: Vector2 = Vector2(-2280.0, 252.0)
const SIGNAL_POST_POS: Vector2 = Vector2(-1890.0, 192.0)
const SUMMIT_SIGN_POS: Vector2 = Vector2(-1550.0, 226.0)

const STATION_POS: Vector2 = Vector2(-80.0, 148.0)
const TRAIN_POS: Vector2 = Vector2(230.0, 326.0)

const TERRACE_START_X: float = 1340.0
const REVELATION_TRIGGER_X: float = 1435.0
const BASIN_POS: Vector2 = Vector2(1590.0, 336.0)
const PEDESTAL_POS: Vector2 = Vector2(1795.0, 250.0)
const PEDESTAL_SAVE_POS: Vector2 = Vector2(1660.0, 268.0)

const REVELATION_FLAG: String = "seen_summit_revelation"
const ENDING_DAWN_FLAG: String = "ending_dawn_seen"
const ENDING_NIGHT_FLAG: String = "ending_eternal_night_seen"

const SUMMIT_SIGN_CLUE_ID: String = "summit_sign"

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _player: Player = $Player
@onready var _camera: Camera2D = $Player/Camera2D
@onready var _colliders_root: Node2D = $WorldColliders
@onready var _dialogue_box: DialogueBox = $DialogueBox

var _biome: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _sim_time: float = 0.0

var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _wind_wisps: Array[Dictionary] = []
var _torch_sparks: Array[Dictionary] = []
var _breath_puffs: Array[Dictionary] = []
var _loop_footprints: Array[Vector2] = []

var _west_portal: Portal = null
var _pedestal_interact: Interactable = null

# État cinématique & fins
var _revelation_running: bool = false
var _ending_started: bool = false
var _wind_scale: float = 1.0
var _dawn_t: float = 0.0                 # 0 = nuit polaire -> 1 = aube hivernale pâle (Fin A)
var _clock_text: String = "23:42"
var _train_windows_lit: bool = false
var _lantern_on_pedestal: bool = false
var _lantern_extinguished: bool = false
var _calm_eternal_snow: bool = false

# Compagnons animaux calmes de la Fin B (hibou & renard)
var _ending_owl_active: bool = false
var _ending_owl_pos: Vector2 = Vector2.ZERO
var _ending_owl_vel: Vector2 = Vector2.ZERO
var _ending_owl_age: float = 0.0
var _ending_fox_visible: bool = false
var _ending_fox_pos: Vector2 = Vector2(1495.0, 246.0)

# Overlay minimaliste de choix final au socle (couche 36)
var _choice_layer: CanvasLayer = null
var _choice_root: Control = null
var _choice_buttons: Array[Button] = []
var _choice_hint_label: Label = null
var _choice_selected: int = 0
var _choice_open: bool = false

var _last_breath_t: float = -10.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _thought_overlay: ThoughtOverlay = null
var _sfx_player: AudioStreamPlayer = null

# Cache statique précalculé du sol enneigé, des rails droits, du quai et de la terrasse (100% déterministe)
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
	GameState.set_current_zone("summit_station")

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -240
		_camera.limit_bottom = 520
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("summit_station")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SummitSfxPlayer"
	add_child(_sfx_player)

	_rebuild_ground_cache()
	_init_stars_particles_and_footprints()
	_create_portals_interactables_and_colliders()
	_create_perimeter_walls()
	_build_final_choice_ui()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	if _choice_open:
		GameState.is_overlay_open = false
	if _revelation_running:
		AudioManager.unduck_music(0.5)
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)
	if _sfx_player != null:
		_sfx_player.stop()
		_sfx_player.stream = null


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_choice_hint()


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	_check_revelation_trigger()
	_update_ending_companions(dt)
	_update_particles(dt)
	_update_choice_pulse()
	_render_frame()
	_canvas.present()


func _unhandled_input(event: InputEvent) -> void:
	if not _choice_open or _ending_started:
		return
	if InputHelper.is_menu_nav_pressed(event, "move_up", "ui_up"):
		_choice_selected = posmod(_choice_selected - 1, _choice_buttons.size())
		_refresh_choice_buttons()
		AudioManager.play_sfx("sfx_ui_move", 0.03, -5.0)
		get_viewport().set_input_as_handled()
	elif InputHelper.is_menu_nav_pressed(event, "move_down", "ui_down"):
		_choice_selected = posmod(_choice_selected + 1, _choice_buttons.size())
		_refresh_choice_buttons()
		AudioManager.play_sfx("sfx_ui_move", 0.03, -5.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		AudioManager.play_sfx("sfx_ui_confirm", 0.02, -3.5)
		_confirm_final_choice(_choice_selected)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		AudioManager.play_sfx("sfx_ui_cancel", 0.02, -4.5)
		_close_final_choice()
		get_viewport().set_input_as_handled()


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

	# Sol calme ~15-20%, 100% déterministe par (wx, wy), rails ferrés droits, quai & terrasse de pierre
	var snow_lo: Color = Color(0.105, 0.150, 0.245, 1.0)
	var snow_mid: Color = Color(0.165, 0.225, 0.350, 1.0)
	var snow_hi: Color = Color(0.255, 0.335, 0.485, 1.0)
	var rail_steel: Color = Color(0.320, 0.375, 0.485, 1.0)
	var rail_tie: Color = Color(0.185, 0.165, 0.195, 1.0)
	var plat_wood: Color = Color(0.225, 0.215, 0.275, 1.0)
	var plat_edge: Color = Color(0.360, 0.415, 0.545, 1.0)
	var stone_terrace: Color = Color(0.185, 0.225, 0.325, 1.0)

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

			# 1. Rails ferrés droits menant de l'Ouest vers le quai et le wagon (-2100 .. +1160)
			var on_rail_x: bool = world_x >= -2120.0 and world_x <= 1160.0
			var dy_rail: float = world_y - 344.0
			if on_rail_x and (absf(dy_rail + 12.0) <= ch_h * 0.52 or absf(dy_rail - 12.0) <= ch_h * 0.52):
				code = 61 if ((wx % 4) != 0) else 45 # = ou -
				col = rail_steel
			elif on_rail_x and absf(dy_rail) < 11.0 and posmod(wx, 5) == 0:
				code = 124 # | traverse
				col = rail_tie
			# 2. Quai en bois/pierre de la Gare du Col (-680 .. +640, y 176 .. 292)
			elif world_x >= -680.0 and world_x <= 640.0 and world_y >= 176.0 and world_y <= 292.0:
				if absf(world_y - 288.0) < ch_h * 0.7 or absf(world_y - 178.0) < ch_h * 0.7:
					code = 61 if ((wx & 1) == 0) else 45
					col = plat_edge
				elif (wy % 3 == 0) and hval < 52:
					code = 45
					col = plat_wood
				elif hval < 22:
					code = 46
					col = snow_mid
			# 3. Promontoire de pierre de la Terrasse du Socle à l'Est (x >= 1340)
			elif world_x >= TERRACE_START_X and world_x <= 2120.0 and world_y >= 146.0 and world_y <= 406.0:
				var on_rim: bool = (absf(world_x - TERRACE_START_X) < cw * 1.4 or absf(world_x - 2120.0) < cw * 1.4 or absf(world_y - 148.0) < ch_h * 0.75 or absf(world_y - 404.0) < ch_h * 0.75)
				if on_rim:
					code = 95 if ((wx + wy) & 1) == 0 else 45
					col = plat_edge
				elif hval < 36:
					code = 46 if hval < 24 else 58
					col = stone_terrace
			else:
				# Neige de haute montagne calme (15-20% max)
				var drift: float = sin(wy_f * 0.38 + sin(wx_f * 0.016) * 1.8)
				if absf(drift) > 0.90 and hval < 86:
					code = 45 if hval < 54 else 126
					col = snow_mid.lerp(snow_hi, 0.4 + 0.6 * depth_t)
				elif hval < 24:
					code = 46
					col = snow_lo.lerp(snow_mid, depth_t)
				elif hval < 36:
					code = 44
					col = snow_lo.lerp(snow_mid, 0.55)
				elif hval < 42:
					code = 95
					col = snow_hi

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			idx += 1


func _init_stars_particles_and_footprints() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6092342

	# Rares étoiles percées entre les nuages d'altitude
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 39, 42])
	for i: int in range(54):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.04, 0.72),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.40, 1.0),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	# Blizzard maîtrisé (densité modérée, flocons lisibles)
	for i: int in range(180):
		var layer_i: int = 0 if i < 78 else (1 if i < 138 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 45]) if layer_i == 0 else PackedInt32Array([46, 47, 42, 46])
		var vy: float = rng.randf_range(1.4, 2.3) if layer_i == 0 else (rng.randf_range(2.4, 3.6) if layer_i == 1 else rng.randf_range(3.6, 4.8))
		_flakes.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(0.0, 70.0),
			"layer": layer_i,
			"vy": vy,
			"drift": rng.randf_range(0.6, 1.5),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	# Fines traînées de blizzard d'altitude
	for i: int in range(18):
		_wind_wisps.append({
			"x": rng.randf_range(PLAYABLE_MIN.x, PLAYABLE_MAX.x),
			"y": rng.randf_range(120.0, 415.0),
			"vx": rng.randf_range(58.0, 96.0),
			"len": rng.randi_range(5, 9),
			"phase": rng.randf_range(0.0, TAU)
		})

	# Traces de pas en boucle entourant le socle de pierre sur la terrasse Est
	for k: int in range(18):
		var ang: float = float(k) / 18.0 * TAU
		var fp: Vector2 = PEDESTAL_POS + Vector2(cos(ang) * 108.0, sin(ang) * 52.0)
		_loop_footprints.append(fp)


func _create_portals_interactables_and_colliders() -> void:
	# 1. Retour Ouest vers l'Approche du Viaduc & Voie de Triage (tant que le choix final n'est pas engagé)
	_west_portal = Portal.new()
	_west_portal.name = "WestViaductPortal"
	_west_portal.position = WEST_BRIDGE_POS + Vector2(36.0, 8.0)
	_west_portal.prompt_text = "[E] Retour"
	_west_portal.prompt_offset = Vector2(0.0, -86.0)
	_west_portal.warm_theme = false
	_west_portal.interaction_radius = 74.0
	_west_portal.target_scene = "res://scenes/ViaductApproach.tscn"
	_west_portal.target_zone = "viaduct_approach"
	_west_portal.use_saved_return_position = true
	_west_portal.fallback_spawn_position = Vector2(1820.0, 255.0)
	_west_portal.fade_duration = 0.55
	add_child(_west_portal)

	# 2. Poteau ferroviaire & Plaque d'altitude (summit_sign)
	_add_circle_collider(SIGNAL_POST_POS, 12.0)
	_add_circle_collider(SUMMIT_SIGN_POS, 12.0)
	var summit_sign: Interactable = Interactable.new()
	summit_sign.name = "SummitSignInteractable"
	summit_sign.position = SUMMIT_SIGN_POS + Vector2(0.0, 12.0)
	summit_sign.prompt_text = "[E]"
	summit_sign.prompt_offset = Vector2(0.0, -76.0)
	summit_sign.warm_theme = false
	summit_sign.interaction_radius = 66.0
	summit_sign.interacted.connect(_on_summit_sign_interacted)
	add_child(summit_sign)

	# 3. Bâtiment de la Gare du Col -> Salle d'Attente ([E] Entrer)
	_add_rect_collider(STATION_POS + Vector2(0.0, -24.0), Vector2(310.0, 62.0))
	var station_portal: Portal = Portal.new()
	station_portal.name = "StationWaitingRoomPortal"
	station_portal.position = STATION_POS + Vector2(0.0, 26.0)
	station_portal.prompt_text = "[E] Entrer"
	station_portal.prompt_offset = Vector2(0.0, -128.0)
	station_portal.warm_theme = true
	station_portal.interaction_radius = 76.0
	station_portal.target_scene = "res://scenes/StationWaitingRoom.tscn"
	station_portal.target_zone = "station_waiting_room"
	station_portal.save_current_zone = "summit_station"
	station_portal.return_position = STATION_POS + Vector2(0.0, 74.0)
	station_portal.fade_duration = 0.50
	add_child(station_portal)

	# 4. Vieux wagon de train figé sur les rails
	_add_rect_collider(TRAIN_POS + Vector2(0.0, 6.0), Vector2(276.0, 44.0))

	# 5. Bassin d'eau de source calme & Socle de pierre ancien à l'Est
	_add_rect_collider(BASIN_POS + Vector2(0.0, 14.0), Vector2(156.0, 48.0))
	_add_circle_collider(PEDESTAL_POS, 18.0)

	_pedestal_interact = Interactable.new()
	_pedestal_interact.name = "AncientPedestalInteractable"
	_pedestal_interact.position = PEDESTAL_POS + Vector2(-10.0, 12.0)
	_pedestal_interact.prompt_text = "[E] Examiner le socle"
	_pedestal_interact.prompt_offset = Vector2(0.0, -84.0)
	_pedestal_interact.warm_theme = true
	_pedestal_interact.interaction_radius = 84.0
	_pedestal_interact.interacted.connect(_on_pedestal_interacted)
	add_child(_pedestal_interact)


func _create_perimeter_walls() -> void:
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "SummitPerimeterWalls"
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
# CINÉMATIQUE DE RÉVÉLATION (~12s) & CHOIX FINAL (2 FINS JOUABLES)
# =============================================================================
func _check_revelation_trigger() -> void:
	if _revelation_running or _ending_started or GameState.is_cinematic_active or SceneManager.is_transitioning:
		return
	if GameState.has_flag(REVELATION_FLAG):
		return
	if _player.global_position.x >= REVELATION_TRIGGER_X:
		_start_revelation_cinematic()


func _start_revelation_cinematic() -> void:
	if _revelation_running:
		return
	_revelation_running = true
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()

	# Place doucement le voyageur face au bassin d'eau claire pour un reflet net inoubliable
	_player.teleport_to(Vector2(BASIN_POS.x, 266.0))
	_player.facing_right = true

	var tw_wind: Tween = create_tween()
	tw_wind.tween_property(self, "_wind_scale", 0.08, 1.8)
	# Baisse douce de la musique de quelques dB pour laisser respirer la révélation
	AudioManager.duck_music(-7.5, 1.4)

	var lines: PackedStringArray = GameState.get_dialogue_lines("revelation_lines")
	var l0: String = lines[0] if lines.size() > 0 else "Dans l'eau calme, ton reflet est net : la même silhouette, la même lanterne."
	var l1: String = lines[1] if lines.size() > 1 else "Il n'y a jamais eu de Veilleur au Col — c'est toi qui as figé 23:42."
	var l2: String = lines[2] if lines.size() > 2 else "Le choc t'a tout fait oublier... mais la flamme est toujours entre tes mains."

	var start_cam: Vector2 = _clamp_camera_target(Vector2(BASIN_POS.x + 20.0, 240.0))
	var basin_cam: Vector2 = _clamp_camera_target(Vector2(BASIN_POS.x + 10.0, 260.0))
	var pedestal_cam: Vector2 = _clamp_camera_target(Vector2(PEDESTAL_POS.x - 10.0, 240.0))
	var steps: Array[Dictionary] = [
		{"type": "pan", "target": basin_cam, "duration": 1.3},
		{"type": "caption", "text": l0, "duration": 3.4},
		{"type": "pan", "target": pedestal_cam, "duration": 1.4},
		{"type": "call", "callable": Callable(self, "_revelation_climax_haptic")},
		{"type": "caption", "text": l1, "duration": 3.4},
		{"type": "pan", "target": basin_cam, "duration": 1.2},
		{"type": "caption", "text": l2, "duration": 3.2},
		{"type": "call", "callable": Callable(self, "_on_revelation_completed")}
	]
	CinematicManager.play_sequence("summit_revelation", start_cam, steps, REVELATION_FLAG)


func _revelation_climax_haptic() -> void:
	InputHelper.rumble_unlock()


func _on_revelation_completed() -> void:
	_revelation_running = false
	AudioManager.unduck_music(2.0)
	var tw_wind: Tween = create_tween()
	tw_wind.tween_property(self, "_wind_scale", 0.45, 1.5)
	# Sauvegarde auto juste devant le socle pour permettre via [ CONTINUER ] de rejouer l'autre fin
	GameState.set_flag(REVELATION_FLAG, true)
	GameState.last_scene_path = "res://scenes/SummitStation.tscn"
	GameState.last_player_pos = PEDESTAL_SAVE_POS
	GameState.save_game(false)


func _on_summit_sign_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var is_new: bool = GameState.register_clue(SUMMIT_SIGN_CLUE_ID)
	_dialogue_box.open_dialogue(
		GameState.get_dialogue_lines(SUMMIT_SIGN_CLUE_ID),
		GameState.get_dialogue_tag(SUMMIT_SIGN_CLUE_ID, is_new)
	)


func _on_pedestal_interacted(_player_node: Node) -> void:
	if _ending_started or _revelation_running:
		return
	if not GameState.has_flag(REVELATION_FLAG):
		_start_revelation_cinematic()
		return
	_open_final_choice()


func _build_final_choice_ui() -> void:
	_choice_layer = CanvasLayer.new()
	_choice_layer.name = "FinalChoiceLayer"
	_choice_layer.layer = 36
	_choice_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_choice_layer)

	_choice_root = Control.new()
	_choice_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_root.visible = false
	_choice_layer.add_child(_choice_root)

	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.012, 0.018, 0.036, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_root.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 260)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.024, 0.036, 0.068, 0.97)
	style.border_color = Color(0.56, 0.68, 0.84, 0.75)
	style.set_border_width_all(1)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 26
	style.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var title: Label = Label.new()
	title.text = "──  L E   S O C L E   D U   C O L  ──"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(title, AsciiPalette.LARGE_FONT_SIZE - 2, AsciiPalette.COLD_TEXT)
	vbox.add_child(title)

	var prompt: Label = Label.new()
	prompt.text = "La flamme vacille au-dessus de la pierre vide. L'horloge attend 23:43."
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(prompt, AsciiPalette.SMALL_FONT_SIZE + 1, AsciiPalette.COLD_MUTED)
	vbox.add_child(prompt)

	var labels: Array[String] = [
		"Éteindre la lanterne   ·   Laisser venir l'aube du 24 décembre",
		"Garder la flamme       ·   Préserver la nuit de 23h42"
	]
	for i: int in range(labels.size()):
		var btn: Button = Button.new()
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.set_meta("base_text", labels[i])
		btn.add_theme_font_override("font", AsciiPalette.get_font())
		btn.add_theme_font_size_override("font_size", AsciiPalette.DEFAULT_FONT_SIZE)
		btn.add_theme_color_override("font_color", AsciiPalette.COLD_TEXT)
		btn.add_theme_color_override("font_hover_color", AsciiPalette.COLD_GLOW_ACCENT)
		btn.add_theme_color_override("font_pressed_color", AsciiPalette.COLD_GLOW_ACCENT)
		btn.pressed.connect(_confirm_final_choice.bind(i))
		vbox.add_child(btn)
		_choice_buttons.append(btn)

	_choice_hint_label = Label.new()
	_choice_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_choice_hint_label, AsciiPalette.SMALL_FONT_SIZE - 1, AsciiPalette.COLD_MUTED)
	vbox.add_child(_choice_hint_label)
	_refresh_choice_hint()


func _refresh_choice_hint() -> void:
	if _choice_hint_label == null:
		return
	if InputHelper.is_using_gamepad:
		_choice_hint_label.text = "Stick / D-Pad ↑↓ : choisir   ·   [A] : confirmer   ·   [B] : reculer"
	else:
		_choice_hint_label.text = "Z / S ou ↑ / ↓ : choisir   ·   Entrée / E : confirmer   ·   Échap : reculer"


func _open_final_choice() -> void:
	_choice_open = true
	_choice_selected = 0
	GameState.is_overlay_open = true
	_refresh_choice_buttons()
	_choice_root.visible = true


func _close_final_choice() -> void:
	_choice_open = false
	GameState.is_overlay_open = false
	_choice_root.visible = false


func _refresh_choice_buttons() -> void:
	for i: int in range(_choice_buttons.size()):
		var b: Button = _choice_buttons[i]
		var base_txt: String = str(b.get_meta("base_text", ""))
		b.text = (">  [ %s ]" % base_txt) if i == _choice_selected else ("     %s" % base_txt)


func _update_choice_pulse() -> void:
	if not _choice_open:
		return
	var pulse: float = 1.0 + sin(_sim_time * 3.0) * 0.08
	for i: int in range(_choice_buttons.size()):
		_choice_buttons[i].modulate = Color(1.18 * pulse, 1.32 * pulse, 1.52 * pulse, 1.0) if i == _choice_selected else Color(0.82, 0.86, 0.94, 1.0)


func _confirm_final_choice(choice_idx: int) -> void:
	if _ending_started:
		return
	_close_final_choice()
	_ending_started = true
	if _west_portal != null:
		_west_portal.monitoring = false
	if _pedestal_interact != null:
		_pedestal_interact.monitoring = false

	if choice_idx == 0:
		_play_ending_dawn()
	else:
		_play_ending_eternal_night()


func _play_ending_dawn() -> void:
	# FIN A : L'AUBE DU 24 DÉCEMBRE (~12s)
	GameState.active_ending_id = "dawn"
	GameState.record_ending_unlocked(
		ENDING_DAWN_FLAG,
		"res://scenes/SummitStation.tscn",
		"summit_station",
		PEDESTAL_SAVE_POS
	)

	_player.teleport_to(Vector2(PEDESTAL_POS.x - 42.0, PEDESTAL_POS.y + 18.0))
	_player.facing_right = true

	var start_cam: Vector2 = _clamp_camera_target(Vector2(PEDESTAL_POS.x - 40.0, 220.0))
	var station_cam: Vector2 = _clamp_camera_target(Vector2(80.0, 210.0))
	var steps: Array[Dictionary] = [
		{"type": "call", "callable": Callable(self, "_ending_a_extinguish_lantern")},
		{"type": "wait", "duration": 2.4},
		{"type": "caption", "text": "La flamme s'éteint sans un bruit. La neige reprend enfin sa chute ordinaire.", "duration": 2.8},
		{"type": "pan", "target": station_cam, "duration": 2.6},
		{"type": "call", "callable": Callable(self, "_ending_a_tick_clock_2343")},
		{"type": "wait", "duration": 1.15},
		{"type": "call", "callable": Callable(self, "_ending_a_dawn_0615")},
		{"type": "caption", "text": "Dans la vallée, le givre cède. Le matin du 24 décembre commence à peine.", "duration": 3.0},
		{"type": "call", "callable": Callable(self, "_go_to_ending_credits")}
	]
	CinematicManager.play_sequence("ending_dawn", start_cam, steps, "")


func _ending_a_extinguish_lantern() -> void:
	_lantern_on_pedestal = true
	_lantern_extinguished = true
	_play_chime_tone(440.0, 293.66, 1.1, -15.0)
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "_dawn_t", 1.0, 8.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "_wind_scale", 0.35, 3.2)


func _ending_a_tick_clock_2343() -> void:
	_clock_text = "23:43"
	AudioManager.play_sfx("sfx_clock_tick", 0.0, -1.0)


func _ending_a_dawn_0615() -> void:
	_clock_text = "06:15"
	_train_windows_lit = true
	AudioManager.play_sfx("sfx_passage_unlock", 0.02, -3.5)


func _play_ending_eternal_night() -> void:
	# FIN B : LA NUIT DE 23:42 (~12s)
	GameState.active_ending_id = "eternal_night"
	GameState.record_ending_unlocked(
		ENDING_NIGHT_FLAG,
		"res://scenes/SummitStation.tscn",
		"summit_station",
		PEDESTAL_SAVE_POS
	)

	_player.teleport_to(Vector2(PEDESTAL_POS.x - 42.0, PEDESTAL_POS.y + 18.0))
	_player.facing_right = true

	var start_cam: Vector2 = _clamp_camera_target(Vector2(PEDESTAL_POS.x - 60.0, 220.0))
	var west_terrace_cam: Vector2 = _clamp_camera_target(Vector2(1440.0, 220.0))
	var alone_word: String = "Seule" if GameState.player_gender == "femme" else "Seul"
	var steps: Array[Dictionary] = [
		{"type": "call", "callable": Callable(self, "_ending_b_calm_blizzard")},
		{"type": "wait", "duration": 2.3},
		{"type": "caption", "text": "La tempête s'apaise autour de ta flamme. Le temps reste posé sur 23h42.", "duration": 3.0},
		{"type": "call", "callable": Callable(self, "_ending_b_turn_toward_forest")},
		{"type": "pan", "target": west_terrace_cam, "duration": 3.2},
		{"type": "caption", "text": "%s avec la neige lente, les feux tièdes et les bêtes... personne ne partira jamais." % alone_word, "duration": 3.2},
		{"type": "call", "callable": Callable(self, "_go_to_ending_credits")}
	]
	CinematicManager.play_sequence("ending_eternal_night", start_cam, steps, "")


func _ending_b_calm_blizzard() -> void:
	_calm_eternal_snow = true
	_ending_fox_visible = true
	_play_chime_tone(329.63, 392.00, 1.2, -15.0)
	var tw: Tween = create_tween()
	tw.tween_property(self, "_wind_scale", 0.12, 1.4)
	_ending_owl_active = true
	_ending_owl_age = 0.0
	_ending_owl_pos = Vector2(1980.0, -78.0)
	_ending_owl_vel = Vector2(-115.0, 8.0)


func _ending_b_turn_toward_forest() -> void:
	_player.facing_right = false
	var tw: Tween = create_tween()
	tw.tween_property(_player, "global_position", Vector2(1540.0, 266.0), 3.4).set_trans(Tween.TRANS_SINE)


func _go_to_ending_credits() -> void:
	SceneManager.transition_to("res://scenes/EndingCredits.tscn", "", null, 0.85)


func _play_chime_tone(freq_a: float, freq_b: float, duration: float, volume_db: float) -> void:
	if _sfx_player == null or GameState.ambient_volume <= 0.01:
		return
	var sample_rate: int = 22050
	var sample_count: int = maxi(64, int(duration * float(sample_rate)))
	var data: PackedByteArray = PackedByteArray()
	data.resize(sample_count * 2)
	var phase: float = 0.0
	for i: int in range(sample_count):
		var t: float = float(i) / float(sample_count)
		var f: float = lerpf(freq_a, freq_b, t)
		phase += TAU * f / float(sample_rate)
		var env: float = sin(minf(1.0, t * 14.0) * PI * 0.5) * pow(1.0 - t, 1.7)
		var sample_f: float = (sin(phase) * 0.62 + sin(phase * 2.0) * 0.22) * env * 0.34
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
# PARTICULES & MÉTÉO (BLIZZARD MAÎTRISÉ + ANOMALIE -50% AUTOUR DE LA LANTERNE)
# =============================================================================
func _current_wind() -> float:
	if _calm_eternal_snow:
		return 0.35 + sin(_sim_time * 0.25) * 0.15
	return (3.15 + sin(_sim_time * 0.50) * 0.85 + cos(_sim_time * 1.12) * 0.40) * _wind_scale


func _torch_flicker() -> float:
	if _lantern_extinguished:
		return 0.0
	return clampf(0.92 + 0.08 * sin(_sim_time * 7.6) + 0.05 * cos(_sim_time * 13.0), 0.76, 1.12)


func _get_player_torch_world() -> Vector2:
	if _lantern_on_pedestal:
		return PEDESTAL_POS + Vector2(0.0, -34.0)
	var offset_x: float = 36.0 if _player.facing_right else -36.0
	return _player.visual_position + Vector2(offset_x, -124.0)


func _update_ending_companions(dt: float) -> void:
	if _ending_owl_active:
		_ending_owl_age += dt
		_ending_owl_pos += _ending_owl_vel * dt
		if _ending_owl_age >= 9.0:
			_ending_owl_active = false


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

	# 1. Blizzard maîtrisé + ANOMALIE AMPLIFIÉE (~50% ralentissement autour de la lanterne tant qu'elle brûle)
	for fl: Dictionary in _flakes:
		var layer_i: int = fl["layer"] as int
		var depth_s: float = 0.36 if layer_i == 0 else (0.68 if layer_i == 1 else 1.00)
		var fx: float = fl["x"] as float
		var fy: float = fl["y"] as float

		var local_s: float = 0.52 if _calm_eternal_snow else 1.0
		if not _lantern_extinguished:
			var dx_p: float = (fx - flame_screen_cells.x) * 0.55
			var dy_p: float = fy - flame_screen_cells.y
			var dp2: float = dx_p * dx_p + dy_p * dy_p
			if dp2 < 169.0: # Rayon généreux pour un déclic visuel clair avant la révélation
				var prox: float = 1.0 - sqrt(dp2) / 13.0
				local_s *= lerpf(1.0, 0.50, prox * prox)

		var eff_dt: float = dt * local_s
		var gust: float = sin(_sim_time * 0.90 + (fl["phase"] as float)) * (0.45 * depth_s)
		fx += (wind * 1.15 * depth_s + (fl["drift"] as float) * _wind_scale + gust) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	# 2. Rafales basses (s'effacent quand le vent tombe)
	for ww: Dictionary in _wind_wisps:
		var wx: float = (ww["x"] as float) + ((ww["vx"] as float) * maxf(0.10, _wind_scale)) * dt
		if wx > PLAYABLE_MAX.x + 140.0:
			wx = PLAYABLE_MIN.x - 140.0
		ww["x"] = wx

	# 3. Étincelles de la torche (uniquement tant que la flamme brûle)
	if (not _lantern_extinguished) and randf() < dt * 4.5:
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
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 6.0) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

	# 4. Buée froide
	if _sim_time - _last_breath_t >= 3.2:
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
			bp["x"] = (bp["x"] as float) + ((bp["vx"] as float) + wind * 4.0) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt


# =============================================================================
# RENDU PURE-ASCII TRUECOLOR (AVEC TRANSITION D'AUBE FIN A & REFLET NET DU BASSIN)
# =============================================================================
func _compute_dawn_bg_color() -> Color:
	var night_bg: Color = Color(0.020, 0.035, 0.086, 1.0) # #050916
	if _dawn_t <= 0.001:
		return night_bg
	var indigo: Color = Color(0.085, 0.095, 0.220, 1.0)
	var icy_rose: Color = Color(0.240, 0.165, 0.265, 1.0)
	var soft_gold: Color = Color(0.320, 0.245, 0.215, 1.0)
	if _dawn_t < 0.35:
		return night_bg.lerp(indigo, _dawn_t / 0.35)
	if _dawn_t < 0.72:
		return indigo.lerp(icy_rose, (_dawn_t - 0.35) / 0.37)
	return icy_rose.lerp(soft_gold, (_dawn_t - 0.72) / 0.28)


func _render_frame() -> void:
	_canvas.clear()
	_canvas.bg_color = _compute_dawn_bg_color()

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

	# 1. CIEL DE HAUTE MONTAGNE (~38%, PICS ALPINS ACÉRÉS) + GLISSEMENT VERS L'AUBE EN FIN A
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)
	if _dawn_t > 0.02:
		_apply_dawn_sky_tint(origin_cy)

	# 2. SOL ENNEIGÉ CALME, RAILS FERRÉS DROITS, QUAI & TERRASSE + ÉCLAIRAGE TORCHE
	_draw_ground_and_lighting(origin_cx, origin_cy, t_gx, p_gy, t_flick)

	# 3. TRACES EN BOUCLE AUTOUR DU SOCLE & BASSIN D'EAU CALME (AVEC REFLET NET DU JOUEUR !)
	_draw_looping_footprints(origin_cx, origin_cy)
	_draw_clear_spring_basin(origin_cx, origin_cy, player_pos, t_flick)
	_draw_west_bridge_entry(origin_cx, origin_cy)

	# 4. Y-SORT : poteau signal, plaque d'altitude, bâtiment Gare du Col (horloge 23:42), wagon, socle, renard Fin B, joueur
	var entities: Array[Dictionary] = [
		{"y": SIGNAL_POST_POS.y, "type": 0},
		{"y": SUMMIT_SIGN_POS.y, "type": 1},
		{"y": STATION_POS.y, "type": 2},
		{"y": TRAIN_POS.y, "type": 3},
		{"y": PEDESTAL_POS.y, "type": 4},
		{"y": player_pos.y, "type": 6}
	]
	if _ending_fox_visible:
		entities.append({"y": _ending_fox_pos.y, "type": 5})

	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 6:
			_canvas.mark_foreground = false
			_draw_player_walker(world_tl, player_pos, t_gx, torch_w.y / ch_h, t_flick)
			after_player = true
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_signal_post(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			1:
				_draw_summit_sign(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			2:
				_draw_col_station_building(origin_cx, origin_cy)
			3:
				_draw_frozen_train_car(origin_cx, origin_cy)
			4:
				_draw_ancient_pedestal(origin_cx, origin_cy, t_gx, p_gy, t_flick)
			5:
				_draw_ending_fox(origin_cx, origin_cy)
	_canvas.mark_foreground = false

	# 5. HIBOU FIN B & PARTICULES DE BLIZZARD MAÎTRISÉ
	if _ending_owl_active:
		_draw_ending_owl(world_tl)
	_draw_weather_and_particles(world_tl, vp_size)


func _apply_dawn_sky_tint(origin_cy: int) -> void:
	var horizon_row: int = mini(_canvas.rows, int(floor(HORIZON_WORLD_Y / _canvas.cell_h)) - origin_cy)
	var rose_gold: Color = Color(0.95, 0.72, 0.54, 1.0).lerp(Color(1.00, 0.88, 0.62, 1.0), clampf((_dawn_t - 0.5) * 2.0, 0.0, 1.0))
	var c_count: int = _canvas.cols
	for gy: int in range(maxi(0, horizon_row)):
		var row_off: int = gy * c_count
		var grad: float = clampf(float(gy) / float(maxi(1, horizon_row)), 0.0, 1.0)
		for gx: int in range(c_count):
			var di: int = row_off + gx
			if _canvas.chars[di] != 32:
				_canvas.fg[di] = _canvas.fg[di].lerp(rose_gold, _dawn_t * (0.45 + 0.45 * grad))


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

	# Teinte douce d'aube sur la neige en Fin A
	if _dawn_t > 0.02:
		var dawn_snow: Color = Color(0.86, 0.72, 0.64, 1.0)
		for gy: int in range(y_start, r_count):
			var row_off: int = gy * c_count
			for gx: int in range(c_count):
				var di: int = row_off + gx
				if _canvas.chars[di] != 32:
					_canvas.fg[di] = _canvas.fg[di].lerp(dawn_snow, _dawn_t * 0.48)

	# Halo chaud de la torche (si allumée) sur glyphes existants uniquement
	var amber_lo: Color = Color(0.88, 0.54, 0.22, 1.0)
	var amber_hi: Color = Color(1.04, 0.80, 0.44, 1.0)
	if not _lantern_extinguished:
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
						_canvas.fg[di] = _canvas.fg[di].lerp(amber_lo.lerp(amber_hi, clampf(glow, 0.0, 1.0)), clampf(glow * 0.76, 0.0, 0.80))

	# Lueur douce devant la porte de la Gare du Col
	var st_gx: float = STATION_POS.x / cw
	var st_gy: float = (STATION_POS.y + 24.0) / ch_h
	var st_cx: int = int(round(st_gx)) - origin_cx
	var st_cy: int = int(round(st_gy)) - origin_cy
	if st_cx + 26 >= 0 and st_cx - 26 < c_count:
		for gy: int in range(maxi(y_start, st_cy - 10), mini(r_count, st_cy + 12)):
			var wy: int = origin_cy + gy
			var dy_n: float = (float(wy) - st_gy) / 9.5
			var row_off: int = gy * c_count
			for gx: int in range(maxi(0, st_cx - 26), mini(c_count, st_cx + 27)):
				var di: int = row_off + gx
				if _canvas.chars[di] == 32:
					continue
				var wx: int = origin_cx + gx
				var dx_n: float = (float(wx) - st_gx) / 21.0
				var d2: float = dx_n * dx_n + dy_n * dy_n
				if d2 < 1.9:
					var glow: float = exp(-d2 * 1.6) * 0.65
					if glow > 0.04:
						_canvas.fg[di] = _canvas.fg[di].lerp(amber_lo, glow)


func _draw_looping_footprints(origin_cx: int, origin_cy: int) -> void:
	var fp_col: Color = Color(0.28, 0.36, 0.52, 1.0).lerp(Color(0.76, 0.66, 0.58, 1.0), _dawn_t * 0.5)
	for i: int in range(_loop_footprints.size()):
		var p: Vector2 = _loop_footprints[i]
		var gx: int = int(round(p.x / _canvas.cell_w)) - origin_cx
		var gy: int = int(round(p.y / _canvas.cell_h)) - origin_cy
		_canvas.put_str_char(gx, gy, "o" if (i % 2 == 0) else ".", fp_col)


func _draw_clear_spring_basin(origin_cx: int, origin_cy: int, player_pos: Vector2, t_flick: float) -> void:
	# BASSIN D'EAU DE SOURCE PARFAITEMENT CALME ET NON GELÉ — UNIQUE REFLET NET DU JEU !
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var cx: int = int(round(BASIN_POS.x / cw)) - origin_cx
	var cy: int = int(round(BASIN_POS.y / ch_h)) - origin_cy
	if cx < -24 or cx > _canvas.cols + 24:
		return

	var rx_c: int = 12
	var ry_c: int = 5
	var rim_col: Color = Color(0.36, 0.44, 0.58, 1.0).lerp(Color(0.84, 0.72, 0.58, 1.0), _dawn_t * 0.6)
	var water_dark: Color = Color(0.05, 0.12, 0.22, 1.0).lerp(Color(0.28, 0.22, 0.30, 1.0), _dawn_t * 0.6)
	var water_glint: Color = Color(0.24, 0.44, 0.64, 1.0).lerp(Color(0.92, 0.76, 0.58, 1.0), _dawn_t * 0.6)

	for dy: int in range(-ry_c, ry_c + 1):
		for dx: int in range(-rx_c, rx_c + 1):
			var nx: float = float(dx) / float(rx_c)
			var ny: float = float(dy) / float(ry_c)
			var r2: float = nx * nx + ny * ny
			var px: int = cx + dx
			var py: int = cy + dy
			if r2 <= 0.86:
				_canvas.clear_cell(px, py)
				if ((dx + dy * 3) % 11) == 0 and absf(ny) > 0.45:
					_canvas.put_str_char(px, py, "-", water_dark)
			elif r2 <= 1.08:
				var ch: String = "o" if ((dx + dy) % 3 == 0) else ("_" if absi(dy) >= ry_c - 1 else ":")
				_canvas.put_str_char(px, py, ch, rim_col)

	# Petit miroitement calme sur les bords de l'eau claire
	var shimmer_x: int = int(round(sin(_sim_time * 0.7) * 2.0))
	_canvas.put_str_char(cx - 8 + shimmer_x, cy - 2, "~", water_glint * 0.65)
	_canvas.put_str_char(cx + 7 - shimmer_x, cy + 2, "~", water_glint * 0.65)

	# REFLET NET ET NON BROUILLÉ DU VOYAGEUR DANS L'EAU CALME (dès qu'il est près du bassin)
	if player_pos.distance_to(BASIN_POS) < 220.0:
		var pair: Array = WinterfallSprites.get_walker_frame(_player.facing_right, _player.is_moving, _player.walk_frame_idx, GameState.player_gender)
		var art: PackedStringArray = pair[0] as PackedStringArray
		var mask: PackedStringArray = pair[1] as PackedStringArray
		var palette: Dictionary = WinterfallSprites.get_walker_palette(GameState.player_gender)
		var sh: int = art.size()
		var sw: int = art[0].length()
		var p_cx: int = int(round(player_pos.x / cw)) - origin_cx
		var ref_x0: int = clampi(p_cx - sw / 2, cx - rx_c + 2, cx + rx_c - sw - 1)
		var ref_y0: int = cy - ry_c + 1

		for ry: int in range(mini(sh, ry_c * 2 - 1)):
			# Miroir vertical net : les pieds près du bord haut, la tête et la lanterne en bas du bassin
			var src_ry: int = sh - 1 - ry
			var line: String = art[src_ry]
			var mline: String = mask[src_ry]
			var py: int = ref_y0 + ry
			for rx: int in range(sw):
				var ch: String = line.substr(rx, 1)
				var zone: String = mline.substr(rx, 1)
				if ch == " ":
					continue
				if _lantern_extinguished and (zone == "F" or zone == "T"):
					continue
				var px: int = ref_x0 + rx
				var nx: float = float(px - cx) / float(rx_c)
				var ny: float = float(py - cy) / float(ry_c)
				if nx * nx + ny * ny > 0.84:
					continue
				var base_c: Color = palette.get(zone, palette["M"]) as Color
				if zone == "F":
					base_c = Color(1.15, 0.84, 0.30, 1.0) * maxf(0.7, t_flick)
				else:
					# Reflet net teinté très légèrement par la profondeur de l'eau claire (100% reconnaissable !)
					base_c = base_c.lerp(Color(0.56, 0.74, 0.94, 1.0), 0.24) * 0.88
				_canvas.put_str_char(px, py, ch, base_c)


func _draw_west_bridge_entry(origin_cx: int, origin_cy: int) -> void:
	var x_end: int = int(round((WEST_BRIDGE_POS.x + 56.0) / _canvas.cell_w)) - origin_cx
	var x_start: int = maxi(0, x_end - 22)
	if x_end < 0 or x_start >= _canvas.cols:
		return
	var y_top: int = int(round(216.0 / _canvas.cell_h)) - origin_cy
	var y_bot: int = int(round(288.0 / _canvas.cell_h)) - origin_cy
	var cable_col: Color = Color(0.46, 0.54, 0.70, 1.0)
	var plank_col: Color = Color(0.32, 0.28, 0.34, 1.0)
	for gx: int in range(x_start, mini(_canvas.cols, x_end)):
		_canvas.put_str_char(gx, y_top - 1, "~" if (gx % 2 == 0) else "-", cable_col)
		_canvas.put_str_char(gx, y_bot + 1, "~" if (gx % 2 == 0) else "-", cable_col)
		if (gx % 3) == 0:
			for py: int in range(y_top, y_bot + 1):
				_canvas.put_str_char(gx, py, "|" if (py == y_top or py == y_bot) else "=", plank_col)


func _draw_signal_post(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cx: int = int(round(SIGNAL_POST_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SIGNAL_POST_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return
	var w_gx: float = SIGNAL_POST_POS.x / _canvas.cell_w
	var w_gy: float = SIGNAL_POST_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.65)
	var iron: Color = Color(0.34, 0.40, 0.52, 1.0).lerp(Color(0.84, 0.58, 0.32, 1.0), warm)
	var lamp: Color = Color(0.95, 0.42, 0.30, 1.0) * (0.75 + 0.25 * sin(_sim_time * 1.8))
	var art: PackedStringArray = PackedStringArray([
		"  .-.===\\",
		"  |*|   |",
		"   |    ",
		"   |    ",
		"   |    ",
		"  /|\\   "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 3 + rx, base_y - 5 + ry, ch, lamp if ch == "*" else iron)


func _draw_summit_sign(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	var cx: int = int(round(SUMMIT_SIGN_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(SUMMIT_SIGN_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return
	var found: bool = GameState.has_clue(SUMMIT_SIGN_CLUE_ID)
	var w_gx: float = SUMMIT_SIGN_POS.x / _canvas.cell_w
	var w_gy: float = SUMMIT_SIGN_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.72)
	var metal: Color = Color(0.36, 0.42, 0.56, 1.0).lerp(Color(0.86, 0.62, 0.34, 1.0), warm)
	var txt: Color = Color(0.78, 0.86, 0.96, 1.0) if found else (Color(1.14, 1.02, 0.76, 1.0) * (0.95 + 0.10 * sin(_sim_time * 2.5)))
	var lines: PackedStringArray = PackedStringArray([
		".---------.",
		"|  1840m  |",
		"`---||----'",
		"    ||     "
	])
	for ry: int in range(lines.size()):
		for rx: int in range(lines[ry].length()):
			var ch: String = lines[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 5 + rx, base_y - 3 + ry, ch, txt if (ry == 1 and rx >= 3 and rx <= 7) else metal)


func _draw_col_station_building(origin_cx: int, origin_cy: int) -> void:
	# Bâtiment de la Gare du Col avec GRANDE HORLOGE LUMINEUSE FIGÉE SUR 23:42 (puis 23:43 -> 06:15 en Fin A)
	var cx: int = int(round(STATION_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(STATION_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -30 or cx > _canvas.cols + 30:
		return

	var pulse: float = 0.90 + 0.10 * sin(_sim_time * 2.0)
	var roof_snow: Color = Color(0.72, 0.80, 0.94, 1.0).lerp(Color(0.98, 0.86, 0.74, 1.0), _dawn_t * 0.65)
	var wood_lo: Color = Color(0.20, 0.24, 0.34, 1.0).lerp(Color(0.46, 0.36, 0.34, 1.0), _dawn_t * 0.5)
	var wood_hi: Color = Color(0.36, 0.42, 0.56, 1.0).lerp(Color(0.76, 0.60, 0.50, 1.0), _dawn_t * 0.5)
	var clock_glow: Color = Color(1.28, 0.96, 0.48, 1.0) * pulse
	var door_glow: Color = Color(1.18, 0.84, 0.38, 1.0) * pulse
	var win_col: Color = Color(1.18, 0.86, 0.42, 1.0) if _train_windows_lit else Color(0.32, 0.42, 0.58, 1.0)

	var clock_row: String = "     |        [ %s ]        |     " % _clock_text
	var art: PackedStringArray = PackedStringArray([
		"          _.-~*~-~*~-~*~-._          ",
		"       .-'~~~~~~~~~~~~~~~~~`-.       ",
		"     ./=======================\\.     ",
		"     |   .-----------------.   |     ",
		clock_row,
		"     |   `-----------------'   |     ",
		"   ./===========================\\.   ",
		"  /===============================\\  ",
		"  |  [###]  [###] .-. [###]  [###] | ",
		"  |  [###]  [###]|*:*|[###]  [###] | ",
		"  |______________|*:*|_____________| "
	])
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 2
	for ry: int in range(sh):
		var line: String = art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 2 and rx >= 4 and rx <= sw - 5:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry <= 1:
				col = roof_snow
			elif ry == 4 and rx >= 14 and rx <= 22:
				col = clock_glow
			elif ry >= 9 and (ch == "*" or ch == ":"):
				col = door_glow
			elif ch == "#":
				col = win_col
			elif ch == "=" or ch == "-":
				col = wood_hi
			else:
				col = wood_lo
			_canvas.put_str_char(px, py, ch, col)


func _draw_frozen_train_car(origin_cx: int, origin_cy: int) -> void:
	# Vieux wagon de train figé sur les rails (fenêtres sombres -> s'illuminent d'or chaleureux en Fin A !)
	var cx: int = int(round(TRAIN_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TRAIN_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -28 or cx > _canvas.cols + 28:
		return

	var snow_top: Color = Color(0.74, 0.82, 0.94, 1.0).lerp(Color(0.98, 0.86, 0.72, 1.0), _dawn_t * 0.6)
	var hull_lo: Color = Color(0.20, 0.24, 0.34, 1.0)
	var hull_hi: Color = Color(0.36, 0.42, 0.56, 1.0)
	var win_col: Color = Color(1.36, 0.98, 0.46, 1.0) if _train_windows_lit else Color(0.14, 0.20, 0.30, 1.0)

	var art: PackedStringArray = PackedStringArray([
		"  .-~*~-~*~-~*~-~*~-~*~-~*~-~*~-.  ",
		" /===============================\\ ",
		" | [###] [###] [###] [###] [###] | ",
		" | [###] [###] [###] [###] [###] | ",
		" |===============================| ",
		"  `--(o)==(o)---------(o)==(o)--'  "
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
				if ry >= 1 and ry <= 4 and rx >= 2 and rx <= sw - 3:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			if ry == 0:
				col = snow_top
			elif ch == "#":
				col = win_col
			elif ch == "=" or ch == "[" or ch == "]":
				col = hull_hi
			else:
				col = hull_lo
			_canvas.put_str_char(px, py, ch, col)


func _draw_ancient_pedestal(origin_cx: int, origin_cy: int, t_gx: float, p_gy: float, t_flick: float) -> void:
	# Socle de pierre ancien exactement de la taille de la lanterne du joueur
	var cx: int = int(round(PEDESTAL_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(PEDESTAL_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return

	var w_gx: float = PEDESTAL_POS.x / _canvas.cell_w
	var w_gy: float = PEDESTAL_POS.y / _canvas.cell_h
	var warm: float = clampf(exp(-(((w_gx - t_gx) / 24.0) ** 2 + ((w_gy - p_gy) / 14.0) ** 2) * 1.4) * t_flick, 0.0, 0.78)
	var stone: Color = Color(0.32, 0.38, 0.50, 1.0).lerp(Color(0.86, 0.62, 0.34, 1.0), warm).lerp(Color(0.84, 0.72, 0.60, 1.0), _dawn_t * 0.55)
	var rune_col: Color = Color(0.56, 0.76, 0.96, 1.0) if _lantern_extinguished else Color(0.96, 0.76, 0.40, 1.0)

	var lines: PackedStringArray = PackedStringArray([
		" .-----. ",
		" |  :  | ",
		" | [ ] | ",
		" |  :  | ",
		"/_______\\"
	])
	var x0: int = cx - 4
	var y0: int = base_y - lines.size() + 1
	for ry: int in range(lines.size()):
		var line: String = lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				if ry >= 1 and ry <= 3 and rx >= 2 and rx <= 6:
					_canvas.clear_cell(x0 + rx, y0 + ry)
				continue
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, rune_col if (ch == "[" or ch == "]") else stone)

	# Lanterne posée sur le socle (en Fin A)
	if _lantern_on_pedestal:
		var glass_c: Color = Color(0.68, 0.78, 0.90, 1.0)
		var core_c: Color = Color(0.45, 0.50, 0.60, 1.0) if _lantern_extinguished else Color(1.36, 0.96, 0.38, 1.0)
		_canvas.put_str_char(cx, y0 - 2, "^", glass_c)
		_canvas.put_str_char(cx - 1, y0 - 1, "[", glass_c)
		_canvas.put_str_char(cx, y0 - 1, "." if _lantern_extinguished else "*", core_c)
		_canvas.put_str_char(cx + 1, y0 - 1, "]", glass_c)


func _draw_ending_fox(origin_cx: int, origin_cy: int) -> void:
	# Renard paisible dans la lueur ambre en Fin B
	var art: PackedStringArray = WinterfallSprites.FOX_SLEEP_EXHALE_ART if sin(_sim_time * 1.2) <= 0.1 else WinterfallSprites.FOX_SLEEP_INHALE_ART
	var mask: PackedStringArray = WinterfallSprites.FOX_SLEEP_EXHALE_MASK if sin(_sim_time * 1.2) <= 0.1 else WinterfallSprites.FOX_SLEEP_INHALE_MASK
	var pal: Dictionary = WinterfallSprites.FOX_COLORS
	var cx: int = int(round(_ending_fox_pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(_ending_fox_pos.y / _canvas.cell_h)) - origin_cy
	var x0: int = cx - art[0].length() / 2
	var y0: int = base_y - art.size() + 1
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch == " ":
				continue
			var z: String = mask[ry].substr(rx, 1)
			var c: Color = (pal.get(z, pal["R"]) as Color).lerp(Color(1.0, 0.78, 0.44, 1.0), 0.24)
			_canvas.put_str_char(x0 + rx, y0 + ry, ch, c)


func _draw_ending_owl(world_tl: Vector2) -> void:
	var f_idx: int = int(_ending_owl_age * 4.2) % 3
	var art: PackedStringArray = WinterfallSprites.get_owl_frame(f_idx)
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var col: Color = Color(0.86, 0.90, 0.98, 0.90)
	var x0: float = (_ending_owl_pos.x - world_tl.x) - float(art[0].length()) * cw * 0.5
	var y0: float = (_ending_owl_pos.y - world_tl.y) - float(art.size()) * ch_h * 0.5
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

	var night_shadow: Color = Color(0.10, 0.14, 0.24, 1.0)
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
			if _lantern_on_pedestal and (zone == "F" or zone == "T"):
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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.80, 0.56, 1.0), 0.28 * maxf(t_flick, _dawn_t))
			else:
				var base_col: Color = palette.get(zone, palette["M"]) as Color
				if _lantern_extinguished:
					col = base_col.lerp(Color(0.96, 0.80, 0.64, 1.0), _dawn_t * 0.42)
				else:
					var norm_x: float = (float(rx) / float(maxi(1, sw - 1))) * 2.0 - 1.0
					var facing_torch: float = clampf(0.5 + 0.62 * norm_x * tdir, 0.0, 1.0)
					var wx_p: float = p_gx - float(sw) * 0.5 + float(rx)
					var dist_t: float = sqrt(((wx_p - t_gx) * 0.75) ** 2 + ((wy_p - t_gy) * 1.1) ** 2)
					var falloff: float = exp(-(dist_t * dist_t) / 48.0) * t_flick
					if facing_torch > 0.38:
						var lit_amt: float = clampf(falloff * (0.24 + 0.66 * facing_torch), 0.0, 0.68)
						col = base_col.lerp(torch_orange.lerp(torch_amber, facing_torch * 0.65), lit_amt)
					else:
						col = base_col.lerp(night_shadow, clampf((0.42 - facing_torch) * 0.55, 0.0, 0.22))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_weather_and_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw * 2.0
	var max_y: float = vp_size.y + ch_h

	# 1. Fines rafales d'altitude (s'apaisent pendant la révélation et les fins)
	if _wind_scale > 0.25 and not _calm_eternal_snow:
		for ww: Dictionary in _wind_wisps:
			var sx0: float = (ww["x"] as float) - world_tl.x
			var sy: float = (ww["y"] as float) - world_tl.y
			if sx0 < -cw * 10.0 or sx0 > max_x or sy < -ch_h or sy > max_y:
				continue
			var wlen: int = ww["len"] as int
			var alpha: float = (0.18 + 0.12 * sin(_sim_time * 1.3 + (ww["phase"] as float))) * _wind_scale
			var col: Color = Color(0.56, 0.68, 0.86, alpha)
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
		var col: Color = Color(0.74, 0.84, 0.96, 0.85).lerp(Color(0.22, 0.28, 0.44, 0.0), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)

	# 4. Flocons lisibles (blizzard maîtrisé -> calme en Fin B, réchauffés en Fin A)
	var w_cfg: Dictionary = _biome["weather"] as Dictionary
	var dawn_tint: Color = Color(1.0, 0.88, 0.76, 0.90)
	var c0: Color = (w_cfg["c0"] as Color).lerp(dawn_tint, _dawn_t * 0.45)
	var c1: Color = (w_cfg["c1"] as Color).lerp(dawn_tint, _dawn_t * 0.45)
	var c2: Color = (w_cfg["c2"] as Color).lerp(dawn_tint, _dawn_t * 0.45)
	var base_count: float = 82.0 if _calm_eternal_snow else float(w_cfg.get("count", 118))
	var draw_count: int = mini(_flakes.size(), int(round(base_count * GameState.get_weather_density_multiplier())))
	for i: int in range(draw_count):
		var fl: Dictionary = _flakes[i]
		var sx: float = (fl["x"] as float) * cw
		var sy: float = (fl["y"] as float) * ch_h
		if sx > max_x or sy > max_y:
			continue
		var l_idx: int = fl["layer"] as int
		var col: Color = c0 if l_idx == 0 else (c1 if l_idx == 1 else c2)
		var code: int = 46 if _calm_eternal_snow else (fl["code"] as int)
		_canvas.put_floating_char(sx, sy, code, col, false, false)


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
