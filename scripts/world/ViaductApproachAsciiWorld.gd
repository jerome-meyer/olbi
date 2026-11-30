extends Node2D

## Zone de transition : L'Approche du Viaduc & La Voie de Triage en Pure-ASCII TrueColor (zéro HUD).
## Relie le Pont Suspendu du Bois Mort (Ouest) à L'Ascension & La Gare du Col (Est).
## Séquence du Renard Guide : un petit renard roux apparaît devant le joueur, jappe doucement,
## bondit de repère en repère en laissant des empreintes dorées/ambre temporaires dans la neige,
## attend le joueur s'il s'arrête trop loin, puis le mène jusqu'à l'aiguillage ferroviaire gelé
## (ThermalTarget à dégeler à la lanterne) et au wagon de voyageurs stationné sur la voie de triage.

const DEFAULT_SPAWN: Vector2 = Vector2(-1940.0, 255.0)
const HORIZON_WORLD_Y: float = 54.0

const PLAYABLE_MIN: Vector2 = Vector2(-2120.0, 114.0)
const PLAYABLE_MAX: Vector2 = Vector2(2060.0, 430.0)
const WORLD_MIN: Vector2 = Vector2(-2300.0, -320.0)
const WORLD_MAX: Vector2 = Vector2(2240.0, 560.0)

const WEST_BRIDGE_POS: Vector2 = Vector2(-2060.0, 255.0)
const SWITCH_POS: Vector2 = Vector2(785.0, 262.0)
const SWITCH_SIGNAL_POS: Vector2 = Vector2(855.0, 194.0)
const TRAIN_CAR_POS: Vector2 = Vector2(1240.0, 198.0)
const TRAIN_DOOR_POS: Vector2 = Vector2(1240.0, 234.0)
const EAST_SIGNAL_POS: Vector2 = Vector2(1845.0, 192.0)
const EAST_PORTAL_POS: Vector2 = Vector2(1940.0, 255.0)

const FOX_WAYPOINTS: Array[Vector2] = [
	Vector2(-1680.0, 252.0),
	Vector2(-1120.0, 240.0),
	Vector2(-480.0, 266.0),
	Vector2(180.0, 248.0),
	Vector2(665.0, 246.0)
]
const FOX_REST_POS: Vector2 = Vector2(612.0, 206.0)
const FOX_GUIDE_FLAG: String = "fox_guide_completed"
const SWITCH_THAWED_FLAG: String = "viaduct_switch_thawed"

const LANTERN_POSTS: Array[Vector2] = [
	Vector2(-1480.0, 170.0),
	Vector2(-760.0, 170.0),
	Vector2(-80.0, 170.0),
	Vector2(540.0, 170.0),
	Vector2(1560.0, 170.0)
]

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
var _fx_particles: Array[Dictionary] = []
var _fox_prints: Array[Dictionary] = []
var _fox_yap_puffs: Array[Dictionary] = []

# Machine à états du Renard Guide ("waiting" | "hopping" | "settling" | "arrived")
var _fox_state: String = "waiting"
var _fox_waypoint_idx: int = 0
var _fox_pos: Vector2 = FOX_WAYPOINTS[0]
var _fox_facing_right: bool = false
var _fox_hop_start: Vector2 = FOX_WAYPOINTS[0]
var _fox_hop_target: Vector2 = FOX_WAYPOINTS[0]
var _fox_hop_t: float = 0.0
var _fox_hop_duration: float = 1.6
var _fox_hop_arc_y: float = 0.0
var _fox_print_timer: float = 0.0
var _fox_call_timer: float = 1.8
var _fox_greeted: bool = false
var _fox_observe_interact: Interactable = null

# Aiguillage ferroviaire gelé & passages déverrouillables
var _rail_switch: ThermalTarget = null
var _switch_thawed: bool = false
var _train_car_portal: LockablePassage = null
var _east_summit_portal: LockablePassage = null

var _last_breath_t: float = -10.0
var _last_cam_pos: Vector2 = Vector2.ZERO
var _has_last_cam: bool = false
var _thought_overlay: ThoughtOverlay = null

# Cache statique précalculé de la neige calme, des rails droits du viaduc et de la voie de triage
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
	GameState.set_current_zone("viaduct_approach")

	if _camera != null:
		_camera.limit_left = int(WORLD_MIN.x) + 40
		_camera.limit_right = int(WORLD_MAX.x) - 40
		_camera.limit_top = -240
		_camera.limit_bottom = 520
		_camera.reset_smoothing()

	_biome = BiomeProfiles.get_profile("viaduct_approach")
	_canvas.apply_biome_profile(_biome)
	_dialogue_box.set_theme_mode("cold")

	_switch_thawed = GameState.has_flag(SWITCH_THAWED_FLAG)

	_init_fox_state(spawn_pos)
	_rebuild_ground_cache()
	_init_stars_and_particles()
	_create_portals_puzzles_and_colliders()
	_create_perimeter_walls()

	_thought_overlay = ThoughtOverlay.new()
	_thought_overlay.name = "ThoughtOverlay"
	add_child(_thought_overlay)
	_thought_overlay.set_theme_mode("cold")


func _init_fox_state(spawn_pos: Vector2) -> void:
	# Si le joueur a déjà suivi le renard ou revient par l'Est (Gare du Col / wagon), le renard attend calmement près du wagon
	if GameState.has_flag(FOX_GUIDE_FLAG) or spawn_pos.x > 400.0:
		_fox_state = "arrived"
		_fox_waypoint_idx = FOX_WAYPOINTS.size() - 1
		_fox_pos = FOX_REST_POS
		_fox_facing_right = true
		_fox_greeted = true
	else:
		_fox_state = "waiting"
		_fox_waypoint_idx = 0
		_fox_pos = FOX_WAYPOINTS[0]
		_fox_facing_right = false
		_fox_call_timer = 1.1
		_fox_greeted = false


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.08)
	_sim_time += dt
	_canvas.ensure_grid_for_viewport()
	if _ground_cache_cell_w != _canvas.cell_w or _ground_cache_cell_h != _canvas.cell_h:
		_rebuild_ground_cache()

	step_fox_guide(dt)
	_update_rail_switch(dt)
	_update_particles(dt)
	_render_frame()
	_canvas.present()


func get_fox_state() -> String:
	return _fox_state


func get_fox_waypoint_index() -> int:
	return _fox_waypoint_idx


func get_fox_footprints_count() -> int:
	return _fox_prints.size()


func _siding_rail_y_at(world_x: float) -> float:
	# Voie de triage bifurquant doucement depuis l'aiguillage (x=785, y=344) vers le wagon (x=1240, y=224)
	if world_x < SWITCH_POS.x:
		return 344.0
	var t: float = clampf((world_x - SWITCH_POS.x) / 300.0, 0.0, 1.0)
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	return lerpf(344.0, 224.0, smooth_t)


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

	var snow_lo: Color = Color(0.110, 0.145, 0.235, 1.0)
	var snow_mid: Color = Color(0.172, 0.218, 0.335, 1.0)
	var snow_hi: Color = Color(0.250, 0.315, 0.460, 1.0)
	var parapet_col: Color = Color(0.295, 0.330, 0.435, 1.0)
	var rail_steel: Color = Color(0.340, 0.395, 0.510, 1.0)
	var rail_tie: Color = Color(0.195, 0.170, 0.205, 1.0)
	var gravel_col: Color = Color(0.160, 0.185, 0.265, 1.0)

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

			# 1. Parapet de pierre du viaduc au nord et au sud (entre x=-1920 et x=260)
			var on_viaduct: bool = world_x >= -1920.0 and world_x <= 260.0
			var on_north_parapet: bool = on_viaduct and absf(world_y - 122.0) <= ch_h * 0.72
			var on_south_parapet: bool = on_viaduct and absf(world_y - 420.0) <= ch_h * 0.72

			# 2. Voie ferrée principale droite (y = 344) de l'entrée du viaduc jusqu'au Col
			var on_main_x: bool = world_x >= -1840.0 and world_x <= 2020.0
			var dy_main: float = world_y - 344.0

			# 3. Voie de triage bifurquant vers le wagon de voyageurs (x = 785 .. 1540)
			var on_siding_x: bool = world_x >= SWITCH_POS.x and world_x <= 1540.0
			var siding_y: float = _siding_rail_y_at(world_x)
			var dy_siding: float = world_y - siding_y

			if on_north_parapet or on_south_parapet:
				code = 35 if (posmod(wx, 6) == 0) else 61 # piliers # et muret =
				col = parapet_col
			elif on_main_x and (absf(dy_main + 12.0) <= ch_h * 0.52 or absf(dy_main - 12.0) <= ch_h * 0.52):
				code = 61 if ((wx % 4) != 0) else 45
				col = rail_steel
			elif on_main_x and absf(dy_main) < 11.0 and posmod(wx, 5) == 0:
				code = 124
				col = rail_tie
			elif on_siding_x and (absf(dy_siding + 11.0) <= ch_h * 0.50 or absf(dy_siding - 11.0) <= ch_h * 0.50):
				code = 61 if ((wx % 4) != 0) else 45
				col = rail_steel
			elif on_siding_x and absf(dy_siding) < 10.0 and posmod(wx, 5) == 0:
				code = 124
				col = rail_tie
			elif absf(world_y - 256.0) < 34.0:
				# Chemin enneigé dégagé le long de la voie (~11% densité)
				if hval < 18:
					code = 46
					col = gravel_col
				elif hval < 28:
					code = 44
					col = snow_lo
			else:
				# Neige alpine calme (densité 16-20%, 100% déterministe)
				var drift: float = sin(wy_f * 0.36 + sin(wx_f * 0.017) * 1.8)
				if absf(drift) > 0.90 and hval < 86:
					code = 45 if hval < 54 else 126
					col = snow_mid.lerp(snow_hi, 0.4 + 0.6 * depth_t)
				elif hval < 22:
					code = 46
					col = snow_lo.lerp(snow_mid, depth_t)
				elif hval < 34:
					code = 44
					col = snow_lo.lerp(snow_mid, 0.6)
				elif hval < 40:
					code = 95
					col = snow_hi

			_ground_chars[idx] = code
			_ground_colors[idx] = col
			idx += 1


func _init_stars_and_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 582342

	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 46, 39, 42])
	for i: int in range(58):
		_stars.append({
			"x": rng.randf_range(0.0, 1.0),
			"y": rng.randf_range(0.04, 0.76),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.40, 1.0),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	for i: int in range(165):
		var layer_i: int = 0 if i < 72 else (1 if i < 128 else 2)
		var glyph_pool: PackedInt32Array = PackedInt32Array([46, 46, 45]) if layer_i == 0 else PackedInt32Array([46, 47, 42, 46])
		var vy: float = rng.randf_range(1.3, 2.1) if layer_i == 0 else (rng.randf_range(2.3, 3.4) if layer_i == 1 else rng.randf_range(3.4, 4.6))
		_flakes.append({
			"x": rng.randf_range(0.0, 200.0),
			"y": rng.randf_range(0.0, 70.0),
			"layer": layer_i,
			"vy": vy,
			"drift": rng.randf_range(0.5, 1.25),
			"phase": rng.randf_range(0.0, TAU),
			"code": glyph_pool[rng.randi_range(0, glyph_pool.size() - 1)]
		})

	for i: int in range(14):
		_wind_wisps.append({
			"x": rng.randf_range(PLAYABLE_MIN.x, PLAYABLE_MAX.x),
			"y": rng.randf_range(128.0, 408.0),
			"vx": rng.randf_range(46.0, 80.0),
			"len": rng.randi_range(4, 8),
			"phase": rng.randf_range(0.0, TAU)
		})


func _create_portals_puzzles_and_colliders() -> void:
	# 1. Retour Ouest vers le Pont Suspendu du Bois Mort
	var west_portal: Portal = Portal.new()
	west_portal.name = "WestDeadWoodsPortal"
	west_portal.position = WEST_BRIDGE_POS + Vector2(36.0, 4.0)
	west_portal.prompt_text = "[E] Retour"
	west_portal.prompt_offset = Vector2(0.0, -86.0)
	west_portal.warm_theme = false
	west_portal.interaction_radius = 74.0
	west_portal.target_scene = "res://scenes/DeadWoods.tscn"
	west_portal.target_zone = "dead_woods"
	west_portal.use_saved_return_position = true
	west_portal.fallback_spawn_position = Vector2(1840.0, 250.0)
	west_portal.fade_duration = 0.55
	add_child(west_portal)

	# 2. Poteaux de lanternes le long du viaduc
	for lp: Vector2 in LANTERN_POSTS:
		_add_circle_collider(lp, 10.0)

	# 3. Observation discrète du petit renard une fois assis près de la voie de triage
	_fox_observe_interact = Interactable.new()
	_fox_observe_interact.name = "FoxGuideObserveInteractable"
	_fox_observe_interact.position = FOX_REST_POS + Vector2(0.0, 12.0)
	_fox_observe_interact.prompt_text = "[E]"
	_fox_observe_interact.prompt_offset = Vector2(0.0, -76.0)
	_fox_observe_interact.warm_theme = true
	_fox_observe_interact.interaction_radius = 66.0
	_fox_observe_interact.interacted.connect(_on_fox_observe_interacted)
	add_child(_fox_observe_interact)
	_sync_fox_observe_enabled()

	# 4. Aiguillage ferroviaire gelé (ThermalTarget : fond à la chaleur de la lanterne + examen [E])
	_add_circle_collider(SWITCH_POS + Vector2(0.0, -8.0), 14.0)
	_rail_switch = ThermalTarget.new()
	_rail_switch.name = "FrozenRailSwitch"
	_rail_switch.position = SWITCH_POS
	_rail_switch.flag_id = SWITCH_THAWED_FLAG
	_rail_switch.melt_duration = 2.4
	_rail_switch.cool_rate = 0.22
	_rail_switch.heat_radius = 118.0
	_rail_switch.visual_kind = "lever"
	_rail_switch.melted.connect(_on_rail_switch_thawed)
	add_child(_rail_switch)

	var switch_examine: Interactable = Interactable.new()
	switch_examine.name = "SwitchExamineInteractable"
	switch_examine.position = SWITCH_POS + Vector2(0.0, 10.0)
	switch_examine.prompt_text = "[E]"
	switch_examine.prompt_offset = Vector2(0.0, -74.0)
	switch_examine.warm_theme = false
	switch_examine.interaction_radius = 68.0
	switch_examine.interacted.connect(_on_switch_examined)
	add_child(switch_examine)

	_add_circle_collider(SWITCH_SIGNAL_POS, 12.0)
	_add_circle_collider(EAST_SIGNAL_POS, 12.0)

	# 5. Wagon de voyageurs stationné sur la voie de triage (verrouillé par le gel tant que l'aiguillage n'a pas fondu)
	_add_rect_collider(TRAIN_CAR_POS + Vector2(0.0, -6.0), Vector2(316.0, 56.0))
	_train_car_portal = LockablePassage.new()
	_train_car_portal.name = "TrainCarPortal"
	_train_car_portal.position = TRAIN_DOOR_POS
	_train_car_portal.prompt_text = "[E] Monter"
	_train_car_portal.prompt_offset = Vector2(0.0, -104.0)
	_train_car_portal.warm_theme = true
	_train_car_portal.interaction_radius = 78.0
	_train_car_portal.required_flag = SWITCH_THAWED_FLAG
	_train_car_portal.locked_dialogue_id = "viaduct_car_locked"
	_train_car_portal.target_scene = "res://scenes/TrainCarInterior.tscn"
	_train_car_portal.target_zone = "train_car_interior"
	_train_car_portal.save_current_zone = "viaduct_approach"
	_train_car_portal.return_position = Vector2(TRAIN_CAR_POS.x, 274.0)
	_train_car_portal.fade_duration = 0.50
	add_child(_train_car_portal)

	# 6. Passage Est vers la Gare du Col (ouvert dès dégel de l'aiguillage, ou libre si ancienne sauvegarde déjà au Col)
	_east_summit_portal = LockablePassage.new()
	_east_summit_portal.name = "EastSummitPortal"
	_east_summit_portal.position = EAST_PORTAL_POS
	_east_summit_portal.prompt_text = "[E] Vers le Col"
	_east_summit_portal.prompt_offset = Vector2(0.0, -88.0)
	_east_summit_portal.warm_theme = false
	_east_summit_portal.interaction_radius = 80.0
	_east_summit_portal.required_flag = "" if GameState.has_visited_zone("summit_station") else SWITCH_THAWED_FLAG
	_east_summit_portal.locked_dialogue_id = "viaduct_signal_locked"
	_east_summit_portal.target_scene = "res://scenes/SummitStation.tscn"
	_east_summit_portal.target_zone = "summit_station"
	_east_summit_portal.save_current_zone = "viaduct_approach"
	_east_summit_portal.return_position = Vector2(1820.0, 255.0)
	_east_summit_portal.fallback_spawn_position = Vector2(-2160.0, 260.0)
	_east_summit_portal.fade_duration = 0.55
	add_child(_east_summit_portal)


func _sync_fox_observe_enabled() -> void:
	if _fox_observe_interact == null:
		return
	var seated: bool = (_fox_state == "arrived")
	_fox_observe_interact.monitoring = seated
	_fox_observe_interact.monitorable = seated
	_fox_observe_interact.visible = seated


func _create_perimeter_walls() -> void:
	var border_body: StaticBody2D = StaticBody2D.new()
	border_body.name = "ViaductPerimeterWalls"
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
# 1. SÉQUENCE DU RENARD GUIDE (BONDS, ATTENTE, JAPPEMENTS & EMPREINTES AMBRE)
# =============================================================================
func step_fox_guide(dt: float) -> void:
	# Vieillissement et disparition douce des empreintes dorées/ambre dans la neige
	for i: int in range(_fox_prints.size() - 1, -1, -1):
		var fp: Dictionary = _fox_prints[i]
		fp["age"] = (fp["age"] as float) + dt
		if (fp["age"] as float) >= (fp["life"] as float):
			_fox_prints.remove_at(i)

	for i: int in range(_fox_yap_puffs.size() - 1, -1, -1):
		var yp: Dictionary = _fox_yap_puffs[i]
		yp["age"] = (yp["age"] as float) + dt
		if (yp["age"] as float) >= (yp["life"] as float):
			_fox_yap_puffs.remove_at(i)
		else:
			yp["x"] = (yp["x"] as float) + (yp["vx"] as float) * dt
			yp["y"] = (yp["y"] as float) + (yp["vy"] as float) * dt

	if SceneManager.is_transitioning:
		return

	var player_pos: Vector2 = _player.global_position
	var dist_to_fox: float = _fox_pos.distance_to(player_pos)

	match _fox_state:
		"waiting":
			_fox_hop_arc_y = 0.0
			# Se retourne vers le joueur lorsqu'il attend
			_fox_facing_right = player_pos.x >= _fox_pos.x
			_fox_call_timer -= dt
			if not _fox_greeted and _fox_call_timer <= 0.0:
				_fox_greeted = true
				_emit_fox_yap()
				_fox_call_timer = 5.4
				if _thought_overlay != null and GameState.mark_thought_seen("viaduct_fox_appear"):
					_thought_overlay.show_thought(
						"« Un petit renard roux... Ses traces luisent faiblement dans la neige vers la voie ferrée. »",
						4.6
					)
			elif _fox_call_timer <= 0.0 and dist_to_fox > 250.0:
				# Petit jappement doux pour rappeler le joueur s'il s'attarde loin derrière
				_emit_fox_yap()
				_fox_call_timer = 5.8

			var reached_trigger: bool = (dist_to_fox <= 235.0) or (player_pos.x >= _fox_pos.x - 110.0)
			if reached_trigger:
				if _fox_waypoint_idx + 1 < FOX_WAYPOINTS.size():
					_begin_fox_hop_to(FOX_WAYPOINTS[_fox_waypoint_idx + 1], false)
					_fox_waypoint_idx += 1
				else:
					# Le joueur est arrivé jusqu'à l'aiguillage & au wagon : le renard s'assoit discrètement à côté
					_begin_fox_hop_to(FOX_REST_POS, true)

		"hopping", "settling":
			_fox_hop_t += dt / maxf(0.25, _fox_hop_duration)
			var clamped_t: float = clampf(_fox_hop_t, 0.0, 1.0)
			# Courbe de déplacement fluide + petits bonds successifs dans la neige
			var move_t: float = clamped_t * clamped_t * (3.0 - 2.0 * clamped_t)
			_fox_pos = _fox_hop_start.lerp(_fox_hop_target, move_t)
			var hop_cycles: float = 1.0 if _fox_state == "settling" else 3.0
			_fox_hop_arc_y = absf(sin(clamped_t * PI * hop_cycles)) * (12.0 if _fox_state == "settling" else 20.0)

			_fox_print_timer -= dt
			if _fox_print_timer <= 0.0:
				_fox_print_timer = 0.16
				_drop_golden_footprint(_fox_pos)

			if _fox_hop_t >= 1.0:
				_fox_pos = _fox_hop_target
				_fox_hop_arc_y = 0.0
				_drop_golden_footprint(_fox_pos)
				if _fox_state == "settling":
					_fox_state = "arrived"
					_fox_facing_right = true
					GameState.set_flag(FOX_GUIDE_FLAG, true)
					_sync_fox_observe_enabled()
				else:
					_fox_state = "waiting"
					_fox_facing_right = player_pos.x >= _fox_pos.x
					_fox_call_timer = 4.5

		"arrived":
			_fox_hop_arc_y = 0.0
			# Regarde doucement vers le wagon ou le joueur selon sa proximité
			if dist_to_fox < 260.0:
				_fox_facing_right = player_pos.x >= _fox_pos.x
			else:
				_fox_facing_right = true


func _begin_fox_hop_to(target: Vector2, is_settling: bool) -> void:
	_fox_hop_start = _fox_pos
	_fox_hop_target = target
	_fox_hop_t = 0.0
	var dist: float = _fox_hop_start.distance_to(_fox_hop_target)
	_fox_hop_duration = clampf(dist / 255.0, 0.45, 2.55)
	_fox_facing_right = target.x >= _fox_pos.x
	_fox_state = "settling" if is_settling else "hopping"
	_fox_print_timer = 0.04
	_drop_golden_footprint(_fox_pos)
	_emit_fox_yap()


func _drop_golden_footprint(world_pos: Vector2) -> void:
	var jitter_y: float = 4.0 if (_fox_prints.size() % 2 == 0) else -4.0
	_fox_prints.append({
		"x": world_pos.x + randf_range(-4.0, 4.0),
		"y": world_pos.y + jitter_y,
		"age": 0.0,
		"life": 8.5,
		"code": 111 if (_fox_prints.size() % 2 == 0) else 58 # o / :
	})
	if _fox_prints.size() > 48:
		_fox_prints.pop_front()


func _emit_fox_yap() -> void:
	AudioManager.play_sfx("sfx_fox_yap", 0.07, -4.5)
	var dir_x: float = 1.0 if _fox_facing_right else -1.0
	var codes: PackedInt32Array = PackedInt32Array([39, 126, 46])
	for k: int in range(3):
		_fox_yap_puffs.append({
			"x": _fox_pos.x + dir_x * (28.0 + float(k) * 7.0),
			"y": _fox_pos.y - 44.0 - float(k) * 5.0,
			"vx": dir_x * (12.0 + float(k) * 6.0),
			"vy": -14.0 - float(k) * 4.0,
			"age": 0.0,
			"life": 0.65 + float(k) * 0.14,
			"code": codes[k]
		})


# =============================================================================
# 2. AIGUILLAGE FERROVIAIRE GELÉ & INTERACTIONS
# =============================================================================
func _update_rail_switch(dt: float) -> void:
	if _rail_switch == null or SceneManager.is_transitioning:
		return
	var torch_world: Vector2 = _get_player_torch_world()
	_rail_switch.update_thermal(dt, torch_world)
	if _rail_switch.is_heating and randf() < dt * 7.0:
		_fx_particles.append({
			"x": SWITCH_POS.x + randf_range(-16.0, 16.0),
			"y": SWITCH_POS.y - randf_range(8.0, 28.0),
			"vx": randf_range(-12.0, 12.0),
			"vy": -randf_range(16.0, 32.0),
			"age": 0.0,
			"life": randf_range(0.55, 1.05),
			"code": 126 if randf() < 0.55 else 46,
			"color": Color(0.84, 0.92, 1.0, 0.85),
			"gravity": -6.0
		})


func _on_rail_switch_thawed(_flag_id: String) -> void:
	_switch_thawed = true
	AudioManager.play_sfx("sfx_switch_clank", 0.03, -1.5)
	AudioManager.play_sfx("sfx_passage_unlock", 0.02, -3.5)
	InputHelper.rumble_unlock()

	var shard_codes: PackedInt32Array = PackedInt32Array([47, 92, 42, 46, 126])
	for i: int in range(28):
		_fx_particles.append({
			"x": SWITCH_POS.x + randf_range(-18.0, 18.0),
			"y": SWITCH_POS.y - randf_range(4.0, 32.0),
			"vx": randf_range(-42.0, 42.0),
			"vy": randf_range(-46.0, -8.0),
			"age": 0.0,
			"life": randf_range(0.65, 1.35),
			"code": shard_codes[randi_range(0, shard_codes.size() - 1)],
			"color": Color(0.76, 0.88, 1.0, 1.0) if (i % 3 != 0) else Color(1.04, 0.78, 0.36, 1.0),
			"gravity": 58.0
		})

	if _thought_overlay != null and GameState.mark_thought_seen("viaduct_switch_unlocked"):
		_thought_overlay.show_thought(
			"« L'aiguillage bascule dans un choc sourd... Le signal s'éclaire et la portière du wagon est libre. »",
			4.8
		)


func _on_switch_examined(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	var dlg_id: String = "viaduct_switch_thawed" if _switch_thawed else "viaduct_switch_frozen"
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines(dlg_id), "")


func _on_fox_observe_interacted(_player_node: Node) -> void:
	if _thought_overlay != null:
		_thought_overlay.hide_immediately()
	_emit_fox_yap()
	_dialogue_box.open_dialogue(GameState.get_dialogue_lines("fox_guide_observe"), "")


# =============================================================================
# 3. MÉTÉO & PARTICULES (NEIGE OBLIQUE + ANOMALIE -42% AUTOUR DE LA LANTERNE)
# =============================================================================
func _current_wind() -> float:
	return 2.45 + sin(_sim_time * 0.45) * 0.65 + cos(_sim_time * 1.05) * 0.30


func _torch_flicker() -> float:
	return clampf(0.92 + 0.08 * sin(_sim_time * 7.4) + 0.05 * cos(_sim_time * 12.6), 0.78, 1.10)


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

	for fl: Dictionary in _flakes:
		var layer_i: int = fl["layer"] as int
		var depth_s: float = 0.36 if layer_i == 0 else (0.68 if layer_i == 1 else 1.00)
		var fx: float = fl["x"] as float
		var fy: float = fl["y"] as float

		var local_s: float = 1.0
		var dx_p: float = (fx - flame_screen_cells.x) * 0.55
		var dy_p: float = fy - flame_screen_cells.y
		var dp2: float = dx_p * dx_p + dy_p * dy_p
		if dp2 < 144.0:
			var prox: float = 1.0 - sqrt(dp2) / 12.0
			local_s = lerpf(1.0, 0.58, prox * prox) # Anomalie -42% entre Bois Mort (-35%) et Col (-50%)

		var eff_dt: float = dt * local_s
		var gust: float = sin(_sim_time * 0.85 + (fl["phase"] as float)) * (0.42 * depth_s)
		fx += (wind * 1.05 * depth_s + (fl["drift"] as float) + gust) * eff_dt - cam_delta_cells.x * depth_s
		fy += (fl["vy"] as float) * eff_dt - cam_delta_cells.y * depth_s
		fl["x"] = wrapf(fx, 0.0, cw_f)
		fl["y"] = wrapf(fy, 0.0, rh_f)

	for ww: Dictionary in _wind_wisps:
		var wx: float = (ww["x"] as float) + (ww["vx"] as float) * dt
		if wx > PLAYABLE_MAX.x + 140.0:
			wx = PLAYABLE_MIN.x - 140.0
		ww["x"] = wx

	if randf() < dt * 4.2:
		var spark_codes: PackedInt32Array = PackedInt32Array([46, 39, 96, 42])
		_torch_sparks.append({
			"x": torch_w_p.x + randf_range(-4.0, 4.0),
			"y": torch_w_p.y - 6.0,
			"vx": randf_range(-4.0, 7.0),
			"vy": -randf_range(18.0, 32.0),
			"age": 0.0,
			"life": randf_range(0.45, 1.0),
			"code": spark_codes[randi_range(0, spark_codes.size() - 1)]
		})
	for i: int in range(_torch_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _torch_sparks[i]
		sp["age"] = (sp["age"] as float) + dt
		if (sp["age"] as float) >= (sp["life"] as float):
			_torch_sparks.remove_at(i)
		else:
			sp["x"] = (sp["x"] as float) + ((sp["vx"] as float) + wind * 5.0) * dt
			sp["y"] = (sp["y"] as float) + (sp["vy"] as float) * dt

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
			bp["x"] = (bp["x"] as float) + ((bp["vx"] as float) + wind * 3.5) * dt
			bp["y"] = (bp["y"] as float) + (bp["vy"] as float) * dt

	for i: int in range(_fx_particles.size() - 1, -1, -1):
		var fx_p: Dictionary = _fx_particles[i]
		fx_p["age"] = (fx_p["age"] as float) + dt
		if (fx_p["age"] as float) >= (fx_p["life"] as float):
			_fx_particles.remove_at(i)
		else:
			fx_p["vy"] = (fx_p["vy"] as float) + (fx_p["gravity"] as float) * dt
			fx_p["x"] = (fx_p["x"] as float) + (fx_p["vx"] as float) * dt
			fx_p["y"] = (fx_p["y"] as float) + (fx_p["vy"] as float) * dt


# =============================================================================
# 4. RENDU PURE-ASCII TRUECOLOR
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

	# 1. CIEL CRÉPUSCULAIRE ALPIN (~38%, LUNE VOILÉE)
	BiomeProfiles.render_sky_backdrop(_canvas, _biome, origin_cx, origin_cy, world_tl, HORIZON_WORLD_Y, _sim_time, _stars)

	# 2. SOL ENNEIGÉ CALME, PARAPETS DU VIADUC, RAILS & VOIE DE TRIAGE + HALOS CHAUDS
	_draw_ground_and_lighting(origin_cx, origin_cy, t_gx, p_gy, t_flick)
	_draw_west_bridge_entry(origin_cx, origin_cy)
	_draw_fox_golden_footprints(origin_cx, origin_cy)

	# 3. Y-SORT : lanternes du viaduc, aiguillage gelé, sémaphores, wagon de triage, renard guide, joueur
	var entities: Array[Dictionary] = [
		{"y": SWITCH_POS.y, "type": 1},
		{"y": SWITCH_SIGNAL_POS.y, "type": 2},
		{"y": TRAIN_CAR_POS.y, "type": 3},
		{"y": EAST_SIGNAL_POS.y, "type": 4},
		{"y": _fox_pos.y, "type": 5},
		{"y": player_pos.y, "type": 6}
	]
	for i: int in range(LANTERN_POSTS.size()):
		entities.append({"y": LANTERN_POSTS[i].y, "type": 0, "idx": i})

	entities.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["y"] as float) < (b["y"] as float))

	var after_player: bool = false
	for ent: Dictionary in entities:
		var et: int = ent["type"] as int
		if et == 6:
			_canvas.mark_foreground = false
			_draw_player_walker(world_tl, player_pos, t_gx, torch_w.y / ch_h, t_flick)
			after_player = true
			continue
		if et == 5:
			_canvas.mark_foreground = false
			_draw_fox_guide(world_tl, t_gx, p_gy, t_flick)
			continue
		_canvas.mark_foreground = after_player
		match et:
			0:
				_draw_viaduct_lantern_post(LANTERN_POSTS[ent["idx"] as int], origin_cx, origin_cy)
			1:
				if _rail_switch != null:
					_rail_switch.draw_on_canvas(_canvas, origin_cx, origin_cy, _sim_time)
			2:
				_draw_siding_signal_post(SWITCH_SIGNAL_POS, origin_cx, origin_cy, _switch_thawed)
			3:
				_draw_siding_train_car(origin_cx, origin_cy, t_flick)
			4:
				var east_clear: bool = _switch_thawed or GameState.has_visited_zone("summit_station")
				_draw_siding_signal_post(EAST_SIGNAL_POS, origin_cx, origin_cy, east_clear)
	_canvas.mark_foreground = false

	# 4. PARTICULES FLOTTANTES (JAPPEMENTS, ÉTINCELLES, BUÉE, ÉCLATS DE GIVRE, NEIGE)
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

	var amber_lo: Color = Color(0.88, 0.54, 0.22, 1.0)
	var amber_hi: Color = Color(1.04, 0.80, 0.44, 1.0)

	# Halo chaud de la lanterne du joueur (sur glyphes existants uniquement : zéro clignotement)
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

	# Halos discrets des lanternes du viaduc et de la portière du wagon déverrouillée
	var warm_sources: Array[Vector2] = []
	for lp: Vector2 in LANTERN_POSTS:
		warm_sources.append(lp + Vector2(0.0, 26.0))
	if _switch_thawed:
		warm_sources.append(TRAIN_DOOR_POS + Vector2(0.0, 14.0))

	for ws: Vector2 in warm_sources:
		var s_gx: float = ws.x / cw
		var s_gy: float = ws.y / ch_h
		var s_cx: int = int(round(s_gx)) - origin_cx
		var s_cy: int = int(round(s_gy)) - origin_cy
		if s_cx + 20 < 0 or s_cx - 20 >= c_count:
			continue
		for gy: int in range(maxi(y_start, s_cy - 8), mini(r_count, s_cy + 10)):
			var wy: int = origin_cy + gy
			var dy_n: float = (float(wy) - s_gy) / 8.0
			var row_off: int = gy * c_count
			for gx: int in range(maxi(0, s_cx - 18), mini(c_count, s_cx + 19)):
				var di: int = row_off + gx
				if _canvas.chars[di] == 32:
					continue
				var wx: int = origin_cx + gx
				var dx_n: float = (float(wx) - s_gx) / 16.0
				var d2: float = dx_n * dx_n + dy_n * dy_n
				if d2 < 1.8:
					var glow: float = exp(-d2 * 1.7) * 0.56
					if glow > 0.04:
						_canvas.fg[di] = _canvas.fg[di].lerp(amber_lo, glow)


func _draw_west_bridge_entry(origin_cx: int, origin_cy: int) -> void:
	var x_end: int = int(round((WEST_BRIDGE_POS.x + 56.0) / _canvas.cell_w)) - origin_cx
	var x_start: int = maxi(0, x_end - 22)
	if x_end < 0 or x_start >= _canvas.cols:
		return
	var y_top: int = int(round(216.0 / _canvas.cell_h)) - origin_cy
	var y_bot: int = int(round(290.0 / _canvas.cell_h)) - origin_cy
	var cable_col: Color = Color(0.46, 0.54, 0.70, 1.0)
	var plank_col: Color = Color(0.32, 0.28, 0.34, 1.0)
	for gx: int in range(x_start, mini(_canvas.cols, x_end)):
		_canvas.put_str_char(gx, y_top - 1, "~" if (gx % 2 == 0) else "-", cable_col)
		_canvas.put_str_char(gx, y_bot + 1, "~" if (gx % 2 == 0) else "-", cable_col)
		if (gx % 3) == 0:
			for py: int in range(y_top, y_bot + 1):
				_canvas.put_str_char(gx, py, "|" if (py == y_top or py == y_bot) else "=", plank_col)


func _draw_fox_golden_footprints(origin_cx: int, origin_cy: int) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var snow_dim: Color = Color(0.22, 0.28, 0.42, 1.0)
	var gold_bright: Color = Color(1.22, 0.84, 0.30, 1.0)
	var amber_mid: Color = Color(0.92, 0.56, 0.18, 1.0)

	for fp: Dictionary in _fox_prints:
		var frac: float = clampf((fp["age"] as float) / (fp["life"] as float), 0.0, 1.0)
		var gx: int = int(round((fp["x"] as float) / cw)) - origin_cx
		var gy: int = int(round((fp["y"] as float) / ch_h)) - origin_cy
		if gx < 0 or gx >= _canvas.cols or gy < 0 or gy >= _canvas.rows:
			continue
		var col: Color
		var ch_str: String = "o" if (fp["code"] as int) == 111 else ":"
		if frac < 0.45:
			col = gold_bright.lerp(amber_mid, frac / 0.45)
		else:
			col = amber_mid.lerp(snow_dim, (frac - 0.45) / 0.55)
			if frac > 0.72:
				ch_str = "."
		_canvas.put_str_char(gx, gy, ch_str, col)


func _draw_viaduct_lantern_post(pos: Vector2, origin_cx: int, origin_cy: int) -> void:
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	if cx < -8 or cx > _canvas.cols + 8:
		return
	var iron: Color = Color(0.32, 0.36, 0.48, 1.0)
	var pulse: float = 0.88 + 0.12 * sin(_sim_time * 3.4 + pos.x * 0.01)
	var lamp: Color = Color(1.24, 0.84, 0.34, 1.0) * pulse
	var art: PackedStringArray = PackedStringArray([
		" .-. ",
		" |*| ",
		"  |  ",
		"  |  ",
		" /|\\ "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 2 + rx, base_y - 4 + ry, ch, lamp if ch == "*" else iron)


func _draw_siding_signal_post(pos: Vector2, origin_cx: int, origin_cy: int, is_clear: bool) -> void:
	var cx: int = int(round(pos.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(pos.y / _canvas.cell_h)) - origin_cy
	if cx < -10 or cx > _canvas.cols + 10:
		return
	var iron: Color = Color(0.34, 0.40, 0.52, 1.0)
	var pulse: float = 0.86 + 0.14 * sin(_sim_time * 2.4)
	var lamp_col: Color = Color(1.32, 0.94, 0.38, 1.0) * pulse if is_clear else Color(0.68, 0.34, 0.38, 1.0) * pulse
	var arm_top: String = "  .-.===/ " if is_clear else "  .-.===\\ "
	var art: PackedStringArray = PackedStringArray([
		arm_top,
		"  |*|   | ",
		"   |      ",
		"   |      ",
		"   |      ",
		"  /|\\     "
	])
	for ry: int in range(art.size()):
		for rx: int in range(art[ry].length()):
			var ch: String = art[ry].substr(rx, 1)
			if ch != " ":
				_canvas.put_str_char(cx - 3 + rx, base_y - 5 + ry, ch, lamp_col if ch == "*" else iron)


func _draw_siding_train_car(origin_cx: int, origin_cy: int, t_flick: float) -> void:
	# Wagon de voyageurs stationné sur la voie de triage en attente du train de 06h15 (vide à 23h42)
	var cx: int = int(round(TRAIN_CAR_POS.x / _canvas.cell_w)) - origin_cx
	var base_y: int = int(round(TRAIN_CAR_POS.y / _canvas.cell_h)) - origin_cy
	if cx < -30 or cx > _canvas.cols + 30:
		return

	var snow_top: Color = Color(0.76, 0.84, 0.96, 1.0)
	var hull_lo: Color = Color(0.22, 0.25, 0.36, 1.0)
	var hull_hi: Color = Color(0.38, 0.44, 0.58, 1.0)
	var frost_win: Color = Color(0.32, 0.42, 0.58, 1.0)
	var faint_lamp: Color = Color(0.78, 0.58, 0.30, 1.0) * (0.82 + 0.16 * sin(_sim_time * 4.3))
	var door_col: Color = Color(1.26, 0.88, 0.38, 1.0) * t_flick if _switch_thawed else Color(0.56, 0.74, 0.94, 1.0)
	var plaque_col: Color = Color(0.92, 0.82, 0.56, 1.0)

	var door_row1: String = " | [~.~] [~.~] |*:*| [~.~] [~.~] | " if _switch_thawed else " | [~.~] [~.~] |###| [~.~] [~.~] | "
	var door_row2: String = " | [.:.] [.:.] |*:*| [.:.] [.:.] | " if _switch_thawed else " | [.:.] [.:.] |###| [.:.] [.:.] | "
	var art: PackedStringArray = PackedStringArray([
		"  .-~*~-~*~-~*~-~*~-~*~-~*~-~*~-.  ",
		" /=============06:15=============\\ ",
		door_row1,
		door_row2,
		" |=================|=============| ",
		"  `--(o)==(o)----[_]----(o)==(o)-' "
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
			elif ry == 1 and rx >= 15 and rx <= 19:
				col = plaque_col
			elif (ry == 2 or ry == 3) and rx >= 15 and rx <= 19:
				col = door_col
			elif (ry == 2 or ry == 3) and (ch == "~" or ch == "." or ch == ":"):
				col = faint_lamp if (ch == ":" and (rx >= 9 and rx <= 24)) else frost_win
			elif ch == "=" or ch == "[" or ch == "]":
				col = hull_hi
			else:
				col = hull_lo
			_canvas.put_str_char(px, py, ch, col)


func _draw_fox_guide(world_tl: Vector2, t_gx: float, p_gy: float, t_flick: float) -> void:
	var sprite_state: String = "sit" if _fox_state == "arrived" else ("hop" if (_fox_state == "hopping" or _fox_state == "settling") else "wait")
	var frame_idx: int = int(_sim_time * 9.5) if sprite_state == "hop" else int(_sim_time * 1.4)
	var pair: Array = WinterfallSprites.get_fox_guide_frame(_fox_facing_right, sprite_state, frame_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var pal: Dictionary = WinterfallSprites.FOX_COLORS

	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var sh: int = art.size()
	var sw: int = art[0].length()
	var fx_world: float = _fox_pos.x
	var fy_world: float = _fox_pos.y - _fox_hop_arc_y
	var screen_x0: float = (fx_world - world_tl.x) - float(sw) * cw * 0.5
	var screen_y0: float = (fy_world - world_tl.y) - float(sh - 1) * ch_h

	var f_gx: float = fx_world / cw
	var f_gy: float = fy_world / ch_h
	var warm: float = clampf(exp(-(((f_gx - t_gx) / 26.0) ** 2 + ((f_gy - p_gy) / 15.0) ** 2) * 1.35) * t_flick, 0.0, 0.72)

	_canvas.emit_floating_sprite_halo(screen_x0, screen_y0, art, mask, "")

	for ry: int in range(sh):
		var py: float = screen_y0 + float(ry) * ch_h
		var line: String = art[ry]
		var mline: String = mask[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var zone: String = mline.substr(rx, 1)
			if ch == " ":
				continue
			var px: float = screen_x0 + float(rx) * cw
			var base_col: Color = pal.get(zone, pal["R"]) as Color
			var lit_col: Color = base_col.lerp(Color(1.06, 0.82, 0.42, 1.0), 0.16 + warm * 0.42)
			if zone == "E":
				lit_col = Color(1.25, 1.08, 0.72, 1.0)
			_canvas.put_floating_str_char(px, py, ch, lit_col, true, true)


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
				col = (palette["K"] as Color).lerp(Color(1.0, 0.80, 0.56, 1.0), 0.28 * t_flick)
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
					col = base_col.lerp(night_shadow, clampf((0.42 - facing_torch) * 0.55, 0.0, 0.22))
			_canvas.put_floating_str_char(px, py, ch, col, true, zone != "T")


func _draw_weather_and_particles(world_tl: Vector2, vp_size: Vector2) -> void:
	var cw: float = _canvas.cell_w
	var ch_h: float = _canvas.cell_h
	var max_x: float = vp_size.x + cw * 2.0
	var max_y: float = vp_size.y + ch_h

	# 1. Fines rafales basses
	for ww: Dictionary in _wind_wisps:
		var sx0: float = (ww["x"] as float) - world_tl.x
		var sy: float = (ww["y"] as float) - world_tl.y
		if sx0 < -cw * 10.0 or sx0 > max_x or sy < -ch_h or sy > max_y:
			continue
		var wlen: int = ww["len"] as int
		var alpha: float = 0.16 + 0.10 * sin(_sim_time * 1.2 + (ww["phase"] as float))
		var col: Color = Color(0.54, 0.64, 0.82, alpha)
		for k: int in range(wlen):
			if (k % 2) == 1:
				continue
			_canvas.put_floating_char(sx0 + float(k) * cw, sy, 45 if (k % 4 == 0) else 126, col, false, false)

	# 2. Petits souffles dorés lors des jappements du renard
	for yp: Dictionary in _fox_yap_puffs:
		var sx: float = (yp["x"] as float) - world_tl.x
		var sy: float = (yp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((yp["age"] as float) / (yp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.22, 0.88, 0.42, 0.92).lerp(Color(0.58, 0.36, 0.16, 0.0), frac)
		_canvas.put_floating_char(sx, sy, yp["code"] as int, col, false, false)

	# 3. Éclats de givre & vapeur de dégel de l'aiguillage
	for fx_p: Dictionary in _fx_particles:
		var sx: float = (fx_p["x"] as float) - world_tl.x
		var sy: float = (fx_p["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((fx_p["age"] as float) / (fx_p["life"] as float), 0.0, 1.0)
		var c: Color = fx_p["color"] as Color
		c.a *= (1.0 - frac)
		_canvas.put_floating_char(sx, sy, fx_p["code"] as int, c, false, false)

	# 4. Étincelles de torche & buée froide
	for sp: Dictionary in _torch_sparks:
		var sx: float = (sp["x"] as float) - world_tl.x
		var sy: float = (sp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((sp["age"] as float) / (sp["life"] as float), 0.0, 1.0)
		var col: Color = Color(1.42, 1.04, 0.36, 1.0).lerp(Color(0.66, 0.26, 0.08, 0.2), frac)
		_canvas.put_floating_char(sx, sy, sp["code"] as int, col, false, false)

	for bp: Dictionary in _breath_puffs:
		var sx: float = (bp["x"] as float) - world_tl.x
		var sy: float = (bp["y"] as float) - world_tl.y
		if sx < -cw or sx > max_x or sy < -ch_h or sy > max_y:
			continue
		var frac: float = clampf((bp["age"] as float) / (bp["life"] as float), 0.0, 1.0)
		var code: int = 111 if frac < 0.35 else (126 if frac < 0.72 else 46)
		var col: Color = Color(0.74, 0.84, 0.96, 0.85).lerp(Color(0.22, 0.28, 0.44, 0.0), frac)
		_canvas.put_floating_char(sx, sy, code, col, false, false)

	# 5. Neige oblique alpine maîtrisée
	var w_cfg: Dictionary = _biome["weather"] as Dictionary
	var c0: Color = w_cfg["c0"] as Color
	var c1: Color = w_cfg["c1"] as Color
	var c2: Color = w_cfg["c2"] as Color
	var base_count: float = float(w_cfg.get("count", 110))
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
