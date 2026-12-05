class_name Run
extends Node
## One attempt at a level. Put one in every level that has an exit.
##   - Records the run (RunRecorder).
##   - After the escape (LevelExit -> GameManager.escape): the recording runs on while the player
##     walks out through the door, the ending shows, then the real-world replay plays: the best
##     moments, always ending with the escape. Then the ending again, and Enter restarts.
## Deaths and captures get no replay: Enter restarts right away (GameManager).
##
## Debug builds: F4 ends the run now and plays the replay of what was recorded so far.

## How long the recording goes on after he reaches the door: he walks out, then the doorway
## stays empty for a moment.
const RECORD_AFTER_ESCAPE := 0.9
## How long the ending text shows before the replay starts.
const ENDING_BEFORE_REPLAY := 3.0

var recorder: RunRecorder
var replay: ReplayPlayer
var is_over: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	recorder = RunRecorder.new()
	recorder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(recorder)
	GameManager.escaped.connect(_on_escaped)


func _on_escaped(ending: String) -> void:
	if is_over:
		return
	is_over = true
	recorder.escape_time = recorder.time
	# A tween on this node, so it simply stops if the level restarts meanwhile.
	var tween := create_tween()
	tween.tween_interval(RECORD_AFTER_ESCAPE)
	tween.tween_callback(recorder.stop)
	tween.tween_interval(ENDING_BEFORE_REPLAY - RECORD_AFTER_ESCAPE)
	tween.tween_callback(_play_replay.bind(GameManager.ending_text(ending)))


## Ends the run where it is and plays the replay (F4 in debug builds).
func end_run() -> void:
	if is_over:
		return
	is_over = true
	GameManager.game_over("ended")
	recorder.stop()
	_play_replay("Run ended")


func _play_replay(final_text: String) -> void:
	replay = ReplayPlayer.new()
	get_tree().current_scene.add_child(replay)
	replay.finished.connect(func() -> void: replay.show_text(final_text + "\n\nEnter to restart"))
	replay.start(recorder)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F4 and OS.is_debug_build() and not is_over:
		get_viewport().set_input_as_handled()
		end_run()
