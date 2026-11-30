extends Node2D

## Mini-film narratif de fin en 6 actes (Pure-ASCII TrueColor temps réel, ~65s).
## Joué automatiquement après le choix final au Socle (avant EndingCredits.tscn),
## ou revu librement depuis EndingCredits.tscn / MainMenu -> SOUVENIRS.
## - Lit GameState.last_ending_type ("dawn" | "eternal_night") et accorde tous les textes en homme/femme.
## - Bandes noires lettrebox haut/bas, zéro HUD, sous-titres centrés en bas avec fondu doux.
## - Maintenir [Entrée]/[A] ou [Échap]/[B] pour passer (indicateur discret visible uniquement si une touche est pressée).

const ACT_DURATIONS: Array[float] = [
	11.0, # Acte I   : Le Repas de Noël au Hameau
	10.0, # Acte II  : Départ & Vol de la Lanterne (19 déc.)
	10.0, # Acte III : L'Ascension du Col (23 déc. 23h35)
	10.0, # Acte IV  : 23h42 — L'Instant Figé
	9.0,  # Acte V   : L'Errance & Le Reflet
	14.0  # Acte VI  : Dénouement (Fin I Aube / Fin II Nuit de 23h42)
]

const FADE_EDGE_DURATION: float = 0.80
const SKIP_HOLD_DURATION: float = 1.15
const TOP_BAR_HEIGHT: float = 72.0
const BOT_BAR_HEIGHT: float = 92.0

var _ending_type: String = "dawn"
var _return_scene: String = "res://scenes/EndingCredits.tscn"

var _act_index: int = 0
var _act_time: float = 0.0
var _global_time: float = 0.0
var _finished: bool = false
var _fired_cues: Dictionary = {}

# Saut discret (maintien Entrée / A ou Échap / B)
var _skip_hold_time: float = 0.0
var _skip_hint_timer: float = 0.0
var _skip_hint_alpha: float = 0.0

# Particules cinématiques déterministes
var _stars: Array[Dictionary] = []
var _flakes: Array[Dictionary] = []
var _pages: Array[Dictionary] = []
var _spores: Array[Dictionary] = []

# Sous-titres pré-construits selon genre & fin
var _act_headers: PackedStringArray = PackedStringArray()
var _act_subtitles: Array = [] # Array of Array[Dictionary{start, end, text}]

# Nœuds UI cinématiques
var _overlay_layer: CanvasLayer = null
var _act_fade_rect: ColorRect = null
var _top_bar: ColorRect = null
var _bot_bar: ColorRect = null
var _act_header_label: Label = null
var _subtitle_label: Label = null
var _skip_label: Label = null

@onready var _canvas: AsciiGridCanvas = $AsciiCanvasLayer/AsciiGridCanvas
@onready var _world_env: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	# Verrouille les overlays d'exploration (M / Tab / Mini-carte / Pause) sans écraser la sauvegarde
	GameState.is_cinematic_active = true
	CinematicManager.cancel()
	ExplorationOverlays.close_overlay()

	_ending_type = _resolve_ending_type()
	_return_scene = GameState.ending_film_return_scene if not GameState.ending_film_return_scene.is_empty() else "res://scenes/EndingCredits.tscn"

	_build_cinema_ui()
	_build_script_and_subtitles()
	_init_particles()
	_apply_live_settings()

	if not GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.connect(_apply_live_settings)
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)

	# Maintient la musique continue avec une transition douce
	AudioManager.unduck_music(1.2)
	_canvas.ensure_grid_for_viewport()
	_render_current_act()
	_canvas.present()


func _exit_tree() -> void:
	GameState.is_cinematic_active = false
	if GameState.settings_changed.is_connected(_apply_live_settings):
		GameState.settings_changed.disconnect(_apply_live_settings)
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _resolve_ending_type() -> String:
	var candidate: String = GameState.last_ending_type
	if candidate.is_empty():
		candidate = GameState.active_ending_id
	if candidate == "eternal_night":
		return "eternal_night"
	return "dawn"


func _apply_live_settings() -> void:
	if _world_env != null and _world_env.environment != null:
		GameState.apply_glow_to_environment(_world_env.environment)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_update_skip_label_text()


# --- API d'inspection / tests headless ---
func get_act_count() -> int:
	return ACT_DURATIONS.size()


func get_total_duration() -> float:
	var total: float = 0.0
	for d: float in ACT_DURATIONS:
		total += d
	return total


func get_current_act_index() -> int:
	return _act_index


func get_ending_type() -> String:
	return _ending_type


func get_return_scene() -> String:
	return _return_scene


func get_act_subtitles(act_idx: int) -> Array[String]:
	var out: Array[String] = []
	if act_idx < 0 or act_idx >= _act_subtitles.size():
		return out
	for beat: Variant in _act_subtitles[act_idx] as Array:
		if beat is Dictionary:
			out.append(str((beat as Dictionary).get("text", "")))
	return out


func jump_to_act(act_idx: int, local_t: float = 0.0) -> void:
	_act_index = clampi(act_idx, 0, ACT_DURATIONS.size() - 1)
	_act_time = clampf(local_t, 0.0, ACT_DURATIONS[_act_index] - 0.01)
	_global_time = _act_time
	for i: int in range(_act_index):
		_global_time += ACT_DURATIONS[i]
	if _canvas != null:
		_canvas.ensure_grid_for_viewport()
		_render_current_act()
		_canvas.present()
	_update_cinema_ui(0.0)


# =============================================================================
# 1. CONSTRUCTION DE L'INTERFACE CINÉMATIQUE (LETTREBOX, SOUS-TITRES, SKIP)
# =============================================================================
func _build_cinema_ui() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "CinemaOverlayLayer"
	_overlay_layer.layer = 45
	add_child(_overlay_layer)

	_act_fade_rect = ColorRect.new()
	_act_fade_rect.name = "ActFadeRect"
	_act_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_act_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_act_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_act_fade_rect)

	_top_bar = ColorRect.new()
	_top_bar.name = "TopLetterbox"
	_top_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_top = 0.0
	_top_bar.offset_bottom = TOP_BAR_HEIGHT
	_overlay_layer.add_child(_top_bar)

	_act_header_label = Label.new()
	_act_header_label.name = "ActHeaderLabel"
	_act_header_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_act_header_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_act_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_act_header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_act_header_label.modulate.a = 0.0
	AsciiPalette.style_label(_act_header_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)
	_top_bar.add_child(_act_header_label)

	_skip_label = Label.new()
	_skip_label.name = "SkipIndicator"
	_skip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_label.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_skip_label.offset_left = -430.0
	_skip_label.offset_right = -24.0
	_skip_label.offset_top = -14.0
	_skip_label.offset_bottom = 14.0
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_skip_label.modulate.a = 0.0
	AsciiPalette.style_label(_skip_label, AsciiPalette.SMALL_FONT_SIZE - 1, Color(0.68, 0.78, 0.90, 1.0))
	_top_bar.add_child(_skip_label)

	_bot_bar = ColorRect.new()
	_bot_bar.name = "BottomLetterbox"
	_bot_bar.color = Color(0.0, 0.0, 0.0, 1.0)
	_bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bar.offset_top = -BOT_BAR_HEIGHT
	_bot_bar.offset_bottom = 0.0
	_overlay_layer.add_child(_bot_bar)

	_subtitle_label = Label.new()
	_subtitle_label.name = "SubtitleLabel"
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_subtitle_label.offset_left = 72.0
	_subtitle_label.offset_right = -72.0
	_subtitle_label.offset_top = 8.0
	_subtitle_label.offset_bottom = -8.0
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.modulate.a = 0.0
	AsciiPalette.style_label(_subtitle_label, AsciiPalette.DEFAULT_FONT_SIZE + 1, AsciiPalette.COLD_TEXT)
	_bot_bar.add_child(_subtitle_label)


func _build_script_and_subtitles() -> void:
	var is_femme: bool = GameState.player_gender == "femme"
	var happe: String = "happée" if is_femme else "happé"
	var eloigne: String = "éloignée seule" if is_femme else "éloigné seul"
	var ebranle: String = "ébranlée" if is_femme else "ébranlé"
	var reste_chez_toi: String = "restée chez toi" if is_femme else "resté chez toi"

	_act_headers = PackedStringArray([
		"·  ACTE I  ·  LE REPAS DE NOËL AU HAMEAU  ·",
		"·  ACTE II  ·  19 DÉCEMBRE — LA LANTERNE DE VERRE  ·",
		"·  ACTE III  ·  23 DÉCEMBRE, 23h35 — L'ASCENSION DU COL  ·",
		"·  ACTE IV  ·  23h42 — L'INSTANT FIGÉ  ·",
		"·  ACTE V  ·  L'ERRANCE & LE REFLET  ·",
		"·  ACTE VI  ·  L'AUBE DU 24 DÉCEMBRE  ·" if _ending_type == "dawn" else "·  ACTE VI  ·  LA NUIT DE 23h42  ·"
	])

	var act6_beats: Array[Dictionary]
	if _ending_type == "dawn":
		act6_beats = [
			{
				"start": 0.9,
				"end": 5.0,
				"text": "Tu as posé la lanterne sur le socle et laissé la flamme s'éteindre. L'aube du 24 décembre effleure enfin les crêtes."
			},
			{
				"start": 5.4,
				"end": 9.3,
				"text": "L'horloge reprend sa course : 23h43... puis 06h15. Une à une, les fenêtres du wagon s'illuminent."
			},
			{
				"start": 9.7,
				"end": 13.4,
				"text": "Le train de 06h15 franchit enfin le col. Mais loin au sud, sur d'autres rails, une autre horloge attend encore..."
			}
		]
	else:
		act6_beats = [
			{
				"start": 0.9,
				"end": 5.0,
				"text": "Tu as gardé la flamme vivante. La tempête s'est tue ; sous les étoiles immobiles, la forêt t'accueille à nouveau."
			},
			{
				"start": 5.5,
				"end": 9.5,
				"text": "Dans le halo ambre de ta lanterne, le petit renard roux vient marcher à tes côtés, sans jamais craindre l'hiver."
			},
			{
				"start": 10.0,
				"end": 13.4,
				"text": "Ici, personne ne partira plus. Dans la paix de cette nuit éternelle, tu es enfin %s." % reste_chez_toi
			}
		]

	_act_subtitles = [
		[
			{
				"start": 0.9,
				"end": 5.4,
				"text": "23 décembre, au Hameau. Les rires emplissent le chalet — le dernier repas avant le départ du matin."
			},
			{
				"start": 5.8,
				"end": 10.2,
				"text": "À l'écart près de la vitre givrée, tu restais immobile, %s par la lueur turquoise et ambre qui pulsait sur le Col." % happe
			}
		],
		[
			{
				"start": 0.7,
				"end": 4.6,
				"text": "Quatre nuits plus tôt, tu t'étais %s des fenêtres éclairées, refusant l'idée d'une vallée bientôt vide." % eloigne
			},
			{
				"start": 5.3,
				"end": 9.3,
				"text": "Sous le lac gelé, au fond des galeries de cristal, tu as soulevé l'ancienne lanterne de verre de son socle."
			}
		],
		[
			{
				"start": 0.8,
				"end": 4.9,
				"text": "23 décembre, 23h35. Par le Bois Mort et la pente balayée de vent, tu as gravi le sentier vers les rails du Col."
			},
			{
				"start": 5.3,
				"end": 9.3,
				"text": "Déjà, autour de la flamme ambre, les flocons hésitaient en apesanteur — le temps pliait sous tes pas."
			}
		],
		[
			{
				"start": 0.7,
				"end": 4.2,
				"text": "Sur le quai du Col, l'horloge a glissé de 23h41 à 23h42... puis s'est figée net."
			},
			{
				"start": 4.7,
				"end": 9.3,
				"text": "Une onde d'or et de givre a traversé la vallée ; %s, tu as lâché les pages de ton carnet, oubliant jusqu'à ton propre geste." % ebranle
			}
		],
		[
			{
				"start": 0.6,
				"end": 4.6,
				"text": "Alors tu as erré sur tes propres traces — de la forêt du renard au lac gelé, des cristaux jusqu'au vieux clocher."
			},
			{
				"start": 5.0,
				"end": 8.4,
				"text": "Jusqu'à l'eau claire du sommet, où ton reflet t'a enfin rendu la vérité."
			}
		],
		act6_beats
	]


func _init_particles() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2342011

	_stars.clear()
	var star_codes: PackedInt32Array = PackedInt32Array([46, 46, 42, 43, 39]) # . . * + '
	for _i: int in range(95):
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.6, 1.9),
			"code": star_codes[rng.randi_range(0, star_codes.size() - 1)]
		})

	_flakes.clear()
	var flake_codes: PackedInt32Array = PackedInt32Array([46, 44, 42, 43]) # . , * +
	for _i: int in range(115):
		_flakes.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vy": rng.randf_range(0.06, 0.16),
			"vx": rng.randf_range(-0.02, 0.03),
			"phase": rng.randf() * TAU,
			"layer": rng.randi_range(0, 2),
			"code": flake_codes[rng.randi_range(0, flake_codes.size() - 1)]
		})

	_spores.clear()
	for _i: int in range(38):
		_spores.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.4, 1.2),
			"col_idx": rng.randi_range(0, 2)
		})

	_pages.clear()
	for i: int in range(6):
		_pages.append({
			"dx": rng.randf_range(-16.0, 20.0),
			"dy": rng.randf_range(-9.0, 2.0),
			"phase": float(i) * 1.15 + rng.randf() * 0.6,
			"delay": float(i) * 0.14
		})


# =============================================================================
# 2. BOUCLE TEMPS RÉEL, INPUT DE SKIP & SYNCHRONISATION AUDIO
# =============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if _finished or SceneManager.is_transitioning:
		return
	var any_press: bool = false
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		any_press = true
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		any_press = true
	if any_press:
		_skip_hint_timer = 2.6
		_update_skip_label_text()


func _is_skip_held() -> bool:
	return (
		Input.is_action_pressed("ui_accept")
		or Input.is_action_pressed("interact")
		or Input.is_action_pressed("ui_cancel")
		or Input.is_action_pressed("pause")
		or Input.is_key_pressed(KEY_ENTER)
		or Input.is_key_pressed(KEY_KP_ENTER)
		or Input.is_key_pressed(KEY_ESCAPE)
	)


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if not _finished:
		_update_skip_logic(dt)
		_advance_timeline(dt)
		_trigger_act_cues()

	_canvas.ensure_grid_for_viewport()
	_render_current_act()
	_canvas.present()
	_update_cinema_ui(dt)


func _update_skip_logic(dt: float) -> void:
	if _is_skip_held():
		_skip_hint_timer = 2.4
		_skip_hold_time += dt
		_update_skip_label_text()
		if _skip_hold_time >= SKIP_HOLD_DURATION:
			AudioManager.play_sfx("sfx_ui_confirm", 0.02, -6.0)
			_finish_film()
			return
	else:
		_skip_hold_time = maxf(0.0, _skip_hold_time - dt * 2.5)
		if _skip_hint_timer > 0.0:
			_skip_hint_timer = maxf(0.0, _skip_hint_timer - dt)
			_update_skip_label_text()

	var target_alpha: float = 0.86 if (_skip_hint_timer > 0.0 or _skip_hold_time > 0.01) else 0.0
	_skip_hint_alpha = move_toward(_skip_hint_alpha, target_alpha, dt * 3.2)
	if _skip_label != null:
		_skip_label.modulate.a = _skip_hint_alpha


func _update_skip_label_text() -> void:
	if _skip_label == null:
		return
	var keys_str: String = "[A] / [B]" if InputHelper.is_using_gamepad else "[Entrée] / [Échap]"
	if _skip_hold_time > 0.05:
		var ratio: float = clampf(_skip_hold_time / SKIP_HOLD_DURATION, 0.0, 1.0)
		var filled: int = int(round(ratio * 10.0))
		var bar: String = "=".repeat(filled) + "-".repeat(10 - filled)
		_skip_label.text = "Passer (%s)  [%s]" % [keys_str, bar]
	else:
		_skip_label.text = "Maintenir %s pour passer" % keys_str


func _advance_timeline(dt: float) -> void:
	_act_time += dt
	_global_time += dt
	if _act_time >= ACT_DURATIONS[_act_index]:
		if _act_index < ACT_DURATIONS.size() - 1:
			_act_time -= ACT_DURATIONS[_act_index]
			_act_index += 1
		else:
			_act_time = ACT_DURATIONS[_act_index]
			_finish_film()


func _fire_cue_once(cue_id: String) -> bool:
	if _fired_cues.has(cue_id):
		return false
	_fired_cues[cue_id] = true
	return true


func _trigger_act_cues() -> void:
	match _act_index:
		1:
			if _act_time >= 7.2 and _fire_cue_once("act2_lantern_lift"):
				AudioManager.play_sfx("sfx_crystal_amber", 0.02, -5.0)
		3:
			if _act_time >= 3.2 and _fire_cue_once("act4_clock_2342"):
				AudioManager.play_sfx("sfx_clock_tick", 0.0, -1.5)
			if _act_time >= 3.5 and _fire_cue_once("act4_shockwave"):
				AudioManager.play_sfx("sfx_echo_whisper", 0.02, -4.5)
				InputHelper.rumble_pulse()
		4:
			if _act_time >= 4.2 and _fire_cue_once("act5_bell_echo"):
				AudioManager.play_sfx("sfx_chime_medium", 0.02, -8.5)
		5:
			if _ending_type == "dawn":
				if _act_time >= 4.2 and _fire_cue_once("act6_clock_2343"):
					AudioManager.play_sfx("sfx_clock_tick", 0.0, -1.5)
				if _act_time >= 6.2 and _fire_cue_once("act6_clock_0615"):
					AudioManager.play_sfx("sfx_passage_unlock", 0.02, -4.0)
			else:
				if _act_time >= 3.4 and _fire_cue_once("act6_fox_join"):
					AudioManager.play_sfx("sfx_fox_yap", 0.04, -8.5)


func _update_cinema_ui(_dt: float) -> void:
	if _act_fade_rect == null or _subtitle_label == null or _act_header_label == null:
		return

	var dur: float = ACT_DURATIONS[_act_index]
	var fade_alpha: float = 0.0
	if _act_time < FADE_EDGE_DURATION:
		fade_alpha = 1.0 - clampf(_act_time / FADE_EDGE_DURATION, 0.0, 1.0)
	elif _act_time > dur - FADE_EDGE_DURATION:
		fade_alpha = clampf((_act_time - (dur - FADE_EDGE_DURATION)) / FADE_EDGE_DURATION, 0.0, 1.0)
	_act_fade_rect.color.a = fade_alpha * fade_alpha * (3.0 - 2.0 * fade_alpha)

	# En-tête d'acte très sobre dans la bande lettrebox supérieure
	_act_header_label.text = _act_headers[_act_index] if _act_index < _act_headers.size() else ""
	var hdr_alpha: float = 0.0
	if _act_time >= 0.4 and _act_time <= 4.4:
		var in_a: float = clampf((_act_time - 0.4) / 0.65, 0.0, 1.0)
		var out_a: float = clampf((4.4 - _act_time) / 0.85, 0.0, 1.0)
		hdr_alpha = minf(in_a, out_a) * 0.82
	_act_header_label.modulate.a = hdr_alpha

	# Sous-titre actif dans la bande lettrebox inférieure avec fondu doux
	var sub_txt: String = ""
	var sub_alpha: float = 0.0
	if _act_index < _act_subtitles.size():
		for beat: Variant in _act_subtitles[_act_index] as Array:
			var bd: Dictionary = beat as Dictionary
			var s_t: float = float(bd["start"])
			var e_t: float = float(bd["end"])
			if _act_time >= s_t and _act_time <= e_t:
				sub_txt = str(bd["text"])
				var a_in: float = clampf((_act_time - s_t) / 0.48, 0.0, 1.0)
				var a_out: float = clampf((e_t - _act_time) / 0.48, 0.0, 1.0)
				sub_alpha = minf(a_in, a_out)
				break
	_subtitle_label.text = sub_txt
	_subtitle_label.modulate.a = sub_alpha


func _finish_film() -> void:
	if _finished:
		return
	_finished = true
	GameState.is_cinematic_active = false
	var target: String = _return_scene if ResourceLoader.exists(_return_scene) else "res://scenes/EndingCredits.tscn"
	var target_zone: String = "menu" if target.ends_with("MainMenu.tscn") else ""
	# Réinitialise le retour par défaut pour les lancements suivants
	GameState.ending_film_return_scene = "res://scenes/EndingCredits.tscn"
	SceneManager.transition_to(target, target_zone, null, 0.80)


# =============================================================================
# 3. DISPATCHER DE RENDU DES 6 ACTES PURE-ASCII TRUECOLOR
# =============================================================================
func _get_visible_band() -> Vector2i:
	var top_r: int = clampi(int(ceil(TOP_BAR_HEIGHT / _canvas.cell_h)), 2, maxi(3, _canvas.rows / 4))
	var bot_r: int = clampi(_canvas.rows - int(ceil(BOT_BAR_HEIGHT / _canvas.cell_h)) - 1, top_r + 14, _canvas.rows - 2)
	return Vector2i(top_r, bot_r)


func _render_current_act() -> void:
	_canvas.clear()
	_canvas.subpixel_offset = Vector2.ZERO
	var band: Vector2i = _get_visible_band()
	var top_r: int = band.x
	var bot_r: int = band.y

	match _act_index:
		0:
			_render_act1_christmas_meal(top_r, bot_r, _act_time)
		1:
			_render_act2_departure_and_lantern(top_r, bot_r, _act_time)
		2:
			_render_act3_col_ascent(top_r, bot_r, _act_time)
		3:
			_render_act4_2342_freeze(top_r, bot_r, _act_time)
		4:
			_render_act5_wandering_and_reflection(top_r, bot_r, _act_time)
		_:
			if _ending_type == "dawn":
				_render_act6_dawn(top_r, bot_r, _act_time)
			else:
				_render_act6_eternal_night(top_r, bot_r, _act_time)


# -----------------------------------------------------------------------------
# ACTE I — LE REPAS DE NOËL AU HAMEAU (~11s)
# Chalet chaleureux : table dressée avec bougies ambre, sapin de Noël illuminé,
# cheminée crépitante, 4-5 silhouettes réunies. Sur le côté, près de la fenêtre
# givrée, le Veilleur regarde la lueur turquoise/ambre pulsant sur les montagnes.
# -----------------------------------------------------------------------------
func _render_act1_christmas_meal(top_r: int, bot_r: int, t: float) -> void:
	_canvas.bg_color = Color(0.052, 0.028, 0.016, 1.0) # Chaleur bois de chalet #0d0704
	var c: int = _canvas.cols
	var cx: int = c / 2
	var floor_y: int = bot_r - 3
	var wall_top: int = top_r + 1
	var wall_bot: int = floor_y - 2

	var wood_dark: Color = Color(0.24, 0.14, 0.08, 1.0)
	var wood_mid: Color = Color(0.38, 0.23, 0.13, 1.0)
	var plank_col: Color = Color(0.22, 0.13, 0.08, 1.0)
	var warm_amber: Color = Color(1.24, 0.84, 0.34, 1.0)

	# 1. Charpente, boiseries horizontales & plancher du chalet
	var room_l: int = maxi(4, cx - 64)
	var room_r: int = mini(c - 5, cx + 64)
	for x: int in range(room_l, room_r + 1):
		_put_ascii(x, wall_top, "=", wood_mid)
		_put_ascii(x, wall_bot, "_", wood_mid)
		if ((x - room_l) % 16) == 0:
			for y: int in range(wall_top + 1, wall_bot):
				_put_ascii(x, y, "|", wood_dark)
	for y: int in range(wall_top + 2, wall_bot, 4):
		for x: int in range(room_l + 1, room_r, 3):
			_put_ascii(x, y, "-", wood_dark * 0.72)
	for y: int in range(wall_bot + 1, bot_r):
		for x: int in range(room_l, room_r + 1):
			if ((x + y * 5) % 9) == 0:
				_put_ascii(x, y, "_", plank_col)
			elif ((x + y * 3) % 17) == 0:
				_put_ascii(x, y, ".", plank_col * 0.85)

	# 2. Cheminée crépitante à gauche
	var fp_x: int = room_l + 6
	var fp_base: int = wall_bot
	var stone_col: Color = Color(0.36, 0.29, 0.24, 1.0)
	var fp_art: PackedStringArray = PackedStringArray([
		"  .-----------.  ",
		"  |===========|  ",
		"  |  .-----.  |  ",
		"  | /       \\ |  ",
		"  | |       | |  ",
		"  | |       | |  ",
		" /__|_______|__\\ "
	])
	for ry: int in range(fp_art.size()):
		var line: String = fp_art[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch != " ":
				_put_ascii(fp_x + rx, fp_base - fp_art.size() + 1 + ry, ch, stone_col)
	# Flammes animées & braises dans l'âtre
	var fire_flick: float = 0.86 + 0.14 * sin(t * 9.5) + 0.08 * cos(t * 14.3)
	var fire_glyphs: Array[String] = ["^", "*", "~", ")", "("]
	for fx_off: int in range(6, 11):
		var g_idx: int = int(floor(t * 7.0 + float(fx_off) * 1.7)) % fire_glyphs.size()
		var fl_col: Color = Color(1.38, 0.62, 0.18, 1.0) * fire_flick if (fx_off % 2 == 0) else Color(1.52, 0.96, 0.34, 1.0) * fire_flick
		_put_ascii(fp_x + fx_off, fp_base - 1, fire_glyphs[g_idx], fl_col)
		if fx_off >= 7 and fx_off <= 9:
			var g2: int = int(floor(t * 9.0 + float(fx_off) * 2.3)) % fire_glyphs.size()
			_put_ascii(fp_x + fx_off, fp_base - 2, fire_glyphs[g2], Color(1.48, 0.92, 0.28, 1.0) * fire_flick)
	# Petites étincelles qui montent
	for sp_i: int in range(3):
		var sp_phase: float = fmod(t * 1.4 + float(sp_i) * 0.37, 1.0)
		var sp_x: int = fp_x + 7 + int(round(sin(t * 3.0 + float(sp_i) * 2.0) * 1.5))
		var sp_y: int = fp_base - 2 - int(round(sp_phase * 2.5))
		_put_ascii(sp_x, sp_y, "." if sp_phase > 0.5 else "'", warm_amber * (1.0 - sp_phase * 0.7))

	# 3. Sapin de Noël décoré (entre la cheminée et la table)
	var tree_x: int = room_l + 29
	var tree_base: int = wall_bot + 1
	var tree_lines: PackedStringArray = PackedStringArray([
		"      *      ",
		"     /^\\     ",
		"    /o *\\    ",
		"   /* ^ o\\   ",
		"  /o * + *\\  ",
		" /* o ^ * o\\ ",
		"/o * o + * o\\",
		"     |||     ",
		"    [___]    "
	])
	var pine_col: Color = Color(0.14, 0.44, 0.26, 1.0)
	var trunk_col: Color = Color(0.46, 0.28, 0.16, 1.0)
	for ry: int in range(tree_lines.size()):
		var line: String = tree_lines[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var px: int = tree_x - 6 + rx
			var py: int = tree_base - tree_lines.size() + 1 + ry
			if ry == 0:
				var star_p: float = 0.85 + 0.35 * sin(t * 3.8)
				_put_ascii(px, py, "*", Color(1.50, 1.18, 0.42, 1.0) * star_p)
			elif ch == "o" or ch == "+" or ch == "*":
				var tw: float = 0.55 + 0.55 * sin(t * 2.9 + float(rx * 2 + ry * 3))
				var bulb_col: Color
				if (rx + ry) % 3 == 0:
					bulb_col = Color(1.38, 0.88, 0.28, 1.0) * tw
				elif (rx + ry) % 3 == 1:
					bulb_col = Color(1.26, 0.36, 0.30, 1.0) * tw
				else:
					bulb_col = Color(0.50, 1.15, 0.72, 1.0) * tw
				_put_ascii(px, py, ch, bulb_col)
			elif ry >= 7:
				_put_ascii(px, py, ch, trunk_col)
			else:
				_put_ascii(px, py, ch, pine_col)

	# 4. Grande table de Noël dressée au centre avec 5 silhouettes réunies & bougies ambre
	var tbl_cx: int = cx - 4
	var tbl_y: int = floor_y - 3
	var guest_col_a: Color = Color(0.76, 0.62, 0.48, 1.0)
	var guest_col_b: Color = Color(0.84, 0.66, 0.50, 1.0)
	var guest_offsets: PackedInt32Array = PackedInt32Array([-15, -7, 0, 8, 15])
	for gi: int in range(guest_offsets.size()):
		var gx: int = tbl_cx + guest_offsets[gi]
		var bob: int = 1 if sin(t * 1.6 + float(gi) * 1.4) > 0.75 else 0
		var gcol: Color = guest_col_a if (gi % 2 == 0) else guest_col_b
		_put_text(gx - 1, tbl_y - 5 + bob, "(o)", gcol)
		_put_text(gx - 2, tbl_y - 4 + bob, "/===\\", gcol * 0.88)
		_put_text(gx - 2, tbl_y - 3, "|:::|", gcol * 0.76)

	# Nappe, bougies ambre vacillantes & bols sur la table
	var table_w: int = 40
	var tx0: int = tbl_cx - table_w / 2
	var cloth_col: Color = Color(0.86, 0.76, 0.62, 1.0)
	var candle_wax: Color = Color(0.95, 0.88, 0.72, 1.0)
	var candle_offsets: PackedInt32Array = PackedInt32Array([-11, -1, 10])
	for ci: int in range(candle_offsets.size()):
		var kx: int = tbl_cx + candle_offsets[ci]
		var fl_k: float = 0.85 + 0.25 * sin(t * 8.4 + float(ci) * 2.1)
		_put_ascii(kx, tbl_y - 2, "^" if (int(floor(t * 6.0 + float(ci))) % 2 == 0) else "*", Color(1.52, 1.05, 0.34, 1.0) * fl_k)
		_put_ascii(kx, tbl_y - 1, "|", candle_wax)
	for dx: int in range(table_w):
		var tx: int = tx0 + dx
		if dx == 0:
			_put_ascii(tx, tbl_y, ".", cloth_col)
		elif dx == table_w - 1:
			_put_ascii(tx, tbl_y, ".", cloth_col)
		elif dx % 7 == 3:
			_put_ascii(tx, tbl_y, "u", Color(0.92, 0.72, 0.44, 1.0)) # bol chaud
		else:
			_put_ascii(tx, tbl_y, "=", cloth_col)
		_put_ascii(tx, tbl_y + 1, "-", wood_mid)
	for leg_x: int in [tx0 + 3, tx0 + table_w - 4]:
		_put_ascii(leg_x, tbl_y + 2, "|", wood_mid)
		_put_ascii(leg_x, tbl_y + 3, "|", wood_mid)

	# 5. Grande fenêtre givrée sur le côté droit donnant sur les montagnes du Col + LUEUR TURQUOISE/AMBRE
	var win_x0: int = room_r - 24
	var win_y0: int = wall_top + 2
	var win_w: int = 20
	var win_h: int = mini(11, maxi(8, wall_bot - wall_top - 4))
	var frame_col: Color = Color(0.46, 0.32, 0.20, 1.0)
	var frost_col: Color = Color(0.54, 0.70, 0.88, 1.0)
	var peak_col: Color = Color(0.24, 0.34, 0.52, 1.0)
	var col_pulse: float = 0.55 + 0.45 * sin(t * 1.9)
	var col_glow: Color = Color(0.20, 0.94, 0.86, 1.0).lerp(Color(1.42, 0.88, 0.30, 1.0), 0.5 + 0.5 * sin(t * 1.15))

	for wy: int in range(win_h):
		for wx: int in range(win_w):
			var px: int = win_x0 + wx
			var py: int = win_y0 + wy
			if wy == 0 or wy == win_h - 1:
				_put_ascii(px, py, "+" if (wx == 0 or wx == win_w - 1) else "-", frame_col)
			elif wx == 0 or wx == win_w - 1:
				_put_ascii(px, py, "|", frame_col)
			else:
				_canvas.clear_cell(px, py)
				# Montagnes du Col à travers la vitre
				var peak_h: int = 2 + int(round(absf(sin(float(wx) * 0.35 + 0.4)) * 3.0))
				if wy >= win_h - 1 - peak_h:
					if wy == win_h - 1 - peak_h:
						_put_ascii(px, py, "^" if (wx == 10) else ("/" if wx < 10 else "\\"), peak_col)
					elif (wx + wy) % 3 == 0:
						_put_ascii(px, py, ":", peak_col * 0.72)
				# Lueur turquoise/ambre pulsant au sommet du Col (wx ~ 10, wy ~ win_h - 5)
				var dx_g: float = float(wx - 10)
				var dy_g: float = float(wy - (win_h - 5))
				var d2: float = dx_g * dx_g * 0.45 + dy_g * dy_g
				if d2 < 1.2:
					_put_ascii(px, py, "*", col_glow * (0.95 + 0.45 * col_pulse))
				elif d2 < 6.0 and ((wx + wy) % 2 == 0):
					_put_ascii(px, py, "~" if d2 < 3.0 else ".", col_glow * (0.48 + 0.36 * col_pulse))
				# Givre sur les coins de la vitre
				if (wx <= 2 or wx >= win_w - 3) and (wy <= 2 or wy >= win_h - 3):
					_put_ascii(px, py, "*", frost_col * 0.70)
	# Croisillon central de la fenêtre
	for wy: int in range(1, win_h - 1):
		_put_ascii(win_x0 + win_w / 2, win_y0 + wy, "|", frame_col * 0.85)

	# 6. Silhouette du protagoniste en retrait près de la fenêtre givrée, tournée vers le Col
	var hero_x: int = win_x0 - 8
	var hero_y: int = floor_y + 1
	_draw_walker_at(hero_x, hero_y, true, false, 0, false, col_glow, 0.16 * col_pulse)


# -----------------------------------------------------------------------------
# ACTE II — DÉPART & VOL DE LA LANTERNE, 19 DÉC. (~10s)
# 0..5s : Extérieur nuit devant la fenêtre éclairée du chalet, la silhouette
#         s'éloigne seule dans la neige.
# 5..10s : Galeries de cristal, la silhouette soulève l'ancienne lanterne de verre.
# -----------------------------------------------------------------------------
func _render_act2_departure_and_lantern(top_r: int, bot_r: int, t: float) -> void:
	var c: int = _canvas.cols
	var cx: int = c / 2
	var split_t: float = 5.0

	if t < split_t:
		# PARTIE A : Extérieur nuit devant le chalet éclairé
		var lt: float = t / split_t
		_canvas.bg_color = Color(0.020, 0.035, 0.086, 1.0)
		var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.44))
		_draw_stars_and_moon(top_r, sky_bot, _global_time, 0.0, true, false)
		_draw_snowy_ground(sky_bot, bot_r, 0.0, 0.0)

		# Chalet lumineux à gauche
		var chalet_x: int = maxi(8, cx - 42)
		var chalet_y: int = sky_bot + 5
		_draw_chalet(chalet_x, chalet_y, true, _global_time)
		# Quelques sapins calmes au loin
		_draw_pine(chalet_x - 8, sky_bot + 2, 7, Color(0.06, 0.16, 0.15, 1.0), Color(0.11, 0.25, 0.22, 1.0), Color(0.55, 0.66, 0.80, 1.0))
		_draw_pine(cx + 34, sky_bot + 3, 9, Color(0.06, 0.16, 0.15, 1.0), Color(0.11, 0.25, 0.22, 1.0), Color(0.55, 0.66, 0.80, 1.0))

		# Empreintes dans la neige derrière la silhouette qui s'éloigne seule vers la droite
		var walk_x0: float = float(chalet_x + 26)
		var walk_x1: float = float(mini(c - 16, cx + 38))
		var hero_x: int = int(round(lerpf(walk_x0, walk_x1, lt)))
		var hero_y: int = bot_r - 3
		for fx: int in range(int(walk_x0), hero_x - 3, 4):
			_put_ascii(fx, hero_y, "o" if (fx % 8 == 0) else ".", Color(0.32, 0.44, 0.62, 1.0))

		var frame_idx: int = int(floor(t * 6.5)) % 6
		_draw_walker_at(hero_x, hero_y, true, true, frame_idx, false, Color.WHITE, 0.0)
		_draw_snow_flakes(top_r, bot_r, _global_time, 0.65, Vector2(-999.0, -999.0), 0.0, 1.0)
	else:
		# PARTIE B : Galeries de Cristal & vol de la lanterne de verre sur son socle
		var lt: float = clampf((t - split_t) / 5.0, 0.0, 1.0)
		_canvas.bg_color = Color(0.012, 0.024, 0.048, 1.0) # #03060c
		var vault_bot: int = top_r + int(round(float(bot_r - top_r) * 0.34))
		var floor_y: int = bot_r - 3

		# Voûte rocheuse et stalactites
		var rock_lo: Color = Color(0.06, 0.09, 0.16, 1.0)
		var rock_hi: Color = Color(0.13, 0.19, 0.30, 1.0)
		var turq: Color = Color(0.18, 0.90, 0.84, 1.0)
		var emld: Color = Color(0.20, 0.83, 0.60, 1.0)
		var ambr: Color = Color(1.36, 0.92, 0.34, 1.0)

		for x: int in range(c):
			var st_len: int = 2 + int(round(absf(sin(float(x) * 0.18)) * 3.0 + absf(cos(float(x) * 0.43)) * 2.0))
			for y: int in range(top_r, mini(vault_bot, top_r + st_len)):
				var is_tip: bool = (y == top_r + st_len - 1)
				_put_ascii(x, y, "v" if is_tip else ("#" if (x + y) % 2 == 0 else "M"), rock_hi if is_tip else rock_lo)

		# Sol pierre humide calme
		for y: int in range(vault_bot + 2, bot_r):
			for x: int in range(c):
				var h: int = ((x * 9187) ^ (y * 3571)) & 31
				if h == 0:
					_put_ascii(x, y, ".", Color(0.09, 0.15, 0.24, 1.0))
				elif h == 1 and y > floor_y - 2:
					_put_ascii(x, y, "_", Color(0.12, 0.20, 0.32, 1.0))

		# Clusters de cristaux bioluminescents gauche & droite
		for cl_x: int in [cx - 42, cx - 26, cx + 28, cx + 44]:
			var p: float = 0.72 + 0.28 * sin(t * 2.2 + float(cl_x) * 0.3)
			var cc: Color = (turq if cl_x < cx else emld) * p
			_put_text(cl_x - 2, floor_y - 4, "  /\\ ", cc)
			_put_text(cl_x - 2, floor_y - 3, " /||\\", cc)
			_put_text(cl_x - 2, floor_y - 2, "/||||\\", cc * 0.85)
			_put_text(cl_x - 2, floor_y - 1, "\\====/", cc * 0.70)

		# Socle ancien au centre-droit
		var ped_x: int = cx + 10
		var ped_y: int = floor_y
		var stone_col: Color = Color(0.32, 0.40, 0.54, 1.0)
		var ped_lines: PackedStringArray = PackedStringArray([
			" .-----. ",
			" |  :  | ",
			" | [ ] | ",
			"/_______\\"
		])
		for ry: int in range(ped_lines.size()):
			_put_text(ped_x - 4, ped_y - 3 + ry, ped_lines[ry], stone_col)

		# Protagoniste s'approche du socle et soulève la lanterne à lt >= 0.44
		var lifted: bool = lt >= 0.44
		var approach_t: float = clampf(lt / 0.42, 0.0, 1.0)
		var hero_x: int = int(round(lerpf(float(cx - 26), float(ped_x - 9), approach_t)))
		var is_walking: bool = approach_t < 0.98
		var frame_idx: int = int(floor(t * 6.0)) % 6

		if not lifted:
			# Lanterne de verre posée sur le socle, pulsant doucement
			var lp: float = 0.85 + 0.25 * sin(t * 3.4)
			_put_text(ped_x - 2, ped_y - 6, " .^. ", turq * lp)
			_put_text(ped_x - 2, ped_y - 5, " |*| ", ambr * lp)
			_put_text(ped_x - 2, ped_y - 4, " `-' ", turq * lp)
		else:
			# Halo doré qui s'éveille autour de la lanterne soulevée
			var lift_p: float = clampf((lt - 0.44) / 0.35, 0.0, 1.0)
			for ang_i: int in range(8):
				var ang: float = float(ang_i) * TAU / 8.0 + t * 0.8
				var rx: int = hero_x + 5 + int(round(cos(ang) * (3.5 + lift_p * 3.0)))
				var ry: int = ped_y - 7 + int(round(sin(ang) * (1.8 + lift_p * 1.4)))
				_put_ascii(rx, ry, "." if (ang_i % 2 == 0) else "*", ambr * (0.75 * lift_p))

		_draw_walker_at(hero_x, ped_y, true, is_walking, frame_idx, lifted, ambr if lifted else turq, 0.20)

		# Spores lumineuses flottantes
		for sp: Dictionary in _spores:
			var sx: int = int(floor(float(sp["x"]) * float(c)))
			var sy: int = vault_bot + 1 + int(floor(wrapf(float(sp["y"]) - t * 0.025 * float(sp["speed"]), 0.0, 1.0) * float(maxi(4, floor_y - vault_bot - 2))))
			var glow: float = 0.45 + 0.55 * sin(t * 2.1 + float(sp["phase"]))
			var col_i: int = int(sp["col_idx"])
			var scol: Color = (turq if col_i == 0 else (emld if col_i == 1 else ambr)) * glow
			_put_ascii(sx, sy, "." if glow < 0.72 else "*", scol)

	# Doux fondu noir interne au changement de plan (t ~ 5.0s)
	var mid_dist: float = absf(t - split_t)
	if mid_dist < 0.42:
		var dim: float = mid_dist / 0.42
		_dim_entire_grid(dim * dim)


# -----------------------------------------------------------------------------
# ACTE III — L'ASCENSION DU COL, 23 DÉC. 23h35 (~10s)
# Bois Mort / pente enneigée balayée par le vent. La silhouette gravit le sentier
# avec la lanterne ambre ; autour d'elle, les flocons ralentissent en apesanteur.
# -----------------------------------------------------------------------------
func _render_act3_col_ascent(top_r: int, bot_r: int, t: float) -> void:
	_canvas.bg_color = Color(0.032, 0.028, 0.076, 1.0) # Bois Mort -> Col violet/ardoise
	var c: int = _canvas.cols
	var lt: float = clampf(t / ACT_DURATIONS[2], 0.0, 1.0)
	var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.36))

	_draw_stars_and_moon(top_r, sky_bot, _global_time, 0.0, true, false)

	# Pente enneigée montante (bas-gauche -> haut-droit)
	var slope_l: float = float(bot_r - 2)
	var slope_r: float = float(sky_bot + 5)
	var snow_lo: Color = Color(0.14, 0.17, 0.26, 1.0)
	var snow_hi: Color = Color(0.28, 0.33, 0.46, 1.0)
	var path_col: Color = Color(0.20, 0.24, 0.36, 1.0)

	for x: int in range(c):
		var u: float = float(x) / float(maxi(1, c - 1))
		var surf_y: int = int(round(lerpf(slope_l, slope_r, u) + sin(float(x) * 0.09) * 0.8))
		_put_ascii(x, surf_y, "/" if (x % 3 == 0) else "-", snow_hi)
		for y: int in range(surf_y + 1, bot_r + 1):
			var h: int = ((x * 131071) ^ (y * 19349663)) & 31
			if y == surf_y + 1 and (x % 2 == 0):
				_put_ascii(x, y, ".", path_col)
			elif h < 4:
				_put_ascii(x, y, "." if h < 3 else ",", snow_lo)

	# Bouleaux nus du Bois Mort le long de la pente
	var birch_col: Color = Color(0.74, 0.77, 0.86, 1.0)
	var bark_col: Color = Color(0.42, 0.44, 0.54, 1.0)
	for frac: float in [0.10, 0.24, 0.42, 0.62, 0.78, 0.90]:
		var bx: int = int(round(frac * float(c)))
		var by: int = int(round(lerpf(slope_l, slope_r, frac)))
		_draw_birch(bx, by, 7 + (bx % 3), birch_col, bark_col)

	# Position du protagoniste qui gravit la pente avec sa lanterne ambre
	var hero_u: float = lerpf(0.14, 0.80, lt)
	var hero_x: int = int(round(hero_u * float(c)))
	var hero_y: int = int(round(lerpf(slope_l, slope_r, hero_u)))
	var frame_idx: int = int(floor(t * 5.8)) % 6

	# Teinte ambre douce de la lanterne sur la neige sous ses pas
	var lantern_cx: float = float(hero_x + 5)
	var lantern_cy: float = float(hero_y - 7)
	var amber_col: Color = Color(1.24, 0.82, 0.34, 1.0)
	for gy: int in range(maxi(top_r, hero_y - 10), mini(bot_r + 1, hero_y + 5)):
		for gx: int in range(maxi(0, hero_x - 18), mini(c, hero_x + 24)):
			var idx: int = gy * c + gx
			if _canvas.chars[idx] == 32:
				continue
			var dx_n: float = (float(gx) - lantern_cx) / 18.0
			var dy_n: float = (float(gy) - float(hero_y - 2)) / 7.5
			var d2: float = dx_n * dx_n + dy_n * dy_n
			if d2 < 1.8:
				var g_amt: float = exp(-d2 * 1.5) * 0.72
				_canvas.fg[idx] = _canvas.fg[idx].lerp(amber_col, g_amt)

	# Protagoniste en marche avec lanterne allumée
	_draw_walker_at(hero_x, hero_y, true, true, frame_idx, true, amber_col, 0.10)

	# Rafales obliques de vent + flocons qui ralentissent en APESANTEUR dans le halo de la lanterne !
	var gust_col: Color = Color(0.46, 0.52, 0.68, 1.0)
	for gi: int in range(6):
		var gx: int = int(posmod(float(gi * 29) - t * 34.0, float(c)))
		var gy: int = top_r + 3 + (gi * 4) % maxi(5, bot_r - top_r - 6)
		_put_text(gx, gy, "--~", gust_col * 0.65)
	_draw_snow_flakes(top_r, bot_r, _global_time, 2.55, Vector2(lantern_cx, lantern_cy), 16.0, 0.16)


# -----------------------------------------------------------------------------
# ACTE IV — 23h42 : L'INSTANT FIGÉ (~10s)
# Quai de la Gare du Col face à la grande horloge : 23:41 -> 23:42 (bloqué net),
# onde dorée/glacée traversant l'écran, silhouette titubant & lâchant ses pages.
# -----------------------------------------------------------------------------
func _render_act4_2342_freeze(top_r: int, bot_r: int, t: float) -> void:
	_canvas.bg_color = Color(0.024, 0.039, 0.086, 1.0)
	var c: int = _canvas.cols
	var cx: int = c / 2
	var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.42))
	var platform_y: int = bot_r - 3

	var freeze_t: float = 3.2
	var is_frozen: bool = t >= freeze_t
	var since_freeze: float = maxf(0.0, t - freeze_t)

	_draw_stars_and_moon(top_r, sky_bot, minf(_global_time, freeze_t), 0.0, false, false)
	_draw_alpine_peaks(sky_bot, Color(0.22, 0.30, 0.46, 1.0), Color(0.15, 0.22, 0.35, 1.0), 0.0)
	_draw_snowy_ground(sky_bot, bot_r, 0.0, 0.0)

	# Quai & rails ferrés droits
	for x: int in range(c):
		_put_ascii(x, platform_y - 2, "=", Color(0.30, 0.36, 0.48, 1.0))
		_put_ascii(x, platform_y + 1, "=", Color(0.24, 0.30, 0.42, 1.0))
		if x % 4 == 0:
			_put_ascii(x, platform_y, "|", Color(0.20, 0.24, 0.34, 1.0))

	# Grande Gare du Col + Horloge monumentale (23:41 -> 23:42 !)
	var clock_str: String = "23:42" if is_frozen else "23:41"
	_draw_station_and_clock(cx + 8, platform_y - 2, clock_str, 0.0, false)

	# Protagoniste sur le quai : titube en arrière sous le choc de l'amnésie
	var stagger_offset: float = 0.0
	if is_frozen:
		var st_p: float = clampf(since_freeze / 1.4, 0.0, 1.0)
		stagger_offset = -sin(st_p * PI * 0.5) * 7.0
	var hero_x: int = int(round(float(cx - 20) + stagger_offset))
	var hero_frame: int = 3 if (is_frozen and since_freeze < 1.2) else 0
	var hero_moving: bool = is_frozen and since_freeze < 1.2
	_draw_walker_at(hero_x, platform_y, true, hero_moving, hero_frame, true, Color(1.36, 0.94, 0.38, 1.0), 0.18 if is_frozen else 0.05)

	# Pages de carnet lâchées qui virevoltent puis se figent dans l'air
	if is_frozen:
		var page_col: Color = Color(0.92, 0.90, 0.82, 1.0)
		for p: Dictionary in _pages:
			var pt: float = maxf(0.0, since_freeze - float(p["delay"]))
			if pt <= 0.0:
				continue
			# Envol rapide puis ralentissement figé
			var ease_p: float = 1.0 - exp(-pt * 0.85)
			var px: int = hero_x + 4 + int(round(float(p["dx"]) * ease_p + sin(float(p["phase"]) + pt * 1.4) * 1.4))
			var py: int = platform_y - 5 + int(round(float(p["dy"]) * ease_p + cos(float(p["phase"]) + pt * 1.1) * 0.8))
			var glyph: String = "[_]" if (int(floor(float(p["phase"]) * 2.0)) % 2 == 0) else "/_/"
			_put_text(px, py, glyph, page_col)

	# Flocons : tombent avant 23:42, puis FIGÉS NET dans l'air après le choc !
	var flake_time: float = _global_time if not is_frozen else (_global_time - since_freeze)
	_draw_snow_flakes(top_r, bot_r, flake_time, 1.2, Vector2(-999.0, -999.0), 0.0, 1.0)

	# Onde dorée / glacée qui traverse tout l'écran au passage à 23:42
	if is_frozen and since_freeze < 4.2:
		var wave_r: float = since_freeze * 36.0
		var fade_w: float = clampf(1.0 - since_freeze / 4.2, 0.0, 1.0)
		var ring_gold: Color = Color(1.48, 1.08, 0.42, 1.0) * fade_w
		var ring_ice: Color = Color(0.62, 0.92, 1.28, 1.0) * fade_w
		var origin_x: float = float(cx + 8)
		var origin_y: float = float(platform_y - 8)
		for gy: int in range(top_r, bot_r + 1):
			for gx: int in range(c):
				var dx_w: float = (float(gx) - origin_x) * 0.52
				var dy_w: float = float(gy) - origin_y
				var dist: float = sqrt(dx_w * dx_w + dy_w * dy_w)
				var delta_r: float = absf(dist - wave_r)
				if delta_r < 1.35:
					_put_ascii(gx, gy, "*" if delta_r < 0.55 else "o", ring_gold)
				elif delta_r < 2.65 and ((gx + gy) % 2 == 0):
					_put_ascii(gx, gy, "~" if delta_r < 2.0 else ".", ring_ice)


# -----------------------------------------------------------------------------
# ACTE V — L'ERRANCE & LE REFLET (~9s)
# Court montage en 3 temps (3s chacun) :
#   0..3s : Forêt de Givre + Renard
#   3..6s : Lac Miroir -> Vieux Clocher
#   6..9s : Bassin d'eau claire du sommet avec reflet net
# -----------------------------------------------------------------------------
func _render_act5_wandering_and_reflection(top_r: int, bot_r: int, t: float) -> void:
	var c: int = _canvas.cols
	var cx: int = c / 2
	var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.40))
	var floor_y: int = bot_r - 3

	if t < 3.0:
		# Plan 1 : Forêt de Givre + Renard roux
		var u: float = clampf(t / 3.0, 0.0, 1.0)
		_canvas.bg_color = Color(0.020, 0.035, 0.086, 1.0)
		_draw_stars_and_moon(top_r, sky_bot, _global_time, 0.0, true, false)
		_draw_snowy_ground(sky_bot, bot_r, 0.0, 0.0)
		for px_off: int in [-46, -24, 6, 32, 50]:
			_draw_pine(cx + px_off, sky_bot + 3 + (absi(px_off) % 3), 8, Color(0.055, 0.155, 0.145, 1.0), Color(0.105, 0.245, 0.215, 1.0), Color(0.52, 0.64, 0.78, 1.0))

		var hero_x: int = int(round(lerpf(float(cx - 28), float(cx - 2), u)))
		var fox_x: int = int(round(lerpf(float(cx + 8), float(cx + 30), u)))
		for fx: int in range(cx - 34, hero_x - 2, 4):
			_put_ascii(fx, floor_y, ".", Color(0.34, 0.46, 0.64, 1.0))
		_draw_walker_at(hero_x, floor_y, true, true, int(floor(t * 6.0)) % 6, true, Color(1.20, 0.80, 0.34, 1.0), 0.10)
		_draw_fox_at(fox_x, floor_y, true, "hop", int(floor(t * 7.0)) % 4)
		_draw_snow_flakes(top_r, bot_r, _global_time, 0.75, Vector2(float(hero_x + 5), float(floor_y - 7)), 14.0, 0.35)
	elif t < 6.0:
		# Plan 2 : Lac Miroir (gauche) -> Vieux Clocher (droite)
		var lt: float = t - 3.0
		var u: float = clampf(lt / 3.0, 0.0, 1.0)
		_canvas.bg_color = Color(0.016, 0.031, 0.067, 1.0).lerp(Color(0.035, 0.027, 0.078, 1.0), u)
		_draw_stars_and_moon(top_r, sky_bot, _global_time, 0.0, true, true)

		# Glace sombre du lac à gauche + neige du Bois Mort à droite
		for y: int in range(sky_bot, bot_r + 1):
			for x: int in range(c):
				var h: int = ((x * 73856093) ^ (y * 19349663)) & 31
				if x < cx + 4:
					if h == 0:
						_put_ascii(x, y, "-", Color(0.10, 0.22, 0.36, 1.0))
					elif h == 1 and y == sky_bot + 3:
						_put_ascii(x, y, "~", Color(0.16, 0.34, 0.48, 1.0))
				else:
					if h < 3:
						_put_ascii(x, y, "." if h < 2 else ",", Color(0.18, 0.20, 0.30, 1.0))

		# Brasero allumé sur la rive du lac (gauche)
		var br_x: int = cx - 30
		var br_y: int = floor_y - 2
		_put_text(br_x - 2, br_y - 2, "  ^  ", Color(1.42, 0.96, 0.36, 1.0))
		_put_text(br_x - 2, br_y - 1, " (~) ", Color(0.92, 0.64, 0.32, 1.0))
		_put_text(br_x - 2, br_y, "/___\\", Color(0.42, 0.48, 0.60, 1.0))

		# Silhouette du Vieux Clocher à droite + ondes de carillon
		var bt_x: int = cx + 30
		var bt_y: int = floor_y
		var bell_art: PackedStringArray = PackedStringArray([
			"     /\\     ",
			"    /  \\    ",
			"   /____\\   ",
			"   | () |   ",
			"   |____|   ",
			"   | :: |   ",
			"   | :: |   ",
			"  /______\\  "
		])
		var tower_col: Color = Color(0.44, 0.44, 0.58, 1.0)
		for ry: int in range(bell_art.size()):
			_put_text(bt_x - 6, bt_y - bell_art.size() + 1 + ry, bell_art[ry], tower_col)
		var chime_r: float = fmod(lt * 7.5, 11.0)
		for ang_i: int in range(12):
			var ang: float = float(ang_i) * TAU / 12.0
			var ox: int = bt_x + int(round(cos(ang) * chime_r * 1.6))
			var oy: int = bt_y - 5 + int(round(sin(ang) * chime_r * 0.65))
			_put_ascii(ox, oy, "o" if (ang_i % 2 == 0) else ".", Color(0.74, 0.78, 0.96, 1.0) * (1.0 - chime_r / 11.0))

		var hero_x: int = int(round(lerpf(float(cx - 18), float(cx + 14), u)))
		_draw_walker_at(hero_x, floor_y, true, true, int(floor(lt * 6.0)) % 6, true, Color(1.20, 0.82, 0.36, 1.0), 0.10)
		_draw_snow_flakes(top_r, bot_r, _global_time, 1.1, Vector2(float(hero_x + 5), float(floor_y - 7)), 14.0, 0.35)
	else:
		# Plan 3 : Bassin d'eau claire du sommet & REFLET NET
		var lt: float = t - 6.0
		_canvas.bg_color = Color(0.020, 0.035, 0.086, 1.0)
		_draw_stars_and_moon(top_r, sky_bot - 2, _global_time, 0.0, false, false)
		_draw_alpine_peaks(sky_bot - 2, Color(0.22, 0.30, 0.46, 1.0), Color(0.14, 0.21, 0.34, 1.0), 18.0)
		_draw_snowy_ground(sky_bot - 2, bot_r, 0.0, 0.0)

		# Protagoniste penché au bord supérieur du bassin d'eau claire
		var basin_cx: int = cx
		var basin_cy: int = mini(bot_r - 5, sky_bot + 10)
		var hero_y: int = basin_cy - 5
		_draw_walker_at(basin_cx, hero_y, true, false, 0, true, Color(1.24, 0.88, 0.40, 1.0), 0.08)

		# Bassin ovale d'eau calme non gelée
		var rx_b: int = 16
		var ry_b: int = 6
		var rim_col: Color = Color(0.40, 0.50, 0.66, 1.0)
		var water_glint: Color = Color(0.32, 0.58, 0.82, 1.0)
		for dy: int in range(-ry_b, ry_b + 1):
			for dx: int in range(-rx_b, rx_b + 1):
				var nx: float = float(dx) / float(rx_b)
				var ny: float = float(dy) / float(ry_b)
				var r2: float = nx * nx + ny * ny
				var px: int = basin_cx + dx
				var py: int = basin_cy + dy
				if r2 <= 0.86:
					_canvas.clear_cell(px, py)
				elif r2 <= 1.08:
					_put_ascii(px, py, "o" if ((dx + dy) % 3 == 0) else ("_" if absi(dy) >= ry_b - 1 else ":"), rim_col)

		var shim: int = int(round(sin(lt * 1.8) * 2.0))
		_put_ascii(basin_cx - 11 + shim, basin_cy - 2, "~", water_glint * 0.72)
		_put_ascii(basin_cx + 10 - shim, basin_cy + 2, "~", water_glint * 0.72)

		# REFLET VERTICAL NET DU VOYAGEUR DANS LE BASSIN
		var pair: Array = WinterfallSprites.get_walker_frame(true, false, 0, GameState.player_gender)
		var art: PackedStringArray = pair[0] as PackedStringArray
		var mask: PackedStringArray = pair[1] as PackedStringArray
		var pal: Dictionary = WinterfallSprites.get_walker_palette(GameState.player_gender)
		var sh: int = art.size()
		var sw: int = art[0].length()
		var ref_x0: int = basin_cx - sw / 2
		var ref_y0: int = basin_cy - ry_b + 1
		var reveal_alpha: float = clampf(lt / 0.9, 0.35, 1.0)
		for ry: int in range(mini(sh, ry_b * 2 - 1)):
			var src_ry: int = sh - 1 - ry
			var line: String = art[src_ry]
			var mline: String = mask[src_ry]
			var py: int = ref_y0 + ry
			for rx: int in range(sw):
				var ch: String = line.substr(rx, 1)
				if ch == " ":
					continue
				var px: int = ref_x0 + rx
				var nx: float = float(px - basin_cx) / float(rx_b)
				var ny: float = float(py - basin_cy) / float(ry_b)
				if nx * nx + ny * ny > 0.84:
					continue
				var zn: String = mline.substr(rx, 1)
				var col: Color = pal.get(zn, pal["M"]) as Color
				if zn == "F":
					col = Color(1.30, 0.92, 0.36, 1.0)
				else:
					col = col.lerp(Color(0.58, 0.78, 0.98, 1.0), 0.22) * (0.90 * reveal_alpha)
				_put_ascii(px, py, ch, col)

		_draw_snow_flakes(top_r, bot_r, _global_time, 0.45, Vector2(float(basin_cx + 5), float(hero_y - 7)), 14.0, 0.40)

	# Micro-fondu noir fluide entre les 3 plans du montage (t ~ 3.0s et t ~ 6.0s)
	var cut_dist: float = minf(absf(t - 3.0), absf(t - 6.0))
	if cut_dist < 0.32:
		var d: float = cut_dist / 0.32
		_dim_entire_grid(d * d)


# -----------------------------------------------------------------------------
# ACTE VI — FIN I ("dawn") : L'AUBE DU 24 DÉCEMBRE (~14s)
# La lanterne sur le socle s'éteint. Transition progressive bleu nuit -> aube rose
# et or pâle. Horloge 23:42 -> 23:43 -> 06:15, fenêtres du train illuminées et
# départ du wagon vers l'Est.
# -----------------------------------------------------------------------------
func _render_act6_dawn(top_r: int, bot_r: int, t: float) -> void:
	var c: int = _canvas.cols
	var cx: int = c / 2
	var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.44))
	var rail_y: int = bot_r - 3

	var extinguished: bool = t >= 2.0
	var dawn_t: float = clampf((t - 2.0) / 8.5, 0.0, 1.0)
	var clock_str: String = "06:15" if t >= 6.2 else ("23:43" if t >= 4.2 else "23:42")
	var train_lit: bool = t >= 6.2

	# Transition progressive du fond : bleu nuit -> indigo -> rose -> or pâle d'aube
	var night_bg: Color = Color(0.020, 0.035, 0.086, 1.0)
	var indigo: Color = Color(0.085, 0.090, 0.215, 1.0)
	var rose_dawn: Color = Color(0.245, 0.155, 0.245, 1.0)
	var pale_gold: Color = Color(0.335, 0.245, 0.200, 1.0)
	if dawn_t < 0.35:
		_canvas.bg_color = night_bg.lerp(indigo, dawn_t / 0.35)
	elif dawn_t < 0.72:
		_canvas.bg_color = indigo.lerp(rose_dawn, (dawn_t - 0.35) / 0.37)
	else:
		_canvas.bg_color = rose_dawn.lerp(pale_gold, (dawn_t - 0.72) / 0.28)

	# Ciel + lueur d'aube rose/or naissant à l'horizon Est
	_draw_stars_and_moon(top_r, sky_bot, _global_time, dawn_t, false, false)
	if dawn_t > 0.05:
		var glow_rose: Color = Color(0.95, 0.60, 0.56, 1.0)
		var glow_gold: Color = Color(1.18, 0.94, 0.56, 1.0)
		var horizon_col: Color = glow_rose.lerp(glow_gold, clampf((dawn_t - 0.3) / 0.7, 0.0, 1.0))
		for gy: int in range(maxi(top_r, sky_bot - 7), sky_bot):
			var grad: float = clampf(float(gy - (sky_bot - 7)) / 7.0, 0.0, 1.0)
			for gx: int in range(0, c, 2):
				if ((gx + gy * 3) % 5) == 0:
					_put_ascii(gx, gy, "~" if grad > 0.65 else ".", horizon_col * (dawn_t * (0.35 + 0.55 * grad)))

	# Pics alpins réchauffés par le matin
	var peak_far: Color = Color(0.22, 0.30, 0.46, 1.0).lerp(Color(0.92, 0.72, 0.58, 1.0), dawn_t * 0.78)
	var peak_mid: Color = Color(0.15, 0.22, 0.35, 1.0).lerp(Color(0.76, 0.58, 0.50, 1.0), dawn_t * 0.72)
	_draw_alpine_peaks(sky_bot, peak_far, peak_mid, 8.0)
	_draw_snowy_ground(sky_bot, bot_r, dawn_t, 0.0)

	# Rails ferrés vers l'Est
	var rail_col: Color = Color(0.28, 0.34, 0.46, 1.0).lerp(Color(0.74, 0.62, 0.52, 1.0), dawn_t * 0.55)
	for x: int in range(c):
		_put_ascii(x, rail_y, "=", rail_col)
		if x % 4 == 0:
			_put_ascii(x, rail_y + 1, "|", rail_col * 0.75)

	# Gare du Col & horloge (23:42 -> 23:43 -> 06:15) à gauche-centre
	var st_x: int = maxi(22, cx - 26)
	_draw_station_and_clock(st_x, rail_y - 2, clock_str, dawn_t, train_lit)

	# Socle avec la lanterne posée (s'éteint à t = 2.0s) tout à gauche du quai
	var ped_x: int = maxi(8, st_x - 24)
	var ped_y: int = rail_y - 1
	var stone_c: Color = Color(0.36, 0.42, 0.54, 1.0).lerp(Color(0.84, 0.72, 0.58, 1.0), dawn_t * 0.60)
	_put_text(ped_x - 3, ped_y - 2, ".-----.", stone_c)
	_put_text(ped_x - 3, ped_y - 1, "| [ ] |", stone_c)
	_put_text(ped_x - 3, ped_y, "/_____\\", stone_c)
	if not extinguished:
		var fl: float = clampf(1.0 - t / 2.0, 0.2, 1.0)
		_put_ascii(ped_x, ped_y - 4, "^", Color(1.48, 0.96, 0.34, 1.0) * fl)
		_put_ascii(ped_x, ped_y - 3, "*", Color(1.36, 0.82, 0.28, 1.0) * fl)
	else:
		_put_ascii(ped_x, ped_y - 3, "o", Color(0.55, 0.58, 0.66, 1.0))
		if t < 4.5:
			var sm_h: int = int(round((t - 2.0) * 1.4))
			_put_ascii(ped_x + int(round(sin(t * 2.5))), ped_y - 4 - sm_h, "." if (sm_h % 2 == 0) else "~", Color(0.68, 0.68, 0.76, 1.0) * clampf(1.0 - (t - 2.0) / 2.5, 0.0, 0.75))

	# Protagoniste debout près du socle, sans torche, regardant le train partir vers l'Est
	_draw_walker_at(ped_x + 11, rail_y - 1, true, false, 0, false, Color(1.0, 0.86, 0.66, 1.0), dawn_t * 0.25)

	# Wagon de voyageurs : fenêtres s'illuminent à 06:15 (t=6.2s), démarre vers l'Est à t=7.0s !
	var train_base_x: float = float(cx + 18)
	var depart_t: float = maxf(0.0, t - 7.0)
	var train_shift: float = depart_t * depart_t * 2.6 + depart_t * 4.2
	var train_x: int = int(round(train_base_x + train_shift))
	_draw_train_car(train_x, rail_y, train_lit, dawn_t, depart_t)

	# Neige qui s'éclaircit et s'apaise dans le matin du 24 décembre
	_draw_snow_flakes(top_r, bot_r, _global_time, 0.42, Vector2(-999.0, -999.0), 0.0, 1.0)


# -----------------------------------------------------------------------------
# ACTE VI — FIN II ("eternal_night") : LA NUIT DE 23:42 (~14s)
# Retour dans la forêt enneigée calme sous les étoiles immobiles. La silhouette
# avance doucement avec la lanterne allumée et le petit renard roux vient
# marcher à ses côtés dans le halo ambre.
# -----------------------------------------------------------------------------
func _render_act6_eternal_night(top_r: int, bot_r: int, t: float) -> void:
	_canvas.bg_color = Color(0.020, 0.035, 0.086, 1.0)
	var c: int = _canvas.cols
	var sky_bot: int = top_r + int(round(float(bot_r - top_r) * 0.42))
	var floor_y: int = bot_r - 3

	# Ciel étoilé immobile + lune paisible + douce aurore boréale
	_draw_stars_and_moon(top_r, sky_bot, 1.2, 0.0, true, false)
	var aurora_a: Color = Color(0.18, 0.56, 0.54, 1.0)
	var aurora_b: Color = Color(0.28, 0.42, 0.66, 1.0)
	for x: int in range(0, c, 2):
		var wy: int = top_r + 3 + int(round(sin(float(x) * 0.045 + t * 0.14) * 2.0))
		if wy > top_r and wy < sky_bot - 2:
			_put_ascii(x, wy, "~" if (x % 4 == 0) else ".", aurora_a.lerp(aurora_b, 0.5 + 0.5 * sin(float(x) * 0.03)))

	# Sol neigeux paisible en très léger défilement parallaxe
	var pan_x: float = t * 2.4
	_draw_snowy_ground(sky_bot, bot_r, 0.0, pan_x)

	# Sapins d'arrière-plan qui glissent très doucement
	var tree_dark: Color = Color(0.055, 0.155, 0.145, 1.0)
	var tree_mid: Color = Color(0.105, 0.245, 0.215, 1.0)
	var tree_snow: Color = Color(0.52, 0.64, 0.78, 1.0)
	var span: int = c + 24
	for ti: int in range(7):
		var tx: int = int(posmod(float(ti * 26) - pan_x * 1.4, float(span))) - 12
		var th: int = 7 + (ti % 3) * 2
		_draw_pine(tx, sky_bot + 3 + (ti % 2), th, tree_dark, tree_mid, tree_snow)

	# Progression douce du protagoniste avec la lanterne allumée
	var u: float = clampf(t / ACT_DURATIONS[5], 0.0, 1.0)
	var hero_x: int = int(round(lerpf(float(c) * 0.26, float(c) * 0.56, u)))
	var hero_frame: int = int(floor(t * 4.5)) % 6

	# Halo ambre chaud sur la neige autour du marcheur et du renard
	var lantern_cx: float = float(hero_x + 5)
	var lantern_cy: float = float(floor_y - 7)
	var amber_col: Color = Color(1.26, 0.84, 0.34, 1.0)
	for gy: int in range(maxi(sky_bot, floor_y - 6), bot_r + 1):
		for gx: int in range(maxi(0, hero_x - 20), mini(c, hero_x + 28)):
			var idx: int = gy * c + gx
			if _canvas.chars[idx] == 32:
				continue
			var dx_n: float = (float(gx) - lantern_cx) / 22.0
			var dy_n: float = (float(gy) - float(floor_y)) / 7.0
			var d2: float = dx_n * dx_n + dy_n * dy_n
			if d2 < 2.0:
				_canvas.fg[idx] = _canvas.fg[idx].lerp(amber_col, exp(-d2 * 1.35) * 0.78)

	# Petit renard roux qui approche dès t = 2.0s et marche paisiblement à ses côtés dans le halo ambre
	if t >= 1.8:
		var join_u: float = clampf((t - 1.8) / 3.2, 0.0, 1.0)
		var fox_start_x: float = float(hero_x + 42)
		var fox_side_x: float = float(hero_x + 12)
		var fox_x: int = int(round(lerpf(fox_start_x, fox_side_x, join_u * join_u * (3.0 - 2.0 * join_u))))
		var fox_facing_right: bool = join_u > 0.72
		var fox_state: String = "hop"
		var fox_frame: int = int(floor(t * (5.8 if join_u < 0.85 else 4.2))) % 4
		_draw_fox_at(fox_x, floor_y + 1, fox_facing_right, fox_state, fox_frame)

	_draw_walker_at(hero_x, floor_y, true, true, hero_frame, true, amber_col, 0.14)

	# Hibou silencieux au loin dans le ciel étoilé
	var owl_x: int = int(round(float(c) * 0.88 - t * 5.2))
	var owl_y: int = top_r + 4 + int(round(sin(t * 1.4) * 1.0))
	var owl_art: PackedStringArray = WinterfallSprites.get_owl_frame(int(floor(t * 3.2)) % 3)
	for ry: int in range(owl_art.size()):
		_put_text(owl_x, owl_y + ry, owl_art[ry], Color(0.68, 0.76, 0.90, 1.0))

	# Neige très lente autour de la flamme éternelle
	_draw_snow_flakes(top_r, bot_r, _global_time * 0.55, 0.25, Vector2(lantern_cx, lantern_cy), 18.0, 0.28)


# =============================================================================
# 4. PRIMITIVES DE RENDU PURE-ASCII TRUECOLOR RÉUTILISABLES (ORD 32..126)
# =============================================================================
func _put_ascii(cx: int, cy: int, ch: String, col: Color) -> void:
	if ch.is_empty():
		return
	var code: int = ch.unicode_at(0)
	if code < 32 or code > 126:
		code = 46 # Repli strict Pure-ASCII
	_canvas.put(cx, cy, code, col)


func _put_text(x0: int, y: int, txt: String, col: Color) -> void:
	for i: int in range(txt.length()):
		var ch: String = txt.substr(i, 1)
		if ch != " ":
			_put_ascii(x0 + i, y, ch, col)


func _dim_entire_grid(factor: float) -> void:
	var f: float = clampf(factor, 0.0, 1.0)
	var n: int = _canvas.fg.size()
	for i: int in range(n):
		if _canvas.chars[i] != 32:
			_canvas.fg[i] = _canvas.fg[i] * f


func _draw_walker_at(
	cx: int,
	base_y: int,
	facing_right: bool,
	moving: bool,
	frame_idx: int,
	show_lantern: bool,
	tint_col: Color,
	tint_amt: float
) -> void:
	var pair: Array = WinterfallSprites.get_walker_frame(facing_right, moving, frame_idx, GameState.player_gender)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var pal: Dictionary = WinterfallSprites.get_walker_palette(GameState.player_gender)
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1
	var flame_set: Array = WinterfallSprites.TORCH_FLAME_GLYPHS[int(floor(_global_time * 7.5)) % WinterfallSprites.TORCH_FLAME_GLYPHS.size()] as Array
	var fl_pulse: float = 0.90 + 0.14 * sin(_global_time * 8.4)

	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			var zn: String = mline.substr(rx, 1)
			var px: int = x0 + rx
			var py: int = y0 + ry
			if not show_lantern and (zn == "F" or zn == "T"):
				continue
			if ch == " ":
				if zn == "I":
					_canvas.clear_cell(px, py)
				continue
			var col: Color = pal.get(zn, pal["M"]) as Color
			if zn == "F":
				ch = str(flame_set[0] if ry == 0 else flame_set[1])
				col = Color(1.55, 1.05, 0.34, 1.0) * fl_pulse
			elif tint_amt > 0.001:
				col = col.lerp(tint_col, tint_amt)
			_put_ascii(px, py, ch, col)


func _draw_fox_at(cx: int, base_y: int, facing_right: bool, state: String, frame_idx: int) -> void:
	var pair: Array = WinterfallSprites.get_fox_guide_frame(facing_right, state, frame_idx)
	var art: PackedStringArray = pair[0] as PackedStringArray
	var mask: PackedStringArray = pair[1] as PackedStringArray
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1
	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry]
		for rx: int in range(sw):
			var ch: String = line.substr(rx, 1)
			if ch == " ":
				continue
			var zn: String = mline.substr(rx, 1)
			var col: Color = WinterfallSprites.FOX_COLORS.get(zn, WinterfallSprites.FOX_COLORS["R"]) as Color
			_put_ascii(x0 + rx, y0 + ry, ch, col)


func _draw_chalet(x0: int, base_y: int, lit_windows: bool, t: float) -> void:
	var art: PackedStringArray = WinterfallSprites.CHALET_OPEN_ART
	var mask: PackedStringArray = WinterfallSprites.CHALET_OPEN_MASK
	var sh: int = art.size()
	var y0: int = base_y - sh + 1
	var win_pulse: float = 0.90 + 0.10 * sin(t * 3.1)
	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry]
		for rx: int in range(line.length()):
			var ch: String = line.substr(rx, 1)
			var zn: String = mline.substr(rx, 1) if rx < mline.length() else " "
			var px: int = x0 + rx
			var py: int = y0 + ry
			if ch == " ":
				if ry >= 8 and rx >= 2 and rx <= line.length() - 3:
					_canvas.clear_cell(px, py)
				continue
			var col: Color
			match zn:
				"S":
					col = Color(0.76, 0.84, 0.95, 1.0)
				"G":
					col = Color(1.42, 0.98, 0.38, 1.0) * win_pulse if lit_windows else Color(0.16, 0.24, 0.36, 1.0)
				"O":
					col = Color(1.24, 0.82, 0.34, 1.0) * win_pulse if lit_windows else Color(0.24, 0.28, 0.38, 1.0)
				"C":
					col = Color(0.42, 0.46, 0.56, 1.0)
				"E", "W", "L":
					col = Color(0.32, 0.36, 0.48, 1.0)
				_:
					col = Color(0.44, 0.42, 0.50, 1.0)
			_put_ascii(px, py, ch, col)
	# Fumée calme de la cheminée
	for sm_i: int in range(4):
		var sy: int = y0 - 1 - sm_i
		var sx: int = x0 + 20 + int(round(sin(t * 1.1 + float(sm_i) * 0.9) * 1.5)) + sm_i / 2
		_put_ascii(sx, sy, "~" if (sm_i % 2 == 0) else ".", Color(0.44, 0.52, 0.66, 1.0) * (0.85 - float(sm_i) * 0.18))


func _draw_pine(cx: int, base_y: int, height: int, dark_col: Color, mid_col: Color, snow_col: Color) -> void:
	for i: int in range(height):
		var y: int = base_y - height + i
		var half_w: int = clampi(i / 2 + 1, 1, 5)
		for dx: int in range(-half_w, half_w + 1):
			var ch: String
			var col: Color
			if i == 0 and dx == 0:
				ch = "^"
				col = snow_col
			elif dx == -half_w:
				ch = "/"
				col = snow_col if (i % 2 == 1) else mid_col
			elif dx == half_w:
				ch = "\\"
				col = snow_col if (i % 2 == 1) else mid_col
			else:
				ch = "*" if ((dx + i) % 3 == 0) else ":"
				col = mid_col if (i % 2 == 0) else dark_col
			_put_ascii(cx + dx, y, ch, col)
	_put_ascii(cx, base_y, "|", Color(0.26, 0.20, 0.18, 1.0))


func _draw_birch(cx: int, base_y: int, height: int, trunk_col: Color, bark_col: Color) -> void:
	for i: int in range(height):
		var y: int = base_y - i
		_put_ascii(cx, y, "|" if (i % 3 != 0) else ":", trunk_col if (i % 3 != 0) else bark_col)
		if i >= height - 3:
			if i % 2 == 0:
				_put_ascii(cx - 1, y, "\\", bark_col)
				_put_ascii(cx + 1, y, "/", bark_col)
			else:
				_put_ascii(cx - 2, y, "\\", bark_col * 0.8)
				_put_ascii(cx + 2, y, "/", bark_col * 0.8)


func _draw_stars_and_moon(top_r: int, sky_bot: int, t: float, dawn_t: float, show_moon: bool, crescent: bool) -> void:
	var c: int = _canvas.cols
	var sky_h: int = maxi(3, sky_bot - top_r)
	var star_vis: float = clampf(1.0 - dawn_t * 1.35, 0.0, 1.0)
	if star_vis > 0.03:
		for st: Dictionary in _stars:
			var sx: int = int(floor(float(st["x"]) * float(c)))
			var sy: int = top_r + int(floor(float(st["y"]) * float(sky_h - 1)))
			var tw: float = 0.45 + 0.55 * sin(t * float(st["speed"]) + float(st["phase"]))
			var col: Color = Color(0.22, 0.30, 0.46, 1.0).lerp(Color(0.76, 0.86, 1.0, 1.0), tw) * star_vis
			_canvas.put(sx, sy, int(st["code"]), col)

	if show_moon and sky_h >= 6:
		var mx: int = int(round(float(c) * 0.78))
		var my: int = top_r + clampi(sky_h / 3, 2, sky_h - 3)
		var moon_c: Color = Color(0.90, 0.95, 1.0, 1.0)
		var moon_art: PackedStringArray = PackedStringArray([" _.- ", "(  ( ", " `-' "]) if crescent else PackedStringArray([" .-. ", "(   )", " `-' "])
		for ry: int in range(moon_art.size()):
			_put_text(mx - 2, my - 1 + ry, moon_art[ry], moon_c)


func _draw_alpine_peaks(sky_bot: int, col_far: Color, col_mid: Color, shift_x: float) -> void:
	var c: int = _canvas.cols
	for x: int in range(c):
		var wx: float = float(x) + shift_x
		var p_h: float = absf(sin(wx * 0.055 + 0.3)) * 5.0 + absf(cos(wx * 0.118 + 1.1)) * 2.5
		var p_next: float = absf(sin((wx + 1.0) * 0.055 + 0.3)) * 5.0 + absf(cos((wx + 1.0) * 0.118 + 1.1)) * 2.5
		var py: int = sky_bot - 1 - int(round(1.6 + p_h))
		var ch: String = "/" if p_next > p_h + 0.08 else ("\\" if p_next < p_h - 0.08 else "^")
		_put_ascii(x, py, ch, col_far)
		if x % 3 == 0:
			_put_ascii(x, sky_bot - 1, ".", col_mid)


func _draw_snowy_ground(sky_bot: int, bot_r: int, dawn_t: float, pan_x: float) -> void:
	var c: int = _canvas.cols
	var g_lo: Color = Color(0.118, 0.176, 0.278, 1.0).lerp(Color(0.72, 0.58, 0.54, 1.0), dawn_t * 0.55)
	var g_hi: Color = Color(0.231, 0.322, 0.471, 1.0).lerp(Color(0.92, 0.78, 0.66, 1.0), dawn_t * 0.60)
	var ox: int = int(floor(pan_x))
	for y: int in range(sky_bot, bot_r + 1):
		for x: int in range(c):
			var wx: int = x + ox
			var h: int = ((wx * 73856093) ^ (y * 19349663)) & 31
			if h < 4:
				_put_ascii(x, y, "." if h < 3 else ",", g_lo if h < 2 else g_hi)
			elif h == 4 and ((wx + y * 2) % 11 == 0):
				_put_ascii(x, y, "~", g_hi * 0.85)


func _draw_station_and_clock(cx: int, base_y: int, clock_str: String, dawn_t: float, lit_windows: bool) -> void:
	var roof_snow: Color = Color(0.72, 0.80, 0.94, 1.0).lerp(Color(0.98, 0.86, 0.72, 1.0), dawn_t * 0.65)
	var wood_lo: Color = Color(0.22, 0.26, 0.36, 1.0).lerp(Color(0.50, 0.40, 0.36, 1.0), dawn_t * 0.55)
	var wood_hi: Color = Color(0.38, 0.44, 0.58, 1.0).lerp(Color(0.78, 0.62, 0.52, 1.0), dawn_t * 0.55)
	var clock_glow: Color = Color(1.38, 1.02, 0.44, 1.0)
	var win_col: Color = Color(1.30, 0.92, 0.40, 1.0) if lit_windows else Color(0.30, 0.40, 0.56, 1.0)
	var door_glow: Color = Color(1.22, 0.86, 0.38, 1.0)

	var clock_row: String = "     |        [ %s ]        |     " % clock_str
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
	var y0: int = base_y - sh + 1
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
			_put_ascii(px, py, ch, col)


func _draw_train_car(cx: int, base_y: int, lit_windows: bool, dawn_t: float, steam_t: float) -> void:
	var snow_top: Color = Color(0.74, 0.82, 0.94, 1.0).lerp(Color(0.98, 0.86, 0.72, 1.0), dawn_t * 0.65)
	var hull_lo: Color = Color(0.22, 0.26, 0.36, 1.0).lerp(Color(0.42, 0.36, 0.36, 1.0), dawn_t * 0.45)
	var hull_hi: Color = Color(0.38, 0.44, 0.58, 1.0).lerp(Color(0.76, 0.62, 0.52, 1.0), dawn_t * 0.55)
	var win_col: Color = Color(1.48, 1.06, 0.46, 1.0) if lit_windows else Color(0.14, 0.20, 0.30, 1.0)
	var head_col: Color = Color(1.62, 1.32, 0.72, 1.0) if lit_windows else Color(0.30, 0.36, 0.46, 1.0)

	var art: PackedStringArray = PackedStringArray([
		"  .-~*~-~*~-~*~-~*~-~*~-~*~-~*~-.  ",
		" /===============================\\ ",
		" | [###] [###] [###] [###] [###] |*",
		" | [###] [###] [###] [###] [###] | ",
		" |===============================| ",
		"  `--(o)==(o)---------(o)==(o)--'  "
	])
	var sh: int = art.size()
	var sw: int = art[0].length()
	var x0: int = cx - sw / 2
	var y0: int = base_y - sh + 1
	for ry: int in range(sh):
		var line: String = art[ry]
		for rx: int in range(line.length()):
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
			elif ch == "*":
				col = head_col
			elif ch == "#":
				col = win_col
			elif ch == "=" or ch == "[" or ch == "]":
				col = hull_hi
			else:
				col = hull_lo
			_put_ascii(px, py, ch, col)

	# Panache de vapeur au démarrage du train de 06h15
	if steam_t > 0.01:
		var steam_c: Color = Color(0.95, 0.88, 0.82, 1.0)
		for si: int in range(5):
			var puff_x: int = x0 + sw - 6 - si * 4 - int(round(fmod(steam_t * 4.0 + float(si), 3.0)))
			var puff_y: int = y0 - 1 - (si / 2)
			_put_ascii(puff_x, puff_y, "o" if (si < 2) else ("~" if si < 4 else "."), steam_c * (0.80 - float(si) * 0.14))


func _draw_snow_flakes(
	top_r: int,
	bot_r: int,
	t: float,
	wind: float,
	slow_center: Vector2,
	slow_radius: float,
	slow_factor: float
) -> void:
	var c: int = _canvas.cols
	var band_h: int = maxi(4, bot_r - top_r + 1)
	var c_far: Color = Color(0.45, 0.58, 0.78, 1.0)
	var c_mid: Color = Color(0.72, 0.84, 0.96, 1.0)
	var c_near: Color = Color(0.94, 0.97, 1.00, 1.0)
	var amber_snow: Color = Color(1.30, 0.94, 0.44, 1.0)

	for fl: Dictionary in _flakes:
		var layer_i: int = int(fl["layer"])
		var depth_s: float = 0.45 if layer_i == 0 else (0.75 if layer_i == 1 else 1.0)
		var base_x: float = wrapf(float(fl["x"]) + (wind * 0.032 + float(fl["vx"])) * depth_s * t + sin(t * 0.8 + float(fl["phase"])) * 0.008, 0.0, 1.0) * float(c)
		var base_y: float = float(top_r) + wrapf(float(fl["y"]) + float(fl["vy"]) * depth_s * t, 0.0, 1.0) * float(band_h)

		var col: Color = c_far if layer_i == 0 else (c_mid if layer_i == 1 else c_near)
		if slow_radius > 0.5:
			var dx: float = (base_x - slow_center.x) * 0.55
			var dy: float = base_y - slow_center.y
			var d: float = sqrt(dx * dx + dy * dy)
			if d < slow_radius:
				# Ralentissement visible en apesanteur autour de la lanterne
				var prox: float = 1.0 - d / slow_radius
				var local_t: float = t * lerpf(1.0, slow_factor, prox * prox)
				base_x = wrapf(float(fl["x"]) + (wind * 0.032 + float(fl["vx"])) * depth_s * local_t + sin(local_t * 0.8 + float(fl["phase"])) * 0.008, 0.0, 1.0) * float(c)
				base_y = float(top_r) + wrapf(float(fl["y"]) + float(fl["vy"]) * depth_s * local_t, 0.0, 1.0) * float(band_h)
				col = col.lerp(amber_snow, prox * 0.65)

		var gx: int = int(floor(base_x))
		var gy: int = int(floor(base_y))
		if gx >= 0 and gx < c and gy >= top_r and gy <= bot_r:
			_canvas.put(gx, gy, int(fl["code"]), col)
