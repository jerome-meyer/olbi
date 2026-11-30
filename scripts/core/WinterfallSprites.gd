class_name WinterfallSprites
extends RefCounted

## Bibliothèque de sprites Pure-ASCII TrueColor :
## - Renard endormi (winterfall.py)
## - Deux personnages humains réalistes et distincts (Homme / Femme, 9 lignes, 6 frames + idle)
## - Silhouette sombre réaliste assortie (sans torche)

const MIRROR_MAP: Dictionary = {
	"/": "\\",
	"\\": "/",
	"[": "]",
	"]": "[",
	"(": ")",
	")": "(",
	"<": ">",
	">": "<",
	"{": "}",
	"}": "{",
	"`": "'",
	"'": "`"
}

# =============================================================================
# 1. RENARD ENDORMI EN BOULE (exact winterfall.py)
# =============================================================================
const FOX_COLORS: Dictionary = {
	"R": Color(0.851, 0.420, 0.153, 1.0), # #d96b27 roux cuivre vif
	"r": Color(0.722, 0.290, 0.078, 1.0), # #b84a14 roux profond
	"W": Color(0.898, 0.914, 0.941, 1.0), # #e5e9f0 blanc cassé (ventre/museau/queue)
	"D": Color(0.231, 0.157, 0.125, 1.0), # #3b2820 brun nuit (contours/yeux/truffe)
	"E": Color(0.961, 0.878, 0.725, 1.0)
}

const FOX_SLEEP_EXHALE_ART: PackedStringArray = [
	"   /\\   /\\        ",
	"  //\\\\_//\\\\       ",
	"  \\_     _/____   ",
	"   / - - \\     \\  ",
	"   \\_\\0/_/   /^^^]",
	"  /     '---'    ]",
	" (______________/ "
]

const FOX_SLEEP_INHALE_ART: PackedStringArray = [
	"   /\\   /\\        ",
	"  //\\\\_//\\\\  ___  ",
	"  \\_     _/_/   \\ ",
	"   / - - \\       \\",
	"   \\_\\0/_/   /^^^]",
	"  /     '---'    ]",
	" (______________/ "
]

const FOX_SLEEP_EXHALE_MASK: PackedStringArray = [
	"   RR   RR        ",
	"  DRRDRDRRD       ",
	"  RR     RRRRRR   ",
	"   R D D R     r  ",
	"   WWWDWWW   WWWWW",
	"  r     WWWWW    W",
	" DrrrrrrrrrrrrrrD "
]

const FOX_SLEEP_INHALE_MASK: PackedStringArray = [
	"   RR   RR        ",
	"  DRRDRDRRD  RRR  ",
	"  RR     RRRR   R ",
	"   R D D R       r",
	"   WWWDWWW   WWWWW",
	"  r     WWWWW    W",
	" DrrrrrrrrrrrrrrD "
]

static var _fox_hop_right: Array = []
static var _fox_hop_left: Array = []
static var _fox_wait_right: Array = []
static var _fox_wait_left: Array = []
static var _fox_sit_right: Array = []
static var _fox_sit_left: Array = []

# =============================================================================
# 2. PERSONNAGES HUMAINS RÉALISTES DISTINCTS (HOMME & FEMME, 9 lignes x 13 cols)
# Couleurs calibrées pour une lecture nette en HDR 2D sur fond bleu nuit #050916
# Zones masque :
#   H = Cheveux, K = Visage/peau, C = Écharpe/col, M = Contour manteau,
#   m = Texture/plis tissu, D = Ceinture/cuir, A = Bras/manche,
#   L = Pantalon/jambes, l = Texture pantalon, B = Bottes,
#   T = Manche torche, F = Flamme torche, I = Fond opaque intérieur
# =============================================================================
const WALKER_COLORS_HOMME: Dictionary = {
	"H": Color(0.760, 0.620, 0.500, 1.0), # Cheveux courts brun châtain lisible
	"K": Color(1.000, 0.885, 0.765, 1.0), # Profil visage peau chaude
	"C": Color(0.985, 0.955, 0.865, 1.0), # Col / écharpe laine ivoire chaleureuse
	"M": Color(0.765, 0.855, 0.965, 1.0), # Parka d'hiver bleu-clair bien détachée du sol
	"m": Color(0.585, 0.690, 0.825, 1.0), # Texture intérieure & boutonnage parka
	"D": Color(0.920, 0.680, 0.465, 1.0), # Ceinture cuir & boucle
	"A": Color(0.805, 0.895, 0.990, 1.0), # Manches / bras
	"T": Color(0.920, 0.645, 0.385, 1.0), # Manche bois torche
	"L": Color(0.660, 0.760, 0.895, 1.0), # Pantalon d'hiver
	"l": Color(0.520, 0.615, 0.745, 1.0), # Ombre intérieure pantalon
	"B": Color(0.855, 0.630, 0.450, 1.0), # Bottes cuir brun
	"F": Color(1.000, 0.718, 0.012, 1.0)  # Flamme torche
}

const WALKER_COLORS_FEMME: Dictionary = {
	"H": Color(0.960, 0.645, 0.475, 1.0), # Cheveux longs châtain-cuivré lumineux
	"K": Color(1.000, 0.900, 0.805, 1.0), # Profil visage doux
	"C": Color(1.000, 0.545, 0.445, 1.0), # Écharpe longue bordeaux/corail hivernal
	"M": Color(0.855, 0.925, 1.000, 1.0), # Long manteau cintré laine bleu-perle lumineux
	"m": Color(0.665, 0.765, 0.895, 1.0), # Plis & texture du manteau
	"D": Color(0.900, 0.590, 0.455, 1.0), # Ceinture fine
	"A": Color(0.885, 0.945, 1.000, 1.0), # Manches fines
	"T": Color(0.920, 0.645, 0.385, 1.0), # Manche bois torche
	"L": Color(0.650, 0.735, 0.865, 1.0), # Bas / jambes fines
	"l": Color(0.520, 0.600, 0.730, 1.0), # Ombre jambes
	"B": Color(0.880, 0.620, 0.480, 1.0), # Bottines cuir
	"F": Color(1.000, 0.718, 0.012, 1.0)  # Flamme torche
}

const TORCH_FLAME_GLYPHS: Array = [
	["*", "^"],
	["^", "~"],
	["~", "*"],
	["*", "*"],
	["^", "^"],
	[".", "*"]
]

static var _homme_frames_right: Array = []
static var _homme_frames_left: Array = []
static var _homme_idle_right: Array = []
static var _homme_idle_left: Array = []

static var _femme_frames_right: Array = []
static var _femme_frames_left: Array = []
static var _femme_idle_right: Array = []
static var _femme_idle_left: Array = []

static var _shadow_frames_right: Array = []
static var _shadow_frames_left: Array = []

# =============================================================================
# 3. LAPINS D'HIVER (exact winterfall.py : variantes snow & fawn, HOP 4f + SIT 2f)
# =============================================================================
const RABBIT_PALETTES: Dictionary = {
	"snow": {
		"W": Color(0.973, 0.984, 1.000, 1.0), # blanc neige éclatant
		"F": Color(0.769, 0.831, 0.918, 1.0), # duvet gris-perle lumineux
		"S": Color(0.478, 0.573, 0.714, 1.0), # contour bleu-ardoise net
		"K": Color(0.282, 0.337, 0.447, 1.0), # pointes d'oreilles sombres
		"P": Color(0.965, 0.667, 0.737, 1.0), # rose doux (oreilles / museau)
		"T": Color(1.000, 1.000, 1.000, 1.0), # pompon blanc pur
		"E": Color(1.000, 0.847, 0.525, 1.0), # éclat chaud dans l'œil
		"D": Color(0.439, 0.525, 0.659, 1.0)  # pattes ombrées
	},
	"fawn": {
		"W": Color(0.878, 0.714, 0.549, 1.0), # pelage beige-caramel chaleureux
		"F": Color(0.722, 0.549, 0.392, 1.0), # duvet noisette doux
		"S": Color(0.533, 0.376, 0.259, 1.0), # contour brun chaud
		"K": Color(0.431, 0.290, 0.188, 1.0), # pointes d'oreilles brun foncé
		"P": Color(0.957, 0.643, 0.682, 1.0), # rose doux (oreilles / museau)
		"T": Color(0.988, 0.996, 1.000, 1.0), # pompon blanc cotonneux
		"E": Color(1.000, 0.871, 0.557, 1.0), # éclat chaud dans l'œil
		"D": Color(0.439, 0.306, 0.212, 1.0)  # pattes brun chaud
	}
}

static var _rabbit_hop_right: Array = []
static var _rabbit_hop_left: Array = []
static var _rabbit_sit_right: Array = []
static var _rabbit_sit_left: Array = []

# =============================================================================
# 3b. CASTORS D'HIVER (Hutte des Castors : palette zones + flip_x + 2 postures)
# =============================================================================
const BEAVER_PALETTE: Dictionary = {
	"B": Color(0.665, 0.405, 0.220, 1.0), # pelage châtain chaud
	"b": Color(0.455, 0.265, 0.145, 1.0), # ombre dos & contours profonds
	"C": Color(0.845, 0.645, 0.425, 1.0), # duvet ventre & joues ocre doux
	"T": Color(0.305, 0.215, 0.165, 1.0), # queue plate sombre
	"t": Color(0.495, 0.365, 0.275, 1.0), # quadrillage queue
	"D": Color(0.240, 0.155, 0.105, 1.0), # truffe / yeux fermés
	"E": Color(1.000, 0.875, 0.545, 1.0), # éclat chaud dans l'œil
	"W": Color(0.955, 0.925, 0.845, 1.0), # petites incisives
	"P": Color(0.385, 0.235, 0.150, 1.0)  # pattes
}

static var _beaver_sit_right: Array = []
static var _beaver_sit_left: Array = []
static var _beaver_sleep_right: Array = []
static var _beaver_sleep_left: Array = []

# =============================================================================
# 3c. HERMINES D'HIVER (Niche des Hermines : pelage blanc #eef4ff, bout de queue noir #1b212e, yeux sombres vifs)
# =============================================================================
const ERMINE_PALETTE: Dictionary = {
	"W": Color(0.933, 0.957, 1.000, 1.0), # #eef4ff pelage blanc pur d'hiver
	"w": Color(0.755, 0.815, 0.915, 1.0), # duvet & ombres douces du pelage
	"K": Color(0.106, 0.129, 0.180, 1.0), # #1b212e bout de queue noir typique
	"k": Color(0.220, 0.265, 0.355, 1.0), # transition queue sombre lisible sur fond noir
	"E": Color(0.245, 0.305, 0.420, 1.0), # yeux sombres vifs
	"D": Color(0.175, 0.215, 0.300, 1.0), # truffe / yeux fermés
	"P": Color(0.925, 0.720, 0.765, 1.0)  # intérieur d'oreilles discret
}

static var _ermine_rest_right: Array = []
static var _ermine_rest_left: Array = []
static var _ermine_curious_right: Array = []
static var _ermine_curious_left: Array = []

# =============================================================================
# 3d. HARFANG DES NEIGES & OISEAUX D'HIVER (Sanctuaire du Vieux Clocher : masques + flip_x)
# =============================================================================
const SNOWY_OWL_PALETTE: Dictionary = {
	"W": Color(0.945, 0.960, 0.995, 1.0), # plumage blanc neige lumineux
	"w": Color(0.760, 0.790, 0.875, 1.0), # plumes poitrine & ombre douce
	"G": Color(0.460, 0.485, 0.580, 1.0), # taches gris-ardoise du harfang
	"Y": Color(0.985, 0.780, 0.240, 1.0), # yeux dorés ambre vifs
	"D": Color(0.240, 0.250, 0.320, 1.0), # bec / paupières closes / contours fins
	"C": Color(0.560, 0.440, 0.320, 1.0)  # serres sur la poutre
}

const FINCH_PALETTE: Dictionary = {
	"R": Color(0.880, 0.380, 0.310, 1.0), # poitrine rouge-corail doux (bouvreuil)
	"A": Color(0.930, 0.675, 0.295, 1.0), # poitrine ambre doux (mésange)
	"W": Color(0.920, 0.935, 0.970, 1.0), # joues / ventre clair
	"S": Color(0.365, 0.390, 0.480, 1.0), # dos & ailes gris-ardoise
	"K": Color(0.200, 0.215, 0.285, 1.0), # calotte & queue sombres
	"E": Color(0.980, 0.880, 0.560, 1.0), # éclat vif dans l'œil
	"B": Color(0.860, 0.720, 0.420, 1.0)  # petit bec
}

static var _snowy_owl_right: Array = []
static var _snowy_owl_left: Array = []
static var _finch_right: Array = []
static var _finch_left: Array = []

const OWL_FRAMES: Array = [
	[
		"\\   .-.   /",
		" \\_(o o)_/ ",
		"    `v'    "
	],
	[
		"    .-.    ",
		"---(o o)---",
		"    `v'    "
	],
	[
		"    .-.    ",
		"  _(o o)_  ",
		" /  `v'  \\ "
	]
]

# =============================================================================
# 4. CHALETS ENNEIGÉS (inspirés exactement de _draw_cabin dans winterfall.py)
# =============================================================================
const CHALET_CLOSED_ART: PackedStringArray = [
	"                   ___    ",
	"                  |:::|   ",
	"           /\\     |:::|   ",
	"         ./~*\\.___|:::|   ",
	"       ./*~*~*:*\\ |___|   ",
	"     ./~*:*~*:*~*\\.       ",
	"   ./:*~*:*~*:*~*:*\\.     ",
	" ./~*:*~*:*~*:*~*:*~*\\.   ",
	"/======================\\  ",
	"| == [##]  .--.  [##] ==| ",
	"| == [##]  | .|  [##] ==| ",
	"|__________|__|_________| "
]

const CHALET_CLOSED_MASK: PackedStringArray = [
	"                   CCC    ",
	"                  CCCCC   ",
	"           SS     CCCCC   ",
	"         SRSSRCCCCCCCCC   ",
	"       SRSSSSSSSS CCCCCC  ",
	"     SRSSSSSSSSSSRR       ",
	"   SRSSSSSSSSSSSSSSRR     ",
	" SRSSSSSSSSSSSSSSSSSSRR   ",
	"EEEEEEEEEEEEEEEEEEEEEEEE  ",
	"W LL FGGF  DDDD  FGGF LLW ",
	"W LL FGGF  DDDD  FGGF LLW ",
	"WWWWWWWWWWWDDDDWWWWWWWWWW "
]

const CHALET_OPEN_ART: PackedStringArray = [
	"                   ___    ",
	"                  |:::|   ",
	"           /\\     |:::|   ",
	"         ./~*\\.___|:::|   ",
	"       ./*~*~*:*\\ |___|   ",
	"     ./~*:*~*:*~*\\.       ",
	"   ./:*~*:*~*:*~*:*\\.     ",
	" ./~*:*~*:*~*:*~*:*~*\\.   ",
	"/======================\\  ",
	"| == [##]  .--.  [##] ==| ",
	"| == [##]  |*||  [##] ==| ",
	"|__________|*:|_________| "
]

const CHALET_OPEN_MASK: PackedStringArray = [
	"                   CCC    ",
	"                  CCCCC   ",
	"           SS     CCCCC   ",
	"         SRSSRCCCCCCCCC   ",
	"       SRSSSSSSSS CCCCCC  ",
	"     SRSSSSSSSSSSRR       ",
	"   SRSSSSSSSSSSSSSSRR     ",
	" SRSSSSSSSSSSSSSSSSSSRR   ",
	"EEEEEEEEEEEEEEEEEEEEEEEE  ",
	"W LL FGGF  DDDD  FGGF LLW ",
	"W LL FGGF  DOOD  FGGF LLW ",
	"WWWWWWWWWWWDOODWWWWWWWWWW "
]


static func _ensure_walker_frames() -> void:
	if not _homme_frames_right.is_empty():
		return

	# --- HOMME : tête 4 cols proportionnée, épaules larges carrées, parka texturée ceinturée, pantalon & bottes ---
	var homme_idle_raw: Array = [
		[
			"    .==.   ^ ",
			"    | .)   * ",
			"  /`----'\\ | ",
			" /| :..: |/| ",
			" || :..: | ' ",
			" |`--==--'|  ",
			"  | :||: |   ",
			"  | :||: |   ",
			"  |__||__|   "
		],
		[
			"    HHHH   F ",
			"    HIKK   F ",
			"  MCCCCCCM T ",
			" AMImmmmIAAT ",
			" AMImmmmIM T ",
			" MDDDDDDDDM  ",
			"  LIlLLlIL   ",
			"  LIlLLlIL   ",
			"  BBBBBBBB   "
		]
	]

	var homme_walk_raw: Array = [
		# Frame 0 : grande foulée, bras arrière balancé
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				" /| :..: |/| ",
				"/ | :..: | ' ",
				" |`--==--'\\  ",
				"  /:/  \\:\\   ",
				" /:/    \\:\\  ",
				"/_/      \\_\\ "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				" AMImmmmIAAT ",
				"A MImmmmIM T ",
				" MDDDDDDDDM  ",
				"  LlL  LlL   ",
				" LlL    LlL  ",
				"BBB      BBB "
			]
		],
		# Frame 1 : foulée intermédiaire
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				" /| :..: |/| ",
				" || :..: | ' ",
				" |`--==--'|  ",
				"  /:/  \\:\\   ",
				"  |:|  |:|   ",
				"  |_|  |_|   "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				" AMImmmmIAAT ",
				" AMImmmmIM T ",
				" MDDDDDDDDM  ",
				"  LlL  LlL   ",
				"  LlL  LlL   ",
				"  BBB  BBB   "
			]
		],
		# Frame 2 : passage central
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				"  | :..: |/| ",
				"  | :..: | ' ",
				" |`--==--'|  ",
				"   |:||:|    ",
				"   |:||:|    ",
				"   |_||_|    "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				"  MImmmmIAAT ",
				"  MImmmmIM T ",
				" MDDDDDDDDM  ",
				"   LlLLlL    ",
				"   LlLLlL    ",
				"   BBBBBB    "
			]
		],
		# Frame 3 : début foulée opposée, bras arrière avancé
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				"  | :..: |/| ",
				"  |\\:..: | ' ",
				" /`--==--'|  ",
				"  /:/||\\:\\   ",
				" /:/    \\:\\  ",
				"/_/      \\_\\ "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				"  MImmmmIAAT ",
				"  MAmmmmIM T ",
				" MDDDDDDDDM  ",
				"  LlLLlLlL   ",
				" LlL    LlL  ",
				"BBB      BBB "
			]
		],
		# Frame 4 : pleine foulée opposée
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				"  | :..: |/| ",
				" /| :..: | ' ",
				" /`--==--'\\  ",
				"  /:/  \\:\\   ",
				" /:/    \\:\\  ",
				"/_/      \\_\\ "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				"  MImmmmIAAT ",
				" AMImmmmIM T ",
				" MDDDDDDDDM  ",
				"  LlL  LlL   ",
				" LlL    LlL  ",
				"BBB      BBB "
			]
		],
		# Frame 5 : retour calme
		[
			[
				"    .==.   ^ ",
				"    | .)   * ",
				"  /`----'\\ | ",
				" /| :..: |/| ",
				" || :..: | ' ",
				" |`--==--'|  ",
				"  |:|  |:|   ",
				"  |:|  |:|   ",
				"  |_|  |_|   "
			],
			[
				"    HHHH   F ",
				"    HIKK   F ",
				"  MCCCCCCM T ",
				" AMImmmmIAAT ",
				" AMImmmmIM T ",
				" MDDDDDDDDM  ",
				"  LlL  LlL   ",
				"  LlL  LlL   ",
				"  BBB  BBB   "
			]
		]
	]

	var h_idle_art: PackedStringArray = _pad_lines(homme_idle_raw[0] as Array)
	var h_idle_msk: PackedStringArray = _pad_lines(homme_idle_raw[1] as Array)
	_homme_idle_right = [h_idle_art, h_idle_msk]
	_homme_idle_left = [flip_x_lines(h_idle_art), flip_x_mask(h_idle_msk)]

	for pair: Variant in homme_walk_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_homme_frames_right.append([art, msk])
		_homme_frames_left.append([flip_x_lines(art), flip_x_mask(msk)])

	# --- FEMME : longs cheveux ondulés, écharpe flottante, taille cintrée, long manteau évasé texturé ---
	var femme_idle_raw: Array = [
		[
			"    .~~.   ^ ",
			"   (( .)   * ",
			" ~/`==='\\  | ",
			" ((|.:.| \\/| ",
			"  ~\\|.:|   ' ",
			"   / :: \\    ",
			"  /..::..\\   ",
			"    |  |     ",
			"   _|  |_    "
		],
		[
			"    HHHH   F ",
			"   HHIKK   F ",
			" CMCCCCCM  T ",
			" HHMmmmM AAT ",
			"  HHMmmm A T ",
			"   MImmIM    ",
			"  MmmmmmMM   ",
			"    L  L     ",
			"   BB  BB    "
		]
	]

	var femme_walk_raw: Array = [
		# Frame 0 : foulée gracieuse, longs cheveux & écharpe flottant derrière
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				"~~/`==='\\  | ",
				"(( |.:.| \\/| ",
				" ~ \\|.:|   ' ",
				"   / :: \\    ",
				"  /..::..\\   ",
				"  / /  \\ \\   ",
				" /_/    \\_\\  "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				"CCMCCCMCM  T ",
				"HH MmmmM AAT ",
				" H HMmmm A T ",
				"   MImmIM    ",
				"  MmmmmmMM   ",
				"  LIL  LIL   ",
				" BBB    BBB  "
			]
		],
		# Frame 1 : foulée souple
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				" ~/`==='\\  | ",
				" ((|.:.| \\/| ",
				"  ~\\|.:|   ' ",
				"   / :: \\    ",
				"  /..::..\\   ",
				"   / |  \\    ",
				"  /_|  |_\\   "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				" CMCCCCCM  T ",
				" HHMmmmM AAT ",
				"  HHMmmm A T ",
				"   MImmIM    ",
				"  MmmmmmMM   ",
				"   LIL  L    ",
				"  BBB  BBB   "
			]
		],
		# Frame 2 : passage central fin
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				" ~/`==='\\  | ",
				" ((|.:.| \\/| ",
				"  ~\\|.:|   ' ",
				"   | :: |    ",
				"   |.::.|    ",
				"    |  |     ",
				"    |__|     "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				" CMCCCCCM  T ",
				" HHMmmmM AAT ",
				"  HHMmmm A T ",
				"   MImmIM    ",
				"   MmmmmM    ",
				"    L  L     ",
				"    BBBB     "
			]
		],
		# Frame 3 : envolée d'écharpe & manteau
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				"~~/`==='\\  | ",
				"(( |.:.| \\/| ",
				"  ~\\|.:|   ' ",
				"   / :: \\    ",
				"  /..::..\\   ",
				"   / /  \\    ",
				"  /_/    \\_  "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				"CCMCCCMCM  T ",
				"HH MmmmM AAT ",
				"  HHMmmm A T ",
				"   MImmIM    ",
				"  MmmmmmMM   ",
				"   LIL  L    ",
				"  BBB    BB  "
			]
		],
		# Frame 4 : pleine foulée opposée, manteau évasé
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				"~~/`==='\\  | ",
				"(( |.:.| \\/| ",
				" ~ \\|.:|   ' ",
				"  /  ::  \\   ",
				" /...::...\\  ",
				"  / /  \\ \\   ",
				" /_/    \\_\\  "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				"CCMCCCMCM  T ",
				"HH MmmmM AAT ",
				" H HMmmm A T ",
				"  MIImmIIM   ",
				" MmmmmmmmmM  ",
				"  LIL  LIL   ",
				" BBB    BBB  "
			]
		],
		# Frame 5 : retour calme
		[
			[
				"    .~~.   ^ ",
				"   (( .)   * ",
				" ~/`==='\\  | ",
				" ((|.:.| \\/| ",
				"  ~\\|.:|   ' ",
				"   / :: \\    ",
				"  /..::..\\   ",
				"   | || |    ",
				"   |_||_|    "
			],
			[
				"    HHHH   F ",
				"   HHIKK   F ",
				" CMCCCCCM  T ",
				" HHMmmmM AAT ",
				"  HHMmmm A T ",
				"   MImmIM    ",
				"  MmmmmmMM   ",
				"   L LL L    ",
				"   BBBBBB    "
			]
		]
	]

	var f_idle_art: PackedStringArray = _pad_lines(femme_idle_raw[0] as Array)
	var f_idle_msk: PackedStringArray = _pad_lines(femme_idle_raw[1] as Array)
	_femme_idle_right = [f_idle_art, f_idle_msk]
	_femme_idle_left = [flip_x_lines(f_idle_art), flip_x_mask(f_idle_msk)]

	for pair: Variant in femme_walk_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_femme_frames_right.append([art, msk])
		_femme_frames_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_walker_frame(facing_right: bool, moving: bool, frame_idx: int, gender: String = "homme") -> Array:
	_ensure_walker_frames()
	var is_femme: bool = gender == "femme"
	if not moving:
		if is_femme:
			return _femme_idle_right if facing_right else _femme_idle_left
		return _homme_idle_right if facing_right else _homme_idle_left
	var frames_r: Array = _femme_frames_right if is_femme else _homme_frames_right
	var frames_l: Array = _femme_frames_left if is_femme else _homme_frames_left
	var idx: int = posmod(frame_idx, frames_r.size())
	return frames_r[idx] if facing_right else frames_l[idx]


static func get_walker_palette(gender: String) -> Dictionary:
	return WALKER_COLORS_FEMME if gender == "femme" else WALKER_COLORS_HOMME


static func _ensure_shadow_frames() -> void:
	if not _shadow_frames_right.is_empty():
		return

	# Silhouette sombre humaine silencieuse sans torche (9 lignes assorties aux nouveaux personnages)
	var raw: Array = [
		[
			"   .==.    ",
			"   |  )    ",
			" /`----'\\  ",
			"/| :..: |\\ ",
			" | :..: |  ",
			"  / :: \\   ",
			" /:/  \\:\\  ",
			"/:/    \\:\\ ",
			"/_/    \\_\\ "
		],
		[
			"   .==.    ",
			"   |  )    ",
			" /`----'\\  ",
			" | :..: |  ",
			" | :..: |  ",
			" | :..: |  ",
			"  |:||:|   ",
			"  |:||:|   ",
			"  |_||_|   "
		],
		[
			"   .==.    ",
			"   |  )    ",
			" /`----'\\  ",
			" |\\:..: |  ",
			" | :..: |\\ ",
			"  / :: \\   ",
			" /:/  \\:\\  ",
			" /:/  \\:\\  ",
			"/_/    \\_\\ "
		],
		[
			"   .==.    ",
			"   |  )    ",
			" /`----'\\  ",
			"/| :..: |  ",
			" | :..: |  ",
			" | :..: |  ",
			"  |:||:|   ",
			"  |:||:|   ",
			"  |_||_|   "
		]
	]

	for art_raw: Variant in raw:
		var padded: PackedStringArray = _pad_lines(art_raw as Array)
		_shadow_frames_right.append(padded)
		_shadow_frames_left.append(flip_x_lines(padded))


static func get_shadow_figure_frame(facing_right: bool, frame_idx: int) -> PackedStringArray:
	_ensure_shadow_frames()
	var idx: int = posmod(frame_idx, _shadow_frames_right.size())
	return _shadow_frames_right[idx] if facing_right else _shadow_frames_left[idx]


static func _ensure_rabbit_frames() -> void:
	if not _rabbit_hop_right.is_empty():
		return

	var hop_raw: Array = [
		[
			[
				"                ",
				"      (\\ (\\     ",
				"       \\\\ \\\\    ",
				"    .---\\ \\--.  ",
				"  ./ :wwww:: *\\ ",
				" (@) :wwwwww =)>",
				"  \\__:wwwww/ /  ",
				"  (_____/ /_/   "
			],
			[
				"                ",
				"      KP KP     ",
				"       SP SP    ",
				"    SSSSW SSSS  ",
				"  SS FFFFFFF EW ",
				" TTT FFFFFFF PPW",
				"  SSSFFFFFFS D  ",
				"  DDDDDDD DDD   "
			]
		],
		[
			[
				"       (\\ (\\    ",
				"        \\\\ \\\\   ",
				"      .--\\ \\-.  ",
				"   ./ :wwww: *\\ ",
				"  (@) :wwwww =)>",
				"    \\:wwww/ \\_\\ ",
				"    /_/         ",
				"                "
			],
			[
				"       KP KP    ",
				"        SP SP   ",
				"      SSSW SSS  ",
				"   SS FFFFFF EW ",
				"  TTT FFFFFF PPW",
				"    SSFFFFS DDD ",
				"    DDD         ",
				"                "
			]
		],
		[
			[
				"      (\\ (\\     ",
				"       \\\\ \\\\    ",
				"   .----\\ \\--.  ",
				" (@) :wwww:: *\\ ",
				"   \\_:wwwwww =)>",
				"   //      \\_\\_ ",
				"                ",
				"                "
			],
			[
				"      KP KP     ",
				"       SP SP    ",
				"   SSSSSW SSSS  ",
				" TTT FFFFFFF EW ",
				"   SSFFFFFFF PPW",
				"   DD      DDDD ",
				"                ",
				"                "
			]
		],
		[
			[
				"                ",
				"       (\\ (\\    ",
				"        \\\\ \\\\   ",
				"    .---\\ \\--.  ",
				"  ./ :wwww:: *\\ ",
				" (@) :wwwwww =)>",
				"   \\_:wwww/ | | ",
				"   /_//    /_/  "
			],
			[
				"                ",
				"       KP KP    ",
				"        SP SP   ",
				"    SSSSW SSSS  ",
				"  SS FFFFFFF EW ",
				" TTT FFFFFFF PPW",
				"   SSFFFFFS D D ",
				"   DDDD    DDD  "
			]
		]
	]

	var sit_raw: Array = [
		[
			[
				"       /\\ /\\    ",
				"       || ||    ",
				"       || ||    ",
				"     ./ `-' \\.  ",
				"   ./ :wwww: *\\ ",
				"  (@) :wwwww =)>",
				"   \\__:wwww/ /  ",
				"   (_____/\\_\\   "
			],
			[
				"       KK KK    ",
				"       SP SP    ",
				"       WP WP    ",
				"     SS WWW SS  ",
				"   SS FFFFFF EW ",
				"  TTT FFFFFF PPW",
				"   SSSFFFFFS D  ",
				"   DDDDDDDDDD   "
			]
		],
		[
			[
				"      (\\  /\\    ",
				"       \\\\ ||    ",
				"        \\ ||    ",
				"     ./ `-' \\.  ",
				"   ./ :wwww: *\\ ",
				"  (@) :wwwww ->)",
				"   \\__:wwww/ /  ",
				"   (_____/\\_\\   "
			],
			[
				"      KP  KK    ",
				"       SP SP    ",
				"        W WP    ",
				"     SS WWW SS  ",
				"   SS FFFFFF EW ",
				"  TTT FFFFFF PPW",
				"   SSSFFFFFS D  ",
				"   DDDDDDDDDD   "
			]
		]
	]

	for pair: Variant in hop_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_rabbit_hop_right.append([art, msk])
		_rabbit_hop_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in sit_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_rabbit_sit_right.append([art, msk])
		_rabbit_sit_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_rabbit_frame(facing_right: bool, hopping: bool, frame_idx: int) -> Array:
	_ensure_rabbit_frames()
	if hopping:
		var idx_h: int = posmod(frame_idx, _rabbit_hop_right.size())
		return _rabbit_hop_right[idx_h] if facing_right else _rabbit_hop_left[idx_h]
	var idx_s: int = posmod(frame_idx, _rabbit_sit_right.size())
	return _rabbit_sit_right[idx_s] if facing_right else _rabbit_sit_left[idx_s]


static func get_rabbit_palette(variant: String) -> Dictionary:
	return RABBIT_PALETTES.get(variant, RABBIT_PALETTES["snow"]) as Dictionary


static func _ensure_beaver_frames() -> void:
	if not _beaver_sit_right.is_empty():
		return

	var sit_raw: Array = [
		[
			[
				"          .-.      ",
				"        .'o  `.    ",
				"       / :::: *\\   ",
				"  .---/ :::::  =)> ",
				" (###| ::::::: \"\"  ",
				"  `--\\ ::::::: /   ",
				"      (____/\\_\\    "
			],
			[
				"          BBB      ",
				"        BBb  BB    ",
				"       B CCCC EB   ",
				"  TTTTB CCCCC  DDD ",
				" TtttT CCCCCCC WW  ",
				"  TTTT CCCCCCC b   ",
				"      PPPPPPPPP    "
			]
		],
		[
			[
				"                   ",
				"          .-.      ",
				"        .'o  `.    ",
				"  .---./ :::: *\\   ",
				" (###| ::::::: =)> ",
				"  `--\\ ::::::: \"\"  ",
				"      (____/\\_\\    "
			],
			[
				"                   ",
				"          BBB      ",
				"        BBb  BB    ",
				"  TTTTBB CCCC EB   ",
				" TtttT CCCCCCC DDD ",
				"  TTTT CCCCCCC WW  ",
				"      PPPPPPPPP    "
			]
		]
	]

	var sleep_raw: Array = [
		[
			[
				"                   ",
				"     .-------.     ",
				"   .' ::::::: `.   ",
				"  /  / - - \\ :: \\  ",
				" (###\\__w__/ :: /  ",
				"  `---\\________/   "
			],
			[
				"                   ",
				"     BBBBBBBBB     ",
				"   BB CCCCCCC BB   ",
				"  B  B D D B CC B  ",
				" TtttBbbWbbB CC b  ",
				"  TTTTbbbbbbbbbb   "
			]
		],
		[
			[
				"      .-----.      ",
				"    .' ::::: `.    ",
				"   /  :::::::  \\   ",
				"  /  / - - \\ :: \\  ",
				" (###\\__w__/ :: /  ",
				"  `---\\________/   "
			],
			[
				"      BBBBBBB      ",
				"    BB CCCCC BB    ",
				"   B  CCCCCCC  B   ",
				"  B  B D D B CC B  ",
				" TtttBbbWbbB CC b  ",
				"  TTTTbbbbbbbbbb   "
			]
		]
	]

	for pair: Variant in sit_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_beaver_sit_right.append([art, msk])
		_beaver_sit_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in sleep_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_beaver_sleep_right.append([art, msk])
		_beaver_sleep_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_beaver_frame(facing_right: bool, sleeping: bool, frame_idx: int) -> Array:
	_ensure_beaver_frames()
	if sleeping:
		var idx_sl: int = posmod(frame_idx, _beaver_sleep_right.size())
		return _beaver_sleep_right[idx_sl] if facing_right else _beaver_sleep_left[idx_sl]
	var idx_st: int = posmod(frame_idx, _beaver_sit_right.size())
	return _beaver_sit_right[idx_st] if facing_right else _beaver_sit_left[idx_st]


static func get_beaver_palette() -> Dictionary:
	return BEAVER_PALETTE


static func _ensure_ermine_frames() -> void:
	if not _ermine_rest_right.is_empty():
		return

	# Hermine 1 : allongée près de la source chaude, respirant lentement (corps fin + queue à bout noir)
	var rest_raw: Array = [
		[
			[
				"                    ",
				"          (\\ (\\     ",
				"      .--'  `--'\\   ",
				"   .-' ::::  - - )  ",
				" (##~ ::::::::: w'  ",
				"  `--\\_________/    "
			],
			[
				"                    ",
				"          WP WP     ",
				"      WWWW  WWWWWW  ",
				"   WWW wwww  D D W  ",
				" KkkW wwwwwwwww DW  ",
				"  KKkWWWWWWWWWWW    "
			]
		],
		[
			[
				"          (\\ (\\     ",
				"      .---' `--'\\   ",
				"    .' ::::  - - )  ",
				"  .-'  :::::::: w'  ",
				" (##~ :::::::::/    ",
				"  `--\\________/     "
			],
			[
				"          WP WP     ",
				"      WWWWW WWWWWW  ",
				"    WW wwww  D D W  ",
				"  WWW  wwwwwwww DW  ",
				" KkkW wwwwwwwwwW    ",
				"  KKkWWWWWWWWWW     "
			]
		]
	]

	# Hermine 2 : redressée et curieuse, jetant des coups d'œil (museau vif, corps souple, queue noire)
	var curious_raw: Array = [
		[
			[
				"         (\\ (\\      ",
				"        / 'o o\\     ",
				"        \\  =w=/     ",
				"         |:::|      ",
				"       ./ ::: \\.    ",
				"  (##~'  :::::  \\   ",
				"   `--\\___/  \\__/   "
			],
			[
				"         WP WP      ",
				"        W WE EW     ",
				"        W  WDWW     ",
				"         WwwwW      ",
				"       WW www WW    ",
				"  KkkWW  wwwww  W   ",
				"   KKkWWWW   WWWW   "
			]
		],
		[
			[
				"          (\\ (\\     ",
				"         / o o'\\    ",
				"         \\ =w= /    ",
				"         |:::|      ",
				"       ./ ::: \\.    ",
				"  (##~'  :::::  \\   ",
				"   `--\\___/  \\__/   "
			],
			[
				"          WP WP     ",
				"         W E EWW    ",
				"         W WDW W    ",
				"         WwwwW      ",
				"       WW www WW    ",
				"  KkkWW  wwwww  W   ",
				"   KKkWWWW   WWWW   "
			]
		]
	]

	for pair: Variant in rest_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_ermine_rest_right.append([art, msk])
		_ermine_rest_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in curious_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_ermine_curious_right.append([art, msk])
		_ermine_curious_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_ermine_frame(facing_right: bool, resting: bool, frame_idx: int) -> Array:
	_ensure_ermine_frames()
	if resting:
		var idx_r: int = posmod(frame_idx, _ermine_rest_right.size())
		return _ermine_rest_right[idx_r] if facing_right else _ermine_rest_left[idx_r]
	var idx_c: int = posmod(frame_idx, _ermine_curious_right.size())
	return _ermine_curious_right[idx_c] if facing_right else _ermine_curious_left[idx_c]


static func get_ermine_palette() -> Dictionary:
	return ERMINE_PALETTE


static func _ensure_sanctuary_bird_frames() -> void:
	if not _snowy_owl_right.is_empty():
		return

	# Grand harfang des neiges perché sur une poutre (3 frames : veille calme, clignement doux, léger tour de tête)
	var owl_raw: Array = [
		[
			[
				"     .-----.     ",
				"    / (o) (o)\\   ",
				"   |    \\v/   |  ",
				"  / :w: ::: :w:\\ ",
				" | :w:w:::::w:w:|",
				"  \\ ::w:::::w::/ ",
				"   `\\  :::  /'   ",
				"     \"\"   \"\"     "
			],
			[
				"     WWWWWWW     ",
				"    W WYW WYW W  ",
				"   W    DDD   W  ",
				"  W GWG www GWGW ",
				" W GWGWwwwwwGWGWW",
				"  W wwGwwwwwGwwW ",
				"   WW  www  WW   ",
				"     CC   CC     "
			]
		],
		[
			[
				"     .-----.     ",
				"    /  -   - \\   ",
				"   |    \\v/   |  ",
				"  / :w: ::: :w:\\ ",
				" | :w:w:::::w:w:|",
				"  \\ ::w:::::w::/ ",
				"   `\\  :::  /'   ",
				"     \"\"   \"\"     "
			],
			[
				"     WWWWWWW     ",
				"    W  D   D  W  ",
				"   W    DDD   W  ",
				"  W GWG www GWGW ",
				" W GWGWwwwwwGWGWW",
				"  W wwGwwwwwGwwW ",
				"   WW  www  WW   ",
				"     CC   CC     "
			]
		],
		[
			[
				"      .-----.    ",
				"     /(o) (o) \\  ",
				"    |   \\v/    | ",
				"  / :w: ::: :w:\\ ",
				" | :w:w:::::w:w:|",
				"  \\ ::w:::::w::/ ",
				"   `\\  :::  /'   ",
				"     \"\"   \"\"     "
			],
			[
				"      WWWWWWW    ",
				"     WWYW WYW W  ",
				"    W   DDD    W ",
				"  W GWG www GWGW ",
				" W GWGWwwwwwGWGWW",
				"  W wwGwwwwwGwwW ",
				"   WW  www  WW   ",
				"     CC   CC     "
			]
		]
	]

	# Petits oiseaux d'hiver (mésanges/bouvreuils) blottis dans le nid (2 frames douces)
	var finch_raw: Array = [
		[
			[
				"    .---.   ",
				"  ./ : * \\> ",
				" =|:::RR:|  ",
				"   `-----'  "
			],
			[
				"    KKKKK   ",
				"  SS W E KB ",
				" KSSSSRRRS  ",
				"   WWWWWWW  "
			]
		],
		[
			[
				"     .---.  ",
				"  .-/ : *\\> ",
				" =|:::RR:|  ",
				"   `-----'  "
			],
			[
				"     KKKKK  ",
				"  SSW W EKB ",
				" KSSSSRRRS  ",
				"   WWWWWWW  "
			]
		]
	]

	for pair: Variant in owl_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_snowy_owl_right.append([art, msk])
		_snowy_owl_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in finch_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_finch_right.append([art, msk])
		_finch_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_snowy_owl_frame(facing_right: bool, frame_idx: int) -> Array:
	_ensure_sanctuary_bird_frames()
	var idx: int = posmod(frame_idx, _snowy_owl_right.size())
	return _snowy_owl_right[idx] if facing_right else _snowy_owl_left[idx]


static func get_snowy_owl_palette() -> Dictionary:
	return SNOWY_OWL_PALETTE


static func get_finch_frame(facing_right: bool, frame_idx: int) -> Array:
	_ensure_sanctuary_bird_frames()
	var idx: int = posmod(frame_idx, _finch_right.size())
	return _finch_right[idx] if facing_right else _finch_left[idx]


static func get_finch_palette(amber_variant: bool = false) -> Dictionary:
	if not amber_variant:
		return FINCH_PALETTE
	var pal: Dictionary = FINCH_PALETTE.duplicate()
	pal["R"] = FINCH_PALETTE["A"]
	return pal


static func get_owl_frame(frame_idx: int) -> PackedStringArray:
	var idx: int = posmod(frame_idx, OWL_FRAMES.size())
	return PackedStringArray(OWL_FRAMES[idx] as Array)


static func _ensure_fox_guide_frames() -> void:
	if not _fox_hop_right.is_empty():
		return

	# Petit renard roux vif (6 lignes x 16 cols) : bonds légers dans la neige (4 frames)
	var hop_raw: Array = [
		[
			[
				"          /\\ /\\ ",
				"         /..*.\\>",
				"  .--..-':::::' ",
				" (~~~):::::::: /",
				"  `--' / /  \\ \\ ",
				"      /_/    \\_\\"
			],
			[
				"          DR DR ",
				"         DRREWRD",
				"  WWWWRRRRRRRRR ",
				" WWWWWrrrrrrrRR ",
				"  WWWW D D  D D ",
				"      DDD    DDD"
			]
		],
		[
			[
				"           /\\ /\\",
				"   .--.   /..*.\\",
				"  (~~~)`-':::::>",
				"   `--':::::::/ ",
				"      / /   \\_\\ ",
				"     /_/        "
			],
			[
				"           DR DR",
				"   WWWW   DRREWR",
				"  WWWWWRRRRRRRRD",
				"   WWWWrrrrrrrR ",
				"      D D   DDD ",
				"     DDD        "
			]
		],
		[
			[
				"          /\\ /\\ ",
				" .--.    /..*.\\>",
				"(~~~)`--':::::' ",
				" `--':::::::::\\ ",
				"     //     \\_\\ ",
				"                "
			],
			[
				"          DR DR ",
				" WWWW    DRREWRD",
				"WWWWWRRRRRRRRRR ",
				" WWWWrrrrrrrrrR ",
				"     DD     DDD ",
				"                "
			]
		],
		[
			[
				"          /\\ /\\ ",
				"         /..*.\\>",
				"  .--..-':::::' ",
				" (~~~)::::::::| ",
				"  `--'  ||   || ",
				"        ||   || "
			],
			[
				"          DR DR ",
				"         DRREWRD",
				"  WWWWRRRRRRRRR ",
				" WWWWWrrrrrrrrR ",
				"  WWWW  DD   DD ",
				"        DD   DD "
			]
		]
	]

	# Renard qui attend le joueur (alerte, queue qui ondule doucement, oreilles dressées — 2 frames)
	var wait_raw: Array = [
		[
			[
				"         /\\ /\\  ",
				"        /..*.\\> ",
				"   .--.':::::'  ",
				"  (~~~)::::::|  ",
				"   `--'| :| ||  ",
				"       |_||_||  "
			],
			[
				"         DR DR  ",
				"        DRREWRD ",
				"   WWWWRRRRRRR  ",
				"  WWWWWrrrrrrR  ",
				"   WWWWDRRD DD  ",
				"       DDDDDDD  "
			]
		],
		[
			[
				"         /\\ /\\  ",
				"  .--.  /..*.\\> ",
				" (~~~)`':::::'  ",
				"  `--' ::::::|  ",
				"       | :| ||  ",
				"       |_||_||  "
			],
			[
				"         DR DR  ",
				"  WWWW  DRREWRD ",
				" WWWWWRRRRRRRR  ",
				"  WWWW rrrrrrR  ",
				"       DRRD DD  ",
				"       DDDDDDD  "
			]
		]
	]

	# Renard assis calmement dans la neige une fois le joueur guidé jusqu'au wagon (2 frames)
	var sit_raw: Array = [
		[
			[
				"        /\\ /\\   ",
				"       /..*.\\>  ",
				"      /::::~~/  ",
				"  .--|::::::|   ",
				" (~~~|::::::|   ",
				"  `--\\__||__|   "
			],
			[
				"        DR DR   ",
				"       DRREWRD  ",
				"      RRRRWWWR  ",
				"  WWWWRRRrrrR   ",
				" WWWWWRRRrrrR   ",
				"  WWWWDDDDDDD   "
			]
		],
		[
			[
				"        /\\ /\\   ",
				"       /..-.\\>  ",
				"      /::::~~/  ",
				"  .--|::::::|   ",
				" (~~~|::::::|   ",
				"  `--\\__||__|   "
			],
			[
				"        DR DR   ",
				"       DRRDWRD  ",
				"      RRRRWWWR  ",
				"  WWWWRRRrrrR   ",
				" WWWWWRRRrrrR   ",
				"  WWWWDDDDDDD   "
			]
		]
	]

	for pair: Variant in hop_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_fox_hop_right.append([art, msk])
		_fox_hop_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in wait_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_fox_wait_right.append([art, msk])
		_fox_wait_left.append([flip_x_lines(art), flip_x_mask(msk)])

	for pair: Variant in sit_raw:
		var arr_pair: Array = pair as Array
		var art: PackedStringArray = _pad_lines(arr_pair[0] as Array)
		var msk: PackedStringArray = _pad_lines(arr_pair[1] as Array)
		_fox_sit_right.append([art, msk])
		_fox_sit_left.append([flip_x_lines(art), flip_x_mask(msk)])


static func get_fox_guide_frame(facing_right: bool, state: String, frame_idx: int) -> Array:
	_ensure_fox_guide_frames()
	match state:
		"hop":
			var idx_h: int = posmod(frame_idx, _fox_hop_right.size())
			return _fox_hop_right[idx_h] if facing_right else _fox_hop_left[idx_h]
		"sit":
			var idx_s: int = posmod(frame_idx, _fox_sit_right.size())
			return _fox_sit_right[idx_s] if facing_right else _fox_sit_left[idx_s]
		_:
			var idx_w: int = posmod(frame_idx, _fox_wait_right.size())
			return _fox_wait_right[idx_w] if facing_right else _fox_wait_left[idx_w]


static func _pad_lines(lines: Array) -> PackedStringArray:
	var max_w: int = 0
	for l: Variant in lines:
		max_w = maxi(max_w, str(l).length())
	var out: PackedStringArray = PackedStringArray()
	for l: Variant in lines:
		var s: String = str(l)
		while s.length() < max_w:
			s += " "
		out.append(s)
	return out


static func flip_x_lines(lines: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for line: String in lines:
		var rev: String = ""
		for i: int in range(line.length() - 1, -1, -1):
			var ch: String = line.substr(i, 1)
			rev += str(MIRROR_MAP.get(ch, ch))
		out.append(rev)
	return out


static func flip_x_mask(lines: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for line: String in lines:
		var rev: String = ""
		for i: int in range(line.length() - 1, -1, -1):
			rev += line.substr(i, 1)
		out.append(rev)
	return out
