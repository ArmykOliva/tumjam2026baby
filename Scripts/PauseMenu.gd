
class_name PauseMenu
extends CanvasLayer
## Esc in a level: the game stops and this comes up (resume, restart, main menu, quit). Run puts one
## in every level. It stays out of the way when something else has stopped the game: the death
## screen, the ending, the replay.

@export_file("*.tscn") var main_menu_path: String = "res://ui/menu.tscn"

@onready var menu: Control = $Control

@onready var resume_button: Button = $Control/CenterContainer/VBoxContainer/ResumeButton
@onready var restart_button: Button = $Control/CenterContainer/VBoxContainer/RestartButton
@onready var main_menu_button: Button = $Control/CenterContainer/VBoxContainer/MainMenuButton
@onready var quit_button: Button = $Control/CenterContainer/VBoxContainer/QuitButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	menu.hide()

	resume_button.pressed.connect(resume_game)
	restart_button.pressed.connect(restart_level)
	main_menu_button.pressed.connect(return_to_main_menu)
	quit_button.pressed.connect(quit_game)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("Pause"):
		if event.is_echo():
			return
		# dead, the ending, or anything else that has stopped the game: not ours to resume
		if GameManager.is_game_over or (get_tree().paused and not menu.visible):
			return

		if get_tree().paused:
			resume_game()
		else:
			pause_game()

		get_viewport().set_input_as_handled()


func pause_game() -> void:
	get_tree().paused = true
	menu.show()
	resume_button.grab_focus()


func resume_game() -> void:
	menu.hide()
	get_tree().paused = false


func restart_level() -> void:
	menu.hide()
	GameManager.restart()  # the run's own state goes too (and it unpauses)


func return_to_main_menu() -> void:
	if main_menu_path.is_empty():
		return

	menu.hide()
	GameManager.reset_run()
	var checkpoint := get_node_or_null("/root/Checkpoint")
	if checkpoint:
		checkpoint.call("clear")  # a new game from the menu starts from the start
	get_tree().change_scene_to_file(main_menu_path)


func quit_game() -> void:
	get_tree().quit()
