class_name Run
extends Node
## One attempt at a level. Put one in every level.
##   - Records the run (RunRecorder).
##   - Ends it when the player walks into a LevelExit carrying the pot: he walks out through
##     the door (still recorded), then disappears.
##   - Then plays the real-world replay: the best moments, always ending with the escape.
##   - Enter restarts once it's over.
## The endings (design doc, section 8) will come in between the escape and the replay.
##
## Debug builds: F4 ends the run now and plays the replay of what was recorded so far.

signal escaped

var recorder: RunRecorder
var is_over: bool = false
var replay: ReplayPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	recorder = RunRecorder.new()
	recorder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(recorder)
	_connect_exits.call_deferred()


## Seconds the player takes to walk through the door, and how long the empty doorway stays in
## the recording after he's gone.
const WALK_OUT_TIME := 0.45
const GONE_TIME := 0.4


func _connect_exits() -> void:
	for exit in get_tree().get_nodes_in_group("exit"):
		(exit as LevelExit).player_exited.connect(_on_player_exited.bind(exit))


func _on_player_exited(player: PlayerController, exit: LevelExit) -> void:
	# The way out only counts with the pot (design doc, Endings).
	if is_over or player.is_dead or player.carried_pot == null:
		return
	is_over = true
	recorder.escape_time = recorder.time
	escaped.emit()

	# Out of the fight: no capture, no more hits, no more input.
	var pot := player.carried_pot
	pot.set_raised(false)
	player.invulnerable_left = INF
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)

	# Walk him through the door and out of sight, then end the recording.
	var beyond := exit.global_position + player.global_position.direction_to(exit.global_position) * 28.0
	var tween := create_tween()
	tween.tween_property(player, "global_position", beyond, WALK_OUT_TIME)
	tween.tween_callback(func() -> void:
		player.visible = false
		pot.visible = false)
	tween.tween_interval(GONE_TIME)
	tween.tween_callback(_finish)


## Ends the run where it is (F4 in debug builds).
func end_run() -> void:
	if is_over:
		return
	is_over = true
	_finish()


func _finish() -> void:
	recorder.stop()
	_play_replay.call_deferred()


func _play_replay() -> void:
	replay = ReplayPlayer.new()
	get_tree().current_scene.add_child(replay)
	var escaped_text := "You escaped" if recorder.escape_time >= 0.0 else "Run ended"
	replay.finished.connect(func() -> void: replay.show_text(escaped_text + "\nEnter to restart"))
	replay.start(recorder)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ENTER and is_over:
		get_viewport().set_input_as_handled()
		get_tree().paused = false
		get_tree().reload_current_scene()
	elif event.keycode == KEY_F4 and OS.is_debug_build() and not is_over:
		end_run()
