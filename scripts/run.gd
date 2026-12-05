class_name Run
extends Node
## One attempt at a level. Put one in every level.
##   - Records the run (RunRecorder).
##   - Ends it when the player walks into a LevelExit carrying the pot.
##   - Then plays the real-world replay of the best moments (ReplayPlayer).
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


func _connect_exits() -> void:
	for exit in get_tree().get_nodes_in_group("exit"):
		(exit as LevelExit).player_exited.connect(_on_player_exited)


func _on_player_exited(player: PlayerController) -> void:
	# The way out only counts with the pot (design doc, Endings).
	if is_over or player.is_dead or player.carried_pot == null:
		return
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	escaped.emit()
	end_run()


func end_run() -> void:
	if is_over:
		return
	is_over = true
	recorder.stop()
	_play_replay.call_deferred()


func _play_replay() -> void:
	replay = ReplayPlayer.new()
	get_tree().current_scene.add_child(replay)
	replay.finished.connect(func() -> void: replay.show_text("You escaped\nEnter to restart"))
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
