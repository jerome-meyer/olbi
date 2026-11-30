extends Node

## Suite de tests end-to-end headless pour OLBI (6 biomes, 8 intérieurs, 4 énigmes,
## sauvegardes/rechargements, 2 genres, Carte M, Carnet Tab, options graphiques et 2 fins).
##
## Exécution recommandée (charge automatiquement les 5 autoloads de project.godot) :
##   godot --headless --path /home/jerome/Documents/olbi res://tests/full_playthrough_test.tscn

const SAVE_PATH: String = "user://save.json"
const SETTINGS_PATH: String = "user://settings.cfg"

var _failures: Array[String] = []
var _checks_passed: int = 0

var _backup_save_exists: bool = false
var _backup_save_text: String = ""
var _backup_settings_exists: bool = false
var _backup_settings_text: String = ""


func _ready() -> void:
	call_deferred("_run_all_tests")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_checks_passed += 1
	else:
		_failures.append(msg)
		printerr("[FAIL] %s" % msg)


func _section(title: String) -> void:
	print("\n=== %s ===" % title)


func _backup_user_files() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		_backup_save_exists = true
		_backup_save_text = FileAccess.get_file_as_string(SAVE_PATH)
	if FileAccess.file_exists(SETTINGS_PATH):
		_backup_settings_exists = true
		_backup_settings_text = FileAccess.get_file_as_string(SETTINGS_PATH)


func _restore_user_files() -> void:
	if _backup_save_exists:
		var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(_backup_save_text)
			f.close()
	elif FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

	if _backup_settings_exists:
		var fs: FileAccess = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		if fs != null:
			fs.store_string(_backup_settings_text)
			fs.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))

	GameState.load_settings()


func _spawn_scene(scene_path: String) -> Node:
	var packed: PackedScene = load(scene_path) as PackedScene
	_assert(packed != null, "Impossible de charger la scène : %s" % scene_path)
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	_assert(inst != null, "Impossible d'instancier la scène : %s" % scene_path)
	if inst == null:
		return null
	add_child(inst)
	await get_tree().process_frame
	await get_tree().process_frame
	return inst


func _free_scene(inst: Node) -> void:
	if inst != null and is_instance_valid(inst):
		inst.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame


func _in_rect(pos: Vector2, pmin: Vector2, pmax: Vector2) -> bool:
	return pos.x >= pmin.x and pos.x <= pmax.x and pos.y >= pmin.y and pos.y <= pmax.y


func _run_all_tests() -> void:
	print("=================================================================")
	print("  OLBI — FULL PLAYTHROUGH & NARRATIVE QA AUDIT (HEADLESS)")
	print("=================================================================")
	_backup_user_files()

	# S'assurer qu'aucune cinématique/overlay ne bloque le runner
	CinematicManager.cancel()
	ExplorationOverlays.close_overlay()
	GameState.reset_run()
	GameState.delete_save()

	_test_dialogue_and_clue_integrity()
	await _test_all_scenes_instantiation()
	_test_all_portal_and_spawn_bounds()
	await _test_full_playthrough_puzzles_and_saves()
	await _test_overlays_genders_and_graphic_presets()
	await _test_revelation_and_both_endings()
	await _test_ending_film_diary_and_souvenirs()
	await _test_gamepad_support_and_input_helper()
	_test_audio_buses_music_and_sfx()

	# Nettoyage final des singletons et restauration de la sauvegarde utilisateur
	CinematicManager.cancel()
	ExplorationOverlays.close_overlay()
	InputHelper.set_using_gamepad(false)
	_restore_user_files()

	print("\n=================================================================")
	print("  RÉSULTAT : %d vérifications réussies, %d échec(s)" % [_checks_passed, _failures.size()])
	print("=================================================================")
	if not _failures.is_empty():
		for err: String in _failures:
			printerr("  - %s" % err)
		get_tree().quit(1)
	else:
		print("  [PASS] 100% des tests end-to-end réussis (0 erreur).")
		get_tree().quit(0)


# =============================================================================
# 1. INTÉGRITÉ DES CLÉS NARRATIVES, NOTES ≤ 3 LIGNES & ACCORDS HOMME/FEMME
# =============================================================================
func _test_dialogue_and_clue_integrity() -> void:
	_section("1. Intégrité dialogues.json, Carnet & accords homme/femme")

	var raw: String = FileAccess.get_file_as_string("res://data/dialogues.json")
	var parsed: Variant = JSON.parse_string(raw)
	_assert(parsed is Dictionary, "data/dialogues.json doit être un objet JSON valide")
	if not (parsed is Dictionary):
		return
	var dlg: Dictionary = parsed as Dictionary

	# Clés v1.1 (chalet ouest condamné, Easter egg premier caillou, Renard Guide, aiguillage & wagon)
	_assert(dlg.has("hamlet_boarded_house"), "Clé hamlet_boarded_house manquante dans dialogues.json")
	_assert(dlg.has("first_pebble_gag"), "Clé first_pebble_gag manquante dans dialogues.json")
	_assert(not dlg.has("hamlet_closed_door"), "Ancienne clé hamlet_closed_door doit être remplacée par hamlet_boarded_house")
	for v11_key: String in [
		"fox_guide_observe",
		"viaduct_switch_frozen",
		"viaduct_switch_thawed",
		"viaduct_car_locked",
		"viaduct_signal_locked",
		"train_luggage",
		"train_tickets",
		"train_conductor_log",
		"train_window_memory"
	]:
		_assert(dlg.has(v11_key), "Clé v1.1 manquante dans dialogues.json : %s" % v11_key)

	# Aucune clé morte héritée des anciens placeholders
	for dead_key: String in ["lake_caves_arch", "cave_north_stairs", "dead_woods_bridge_open"]:
		_assert(not dlg.has(dead_key), "Clé morte détectée dans dialogues.json : %s" % dead_key)

	# Toutes les clés de dialogues.json ont des textes non vides et ≤ 3 lignes
	for k: Variant in dlg.keys():
		var key_str: String = str(k)
		var entry: Variant = dlg[k]
		_assert(entry is Dictionary, "Entrée dialogues.json non dictionnaire : %s" % key_str)
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			for variant_key: String in ["default", "homme", "femme"]:
				if d.has(variant_key):
					var txt: String = str(d[variant_key])
					var lines: PackedStringArray = txt.split("\n", false)
					_assert(not lines.is_empty(), "Texte vide pour %s.%s" % [key_str, variant_key])
					_assert(lines.size() <= 3, "Note > 3 lignes pour %s.%s (%d lignes)" % [key_str, variant_key, lines.size()])

	# Chaque clé CLUE_TITLES (26 indices) existe dans dialogues.json et renvoie des lignes pour homme & femme
	_assert(GameState.CLUE_TITLES.size() == 26, "CLUE_TITLES doit contenir 26 indices (trouvé %d)" % GameState.CLUE_TITLES.size())
	for clue_id: Variant in GameState.CLUE_TITLES.keys():
		var cid: String = str(clue_id)
		_assert(dlg.has(cid), "Clé d'indice manquante dans dialogues.json : %s" % cid)
		GameState.set_player_gender("homme")
		_assert(GameState.get_dialogue_lines(cid).size() > 0, "Lignes vides (homme) pour %s" % cid)
		GameState.set_player_gender("femme")
		_assert(GameState.get_dialogue_lines(cid).size() > 0, "Lignes vides (femme) pour %s" % cid)

	# Vérification explicite des accords homme/femme sur train_window_memory, station_last_note & revelation_lines
	GameState.set_player_gender("homme")
	var win_h: String = "\n".join(GameState.get_dialogue_lines("train_window_memory"))
	var last_h: String = "\n".join(GameState.get_dialogue_lines("station_last_note"))
	var rev_h: String = "\n".join(GameState.get_dialogue_lines("revelation_lines"))
	GameState.set_player_gender("femme")
	var win_f: String = "\n".join(GameState.get_dialogue_lines("train_window_memory"))
	var last_f: String = "\n".join(GameState.get_dialogue_lines("station_last_note"))
	var rev_f: String = "\n".join(GameState.get_dialogue_lines("revelation_lines"))

	_assert("saisi par le silence" in win_h, "Accord homme manquant dans train_window_memory")
	_assert("saisie par le silence" in win_f, "Accord femme manquant dans train_window_memory")
	_assert("J'étais seul sur ce quai" in last_h, "Accord homme manquant dans station_last_note")
	_assert("J'étais seule sur ce quai" in last_f, "Accord femme manquant dans station_last_note")
	_assert("es monté ici à 23h42" in rev_h, "Accord homme manquant dans revelation_lines")
	_assert("es montée ici à 23h42" in rev_f, "Accord femme manquant dans revelation_lines")
	print("  -> %d clés JSON valides, 26/26 indices cohérents, accords homme/femme vérifiés." % dlg.size())


# =============================================================================
# 2. INSTANCIATION DE TOUTES LES SCÈNES (20 SCÈNES, 0 ERREUR)
# =============================================================================
func _test_all_scenes_instantiation() -> void:
	_section("2. Instanciation complète des 20 scènes")
	var all_scenes: Array[String] = [
		"res://scenes/MainMenu.tscn",
		"res://scenes/IntroCutscene.tscn",
		"res://scenes/Forest.tscn",
		"res://scenes/FoxBurrow.tscn",
		"res://scenes/Hamlet.tscn",
		"res://scenes/RabbitWarren.tscn",
		"res://scenes/HamletHouse.tscn",
		"res://scenes/HamletWorkshop.tscn",
		"res://scenes/MirrorLake.tscn",
		"res://scenes/BeaverLodge.tscn",
		"res://scenes/CrystalCaves.tscn",
		"res://scenes/ErmineHollow.tscn",
		"res://scenes/DeadWoods.tscn",
		"res://scenes/BellTowerSanctuary.tscn",
		"res://scenes/ViaductApproach.tscn",
		"res://scenes/TrainCarInterior.tscn",
		"res://scenes/SummitStation.tscn",
		"res://scenes/StationWaitingRoom.tscn",
		"res://scenes/EndingFilm.tscn",
		"res://scenes/EndingCredits.tscn"
	]

	for path: String in all_scenes:
		CinematicManager.cancel()
		var inst: Node = await _spawn_scene(path)
		if inst != null:
			var canvas: Node = inst.get_node_or_null("AsciiCanvasLayer/AsciiGridCanvas")
			if canvas != null:
				_assert(canvas is AsciiGridCanvas, "AsciiGridCanvas invalide dans %s" % path)
			await _free_scene(inst)
			CinematicManager.cancel()

	print("  -> %d/%d scènes chargées et rendues sans erreur." % [all_scenes.size(), all_scenes.size()])


# =============================================================================
# 3. VALIDATION DES COORDONNÉES DE TOUTES LES TRANSITIONS ALLER-RETOUR
# =============================================================================
func _test_all_portal_and_spawn_bounds() -> void:
	_section("3. Audit des coordonnées de spawn aller-retour (6 biomes + Viaduc + 9 intérieurs)")

	var bounds: Dictionary = {
		"forest": [Vector2(-920.0, 8.0), Vector2(920.0, 390.0)],
		"hamlet": [Vector2(-1860.0, 96.0), Vector2(1860.0, 440.0)],
		"mirror_lake": [Vector2(-2100.0, 92.0), Vector2(2100.0, 440.0)],
		"crystal_caves": [Vector2(-2040.0, 114.0), Vector2(2040.0, 420.0)],
		"dead_woods": [Vector2(-2040.0, 108.0), Vector2(2040.0, 430.0)],
		"viaduct_approach": [Vector2(-2120.0, 114.0), Vector2(2060.0, 430.0)],
		"train_car_interior": [Vector2(-325.0, -90.0), Vector2(325.0, 90.0)],
		"summit_station": [Vector2(-2360.0, 114.0), Vector2(2260.0, 430.0)],
		"interior": [Vector2(-220.0, -110.0), Vector2(220.0, 175.0)]
	}

	var transitions: Array[Dictionary] = [
		{"label": "Forest DEFAULT_SPAWN", "zone": "forest", "pos": Vector2(0.0, 200.0)},
		{"label": "Forest -> FoxBurrow (int)", "zone": "interior", "pos": Vector2(0.0, 128.0)},
		{"label": "FoxBurrow -> Forest (retour)", "zone": "forest", "pos": Vector2(360.0, 98.0)},
		{"label": "Forest Est -> Hamlet", "zone": "hamlet", "pos": Vector2(-1750.0, 185.0)},
		{"label": "Hamlet Ouest -> Forest", "zone": "forest", "pos": Vector2(828.0, 170.0)},
		{"label": "Hamlet -> RabbitWarren", "zone": "interior", "pos": Vector2(0.0, 126.0)},
		{"label": "RabbitWarren -> Hamlet", "zone": "hamlet", "pos": Vector2(-780.0, 192.0)},
		{"label": "Hamlet -> HamletHouse", "zone": "interior", "pos": Vector2(0.0, 128.0)},
		{"label": "HamletHouse -> Hamlet", "zone": "hamlet", "pos": Vector2(840.0, 198.0)},
		{"label": "Hamlet -> HamletWorkshop", "zone": "interior", "pos": Vector2(0.0, 128.0)},
		{"label": "HamletWorkshop -> Hamlet", "zone": "hamlet", "pos": Vector2(1440.0, 180.0)},
		{"label": "Forest Sud -> MirrorLake", "zone": "mirror_lake", "pos": Vector2(-1835.0, 148.0)},
		{"label": "MirrorLake Nord -> Forest", "zone": "forest", "pos": Vector2(0.0, 326.0)},
		{"label": "MirrorLake -> BeaverLodge", "zone": "interior", "pos": Vector2(0.0, 124.0)},
		{"label": "BeaverLodge -> MirrorLake", "zone": "mirror_lake", "pos": Vector2(-40.0, 196.0)},
		{"label": "MirrorLake Arche -> CrystalCaves", "zone": "crystal_caves", "pos": Vector2(-1815.0, 255.0)},
		{"label": "CrystalCaves Ouest -> MirrorLake Îlot", "zone": "mirror_lake", "pos": Vector2(1795.0, 290.0)},
		{"label": "CrystalCaves -> ErmineHollow", "zone": "interior", "pos": Vector2(0.0, 122.0)},
		{"label": "ErmineHollow -> CrystalCaves", "zone": "crystal_caves", "pos": Vector2(360.0, 202.0)},
		{"label": "CrystalCaves Est -> DeadWoods", "zone": "dead_woods", "pos": Vector2(-1820.0, 240.0)},
		{"label": "DeadWoods Ouest -> CrystalCaves", "zone": "crystal_caves", "pos": Vector2(1878.0, 248.0)},
		{"label": "DeadWoods -> BellTowerSanctuary", "zone": "interior", "pos": Vector2(0.0, 122.0)},
		{"label": "BellTowerSanctuary -> DeadWoods", "zone": "dead_woods", "pos": Vector2(520.0, 218.0)},
		{"label": "DeadWoods Pont -> ViaductApproach", "zone": "viaduct_approach", "pos": Vector2(-1940.0, 255.0)},
		{"label": "ViaductApproach Ouest -> DeadWoods", "zone": "dead_woods", "pos": Vector2(1840.0, 250.0)},
		{"label": "ViaductApproach -> TrainCarInterior", "zone": "train_car_interior", "pos": Vector2(-240.0, 12.0)},
		{"label": "TrainCarInterior -> ViaductApproach", "zone": "viaduct_approach", "pos": Vector2(1240.0, 274.0)},
		{"label": "ViaductApproach Est -> SummitStation", "zone": "summit_station", "pos": Vector2(-2160.0, 260.0)},
		{"label": "SummitStation Ouest -> ViaductApproach", "zone": "viaduct_approach", "pos": Vector2(1820.0, 255.0)},
		{"label": "SummitStation -> StationWaitingRoom", "zone": "interior", "pos": Vector2(0.0, 122.0)},
		{"label": "StationWaitingRoom -> SummitStation", "zone": "summit_station", "pos": Vector2(-80.0, 222.0)},
		{"label": "SummitStation PEDESTAL_SAVE_POS", "zone": "summit_station", "pos": Vector2(1660.0, 268.0)}
	]

	for tr: Dictionary in transitions:
		var z: String = str(tr["zone"])
		var pos: Vector2 = tr["pos"] as Vector2
		var b: Array = bounds[z] as Array
		_assert(_in_rect(pos, b[0] as Vector2, b[1] as Vector2), "Spawn hors limites (%s) : %s non dans %s..%s" % [str(tr["label"]), str(pos), str(b[0]), str(b[1])])

	print("  -> %d/%d coordonnées de spawn/retour strictement dans les zones jouables." % [transitions.size(), transitions.size()])


# =============================================================================
# 4. SIMULATION COMPLÈTE DES 4 ÉNIGMES + SAUVEGARDE/RECHARGEMENT PAR BIOME
# =============================================================================
func _test_full_playthrough_puzzles_and_saves() -> void:
	_section("4. Playthrough complet (4 énigmes + save/reload après chaque biome)")

	GameState.reset_run()
	GameState.delete_save()
	GameState.set_player_gender("femme")
	# Marque les cinématiques d'intro vues pour ne pas laisser de tweens pendre entre les tests
	for intro_flag: String in ["seen_forest_intro", "seen_lake_intro", "seen_caves_intro", "seen_dead_woods_intro"]:
		GameState.set_flag(intro_flag, true)

	# --- BIOME 1 : Forêt de Givre + Tanière du Renard ---
	var forest: Node = await _spawn_scene("res://scenes/Forest.tscn")
	_assert(GameState.current_zone == "forest", "Zone active attendue : forest")
	_assert(GameState.last_player_pos.distance_to(Vector2(0.0, 200.0)) < 2.0, "save.json doit enregistrer la position post-téléportation en Forêt")
	# Easter egg du premier caillou près du départ
	var first_pebble: Interactable = forest.get_node_or_null("FirstPebbleInteractable") as Interactable
	var forest_dlg: DialogueBox = forest.get_node_or_null("DialogueBox") as DialogueBox
	_assert(first_pebble != null and forest_dlg != null, "FirstPebbleInteractable et DialogueBox doivent exister dans Forest")
	if first_pebble != null and forest_dlg != null:
		first_pebble.interact(forest.get_node("Player"))
		_assert(GameState.is_dialogue_open, "Interagir avec le premier caillou doit ouvrir DialogueBox")
		_assert("rien sous les autres" in str(forest_dlg.get("_full_text")), "Texte first_pebble_gag attendu dans DialogueBox")
		forest_dlg.close_dialogue()
		_assert(not GameState.is_dialogue_open, "DialogueBox Forest doit se refermer proprement")
	# Le sentier Sud vers le Lac Miroir doit être bloqué au début tant que le Hameau n'est pas terminé
	_assert(not bool(forest.call("is_south_lake_unlocked")), "Le passage Sud vers le Lac Miroir doit être verrouillé au départ")
	var south_col: Node = forest.get_node_or_null("WorldColliders/SouthLakeBarrierCollider")
	var south_int: Interactable = forest.get_node_or_null("SouthLakeBarrierInteractable") as Interactable
	_assert(south_col != null and south_int != null, "SouthLakeBarrierCollider et SouthLakeBarrierInteractable doivent bloquer le Sud au départ")
	if south_int != null and forest_dlg != null:
		south_int.interact(forest.get_node("Player"))
		_assert(GameState.is_dialogue_open and "sentier du Sud" in str(forest_dlg.get("_full_text")), "Dialogue forest_south_locked attendu devant la barrière Sud")
		forest_dlg.close_dialogue()
	await _free_scene(forest)

	var burrow: Node = await _spawn_scene("res://scenes/FoxBurrow.tscn")
	GameState.register_clue("fox_scarf")
	GameState.register_clue("fox_note")
	await _free_scene(burrow)
	_verify_save_reload("Biome 1", "fox_burrow", ["fox_scarf", "fox_note"], [])

	# --- BIOME 2 : Premier Hameau (2 braseros -> Atelier) ---
	GameState.queue_spawn_position(Vector2(-1750.0, 185.0))
	var hamlet: Node = await _spawn_scene("res://scenes/Hamlet.tscn")
	_assert(GameState.last_player_pos.distance_to(Vector2(-1750.0, 185.0)) < 2.0, "Spawn Hamlet sauvegardé incorrectement : %s" % str(GameState.last_player_pos))
	_assert(not GameState.has_flag("hamlet_workshop_unlocked"), "Atelier doit être verrouillé avant les 2 braseros")

	# Chalet fermé décoratif à l'Ouest du Hameau (hamlet_boarded_house)
	var boarded_chalet: Interactable = hamlet.get_node_or_null("ClosedChalet_0") as Interactable
	var hamlet_dlg: DialogueBox = hamlet.get_node_or_null("DialogueBox") as DialogueBox
	_assert(boarded_chalet != null and hamlet_dlg != null, "ClosedChalet_0 et DialogueBox doivent exister dans Hamlet")
	if boarded_chalet != null and hamlet_dlg != null:
		boarded_chalet.interact(hamlet.get_node("Player"))
		_assert(GameState.is_dialogue_open, "Interagir avec le chalet ouest doit ouvrir DialogueBox")
		_assert("volets sont cloués" in str(hamlet_dlg.get("_full_text")), "Texte hamlet_boarded_house attendu dans DialogueBox")
		hamlet_dlg.close_dialogue()
		_assert(not GameState.is_dialogue_open, "DialogueBox Hamlet doit se refermer proprement")

	# Chauffe les 2 braseros ThermalTarget
	var bw: ThermalTarget = hamlet.get_node_or_null("BrazierWest") as ThermalTarget
	var be: ThermalTarget = hamlet.get_node_or_null("BrazierEast") as ThermalTarget
	_assert(bw != null and be != null, "BrazierWest et BrazierEast doivent exister dans Hamlet")
	if bw != null and be != null:
		for _step: int in range(35):
			bw.update_thermal(0.1, bw.global_position)
		_assert(bw.is_melted and not GameState.has_flag("hamlet_workshop_unlocked"), "1 seul brasero ne doit pas ouvrir l'Atelier")
		for _step: int in range(35):
			be.update_thermal(0.1, be.global_position)
		_assert(be.is_melted and GameState.has_flag("hamlet_workshop_unlocked"), "Les 2 braseros doivent déverrouiller l'Atelier")
	CinematicManager.cancel()
	await _free_scene(hamlet)

	# Indices Biome 2 + vérification persistance rechargement Hamlet
	for cid: String in ["rabbit_watch", "rabbit_ticket", "hamlet_table", "hamlet_diary", "workshop_plans", "workshop_ledger"]:
		GameState.register_clue(cid)
	_verify_save_reload("Biome 2", "hamlet", ["workshop_plans", "workshop_ledger"], ["hamlet_workshop_unlocked", "hamlet_brazier_west", "hamlet_brazier_east"])

	var hamlet_reload: Node = await _spawn_scene("res://scenes/Hamlet.tscn")
	var bw_r: ThermalTarget = hamlet_reload.get_node_or_null("BrazierWest") as ThermalTarget
	var be_r: ThermalTarget = hamlet_reload.get_node_or_null("BrazierEast") as ThermalTarget
	_assert(bw_r != null and bw_r.is_melted and be_r != null and be_r.is_melted, "Les 2 braseros doivent rester allumés après rechargement")
	await _free_scene(hamlet_reload)

	# Une fois le Hameau terminé (hamlet_workshop_unlocked), le passage Sud de la Forêt vers le Lac Miroir est ouvert
	var forest_unlocked: Node = await _spawn_scene("res://scenes/Forest.tscn")
	_assert(bool(forest_unlocked.call("is_south_lake_unlocked")), "Le passage Sud vers le Lac Miroir doit se débloquer après le Hameau")
	_assert(forest_unlocked.get_node_or_null("WorldColliders/SouthLakeBarrierCollider") == null, "La barrière Sud de Forest doit disparaître une fois le Hameau terminé")
	await _free_scene(forest_unlocked)

	# --- BIOME 3 : Lac Miroir (3 braseros dans l'ordre ~ -> ^ -> o -> Îlot Central) ---
	GameState.queue_spawn_position(Vector2(-1835.0, 148.0))
	var lake: Node = await _spawn_scene("res://scenes/MirrorLake.tscn")
	_assert(not GameState.has_flag("lake_braziers_solved"), "Barrière de l'Îlot doit être fermée au départ")
	var b0: ThermalTarget = lake.get_node_or_null("BrazierWave") as ThermalTarget
	var b1: ThermalTarget = lake.get_node_or_null("BrazierPeak") as ThermalTarget
	var b2: ThermalTarget = lake.get_node_or_null("BrazierMoon") as ThermalTarget
	_assert(b0 != null and b1 != null and b2 != null, "Les 3 braseros du lac doivent exister")

	# Test mauvais ordre (^ en premier) -> ne résout pas et déclenche la réinitialisation naturelle
	if b0 != null and b1 != null and b2 != null:
		for _step: int in range(25):
			b1.update_thermal(0.1, b1.global_position)
		_assert(not GameState.has_flag("lake_braziers_solved"), "Mauvais ordre (^ d'abord) ne doit pas ouvrir l'Îlot")
		# Avance le cycle naturel d'extinction + cooldown de MirrorLake
		for _step: int in range(25):
			lake.call("_update_braziers", 0.1)
		_assert(not b1.is_melted, "Le brasero mal ordonné doit s'éteindre automatiquement")

		# Test bon ordre (~ -> ^ -> o)
		for b: ThermalTarget in [b0, b1, b2]:
			for _step: int in range(25):
				b.update_thermal(0.1, b.global_position)
		_assert(GameState.has_flag("lake_braziers_solved"), "L'ordre ~ -> ^ -> o doit résoudre les braseros du Lac Miroir")
	CinematicManager.cancel()
	await _free_scene(lake)

	for cid: String in ["lake_pier_note", "beaver_compass", "beaver_note", "islet_stele"]:
		GameState.register_clue(cid)
	_verify_save_reload("Biome 3", "mirror_lake", ["beaver_compass", "islet_stele"], ["lake_braziers_solved"])

	var lake_reload: Node = await _spawn_scene("res://scenes/MirrorLake.tscn")
	_assert(bool(lake_reload.get("_barrier_open")), "La barrière de givre doit rester brisée après rechargement")
	await _free_scene(lake_reload)

	# --- BIOME 4 : Grottes de Cristal (3 CrystalRelay : EMERAUDE / AMBRE / CYAN -> Grille Est) ---
	GameState.queue_spawn_position(Vector2(-1815.0, 255.0))
	var caves: Node = await _spawn_scene("res://scenes/CrystalCaves.tscn")
	_assert(not GameState.has_flag("cave_crystals_solved"), "Grille Est des Grottes doit être verrouillée au départ")
	var r0: CrystalRelay = caves.get_node_or_null("CrystalRelayI") as CrystalRelay
	var r1: CrystalRelay = caves.get_node_or_null("CrystalRelayII") as CrystalRelay
	var r2: CrystalRelay = caves.get_node_or_null("CrystalRelayIII") as CrystalRelay
	_assert(r0 != null and r1 != null and r2 != null, "Les 3 CrystalRelay doivent exister dans CrystalCaves")

	if r0 != null and r1 != null and r2 != null:
		var dummy_player: Node = caves.get_node("Player")
		# Accord I -> EMERALD (1), II -> AMBER (2), III -> CYAN (0)
		while r0.current_state != CrystalRelay.CrystalState.EMERALD:
			r0.interact(dummy_player)
		while r1.current_state != CrystalRelay.CrystalState.AMBER:
			r1.interact(dummy_player)
		while r2.current_state != CrystalRelay.CrystalState.CYAN:
			r2.interact(dummy_player)
		_assert(GameState.has_flag("cave_crystals_solved"), "La combinaison EMERAUDE/AMBRE/CYAN doit ouvrir la grille Est")
	CinematicManager.cancel()
	await _free_scene(caves)

	for cid: String in ["cave_cart_note", "ermine_tablet", "ermine_note", "cave_gate_stele"]:
		GameState.register_clue(cid)
	_verify_save_reload("Biome 4", "crystal_caves", ["cave_cart_note", "ermine_tablet", "cave_gate_stele"], ["cave_crystals_solved", "lake_caves_open"])

	var caves_reload: Node = await _spawn_scene("res://scenes/CrystalCaves.tscn")
	_assert(bool(caves_reload.get("_gate_open")), "La grille Est des Grottes doit rester ouverte après rechargement")
	await _free_scene(caves_reload)

	# --- BIOME 5 : Bois Mort & Vieux Clocher (3 ResonanceChime : Grande -> Petite -> Moyenne -> Pont) ---
	GameState.queue_spawn_position(Vector2(-1820.0, 240.0))
	var woods: Node = await _spawn_scene("res://scenes/DeadWoods.tscn")
	_assert(not GameState.has_flag("dead_woods_chimes_solved"), "Pont Suspendu doit être verrouillé au départ")
	var c_small: ResonanceChime = woods.get_node_or_null("SmallResonanceChime") as ResonanceChime
	var c_large: ResonanceChime = woods.get_node_or_null("LargeResonanceChime") as ResonanceChime
	var c_med: ResonanceChime = woods.get_node_or_null("MediumResonanceChime") as ResonanceChime
	_assert(c_small != null and c_large != null and c_med != null, "Les 3 ResonanceChime doivent exister dans DeadWoods")

	if c_small != null and c_large != null and c_med != null:
		var dummy_p: Node = woods.get_node("Player")
		# Compteur initial à 0 : rien affiché au-dessus du clocher
		_assert(int(woods.call("get_chime_indicator_count")) == 0, "Compteur cloches doit démarrer à 0")

		# Test progression 1 -> 2 puis maintien pendant la longue traversée Petite -> Moyenne (> 12.2s) et reset après 45s d'inactivité
		c_large.interact(dummy_p)
		_assert(int(woods.call("get_chime_indicator_count")) == 1, "1er coup de cloche doit afficher 1 point")
		c_small.interact(dummy_p)
		_assert(int(woods.call("get_chime_indicator_count")) == 2, "2e coup de cloche doit afficher 2 points")
		woods.call("_update_chime_sequence", 16.0)
		_assert(int(woods.call("get_chime_indicator_count")) == 2, "Après 16s (> trajet Petite -> Moyenne), les 2 points doivent toujours rester affichés")
		woods.call("_update_chime_sequence", 30.0)
		_assert(int(woods.call("get_chime_indicator_count")) == 0, "Après 45s d'inactivité complète, la séquence doit se réinitialiser à 0")

		# Test mauvais ordre (Petite -> Moyenne -> Grande) : maintien 0.6s des 3 points puis effacement simultané
		c_small.interact(dummy_p)
		c_med.interact(dummy_p)
		c_large.interact(dummy_p)
		_assert(not GameState.has_flag("dead_woods_chimes_solved"), "Mauvais ordre de carillons ne doit pas ouvrir le pont")
		_assert(int(woods.call("get_chime_indicator_count")) == 3, "Les 3 points doivent rester visibles immédiatement après un mauvais 3e coup")
		woods.call("_update_chime_sequence", 0.30)
		_assert(int(woods.call("get_chime_indicator_count")) == 3, "Pendant les 0.6s de maintien, les 3 points doivent rester affichés")
		woods.call("_update_chime_sequence", 0.35)
		_assert(int(woods.call("get_chime_indicator_count")) == 0, "Après 0.6s sur une mauvaise combinaison, les 3 points doivent disparaître d'un coup")

		# Test bon ordre (Grande -> Petite -> Moyenne)
		c_large.interact(dummy_p)
		c_small.interact(dummy_p)
		c_med.interact(dummy_p)
		_assert(GameState.has_flag("dead_woods_chimes_solved"), "L'ordre Grande -> Petite -> Moyenne doit ouvrir le Pont Suspendu")
		_assert(GameState.has_flag("bell_tower_solved"), "bell_tower_solved doit aussi être activé")
		_assert(int(woods.call("get_chime_indicator_count")) == 0, "Une fois l'énigme résolue, l'indicateur du clocher doit revenir à 0")
	CinematicManager.cancel()
	await _free_scene(woods)

	for cid: String in ["sawmill_note", "sanctuary_nest_pages", "sanctuary_bellkeeper_note", "bridge_sign"]:
		GameState.register_clue(cid)
	_verify_save_reload("Biome 5", "dead_woods", ["sawmill_note", "sanctuary_nest_pages", "bridge_sign"], ["dead_woods_chimes_solved", "bell_tower_solved"])

	var woods_reload: Node = await _spawn_scene("res://scenes/DeadWoods.tscn")
	_assert(bool(woods_reload.get("_bridge_open")), "Le Pont Suspendu doit rester ouvert après rechargement")
	await _free_scene(woods_reload)

	# --- TRANSITION 5b : Approche du Viaduc & Voie de Triage (Renard Guide, Aiguillage Gelé & Wagon) ---
	GameState.queue_spawn_position(Vector2(-1940.0, 255.0))
	var viaduct: Node = await _spawn_scene("res://scenes/ViaductApproach.tscn")
	_assert(GameState.current_zone == "viaduct_approach", "Zone active attendue : viaduct_approach")
	var v_player: Player = viaduct.get_node("Player") as Player
	var v_dlg: DialogueBox = viaduct.get_node_or_null("DialogueBox") as DialogueBox
	_assert(str(viaduct.call("get_fox_state")) == "waiting", "Le Renard Guide doit attendre le joueur au premier repère")
	_assert(int(viaduct.call("get_fox_waypoint_index")) == 0, "Le Renard Guide doit démarrer au repère 0")

	# Si le joueur s'arrête trop loin, le renard attend et se retourne vers lui (gauche)
	v_player.teleport_to(Vector2(-2020.0, 255.0))
	viaduct.call("step_fox_guide", 0.1)
	_assert(str(viaduct.call("get_fox_state")) == "waiting" and not bool(viaduct.get("_fox_facing_right")), "Le Renard Guide doit se retourner vers le joueur quand celui-ci reste loin")

	# Simule le joueur qui suit le Renard Guide de repère en repère jusqu'à l'aiguillage
	var waypoints: Array[Vector2] = [
		Vector2(-1680.0, 252.0),
		Vector2(-1120.0, 240.0),
		Vector2(-480.0, 266.0),
		Vector2(180.0, 248.0),
		Vector2(665.0, 246.0)
	]
	for wp_i: int in range(waypoints.size()):
		v_player.teleport_to(waypoints[wp_i] + Vector2(-80.0, 0.0))
		for _step: int in range(45):
			viaduct.call("step_fox_guide", 0.08)
	_assert(int(viaduct.call("get_fox_footprints_count")) > 0, "Le Renard Guide doit laisser des empreintes dorées/ambre dans la neige")
	_assert(str(viaduct.call("get_fox_state")) == "arrived", "Le Renard Guide doit s'asseoir à l'arrivée près de l'aiguillage")
	_assert(GameState.has_flag("fox_guide_completed"), "Flag fox_guide_completed doit être activé à la fin du guidage")

	# Observation du renard assis
	var fox_obs: Interactable = viaduct.get_node_or_null("FoxGuideObserveInteractable") as Interactable
	_assert(fox_obs != null and fox_obs.monitoring, "FoxGuideObserveInteractable doit être actif une fois le renard assis")
	if fox_obs != null and v_dlg != null:
		fox_obs.interact(v_player)
		_assert(GameState.is_dialogue_open and "renard roux" in str(v_dlg.get("_full_text")), "Dialogue fox_guide_observe attendu")
		v_dlg.close_dialogue()

	# Aiguillage ferroviaire gelé -> portière du wagon & signal vers le Col verrouillés avant dégel
	var rail_switch: ThermalTarget = viaduct.get_node_or_null("FrozenRailSwitch") as ThermalTarget
	var switch_exam: Interactable = viaduct.get_node_or_null("SwitchExamineInteractable") as Interactable
	var car_portal: LockablePassage = viaduct.get_node_or_null("TrainCarPortal") as LockablePassage
	var east_portal: LockablePassage = viaduct.get_node_or_null("EastSummitPortal") as LockablePassage
	_assert(rail_switch != null and switch_exam != null and car_portal != null and east_portal != null, "Aiguillage, portière du wagon et passage Est doivent exister dans ViaductApproach")
	if rail_switch != null and switch_exam != null and car_portal != null and east_portal != null:
		_assert(not car_portal.is_unlocked(), "La portière du wagon doit être gelée avant dégel de l'aiguillage")
		_assert(not east_portal.is_unlocked(), "Le signal vers le Col doit être bloqué avant dégel de l'aiguillage")
		switch_exam.interact(v_player)
		_assert(GameState.is_dialogue_open and "gangue de givre" in str(v_dlg.get("_full_text")), "Dialogue viaduct_switch_frozen attendu avant dégel")
		v_dlg.close_dialogue()

		for _step: int in range(35):
			rail_switch.update_thermal(0.1, rail_switch.global_position)
		_assert(rail_switch.is_melted and GameState.has_flag("viaduct_switch_thawed"), "La chaleur de la lanterne doit dégeler l'aiguillage ferroviaire")
		_assert(car_portal.is_unlocked(), "La portière du wagon doit s'ouvrir après dégel de l'aiguillage")
		_assert(east_portal.is_unlocked(), "Le passage vers la Gare du Col doit s'ouvrir après dégel de l'aiguillage")

		switch_exam.interact(v_player)
		_assert(GameState.is_dialogue_open and "basculé" in str(v_dlg.get("_full_text")), "Dialogue viaduct_switch_thawed attendu après dégel")
		v_dlg.close_dialogue()
	await _free_scene(viaduct)

	_verify_save_reload("Transition 5b (Viaduc)", "viaduct_approach", [], ["fox_guide_completed", "viaduct_switch_thawed"])

	# Intérieur du Wagon de Voyageurs (TrainCarInterior.tscn : vide à 23h42, 3 indices + fenêtre + Écho + sortie)
	GameState.queue_spawn_position(Vector2(-240.0, 12.0))
	var train_car: Node = await _spawn_scene("res://scenes/TrainCarInterior.tscn")
	_assert(GameState.current_zone == "train_car_interior", "Zone active attendue : train_car_interior")
	var tc_player: Player = train_car.get_node("Player") as Player
	var tc_dlg: DialogueBox = train_car.get_node_or_null("DialogueBox") as DialogueBox
	var lug_i: Interactable = train_car.get_node_or_null("LuggageInteractable") as Interactable
	var tkt_i: Interactable = train_car.get_node_or_null("TicketsInteractable") as Interactable
	var log_i: Interactable = train_car.get_node_or_null("ConductorLogInteractable") as Interactable
	var win_i: Interactable = train_car.get_node_or_null("WindowMemoryInteractable") as Interactable
	var tc_exit: Portal = train_car.get_node_or_null("ExitToViaductPortal") as Portal
	var tc_echo: EchoSilhouette = train_car.get_node_or_null("TrainCarEcho") as EchoSilhouette
	_assert(lug_i != null and tkt_i != null and log_i != null and win_i != null and tc_exit != null and tc_echo != null, "Tous les interactables, l'Écho et la sortie doivent exister dans TrainCarInterior")
	if lug_i != null and tkt_i != null and log_i != null and win_i != null and tc_dlg != null:
		lug_i.interact(tc_player)
		_assert(GameState.has_clue("train_luggage") and "Moreau" in str(tc_dlg.get("_full_text")), "Indice train_luggage attendu")
		tc_dlg.close_dialogue()

		tkt_i.interact(tc_player)
		_assert(GameState.has_clue("train_tickets") and "06h15" in str(tc_dlg.get("_full_text")), "Indice train_tickets (06h15) attendu")
		tc_dlg.close_dialogue()

		log_i.interact(tc_player)
		_assert(GameState.has_clue("train_conductor_log") and "soirée de Noël" in str(tc_dlg.get("_full_text")) and "06h15" in str(tc_dlg.get("_full_text")), "Indice train_conductor_log (repas de Noël + 06h15) attendu")
		tc_dlg.close_dialogue()

		win_i.interact(tc_player)
		_assert(GameState.is_dialogue_open and "saisie par le silence" in str(tc_dlg.get("_full_text")), "Accord femme attendu sur train_window_memory")
		tc_dlg.close_dialogue()
	if tc_echo != null:
		tc_echo.update_echo(0.1, tc_echo.global_position + Vector2(-180.0, 0.0))
		tc_echo.update_echo(0.1, tc_echo.global_position)
		for _step: int in range(15):
			tc_echo.update_echo(0.1, tc_echo.global_position)
		_assert(GameState.has_flag("seen_train_car_echo"), "L'Écho du wagon doit activer seen_train_car_echo")
	if tc_exit != null:
		_assert(tc_exit.target_scene == "res://scenes/ViaductApproach.tscn" and tc_exit.target_zone == "viaduct_approach", "La sortie du wagon doit ramener dans ViaductApproach")
	await _free_scene(train_car)

	_verify_save_reload("Wagon de Voyageurs", "train_car_interior", ["train_luggage", "train_tickets", "train_conductor_log"], ["viaduct_switch_thawed", "seen_train_car_echo"])

	# Rétro-compatibilité sauvegarde v1.0 : si summit_station déjà visité sans viaduct_switch_thawed, retour Est vers Col non bloqué
	GameState.set_flag("viaduct_switch_thawed", false)
	GameState.mark_zone_visited("summit_station")
	GameState.queue_spawn_position(Vector2(1820.0, 255.0))
	var viaduct_legacy: Node = await _spawn_scene("res://scenes/ViaductApproach.tscn")
	var east_legacy: LockablePassage = viaduct_legacy.get_node_or_null("EastSummitPortal") as LockablePassage
	_assert(east_legacy != null and east_legacy.is_unlocked(), "Ancienne sauvegarde revenant du Col ne doit jamais être bloquée sur EastSummitPortal")
	await _free_scene(viaduct_legacy)
	GameState.set_flag("viaduct_switch_thawed", true)

	# --- BIOME 6 : Gare du Col & Salle d'attente (26/26 indices) ---
	GameState.queue_spawn_position(Vector2(-2160.0, 260.0))
	var summit: Node = await _spawn_scene("res://scenes/SummitStation.tscn")
	for cid: String in ["summit_sign", "station_board", "station_last_note"]:
		GameState.register_clue(cid)
	_assert(GameState.clues_found.size() == 26, "Tous les 26 indices doivent être collectés (trouvé %d)" % GameState.clues_found.size())
	await _free_scene(summit)
	_verify_save_reload("Biome 6", "summit_station", ["summit_sign", "station_board", "station_last_note"], ["dead_woods_chimes_solved", "viaduct_switch_thawed"])

	print("  -> 4 énigmes + Renard Guide + aiguillage/wagon résolus, sauvegardes/rechargements vérifiés, 26/26 indices persistants, 0 softlock.")


func _verify_save_reload(label: String, expected_zone: String, expected_clues: Array[String], expected_flags: Array[String]) -> void:
	GameState.save_game(false)
	_assert(GameState.has_save_file(), "%s : user://save.json manquant après save_game()" % label)
	var saved_clue_count: int = GameState.clues_found.size()
	var saved_gender: String = GameState.player_gender

	GameState.reset_run()
	var loaded: bool = GameState.load_game()
	_assert(loaded, "%s : GameState.load_game() a échoué" % label)
	_assert(GameState.current_zone == expected_zone, "%s : current_zone attendu '%s', obtenu '%s'" % [label, expected_zone, GameState.current_zone])
	_assert(GameState.player_gender == saved_gender, "%s : player_gender perdu au rechargement" % label)
	_assert(GameState.clues_found.size() == saved_clue_count, "%s : nombre d'indices perdu (%d != %d)" % [label, GameState.clues_found.size(), saved_clue_count])
	for cid: String in expected_clues:
		_assert(GameState.has_clue(cid), "%s : indice perdu après rechargement : %s" % [label, cid])
	for fl: String in expected_flags:
		_assert(GameState.has_flag(fl), "%s : flag perdu après rechargement : %s" % [label, fl])


# =============================================================================
# 5. TEST DES 2 GENRES, CARTE (M), CARNET (TAB) & PRESETS GRAPHIQUES
# =============================================================================
func _test_overlays_genders_and_graphic_presets() -> void:
	_section("5. Carte (M), Carnet (Tab), 2 genres & presets d'options graphiques")

	# Carte de la Vallée (M) : tous les 6 biomes illuminés, aucun [x] restant
	ExplorationOverlays.open_overlay("map")
	var map_body: Label = ExplorationOverlays.get("_overlay_body") as Label
	_assert(map_body != null and not map_body.text.is_empty(), "Carte (M) doit générer un texte non vide")
	if map_body != null:
		for biome_label: String in ["Forêt Givre", "Le Hameau", "Lac Miroir", "Grottes", "Bois Mort", "Gare du Col"]:
			_assert(biome_label in map_body.text, "Biome manquant sur la Carte (M) : %s" % biome_label)
		_assert("6 / 6" in map_body.text, "Compteur '6 / 6' attendu sur la Carte (M)")
		_assert("[x]" not in map_body.text, "Aucun verrou [x] ne doit rester une fois toutes les énigmes résolues")
	ExplorationOverlays.close_overlay()

	# Carnet (Tab) : 23/23 indices affichés proprement
	ExplorationOverlays.open_overlay("journal")
	var j_body: Label = ExplorationOverlays.get("_overlay_body") as Label
	_assert(j_body != null and not j_body.text.is_empty(), "Carnet (Tab) doit générer un texte non vide")
	if j_body != null:
		for cid: Variant in GameState.CLUE_TITLES.keys():
			var title: String = GameState.get_clue_title(str(cid))
			_assert(title in j_body.text, "Titre d'indice manquant dans le Carnet (Tab) : %s" % title)
	ExplorationOverlays.close_overlay()

	# Presets graphiques : densité, AMOLED, glow, météo, minimap
	var test_world: Node = await _spawn_scene("res://scenes/SummitStation.tscn")
	for density: String in ["fine", "standard", "retro"]:
		GameState.apply_setting("ascii_density", density)
		_assert(GameState.ascii_density == density, "Preset ascii_density '%s' non appliqué" % density)
	GameState.apply_setting("ascii_density", "standard")

	GameState.apply_setting("bg_mode", "amoled")
	_assert(GameState.resolve_bg_color(Color(0.05, 0.08, 0.14, 1.0)) == Color(0.0, 0.0, 0.0, 1.0), "Mode AMOLED doit forcer #000000")
	GameState.apply_setting("bg_mode", "polar")
	_assert(GameState.resolve_bg_color(Color(0.05, 0.08, 0.14, 1.0)) == Color(0.05, 0.08, 0.14, 1.0), "Mode Nuit Polaire doit préserver la couleur de biome")

	for gm: String in ["off", "subtle", "intense"]:
		GameState.apply_setting("glow_mode", gm)
		_assert(GameState.glow_mode == gm, "Preset glow_mode '%s' non appliqué" % gm)
	GameState.apply_setting("glow_mode", "subtle")

	for wm: String in ["low", "normal", "dense"]:
		GameState.apply_setting("weather_density", wm)
		_assert(GameState.weather_density == wm, "Preset weather_density '%s' non appliqué" % wm)
	GameState.apply_setting("weather_density", "normal")

	GameState.apply_setting("minimap_mode", "subtle")
	await get_tree().process_frame
	var mm_panel: PanelContainer = ExplorationOverlays.get("_minimap_panel") as PanelContainer
	_assert(mm_panel != null and mm_panel.visible, "Minimap doit être visible en mode 'subtle'")
	var mm_style: StyleBoxFlat = ExplorationOverlays.get("_minimap_style") as StyleBoxFlat
	_assert(mm_style != null and is_equal_approx(mm_style.bg_color.a, 1.0), "Minimap doit avoir un fond 100% opaque (alpha = 1.0)")
	GameState.apply_setting("minimap_mode", "off")
	await get_tree().process_frame
	_assert(mm_panel != null and not mm_panel.visible, "Minimap doit être masquée par défaut en mode 'off'")

	await _free_scene(test_world)

	# Vérification des 2 genres sur IntroCutscene
	for g: String in ["homme", "femme"]:
		GameState.set_player_gender(g)
		var intro: Node = await _spawn_scene("res://scenes/IntroCutscene.tscn")
		var beats: Array = intro.get("_beats") as Array
		_assert(beats.size() == 4, "IntroCutscene doit avoir 4 séquences (%s)" % g)
		if beats.size() >= 2:
			var expected_word: String = "seule" if g == "femme" else "seul"
			_assert(expected_word in str(beats[1]), "Accord '%s' manquant dans IntroCutscene" % expected_word)
		await _free_scene(intro)

	print("  -> Carte (M), Carnet (Tab), 2 genres et tous les presets graphiques vérifiés.")


# =============================================================================
# 6. RÉVÉLATION + 2 FINS + ENDINGCREDITS + [ CONTINUER ] DEVANT LE SOCLE
# =============================================================================
func _test_revelation_and_both_endings() -> void:
	_section("6. Révélation, Fin A (Aube), Fin B (Nuit 23h42) & [ CONTINUER ] devant le socle")

	GameState.set_player_gender("femme")
	GameState.set_flag("seen_summit_revelation", false)
	GameState.set_flag("ending_dawn_seen", false)
	GameState.set_flag("ending_eternal_night_seen", false)

	var expected_pedestal_pos: Vector2 = Vector2(1660.0, 268.0)

	# 1. Révélation au bassin -> sauvegarde devant le socle
	var summit_a: Node = await _spawn_scene("res://scenes/SummitStation.tscn")
	summit_a.call("_on_revelation_completed")
	_assert(GameState.has_flag("seen_summit_revelation"), "Flag seen_summit_revelation doit être activé")
	_assert(GameState.last_scene_path == "res://scenes/SummitStation.tscn", "Sauvegarde post-révélation doit pointer vers SummitStation.tscn")
	_assert(GameState.last_player_pos.distance_to(expected_pedestal_pos) < 1.0, "Position sauvegardée post-révélation doit être PEDESTAL_SAVE_POS")

	# 2. Fin A : Éteindre la lanterne (L'Aube du 24 décembre)
	summit_a.call("_confirm_final_choice", 0)
	_assert(GameState.active_ending_id == "dawn", "active_ending_id attendu : dawn")
	_assert(GameState.has_flag("ending_dawn_seen"), "Flag ending_dawn_seen doit être activé")
	CinematicManager.cancel()
	await _free_scene(summit_a)

	var credits_a: Node = await _spawn_scene("res://scenes/EndingCredits.tscn")
	var el_a: Label = credits_a.get_node("CenterContainer/VBoxContainer/EndingLabel") as Label
	var sl_a: Label = credits_a.get_node("CenterContainer/VBoxContainer/StatsLabel") as Label
	_assert("FIN I : L'AUBE DU 24 DÉCEMBRE" in el_a.text, "Titre Fin A incorrect : %s" % el_a.text)
	_assert("26 / 26" in sl_a.text and "6 / 6" in sl_a.text and "Fins : 1 / 2" in sl_a.text, "Stats Fin A incorrectes : %s" % sl_a.text)
	await _free_scene(credits_a)

	# 3. Simulation [ CONTINUER ] -> recharge exactement devant le socle avec Fin A conservée
	GameState.reset_run()
	_assert(GameState.load_game(), "Rechargement [ CONTINUER ] après Fin A échoué")
	_assert(GameState.last_scene_path == "res://scenes/SummitStation.tscn", "[ CONTINUER ] après Fin A doit recharger SummitStation.tscn")
	_assert(GameState.last_player_pos.distance_to(expected_pedestal_pos) < 1.0, "[ CONTINUER ] après Fin A doit recharger devant le socle")
	_assert(GameState.has_flag("ending_dawn_seen") and GameState.has_flag("seen_summit_revelation"), "Flags Fin A & révélation perdus après [ CONTINUER ]")

	# 4. Fin B : Garder la flamme (La Nuit de 23h42) + accord femme vérifié
	GameState.queue_spawn_position(GameState.last_player_pos)
	var summit_b: Node = await _spawn_scene("res://scenes/SummitStation.tscn")
	var player_b: Node2D = summit_b.get_node("Player") as Node2D
	_assert(player_b.global_position.distance_to(expected_pedestal_pos) < 1.0, "Le joueur rechargé via [ CONTINUER ] doit être devant le socle")
	summit_b.call("_confirm_final_choice", 1)
	_assert(GameState.active_ending_id == "eternal_night", "active_ending_id attendu : eternal_night")
	_assert(GameState.has_flag("ending_eternal_night_seen"), "Flag ending_eternal_night_seen doit être activé")
	CinematicManager.cancel()
	await _free_scene(summit_b)

	var credits_b: Node = await _spawn_scene("res://scenes/EndingCredits.tscn")
	var el_b: Label = credits_b.get_node("CenterContainer/VBoxContainer/EndingLabel") as Label
	var sl_b: Label = credits_b.get_node("CenterContainer/VBoxContainer/StatsLabel") as Label
	_assert("FIN II : LA NUIT DE 23h42" in el_b.text, "Titre Fin B incorrect : %s" % el_b.text)
	_assert("Fins : 2 / 2" in sl_b.text, "Stats Fin B doivent afficher 'Fins : 2 / 2' (obtenu : %s)" % sl_b.text)
	await _free_scene(credits_b)

	# 5. Rechargement final après Fin B : les 2 fins sont enregistrées et on reste devant le socle
	GameState.reset_run()
	_assert(GameState.load_game(), "Rechargement [ CONTINUER ] après Fin B échoué")
	_assert(GameState.has_flag("ending_dawn_seen") and GameState.has_flag("ending_eternal_night_seen"), "Les 2 fins doivent rester débloquées dans user://save.json")
	_assert(GameState.last_player_pos.distance_to(expected_pedestal_pos) < 1.0, "[ CONTINUER ] après Fin B doit toujours recharger devant le socle")

	print("  -> Révélation, Fin A, Fin B, EndingCredits et rechargements [ CONTINUER ] validés.")


# =============================================================================
# 6b. MINI-FILM DE FIN (6 ACTES), JOURNAL INTIME COMPLET (6 PAGES) & SOUVENIRS
# =============================================================================
func _test_ending_film_diary_and_souvenirs() -> void:
	_section("6b. Mini-film de fin (6 actes, 2 fins), Journal Intime (6 pages H/F) & SOUVENIRS")

	# 1. Journal Intime complet : 6 pages + accords homme / femme vérifiés sur chaque page
	var pages_h: Array[Dictionary] = GameState.get_complete_diary_pages("homme")
	var pages_f: Array[Dictionary] = GameState.get_complete_diary_pages("femme")
	_assert(pages_h.size() == 6 and pages_f.size() == 6, "Le Journal Intime complet doit contenir exactement 6 pages (H=%d, F=%d)" % [pages_h.size(), pages_f.size()])
	for i: int in range(mini(pages_h.size(), pages_f.size())):
		var th: String = str(pages_h[i].get("text", ""))
		var tf: String = str(pages_f[i].get("text", ""))
		_assert(not th.is_empty() and not tf.is_empty(), "Page %d du Journal Intime vide" % (i + 1))
		_assert(not str(pages_h[i].get("title", "")).is_empty(), "Titre manquant pour page %d du Journal Intime" % (i + 1))
		_assert(not str(pages_h[i].get("date", "")).is_empty(), "Date manquante pour page %d du Journal Intime" % (i + 1))
		_assert(th != tf, "Accord homme/femme distinct attendu sur la page %d du Journal Intime" % (i + 1))

	_assert("je suis resté à l'écart" in str(pages_h[0]["text"]), "Accord homme manquant page 1")
	_assert("je suis restée à l'écart" in str(pages_f[0]["text"]), "Accord femme manquant page 1")
	_assert("éloigné seul" in str(pages_h[1]["text"]) and "éloignée seule" in str(pages_f[1]["text"]), "Accord H/F manquant page 2")
	_assert("monté vers la Gare" in str(pages_h[2]["text"]) and "montée vers la Gare" in str(pages_f[2]["text"]), "Accord H/F manquant page 3")
	_assert("Ébranlé," in str(pages_h[3]["text"]) and "Ébranlée," in str(pages_f[3]["text"]), "Accord H/F manquant page 4")
	_assert("éveillé dans la Forêt" in str(pages_h[4]["text"]) and "éveillée dans la Forêt" in str(pages_f[4]["text"]), "Accord H/F manquant page 5")
	_assert("enfin prêt à" in str(pages_h[5]["text"]) and "enfin prête à" in str(pages_f[5]["text"]), "Accord H/F manquant page 6")

	# 2. Mini-film de fin (EndingFilm.tscn) sur Fin I ("dawn") et Fin II ("eternal_night"), Homme & Femme
	for ending_type: String in ["dawn", "eternal_night"]:
		for g: String in ["homme", "femme"]:
			GameState.set_player_gender(g)
			GameState.last_ending_type = ending_type
			GameState.ending_film_return_scene = "res://scenes/EndingCredits.tscn" if ending_type == "dawn" else "res://scenes/MainMenu.tscn"
			var film: Node = await _spawn_scene("res://scenes/EndingFilm.tscn")
			_assert(film != null, "EndingFilm.tscn doit s'instancier (%s / %s)" % [ending_type, g])
			if film != null:
				_assert(int(film.call("get_act_count")) == 6, "EndingFilm doit contenir 6 actes")
				var total_dur: float = float(film.call("get_total_duration"))
				_assert(total_dur >= 60.0 and total_dur <= 70.0, "Durée totale attendue ~65s (obtenu %.1fs)" % total_dur)
				_assert(str(film.call("get_ending_type")) == ending_type, "EndingFilm doit lire GameState.last_ending_type='%s'" % ending_type)
				_assert(str(film.call("get_return_scene")) == GameState.ending_film_return_scene, "Scène de retour EndingFilm incorrecte")

				# Parcourt et rend chaque acte (y compris les sous-plans des Actes II, IV, V & VI) sans erreur
				var sample_times: Array[Array] = [
					[1.5, 7.5],
					[2.0, 7.8],
					[2.5, 7.0],
					[1.8, 5.5],
					[1.5, 4.5, 7.5],
					[1.2, 5.0, 8.5, 11.5]
				]
				for act_i: int in range(6):
					for st: float in sample_times[act_i]:
						film.call("jump_to_act", act_i, st)
					var subs: Array[String] = film.call("get_act_subtitles", act_i)
					_assert(subs.size() >= 2, "Acte %d doit avoir au moins 2 sous-titres" % (act_i + 1))

				var act1_txt: String = " ".join(film.call("get_act_subtitles", 0))
				var act2_txt: String = " ".join(film.call("get_act_subtitles", 1))
				var act4_txt: String = " ".join(film.call("get_act_subtitles", 3))
				var act6_txt: String = " ".join(film.call("get_act_subtitles", 5))
				_assert(("happée" if g == "femme" else "happé") in act1_txt, "Accord H/F manquant dans Acte I (%s)" % g)
				_assert(("éloignée seule" if g == "femme" else "éloigné seul") in act2_txt, "Accord H/F manquant dans Acte II (%s)" % g)
				_assert(("ébranlée" if g == "femme" else "ébranlé") in act4_txt, "Accord H/F manquant dans Acte IV (%s)" % g)
				if ending_type == "dawn":
					_assert("une autre horloge attend encore" in act6_txt, "Sous-titre d'ouverture Fin I manquant dans Acte VI")
				else:
					_assert(("restée chez toi" if g == "femme" else "resté chez toi") in act6_txt, "Accord H/F manquant dans Acte VI Fin II (%s)" % g)
					_assert("nuit éternelle" in act6_txt, "Sous-titre poétique Fin II manquant dans Acte VI")

				await _free_scene(film)

	# 3. EndingCredits : prompts [R]/[Y], [J]/[X] & overlay du Journal Intime navigable page par page
	GameState.set_player_gender("femme")
	GameState.last_ending_type = "dawn"
	InputHelper.set_using_gamepad(false)
	var credits: Node = await _spawn_scene("res://scenes/EndingCredits.tscn")
	var extra_lbl: Label = credits.get_node_or_null("CenterContainer/VBoxContainer/ExtraActionsLabel") as Label
	_assert(extra_lbl != null and "[R]" in extra_lbl.text and "[J]" in extra_lbl.text, "EndingCredits doit afficher [R] et [J] au clavier")
	InputHelper.set_using_gamepad(true)
	_assert(extra_lbl != null and "[Y]" in extra_lbl.text and "[X]" in extra_lbl.text, "EndingCredits doit afficher [Y] et [X] à la manette")
	InputHelper.set_using_gamepad(false)

	credits.call("open_complete_diary")
	var diary_ov: CompleteDiaryOverlay = credits.get_node_or_null("CompleteDiaryOverlay") as CompleteDiaryOverlay
	_assert(diary_ov != null and diary_ov.is_open(), "CompleteDiaryOverlay doit s'ouvrir depuis EndingCredits")
	if diary_ov != null:
		_assert(diary_ov.get_page_count() == 6 and diary_ov.get_current_page_index() == 0, "Le Journal Intime doit démarrer page 1 / 6")
		for _p: int in range(5):
			diary_ov.next_page()
		_assert(diary_ov.get_current_page_index() == 5, "Navigation jusqu'à la page 6 / 6")
		_assert("enfin prête à" in diary_ov.get_current_page_text(), "Le texte de page 6 doit être accordé femme dans l'overlay")
		diary_ov.prev_page()
		_assert(diary_ov.get_current_page_index() == 4, "Retour à la page 5 / 6")
		diary_ov.close_diary()
		_assert(not diary_ov.is_open(), "CompleteDiaryOverlay doit se fermer proprement")
	await _free_scene(credits)

	# 4. MainMenu : menu SOUVENIRS masqué si 0 fin, puis affiché dès 1 fin / 2 fins dans user://save.json
	GameState.reset_run()
	GameState.delete_save()
	var menu_locked: Node = await _spawn_scene("res://scenes/MainMenu.tscn")
	var actions_locked: Array = menu_locked.get("_main_actions") as Array
	var has_souvenirs_0: bool = false
	for a: Variant in actions_locked:
		if str((a as Dictionary).get("id", "")) == "souvenirs":
			has_souvenirs_0 = true
	_assert(not has_souvenirs_0, "SOUVENIRS ne doit pas apparaître dans MainMenu sans fin débloquée")
	await _free_scene(menu_locked)

	# Débloque Fin I uniquement dans user://save.json
	GameState.set_player_gender("homme")
	GameState.record_ending_unlocked("ending_dawn_seen", "res://scenes/SummitStation.tscn", "summit_station", Vector2(1660.0, 268.0))
	var menu_one: Node = await _spawn_scene("res://scenes/MainMenu.tscn")
	var actions_one: Array = menu_one.get("_main_actions") as Array
	var souv_one: Array = menu_one.get("_souvenirs_actions") as Array
	var has_souvenirs_1: bool = false
	for a: Variant in actions_one:
		if str((a as Dictionary).get("id", "")) == "souvenirs":
			has_souvenirs_1 = true
	_assert(has_souvenirs_1, "SOUVENIRS doit apparaître dès qu'une fin est débloquée dans user://save.json")
	var souv_ids_1: Array[String] = []
	for s: Variant in souv_one:
		souv_ids_1.append(str((s as Dictionary).get("id", "")))
	_assert(souv_ids_1.has("film_dawn") and not souv_ids_1.has("film_eternal_night") and souv_ids_1.has("complete_diary"), "SOUVENIRS (1 fin) doit exposer Fin I + Journal Intime uniquement")
	await _free_scene(menu_one)

	# Débloque aussi Fin II dans user://save.json
	GameState.record_ending_unlocked("ending_eternal_night_seen", "res://scenes/SummitStation.tscn", "summit_station", Vector2(1660.0, 268.0))
	var menu_two: Node = await _spawn_scene("res://scenes/MainMenu.tscn")
	var souv_two: Array = menu_two.get("_souvenirs_actions") as Array
	var souv_ids_2: Array[String] = []
	for s: Variant in souv_two:
		souv_ids_2.append(str((s as Dictionary).get("id", "")))
	_assert(souv_ids_2.has("film_dawn") and souv_ids_2.has("film_eternal_night") and souv_ids_2.has("complete_diary"), "SOUVENIRS (2 fins) doit exposer Fin I, Fin II et le Journal Intime complet")
	var diary_idx: int = souv_ids_2.find("complete_diary")
	menu_two.call("_activate_souvenirs_action", diary_idx)
	var menu_diary: CompleteDiaryOverlay = menu_two.get_node_or_null("CompleteDiaryOverlay") as CompleteDiaryOverlay
	_assert(menu_diary != null and menu_diary.is_open() and menu_diary.get_page_count() == 6, "Le Journal Intime complet doit s'ouvrir depuis MainMenu -> SOUVENIRS")
	if menu_diary != null:
		menu_diary.close_diary()
	await _free_scene(menu_two)

	print("  -> EndingFilm (6 actes × 2 fins × 2 genres), Journal Intime (6 pages H/F), EndingCredits et SOUVENIRS validés.")


# =============================================================================
# 7. SUPPORT MANETTE (INPUT MAP, INPUTHELPER, PROMPTS DYNAMIQUES & VIBRATIONS)
# =============================================================================
func _action_has_joy_button(action_name: String, btn_idx: int) -> bool:
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn_idx:
			return true
	return false


func _action_has_joy_axis(action_name: String, axis_idx: int, sign_val: float) -> bool:
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventJoypadMotion:
			var jm: InputEventJoypadMotion = ev as InputEventJoypadMotion
			if jm.axis == axis_idx and ((sign_val < 0.0 and jm.axis_value < 0.0) or (sign_val > 0.0 and jm.axis_value > 0.0)):
				return true
	return false


func _action_has_key(action_name: String) -> bool:
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey:
			return true
	return false


func _test_gamepad_support_and_input_helper() -> void:
	_section("7. Support manette (InputMap, InputHelper, prompts dynamiques & vibrations)")

	var required_actions: Array[String] = [
		"move_left", "move_right", "move_up", "move_down",
		"interact", "ui_accept", "ui_cancel", "pause",
		"toggle_map", "toggle_journal"
	]
	for act: String in required_actions:
		_assert(InputMap.has_action(act), "Action manquante dans InputMap : %s" % act)
		_assert(_action_has_key(act), "Touche clavier manquante sur l'action : %s" % act)
		_assert(is_equal_approx(InputMap.action_get_deadzone(act), 0.2), "Deadzone != 0.2 sur %s" % act)

	# Stick gauche + Croix directionnelle
	_assert(_action_has_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0), "Stick gauche X- manquant sur move_left")
	_assert(_action_has_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0), "Stick gauche X+ manquant sur move_right")
	_assert(_action_has_joy_axis("move_up", JOY_AXIS_LEFT_Y, -1.0), "Stick gauche Y- manquant sur move_up")
	_assert(_action_has_joy_axis("move_down", JOY_AXIS_LEFT_Y, 1.0), "Stick gauche Y+ manquant sur move_down")
	_assert(_action_has_joy_button("move_left", JOY_BUTTON_DPAD_LEFT), "D-Pad gauche manquant sur move_left")
	_assert(_action_has_joy_button("move_right", JOY_BUTTON_DPAD_RIGHT), "D-Pad droite manquant sur move_right")
	_assert(_action_has_joy_button("move_up", JOY_BUTTON_DPAD_UP), "D-Pad haut manquant sur move_up")
	_assert(_action_has_joy_button("move_down", JOY_BUTTON_DPAD_DOWN), "D-Pad bas manquant sur move_down")

	# Boutons Xbox / SDL (A, B, X, Y, Back/View, Start)
	_assert(_action_has_joy_button("interact", JOY_BUTTON_A), "Bouton A manquant sur interact")
	_assert(_action_has_joy_button("ui_accept", JOY_BUTTON_A), "Bouton A manquant sur ui_accept")
	_assert(_action_has_joy_button("ui_cancel", JOY_BUTTON_B), "Bouton B manquant sur ui_cancel")
	_assert(_action_has_joy_button("pause", JOY_BUTTON_START), "Bouton Start manquant sur pause")
	_assert(_action_has_joy_button("toggle_map", JOY_BUTTON_BACK), "Bouton Back/View manquant sur toggle_map")
	_assert(_action_has_joy_button("toggle_map", JOY_BUTTON_Y), "Bouton Y manquant sur toggle_map")
	_assert(_action_has_joy_button("toggle_journal", JOY_BUTTON_X), "Bouton X manquant sur toggle_journal")

	# Bascule périphérique + filtre anti-drift (< 0.25 ignoré)
	InputHelper.set_using_gamepad(false)
	var drift_ev: InputEventJoypadMotion = InputEventJoypadMotion.new()
	drift_ev.axis = JOY_AXIS_LEFT_X
	drift_ev.axis_value = 0.15
	InputHelper._input(drift_ev)
	_assert(not InputHelper.is_using_gamepad, "Un micro-drift de stick (0.15) ne doit pas basculer en mode manette")

	var tilt_ev: InputEventJoypadMotion = InputEventJoypadMotion.new()
	tilt_ev.axis = JOY_AXIS_LEFT_X
	tilt_ev.axis_value = 0.65
	InputHelper._input(tilt_ev)
	_assert(InputHelper.is_using_gamepad, "Un mouvement franc de stick (0.65) doit basculer en mode manette")

	# Vérification get_prompt_label() & format_prompt_text() en mode manette
	_assert(InputHelper.get_prompt_label("interact") == "[A]", "Prompt interact manette attendu : [A]")
	_assert(InputHelper.get_prompt_label("ui_cancel") == "[B]", "Prompt ui_cancel manette attendu : [B]")
	_assert(InputHelper.get_prompt_label("pause") == "[Start]", "Prompt pause manette attendu : [Start]")
	_assert(InputHelper.get_prompt_label("toggle_map") == "[Y / View]", "Prompt toggle_map manette attendu : [Y / View]")
	_assert(InputHelper.get_prompt_label("toggle_journal") == "[X]", "Prompt toggle_journal manette attendu : [X]")
	_assert(InputHelper.format_prompt_text("[E] Entrer") == "[A] Entrer", "format_prompt_text('[E] Entrer') doit devenir '[A] Entrer'")

	# Vérification bascule retour clavier
	var key_ev: InputEventKey = InputEventKey.new()
	key_ev.keycode = KEY_E
	key_ev.pressed = true
	InputHelper._input(key_ev)
	_assert(not InputHelper.is_using_gamepad, "Une touche clavier doit rebasculer en mode clavier")
	_assert(InputHelper.get_prompt_label("interact") == "[E]", "Prompt interact clavier attendu : [E]")
	_assert(InputHelper.get_prompt_label("ui_cancel") == "[Échap]", "Prompt ui_cancel clavier attendu : [Échap]")
	_assert(InputHelper.format_prompt_text("[E] Entrer") == "[E] Entrer", "format_prompt_text clavier doit conserver '[E] Entrer'")

	# Option vibrations manette & appels haptiques sans erreur en headless
	GameState.apply_setting("gamepad_vibration", false)
	GameState.load_settings()
	_assert(not GameState.gamepad_vibration, "Option gamepad_vibration=false doit persister dans user://settings.cfg")
	GameState.apply_setting("gamepad_vibration", true)
	GameState.load_settings()
	_assert(GameState.gamepad_vibration, "Option gamepad_vibration=true doit persister dans user://settings.cfg")
	InputHelper.set_using_gamepad(true)
	InputHelper.rumble_pulse()
	InputHelper.rumble_unlock()

	# Vérifie l'adaptation en direct d'InteractPrompt
	var prompt: InteractPrompt = InteractPrompt.new()
	prompt.prompt_text = "[E] Descendre"
	add_child(prompt)
	await get_tree().process_frame
	var lbl: Label = prompt.get("_label") as Label
	_assert(lbl != null and lbl.text == "[A] Descendre", "InteractPrompt doit afficher '[A] Descendre' à la manette")
	InputHelper.set_using_gamepad(false)
	_assert(lbl != null and lbl.text == "[E] Descendre", "InteractPrompt doit revenir à '[E] Descendre' au clavier")
	prompt.queue_free()
	await get_tree().process_frame

	print("  -> InputMap manette/clavier, anti-drift, prompts dynamiques et vibrations validés.")


# =============================================================================
# 8. AUDIO : PISTE MUSICALE INTACTE, BUS MASTER/MUSIC/SFX, 30 WAV & ACOUSTIQUE
# =============================================================================
func _test_audio_buses_music_and_sfx() -> void:
	_section("8. Audio : piste musicale existante, bus Master/Music/SFX & 30 SFX WAV")

	# 1. Intégrité stricte de la piste musicale de 15 minutes
	_assert(FileAccess.file_exists("res://assets/audio/ambient.ogg"), "Piste musicale assets/audio/ambient.ogg introuvable")
	var music_file: FileAccess = FileAccess.open("res://assets/audio/ambient.ogg", FileAccess.READ)
	_assert(music_file != null and music_file.get_length() > 10000000, "assets/audio/ambient.ogg doit rester intacte (> 10 Mo)")
	if music_file != null:
		music_file.close()
	var amb_player: AudioStreamPlayer = GameState.get("_ambient_player") as AudioStreamPlayer
	_assert(amb_player != null and amb_player.bus == &"Music", "Le lecteur de la piste musicale doit router sur le bus 'Music'")
	_assert(amb_player != null and amb_player.stream != null and amb_player.playing, "La piste musicale ambient.ogg doit être chargée et en cours de lecture")

	# 2. Bus Master, Music et SFX présents dans AudioServer
	var master_idx: int = AudioServer.get_bus_index(&"Master")
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	_assert(master_idx == 0 and music_idx >= 1 and sfx_idx >= 1, "Les 3 bus Master / Music / SFX doivent exister dans AudioServer")

	# 3. Tous les 28 bruitages WAV sont chargés sans erreur
	_assert(AudioManager.get_loaded_sfx_count() == AudioManager.ALL_SFX_NAMES.size(), "Tous les %d WAV doivent être chargés (trouvé %d)" % [AudioManager.ALL_SFX_NAMES.size(), AudioManager.get_loaded_sfx_count()])
	for sfx_name: String in AudioManager.ALL_SFX_NAMES:
		_assert(AudioManager.has_sfx(sfx_name), "SFX manquant dans le cache AudioManager : %s" % sfx_name)

	# 4. Acoustique par zone : réverb SFX dans CrystalCaves & BellTowerSanctuary, cocon Music dans intérieurs
	GameState.set_current_zone("forest")
	_assert(not AudioServer.is_bus_effect_enabled(sfx_idx, 0), "Réverb SFX doit être désactivée en Forêt")
	_assert(not AudioServer.is_bus_effect_enabled(music_idx, 0), "Filtre cocon Music doit être désactivé en extérieur")

	GameState.set_current_zone("crystal_caves")
	_assert(AudioServer.is_bus_effect_enabled(sfx_idx, 0), "Réverb SFX doit être activée dans CrystalCaves")

	GameState.set_current_zone("bell_tower_sanctuary")
	_assert(AudioServer.is_bus_effect_enabled(sfx_idx, 0), "Réverb SFX doit être activée dans BellTowerSanctuary")
	_assert(AudioServer.is_bus_effect_enabled(music_idx, 0), "Filtre cocon Music doit être activé dans BellTowerSanctuary")

	GameState.set_current_zone("fox_burrow")
	_assert(not AudioServer.is_bus_effect_enabled(sfx_idx, 0), "Réverb SFX doit être désactivée dans FoxBurrow")
	_assert(AudioServer.is_bus_effect_enabled(music_idx, 0), "Filtre cocon Music doit être activé dans FoxBurrow")

	GameState.set_current_zone("train_car_interior")
	_assert(not AudioServer.is_bus_effect_enabled(sfx_idx, 0), "Réverb SFX doit être désactivée dans TrainCarInterior")
	_assert(AudioServer.is_bus_effect_enabled(music_idx, 0), "Filtre cocon Music doit être activé dans TrainCarInterior")

	GameState.set_current_zone("viaduct_approach")
	_assert(not AudioServer.is_bus_effect_enabled(music_idx, 0), "Filtre cocon Music doit être désactivé sur le Viaduc")

	# 5. Sliders Options Musique & Effets/SFX -> AudioServer en temps réel + persistance settings.cfg
	GameState.apply_setting("music_volume", 0.0)
	_assert(AudioServer.is_bus_mute(music_idx), "Bus Music doit être muet à music_volume = 0.0")
	GameState.apply_setting("music_volume", 0.8)
	_assert(not AudioServer.is_bus_mute(music_idx), "Bus Music doit se réactiver à music_volume = 0.8")

	GameState.apply_setting("sfx_volume", 0.0)
	_assert(AudioServer.is_bus_mute(sfx_idx), "Bus SFX doit être muet à sfx_volume = 0.0")
	GameState.apply_setting("sfx_volume", 0.75)
	_assert(not AudioServer.is_bus_mute(sfx_idx), "Bus SFX doit se réactiver à sfx_volume = 0.75")
	GameState.load_settings()
	_assert(is_equal_approx(GameState.music_volume, 0.8) and is_equal_approx(GameState.sfx_volume, 0.75), "music_volume et sfx_volume doivent persister dans user://settings.cfg")

	# 6. Appels play_sfx, pas par surface et ducking sans erreur
	AudioManager.play_sfx("sfx_brazier_ignite", 0.04, -4.0)
	AudioManager.play_sfx("sfx_clock_tick", 0.0, -2.0)
	AudioManager.play_sfx("sfx_fox_yap", 0.06, -4.5)
	AudioManager.play_sfx("sfx_switch_clank", 0.03, -2.0)
	AudioManager.play_footstep_for_zone("forest", 0.6)
	AudioManager.play_footstep_for_zone("viaduct_approach", 0.7)
	AudioManager.play_footstep_for_zone("train_car_interior", 0.5)
	AudioManager.play_footstep_for_zone("mirror_lake", 1.0)
	AudioManager.play_footstep_for_zone("crystal_caves", 0.8)
	AudioManager.play_footstep_for_zone("hamlet_house", 0.5)
	AudioManager.duck_music(-7.0, 0.1)
	AudioManager.unduck_music(0.1)

	print("  -> Piste musicale intacte sur bus Music, %d/%d SFX chargés, acoustique par zone et sliders validés." % [AudioManager.get_loaded_sfx_count(), AudioManager.ALL_SFX_NAMES.size()])
