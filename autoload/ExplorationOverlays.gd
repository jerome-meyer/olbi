extends CanvasLayer

## Overlays d'exploration minimalistes en style terminal Pure-ASCII (couche 35) :
## - Carte de la Vallée plein écran (M) : topographie des 6 biomes, brouillard sur zones non visitées, clignotement zone actuelle, passages verrouillés.
## - Carnet minimaliste (Tab) : notes/indices déjà découverts & objets clés (zéro marqueur de quête).
## - Mini-carte discrète en coin (15x7) : cachée par défaut (zéro HUD), activable en direct dans les Options.

var _active_panel: String = "" # "" | "map" | "journal"
var _blink_t: float = 0.0

var _overlay_root: Control = null
var _overlay_title: Label = null
var _overlay_body: Label = null
var _overlay_scroll: ScrollContainer = null
var _overlay_hint: Label = null

var _minimap_panel: PanelContainer = null
var _minimap_label: Label = null
var _minimap_style: StyleBoxFlat = null


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_overlay_root.visible = false
	_update_minimap_visibility()
	if not GameState.settings_changed.is_connected(_update_minimap_visibility):
		GameState.settings_changed.connect(_update_minimap_visibility)
	if not GameState.zone_changed.is_connected(_on_zone_changed):
		GameState.zone_changed.connect(_on_zone_changed)
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	if GameState.settings_changed.is_connected(_update_minimap_visibility):
		GameState.settings_changed.disconnect(_update_minimap_visibility)
	if GameState.zone_changed.is_connected(_on_zone_changed):
		GameState.zone_changed.disconnect(_on_zone_changed)
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_overlay_hint()


func _refresh_overlay_hint() -> void:
	if _overlay_hint == null or _active_panel.is_empty():
		return
	if _active_panel == "map":
		if InputHelper.is_using_gamepad:
			_overlay_hint.text = "[*] position   ·   [x] verrouillé   ·   [LB/RB] : Carnet   ·   [Y / B] : fermer"
		else:
			_overlay_hint.text = "[*] position actuelle   ·   [x] passage verrouillé   ·   ? inconnu   ·   M / Échap : fermer"
	else:
		if InputHelper.is_using_gamepad:
			_overlay_hint.text = "Stick / D-Pad ↑↓ : parcourir   ·   [LB/RB] : Carte   ·   [X / B] : fermer"
		else:
			_overlay_hint.text = "↑ / ↓ : parcourir   ·   Tab / Échap : fermer"


func _on_zone_changed(_z: String) -> void:
	if not _active_panel.is_empty():
		close_overlay()
	_update_minimap_visibility()


func _process(delta: float) -> void:
	_blink_t += delta
	if _active_panel == "map":
		_refresh_map_text()
	elif _active_panel == "journal" and _overlay_scroll != null:
		# Défilement analogique doux au stick / D-Pad maintenu dans le Carnet
		var axis_y: float = Input.get_axis("move_up", "move_down")
		if absf(axis_y) > 0.25:
			var step_px: int = int(round(axis_y * 340.0 * minf(delta, 0.05)))
			if step_px != 0:
				_overlay_scroll.scroll_vertical = maxi(0, _overlay_scroll.scroll_vertical + step_px)
	_update_minimap_content()


func _unhandled_input(event: InputEvent) -> void:
	if SceneManager.is_transitioning or GameState.current_zone == "menu":
		return
	if PauseOverlay.is_open() or GameState.is_cinematic_active or GameState.is_dialogue_open:
		return

	if event.is_action_pressed("toggle_map"):
		if _active_panel == "map":
			close_overlay()
		else:
			open_overlay("map")
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("toggle_journal"):
		if _active_panel == "journal":
			close_overlay()
		else:
			open_overlay("journal")
		get_viewport().set_input_as_handled()
		return

	if _active_panel.is_empty():
		return

	# LB / RB bascule instantanément entre la Carte et le Carnet à la manette
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed and (jb.button_index == JOY_BUTTON_LEFT_SHOULDER or jb.button_index == JOY_BUTTON_RIGHT_SHOULDER):
			open_overlay("journal" if _active_panel == "map" else "map")
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close_overlay()
		get_viewport().set_input_as_handled()
	elif _active_panel == "journal" and _overlay_scroll != null:
		if event.is_action_pressed("move_up") or event.is_action_pressed("ui_up"):
			_overlay_scroll.scroll_vertical = maxi(0, _overlay_scroll.scroll_vertical - 42)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_down") or event.is_action_pressed("ui_down"):
			_overlay_scroll.scroll_vertical += 42
			get_viewport().set_input_as_handled()


func open_overlay(panel_name: String) -> void:
	_active_panel = panel_name
	GameState.is_overlay_open = true
	get_tree().paused = true
	if _overlay_scroll != null:
		_overlay_scroll.scroll_vertical = 0
	if panel_name == "map":
		_overlay_title.text = "──  C A R T E   D E   L A   V A L L É E  ──"
		_refresh_map_text()
	else:
		_overlay_title.text = "──  C A R N E T  ──"
		_refresh_journal_text()
	_refresh_overlay_hint()
	_overlay_root.visible = true
	AudioManager.play_sfx("sfx_page_turn", 0.05, -3.5)
	_update_minimap_visibility()


func close_overlay() -> void:
	var was_open: bool = not _active_panel.is_empty()
	_active_panel = ""
	GameState.is_overlay_open = false
	_overlay_root.visible = false
	if not PauseOverlay.is_open():
		get_tree().paused = false
	if was_open:
		AudioManager.play_sfx("sfx_ui_cancel", 0.03, -6.5)
	_update_minimap_visibility()


func _build_ui() -> void:
	# 1. Panneau plein écran (Carte M / Carnet Tab)
	_overlay_root = Control.new()
	_overlay_root.name = "ExplorationOverlayRoot"
	_overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay_root)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.014, 0.022, 0.044, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_root.add_child(bg)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 520)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.028, 0.042, 0.078, 0.96)
	style.border_color = Color(0.48, 0.62, 0.78, 0.65)
	style.set_border_width_all(1)
	style.content_margin_left = 32
	style.content_margin_right = 32
	style.content_margin_top = 22
	style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_overlay_title, AsciiPalette.LARGE_FONT_SIZE - 2, AsciiPalette.COLD_TEXT)
	vbox.add_child(_overlay_title)

	_overlay_scroll = ScrollContainer.new()
	_overlay_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overlay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_overlay_scroll)

	_overlay_body = Label.new()
	_overlay_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	AsciiPalette.style_label(_overlay_body, AsciiPalette.SMALL_FONT_SIZE + 1, AsciiPalette.COLD_TEXT)
	_overlay_scroll.add_child(_overlay_body)

	_overlay_hint = Label.new()
	_overlay_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_overlay_hint, AsciiPalette.SMALL_FONT_SIZE - 1, AsciiPalette.COLD_MUTED)
	vbox.add_child(_overlay_hint)

	# 2. Mini-carte discrète 15x7 en haut à droite (cachée par défaut : zéro HUD, fond 100% opaque sans transparence)
	_minimap_panel = PanelContainer.new()
	_minimap_panel.name = "DiscreetMinimap"
	_minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_minimap_panel.offset_left = -168
	_minimap_panel.offset_right = -18
	_minimap_panel.offset_top = 16
	_minimap_panel.offset_bottom = 148
	_minimap_style = StyleBoxFlat.new()
	_minimap_style.bg_color = GameState.resolve_bg_color(Color(0.020, 0.035, 0.086, 1.0))
	_minimap_style.border_color = Color(0.45, 0.58, 0.74, 0.65)
	_minimap_style.set_border_width_all(1)
	_minimap_style.content_margin_left = 8
	_minimap_style.content_margin_right = 8
	_minimap_style.content_margin_top = 5
	_minimap_style.content_margin_bottom = 5
	_minimap_panel.add_theme_stylebox_override("panel", _minimap_style)
	add_child(_minimap_panel)

	_minimap_label = Label.new()
	_minimap_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	AsciiPalette.style_label(_minimap_label, 11, AsciiPalette.COLD_TEXT)
	_minimap_panel.add_child(_minimap_label)


func _update_minimap_visibility() -> void:
	if _minimap_panel == null:
		return
	if _minimap_style != null:
		var opaque_bg: Color = GameState.resolve_bg_color(Color(0.020, 0.035, 0.086, 1.0))
		opaque_bg.a = 1.0
		_minimap_style.bg_color = opaque_bg
	var show_mm: bool = (
		GameState.minimap_mode == "subtle"
		and GameState.current_zone != "menu"
		and not GameState.current_zone.is_empty()
		and _active_panel.is_empty()
		and not GameState.is_dialogue_open
		and not GameState.is_cinematic_active
	)
	_minimap_panel.visible = show_mm


func _update_minimap_content() -> void:
	_update_minimap_visibility()
	if _minimap_panel == null or not _minimap_panel.visible:
		return

	# Grille minimaliste 15x7 sur fond 100% opaque avec intérieur vide (zéro texte parasite)
	var w: int = 15
	var h: int = 7
	var rows: Array[String] = []
	rows.append("+-------------+")
	for y: int in range(5):
		rows.append("|             |")
	rows.append("+-------------+")

	var player_node: Node = get_tree().get_first_node_in_group("player")
	var px_norm: float = 0.5
	var py_norm: float = 0.5
	if player_node is Node2D:
		var p: Vector2 = (player_node as Node2D).global_position
		match GameState.current_zone:
			"forest":
				px_norm = clampf((p.x + 920.0) / 1840.0, 0.0, 1.0)
				py_norm = clampf((p.y - 8.0) / 382.0, 0.0, 1.0)
				_mm_plot(rows, 14, 3, ">") # Passage Est vers le Hameau
				var south_open: bool = GameState.has_flag("hamlet_workshop_unlocked") or GameState.has_visited_zone("mirror_lake")
				_mm_plot(rows, 7, 6, "v" if south_open else "x") # Passage Sud vers le Lac Miroir (débloqué après le Hameau)
				_mm_plot(rows, 10, 1, "+") # Tanière du renard
			"hamlet":
				px_norm = clampf((p.x + 1860.0) / 3720.0, 0.0, 1.0)
				py_norm = clampf((p.y - 96.0) / 344.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Retour Ouest vers la Forêt
				_mm_plot(rows, 4, 1, "+")  # Terrier des lapins
				_mm_plot(rows, 10, 1, "+") # Chalet Silencieux
				_mm_plot(rows, 12, 1, "+") # Ancien Atelier
			"mirror_lake":
				px_norm = clampf((p.x + 2100.0) / 4200.0, 0.0, 1.0)
				py_norm = clampf((p.y - 92.0) / 348.0, 0.0, 1.0)
				_mm_plot(rows, 2, 0, "^")  # Retour Nord-Ouest vers la Forêt
				_mm_plot(rows, 2, 3, "=")  # Vieux ponton
				_mm_plot(rows, 7, 1, "+")  # Hutte des castors
				_mm_plot(rows, 12, 3, "o" if GameState.has_flag("lake_braziers_solved") else "x") # Îlot central
			"beaver_lodge":
				px_norm = clampf((p.x + 250.0) / 500.0, 0.0, 1.0)
				py_norm = clampf((p.y + 130.0) / 300.0, 0.0, 1.0)
				_mm_plot(rows, 7, 6, "v")  # Sortie vers le Lac Miroir
			"crystal_caves":
				px_norm = clampf((p.x + 2040.0) / 4080.0, 0.0, 1.0)
				py_norm = clampf((p.y - 108.0) / 312.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Escalier Ouest vers l'îlot du Lac Miroir
				_mm_plot(rows, 8, 1, "+")  # Niche des hermines
				_mm_plot(rows, 14, 3, ">" if GameState.has_flag("cave_crystals_solved") else "x") # Grille Est -> Biome 5
			"ermine_hollow":
				px_norm = clampf((p.x + 240.0) / 480.0, 0.0, 1.0)
				py_norm = clampf((p.y + 125.0) / 290.0, 0.0, 1.0)
				_mm_plot(rows, 7, 6, "v")  # Sortie vers les Grottes de Cristal
			"dead_woods":
				px_norm = clampf((p.x + 2040.0) / 4080.0, 0.0, 1.0)
				py_norm = clampf((p.y - 108.0) / 322.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Escalier Ouest vers les Grottes de Cristal
				_mm_plot(rows, 9, 1, "+")  # Vieux Clocher (Sanctuaire des Oiseaux)
				_mm_plot(rows, 14, 3, ">" if (GameState.has_flag("dead_woods_chimes_solved") or GameState.has_flag("bell_tower_solved")) else "x") # Pont vers le Col
			"bell_tower_sanctuary":
				px_norm = clampf((p.x + 240.0) / 480.0, 0.0, 1.0)
				py_norm = clampf((p.y + 125.0) / 290.0, 0.0, 1.0)
				_mm_plot(rows, 7, 6, "v")  # Descente vers le Bois Mort
			"viaduct_approach":
				px_norm = clampf((p.x + 2120.0) / 4180.0, 0.0, 1.0)
				py_norm = clampf((p.y - 114.0) / 316.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Retour Ouest vers le Bois Mort
				_mm_plot(rows, 10, 1, "+" if GameState.has_flag("viaduct_switch_thawed") else "x") # Wagon de voyageurs
				_mm_plot(rows, 14, 3, ">" if (GameState.has_flag("viaduct_switch_thawed") or GameState.has_visited_zone("summit_station")) else "x") # Vers la Gare du Col
			"train_car_interior":
				px_norm = clampf((p.x + 336.0) / 672.0, 0.0, 1.0)
				py_norm = clampf((p.y + 96.0) / 192.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Sortie vers la voie de triage
			"summit_station":
				px_norm = clampf((p.x + 2360.0) / 4620.0, 0.0, 1.0)
				py_norm = clampf((p.y - 114.0) / 316.0, 0.0, 1.0)
				_mm_plot(rows, 0, 3, "<")  # Retour Ouest vers le Viaduc & Voie de Triage
				_mm_plot(rows, 7, 1, "+")  # Salle d'attente de la Gare
				_mm_plot(rows, 12, 3, "o") # Bassin d'eau calme & Socle
			"station_waiting_room":
				px_norm = clampf((p.x + 250.0) / 500.0, 0.0, 1.0)
				py_norm = clampf((p.y + 125.0) / 290.0, 0.0, 1.0)
				_mm_plot(rows, 7, 6, "v")  # Sortie sur le quai
			_:
				px_norm = clampf((p.x + 260.0) / 520.0, 0.0, 1.0)
				py_norm = clampf((p.y + 160.0) / 340.0, 0.0, 1.0)
				_mm_plot(rows, 7, 6, "v")  # Sortie sud

	var gx: int = clampi(1 + int(round(px_norm * 12.0)), 1, w - 2)
	var gy: int = clampi(1 + int(round(py_norm * 4.0)), 1, h - 2)
	_mm_plot(rows, gx, gy, "@")
	_minimap_label.text = "\n".join(rows)


func _mm_plot(rows: Array[String], x: int, y: int, ch: String) -> void:
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return
	var line: String = rows[y]
	rows[y] = line.substr(0, x) + ch + line.substr(x + 1)


func _biome_box_label(biome_id: String, short_name: String) -> String:
	var current_biome: String = BiomeProfiles.get_parent_biome(GameState.current_zone)
	var visited: bool = GameState.has_visited_zone(biome_id) or current_biome == biome_id
	var blink_on: bool = fmod(_blink_t, 1.1) < 0.65
	var marker: String = "   "
	if current_biome == biome_id:
		marker = "[*]" if blink_on else "[ ]"
	elif visited:
		marker = " · "
	else:
		return "   ?  . . .  ?   "
	var padded: String = ("%s %s" % [marker, short_name]).rpad(17)
	return padded.substr(0, 17)


func _refresh_map_text() -> void:
	var n_dead: String = _biome_box_label("dead_woods", "Bois Mort")
	var n_col: String = _biome_box_label("summit_station", "Gare du Col")
	var n_forest: String = _biome_box_label("forest", "Forêt Givre")
	var n_hamlet: String = _biome_box_label("hamlet", "Le Hameau")
	var n_lake: String = _biome_box_label("mirror_lake", "Lac Miroir")
	var n_caves: String = _biome_box_label("crystal_caves", "Grottes")

	var col_unlocked: bool = GameState.has_flag("dead_woods_chimes_solved") or GameState.has_flag("bell_tower_solved")
	var link_col: String = "=====" if col_unlocked else "=[x]="
	var south_unlocked: bool = GameState.has_flag("hamlet_workshop_unlocked") or GameState.has_visited_zone("mirror_lake")
	var link_south: String = " | " if south_unlocked else "[x]"
	var link_caves_l: String = " . . "
	if GameState.has_flag("lake_braziers_solved") or GameState.has_flag("lake_caves_open") or GameState.has_visited_zone("crystal_caves"):
		link_caves_l = "====="
	elif GameState.has_visited_zone("mirror_lake") or GameState.has_flag("lake_islet_spotted"):
		link_caves_l = "=[x]="

	var link_caves_nw: String = " . . "
	if GameState.has_flag("cave_crystals_solved") or GameState.has_visited_zone("dead_woods"):
		link_caves_nw = "====="
	elif GameState.has_visited_zone("crystal_caves"):
		link_caves_nw = "=[x]="

	var current_name: String = BiomeProfiles.get_biome_display_name(GameState.current_zone)
	var visited_biomes: int = 0
	for b: String in BiomeProfiles.BIOME_ORDER:
		if GameState.has_visited_zone(b):
			visited_biomes += 1

	var sketch: String = """                 .======================%s======================.
                 v  (galerie -> Bois Mort)                        |
        .~~~~~~~~~~~~~~~~~.                 .~~~~~~~~~~~~~~~~~.    |
        |%s|======%s======|%s|    |
        '~~~~~~~~~~~~~~~~~'                 '~~~~~~~~~~~~~~~~~'    |
                                                                   |
        .~~~~~~~~~~~~~~~~~.                 .~~~~~~~~~~~~~~~~~.    |
        |%s|=================|%s|    |
        '~~~~~~~~~~~~~~~~~'      (Est)      '~~~~~~~~~~~~~~~~~'    |
                %s                                                |
                 |  (Sud)                                          |
        .~~~~~~~~~~~~~~~~~.                 .~~~~~~~~~~~~~~~~~.    |
        |%s|======%s======|%s|===='
        '~~~~~~~~~~~~~~~~~'                 '~~~~~~~~~~~~~~~~~'     

  Lieu actuel : %s     ·     Régions découvertes : %d / 6""" % [
		link_caves_nw,
		n_dead, link_col, n_col,
		n_forest, n_hamlet,
		link_south,
		n_lake, link_caves_l, n_caves,
		current_name, visited_biomes
	]
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_OFF
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.text = sketch


func _refresh_journal_text() -> void:
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	var lines: PackedStringArray = PackedStringArray()
	lines.append("— NOTES & SOUVENIRS CONSERVÉS —")
	lines.append("")

	if GameState.clues_found.is_empty():
		lines.append("  Les pages sont encore blanches. Seul le bruit de la neige demeure.")
	else:
		for clue_id: String in GameState.clues_found:
			lines.append("  · %s" % GameState.get_clue_title(clue_id))
			var body_lines: PackedStringArray = GameState.get_dialogue_lines(clue_id)
			for bl: String in body_lines:
				lines.append("      %s" % bl)
			lines.append("")

	lines.append("— OBJETS CONSERVÉS —")
	lines.append("")
	if GameState.inventory.is_empty():
		lines.append("  Aucun objet particulier sur toi, hormis ta lanterne.")
	else:
		for item_id: String in GameState.inventory:
			lines.append("  · %s" % GameState.get_item_label(item_id))

	_overlay_body.text = "\n".join(lines)
