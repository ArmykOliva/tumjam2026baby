class_name PauseMenu
extends CanvasLayer
## Esc in a level: the game stops and this comes up (resume, options, restart, main menu, quit).
## Run puts one in every level. It stays out of the way when something else has stopped the game:
## the death screen, the ending, the replay.
##
## It looks like the main menu, small for the 640 x 360 game screen: the PAUSE title with its
## honey echoes swaying under it, and the pixel buttons (ui/menu_button.gd) building in one after
## another. Options: the music and sound volume and the screen shake (ui/options_menu.gd, saved by
## Scripts/Settings.gd). Up/down (or W/S) and Enter work as well as the mouse; Esc in the options
## goes back.

const TITLE := preload("res://ui/pause.png")
const TITLE_SCALE := 0.5
const TITLE_TOP := 22.0
const HONEY := Color(0.95, 0.72, 0.2)
## The echoes under the title, back to front: [darkness, drop px, sway px].
const ECHOES := [[0.14, 13.0, 15.0], [0.28, 9.0, 10.0], [0.5, 5.0, 5.0]]
const ECHO_SPEED := 2.0
const BUTTON_SIZE := Vector2(160, 28)
const BUTTON_LABEL_SCALE := 2
## The corner diamonds stick out 6 px above and below each button: the gap leaves room for both.
const BUTTON_GAP := 16.0
const BUTTONS_TOP := 114.0
## Between one button starting to build and the next.
const STAGGER := 0.06
const TINT := 0.72

@export_file("*.tscn") var main_menu_path: String = "res://ui/menu.tscn"

@onready var menu: Control = $Control
@onready var tint: ColorRect = $Control/ColorRect

var buttons: Array[PixelMenuButton] = []
var _title: TextureRect
var _echoes: Array[TextureRect] = []
var _options: OptionsMenu
var _back: PixelMenuButton
## The button the keys are on (-1: none yet).
var _selected := -1
var _in_options := false
## Bumped each time the menu opens or changes page: a build still staggering in from before stops.
var _page := 0
var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tint.mouse_filter = Control.MOUSE_FILTER_STOP  # the game under it doesn't get the clicks

	for e: Array in ECHOES:
		var echo := _title_rect()
		var d: float = e[0]
		echo.modulate = Color(HONEY.r * d, HONEY.g * d, HONEY.b * d)
		_echoes.append(echo)
	_title = _title_rect()

	var entries := [
		["RESUME", resume_game],
		["OPTIONS", _open_options],
		["RESTART", restart_level],
		["MAIN MENU", return_to_main_menu],
		["QUIT", quit_game],
	]
	for entry: Array in entries:
		var button := _button(entry[0])
		button.pressed.connect(entry[1])
		var index := buttons.size()
		button.mouse_entered.connect(func() -> void: _select(index, false))
		buttons.append(button)

	_options = OptionsMenu.new()
	_options.with_credits = false
	menu.add_child(_options)
	_back = _button("BACK")
	_back.pressed.connect(_close_options)

	_layout()
	menu.hide()


func _title_rect() -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = TITLE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = TITLE.get_size() * TITLE_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(rect)
	return rect


## A main-menu button at the game screen's size, building quicker (nobody waits in a pause menu).
func _button(text: String) -> PixelMenuButton:
	var button := PixelMenuButton.new()
	button.button_size = BUTTON_SIZE
	button.label_scale = BUTTON_LABEL_SCALE
	button.build_step_time = 0.07
	button.diamond_interval = 0.008
	button.typewriter_interval = 0.018
	button.color_fade_time = 0.2
	button.label_text = text
	menu.add_child(button)
	return button


func _layout() -> void:
	var s := menu.get_viewport_rect().size
	_title.position = Vector2(roundf((s.x - _title.size.x) / 2.0), TITLE_TOP)
	var x := roundf((s.x - BUTTON_SIZE.x) / 2.0)
	for i in buttons.size():
		buttons[i].position = Vector2(x, BUTTONS_TOP + i * (BUTTON_SIZE.y + BUTTON_GAP))
	_options.position = Vector2(roundf((s.x - _options.size.x) / 2.0), BUTTONS_TOP - 10.0)
	_back.position = Vector2(x, _options.position.y + _options.size.y + 10.0)


func _process(delta: float) -> void:
	if not menu.visible:
		return
	_t += delta
	var sway := sin(_t * ECHO_SPEED)
	for i in _echoes.size():
		var e: Array = ECHOES[i]
		_echoes[i].position = _title.position + Vector2(roundf(sway * float(e[2])), float(e[1]))


func _input(event: InputEvent) -> void:
	# held on to: a button can change the scene, and this menu leaves the tree with it
	var viewport := get_viewport()
	if event.is_action_pressed("Pause"):
		if event.is_echo():
			return
		# dead, the ending, or anything else that has stopped the game: not ours to resume
		if GameManager.is_game_over or (get_tree().paused and not menu.visible):
			return

		if _in_options:
			_close_options()
		elif get_tree().paused:
			resume_game()
		else:
			pause_game()

		viewport.set_input_as_handled()
		return

	if not menu.visible or _in_options:
		return
	if event.is_action_pressed("ui_down") or event.is_action_pressed("MoveDown"):
		_select(wrapi(_selected + 1, 0, buttons.size()) if _selected >= 0 else 0)
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("MoveUp"):
		_select(wrapi(_selected - 1, 0, buttons.size()) if _selected >= 0 else buttons.size() - 1)
	elif event.is_action_pressed("ui_accept") and _selected >= 0:
		buttons[_selected].press()
	else:
		return
	viewport.set_input_as_handled()


## Puts the keys on a button. `light`: highlight it (the mouse highlights by itself).
func _select(index: int, light: bool = true) -> void:
	if _selected >= 0 and _selected != index:
		buttons[_selected].set_hovered(false)
	_selected = index
	if light:
		buttons[index].set_hovered(true)


func pause_game() -> void:
	# a hit-stop caught half way would leave everything here crawling at its slow speed
	Engine.time_scale = 1.0
	get_tree().paused = true
	_in_options = false
	_selected = -1
	_options.visible = false
	_back.visible = false
	menu.show()
	tint.color = Color(0, 0, 0, 0)
	var fade := create_tween().set_ignore_time_scale(true).set_parallel()
	fade.tween_property(tint, "color:a", TINT, 0.18)
	for rect: TextureRect in _echoes + [_title]:
		rect.modulate.a = 0.0
		fade.tween_property(rect, "modulate:a", 1.0, 0.25)
	_build(buttons)


## The buttons build in one after another (stopping if the page changes meanwhile).
func _build(list: Array) -> void:
	_page += 1
	var page := _page
	for button: PixelMenuButton in list:
		if page != _page or not menu.visible:
			return
		button.play_build()
		await get_tree().create_timer(STAGGER, true, false, true).timeout


func _clear(list: Array) -> void:
	for button: PixelMenuButton in list:
		button.set_hovered(false)
		button.fade_out()


func _open_options() -> void:
	_in_options = true
	_selected = -1
	_clear(buttons)
	_options.visible = true
	_options.modulate.a = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(_options, "modulate:a", 1.0, 0.2)
	_build([_back])


func _close_options() -> void:
	_in_options = false
	_options.visible = false
	_clear([_back])
	_build(buttons)


func resume_game() -> void:
	_page += 1
	_clear(buttons + [_back])
	menu.hide()
	get_tree().paused = false


func restart_level() -> void:
	_page += 1
	menu.hide()
	GameManager.restart()  # the run's own state goes too (and it unpauses)


func return_to_main_menu() -> void:
	if main_menu_path.is_empty():
		return

	_page += 1
	menu.hide()
	GameManager.reset_run()
	var checkpoint := get_node_or_null("/root/Checkpoint")
	if checkpoint:
		checkpoint.call("clear")  # a new game from the menu starts from the start
	get_tree().change_scene_to_file(main_menu_path)


func quit_game() -> void:
	get_tree().quit()
