extends CanvasLayer

## Main menu.
## Idle (at startup and after 60s without cursor movement): logo centered,
## pulsing "MOVE THE CURSOR TO START" prompt below it.
## Active (cursor moved): logo slides up below the top edge, three buttons
## build themselves in below it. After 60s idle the buttons fade out again.

const IDLE_TIMEOUT := 60.0
const LOGO_TOP_MARGIN := 48.0
const BUTTON_START_Y_RATIO := 0.42
const BUTTON_SPACING := 80.0
const BUTTON_STAGGER := 0.18
const LOGO_TWEEN_TIME := 0.5
const BUTTON_WIDTH := 128.0  # must match PixelMenuButton.FINAL_SIZE.x

enum State { IDLE, ACTIVE }

@onready var root: Control = $MenuRoot
@onready var logo: TextureRect = $MenuRoot/Logo
@onready var prompt: PixelLabel = $MenuRoot/Prompt

var buttons: Array[PixelMenuButton] = []
var state: State = State.IDLE
var idle_time := 0.0
var pulse_t := 0.0
var dismissed := false
var _known_logo_texture: Texture2D

func _ready() -> void:
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_known_logo_texture = logo.texture

	for label in ["START", "OPTIONS", "EXIT"]:
		var button := PixelMenuButton.new()
		button.label_text = label
		button.pressed.connect(_on_button_pressed.bind(label))
		root.add_child(button)
		buttons.append(button)

	root.resized.connect(_reposition)
	_enter_idle()
	call_deferred("_reposition")

func _input(event: InputEvent) -> void:
	if dismissed:
		return
	if event is InputEventMouseMotion:
		_on_cursor_activity()

func _process(delta: float) -> void:
	pulse_t += delta
	if logo.texture != _known_logo_texture:
		_on_logo_texture_changed()
	if state == State.IDLE and prompt.visible:
		# Slowly fading in and out.
		prompt.modulate.a = 0.45 + 0.45 * sin(pulse_t * 2.0)
	if state == State.ACTIVE and not dismissed:
		idle_time += delta
		if idle_time >= IDLE_TIMEOUT:
			_enter_idle()

func _on_cursor_activity() -> void:
	if state == State.IDLE:
		_enter_active()
	else:
		idle_time = 0.0

func _enter_idle() -> void:
	state = State.IDLE
	idle_time = 0.0
	prompt.visible = true
	for button in buttons:
		button.fade_out()
	_tween_logo(_logo_idle_pos())
	_reposition()

func _enter_active() -> void:
	state = State.ACTIVE
	idle_time = 0.0
	prompt.visible = false
	_tween_logo(_logo_active_pos())
	_reposition()
	for i in range(buttons.size()):
		if i > 0:
			await get_tree().create_timer(BUTTON_STAGGER).timeout
		if state != State.ACTIVE:  # went idle again while staggering
			return
		buttons[i].play_build()

func _dismiss() -> void:
	dismissed = true
	prompt.visible = false
	for button in buttons:
		button.fade_out()

func _tween_logo(target: Vector2) -> void:
	var tw := create_tween()
	tw.tween_property(logo, "position", target, LOGO_TWEEN_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _logo_size() -> Vector2:
	if logo.texture != null:
		return logo.texture.get_size()
	return logo.custom_minimum_size

func _logo_idle_pos() -> Vector2:
	return (root.size - _logo_size()) / 2.0

func _logo_active_pos() -> Vector2:
	return Vector2((root.size.x - _logo_size().x) / 2.0, LOGO_TOP_MARGIN)

func _on_logo_texture_changed() -> void:
	# Assign the game logo to the Logo node's texture in the editor;
	# once set, the layout adapts to its real size.
	_known_logo_texture = logo.texture
	if logo.texture != null:
		logo.custom_minimum_size = logo.texture.get_size()
	logo.size = _logo_size()
	_reposition()

func _reposition() -> void:
	if root.size == Vector2.ZERO:
		return
	logo.size = _logo_size()
	if state == State.IDLE:
		logo.position = _logo_idle_pos()
	else:
		logo.position = _logo_active_pos()
	# Prompt sits centered below the logo.
	prompt.position = Vector2(
		(root.size.x - prompt.size.x) / 2.0,
		logo.position.y + logo.size.y + 32.0
	)
	# Buttons in a centered column below the logo area.
	var start_y := root.size.y * BUTTON_START_Y_RATIO
	for i in range(buttons.size()):
		buttons[i].position = Vector2(
			(root.size.x - BUTTON_WIDTH) / 2.0,
			start_y + i * BUTTON_SPACING
		)

func _on_button_pressed(label: String) -> void:
	match label:
		"START":
			# TODO: hand control to the game. For now just dismiss the menu.
			_dismiss()
		"OPTIONS":
			# TODO: open the options screen.
			print("OPTIONS pressed")
		"EXIT":
			get_tree().quit()
