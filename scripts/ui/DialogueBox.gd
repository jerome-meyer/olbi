class_name DialogueBox
extends CanvasLayer

## Boîte de texte minimaliste style terminal (3-4 lignes max) pour les indices et observations.

signal dialogue_opened
signal dialogue_closed

const CHARS_PER_SECOND: float = 52.0

var _is_open: bool = false
var _full_text: String = ""
var _visible_chars_float: float = 0.0
var _is_fully_revealed: bool = false

var _panel: PanelContainer = null
var _panel_style: StyleBoxFlat = null
var _text_label: Label = null
var _tag_label: Label = null
var _hint_label: Label = null


func _ready() -> void:
	layer = 20
	_build_ui()
	_panel.visible = false
	_refresh_hint_label()
	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)


func _exit_tree() -> void:
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	_refresh_hint_label()


func _refresh_hint_label() -> void:
	if _hint_label == null:
		return
	if InputHelper.is_using_gamepad:
		_hint_label.text = "%s / %s Fermer" % [InputHelper.get_prompt_label("interact"), InputHelper.get_prompt_label("ui_cancel")]
	else:
		_hint_label.text = "%s Fermer" % InputHelper.get_prompt_label("interact")


func _process(delta: float) -> void:
	if not _is_open or _is_fully_revealed:
		return

	_visible_chars_float += CHARS_PER_SECOND * delta
	var target_chars: int = int(_visible_chars_float)
	if target_chars >= _full_text.length():
		_text_label.visible_characters = -1
		_is_fully_revealed = true
		_hint_label.visible = true
	else:
		_text_label.visible_characters = target_chars


func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return

	if (
		event.is_action_pressed("interact")
		or event.is_action_pressed("ui_accept")
		or event.is_action_pressed("ui_cancel")
		or event.is_action_pressed("pause")
	):
		get_viewport().set_input_as_handled()
		if not _is_fully_revealed:
			_text_label.visible_characters = -1
			_is_fully_revealed = true
			_hint_label.visible = true
		else:
			close_dialogue()


func set_theme_mode(mode: String) -> void:
	if _panel_style == null:
		return
	if mode == "warm":
		_panel_style.bg_color = Color(0.085, 0.052, 0.032, 0.94)
		_panel_style.border_color = Color(0.76, 0.50, 0.26, 0.72)
		_text_label.add_theme_color_override("font_color", AsciiPalette.WARM_TEXT)
		_tag_label.add_theme_color_override("font_color", AsciiPalette.WARM_GLOW_CLUE)
		_hint_label.add_theme_color_override("font_color", AsciiPalette.WARM_MUTED)
	else:
		_panel_style.bg_color = Color(0.035, 0.055, 0.095, 0.94)
		_panel_style.border_color = Color(0.42, 0.56, 0.74, 0.68)
		_text_label.add_theme_color_override("font_color", AsciiPalette.COLD_TEXT)
		_tag_label.add_theme_color_override("font_color", AsciiPalette.COLD_GLOW_ACCENT)
		_hint_label.add_theme_color_override("font_color", AsciiPalette.COLD_MUTED)


func open_dialogue(lines: PackedStringArray, footer_tag: String = "") -> void:
	_full_text = "\n".join(lines)
	_visible_chars_float = 0.0
	_is_fully_revealed = false
	_is_open = true

	_text_label.text = _full_text
	_text_label.visible_characters = 0
	_tag_label.text = footer_tag
	_tag_label.visible = not footer_tag.is_empty()
	_hint_label.visible = false
	_panel.visible = true

	GameState.is_dialogue_open = true
	AudioManager.play_sfx("sfx_page_turn", 0.05, -4.5)
	dialogue_opened.emit()


func close_dialogue() -> void:
	if not _is_open:
		return
	_is_open = false
	_panel.visible = false
	GameState.is_dialogue_open = false
	AudioManager.play_sfx("sfx_ui_cancel", 0.03, -7.5)
	dialogue_closed.emit()


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "DialogueRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.name = "TerminalPanel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -350.0
	_panel.offset_right = 350.0
	_panel.offset_top = -172.0
	_panel.offset_bottom = -28.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.085, 0.052, 0.032, 0.94)
	_panel_style.border_color = Color(0.76, 0.50, 0.26, 0.72)
	_panel_style.set_border_width_all(1)
	_panel_style.content_margin_left = 22
	_panel_style.content_margin_right = 22
	_panel_style.content_margin_top = 16
	_panel_style.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", _panel_style)
	root.add_child(_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_constant_override("line_spacing", 5)
	AsciiPalette.style_label(_text_label, AsciiPalette.DEFAULT_FONT_SIZE, AsciiPalette.WARM_TEXT)
	vbox.add_child(_text_label)

	var footer: HBoxContainer = HBoxContainer.new()
	vbox.add_child(footer)

	_tag_label = Label.new()
	_tag_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	AsciiPalette.style_label(_tag_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.WARM_GLOW_CLUE)
	footer.add_child(_tag_label)

	_hint_label = Label.new()
	_hint_label.text = "[E] Fermer"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	AsciiPalette.style_label(_hint_label, AsciiPalette.SMALL_FONT_SIZE, AsciiPalette.WARM_MUTED)
	footer.add_child(_hint_label)
