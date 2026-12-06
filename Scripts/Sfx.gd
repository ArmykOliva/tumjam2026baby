extends Node
## Sound effects (autoload "Sfx"). One call from anywhere:
##     Sfx.play("pistol_shot", global_position)      # in the world: heard around that point
##     Sfx.play("ui_pickup")                          # no position: a UI / player sound
## A sound named "x" is any of: audio/sfx/x.ogg, audio/sfx/x.wav, or variants x_1 .. x_8 (.ogg /
## .wav): one is picked at random, never the same twice in a row, with a little pitch variation,
## so repeats don't sound like a machine gun of the same sample. A name with no file is silent,
## so hooks can be wired before their sound exists.
## Volumes per sound live in LEVELS (dB); everything goes through the "SFX" bus.

## Loudness per sound (dB), on top of the file's own level. Tune here, not in the hooks.
const LEVELS := {}
## Pitch spread per sound (default PITCH_SPREAD); 0 for sounds that must keep their pitch.
const PITCH := {"dialog_player": 0.0, "dialog_penguin": 0.0, "smg_shot": 0.03}  # SMG: tight, not warbly
const PITCH_SPREAD := 0.07
const MAX_VARIANTS := 8
## How many world sounds can play at once, and how far away a sound is still heard (px).
const VOICES := 32
const HEAR_DISTANCE := 700.0
## The same sound starting again within this many seconds is skipped (shotgun pellets, a burst
## of hits in one frame).
const MIN_GAP := 0.03

var _bus := "SFX"
var _cache: Dictionary = {}     # name -> Array[AudioStream]
var _last_pick: Dictionary = {} # name -> index
var _last_time: Dictionary = {} # name -> msec
var _world: Array[AudioStreamPlayer2D] = []
var _ui: Array[AudioStreamPlayer] = []
var _next_world := 0
var _next_ui := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(_bus) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, _bus)
		AudioServer.set_bus_send(i, "Master")
	# a limiter on the master output: many shots at once don't clip
	var has_limiter := false
	for e in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, e) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, limiter)
	for i in VOICES:
		var p := AudioStreamPlayer2D.new()
		p.bus = _bus
		p.max_distance = HEAR_DISTANCE
		p.attenuation = 1.6
		add_child(p)
		_world.append(p)
	for i in 8:
		var u := AudioStreamPlayer.new()
		u.bus = _bus
		add_child(u)
		_ui.append(u)


## Plays a sound. `at`: a world position (Vector2) or null for a non-positional sound.
## Returns false if there's no such sound.
func play(sound: String, at: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> bool:
	var streams := _streams(sound)
	if streams.is_empty():
		return false
	var now := Time.get_ticks_msec()
	if now - int(_last_time.get(sound, -100000)) < int(MIN_GAP * 1000.0):
		return false
	_last_time[sound] = now
	var index := randi() % streams.size()
	if streams.size() > 1 and index == _last_pick.get(sound, -1):
		index = (index + 1) % streams.size()
	_last_pick[sound] = index
	var spread: float = PITCH.get(sound, PITCH_SPREAD)
	var final_pitch := pitch * (1.0 + randf_range(-spread, spread))
	var db: float = LEVELS.get(sound, 0.0) + volume_db
	if at is Vector2:
		var p := _world[_next_world]
		_next_world = (_next_world + 1) % _world.size()
		p.stop()
		p.stream = streams[index]
		p.global_position = at
		p.volume_db = db
		p.pitch_scale = final_pitch
		p.play()
	else:
		var u := _ui[_next_ui]
		_next_ui = (_next_ui + 1) % _ui.size()
		u.stop()
		u.stream = streams[index]
		u.volume_db = db
		u.pitch_scale = final_pitch
		u.play()
	return true


## True if a sound has at least one file.
func has(sound: String) -> bool:
	return not _streams(sound).is_empty()


func _streams(sound: String) -> Array:
	if _cache.has(sound):
		return _cache[sound]
	var found: Array = []
	var names := [sound]
	for i in range(1, MAX_VARIANTS + 1):
		names.append("%s_%d" % [sound, i])
	for n in names:
		for ext in [".ogg", ".wav"]:
			var path: String = "res://audio/sfx/%s%s" % [n, ext]
			if ResourceLoader.exists(path):
				found.append(load(path))
				break
	_cache[sound] = found
	return found
