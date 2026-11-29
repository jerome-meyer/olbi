class_name ThoughtOverlay
extends CanvasLayer

## Pensées intérieures éphémères (couche 20, non bloquantes, invisibles par défaut — zéro HUD permanent).

var _container: CenterContainer = null
var _panel: PanelContainer = null
var _panel_style: StyleBoxFlat = null
var _label: Label = null
var _tween: Tween = null
var _is_showing: bool = false


func _ready() -> void:
	layer = 20
	_build_ui()


func set_theme_mode(mode: String) -> void:
	if _panel_style == null or _label == null:
		return
	if mode == "warm":
		_panel_style.bg_color = Color(0.055, 0.032, 0.018, 0.92)
		_panel_style.border_color = Color(0.58, 0.40, 0.24, 0.40)
		_label.add_theme_color_override("font_color", Color(0.96, 0.88, 0.76, 1.0))
	else:
		_panel_style.bg_color = Color(0.020, 0.035, 0.086, 0.92)
		_panel_style.border_color = Color(0.36, 0.48, 0.66, 0.40)
		_label.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0, 1.0))


func is_showing() -> bool:
	return _is_showing


func show_thought(text: String, hold_seconds: float = 4.2, force: bool = false) -> void:
	if GameState.is_dialogue_open:
		return
	if _is_showing and not force:
		return

	if _tween != null and _tween.is_valid():
		_tween.kill()

	_is_showing = true
	_label.text = text
	_panel.visible = true
	_panel.modulate.a = 0.0

	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.75)
	_tween.tween_interval(hold_seconds)
	_tween.tween_property(_panel, "modulate:a", 0.0, 1.05)
	_tween.tween_callback(_on_finished)


func hide_immediately() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_is_showing = false
	if _panel != null:
		_panel.modulate.a = 0.0
		_panel.visible = false


func _on_finished() -> void:
	_is_showing = false
	if _panel != null:
		_panel.visible = false


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "ThoughtRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_container = CenterContainer.new()
	_container.anchor_left = 0.0
	_container.anchor_right = 1.0
	_container.anchor_top = 1.0
	_container.anchor_bottom = 1.0
	_container.offset_top = -94.0
	_container.offset_bottom = -28.0
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_container)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.020, 0.035, 0.086, 0.92)
	_panel_style.border_color = Color(0.36, 0.48, 0.66, 0.40)
	_panel_style.set_border_width_all(1)
	_panel_style.corner_radius_top_left = 4
	_panel_style.corner_radius_top_right = 4
	_panel_style.corner_radius_bottom_left = 4
	_panel_style.corner_radius_bottom_right = 4
	_panel_style.content_margin_left = 18
	_panel_style.content_margin_right = 18
	_panel_style.content_margin_top = 9
	_panel_style.content_margin_bottom = 9
	_panel.add_theme_stylebox_override("panel", _panel_style)
	_container.add_child(_panel)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	AsciiPalette.style_label(_label, AsciiPalette.DEFAULT_FONT_SIZE, Color(0.86, 0.92, 1.0, 1.0))
	_panel.add_child(_label)

	_panel.modulate.a = 0.0
	_panel.visible = false
