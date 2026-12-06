class_name Run
extends Node
## One attempt at a level. Put one in every level that has an exit.
##   - Records the run (RunRecorder), across checkpoint respawns: a respawn (the Checkpoint
##     autoload has a checkpoint for this level) goes on recording the same run, anything else
##     (a new game, a restart without a checkpoint, the restart after the ending) starts a new one.
##   - After the escape (LevelExit -> GameManager.escape): the recording stops where he reached
##     the door, he walks out to the other (ui/ending/confrontation.gd), they talk, the ending
##     reveal plays (ui/ending/ending_reveal.gd: the pot was a baby, the close-up and the ending
##     text), then the real-world replay with the other saying each moment to his face (the best
##     moments, always ending with the escape), and the end: the gun, the blood, the title, the
##     menu.
## Deaths and captures get no replay: Enter restarts right away (GameManager).
##
## Debug builds: F4 ends the run now and plays the replay of what was recorded so far.
## F7 plays the ending reveal now (he gets the pot if he hasn't got it) at harm level
## GameManager.debug_harm; each press moves on to the next level (1, 2, 3, 4, secret, 0, 1...).
## V picks how the other judges him in it: as usual, every mother dead, or
## everyone dead and everything smashed (the jumpscares, and he eats her).

## Without a reveal (a level built differently): how long the ending text shows before the
## replay starts.
const ENDING_BEFORE_REPLAY := 3.0
## Esc: the pause menu (Daniel's), in every level with a run.
const PAUSE_MENU := preload("res://Scenes/PauseMenu.tscn")

var recorder: RunRecorder
var replay: ReplayPlayer
var confrontation: Confrontation
var is_over: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _is_respawn():
		RunRecorder.clear_run()
	recorder = RunRecorder.new()
	recorder.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(recorder)
	GameManager.escaped.connect(_on_escaped)
	add_child(PAUSE_MENU.instantiate())


## A checkpoint respawn of this level (Checkpoint restores it after the reload).
func _is_respawn() -> bool:
	var checkpoint := get_node_or_null("/root/Checkpoint")
	var saved = checkpoint.get("saved") if checkpoint else null
	if not (saved is Dictionary) or (saved as Dictionary).is_empty():
		return false
	var level: Node = self
	while level.get_parent() != null and level.get_parent() != get_tree().root:
		level = level.get_parent()
	return saved.get("scene", "") == level.scene_file_path and not RunRecorder.lives.is_empty()


func _on_escaped(ending: String) -> void:
	if is_over:
		return
	is_over = true
	recorder.mark_escape()
	recorder.stop()  # he stops in the doorway: the recording ends there
	var text: String = GameManager.ending_text(ending)
	var reveal := EndingReveal.find(get_tree())
	if reveal:
		reveal.done.connect(_after_reveal.bind(ending, text))
		return
	# A tween on this node, so it simply stops if the level restarts meanwhile.
	var tween := create_tween()
	tween.tween_interval(ENDING_BEFORE_REPLAY)
	tween.tween_callback(_after_reveal.bind(ending, text))


## After the reveal the other (ui/ending/confrontation.gd, he met him at the door) shows him the
## replay, saying each moment to his face, and then the end: the gun, the blood, the title, the
## menu. The secret ending has no other: the replay, its text, then the title and the menu.
func _after_reveal(ending: String, text: String) -> void:
	confrontation = Confrontation.find(get_tree())
	if confrontation == null:
		confrontation = Confrontation.new()
		get_tree().current_scene.add_child(confrontation)
	if ending == "secret" or not confrontation.met:
		_play_replay(text, func() -> void:
			await get_tree().create_timer(4.0, true, false, true).timeout
			replay.queue_free()
			confrontation.outro())
		return
	_play_replay("", func() -> void:
		await get_tree().create_timer(0.8, true, false, true).timeout
		replay.queue_free()
		confrontation.resume(), confrontation)


## Ends the run where it is and plays the replay (F4 in debug builds).
func end_run() -> void:
	if is_over:
		return
	is_over = true
	GameManager.game_over("ended")
	recorder.stop()
	_play_replay("Run ended")


## The replay. on_done: what comes after it (the confrontation goes on, or the title); without it
## the text stays up and Enter restarts (F4's debug end).
func _play_replay(final_text: String, on_done: Callable = Callable(), commentator: Confrontation = null) -> void:
	replay = ReplayPlayer.new()
	get_tree().current_scene.add_child(replay)
	if commentator:
		commentator.watch(replay)  # no skipping, and the massacre's jumpscares
	if on_done.is_valid():
		replay.finished.connect(func() -> void:
			if final_text != "":
				replay.show_text(final_text)
			on_done.call())
	else:
		replay.finished.connect(func() -> void: replay.show_text(final_text + "\n\nEnter to restart"))
	replay.start(recorder)


## Plays the ending reveal now, at a harm level (-1 = secret). Debug (F7).
func debug_reveal(harm: int) -> bool:
	if is_over or GameManager.is_game_over:
		return false
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") as PlayerController
	var exits := tree.current_scene.find_children("*", "LevelExit", true, false)
	var pot := Honeypot.find(tree)
	if player == null or player.is_dead or exits.is_empty() or pot == null:
		return false
	if player.carried_pot == null:
		pot.global_position = player.global_position
		pot.call("_pick_up", player)
		pot.call("_follow_carrier")
	(exits[0] as LevelExit).debug_escape(player, harm)
	return true


## Debug (0): teleport the player to the left of the level's exit door.
func _debug_teleport_to_exit() -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var exits := get_tree().current_scene.find_children("*", "LevelExit", true, false)
	if player == null or player.is_dead or exits.is_empty():
		return
	var exit := exits[0] as LevelExit
	var left := -48.0
	var shape := exit.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is RectangleShape2D:
		left = -(shape.shape as RectangleShape2D).size.x * 0.5 - 16.0
	player.velocity = Vector2.ZERO
	player.global_position = exit.global_position + Vector2(left, 0.0)
	print("Teleport to exit (0): %s" % player.global_position)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and OS.is_debug_build()):
		return
	if event.keycode == KEY_0 and not is_over:
		get_viewport().set_input_as_handled()
		_debug_teleport_to_exit()
	elif event.keycode == KEY_F4 and not is_over:
		get_viewport().set_input_as_handled()
		end_run()
	elif event.keycode == KEY_V and not is_over:
		# the next F7 ending: as usual, every mother dead, or everyone dead and everything smashed
		var order := ["", "innocents", "massacre"]
		Confrontation.force_verdict = order[(order.find(Confrontation.force_verdict) + 1) % order.size()]
		print("Ending verdict (V): '%s'" % Confrontation.force_verdict)
	elif event.keycode == KEY_F7 and not is_over:
		get_viewport().set_input_as_handled()
		var harm: int = GameManager.debug_harm
		print("Ending reveal (F7): harm %s" % ("secret" if harm < 0 else str(harm)))
		if debug_reveal(harm):
			GameManager.debug_harm = 0 if harm == -1 else (-1 if harm == 4 else harm + 1)
