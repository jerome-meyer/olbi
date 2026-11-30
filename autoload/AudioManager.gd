extends Node

## Gestionnaire audio centralisé (bus Master / Music / SFX, préchargement WAV Windows-safe,
## réverbération contextuelle CrystalCaves & BellTowerSanctuary, effet cocon intérieurs & ducking cinématique).
## Ne touche jamais à assets/audio/ambient.ogg (la piste de 15 min continue sur le bus Music).

const SFX_DIR: String = "res://assets/audio/sfx/"
const POOL_SIZE: int = 8

const REVERB_ZONES: Array[String] = ["crystal_caves", "bell_tower_sanctuary"]
const INTERIOR_ZONES: Array[String] = [
	"fox_burrow",
	"rabbit_warren",
	"hamlet_house",
	"hamlet_workshop",
	"beaver_lodge",
	"ermine_hollow",
	"bell_tower_sanctuary",
	"train_car_interior",
	"station_waiting_room"
]

const SURFACE_BY_ZONE: Dictionary = {
	"forest": "step_snow",
	"hamlet": "step_snow",
	"dead_woods": "step_snow",
	"viaduct_approach": "step_snow",
	"summit_station": "step_snow",
	"mirror_lake": "step_ice",
	"crystal_caves": "step_stone",
	"ermine_hollow": "step_stone",
	"fox_burrow": "step_wood",
	"rabbit_warren": "step_wood",
	"hamlet_house": "step_wood",
	"hamlet_workshop": "step_wood",
	"beaver_lodge": "step_wood",
	"bell_tower_sanctuary": "step_wood",
	"train_car_interior": "step_wood",
	"station_waiting_room": "step_wood"
}

const ALL_SFX_NAMES: Array[String] = [
	"step_snow_1", "step_snow_2", "step_snow_3",
	"step_ice_1", "step_ice_2", "step_ice_3",
	"step_stone_1", "step_stone_2", "step_stone_3",
	"step_wood_1", "step_wood_2", "step_wood_3",
	"sfx_thaw_tick", "sfx_brazier_ignite", "sfx_brazier_fail",
	"sfx_crystal_cyan", "sfx_crystal_emerald", "sfx_crystal_amber",
	"sfx_chime_large", "sfx_chime_medium", "sfx_chime_small",
	"sfx_passage_unlock",
	"sfx_echo_whisper",
	"sfx_ui_move", "sfx_ui_confirm", "sfx_ui_cancel",
	"sfx_page_turn", "sfx_clock_tick",
	"sfx_fox_yap", "sfx_switch_clank"
]

var _sfx_cache: Dictionary = {} # String -> AudioStream
var _pool: Array[AudioStreamPlayer] = []
var _pool_cursor: int = 0
var _last_variant_by_group: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _music_duck_db: float = 0.0
var _duck_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_ensure_buses()
	_build_sfx_pool()
	_preload_all_sfx()
	apply_bus_volumes()
	_apply_zone_acoustics(GameState.current_zone)

	if not GameState.settings_changed.is_connected(apply_bus_volumes):
		GameState.settings_changed.connect(apply_bus_volumes)
	if not GameState.zone_changed.is_connected(_apply_zone_acoustics):
		GameState.zone_changed.connect(_apply_zone_acoustics)


func _exit_tree() -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	if GameState.settings_changed.is_connected(apply_bus_volumes):
		GameState.settings_changed.disconnect(apply_bus_volumes)
	if GameState.zone_changed.is_connected(_apply_zone_acoustics):
		GameState.zone_changed.disconnect(_apply_zone_acoustics)
	for p: AudioStreamPlayer in _pool:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_sfx_cache.clear()


func _ensure_buses() -> void:
	if AudioServer.get_bus_index(&"Music") < 0:
		var m_idx: int = AudioServer.bus_count
		AudioServer.add_bus(m_idx)
		AudioServer.set_bus_name(m_idx, &"Music")
		AudioServer.set_bus_send(m_idx, &"Master")
		var lp: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 4600.0
		lp.resonance = 0.5
		AudioServer.add_bus_effect(m_idx, lp, 0)
		AudioServer.set_bus_effect_enabled(m_idx, 0, false)

	if AudioServer.get_bus_index(&"SFX") < 0:
		var s_idx: int = AudioServer.bus_count
		AudioServer.add_bus(s_idx)
		AudioServer.set_bus_name(s_idx, &"SFX")
		AudioServer.set_bus_send(s_idx, &"Master")
		var rev: AudioEffectReverb = AudioEffectReverb.new()
		rev.room_size = 0.62
		rev.damping = 0.48
		rev.spread = 0.85
		rev.dry = 0.92
		rev.wet = 0.28
		AudioServer.add_bus_effect(s_idx, rev, 0)
		AudioServer.set_bus_effect_enabled(s_idx, 0, false)


func _build_sfx_pool() -> void:
	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPool_%d" % i
		player.bus = &"SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_pool.append(player)


func _preload_all_sfx() -> void:
	for sfx_name: String in ALL_SFX_NAMES:
		var stream: AudioStream = _load_wav_tolerant("%s%s.wav" % [SFX_DIR, sfx_name])
		if stream != null:
			_sfx_cache[sfx_name] = stream


func _load_wav_tolerant(res_path: String) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = ResourceLoader.load(res_path)
		if loaded is AudioStream:
			return loaded as AudioStream
	# Fallback Windows/sans-.import : lecture directe WAV 16-bit PCM mono/stéréo
	if not FileAccess.file_exists(res_path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
	if bytes.size() < 44:
		return null
	var channels: int = bytes.decode_u16(22)
	var mix_rate: int = bytes.decode_u32(24)
	var bits_per_sample: int = bytes.decode_u16(34)
	var data_offset: int = 12
	var data_size: int = 0
	while data_offset + 8 <= bytes.size():
		var chunk_id: String = bytes.slice(data_offset, data_offset + 4).get_string_from_ascii()
		var chunk_size: int = bytes.decode_u32(data_offset + 4)
		data_offset += 8
		if chunk_id == "data":
			data_size = mini(chunk_size, bytes.size() - data_offset)
			break
		data_offset += chunk_size
	if data_size <= 0 or bits_per_sample != 16:
		return null
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = maxi(8000, mix_rate)
	wav.stereo = (channels >= 2)
	wav.data = bytes.slice(data_offset, data_offset + data_size)
	return wav


func has_sfx(sfx_name: String) -> bool:
	return _sfx_cache.has(sfx_name)


func get_loaded_sfx_count() -> int:
	return _sfx_cache.size()


func apply_bus_volumes() -> void:
	var m_idx: int = AudioServer.get_bus_index(&"Music")
	if m_idx >= 0:
		var m_vol: float = clampf(GameState.music_volume, 0.0, 1.0)
		AudioServer.set_bus_mute(m_idx, m_vol <= 0.01)
		var m_db: float = -80.0 if m_vol <= 0.01 else (linear_to_db(m_vol) + _music_duck_db)
		AudioServer.set_bus_volume_db(m_idx, m_db)

	var s_idx: int = AudioServer.get_bus_index(&"SFX")
	if s_idx >= 0:
		var s_vol: float = clampf(GameState.sfx_volume, 0.0, 1.0)
		AudioServer.set_bus_mute(s_idx, s_vol <= 0.01)
		var s_db: float = -80.0 if s_vol <= 0.01 else linear_to_db(s_vol)
		AudioServer.set_bus_volume_db(s_idx, s_db)


func _apply_zone_acoustics(zone_name: String) -> void:
	# Réverbération douce sur SFX uniquement dans CrystalCaves & BellTowerSanctuary
	var s_idx: int = AudioServer.get_bus_index(&"SFX")
	if s_idx >= 0 and AudioServer.get_bus_effect_count(s_idx) > 0:
		AudioServer.set_bus_effect_enabled(s_idx, 0, REVERB_ZONES.has(zone_name))

	# Effet cocon discret dans les intérieurs/terriers : très léger filtre passe-bas sur Music
	var m_idx: int = AudioServer.get_bus_index(&"Music")
	if m_idx >= 0 and AudioServer.get_bus_effect_count(m_idx) > 0:
		AudioServer.set_bus_effect_enabled(m_idx, 0, INTERIOR_ZONES.has(zone_name))


func duck_music(extra_db: float = -7.0, duration: float = 1.4) -> void:
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_duck_tween.tween_method(_set_music_duck_db, _music_duck_db, extra_db, maxf(0.05, duration))


func unduck_music(duration: float = 1.8) -> void:
	duck_music(0.0, duration)


func _set_music_duck_db(val: float) -> void:
	_music_duck_db = val
	apply_bus_volumes()


func play_sfx(sfx_name: String, pitch_jitter: float = 0.05, volume_db: float = 0.0) -> void:
	if GameState.sfx_volume <= 0.01 or _pool.is_empty():
		return

	var resolved_name: String = sfx_name
	if not _sfx_cache.has(resolved_name):
		# Sélection automatique d'une variante (ex. "step_snow" -> "step_snow_1..3") sans répétition immédiate
		var variants: Array[String] = []
		for v: int in range(1, 4):
			var candidate: String = "%s_%d" % [sfx_name, v]
			if _sfx_cache.has(candidate):
				variants.append(candidate)
		if variants.is_empty():
			return
		var last_v: String = str(_last_variant_by_group.get(sfx_name, ""))
		var picked: String = variants[_rng.randi_range(0, variants.size() - 1)]
		if variants.size() > 1 and picked == last_v:
			var idx: int = (variants.find(picked) + _rng.randi_range(1, variants.size() - 1)) % variants.size()
			picked = variants[idx]
		_last_variant_by_group[sfx_name] = picked
		resolved_name = picked

	var stream: AudioStream = _sfx_cache.get(resolved_name, null) as AudioStream
	if stream == null:
		return

	var player: AudioStreamPlayer = _acquire_player()
	player.stream = stream
	player.volume_db = volume_db
	var jitter: float = absf(pitch_jitter)
	player.pitch_scale = 1.0 + (_rng.randf_range(-jitter, jitter) if jitter > 0.0001 else 0.0)
	player.play()


func play_footstep_for_zone(zone_name: String, speed_ratio: float = 1.0) -> void:
	var surface: String = str(SURFACE_BY_ZONE.get(zone_name, "step_snow"))
	var vol_db: float = lerpf(-13.5, -7.5, clampf(speed_ratio, 0.0, 1.0))
	play_sfx(surface, 0.08, vol_db)


func _acquire_player() -> AudioStreamPlayer:
	for p: AudioStreamPlayer in _pool:
		if not p.playing:
			return p
	var chosen: AudioStreamPlayer = _pool[_pool_cursor % _pool.size()]
	_pool_cursor = (_pool_cursor + 1) % _pool.size()
	return chosen
