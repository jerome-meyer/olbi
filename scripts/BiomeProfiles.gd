class_name BiomeProfiles
extends RefCounted

## Profils de biomes Pure-ASCII TrueColor pour les 6 régions interconnectées d'OLBI.
## Chaque profil définit sky_mode, palette complète, météo/particules et rendu de ciel/plafond réutilisable.

const BIOME_ORDER: PackedStringArray = [
	"forest",
	"hamlet",
	"mirror_lake",
	"crystal_caves",
	"dead_woods",
	"summit_station"
]

static var _cache: Dictionary = {}


static func get_profile(biome_id: String) -> Dictionary:
	_ensure_profiles()
	if _cache.has(biome_id):
		return _cache[biome_id] as Dictionary
	return _cache["forest"] as Dictionary


static func get_biome_display_name(zone_id: String) -> String:
	match zone_id:
		"forest":
			return "Forêt de Givre"
		"fox_burrow":
			return "Tanière du Renard"
		"hamlet":
			return "Le Hameau Endormi"
		"rabbit_warren":
			return "Terrier des Lapins"
		"hamlet_house":
			return "Chalet Silencieux"
		"hamlet_workshop":
			return "Ancien Atelier"
		"mirror_lake":
			return "Lac Miroir & Marais Gelés"
		"beaver_lodge":
			return "Hutte des Castors"
		"crystal_caves":
			return "Grottes de Cristal & Galerie"
		"ermine_hollow":
			return "Niche des Hermines"
		"dead_woods":
			return "Bois Mort & Vieux Clocher"
		"bell_tower_sanctuary", "bird_sanctuary":
			return "Sanctuaire des Oiseaux"
		"viaduct_approach":
			return "Approche du Viaduc & Voie de Triage"
		"train_car_interior":
			return "Wagon de Voyageurs (Voie de Triage)"
		"summit_station", "col_station":
			return "L'Ascension & La Gare du Col"
		"station_waiting_room":
			return "Salle d'Attente de la Gare"
		_:
			return "Vallée d'Hiver"


static func get_parent_biome(zone_id: String) -> String:
	match zone_id:
		"forest", "fox_burrow":
			return "forest"
		"hamlet", "rabbit_warren", "hamlet_house", "hamlet_workshop":
			return "hamlet"
		"mirror_lake", "beaver_lodge":
			return "mirror_lake"
		"crystal_caves", "ermine_hollow":
			return "crystal_caves"
		"dead_woods", "bell_tower_sanctuary", "bird_sanctuary", "viaduct_approach", "train_car_interior":
			return "dead_woods"
		"summit_station", "station_waiting_room", "col_station":
			return "summit_station"
		_:
			return "forest"


static func _ensure_profiles() -> void:
	if not _cache.is_empty():
		return

	# 1. FORÊT DE GIVRE (Hub central)
	_cache["forest"] = {
		"id": "forest",
		"name": "Forêt de Givre",
		"sky_mode": "night_aurora",
		"palette": {
			"bg": Color(0.020, 0.035, 0.086, 1.0),
			"aurora_lo": Color(0.055, 0.149, 0.204, 1.0),
			"aurora_hi": Color(0.071, 0.125, 0.212, 1.0),
			"aurora_a": Color(0.204, 0.560, 0.530, 1.0),
			"aurora_b": Color(0.275, 0.405, 0.635, 1.0),
			"ridge_far": Color(0.210, 0.300, 0.460, 1.0),
			"ridge_mid": Color(0.155, 0.235, 0.380, 1.0),
			"ground_valley": Color(0.118, 0.176, 0.278, 1.0), # #1e2d47 nuit douce au loin
			"ground_mid": Color(0.169, 0.247, 0.376, 1.0),    # #2b3f60 neige calme
			"ground_crest": Color(0.231, 0.322, 0.471, 1.0),  # #3b5278 congères douces
			"trail": Color(0.141, 0.204, 0.310, 1.0),         # #24344f sentier discret
			"tree_dark": Color(0.055, 0.155, 0.145, 1.0),
			"tree_mid": Color(0.105, 0.245, 0.215, 1.0),
			"tree_snow": Color(0.490, 0.588, 0.729, 1.0),
			"fog": Color(0.140, 0.205, 0.340, 1.0),
			"ambient_tint": Color(0.75, 0.85, 1.0, 1.0)
		},
		"weather": {
			"type": "snow_slow",
			"count": 125,
			"wind_base": 0.90,
			"speed_scale": 0.65,
			"c0": Color(0.45, 0.58, 0.78, 0.82),
			"c1": Color(0.72, 0.84, 0.96, 0.90),
			"c2": Color(0.94, 0.97, 1.00, 0.96)
		}
	}

	# 2. LE HAMEAU ENDORMI (Est)
	_cache["hamlet"] = {
		"id": "hamlet",
		"name": "Le Hameau Endormi",
		"sky_mode": "night_aurora",
		"palette": {
			"bg": Color(0.020, 0.035, 0.086, 1.0),
			"aurora_lo": Color(0.055, 0.149, 0.204, 1.0),
			"aurora_hi": Color(0.071, 0.125, 0.212, 1.0),
			"aurora_a": Color(0.204, 0.560, 0.530, 1.0),
			"aurora_b": Color(0.275, 0.405, 0.635, 1.0),
			"ridge_far": Color(0.220, 0.310, 0.470, 1.0),
			"ridge_mid": Color(0.165, 0.245, 0.390, 1.0),
			"ground_valley": Color(0.118, 0.176, 0.278, 1.0), # #1e2d47 nuit douce au loin
			"ground_mid": Color(0.169, 0.247, 0.376, 1.0),    # #2b3f60 neige calme
			"ground_crest": Color(0.231, 0.322, 0.471, 1.0),  # #3b5278 congères douces
			"trail": Color(0.141, 0.204, 0.310, 1.0),         # #24344f sentier discret
			"tree_dark": Color(0.055, 0.155, 0.145, 1.0),
			"tree_mid": Color(0.105, 0.245, 0.215, 1.0),
			"tree_snow": Color(0.490, 0.588, 0.729, 1.0),
			"fog": Color(0.165, 0.225, 0.360, 1.0),
			"ambient_tint": Color(0.82, 0.88, 1.0, 1.0)
		},
		"weather": {
			"type": "snow_slow",
			"count": 185,
			"wind_base": 0.85,
			"speed_scale": 1.0,
			"c0": Color(0.45, 0.58, 0.78, 0.82),
			"c1": Color(0.72, 0.84, 0.96, 0.90),
			"c2": Color(0.94, 0.97, 1.00, 0.96)
		}
	}

	# 3. LE LAC MIROIR & MARAIS GELÉS (Sud)
	_cache["mirror_lake"] = {
		"id": "mirror_lake",
		"name": "Lac Miroir & Marais Gelés",
		"sky_mode": "misty_lake",
		"palette": {
			"bg": Color(0.016, 0.031, 0.067, 1.0), # #040811 nuit calme sur glace
			"aurora_lo": Color(0.032, 0.130, 0.155, 1.0),
			"aurora_hi": Color(0.045, 0.115, 0.175, 1.0),
			"aurora_a": Color(0.145, 0.560, 0.520, 1.0), # douce aurore émeraude
			"aurora_b": Color(0.180, 0.500, 0.620, 1.0), # douce aurore cyan
			"ridge_far": Color(0.140, 0.235, 0.365, 1.0),
			"ridge_mid": Color(0.105, 0.185, 0.295, 1.0),
			"ground_valley": Color(0.047, 0.106, 0.196, 1.0), # #0c1b32 glace sombre calme
			"ground_mid": Color(0.071, 0.157, 0.259, 1.0),    # #122842 glace lisse
			"ground_crest": Color(0.135, 0.265, 0.410, 1.0),  # fines fissures & reflets doux
			"trail": Color(0.120, 0.205, 0.315, 1.0),         # berges & marais gelés
			"tree_dark": Color(0.115, 0.195, 0.245, 1.0),
			"tree_mid": Color(0.185, 0.290, 0.355, 1.0),
			"tree_snow": Color(0.560, 0.690, 0.820, 1.0),
			"fog": Color(0.155, 0.255, 0.375, 1.0),
			"ambient_tint": Color(0.70, 0.90, 0.98, 1.0)
		},
		"weather": {
			"type": "mist_snow",
			"count": 82,
			"wind_base": 0.38,
			"speed_scale": 0.58,
			"c0": Color(0.32, 0.48, 0.64, 0.62),
			"c1": Color(0.52, 0.72, 0.86, 0.74),
			"c2": Color(0.78, 0.90, 0.98, 0.86)
		}
	}

	# 4. LES GROTTES DE CRISTAL & GALERIE (Sous-sol : zéro ciel, voûte rocheuse, bioluminescence turquoise/émeraude/ambre)
	_cache["crystal_caves"] = {
		"id": "crystal_caves",
		"name": "Grottes de Cristal & Galerie",
		"sky_mode": "cave_ceiling",
		"palette": {
			"bg": Color(0.012, 0.024, 0.048, 1.0), # #03060c fond souterrain profond
			"aurora_lo": Color(0.047, 0.071, 0.125, 1.0), # #0c1220 roche voûte sombre
			"aurora_hi": Color(0.094, 0.141, 0.220, 1.0), # #182438 arête rocheuse
			"aurora_a": Color(0.180, 0.902, 0.839, 1.0),  # #2ee6d6 turquoise bioluminescent
			"aurora_b": Color(0.204, 0.827, 0.600, 1.0),  # #34d399 émeraude bioluminescent
			"ridge_far": Color(0.047, 0.071, 0.125, 1.0), # #0c1220 stalactites fond
			"ridge_mid": Color(0.094, 0.141, 0.220, 1.0), # #182438 voûte rocheuse
			"ground_valley": Color(0.020, 0.039, 0.078, 1.0), # #050a14 pierre humide très sombre
			"ground_mid": Color(0.071, 0.118, 0.188, 1.0),    # #121e30 pierre humide calme
			"ground_crest": Color(0.135, 0.230, 0.315, 1.0),  # reflets humides discrets
			"trail": Color(0.265, 0.190, 0.155, 1.0),         # vieux rails de mine rouillés
			"tree_dark": Color(0.070, 0.105, 0.165, 1.0),     # piliers rocheux sombres
			"tree_mid": Color(0.180, 0.902, 0.839, 1.0),      # veines turquoise
			"tree_snow": Color(0.961, 0.620, 0.043, 1.0),     # ambre pâle (#f59e0b)
			"fog": Color(0.045, 0.115, 0.145, 1.0),
			"ambient_tint": Color(0.55, 0.90, 0.88, 1.0)
		},
		"weather": {
			"type": "cave_spores",
			"count": 44,
			"wind_base": 0.10,
			"speed_scale": 0.34,
			"c0": Color(0.180, 0.902, 0.839, 0.68),
			"c1": Color(0.204, 0.827, 0.600, 0.78),
			"c2": Color(0.961, 0.620, 0.043, 0.72)
		}
	}

	# 5. LE BOIS MORT & VIEUX CLOCHER (Nord-Ouest : ciel violet nuit/ardoise, bouleaux nus argentés, vent vif)
	_cache["dead_woods"] = {
		"id": "dead_woods",
		"name": "Bois Mort & Vieux Clocher",
		"sky_mode": "dead_woods",
		"palette": {
			"bg": Color(0.035, 0.027, 0.078, 1.0), # #090714 ciel crépusculaire violet nuit
			"aurora_lo": Color(0.094, 0.075, 0.161, 1.0), # #181329 brume violette
			"aurora_hi": Color(0.135, 0.115, 0.220, 1.0), # nuages fins ardoise-violet
			"aurora_a": Color(0.320, 0.305, 0.445, 1.0),  # voile argenté/lavande calme
			"aurora_b": Color(0.245, 0.225, 0.365, 1.0),
			"ridge_far": Color(0.205, 0.195, 0.310, 1.0),
			"ridge_mid": Color(0.155, 0.150, 0.245, 1.0),
			"ground_valley": Color(0.114, 0.133, 0.200, 1.0), # #1d2233 neige sèche gris-argenté calme
			"ground_mid": Color(0.180, 0.205, 0.290, 1.0),    # gris-ardoise doux
			"ground_crest": Color(0.239, 0.271, 0.369, 1.0),  # #3d455e crêtes de neige sèche
			"trail": Color(0.150, 0.165, 0.235, 1.0),         # sentier discret
			"tree_dark": Color(0.460, 0.485, 0.565, 1.0),     # marques d'écorce bouleaux
			"tree_mid": Color(0.735, 0.765, 0.840, 1.0),      # troncs blancs/argentés
			"tree_snow": Color(0.895, 0.915, 0.965, 1.0),     # reflets lune sur bouleaux
			"fog": Color(0.215, 0.205, 0.325, 1.0),
			"ambient_tint": Color(0.82, 0.80, 0.94, 1.0)
		},
		"weather": {
			"type": "wind_ash",
			"count": 105,
			"wind_base": 2.25,
			"speed_scale": 1.02,
			"c0": Color(0.46, 0.46, 0.62, 0.72),
			"c1": Color(0.70, 0.72, 0.84, 0.84),
			"c2": Color(0.90, 0.92, 0.98, 0.92)
		}
	}

	# 5b. APPROCHE DU VIADUC & VOIE DE TRIAGE (Transition entre Bois Mort et Gare du Col)
	_cache["viaduct_approach"] = {
		"id": "viaduct_approach",
		"name": "Approche du Viaduc & Voie de Triage",
		"sky_mode": "dead_woods",
		"palette": {
			"bg": Color(0.028, 0.033, 0.082, 1.0), # #070815 transition indigo-ardoise vers le Col
			"aurora_lo": Color(0.070, 0.082, 0.160, 1.0),
			"aurora_hi": Color(0.105, 0.118, 0.210, 1.0),
			"aurora_a": Color(0.280, 0.325, 0.475, 1.0),
			"aurora_b": Color(0.265, 0.310, 0.460, 1.0),
			"ridge_far": Color(0.205, 0.245, 0.380, 1.0),
			"ridge_mid": Color(0.150, 0.185, 0.300, 1.0),
			"ground_valley": Color(0.110, 0.145, 0.235, 1.0),
			"ground_mid": Color(0.172, 0.218, 0.335, 1.0),
			"ground_crest": Color(0.250, 0.315, 0.460, 1.0),
			"trail": Color(0.180, 0.205, 0.295, 1.0),
			"tree_dark": Color(0.260, 0.310, 0.420, 1.0),
			"tree_mid": Color(0.450, 0.510, 0.630, 1.0),
			"tree_snow": Color(0.820, 0.870, 0.960, 1.0),
			"fog": Color(0.210, 0.255, 0.385, 1.0),
			"ambient_tint": Color(0.83, 0.85, 0.98, 1.0)
		},
		"weather": {
			"type": "wind_snow",
			"count": 110,
			"wind_base": 2.45,
			"speed_scale": 1.08,
			"c0": Color(0.46, 0.52, 0.68, 0.72),
			"c1": Color(0.70, 0.77, 0.90, 0.84),
			"c2": Color(0.92, 0.95, 1.00, 0.92)
		}
	}

	# 6. L'ASCENSION & LA GARE DU COL (Sommet — Finale : haute montagne bleu-ardoise #060a16 -> #141c30, blizzard maîtrisé)
	var summit_profile: Dictionary = {
		"id": "summit_station",
		"name": "L'Ascension & La Gare du Col",
		"sky_mode": "blizzard",
		"palette": {
			"bg": Color(0.024, 0.039, 0.086, 1.0), # #060a16 haute montagne nocturne
			"aurora_lo": Color(0.055, 0.086, 0.155, 1.0),
			"aurora_hi": Color(0.078, 0.110, 0.188, 1.0), # #141c30 nuages d'altitude
			"aurora_a": Color(0.245, 0.340, 0.505, 1.0),  # voile nuageux bleu-ardoise
			"aurora_b": Color(0.320, 0.425, 0.610, 1.0),
			"ridge_far": Color(0.210, 0.285, 0.435, 1.0), # pics alpins acérés
			"ridge_mid": Color(0.145, 0.210, 0.340, 1.0),
			"ground_valley": Color(0.105, 0.150, 0.245, 1.0), # neige calme faible densité
			"ground_mid": Color(0.165, 0.225, 0.350, 1.0),
			"ground_crest": Color(0.255, 0.335, 0.485, 1.0),
			"trail": Color(0.230, 0.265, 0.345, 1.0), # quais & rails ferrés
			"tree_dark": Color(0.120, 0.185, 0.265, 1.0),
			"tree_mid": Color(0.205, 0.285, 0.390, 1.0),
			"tree_snow": Color(0.760, 0.840, 0.945, 1.0),
			"fog": Color(0.220, 0.305, 0.445, 1.0),
			"ambient_tint": Color(0.84, 0.90, 1.0, 1.0)
		},
		"weather": {
			"type": "blizzard",
			"count": 118,
			"wind_base": 3.15,
			"speed_scale": 1.25,
			"c0": Color(0.46, 0.56, 0.74, 0.72),
			"c1": Color(0.72, 0.82, 0.94, 0.84),
			"c2": Color(0.92, 0.96, 1.00, 0.92)
		}
	}
	_cache["summit_station"] = summit_profile
	_cache["col_station"] = summit_profile


static func render_sky_backdrop(
	canvas: AsciiGridCanvas,
	profile: Dictionary,
	origin_cx: int,
	origin_cy: int,
	world_tl: Vector2,
	horizon_world_y: float,
	sim_time: float,
	stars: Array[Dictionary]
) -> void:
	var ch_h: float = canvas.cell_h
	var c_count: int = canvas.cols
	var r_count: int = canvas.rows
	var horizon_row: int = int(floor(horizon_world_y / ch_h)) - origin_cy
	var sky_rows: int = mini(r_count, horizon_row)
	if sky_rows <= 0:
		return

	var sky_mode: String = str(profile.get("sky_mode", "night_aurora"))
	var pal: Dictionary = profile["palette"] as Dictionary
	var par_x: float = world_tl.x * 0.018

	if sky_mode == "cave_ceiling":
		# Voûte rocheuse organique sombre (#0c1220 -> #182438) + stalactites de longueurs variées (zéro ciel/étoiles/lune)
		var rock_lo: Color = pal["ridge_far"] as Color # #0c1220
		var rock_hi: Color = pal["ridge_mid"] as Color # #182438
		var rock_edge: Color = rock_hi.lerp(Color(0.14, 0.22, 0.34, 1.0), 0.35)
		var crys_a: Color = pal["aurora_a"] as Color   # turquoise #2ee6d6
		var crys_b: Color = pal["aurora_b"] as Color   # émeraude #34d399
		var max_vault: int = maxi(4, sky_rows)
		for x: int in range(c_count):
			var wx: int = origin_cx + x
			var wf: float = float(wx)
			# Profil de voûte organique + stalactites espacées de longueurs variées (100% déterministe par wx)
			var arch_wave: float = sin(wf * 0.042) * 2.4 + cos(wf * 0.115 + 0.9) * 1.6
			var base_roof: int = clampi(int(round(float(max_vault) * 0.38 + arch_wave)), 3, maxi(4, max_vault - 5))
			var stal_spike: float = maxf(0.0, sin(wf * 0.29 + cos(wf * 0.08) * 1.4))
			var stal_narrow: float = maxf(0.0, cos(wf * 0.67 + 0.4))
			var spike_extra: int = int(round((stal_spike * stal_spike * 5.2) + (stal_narrow * stal_narrow * stal_spike * 3.4)))
			var stal_len: int = clampi(base_roof + spike_extra, 3, max_vault)

			var prev_arch: float = sin((wf - 1.0) * 0.042) * 2.4 + cos((wf - 1.0) * 0.115 + 0.9) * 1.6
			var prev_spike: float = maxf(0.0, sin((wf - 1.0) * 0.29 + cos((wf - 1.0) * 0.08) * 1.4))
			var prev_len: int = clampi(int(round(float(max_vault) * 0.38 + prev_arch + prev_spike * prev_spike * 5.2)), 3, max_vault)
			var next_arch: float = sin((wf + 1.0) * 0.042) * 2.4 + cos((wf + 1.0) * 0.115 + 0.9) * 1.6
			var next_spike: float = maxf(0.0, sin((wf + 1.0) * 0.29 + cos((wf + 1.0) * 0.08) * 1.4))
			var next_len: int = clampi(int(round(float(max_vault) * 0.38 + next_arch + next_spike * next_spike * 5.2)), 3, max_vault)

			for y: int in range(mini(sky_rows, stal_len)):
				var h: int = ((wx * 73856093) ^ (y * 19349663)) & 31
				var dist_tip: int = stal_len - 1 - y
				var code: int = 32
				var col: Color = rock_lo.lerp(rock_hi, float(h) / 31.0)

				if dist_tip == 0:
					# Pointe de stalactite : v, V, / ou \ selon la pente locale
					if stal_len > prev_len and stal_len > next_len:
						code = 118 if (h & 1) == 0 else 86 # v ou V
					elif prev_len > next_len + 1:
						code = 47 # /
					elif next_len > prev_len + 1:
						code = 92 # \
					else:
						code = 86 if (h < 18) else 118 # V ou v
					col = rock_edge
					# Rares éclats minéraux discrets accrochés à quelques pointes
					if h == 3 and ((wx * 5) & 7) == 0:
						var pulse: float = 0.55 + 0.45 * sin(sim_time * 1.6 + wf * 0.22)
						col = crys_a.lerp(crys_b, pulse) * 0.92
				elif dist_tip == 1:
					if prev_len < y:
						code = 47 # /
					elif next_len < y:
						code = 92 # \
					else:
						code = 77 if (h < 16) else 86 # M ou V
					col = rock_lo.lerp(rock_edge, 0.65)
				else:
					# Voûte supérieure sobre et peu bruyante (alternance calme # / M / vide pour le confort visuel)
					if y < 2:
						code = 35 if (h < 19) else 77 # # ou M
					elif h < 12:
						code = 35 # #
					elif h < 19:
						code = 77 # M
					elif h < 22:
						code = 86 # V
					else:
						continue
					col = rock_lo.lerp(rock_hi, clampf(float(y) / float(maxi(1, stal_len)) * 0.85 + float(h) / 64.0, 0.0, 1.0))

				var di: int = y * c_count + x
				canvas.chars[di] = code
				canvas.fg[di] = col
		return

	# Étoiles fines et calmes (tous modes extérieurs sauf blizzard très dense)
	var star_stride: int = 3 if sky_mode == "blizzard" else (2 if sky_mode == "dead_woods" else 1)
	for i: int in range(0, stars.size(), star_stride):
		var st: Dictionary = stars[i]
		var sx: int = int(posmod((st["x"] as float) * float(c_count) - par_x * 0.25, float(c_count)))
		var sy: int = int((st["y"] as float) * float(maxi(1, sky_rows - 3)))
		if sy < 0 or sy >= sky_rows:
			continue
		var tw: float = 0.40 + 0.60 * sin(sim_time * (st["speed"] as float) * 0.7 + (st["phase"] as float))
		var col: Color = Color(0.18, 0.25, 0.38, 1.0).lerp(Color(0.68, 0.78, 0.94, 1.0), tw)
		var di: int = sy * c_count + sx
		canvas.chars[di] = st["code"] as int
		canvas.fg[di] = col

	# Bandes atmosphériques (aurore boréale douce, nuages sombres de bois mort, rafales blizzard, brume lac)
	var aurora_center: float = float(sky_rows) * 0.46
	var aurora_lo: Color = pal["aurora_lo"] as Color
	var aurora_hi: Color = pal["aurora_hi"] as Color
	var aurora_a: Color = pal["aurora_a"] as Color
	var aurora_b: Color = pal["aurora_b"] as Color
	var ridge_far_col: Color = pal["ridge_far"] as Color
	var ridge_mid_col: Color = pal["ridge_mid"] as Color
	var speed_mult: float = 2.0 if sky_mode == "blizzard" else (1.4 if sky_mode == "dead_woods" else 0.85)

	for x: int in range(c_count):
		var wx_p: float = float(x) + par_x
		var ridge_scale: float = 0.45 if sky_mode == "misty_lake" else (1.55 if sky_mode == "blizzard" else 1.0)
		var ridge_far_y: int
		if sky_mode == "blizzard":
			# Pics alpins acérés de haute montagne découpés sur le ciel sombre
			var peak_a: float = absf(sin(wx_p * 0.055 + 0.3)) * 5.2
			var peak_b: float = absf(cos(wx_p * 0.118 + 1.1)) * 2.8
			ridge_far_y = horizon_row - 2 - int(round(2.4 + peak_a + peak_b))
		else:
			ridge_far_y = horizon_row - 2 - int(round((2.6 + sin(wx_p * 0.040) * 2.0 + cos(wx_p * 0.095 + 0.7) * 1.1) * ridge_scale))
		var ridge_mid_y: int = horizon_row - 1 - int(round((1.1 + sin(wx_p * 0.062 + 2.0) * 0.9) * minf(1.2, ridge_scale)))

		var wave: float = sin(wx_p * 0.036 + sim_time * 0.07 * speed_mult) * 2.4 + cos(wx_p * 0.070 - sim_time * 0.04 * speed_mult) * 1.4
		var band_y: float = aurora_center + wave
		var y_lo: int = maxi(1, int(floor(band_y - 3.6)))
		var y_hi: int = mini(sky_rows, int(ceil(band_y + 3.6)))
		for y: int in range(y_lo, y_hi):
			if y >= ridge_far_y - 2:
				continue
			if ((x + origin_cx + y * 3) % 5) != 0:
				continue
			var dy_a: float = float(y) - band_y
			var band: float = exp(-(dy_a * dy_a) / 8.0)
			if band > 0.26:
				var shimmer: float = 0.50 + 0.40 * sin(wx_p * 0.09 + sim_time * 0.20 * speed_mult)
				var code: int
				if sky_mode == "blizzard":
					code = 47 if band > 0.52 else 45
				elif sky_mode == "dead_woods":
					code = 45 if band > 0.54 else 46
				else:
					code = 126 if band > 0.62 else (46 if band > 0.38 else 39)
				var col: Color = aurora_hi.lerp(aurora_b, band * shimmer * 0.85) if dy_a < -1.0 else aurora_lo.lerp(aurora_a, band * shimmer * 0.85)
				var di: int = y * c_count + x
				canvas.chars[di] = code
				canvas.fg[di] = col

		if ridge_far_y >= 0 and ridge_far_y < sky_rows:
			var df: int = ridge_far_y * c_count + x
			if sky_mode == "blizzard":
				var slope_next: float = absf(sin((wx_p + 1.0) * 0.055 + 0.3)) * 5.2 + absf(cos((wx_p + 1.0) * 0.118 + 1.1)) * 2.8
				var slope_curr: float = absf(sin(wx_p * 0.055 + 0.3)) * 5.2 + absf(cos(wx_p * 0.118 + 1.1)) * 2.8
				canvas.chars[df] = 47 if slope_next > slope_curr + 0.08 else (92 if slope_next < slope_curr - 0.08 else 94) # / \ ^
			else:
				canvas.chars[df] = 95 if ((x + origin_cx) & 1) == 0 else 45
			canvas.fg[df] = ridge_far_col
		if ridge_mid_y >= 0 and ridge_mid_y < sky_rows and ((x + origin_cx) % 4) == 0:
			var dm: int = ridge_mid_y * c_count + x
			canvas.chars[dm] = 46
			canvas.fg[dm] = ridge_mid_col

	# Lune hivernale douce tracée en dernier dans le haut du ciel (intérieur nettoyé, zéro caractère parasite)
	if (sky_mode == "night_aurora" or sky_mode == "misty_lake" or sky_mode == "dead_woods") and sky_rows >= 8:
		var moon_x: int = clampi(int(round(float(c_count) * 0.76 - par_x * 0.12)), 8, c_count - 12)
		var moon_y: int = clampi(int(round(float(sky_rows) * 0.18)), 2, sky_rows - 5)
		var moon_col: Color = Color(0.88, 0.94, 1.0, 1.0)
		var moon_halo: Color = Color(0.30, 0.42, 0.62, 1.0)
		if sky_mode == "dead_woods":
			# Lune pâle voilée par de fins nuages dans le ciel crépusculaire violet-ardoise
			var veiled_col: Color = Color(0.78, 0.78, 0.92, 1.0)
			var veil_col: Color = Color(0.34, 0.32, 0.50, 1.0)
			var veiled_art: PackedStringArray = PackedStringArray([
				"  .-.  ",
				" (~ ~) ",
				"  `-'  "
			])
			for my: int in range(veiled_art.size()):
				var line: String = veiled_art[my]
				for mx: int in range(line.length()):
					var ch: String = line.substr(mx, 1)
					var px: int = moon_x - 3 + mx
					var py: int = moon_y - 1 + my
					if ch == " ":
						if my == 1 and mx >= 2 and mx <= 4:
							canvas.clear_cell(px, py)
						continue
					canvas.put_str_char(px, py, ch, veil_col if ch == "~" else veiled_col)
			var cloud_drift: int = int(round(sin(sim_time * 0.35) * 2.0))
			canvas.put_str_char(moon_x - 5 + cloud_drift, moon_y, "-", veil_col)
			canvas.put_str_char(moon_x - 4 + cloud_drift, moon_y, "~", veil_col)
			canvas.put_str_char(moon_x + 4 + cloud_drift, moon_y + 1, "~", veil_col)
			canvas.put_str_char(moon_x + 5 + cloud_drift, moon_y + 1, "-", veil_col)
		elif sky_mode == "misty_lake":
			# Croissant de lune net sur la nuit pure du Lac Miroir
			var crescent_art: PackedStringArray = PackedStringArray([
				"  _.-  ",
				" (  (  ",
				"  `-'  "
			])
			for my: int in range(crescent_art.size()):
				var line: String = crescent_art[my]
				for mx: int in range(line.length()):
					var ch: String = line.substr(mx, 1)
					var px: int = moon_x - 3 + mx
					var py: int = moon_y - 1 + my
					if ch == " ":
						if my == 1 and mx >= 2 and mx <= 3:
							canvas.clear_cell(px, py)
						continue
					canvas.put_str_char(px, py, ch, moon_col)
			canvas.put_str_char(moon_x - 4, moon_y, ".", moon_halo)
			canvas.put_str_char(moon_x + 3, moon_y, ".", moon_halo)
		else:
			var moon_art: PackedStringArray = PackedStringArray([
				"  .-.  ",
				" (   ) ",
				"  `-'  "
			])
			for my: int in range(moon_art.size()):
				var line: String = moon_art[my]
				for mx: int in range(line.length()):
					var ch: String = line.substr(mx, 1)
					var px: int = moon_x - 3 + mx
					var py: int = moon_y - 1 + my
					if ch == " ":
						if my == 1 and mx >= 2 and mx <= 4:
							canvas.clear_cell(px, py)
						continue
					canvas.put_str_char(px, py, ch, moon_col)
			canvas.put_str_char(moon_x - 4, moon_y, ".", moon_halo)
			canvas.put_str_char(moon_x + 4, moon_y, ".", moon_halo)
