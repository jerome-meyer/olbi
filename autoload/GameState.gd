extends Node

## Autoload persistant : état de partie (flags, inventaire, zones visitées, indices, sauvegarde JSON user://save.json),
## paramètres graphiques/audio temps réel (user://settings.cfg), dialogues JSON et audio ambiant.

signal clue_found(clue_id: String, total_clues: int)
signal flag_changed(flag_id: String, value: Variant)
signal item_added(item_id: String)
signal gender_changed(gender: String)
signal zone_changed(zone_name: String)
signal settings_changed()

const AMBIENT_AUDIO_PATH: String = "res://assets/audio/ambient.ogg"
const DIALOGUES_JSON_PATH: String = "res://data/dialogues.json"
const SAVE_FILE_PATH: String = "user://save.json"
const SETTINGS_FILE_PATH: String = "user://settings.cfg"

const DEFAULT_AMBIENT_DB: float = -14.5
const INTERIOR_AMBIENT_DB: float = -17.0
const INTERIOR_ZONES: PackedStringArray = [
	"fox_burrow",
	"rabbit_warren",
	"hamlet_house",
	"hamlet_workshop",
	"beaver_lodge",
	"ermine_hollow",
	"bell_tower_sanctuary",
	"bird_sanctuary",
	"train_car_interior",
	"station_waiting_room"
]

const ZONE_SCENE_PATHS: Dictionary = {
	"forest": "res://scenes/Forest.tscn",
	"fox_burrow": "res://scenes/FoxBurrow.tscn",
	"hamlet": "res://scenes/Hamlet.tscn",
	"rabbit_warren": "res://scenes/RabbitWarren.tscn",
	"hamlet_house": "res://scenes/HamletHouse.tscn",
	"hamlet_workshop": "res://scenes/HamletWorkshop.tscn",
	"mirror_lake": "res://scenes/MirrorLake.tscn",
	"beaver_lodge": "res://scenes/BeaverLodge.tscn",
	"crystal_caves": "res://scenes/CrystalCaves.tscn",
	"ermine_hollow": "res://scenes/ErmineHollow.tscn",
	"dead_woods": "res://scenes/DeadWoods.tscn",
	"bell_tower_sanctuary": "res://scenes/BellTowerSanctuary.tscn",
	"viaduct_approach": "res://scenes/ViaductApproach.tscn",
	"train_car_interior": "res://scenes/TrainCarInterior.tscn",
	"summit_station": "res://scenes/SummitStation.tscn",
	"station_waiting_room": "res://scenes/StationWaitingRoom.tscn"
}

const CLUE_TITLES: Dictionary = {
	"fox_scarf": "Écharpe en laine sombre (Tanière du renard)",
	"fox_note": "Note du 23 décembre (Tanière du renard)",
	"rabbit_watch": "Montre à gousset figée à 23h42 (Terrier des lapins)",
	"rabbit_ticket": "Billet de train du 24 décembre, 06h15 (Terrier des lapins)",
	"hamlet_table": "Table encore tiède (Chalet Silencieux)",
	"hamlet_diary": "Carnet près de la fenêtre givrée (Chalet Silencieux)",
	"workshop_plans": "Plans des galeries sous le Lac Miroir (Ancien Atelier)",
	"workshop_ledger": "Registre d'entretien du 23 décembre (Ancien Atelier)",
	"lake_pier_note": "Note du 23 décembre au soir (Ponton du Lac Miroir)",
	"beaver_compass": "Boussole en laiton figée (Hutte des castors)",
	"beaver_note": "Feuillet humide sur la galerie de cristal (Hutte des castors)",
	"islet_stele": "Stèle rongée par le givre (Îlot du Lac Miroir)",
	"cave_cart_note": "Carnet d'entretien du 19 décembre (Wagonnet des Grottes)",
	"ermine_tablet": "Dalle ancienne tiédie par la source (Niche des hermines)",
	"ermine_note": "Fragment de lettre sous un galet (Niche des hermines)",
	"cave_gate_stele": "Linteau de pierre sombre (Grille Est des Grottes)",
	"sawmill_note": "Feuille du 23 déc., 23h35 (Scierie gelée)",
	"sanctuary_nest_pages": "Pages arrachées d'un carnet (Sanctuaire des oiseaux)",
	"sanctuary_bellkeeper_note": "Cahier du sonneur de cloches (Sanctuaire des oiseaux)",
	"bridge_sign": "Panneau du Pont Suspendu (Vers la Gare du Col)",
	"train_luggage": "Bagages étiquetés & cadeaux ficelés (Wagon de voyageurs)",
	"train_tickets": "Billets réservés — 24 déc. 06h15 (Wagon de voyageurs)",
	"train_conductor_log": "Feuille de service du chef de train (Wagon de voyageurs)",
	"summit_sign": "Plaque d'altitude 1 840 m (Col de la Vallée)",
	"station_board": "Panneau des départs 06h15 (Gare du Col)",
	"station_last_note": "Dernière page du carnet (Salle d'attente du Col)"
}

const ITEM_LABELS: Dictionary = {
	"rusty_key": "Clef de fer givrée",
	"lantern_prism": "Prisme de lanterne fissuré",
	"station_pass": "Vieux laissez-passer du Col",
	"brass_bell": "Clochette de bronze muette"
}

# --- État de partie persistant (sauvegardé dans user://save.json) ---
var player_gender: String = "homme"
var clues_found: Array[String] = []
var seen_thoughts: Array[String] = []
var flags: Dictionary = {}
var inventory: Array[String] = []
var visited_zones: Array[String] = []
var current_zone: String = "menu"
var last_scene_path: String = "res://scenes/Forest.tscn"
var last_player_pos: Vector2 = Vector2(0.0, 200.0)
var return_positions: Dictionary = {}
var unlocked_endings: Array[String] = [] # Liste persistante des fins débloquées ("dawn", "eternal_night")

# --- État temps réel ---
var has_pending_spawn: bool = false
var pending_spawn_position: Vector2 = Vector2.ZERO
var is_dialogue_open: bool = false
var is_cinematic_active: bool = false
var is_overlay_open: bool = false
var ending_film_return_scene: String = "res://scenes/EndingCredits.tscn"

var active_ending_id: String = "": # "dawn" | "eternal_night"
	set(value):
		active_ending_id = value
		if last_ending_type != value:
			last_ending_type = value

var last_ending_type: String = "": # "dawn" | "eternal_night" (synchronisé avec active_ending_id)
	set(value):
		last_ending_type = value
		if active_ending_id != value:
			active_ending_id = value

# --- Options graphiques & audio (sauvegardées dans user://settings.cfg) ---
var ascii_density: String = "standard" # "fine" | "standard" | "retro"
var bg_mode: String = "polar"          # "polar" (#050916) | "amoled" (#000000)
var glow_mode: String = "subtle"       # "off" | "subtle" | "intense"
var weather_density: String = "normal" # "low" | "normal" | "dense"
var minimap_mode: String = "off"       # "off" | "subtle"
var gamepad_vibration: bool = true     # Vibrations manette (activées par défaut)
var music_volume: float = 0.75         # 0.0 .. 1.0 (bus Music)
var sfx_volume: float = 0.75           # 0.0 .. 1.0 (bus SFX)
var ambient_volume: float = 0.75       # Alias rétro-compatible synchronisé avec sfx_volume

var _ambient_player: AudioStreamPlayer = null
var _volume_tween: Tween = null
var _dialogues: Dictionary = {}
var _dialogues_loaded: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_load_dialogues()
	_setup_ambient_audio()


func _exit_tree() -> void:
	if _volume_tween != null and _volume_tween.is_valid():
		_volume_tween.kill()
	if _ambient_player != null:
		_ambient_player.stop()
		_ambient_player.stream = null


func is_gameplay_locked() -> bool:
	return is_dialogue_open or is_cinematic_active or is_overlay_open or SceneManager.is_transitioning


# =============================================================================
# 1. DIALOGUES CENTRALISÉS (data/dialogues.json)
# =============================================================================
func _load_dialogues() -> void:
	if _dialogues_loaded:
		return
	_dialogues_loaded = true
	if not FileAccess.file_exists(DIALOGUES_JSON_PATH):
		push_warning("GameState: fichier dialogues introuvable : %s" % DIALOGUES_JSON_PATH)
		return
	var raw_text: String = FileAccess.get_file_as_string(DIALOGUES_JSON_PATH)
	var parsed: Variant = JSON.parse_string(raw_text)
	if parsed is Dictionary:
		_dialogues = parsed as Dictionary
	else:
		push_warning("GameState: échec de lecture JSON dans %s" % DIALOGUES_JSON_PATH)


func get_dialogue_lines(entry_id: String, fallback: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	_load_dialogues()
	if not _dialogues.has(entry_id):
		return fallback
	var entry: Variant = _dialogues[entry_id]
	var text: String = ""
	if entry is String:
		text = entry as String
	elif entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		if d.has(player_gender):
			text = str(d[player_gender])
		elif d.has("default"):
			text = str(d["default"])
	if text.is_empty():
		return fallback
	return text.split("\n", false)


func get_dialogue_tag(entry_id: String, is_new: bool) -> String:
	if not is_new:
		return ""
	_load_dialogues()
	if not _dialogues.has(entry_id):
		return ""
	var entry: Variant = _dialogues[entry_id]
	if entry is Dictionary:
		return str((entry as Dictionary).get("tag_new", ""))
	return ""


func get_clue_title(clue_id: String) -> String:
	return str(CLUE_TITLES.get(clue_id, clue_id))


func get_item_label(item_id: String) -> String:
	return str(ITEM_LABELS.get(item_id, item_id))


func get_complete_diary_pages(gender_override: String = "") -> Array[Dictionary]:
	_load_dialogues()
	var out: Array[Dictionary] = []
	if not _dialogues.has("complete_diary"):
		return out
	var diary_entry: Variant = _dialogues["complete_diary"]
	if not (diary_entry is Dictionary):
		return out
	var raw_pages: Variant = (diary_entry as Dictionary).get("pages", [])
	if not (raw_pages is Array):
		return out
	var g: String = gender_override.to_lower() if not gender_override.is_empty() else player_gender
	if g != "homme" and g != "femme":
		g = "homme"
	for p: Variant in raw_pages as Array:
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p as Dictionary
		var body: String = str(pd.get(g, pd.get("default", "")))
		out.append({
			"id": str(pd.get("id", "")),
			"number": int(pd.get("number", out.size() + 1)),
			"title": str(pd.get("title", "")),
			"date": str(pd.get("date", "")),
			"text": body
		})
	return out


# =============================================================================
# 2. PROGRESSION : GENRE, ZONES, FLAGS, INVENTAIRE & INDICES
# =============================================================================
func set_player_gender(gender: String) -> void:
	var normalized: String = gender.to_lower()
	if normalized != "homme" and normalized != "femme":
		normalized = "homme"
	player_gender = normalized
	gender_changed.emit(player_gender)


func set_current_zone(zone_name: String) -> void:
	current_zone = zone_name
	if zone_name != "menu" and not zone_name.is_empty():
		mark_zone_visited(zone_name)
		var parent_biome: String = BiomeProfiles.get_parent_biome(zone_name)
		mark_zone_visited(parent_biome)
		if ZONE_SCENE_PATHS.has(zone_name):
			last_scene_path = str(ZONE_SCENE_PATHS[zone_name])
		save_game()
	zone_changed.emit(current_zone)
	_update_ambient_volume_for_zone(zone_name)


func mark_zone_visited(zone_id: String) -> void:
	if zone_id.is_empty() or visited_zones.has(zone_id):
		return
	visited_zones.append(zone_id)


func has_visited_zone(zone_id: String) -> bool:
	return visited_zones.has(zone_id)


func register_clue(clue_id: String) -> bool:
	if clue_id.is_empty() or clues_found.has(clue_id):
		return false
	clues_found.append(clue_id)
	clue_found.emit(clue_id, clues_found.size())
	save_game()
	return true


func has_clue(clue_id: String) -> bool:
	return clues_found.has(clue_id)


func set_flag(flag_id: String, value: Variant = true) -> void:
	if flag_id.is_empty():
		return
	var changed: bool = (not flags.has(flag_id)) or (flags[flag_id] != value)
	flags[flag_id] = value
	if flag_id == "ending_dawn_seen":
		_sync_unlocked_ending("dawn", bool(value))
	elif flag_id == "ending_eternal_night_seen":
		_sync_unlocked_ending("eternal_night", bool(value))
	if changed:
		flag_changed.emit(flag_id, value)
		save_game()


func _sync_unlocked_ending(ending_id: String, unlocked: bool) -> void:
	if unlocked:
		if not unlocked_endings.has(ending_id):
			unlocked_endings.append(ending_id)
	else:
		unlocked_endings.erase(ending_id)


func get_flag(flag_id: String, default_value: Variant = false) -> Variant:
	return flags.get(flag_id, default_value)


func has_flag(flag_id: String) -> bool:
	return bool(flags.get(flag_id, false))


func add_item(item_id: String) -> bool:
	if item_id.is_empty() or inventory.has(item_id):
		return false
	inventory.append(item_id)
	item_added.emit(item_id)
	save_game()
	return true


func has_item(item_id: String) -> bool:
	return inventory.has(item_id)


func remove_item(item_id: String) -> bool:
	if not inventory.has(item_id):
		return false
	inventory.erase(item_id)
	save_game()
	return true


func mark_thought_seen(thought_id: String) -> bool:
	if thought_id.is_empty() or seen_thoughts.has(thought_id):
		return false
	seen_thoughts.append(thought_id)
	return true


func has_seen_thought(thought_id: String) -> bool:
	return seen_thoughts.has(thought_id)


func get_clue_tier() -> int:
	var count: int = clues_found.size()
	if count >= 6:
		return 3
	if count >= 3:
		return 2
	if count >= 1:
		return 1
	return 0


func save_return_position(zone_name: String, pos: Vector2) -> void:
	return_positions[zone_name] = pos


func get_return_position(zone_name: String, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if return_positions.has(zone_name):
		return return_positions[zone_name] as Vector2
	return fallback


func queue_spawn_position(pos: Vector2) -> void:
	pending_spawn_position = pos
	has_pending_spawn = true


func consume_pending_spawn(fallback: Vector2) -> Vector2:
	if has_pending_spawn:
		has_pending_spawn = false
		last_player_pos = pending_spawn_position
		return pending_spawn_position
	last_player_pos = fallback
	return fallback


func reset_run() -> void:
	clues_found.clear()
	seen_thoughts.clear()
	flags.clear()
	inventory.clear()
	visited_zones.clear()
	return_positions.clear()
	last_scene_path = "res://scenes/Forest.tscn"
	last_player_pos = Vector2(0.0, 200.0)
	has_pending_spawn = false
	pending_spawn_position = Vector2.ZERO
	is_dialogue_open = false
	is_cinematic_active = false
	is_overlay_open = false


# =============================================================================
# 3. SAUVEGARDE / CHARGEMENT AUTOMATIQUE JSON (user://save.json)
# =============================================================================
func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_FILE_PATH)


func save_game(capture_player_pos: bool = true) -> void:
	if current_zone == "menu" or current_zone.is_empty():
		return

	# Capture la position courante du joueur si disponible dans la scène active
	if capture_player_pos:
		var player_node: Node = get_tree().get_first_node_in_group("player")
		if player_node is Node2D:
			last_player_pos = (player_node as Node2D).global_position

	var ret_serialized: Dictionary = {}
	for k: Variant in return_positions.keys():
		var v: Vector2 = return_positions[k] as Vector2
		ret_serialized[str(k)] = [v.x, v.y]

	var payload: Dictionary = {
		"version": 2,
		"player_gender": player_gender,
		"current_zone": current_zone,
		"last_scene_path": last_scene_path,
		"last_player_pos": [last_player_pos.x, last_player_pos.y],
		"clues_found": clues_found,
		"seen_thoughts": seen_thoughts,
		"flags": flags,
		"inventory": inventory,
		"visited_zones": visited_zones,
		"return_positions": ret_serialized,
		"unlocked_endings": unlocked_endings,
		"last_ending_type": last_ending_type
	}

	var f: FileAccess = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("GameState: impossible d'écrire %s" % SAVE_FILE_PATH)
		return
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()


func record_ending_unlocked(flag_id: String, preserve_scene: String, preserve_zone: String, preserve_pos: Vector2) -> void:
	if flag_id.is_empty():
		return
	flags[flag_id] = true
	if flag_id == "ending_dawn_seen":
		_sync_unlocked_ending("dawn", true)
		last_ending_type = "dawn"
	elif flag_id == "ending_eternal_night_seen":
		_sync_unlocked_ending("eternal_night", true)
		last_ending_type = "eternal_night"
	current_zone = preserve_zone
	last_scene_path = preserve_scene
	last_player_pos = preserve_pos
	flag_changed.emit(flag_id, true)
	save_game(false)


func get_unlocked_endings() -> Array[String]:
	var res: Array[String] = []
	for e: String in unlocked_endings:
		if (e == "dawn" or e == "eternal_night") and not res.has(e):
			res.append(e)
	if has_flag("ending_dawn_seen") and not res.has("dawn"):
		res.append("dawn")
	if has_flag("ending_eternal_night_seen") and not res.has("eternal_night"):
		res.append("eternal_night")
	return res


func get_saved_unlocked_endings() -> Array[String]:
	# Inspecte à la fois la mémoire courante et user://save.json (pour le menu SOUVENIRS dès le démarrage)
	var res: Array[String] = get_unlocked_endings()
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return res
	var raw: String = FileAccess.get_file_as_string(SAVE_FILE_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return res
	var data: Dictionary = parsed as Dictionary
	var saved_list: Variant = data.get("unlocked_endings", [])
	if saved_list is Array:
		for item: Variant in saved_list as Array:
			var eid: String = str(item)
			if (eid == "dawn" or eid == "eternal_night") and not res.has(eid):
				res.append(eid)
	var saved_flags: Variant = data.get("flags", {})
	if saved_flags is Dictionary:
		var sf: Dictionary = saved_flags as Dictionary
		if bool(sf.get("ending_dawn_seen", false)) and not res.has("dawn"):
			res.append("dawn")
		if bool(sf.get("ending_eternal_night_seen", false)) and not res.has("eternal_night"):
			res.append("eternal_night")
	return res


func has_any_unlocked_ending() -> bool:
	return not get_saved_unlocked_endings().is_empty()


func sync_gender_from_save() -> void:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return
	var raw: String = FileAccess.get_file_as_string(SAVE_FILE_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var g: String = str((parsed as Dictionary).get("player_gender", ""))
		if g == "homme" or g == "femme":
			set_player_gender(g)


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return false
	var raw: String = FileAccess.get_file_as_string(SAVE_FILE_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed as Dictionary

	reset_run()
	set_player_gender(str(data.get("player_gender", "homme")))
	current_zone = str(data.get("current_zone", "forest"))
	last_scene_path = str(data.get("last_scene_path", ZONE_SCENE_PATHS.get(current_zone, "res://scenes/Forest.tscn")))

	var pos_arr: Variant = data.get("last_player_pos", [0.0, 200.0])
	if pos_arr is Array and (pos_arr as Array).size() >= 2:
		var a: Array = pos_arr as Array
		last_player_pos = Vector2(float(a[0]), float(a[1]))

	for c: Variant in data.get("clues_found", []):
		clues_found.append(str(c))
	for th: Variant in data.get("seen_thoughts", []):
		seen_thoughts.append(str(th))
	for it: Variant in data.get("inventory", []):
		inventory.append(str(it))
	for vz: Variant in data.get("visited_zones", []):
		visited_zones.append(str(vz))

	var saved_flags: Variant = data.get("flags", {})
	if saved_flags is Dictionary:
		flags = (saved_flags as Dictionary).duplicate(true)

	unlocked_endings.clear()
	var saved_endings: Variant = data.get("unlocked_endings", [])
	if saved_endings is Array:
		for e: Variant in saved_endings as Array:
			var eid: String = str(e)
			if (eid == "dawn" or eid == "eternal_night") and not unlocked_endings.has(eid):
				unlocked_endings.append(eid)
	if bool(flags.get("ending_dawn_seen", false)) and not unlocked_endings.has("dawn"):
		unlocked_endings.append("dawn")
	if bool(flags.get("ending_eternal_night_seen", false)) and not unlocked_endings.has("eternal_night"):
		unlocked_endings.append("eternal_night")

	var saved_last_ending: String = str(data.get("last_ending_type", ""))
	if saved_last_ending == "dawn" or saved_last_ending == "eternal_night":
		last_ending_type = saved_last_ending

	var saved_ret: Variant = data.get("return_positions", {})
	if saved_ret is Dictionary:
		for k: Variant in (saved_ret as Dictionary).keys():
			var rv: Variant = (saved_ret as Dictionary)[k]
			if rv is Array and (rv as Array).size() >= 2:
				return_positions[str(k)] = Vector2(float((rv as Array)[0]), float((rv as Array)[1]))

	return true


func continue_saved_game() -> bool:
	if not load_game():
		return false
	var target: String = last_scene_path if ResourceLoader.exists(last_scene_path) else "res://scenes/Forest.tscn"
	SceneManager.transition_to(target, current_zone, last_player_pos, 0.55)
	return true


func delete_save() -> void:
	unlocked_endings.clear()
	last_ending_type = ""
	if FileAccess.file_exists(SAVE_FILE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE_PATH))


# =============================================================================
# 4. OPTIONS GRAPHIQUES & AUDIO EN DIRECT (user://settings.cfg)
# =============================================================================
func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_FILE_PATH) != OK:
		return
	ascii_density = str(cfg.get_value("graphics", "ascii_density", "standard"))
	bg_mode = str(cfg.get_value("graphics", "bg_mode", "polar"))
	glow_mode = str(cfg.get_value("graphics", "glow_mode", "subtle"))
	weather_density = str(cfg.get_value("graphics", "weather_density", "normal"))
	minimap_mode = str(cfg.get_value("hud", "minimap_mode", "off"))
	gamepad_vibration = bool(cfg.get_value("controls", "gamepad_vibration", true))
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.75)), 0.0, 1.0)
	var fallback_sfx: float = float(cfg.get_value("audio", "ambient_volume", 0.75))
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", fallback_sfx)), 0.0, 1.0)
	ambient_volume = sfx_volume


func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("graphics", "ascii_density", ascii_density)
	cfg.set_value("graphics", "bg_mode", bg_mode)
	cfg.set_value("graphics", "glow_mode", glow_mode)
	cfg.set_value("graphics", "weather_density", weather_density)
	cfg.set_value("hud", "minimap_mode", minimap_mode)
	cfg.set_value("controls", "gamepad_vibration", gamepad_vibration)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ambient_volume", sfx_volume)
	cfg.save(SETTINGS_FILE_PATH)


func apply_setting(key: String, value: Variant) -> void:
	match key:
		"ascii_density":
			ascii_density = str(value)
		"bg_mode":
			bg_mode = str(value)
		"glow_mode":
			glow_mode = str(value)
		"weather_density":
			weather_density = str(value)
		"minimap_mode":
			minimap_mode = str(value)
		"gamepad_vibration":
			gamepad_vibration = bool(value)
		"music_volume":
			music_volume = clampf(float(value), 0.0, 1.0)
		"sfx_volume", "ambient_volume":
			sfx_volume = clampf(float(value), 0.0, 1.0)
			ambient_volume = sfx_volume
	save_settings()
	_update_ambient_volume_for_zone(current_zone)
	settings_changed.emit()


func get_ascii_preset_index() -> int:
	match ascii_density:
		"fine":
			return 0
		"retro":
			return 2
		_:
			return 1 # "standard"


func resolve_bg_color(base_col: Color) -> Color:
	if bg_mode == "amoled":
		return Color(0.0, 0.0, 0.0, 1.0)
	return base_col


func get_weather_density_multiplier() -> float:
	match weather_density:
		"low":
			return 0.45
		"dense":
			return 1.50
		_:
			return 1.0


func apply_glow_to_environment(env: Environment) -> void:
	if env == null:
		return
	match glow_mode:
		"off":
			env.glow_enabled = false
		"intense":
			env.glow_enabled = true
			env.glow_intensity = 0.85
			env.glow_strength = 1.05
			env.glow_bloom = 0.16
		_:
			env.glow_enabled = true
			env.glow_intensity = 0.55
			env.glow_strength = 0.85
			env.glow_bloom = 0.08


# =============================================================================
# 5. AUDIO AMBIANT
# =============================================================================
func _setup_ambient_audio() -> void:
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientAudioPlayer"
	_ambient_player.bus = &"Music"
	_ambient_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_ambient_player.volume_db = _compute_ambient_db(current_zone)
	add_child(_ambient_player)

	# Dans un export Godot (.pck), les ressources importées passent par ResourceLoader.exists()
	# (FileAccess.file_exists() renvoie false sur le .ogg brut, remplacé par .ogg.import).
	var stream: AudioStream = null
	if ResourceLoader.exists(AMBIENT_AUDIO_PATH):
		stream = ResourceLoader.load(AMBIENT_AUDIO_PATH) as AudioStream
	if stream == null and FileAccess.file_exists(AMBIENT_AUDIO_PATH):
		stream = AudioStreamOggVorbis.load_from_file(AMBIENT_AUDIO_PATH)
	if stream == null:
		push_warning("GameState: piste musicale introuvable : %s" % AMBIENT_AUDIO_PATH)
		return

	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_ambient_player.stream = stream
	_ambient_player.volume_db = -34.0
	_ambient_player.play()
	_volume_tween = create_tween()
	_volume_tween.tween_property(_ambient_player, "volume_db", _compute_ambient_db(current_zone), 1.8)


func _compute_ambient_db(zone_name: String) -> float:
	# Le volume global de la musique est piloté directement par le bus Music dans AudioManager ;
	# ici on applique uniquement le niveau nominal + l'atténuation douce cocon (-2.5 dB) dans les intérieurs.
	return INTERIOR_AMBIENT_DB if INTERIOR_ZONES.has(zone_name) else DEFAULT_AMBIENT_DB


func _update_ambient_volume_for_zone(zone_name: String) -> void:
	if _ambient_player == null or not _ambient_player.playing:
		return
	var target_db: float = _compute_ambient_db(zone_name)
	if _volume_tween != null and _volume_tween.is_valid():
		_volume_tween.kill()
	_volume_tween = create_tween()
	_volume_tween.tween_property(_ambient_player, "volume_db", target_db, 0.45)
