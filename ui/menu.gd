extends CanvasLayer

## Main menu.
## Idle (at startup and after 60s without cursor movement): logo centered,
## pulsing "MOVE THE CURSOR TO START" prompt below it. Active (cursor moved):
## logo tweens up below the top edge, three buttons build themselves in below
## it. After 60s idle the buttons fade out and the logo tweens back to center.
##
## The logo is a plain TextureRect with a Hotline-Miami-style echo: a
## darkened copy behind it that slides right -> left -> right continuously,
## independent of the idle/active state.

const IDLE_TIMEOUT := 60.0
const LOGO_TOP_MARGIN := 30.0
const BUTTON_START_Y_RATIO := 0.42  # fallback start when there's plenty of room
const BUTTON_SPACING := 80.0
const BUTTON_TOP_MARGIN := 24.0  # gap between the lowest echo and the first button
const BUTTON_STAGGER := 0.18
const LOGO_TWEEN_TIME := 0.5
const BUTTON_WIDTH := 256.0  # must match PixelMenuButton.FINAL_SIZE.x

# Hotline-Miami-style echo behind the logo: a darkened copy that slides
# right -> left -> right continuously, independent of idle/active state.
const ECHO_DARKEN := 0.5
const ECHO_AMOUNT := 18.0  # max horizontal offset of the echo, px
const ECHO_SPEED := 2.0
const ECHO_PHASE := 3*PI/2    # phase shift of echo1, radians
const ECHO_VERTICAL_OFFSET := 25.0  # fixed vertical offset of the echo, px
const ECHO_HORIZONTAL_OFFSET := 0.0  # fixed horizontal offset of the echo, px
# The main logo also wobbles gently side to side.
const LOGO_WOBBLE_AMOUNT := 24.0  # max horizontal wobble of the logo, px
const LOGO_WOBBLE_SPEED := 2.0   # wobble speed, rad/s
# Second echo underneath: darker, wider swing, own timing (trailing look).
const ECHO2_DARKEN := 0.25
const ECHO2_AMOUNT := 36.0
const ECHO2_VERTICAL_OFFSET := 30.0
const ECHO2_SPEED := 2.0   # oscillation speed, rad/s (independent of ECHO_SPEED)
const ECHO2_PHASE := 3*PI/2    # phase shift; PI = opposite direction to echo1
const ECHO2_HORIZONTAL_OFFSET := 0.0  # fixed horizontal offset of echo2, px
# Third echo underneath echo2: faintest, widest swing, own timing.
const ECHO3_DARKEN := 0.12
const ECHO3_AMOUNT := 50.0
const ECHO3_VERTICAL_OFFSET := 35.0
const ECHO3_HORIZONTAL_OFFSET := 0.0
const ECHO3_SPEED := 2.0
const ECHO3_PHASE := 3*PI/2

## The menu is laid out for a window this big. The game draws at 640x360 and scales up, so while
## the menu shows, the window draws at this size instead (put back when the menu goes).
const DESIGN_SIZE := Vector2i(1280, 720)
## Engine meta the ending's title leaves: where the logo's sway (pulse_t) was.
const PULSE_META := "menu_pulse"

enum State { IDLE, ACTIVE, OPTIONS, DISCLAIMER }

const DISCLAIMER_TINT_ALPHA := 0.9
const DISCLAIMER_FADE_TIME := 0.4
const WARNING_PATH := "res://ui/warning.png"
const DISCLAIMER_FILE := "res://ui/Disclaimer.txt"

@onready var root: Control = $MenuRoot
@onready var logo: TextureRect = $MenuRoot/Logo
@onready var prompt: PixelLabel = $MenuRoot/Prompt

var buttons: Array[PixelMenuButton] = []
var state: State = State.IDLE
var idle_time := 0.0
var pulse_t := 0.0
var dismissed := false
var _known_logo_texture: Texture2D
var _echo_offset := 0.0
var _echo2_offset := 0.0
var _echo3_offset := 0.0
var _logo_wobble := 0.0
var _logo_base := Vector2.ZERO
var _logo_echo: TextureRect
var _logo_echo2: TextureRect
var _logo_echo3: TextureRect
var _stagger_running := false
var options_panel: OptionsMenu
var back_button: PixelMenuButton
var _tint: ColorRect
var _warning: TextureRect
var _disclaimer_label: PixelLabel
var _hint_label: PixelLabel
var _game_size := Vector2i.ZERO

func _enter_tree() -> void:
	var win := get_window()
	# the game's own size, from the project (the ending's title may have switched to the menu's
	# size already, to hand over without a jump)
	_game_size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width", 640),
			ProjectSettings.get_setting("display/window/size/viewport_height", 360))
	if win.content_scale_size.x < DESIGN_SIZE.x:
		win.content_scale_size = DESIGN_SIZE

func _exit_tree() -> void:
	if _game_size != Vector2i.ZERO:
		get_window().content_scale_size = _game_size

func _ready() -> void:
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_known_logo_texture = logo.texture

	# Echo layers behind the logo (added first, so the logo draws on top).
	_logo_echo3 = _make_echo_layer(ECHO3_DARKEN)
	_logo_echo2 = _make_echo_layer(ECHO2_DARKEN)
	_logo_echo = _make_echo_layer(ECHO_DARKEN)
	root.add_child(_logo_echo3)
	root.add_child(_logo_echo2)
	root.add_child(_logo_echo)
	root.move_child(logo, root.get_child_count() - 1)
	_sync_logo()

	for label in ["Play", "Options", "Exit"]:
		var button := PixelMenuButton.new()
		button.label_text = label
		button.pressed.connect(_on_button_pressed.bind(label))
		root.add_child(button)
		buttons.append(button)

	# Options panel + back button (hidden until Options is clicked).
	options_panel = OptionsMenu.new()
	root.add_child(options_panel)
	back_button = PixelMenuButton.new()
	back_button.label_text = "Back"
	back_button.pressed.connect(_exit_options)
	root.add_child(back_button)
	back_button.visible = false
	back_button.modulate.a = 0.0

	# Disclaimer overlay (Play): black tint + warning + text, hidden initially.
	_tint = ColorRect.new()
	_tint.color = Color(0, 0, 0, 0)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tint)
	_warning = TextureRect.new()
	_warning.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warning.modulate.a = 0.0
	root.add_child(_warning)
	_disclaimer_label = PixelLabel.new()
	_disclaimer_label.pixel_scale = 3
	_disclaimer_label.align_center = true
	_disclaimer_label.modulate.a = 0.0
	root.add_child(_disclaimer_label)
	_hint_label = PixelLabel.new()
	_hint_label.text = "REDUCE BRUTALNESS THROUGH OPTIONS MENU"
	_hint_label.pixel_scale = 2
	_hint_label.color = Color(0.6, 0.6, 0.6)
	_hint_label.modulate.a = 0.0
	root.add_child(_hint_label)
	if ResourceLoader.exists(WARNING_PATH):
		_warning.texture = load(WARNING_PATH)
	_disclaimer_label.text = _read_file(DISCLAIMER_FILE)
	# Tint above the menu but behind the warning sprite and disclaimer text.
	root.move_child(_warning, root.get_child_count() - 1)

	root.resized.connect(_on_resized)
	# Where the logo's sway was if the ending's title (ui/ending/confrontation.gd) handed over: it
	# goes on from there, so the title just becomes the menu.
	if Engine.has_meta(PULSE_META):
		pulse_t = float(Engine.get_meta(PULSE_META))
		Engine.remove_meta(PULSE_META)
	_enter_idle(false)  # the logo stands centred from the first frame, no glide in
	call_deferred("_on_resized")

func _make_echo_layer(darken: float) -> TextureRect:
	var echo := TextureRect.new()
	echo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	echo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	echo.modulate = Color(darken, darken, darken)
	echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return echo

func _sync_logo() -> void:
	var s := _logo_size()
	logo.size = s
	for echo in [_logo_echo, _logo_echo2, _logo_echo3]:
		echo.texture = logo.texture
		echo.size = s

func _input(event: InputEvent) -> void:
	if dismissed:
		return
	if event is InputEventMouseMotion:
		_on_cursor_activity()
	# Debug: force the menu back to the idle state.
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_I:
			_enter_idle()
		elif state == State.DISCLAIMER and event.keycode == KEY_ESCAPE:
			_exit_disclaimer()
	if state == State.DISCLAIMER \
			and event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		# Same as the old Play button: the intro (the pill), then the hospital.
		get_tree().change_scene_to_file("res://levels/intro.tscn")

func _process(delta: float) -> void:
	pulse_t += delta
	if logo.texture != _known_logo_texture:
		_on_logo_texture_changed()
	_layout_static()  # cheap; keeps positions correct even if a resize raced us
	if state == State.IDLE and prompt.visible:
		# Slowly fading in and out.
		prompt.modulate.a = 0.45 + 0.45 * sin(pulse_t * 2.0)
	_update_logo_echo()
	if state == State.ACTIVE and not dismissed:
		# Watchdog: make sure the buttons always finish unfolding, even if
		# activation raced the first layout.
		if not _stagger_running:
			for button in buttons:
				if not button.is_built() and not button.is_building():
					button.play_build()
		idle_time += delta
		if idle_time >= IDLE_TIMEOUT:
			_enter_idle()

func _update_logo_echo() -> void:
	# Echoes slide right -> left -> right, always (idle or active).
	_echo_offset = sin(pulse_t * ECHO_SPEED + ECHO_PHASE) * ECHO_AMOUNT
	_echo2_offset = sin(pulse_t * ECHO2_SPEED + ECHO2_PHASE) * ECHO2_AMOUNT
	_echo3_offset = sin(pulse_t * ECHO3_SPEED + ECHO3_PHASE) * ECHO3_AMOUNT
	# The main logo wobbles gently side to side.
	_logo_wobble = sin(pulse_t * LOGO_WOBBLE_SPEED) * LOGO_WOBBLE_AMOUNT
	_apply_logo_pos()

func _apply_logo_pos() -> void:
	logo.position = _logo_base + Vector2(_logo_wobble, 0)
	_logo_echo.position = _logo_base + Vector2(_echo_offset + ECHO_HORIZONTAL_OFFSET + _logo_wobble, ECHO_VERTICAL_OFFSET)
	_logo_echo2.position = _logo_base + Vector2(_echo2_offset + ECHO2_HORIZONTAL_OFFSET + _logo_wobble, ECHO2_VERTICAL_OFFSET)
	_logo_echo3.position = _logo_base + Vector2(_echo3_offset + ECHO3_HORIZONTAL_OFFSET + _logo_wobble, ECHO3_VERTICAL_OFFSET)

func _on_cursor_activity() -> void:
	if state == State.IDLE:
		_enter_active()
	else:
		idle_time = 0.0

func _enter_idle(animate: bool = true) -> void:
	state = State.IDLE
	idle_time = 0.0
	_stagger_running = false
	prompt.visible = true
	options_panel.visible = false
	back_button.fade_out()
	for button in buttons:
		button.fade_out()
	_layout_static()
	if animate:
		_tween_logo(_logo_target_pos())
	else:
		_set_logo_pos(_logo_target_pos())

func _enter_options() -> void:
	state = State.OPTIONS
	idle_time = 0.0
	prompt.visible = false
	for button in buttons:
		button.fade_out()
	options_panel.visible = true
	options_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(options_panel, "modulate:a", 1.0, 0.25)
	back_button.play_build()
	_layout_static()
	_tween_logo(_logo_target_pos())

func _exit_options() -> void:
	state = State.ACTIVE
	idle_time = 0.0
	options_panel.visible = false
	back_button.fade_out()
	for button in buttons:
		button.play_build()
	_layout_static()

func _enter_active() -> void:
	state = State.ACTIVE
	idle_time = 0.0
	_stagger_running = true
	prompt.visible = false
	_layout_static()
	_tween_logo(_logo_target_pos())
	for i in range(buttons.size()):
		if i > 0:
			await get_tree().create_timer(BUTTON_STAGGER).timeout
		if state != State.ACTIVE:  # went idle again while staggering
			_stagger_running = false
			return
		buttons[i].play_build()
	_stagger_running = false

func _enter_disclaimer() -> void:
	state = State.DISCLAIMER
	idle_time = 0.0
	prompt.visible = false
	_tint.mouse_filter = Control.MOUSE_FILTER_STOP  # block menu interaction
	_layout_static()
	var tw := create_tween().set_parallel()
	tw.tween_property(_tint, "color:a", DISCLAIMER_TINT_ALPHA, DISCLAIMER_FADE_TIME)
	tw.tween_property(_warning, "modulate:a", 1.0, DISCLAIMER_FADE_TIME)
	tw.tween_property(_disclaimer_label, "modulate:a", 1.0, DISCLAIMER_FADE_TIME)
	tw.tween_property(_hint_label, "modulate:a", 1.0, DISCLAIMER_FADE_TIME)

func _exit_disclaimer() -> void:
	state = State.ACTIVE
	idle_time = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_tint, "color:a", 0.0, DISCLAIMER_FADE_TIME)
	tw.tween_property(_warning, "modulate:a", 0.0, DISCLAIMER_FADE_TIME)
	tw.tween_property(_disclaimer_label, "modulate:a", 0.0, DISCLAIMER_FADE_TIME)
	tw.tween_property(_hint_label, "modulate:a", 0.0, DISCLAIMER_FADE_TIME)
	tw.tween_callback(func() -> void: _tint.mouse_filter = Control.MOUSE_FILTER_IGNORE)

func _read_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.open(path, FileAccess.READ).get_as_text().replace("\r\n", "\n").strip_edges()

func _dismiss() -> void:
	dismissed = true
	prompt.visible = false
	for button in buttons:
		button.fade_out()

func _logo_size() -> Vector2:
	if logo.texture != null:
		return logo.texture.get_size()
	return logo.custom_minimum_size

func _root_size() -> Vector2:
	# The root fills the screen; the screen's own size is right even on the first frame, before
	# the root has caught up with the switch to the menu's size.
	var view := get_viewport().get_visible_rect().size
	if view != Vector2.ZERO:
		return view
	return root.size

func _logo_idle_pos() -> Vector2:
	return (_root_size() - _logo_size()) / 2.0

func _logo_active_pos() -> Vector2:
	return Vector2((_root_size().x - _logo_size().x) / 2.0, LOGO_TOP_MARGIN)

func _logo_target_pos() -> Vector2:
	if state == State.IDLE:
		return _logo_idle_pos()
	return _logo_active_pos()

## p is the visual top-left of the logo texture (its base position; the
## wobble is added on top in _apply_logo_pos).
func _set_logo_pos(p: Vector2) -> void:
	_logo_base = p
	_apply_logo_pos()

func _tween_logo(target: Vector2) -> void:
	var from := logo.position
	var tw := create_tween()
	tw.tween_method(
		func(t: float) -> void: _set_logo_pos(from.lerp(target, t)),
		0.0, 1.0, LOGO_TWEEN_TIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _on_logo_texture_changed() -> void:
	# Assign the game logo to the Logo node's texture in the editor;
	# once set, the layout adapts to its real size.
	_known_logo_texture = logo.texture
	if logo.texture != null:
		logo.custom_minimum_size = logo.texture.get_size()
	_sync_logo()
	_layout_static()
	_set_logo_pos(_logo_target_pos())

func _on_resized() -> void:
	_sync_logo()
	_layout_static()
	_set_logo_pos(_logo_target_pos())

func _layout_static() -> void:
	var s := _root_size()
	# Prompt sits centered below the (idle) logo.
	prompt.position = Vector2(
		(s.x - prompt.size.x) / 2.0,
		_logo_idle_pos().y + _logo_size().y + 32.0
	)
	if state == State.DISCLAIMER:
		# Tint covers the screen; warning centered a little above middle,
		# disclaimer text underneath, grey hint underneath that.
		_tint.position = Vector2.ZERO
		_tint.size = s
		var warn_size := _warning.texture.get_size() if _warning.texture != null else Vector2(128, 128)
		_warning.size = warn_size
		_warning.position = (s - warn_size) / 2.0 - Vector2(0, 48.0)
		_disclaimer_label.position = Vector2(
			(s.x - _disclaimer_label.size.x) / 2.0,
			_warning.position.y + warn_size.y + 16.0
		)
		_hint_label.position = Vector2(
			(s.x - _hint_label.size.x) / 2.0,
			_disclaimer_label.position.y + _disclaimer_label.size.y + 12.0
		)
		return
	if state == State.OPTIONS:
		# Options panel anchored below the active logo + deepest echo, same as
		# the menu buttons; clamped so panel + Back button fit on small windows.
		var logo_bottom := _logo_active_pos().y + _logo_size().y + ECHO3_VERTICAL_OFFSET
		var panel_y := maxf(s.y * BUTTON_START_Y_RATIO, logo_bottom + BUTTON_TOP_MARGIN)
		var max_panel_y := s.y - options_panel.size.y - BUTTON_SPACING - 16.0
		panel_y = minf(panel_y, maxf(max_panel_y, 0.0))
		options_panel.position = Vector2((s.x - options_panel.size.x) / 2.0, panel_y)
		back_button.position = Vector2(
			(s.x - BUTTON_WIDTH) / 2.0,
			options_panel.position.y + options_panel.size.y + 16.0
		)
		return
	# Buttons in a centered column. They only show in the active state, so
	# anchor them below the active logo and its deepest echo; fall back to a
	# ratio of the screen height, and clamp so the column fits on small windows.
	var logo_bottom := _logo_active_pos().y + _logo_size().y + ECHO3_VERTICAL_OFFSET
	var start_y := maxf(s.y * BUTTON_START_Y_RATIO, logo_bottom + BUTTON_TOP_MARGIN)
	var max_start_y := s.y - BUTTON_SPACING * (buttons.size() - 1) - 64.0
	start_y = minf(start_y, max_start_y)
	for i in range(buttons.size()):
		buttons[i].position = Vector2(
			(s.x - BUTTON_WIDTH) / 2.0,
			start_y + i * BUTTON_SPACING
		)

func _on_button_pressed(label: String) -> void:
	match label:
		"Play":
			_enter_disclaimer()
		"Options":
			_enter_options()
		"Exit":
			get_tree().quit()
