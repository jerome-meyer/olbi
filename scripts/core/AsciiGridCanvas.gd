class_name AsciiGridCanvas
extends Node2D

## Moteur de rendu Pure-ASCII TrueColor natif (méthode winterfall.py) :
## Grille de caractères monospace nets sur fond uni sombre, zéro fond par cellule, zéro bloc Unicode.
## Utilise un atlas natif généré depuis la SystemFont (TextServer) + rendu GPU en 1 draw call
## pour tenir 165+ FPS constants, plus une couche flottante sous-pixel pour le voyageur.

const CELL_PRESETS: Array[Dictionary] = [
	{"id": "fine", "w": 6.0, "h": 12.0, "font_size": 11},
	{"id": "standard", "w": 7.0, "h": 13.0, "font_size": 12},
	{"id": "retro", "w": 9.0, "h": 18.0, "font_size": 15}
]

const GRID_SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D glyph_atlas : filter_linear, repeat_disable;
uniform sampler2D char_tex : filter_nearest, repeat_disable;
uniform sampler2D color_tex : filter_nearest, repeat_disable;
uniform vec2 grid_size;

void fragment() {
	vec2 cell_f = UV * grid_size;
	ivec2 cell_i = clamp(ivec2(floor(cell_f)), ivec2(0), ivec2(grid_size) - ivec2(1));
	vec2 local_uv = fract(cell_f);

	int code = int(round(texelFetch(char_tex, cell_i, 0).r * 255.0));
	if (code <= 32 || code > 126) {
		discard;
	}
	int slot = code - 32;
	vec2 atlas_cell = vec2(float(slot & 15), float(slot >> 4));
	vec2 atlas_uv = (atlas_cell + local_uv) / vec2(16.0, 6.0);
	float raw_alpha = texture(glyph_atlas, atlas_uv).r;
	if (raw_alpha <= 0.008) {
		discard;
	}
	float alpha = pow(raw_alpha, 0.72);
	vec4 fg = texelFetch(color_tex, cell_i, 0);
	COLOR = vec4(fg.rgb, alpha * fg.a);
}
"""

@export var bg_color: Color = Color(0.020, 0.035, 0.086, 1.0) # #050916 (render_loop.py bg_rgb=(5,9,22))
@export var default_preset_index: int = 1

var active_biome_profile: Dictionary = {}
var cell_w: float = 7.0
var cell_h: float = 13.0
var font_size: int = 12
var cols: int = 185
var rows: int = 58

var chars: PackedInt32Array = PackedInt32Array()
var fg: PackedColorArray = PackedColorArray()
var fg_mask: PackedByteArray = PackedByteArray()
var mark_foreground: bool = false

# Décalage sous-cellule (pixels) pour un défilement caméra parfaitement fluide à 165+ FPS
var subpixel_offset: Vector2 = Vector2.ZERO

# Couche flottante sous-pixel (voyageur, silhouette & particules) pour une fluidité absolue au pixel près
var _float_pos: PackedVector2Array = PackedVector2Array()
var _float_codes: PackedInt32Array = PackedInt32Array()
var _float_colors: PackedColorArray = PackedColorArray()
var _float_check_occ: PackedByteArray = PackedByteArray()
var _float_draw_bg: PackedByteArray = PackedByteArray()

var _preset_index: int = 1
var _font: Font = null
var _ts: TextServer = null
var _glyph_rids: Array[RID] = []
var _glyph_indices: PackedInt32Array = PackedInt32Array()
var _ascent: float = 12.0
var _last_viewport_size: Vector2 = Vector2.ZERO

# Ressources GPU de la grille Pure-ASCII (1 seul draw call)
var _bg_rect: ColorRect = null
var _grid_rect: ColorRect = null
var _float_node: Node2D = null
var _grid_mat: ShaderMaterial = null
var _glyph_atlas_tex: ImageTexture = null
var _char_tex: ImageTexture = null
var _color_tex: ImageTexture = null
var _use_gpu_grid: bool = false


func _ready() -> void:
	_ts = TextServerManager.get_primary_interface()
	_font = _create_crisp_font()
	_setup_render_nodes()
	_preset_index = clampi(GameState.get_ascii_preset_index(), 0, CELL_PRESETS.size() - 1)
	_apply_preset(_preset_index)
	ensure_grid_for_viewport()
	if not GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.connect(_on_settings_changed)
	call_deferred("_sync_scene_glow")


func _exit_tree() -> void:
	if GameState.settings_changed.is_connected(_on_settings_changed):
		GameState.settings_changed.disconnect(_on_settings_changed)


func apply_biome_profile(profile: Dictionary) -> void:
	active_biome_profile = profile
	if profile.has("palette"):
		var pal: Dictionary = profile["palette"] as Dictionary
		if pal.has("bg"):
			bg_color = pal["bg"] as Color


func get_effective_bg_color() -> Color:
	return GameState.resolve_bg_color(bg_color)


func _on_settings_changed() -> void:
	var target_idx: int = clampi(GameState.get_ascii_preset_index(), 0, CELL_PRESETS.size() - 1)
	if target_idx != _preset_index:
		_preset_index = target_idx
		_apply_preset(_preset_index)
		_last_viewport_size = Vector2.ZERO
		ensure_grid_for_viewport()
	_sync_scene_glow()


func _sync_scene_glow() -> void:
	var root_scene: Node = get_tree().current_scene
	if root_scene == null:
		return
	var we: WorldEnvironment = root_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		GameState.apply_glow_to_environment(we.environment)


func _setup_render_nodes() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.name = "BgRect"
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect.color = bg_color
	add_child(_bg_rect)

	var shader: Shader = Shader.new()
	shader.code = GRID_SHADER_CODE
	_grid_mat = ShaderMaterial.new()
	_grid_mat.shader = shader

	_grid_rect = ColorRect.new()
	_grid_rect.name = "GridRect"
	_grid_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_rect.color = Color.WHITE
	_grid_rect.material = _grid_mat
	add_child(_grid_rect)

	_float_node = Node2D.new()
	_float_node.name = "FloatingAsciiLayer"
	_float_node.draw.connect(_draw_floating_layer)
	add_child(_float_node)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F1:
		_step_preset(-1)
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_F2:
		_step_preset(1)
		get_viewport().set_input_as_handled()


func _step_preset(delta_idx: int) -> void:
	var next_idx: int = clampi(_preset_index + delta_idx, 0, CELL_PRESETS.size() - 1)
	if next_idx == _preset_index:
		return
	var next_id: String = str(CELL_PRESETS[next_idx].get("id", "standard"))
	GameState.apply_setting("ascii_density", next_id)


func _apply_preset(idx: int) -> void:
	var p: Dictionary = CELL_PRESETS[idx]
	cell_w = p["w"] as float
	cell_h = p["h"] as float
	font_size = p["font_size"] as int
	if _font != null:
		var asc: float = _font.get_ascent(font_size)
		var desc: float = _font.get_descent(font_size)
		_ascent = floor((cell_h - (asc + desc)) * 0.5 + asc)
		_rebuild_glyph_cache()
		_rebuild_glyph_atlas()


func _rebuild_glyph_cache() -> void:
	_glyph_rids.clear()
	_glyph_rids.resize(128)
	_glyph_indices.resize(128)
	_glyph_indices.fill(0)
	if _font == null or _ts == null:
		return
	var rids: Array[RID] = _font.get_rids()
	for code: int in range(33, 127):
		for rid: RID in rids:
			var gidx: int = _ts.font_get_glyph_index(rid, font_size, code, 0)
			if gidx != 0:
				_glyph_rids[code] = rid
				_glyph_indices[code] = gidx
				break


func _rebuild_glyph_atlas() -> void:
	_use_gpu_grid = false
	if _font == null or _ts == null or _grid_mat == null:
		return

	# Atlas 2x supersamplé des 95 caractères Pure-ASCII (32..126) dans une grille 16x6
	var ss: int = 2
	var fs2: int = font_size * ss
	var cw2: int = int(round(cell_w)) * ss
	var ch2: int = int(round(cell_h)) * ss
	var asc2: float = _font.get_ascent(fs2)
	var desc2: float = _font.get_descent(fs2)
	var baseline2: int = int(floor((float(ch2) - (asc2 + desc2)) * 0.5 + asc2))

	var atlas_w: int = 16 * cw2
	var atlas_h: int = 6 * ch2
	var atlas_data: PackedByteArray = PackedByteArray()
	atlas_data.resize(atlas_w * atlas_h)
	atlas_data.fill(0)

	var rids: Array[RID] = _font.get_rids()
	var sz_vec: Vector2i = Vector2i(fs2, 0)
	var tex_cache: Dictionary = {}
	var baked_count: int = 0

	for code: int in range(33, 127):
		var found_rid: RID = RID()
		var gidx: int = 0
		for rid: RID in rids:
			gidx = _ts.font_get_glyph_index(rid, fs2, code, 0)
			if gidx != 0:
				found_rid = rid
				break
		if gidx == 0:
			continue

		var tex_idx: int = _ts.font_get_glyph_texture_idx(found_rid, sz_vec, gidx)
		var uv: Rect2 = _ts.font_get_glyph_uv_rect(found_rid, sz_vec, gidx)
		var off: Vector2 = _ts.font_get_glyph_offset(found_rid, sz_vec, gidx)
		if tex_idx < 0 or uv.size.x <= 0.0 or uv.size.y <= 0.0:
			continue

		var cache_key: String = "%d:%d" % [found_rid.get_id(), tex_idx]
		var src_img: Image = tex_cache.get(cache_key, null) as Image
		if src_img == null:
			src_img = _ts.font_get_texture_image(found_rid, sz_vec, tex_idx)
			if src_img == null:
				continue
			tex_cache[cache_key] = src_img

		var is_r8: bool = src_img.get_format() == Image.FORMAT_R8
		var slot: int = code - 32
		var slot_x: int = (slot & 15) * cw2
		var slot_y: int = (slot >> 4) * ch2

		var gw: int = int(round(uv.size.x))
		var gh: int = int(round(uv.size.y))
		var src_x0: int = int(round(uv.position.x))
		var src_y0: int = int(round(uv.position.y))
		var dst_x0: int = clampi(int(round(off.x)), 0, maxi(0, cw2 - gw))
		var dst_y0: int = baseline2 + int(round(off.y))

		for gy: int in range(gh):
			var dy: int = dst_y0 + gy
			if dy < 0 or dy >= ch2:
				continue
			var sy: int = src_y0 + gy
			if sy < 0 or sy >= src_img.get_height():
				continue
			var dst_row: int = (slot_y + dy) * atlas_w + slot_x
			for gx: int in range(gw):
				var dx: int = dst_x0 + gx
				if dx < 0 or dx >= cw2:
					continue
				var sx: int = src_x0 + gx
				if sx < 0 or sx >= src_img.get_width():
					continue
				var px_c: Color = src_img.get_pixel(sx, sy)
				var a_val: float = px_c.r if is_r8 else px_c.a
				atlas_data[dst_row + dx] = clampi(int(round(a_val * 255.0)), 0, 255)
		baked_count += 1

	if baked_count < 80:
		return

	var atlas_img: Image = Image.create_from_data(atlas_w, atlas_h, false, Image.FORMAT_R8, atlas_data)
	_glyph_atlas_tex = ImageTexture.create_from_image(atlas_img)
	_grid_mat.set_shader_parameter("glyph_atlas", _glyph_atlas_tex)
	_use_gpu_grid = true


func ensure_grid_for_viewport() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)
	if vp_size == _last_viewport_size and chars.size() == cols * rows and cols > 0:
		return
	_last_viewport_size = vp_size
	cols = int(ceil(vp_size.x / cell_w)) + 2
	rows = int(ceil(vp_size.y / cell_h)) + 2
	var total: int = cols * rows
	chars.resize(total)
	fg.resize(total)
	fg_mask.resize(total)
	clear()

	if _bg_rect != null:
		_bg_rect.size = vp_size
	if _grid_rect != null:
		_grid_rect.size = Vector2(float(cols) * cell_w, float(rows) * cell_h)
	if _grid_mat != null:
		_grid_mat.set_shader_parameter("grid_size", Vector2(float(cols), float(rows)))

	var char_img: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBA8, chars.to_byte_array())
	_char_tex = ImageTexture.create_from_image(char_img)
	var color_img: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBAF, fg.to_byte_array())
	_color_tex = ImageTexture.create_from_image(color_img)
	if _grid_mat != null:
		_grid_mat.set_shader_parameter("char_tex", _char_tex)
		_grid_mat.set_shader_parameter("color_tex", _color_tex)


func clear() -> void:
	chars.fill(32)
	fg_mask.fill(0)
	mark_foreground = false
	_float_pos.clear()
	_float_codes.clear()
	_float_colors.clear()
	_float_check_occ.clear()
	_float_draw_bg.clear()


func blit_grid_region(
	src_chars: PackedInt32Array,
	src_colors: PackedColorArray,
	src_w: int,
	x_start: int,
	x_end: int,
	y_start: int,
	y_end: int,
	src_ox: int,
	src_oy: int
) -> void:
	var c_count: int = cols
	for y: int in range(y_start, y_end):
		var dst_row: int = y * c_count
		var src_row: int = (y + src_oy) * src_w + src_ox
		for x: int in range(x_start, x_end):
			var code: int = src_chars[src_row + x]
			if code != 32:
				var di: int = dst_row + x
				chars[di] = code
				fg[di] = src_colors[src_row + x]


func put(cx: int, cy: int, ch_code: int, col: Color) -> void:
	if cx < 0 or cx >= cols or cy < 0 or cy >= rows:
		return
	var idx: int = cy * cols + cx
	chars[idx] = ch_code
	fg[idx] = col
	if mark_foreground:
		fg_mask[idx] = 1


func put_str_char(cx: int, cy: int, ch: String, col: Color) -> void:
	if ch.is_empty():
		return
	put(cx, cy, ch.unicode_at(0), col)


func put_floating_char(
	screen_x: float,
	screen_y: float,
	ch_code: int,
	col: Color,
	check_occlusion: bool = true,
	draw_bg: bool = true
) -> void:
	_float_pos.append(Vector2(screen_x, screen_y))
	_float_codes.append(ch_code)
	_float_colors.append(col)
	_float_check_occ.append(1 if check_occlusion else 0)
	_float_draw_bg.append(1 if draw_bg else 0)


func put_floating_str_char(
	screen_x: float,
	screen_y: float,
	ch: String,
	col: Color,
	check_occlusion: bool = true,
	draw_bg: bool = true
) -> void:
	if ch.is_empty():
		return
	put_floating_char(screen_x, screen_y, ch.unicode_at(0), col, check_occlusion, draw_bg)


func emit_floating_sprite_halo(
	screen_x0: float,
	screen_y0: float,
	art: PackedStringArray,
	mask: PackedStringArray,
	excluded_zones: String = "FT"
) -> void:
	# Marge de propreté de 1 cellule vide autour de la silhouette pour que la neige ne colle jamais au personnage
	var sh: int = art.size()
	if sh == 0:
		return
	var sw: int = art[0].length()
	var bw: int = sw + 2
	var bh: int = sh + 2
	var body: PackedByteArray = PackedByteArray()
	body.resize(bw * bh)
	body.fill(0)

	for ry: int in range(sh):
		var line: String = art[ry]
		var mline: String = mask[ry] if ry < mask.size() else ""
		for rx: int in range(mini(sw, line.length())):
			var ch: String = line.substr(rx, 1)
			var zn: String = mline.substr(rx, 1) if rx < mline.length() else ""
			if not zn.is_empty() and excluded_zones.contains(zn):
				continue
			if ch != " " or zn == "I":
				body[(ry + 1) * bw + (rx + 1)] = 1

	var cw: float = cell_w
	var ch_h: float = cell_h
	var eff_bg: Color = get_effective_bg_color()
	for by: int in range(bh):
		var py: float = screen_y0 + float(by - 1) * ch_h
		var src_y: int = by - 1
		var mline: String = mask[src_y] if (src_y >= 0 and src_y < mask.size()) else ""
		for bx: int in range(bw):
			if body[by * bw + bx] != 0:
				continue
			var src_x: int = bx - 1
			if src_x >= 0 and src_x < mline.length() and mline.substr(src_x, 1) == "F":
				continue
			var adj: bool = false
			for oy: int in range(-1, 2):
				var ny: int = by + oy
				if ny < 0 or ny >= bh:
					continue
				for ox: int in range(-1, 2):
					var nx: int = bx + ox
					if nx < 0 or nx >= bw:
						continue
					if body[ny * bw + nx] != 0:
						adj = true
						break
				if adj:
					break
			if adj:
				var px: float = screen_x0 + float(src_x) * cw
				put_floating_char(px, py, 32, eff_bg, true, true)


func clear_cell(cx: int, cy: int) -> void:
	if cx < 0 or cx >= cols or cy < 0 or cy >= rows:
		return
	var idx: int = cy * cols + cx
	chars[idx] = 32
	if mark_foreground:
		fg_mask[idx] = 1


func get_char(cx: int, cy: int) -> int:
	if cx < 0 or cx >= cols or cy < 0 or cy >= rows:
		return 32
	return chars[cy * cols + cx]


func present() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1280.0, 720.0)

	if _bg_rect != null:
		_bg_rect.color = get_effective_bg_color()
		_bg_rect.size = vp_size

	if _use_gpu_grid and _char_tex != null and _color_tex != null and _grid_rect != null:
		_grid_rect.visible = true
		_grid_rect.position = subpixel_offset
		var char_img: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBA8, chars.to_byte_array())
		_char_tex.update(char_img)
		var color_img: Image = Image.create_from_data(cols, rows, false, Image.FORMAT_RGBAF, fg.to_byte_array())
		_color_tex.update(color_img)
		if _float_node != null:
			_float_node.queue_redraw()
	else:
		if _grid_rect != null:
			_grid_rect.visible = false
		queue_redraw()
		if _float_node != null:
			_float_node.queue_redraw()


func _draw() -> void:
	# Fallback CPU uniquement si l'atlas GPU n'a pas pu être généré
	if _use_gpu_grid or _font == null or chars.is_empty():
		return

	var ci: RID = get_canvas_item()
	var ox: float = subpixel_offset.x
	var oy: float = subpixel_offset.y + _ascent
	var cw: float = cell_w
	var ch_h: float = cell_h
	var fs: int = font_size
	var c_count: int = cols
	var r_count: int = rows
	var ts: TextServer = _ts
	var g_rids: Array[RID] = _glyph_rids
	var g_indices: PackedInt32Array = _glyph_indices
	var use_fast_ts: bool = ts != null and g_indices.size() == 128

	var idx: int = 0
	for y: int in range(r_count):
		var py: float = oy + float(y) * ch_h
		var px: float = ox
		for x: int in range(c_count):
			var code: int = chars[idx]
			if code != 32:
				if use_fast_ts and code > 32 and code < 127:
					var gidx: int = g_indices[code]
					if gidx != 0:
						ts.font_draw_glyph(g_rids[code], ci, fs, Vector2(px, py), gidx, fg[idx])
					else:
						_font.draw_char(ci, Vector2(px, py), code, fs, fg[idx])
				else:
					_font.draw_char(ci, Vector2(px, py), code, fs, fg[idx])
			px += cw
			idx += 1


func _draw_floating_layer() -> void:
	var n: int = _float_codes.size()
	if n == 0 or _font == null:
		return

	var ci: RID = _float_node.get_canvas_item()
	var cw: float = cell_w
	var ch_h: float = cell_h
	var ox: float = subpixel_offset.x
	var oy: float = subpixel_offset.y
	var c_count: int = cols
	var r_count: int = rows
	var fs: int = font_size
	var ts: TextServer = _ts
	var g_rids: Array[RID] = _glyph_rids
	var g_indices: PackedInt32Array = _glyph_indices
	var use_fast_ts: bool = ts != null and g_indices.size() == 128
	var inv_cw: float = 1.0 / cw
	var inv_ch: float = 1.0 / ch_h

	for i: int in range(n):
		var pos: Vector2 = _float_pos[i]
		if _float_check_occ[i] != 0:
			var ogx: int = int(floor((pos.x + cw * 0.5 - ox) * inv_cw))
			var ogy: int = int(floor((pos.y + ch_h * 0.5 - oy) * inv_ch))
			if ogx >= 0 and ogx < c_count and ogy >= 0 and ogy < r_count:
				if fg_mask[ogy * c_count + ogx] != 0:
					continue

		# Masque uni bg_color uniquement sous les silhouettes opaques (pas sous les flocons/particules)
		if _float_draw_bg[i] != 0:
			_float_node.draw_rect(Rect2(pos.x, pos.y, cw, ch_h), get_effective_bg_color())

		var code: int = _float_codes[i]
		if code == 32:
			continue
		var draw_p: Vector2 = Vector2(pos.x, pos.y + _ascent)
		if use_fast_ts and code > 32 and code < 127:
			var gidx: int = g_indices[code]
			if gidx != 0:
				ts.font_draw_glyph(g_rids[code], ci, fs, draw_p, gidx, _float_colors[i])
				continue
		_font.draw_char(ci, draw_p, code, fs, _float_colors[i])


func _create_crisp_font() -> SystemFont:
	var f: SystemFont = SystemFont.new()
	f.font_names = PackedStringArray([
		"JetBrainsMono Nerd Font Mono",
		"JetBrains Mono",
		"Cascadia Mono",
		"Consolas",
		"Fira Code",
		"DejaVu Sans Mono",
		"Liberation Mono",
		"Adwaita Mono",
		"Courier New",
		"monospace"
	])
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f
