extends Node

## Gestionnaire centralisé du périphérique actif (clavier/souris vs manette Xbox/SDL),
## des libellés dynamiques de prompts ([E] <-> [A], [Échap] <-> [B], etc.) et des micro-vibrations.

signal input_device_changed(using_gamepad: bool)

const STICK_SWITCH_DEADZONE: float = 0.25
const MOUSE_SWITCH_DELTA: float = 14.0
const MENU_STICK_THRESHOLD: float = 0.55
const MENU_STICK_RELEASE: float = 0.30
const MENU_STICK_REPEAT_MS: int = 230

var is_using_gamepad: bool = false
var _last_joy_device: int = 0
var _menu_stick_last_ms: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			_last_joy_device = jb.device
			set_using_gamepad(true)
	elif event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event as InputEventJoypadMotion
		if absf(jm.axis_value) >= STICK_SWITCH_DEADZONE:
			_last_joy_device = jm.device
			set_using_gamepad(true)
		# Réarme instantanément le stick menu dès qu'il revient au centre (flicks rapides sans latence)
		if jm.axis == JOY_AXIS_LEFT_Y and absf(jm.axis_value) < MENU_STICK_RELEASE:
			_menu_stick_last_ms.erase("move_up")
			_menu_stick_last_ms.erase("move_down")
		elif jm.axis == JOY_AXIS_LEFT_X and absf(jm.axis_value) < MENU_STICK_RELEASE:
			_menu_stick_last_ms.erase("move_left")
			_menu_stick_last_ms.erase("move_right")
	elif event is InputEventKey:
		var ek: InputEventKey = event as InputEventKey
		if ek.pressed and not ek.echo:
			set_using_gamepad(false)
	elif event is InputEventMouseButton:
		var emb: InputEventMouseButton = event as InputEventMouseButton
		if emb.pressed:
			set_using_gamepad(false)
	elif event is InputEventMouseMotion:
		var emm: InputEventMouseMotion = event as InputEventMouseMotion
		if is_using_gamepad and emm.relative.length() >= MOUSE_SWITCH_DELTA:
			set_using_gamepad(false)


func set_using_gamepad(using: bool) -> void:
	if is_using_gamepad == using:
		return
	is_using_gamepad = using
	input_device_changed.emit(is_using_gamepad)


func get_prompt_label(action: String) -> String:
	match action:
		"interact":
			return "[A]" if is_using_gamepad else "[E]"
		"ui_accept", "confirm":
			return "[A]" if is_using_gamepad else "[Entrée]"
		"ui_cancel", "cancel":
			return "[B]" if is_using_gamepad else "[Échap]"
		"pause":
			return "[Start]" if is_using_gamepad else "[Échap]"
		"toggle_map", "open_map":
			return "[Y / View]" if is_using_gamepad else "[M]"
		"toggle_journal", "open_journal":
			return "[X]" if is_using_gamepad else "[Tab]"
		"move":
			return "Stick / D-Pad" if is_using_gamepad else "ZQSD / Flèches"
		"navigate_v":
			return "Stick / D-Pad ↑↓" if is_using_gamepad else "Z / S ou ↑ / ↓"
		"navigate_h":
			return "Stick / D-Pad ←→" if is_using_gamepad else "← / →"
		"switch_tab":
			return "[LB / RB]" if is_using_gamepad else "[M / Tab]"
		_:
			return "[A]" if is_using_gamepad else "[E]"


func format_prompt_text(raw_text: String) -> String:
	if raw_text.begins_with("[E]"):
		return get_prompt_label("interact") + raw_text.substr(3)
	return raw_text


func is_menu_nav_pressed(event: InputEvent, primary_action: String, fallback_action: String = "") -> bool:
	var matched: bool = event.is_action_pressed(primary_action) or (not fallback_action.is_empty() and event.is_action_pressed(fallback_action))
	if not matched:
		return false
	if event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event as InputEventJoypadMotion
		if absf(jm.axis_value) < MENU_STICK_THRESHOLD:
			return false
		var now_ms: int = Time.get_ticks_msec()
		var last_ms: int = int(_menu_stick_last_ms.get(primary_action, 0))
		if now_ms - last_ms < MENU_STICK_REPEAT_MS:
			return false
		_menu_stick_last_ms[primary_action] = now_ms
	return true


func rumble(weak_magnitude: float, strong_magnitude: float, duration: float) -> void:
	if not is_using_gamepad or not GameState.gamepad_vibration:
		return
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return
	var dev: int = _last_joy_device if pads.has(_last_joy_device) else pads[0]
	Input.start_joy_vibration(dev, clampf(weak_magnitude, 0.0, 1.0), clampf(strong_magnitude, 0.0, 1.0), maxf(0.02, duration))


func rumble_pulse() -> void:
	# Pulse doux (0.15s) : brasero dégelé, accord de cristal, carillon de résonance
	rumble(0.24, 0.08, 0.15)


func rumble_unlock() -> void:
	# Vibration brève et légère (0.25s) : ouverture de passage verrouillé ou révélation finale
	rumble(0.34, 0.18, 0.25)
