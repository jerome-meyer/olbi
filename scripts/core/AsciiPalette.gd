class_name AsciiPalette
extends RefCounted

## Centralise la typographie Neo-ASCII et les palettes chromatiques (froid extérieur / chaud intérieur).

const FONT_PATH: String = "res://assets/fonts/neo_ascii_font.tres"
const DEFAULT_FONT_SIZE: int = 15
const SMALL_FONT_SIZE: int = 14
const LARGE_FONT_SIZE: int = 16

# --- Palette extérieure (nuit hivernale, bleu nuit / blanc givré) ---
const COLD_BG: Color = Color(0.031, 0.051, 0.094, 1.0)
const COLD_GROUND_DETAIL: Color = Color(0.145, 0.215, 0.335, 0.72)
const COLD_TRAIL: Color = Color(0.275, 0.375, 0.525, 0.68)
const COLD_SNOW_FAR: Color = Color(0.36, 0.48, 0.66, 0.45)
const COLD_SNOW_MID: Color = Color(0.64, 0.76, 0.90, 0.70)
const COLD_SNOW_NEAR: Color = Color(0.86, 0.93, 1.0, 0.90)
const COLD_PINE_DARK: Color = Color(0.22, 0.34, 0.46, 1.0)
const COLD_PINE_MID: Color = Color(0.34, 0.48, 0.62, 1.0)
const COLD_PINE_FROST: Color = Color(0.66, 0.79, 0.92, 1.0)
const COLD_ROCK: Color = Color(0.32, 0.40, 0.52, 1.0)
const COLD_PLAYER: Color = Color(0.86, 0.93, 1.0, 1.0)
const COLD_FOOTPRINT: Color = Color(0.42, 0.54, 0.70, 0.52)
const COLD_TEXT: Color = Color(0.84, 0.91, 0.98, 1.0)
const COLD_MUTED: Color = Color(0.46, 0.58, 0.74, 1.0)
const COLD_GLOW_ACCENT: Color = Color(1.22, 1.38, 1.65, 1.0)

# --- Palette intérieure (refuge / terrier : ambre, ocre, brun chaud) ---
const WARM_BG: Color = Color(0.075, 0.045, 0.028, 1.0)
const WARM_WALL_DEEP: Color = Color(0.26, 0.16, 0.095, 1.0)
const WARM_WALL_OCHRE: Color = Color(0.49, 0.32, 0.18, 1.0)
const WARM_FLOOR_DETAIL: Color = Color(0.32, 0.21, 0.13, 0.75)
const WARM_ROOT: Color = Color(0.62, 0.41, 0.23, 1.0)
const WARM_FOX: Color = Color(0.90, 0.54, 0.24, 1.0)
const WARM_FOX_SLEEP_Z: Color = Color(0.92, 0.76, 0.52, 0.72)
const WARM_PLAYER: Color = Color(0.95, 0.87, 0.76, 1.0)
const WARM_TEXT: Color = Color(0.96, 0.89, 0.78, 1.0)
const WARM_MUTED: Color = Color(0.68, 0.52, 0.36, 1.0)
const WARM_GLOW_LANTERN: Color = Color(1.70, 1.12, 0.52, 1.0)
const WARM_GLOW_CLUE: Color = Color(1.42, 1.12, 0.68, 1.0)
const WARM_CLUE_READ: Color = Color(0.82, 0.68, 0.50, 1.0)

static var _cached_font: Font = null


static func get_font() -> Font:
	if _cached_font == null:
		_cached_font = load(FONT_PATH) as Font
	return _cached_font


static func style_label(label: Label, font_size: int = DEFAULT_FONT_SIZE, color: Color = COLD_TEXT) -> void:
	label.add_theme_font_override("font", get_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
