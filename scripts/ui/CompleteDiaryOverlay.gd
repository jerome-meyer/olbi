class_name CompleteDiaryOverlay
extends CanvasLayer

## Overlay terminal Pure-ASCII navigable page par page (6 pages) pour le Journal Intime complet.
## Réutilisé par EndingCredits.tscn ([J] / [X]) et par le menu SOUVENIRS dans MainMenu.tscn.

signal closed()

var _is_open: bool = false
var _pages: Array[Dictionary] = []
var _page_index: int = 0

var _root: Control = null
var _header_label: Label = null
var _chapter_label: Label = null
var _date_label: Label = null
var _body_label: Label = null
var _page_counter_label: Label = null
var _prev_btn: Button = null
var _next_btn: Button = null
var _close_btn: Button = null
var _hint_label: Label = null


func _ready() -> void:
	layer = 55
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_root.visible = false
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func is_open() -> bool:
	return _is_open


func get_page_count() -> int:
	return _pages.size()


func get_current_page_index() -> int:
	return _page_index


func get_current_page_text() -> String:
	return _body_label.text if _body_label != null else ""


func open_diary(start_page: int = 0) -> void:
	_pages = GameState.get_complete_diary_pages()
	_page_index = clampi(start_page, 0, maxi(0, _pages.size() - 1))
	_is_open = true
	_refresh_page()
	_refresh_hint()
	_root.visible = true
	AudioManager.play_sfx("sfx_page_turn", 0.04, -3.5)


func close_diary() -> void:
	if not _is_open:
		return
	_is_open = false
	_root.visible = false
	AudioManager.play_sfx("sfx_ui_cancel", 0.03, -5.5)
	closed.emit()


func next_page() -> void:
	if _pages.is_empty() or _page_index >= _pages.size() - 1:
		return
	_page_index += 1
	_refresh_page()
	AudioManager.play_sfx("sfx_page_turn", 0.04, -4.0)


func prev_page() -> void:
	if _pages.is_empty() or _page_index <= 0:
		return
	_page_index -= 1
	_refresh_page()
	AudioManager.play_sfx("sfx_page_turn", 0.04, -4.0)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_hint()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return

	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close_diary()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo and ek.keycode == KEY_J:
			close_diary()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
				prev_page()
				get_viewport().set_input_as_handled()
				return
			elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				next_page()
				get_viewport().set_input_as_handled()
				return
			elif jb.button_index == JOY_BUTTON_X:
				close_diary()
				get_viewport().set_input_as_handled()
				return

	if InputHelper.is_menu_nav_pressed(event, "move_left", "ui_left"):
		prev_page()
		get_viewport().set_input_as_handled()
	elif InputHelper.is_menu_nav_pressed(event, "move_right", "ui_right"):
		next_page()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "CompleteDiaryRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dimmer: ColorRect = ColorRect.new()
	dimmer.color = Color(0.012, 0.018, 0.036, 0.90)
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dimmer)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 520)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.026, 0.038, 0.072, 0.98)
	style.border_color = Color(0.68, 0.76, 0.88, 0.65)
	style.set_border_width_all(1)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 24
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	_header_label = Label.new()
	_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_label.text = "──  J O U R N A L   I N T I M E   C O M P L E T  ──"
	AsciiPalette.style_label(_header_label, AsciiPalette.LARGE_FONT_SIZE - 2, Color(0.98, 0.86, 0.62, 1.0))
	vbox.add_child(_header_label)

	var meta_row: HBoxContainer = HBoxContainer.new()
	meta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	meta_row.add_theme_constant_override("separation", 24)
	vbox.add_child(meta_row)

	_chapter_label = Label.new()
	AsciiPalette.style_label(_chapter_label, AsciiPalette.DEFAULT_FONT_SIZE + 1, AsciiPalette.COLD_TEXT)
	meta_row.add_child(_chapter_label)

	_date_label = Label.new()
	AsciiPalette.style_label(_date_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.COLD_MUTED)
	meta_row.add_child(_date_label)

	var sep: Label = Label.new()
	sep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sep.text = "----------------------------------------------------------------------"
	AsciiPalette.style_label(sep, AsciiPalette.SMALL_FONT_SIZE - 1, Color(0.32, 0.42, 0.58, 0.85))
	vbox.add_child(sep)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_body_label = Label.new()
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	AsciiPalette.style_label(_body_label, AsciiPalette.DEFAULT_FONT_SIZE, Color(0.90, 0.94, 0.99, 1.0))
	scroll.add_child(_body_label)

	var nav_row: HBoxContainer = HBoxContainer.new()
	nav_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nav_row.add_theme_constant_override("separation", 28)
	vbox.add_child(nav_row)

	_prev_btn = _make_nav_button("<  PAGE PRÉCÉDENTE", prev_page)
	nav_row.add_child(_prev_btn)

	_page_counter_label = Label.new()
	_page_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_counter_label.custom_minimum_size = Vector2(140, 0)
	AsciiPalette.style_label(_page_counter_label, AsciiPalette.DEFAULT_FONT_SIZE, Color(0.98, 0.86, 0.62, 1.0))
	nav_row.add_child(_page_counter_label)

	_next_btn = _make_nav_button("PAGE SUIVANTE  >", next_page)
	nav_row.add_child(_next_btn)

	_close_btn = _make_nav_button("[ FERMER ]", close_diary)
	nav_row.add_child(_close_btn)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	AsciiPalette.style_label(_hint_label, AsciiPalette.SMALL_FONT_SIZE - 1, AsciiPalette.COLD_MUTED)
	vbox.add_child(_hint_label)


func _make_nav_button(txt: String, cb: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = txt
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", AsciiPalette.get_font())
	btn.add_theme_font_size_override("font_size", AsciiPalette.SMALL_FONT_SIZE + 1)
	btn.add_theme_color_override("font_color", AsciiPalette.COLD_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.64, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.30, 0.36, 0.48, 0.65))
	btn.pressed.connect(cb)
	return btn


func _refresh_page() -> void:
	if _pages.is_empty():
		_chapter_label.text = "Journal introuvable"
		_date_label.text = ""
		_body_label.text = ""
		_page_counter_label.text = "0 / 0"
		_prev_btn.disabled = true
		_next_btn.disabled = true
		return
	var p: Dictionary = _pages[_page_index]
	_chapter_label.text = str(p.get("title", ""))
	_date_label.text = "(%s)" % str(p.get("date", ""))
	_body_label.text = "\n" + str(p.get("text", ""))
	_page_counter_label.text = "PAGE %d / %d" % [_page_index + 1, _pages.size()]
	_prev_btn.disabled = _page_index <= 0
	_next_btn.disabled = _page_index >= _pages.size() - 1


func _refresh_hint() -> void:
	if _hint_label == null:
		return
	if InputHelper.is_using_gamepad:
		_hint_label.text = "Stick / D-Pad ←→ ou [LB / RB] : tourner la page   ·   [X / B] : fermer"
	else:
		_hint_label.text = "← / → ou Q / D : tourner la page   ·   [J] ou [Échap] : fermer"
