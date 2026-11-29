class_name InteractPrompt
extends CanvasLayer

## Tout petit indicateur discret [E] sur couche 20 (invisible par défaut, jamais pixelisé par le shader ASCII).

@export var prompt_text: String = "[E]"
@export var warm_theme: bool = false

var _anchor: Control = null
var _panel: PanelContainer = null
var _label: Label = null
var _time: float = 0.0
var _is_shown: bool = false
var _tween: Tween = null


func _ready() -> void:
	layer = 20

	_anchor = Control.new()
	_anchor.name = "PromptAnchor"
	_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_anchor)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	if warm_theme:
		style.bg_color = Color(0.08, 0.045, 0.025, 0.88)
		style.border_color = Color(0.88, 0.58, 0.28, 0.78)
	else:
		style.bg_color = Color(0.025, 0.045, 0.085, 0.88)
		style.border_color = Color(0.55, 0.72, 0.92, 0.75)
	style.set_border_width_all(1)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	_panel.add_theme_stylebox_override("panel", style)
	_anchor.add_child(_panel)

	_label = Label.new()
	_label.name = "PromptLabel"
	_label.text = InputHelper.format_prompt_text(prompt_text)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var text_color: Color = AsciiPalette.WARM_TEXT if warm_theme else AsciiPalette.COLD_TEXT
	AsciiPalette.style_label(_label, AsciiPalette.SMALL_FONT_SIZE, text_color)
	_panel.add_child(_label)

	if not InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.connect(_on_input_device_changed)

	_anchor.modulate.a = 0.0
	_anchor.visible = false


func _exit_tree() -> void:
	if InputHelper.input_device_changed.is_connected(_on_input_device_changed):
		InputHelper.input_device_changed.disconnect(_on_input_device_changed)


func _on_input_device_changed(_using_gamepad: bool) -> void:
	if _label != null:
		_label.text = InputHelper.format_prompt_text(prompt_text)


func _process(delta: float) -> void:
	if not _anchor.visible:
		return
	_time += delta
	_panel.position = Vector2(-_panel.size.x * 0.5, -_panel.size.y * 0.5 + sin(_time * 2.8) * 2.2)


func set_screen_position(screen_pos: Vector2) -> void:
	if _anchor != null:
		_anchor.position = screen_pos


func set_prompt_text(new_text: String) -> void:
	prompt_text = new_text
	if _label != null:
		_label.text = InputHelper.format_prompt_text(prompt_text)


func set_shown(show_prompt: bool) -> void:
	if _is_shown == show_prompt:
		return
	_is_shown = show_prompt

	if _tween != null and _tween.is_valid():
		_tween.kill()

	if show_prompt:
		_anchor.visible = true
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_anchor, "modulate:a", 1.0, 0.16)
	else:
		_tween = create_tween()
		_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_tween.tween_property(_anchor, "modulate:a", 0.0, 0.14)
		_tween.tween_callback(func() -> void: _anchor.visible = false)
