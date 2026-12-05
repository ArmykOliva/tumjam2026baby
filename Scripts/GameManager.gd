extends Node

signal combat_started
signal game_over_started
signal escaped(ending: String)
## An enemy died (the replay records it before it's freed).
signal enemy_died(enemy: Enemy)
## An innocent patient died (Patient.gd, just before it's freed). Patients nearby panic.
signal patient_died(patient: Node2D)

var is_combat_active: bool = false
## True once the player has died, until the level restarts.
var is_game_over: bool = false
## Why the run ended: "shot", "captured" (caught holding the pot up), or "escaped" (walked out
## with the pot).
var game_over_reason: String = ""
## How many enemies died this run. The secret ending needs none.
var enemies_killed: int = 0
## How many innocent patients died this run (they are not enemies).
var patients_killed: int = 0
## After an escape: "secret", "good" or "bad" (design doc, Endings).
var ending: String = ""


func _ready() -> void:
	# Keep listening for Enter even if the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS


func start_combat() -> void:
	if is_combat_active:
		return

	is_combat_active = true
	combat_started.emit()
	# The alarm lights in the level start flashing.
	get_tree().call_group("alarm", "set_on", true)


## The player died. Enter restarts the level from here.
func game_over(reason: String = "shot") -> void:
	if is_game_over:
		return

	is_game_over = true
	game_over_reason = reason
	game_over_started.emit()


## The player walked out with the pot. Ends the run like a game over (the doors stop, Enter
## restarts), but with an ending instead of a death.
func escape(the_ending: String) -> void:
	if is_game_over:
		return
	is_game_over = true
	game_over_reason = "escaped"
	ending = the_ending
	escaped.emit(ending)


func enemy_killed(enemy: Enemy) -> void:
	enemies_killed += 1
	enemy_died.emit(enemy)


## A patient calls this when it dies.
func patient_killed(patient: Node2D) -> void:
	patients_killed += 1
	patient_died.emit(patient)


## Placeholder text for the endings (design doc, Endings). The HUD and the replay show it.
func ending_text(the_ending: String) -> String:
	match the_ending:
		"secret":
			return "Secret ending\nYou walked out without firing a shot"
		"bad":
			return "You escaped\nThe illusion falls away. The baby didn't make it"
		_:
			return "You escaped\nThe illusion falls away. The baby is alive"


## Reloads the current level from the start. This node lives on between scenes, so its own
## state is reset here too, or the enemies would start the new run already hostile.
func restart() -> void:
	is_combat_active = false
	is_game_over = false
	game_over_reason = ""
	enemies_killed = 0
	patients_killed = 0
	ending = ""
	get_tree().paused = false
	get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if not is_game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		restart()
