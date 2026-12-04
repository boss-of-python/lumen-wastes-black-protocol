# AudioDirector.gd
# 4-stem adaptive crossfade music + procedural/pooled SFX.
# 100% offline: all stems and SFX are local res:// resources, mixed at runtime.
extends Node

const STEM_COVERT := "stem_covert_ambient"
const STEM_COMBAT := "stem_tactical_combat"
const STEM_BOSS := "stem_mythic_boss"
const STEM_ESCAPE := "stem_escape_crescendo"

const STEM_PATH_FMT: String = "res://assets/audio/%s.wav"

const SFX_POOL_SIZE: int = 24

var _music_bus: int = -1
var _sfx_bus: int = -1
var _stems: Dictionary = {}
var _stem_requests: Dictionary = {}
var _sfx_pool: Array = []
var _current_stem: String = STEM_COVERT
var _fade_active: bool = false

signal stem_changed(stem_name: String)

func _ready() -> void:
	_music_bus = AudioServer.get_bus_index("Music")
	_sfx_bus = AudioServer.get_bus_index("SFX")
	if _music_bus >= 0:
		AudioServer.set_bus_volume_db(_music_bus, -14.0)
	if _sfx_bus >= 0:
		AudioServer.set_bus_volume_db(_sfx_bus, -6.0)
	_build_sfx_pool()
	# Defer stem loading so the splash screen renders first. Loading 4 large
	# WAV stems synchronously in _ready() blocks the main thread before the
	# first frame draws, causing a visible startup freeze on mobile devices.
	call_deferred("_build_stems")

func _build_stems() -> void:
	for stem_name in [STEM_COVERT, STEM_COMBAT, STEM_BOSS, STEM_ESCAPE]:
		var path := STEM_PATH_FMT % stem_name
		if not ResourceLoader.exists(path):
			continue
		# Use threaded async loading so the main thread is never blocked
		# decompressing large WAV files. This prevents startup freezes on
		# mobile where loading 44MB of PCM data synchronously would block
		# the splash screen transition. Store the path string as the key;
		# load_threaded_get_status() and load_threaded_get() both take the
		# path, not a request ID.
		ResourceLoader.load_threaded_request(path)
		_stem_requests[stem_name] = path
	# Once all requests complete, start the default music.
	# We poll in _process until each request finishes.

func _process(_delta: float) -> void:
	if _stem_requests.is_empty():
		return
	for stem_name in _stem_requests.keys():
		var path: String = _stem_requests[stem_name]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_stem_requests.erase(stem_name)
			continue
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var res := ResourceLoader.load_threaded_get(path)
		if res != null:
			_stems[stem_name] = res as AudioStreamWAV
		_stem_requests.erase(stem_name)
	# Start default music once all stems are loaded. Clear _current_stem
	# first so switch_stem() doesn't early-return on the stem-equality check.
	if _stem_requests.is_empty() and not _stems.is_empty() and not _fade_active:
		_current_stem = ""
		switch_stem(STEM_COVERT, 0.0)

func _build_sfx_pool() -> void:
	_sfx_pool.clear()
	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"
		add_child(player)
		_sfx_pool.append(player)

func _get_free_sfx() -> AudioStreamPlayer:
	for player in _sfx_pool:
		if not player.is_playing():
			return player
	return _sfx_pool[0]

func switch_stem(stem_name: String, fade_time: float = 1.2) -> void:
	if not _stems.has(stem_name):
		return
	if stem_name == _current_stem and not _fade_active:
		return
	var old_stream: AudioStream = _stems.get(_current_stem, null)
	var new_stream := _stems[stem_name] as AudioStreamWAV
	if new_stream == null:
		return
	_fade_active = true
	# Fade out the old stem, then fade in the new one.
	if old_stream != null:
		_fade_stream(old_stream, fade_time, true)
	_fade_stream(new_stream, fade_time, false)
	_current_stem = stem_name
	stem_changed.emit(stem_name)

func _fade_stream(stream: AudioStreamWAV, fade_time: float, is_old: bool) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "Music"
	add_child(player)
	# Old stems fade from normal volume down to silence; new stems fade
	# from silence up to normal volume.
	var start_db: float = -14.0 if is_old else -80.0
	var end_db: float = -80.0 if is_old else -14.0
	player.volume_db = start_db
	player.play()
	var tween := create_tween()
	tween.set_parallel(false)
	tween.tween_method(
		func(v: float) -> void: player.volume_db = v,
		start_db, end_db, fade_time)
	tween.tween_callback(func() -> void: player.queue_free())
	# Reset the fade flag once both the old and new stem tweens have
	# completed, so switch_stem() can be called again.
	tween.tween_callback(func() -> void: _fade_active = false)

func get_current_stem() -> String:
	return _current_stem

func stop_all_music(fade_time: float = 0.4) -> void:
	for stem_name in _stems:
		var stream := _stems[stem_name] as AudioStreamWAV
		if stream != null:
			_fade_stream(stream, fade_time, true)

func play_sfx(sfx_type: String, pitch_variation: float = 0.0) -> void:
	var player := _get_free_sfx()
	if player == null:
		return
	var stream := _synthesize_sfx(sfx_type)
	if stream == null:
		return
	player.stream = stream
	if pitch_variation > 0.0:
		player.pitch_scale = 1.0 + randf() * pitch_variation * 2.0 - pitch_variation
	player.play()

func _synthesize_sfx(sfx_type: String) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	var sr: int = 44100
	var duration: float = 0.12
	var buf := PackedByteArray()
	var len := int(duration * float(sr))
	buf.resize(len * 2)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var freq := 220.0
	var decay := 6.0
	match sfx_type:
		"shot":
			freq = 180.0
			decay = 14.0
		"melee":
			freq = 140.0
			decay = 10.0
		"explosion":
			freq = 70.0
			decay = 8.0
		"jump":
			freq = 440.0
			decay = 12.0
		"dash":
			freq = 620.0
			decay = 16.0
		"pickup":
			freq = 880.0
			decay = 10.0
		"radio":
			freq = 320.0
			decay = 6.0
		_:
			freq = 220.0
			decay = 6.0
	var phase := 0.0
	for i in len:
		var t := float(i) / float(sr)
		var amp := exp(-decay * t)
		var val: float = 0.0
		if sfx_type == "explosion":
			val = (rng.randf() * 2.0 - 1.0) * amp
		else:
			phase += 2.0 * PI * freq / float(sr)
			val = sin(phase) * amp
		var s: int = clamp(int(val * 24000.0), -32768, 32767)
		# 16-bit little-endian PCM. pack_half() is Godot 3 only; build the
		# two bytes directly from the signed 16-bit sample (low byte first).
		var u: int = s & 0xFFFF
		buf[i * 2] = u & 0xFF
		buf[i * 2 + 1] = (u >> 8) & 0xFF
	stream.data = buf
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.loop = false
	return stream

func play_radio_chatter() -> void:
	play_sfx("radio")

func play_hit_stop_sfx() -> void:
	play_sfx("melee", 0.1)
