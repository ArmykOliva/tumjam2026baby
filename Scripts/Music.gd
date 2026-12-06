extends Node
## The music, and the beat everything else can pulse to (autoload "Music").
##   - Menu (and the intro): the menu theme, looping.
##   - A level: quiet at first. The alarm (GameManager.combat_started) starts the theme; every
##     KILLS_PER_LAYER kills move it one layer up. Each layer is the same loop with more
##     instruments (audio/music/theme/0..4.wav), so the layers play together, locked to the same
##     sample, and a step up only crossfades to the next one: the music never jumps in time.
##   - The player dies: the music gets muffled. A restart goes back to quiet.
##   - After an escape the music fades out under the ending text; the real-world replay plays
##     the ending theme.
## It also adds LevelFx (the pulsing void outside the building, kill flashes) to every level.
##
## Kills count from GameManager.enemies_killed (+ patients_killed, if it exists).

signal kill(world_position: Vector2)
## Every strong hit of the theme (twice per bar): strong = the first hit of a bar.
signal beat(strong: bool)

const MENU_THEME := preload("res://audio/music/menu.mp3")
const THEME_LAYERS: Array[AudioStream] = [
	preload("res://audio/music/theme/0.wav"),
	preload("res://audio/music/theme/1.wav"),
	preload("res://audio/music/theme/2.wav"),
	preload("res://audio/music/theme/3.wav"),
	preload("res://audio/music/theme/4.wav"),
]
const ENDING_THEME := preload("res://audio/music/ending.wav")
const LEVEL_FX := preload("res://effects/level_fx.gd")

## Scenes that play the menu theme.
const MENU_SCENES := ["res://ui/menu.tscn", "res://levels/intro.tscn"]

## Loudness of each piece (dB). The menu file is quiet, the ending loud.
const MENU_DB := 6.0
const THEME_DB := 0.0
const ENDING_DB := -3.0
const SILENT_DB := -80.0
## Crossfade when a kill moves the theme a layer up.
const LAYER_FADE := 0.25
## Kills it takes to move the theme a layer up.
const KILLS_PER_LAYER := 5
## The theme's loop has 8 strong hits (every half bar at 83 bpm), the first one at 0.
const HITS_PER_LOOP := 8
## The muffle when the player dies.
const DEATH_CUTOFF_HZ := 650.0
const DEATH_DB := -5.0

enum Mode { NONE, MENU, LEVEL, ENDING }

var mode: int = Mode.NONE
## The theme layer playing now: -1 = quiet (no kill yet), 0..4.
var layer: int = -1
## 1 on each strong hit of the theme, decaying to 0 (for visuals).
var pulse: float = 0.0

var _bus_index: int = -1
var _muffle: AudioEffectLowPassFilter
var _menu: AudioStreamPlayer
var _theme: AudioStreamPlayer
var _theme_stream: AudioStreamSynchronized
var _ending: AudioStreamPlayer
var _loop_seconds: float = 1.0
var _scene: Node
var _kills_seen: int = 0
var _pending_flashes: int = 0
var _kills_toward_layer: int = 0
var _last_hit: int = -1
var _recent_bodies: Array[Vector2] = []
var _tweens: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_bus()
	_menu = _player("Menu", MENU_THEME)
	_ending = _player("Ending", ENDING_THEME)
	_build_theme()
	var menu_stream: AudioStream = MENU_THEME
	if menu_stream is AudioStreamMP3:
		(menu_stream as AudioStreamMP3).loop = true
	# the ending theme loops for as long as the replay and its end screen last
	var ending_stream: AudioStream = ENDING_THEME
	if ending_stream is AudioStreamWAV:
		var wav := ending_stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(floorf(wav.get_length() * wav.mix_rate))
	elif ending_stream is AudioStreamOggVorbis:
		(ending_stream as AudioStreamOggVorbis).loop = true
	get_tree().node_added.connect(_on_node_added)
	GameManager.game_over_started.connect(_on_game_over)
	GameManager.escaped.connect(_on_escaped)
	GameManager.combat_started.connect(_on_combat_started)


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _scene and scene != null:
		_scene = scene
		_on_scene_changed(scene)
	if mode == Mode.LEVEL:
		_count_kills()
	_track_beat()
	pulse = maxf(0.0, pulse - delta * 3.0)


## Where the theme is in its loop, in seconds (what you hear now).
func theme_position() -> float:
	if not _theme.playing:
		return 0.0
	var at := _theme.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	return fposmod(at, _loop_seconds)


## 0..1: how intense the music is (0 quiet, 1 the last layer).
func intensity() -> float:
	return 0.0 if layer < 0 else float(layer + 1) / THEME_LAYERS.size()


## Starts the theme or moves it a layer up (what a kill does).
## Jumps straight to a layer (a checkpoint's respawn): starts the theme if it's quiet.
func set_layer(target: int) -> void:
	target = mini(target, THEME_LAYERS.size() - 1)
	while layer < target:
		layer_up()


func layer_up() -> void:
	if layer >= THEME_LAYERS.size() - 1:
		return
	var starting := layer < 0 or not _theme.playing
	layer = maxi(layer + 1, 0)
	if starting:
		# From the top of the loop (also if the last run's theme is still fading out).
		_kill_tween(_theme.name)
		for i in THEME_LAYERS.size():
			_kill_tween("layer%d" % i)
			_theme_stream.set_sync_stream_volume(i, THEME_DB if i == layer else SILENT_DB)
		_theme.volume_db = 0.0
		_theme.play()
		_last_hit = -1
		return
	for i in THEME_LAYERS.size():
		var target := THEME_DB if i == layer else SILENT_DB
		var from := _theme_stream.get_sync_stream_volume(i)
		if not is_equal_approx(from, target):
			_fade_layer(i, from, target)


# --- scenes -----------------------------------------------------------------------------------

func _on_scene_changed(scene: Node) -> void:
	_recent_bodies.clear()
	_pending_flashes = 0
	_set_muffle(false, 0.3)
	if scene.scene_file_path in MENU_SCENES:
		_enter_menu()
	elif get_tree().get_first_node_in_group("player") != null:
		_enter_level(scene)
	else:
		mode = Mode.NONE
		_fade_out_all(0.5)


func _enter_menu() -> void:
	_fade_out(_theme, 0.4, true)
	_fade_out(_ending, 0.4, true)
	layer = -1
	if mode != Mode.MENU or not _menu.playing:
		_menu.play()
		_set_volume(_menu, MENU_DB, 0.0)
	mode = Mode.MENU


## Every level (and every restart) starts quiet.
func _enter_level(scene: Node) -> void:
	mode = Mode.LEVEL
	layer = -1
	_kills_seen = _kill_count()
	_kills_toward_layer = 0
	_fade_out(_menu, 1.5, true)
	_fade_out(_theme, 0.3, true)
	_fade_out(_ending, 0.3, true)
	scene.add_child(LEVEL_FX.new())


func _kill_count() -> int:
	var patients = GameManager.get("patients_killed")
	return GameManager.enemies_killed + (patients if patients is int else 0)


func _count_kills() -> void:
	# The flashes for last frame's kills: their bodies are on the floor by now (a body is added
	# deferred, a frame after the kill counts), so the flash can start where the body lies.
	while _pending_flashes > 0:
		_pending_flashes -= 1
		var at: Vector2 = _recent_bodies.pop_front() if not _recent_bodies.is_empty() 				else _player_position()
		kill.emit(at)
	var kills := _kill_count()
	if kills < _kills_seen:  # the counters were reset
		_kills_seen = kills
	while _kills_seen < kills:
		_kills_seen += 1
		if GameManager.is_game_over:
			continue
		_pending_flashes += 1
		if layer < 0 or not _theme.playing:
			layer_up()  # a kill before any alarm: the theme starts now
			continue
		_kills_toward_layer += 1
		if _kills_toward_layer >= KILLS_PER_LAYER:
			_kills_toward_layer = 0
			layer_up()


func _player_position() -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	return player.global_position if player else Vector2.ZERO


# --- events -----------------------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is ReplayPlayer:
		_play_ending()
	elif node is Sprite2D and node.is_in_group("bodies") and mode == Mode.LEVEL:
		_recent_bodies.append((node as Sprite2D).global_position)
		if _recent_bodies.size() > 8:
			_recent_bodies.pop_front()


## The alarm goes: the theme starts.
func _on_combat_started() -> void:
	if mode == Mode.LEVEL and (layer < 0 or not _theme.playing):
		_kills_toward_layer = 0
		layer_up()


func _on_game_over() -> void:
	if GameManager.game_over_reason != "escaped":
		_set_muffle(true, 0.6)


## He reached the door: the music stops dead (the ending reveal, ui/ending/ending_reveal.gd).
func _on_escaped(_ending_name: String) -> void:
	cut()


## Stops all the music at once, no fade.
func cut() -> void:
	for player in [_menu, _theme, _ending]:
		_kill_tween(player.name)
		player.stop()
	for i in THEME_LAYERS.size():
		_kill_tween("layer%d" % i)
	layer = -1
	_last_hit = -1
	pulse = 0.0
	_set_muffle(false, 0.0)


func _play_ending() -> void:
	mode = Mode.ENDING
	_set_muffle(false, 0.2)
	_fade_out(_theme, 0.4, true)
	_fade_out(_menu, 0.4, true)
	_ending.play()
	_set_volume(_ending, ENDING_DB, 0.0)


# --- the beat ---------------------------------------------------------------------------------

func _track_beat() -> void:
	if not _theme.playing or layer < 0:
		_last_hit = -1
		return
	var hit := int(theme_position() / (_loop_seconds / HITS_PER_LOOP))
	if hit != _last_hit:
		_last_hit = hit
		pulse = 1.0
		beat.emit(hit % 2 == 0)


# --- players, bus, fades ----------------------------------------------------------------------

func _make_bus() -> void:
	# Music -> BGM -> Master: the options menu's BGM slider sets BGM (ui/options_menu.gd), the
	# fades here work on Music, so neither undoes the other.
	if AudioServer.get_bus_index("BGM") == -1:
		AudioServer.add_bus()
		var bgm := AudioServer.bus_count - 1
		AudioServer.set_bus_name(bgm, "BGM")
		AudioServer.set_bus_send(bgm, "Master")
	_bus_index = AudioServer.get_bus_index("Music")
	if _bus_index == -1:
		AudioServer.add_bus()
		_bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus_index, "Music")
	AudioServer.set_bus_send(_bus_index, "BGM")
	_muffle = AudioEffectLowPassFilter.new()
	_muffle.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(_bus_index, _muffle)
	AudioServer.set_bus_effect_enabled(_bus_index, AudioServer.get_bus_effect_count(_bus_index) - 1,
			false)


func _player(player_name: String, stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	player.bus = "Music"
	add_child(player)
	return player


## All layers in one synchronized stream, every one looping at the same sample (the shortest
## file's length; they differ by a few milliseconds), so they can never drift apart.
func _build_theme() -> void:
	var frames := INF
	for stream in THEME_LAYERS:
		if stream is AudioStreamWAV:
			frames = minf(frames, floorf(stream.get_length() * (stream as AudioStreamWAV).mix_rate))
	_theme_stream = AudioStreamSynchronized.new()
	_theme_stream.stream_count = THEME_LAYERS.size()
	for i in THEME_LAYERS.size():
		var stream := THEME_LAYERS[i]
		if stream is AudioStreamWAV:
			var wav := stream as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(frames)
		_theme_stream.set_sync_stream(i, stream)
		_theme_stream.set_sync_stream_volume(i, SILENT_DB)
	var mix_rate := (THEME_LAYERS[0] as AudioStreamWAV).mix_rate if THEME_LAYERS[0] is AudioStreamWAV \
			else 44100
	_loop_seconds = frames / mix_rate if frames != INF else THEME_LAYERS[0].get_length()
	_theme = _player("Theme", _theme_stream)


func _fade_layer(index: int, from: float, to: float) -> void:
	var key := "layer%d" % index
	_kill_tween(key)
	var tween := _new_tween()
	_tweens[key] = tween
	# Fade in linear amplitude, so the crossfade doesn't dip.
	tween.tween_method(func(amount: float) -> void:
		_theme_stream.set_sync_stream_volume(index, linear_to_db(maxf(amount, 0.0001))),
		db_to_linear(from), db_to_linear(to), LAYER_FADE)


func _set_volume(player: AudioStreamPlayer, db: float, time: float) -> void:
	_kill_tween(player.name)
	if time <= 0.0:
		player.volume_db = db
		return
	var tween := _new_tween()
	_tweens[player.name] = tween
	tween.tween_property(player, "volume_db", db, time)


func _fade_out(player: AudioStreamPlayer, time: float, stop: bool) -> void:
	if not player.playing:
		return
	_kill_tween(player.name)
	var tween := _new_tween()
	_tweens[player.name] = tween
	tween.tween_property(player, "volume_db", SILENT_DB, time).set_ease(Tween.EASE_IN)
	if stop:
		tween.tween_callback(player.stop)
		if player == _theme:
			tween.tween_callback(func() -> void: layer = -1)


func _fade_out_all(time: float) -> void:
	for player in [_menu, _theme, _ending]:
		_fade_out(player, time, true)


func _set_muffle(on: bool, time: float) -> void:
	var effect := AudioServer.get_bus_effect_count(_bus_index) - 1
	_kill_tween("muffle")
	if on:
		var tween := _new_tween().set_parallel()
		_tweens["muffle"] = tween
		AudioServer.set_bus_effect_enabled(_bus_index, effect, true)
		tween.tween_property(_muffle, "cutoff_hz", DEATH_CUTOFF_HZ, time).set_ease(Tween.EASE_OUT) \
				.set_trans(Tween.TRANS_EXPO)
		tween.tween_method(func(db: float) -> void: AudioServer.set_bus_volume_db(_bus_index, db),
				AudioServer.get_bus_volume_db(_bus_index), DEATH_DB, time)
	else:
		_muffle.cutoff_hz = 20000.0
		AudioServer.set_bus_effect_enabled(_bus_index, effect, false)
		AudioServer.set_bus_volume_db(_bus_index, 0.0)


## Music fades run on real time: hit-stops and slow motion don't stretch them.
func _new_tween() -> Tween:
	return create_tween().set_ignore_time_scale(true)


func _kill_tween(key: String) -> void:
	var tween: Tween = _tweens.get(key)
	if tween and tween.is_valid():
		tween.kill()
	_tweens.erase(key)
