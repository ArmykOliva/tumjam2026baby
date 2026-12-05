extends CanvasLayer

## Main menu.
## Idle (at startup and after 60s without cursor movement): logo centered,
## pulsing "MOVE THE CURSOR TO START" prompt below it, logo gently skewing
## left-right. Active (cursor moved): logo tweens up below the top edge,
## three buttons build themselves in below it, logo skew follows the cursor.
## After 60s idle the buttons fade out and the logo tweens back to the center.
##
## The logo is a single TextureRect whose shader composites three layers
## (front, 25%-darker echo, 50%-darker echo, shifted bottom-right) into one
## image and skews the whole image as a unit.

const IDLE_TIMEOUT := 60.0
const LOGO_TOP_MARGIN := 100.0
const BUTTON_START_Y_RATIO := 0.42
const BUTTON_SPACING := 80.0
const BUTTON_STAGGER := 0.18
const LOGO_TWEEN_TIME := 0.5
const BUTTON_WIDTH := 256.0  # must match PixelMenuButton.FINAL_SIZE.x

# Skew: gentle left-right oscillation when idle, follows cursor when active.
const IDLE_SKEW_AMOUNT := 0.10
const IDLE_SKEW_SPEED := 1.6
const ACTIVE_MAX_SKEW := 0.25
const SKEW_LERP_SPEED := 8.0
# The logo rect is padded by this UV fraction on every side so the shear
# never samples outside the texture (which would cut the logo off).
const LOGO_PAD := 0.25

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
var _logo_skew := 0.0
var _logo_material: ShaderMaterial
var _stagger_running := false

func _ready() -> void:
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_known_logo_texture = logo.texture

	# One shader composites the three logo layers into a single image and
	# shears the whole image (CanvasItem has no skew property in 4.7).
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D logo_tex : source_color;
uniform vec2 tex_size = vec2(1.0, 1.0);
uniform float skew_amount : hint_range(-1.0, 1.0) = 0.0;
const float PAD = 0.25;
const vec2 MID_OFF = vec2(8.0, 8.0);
const vec2 BACK_OFF = vec2(16.0, 16.0);
float in_bounds(vec2 uv) {
	return step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
}
void fragment() {
	// Map the padded layer rect onto the texture, then shear in texture space.
	vec2 tuv = UV * (1.0 + 2.0 * PAD) - PAD;
	tuv.x += (0.5 - tuv.y) * skew_amount;
	vec2 layer_px = tex_size * (1.0 + 2.0 * PAD);
	// Composite back -> mid -> front ("over" operator), echoes shifted
	// bottom-right and darkened.
	vec4 back = texture(logo_tex, tuv - BACK_OFF / layer_px) * in_bounds(tuv - BACK_OFF / layer_px) * vec4(0.5, 0.5, 0.5, 1.0);
	vec4 mid = texture(logo_tex, tuv - MID_OFF / layer_px) * in_bounds(tuv - MID_OFF / layer_px) * vec4(0.75, 0.75, 0.75, 1.0);
	vec4 front = texture(logo_tex, tuv) * in_bounds(tuv);
	vec4 c = back;
	c = mid + c * (1.0 - mid.a);
	c = front + c * (1.0 - front.a);
	COLOR = c * COLOR;
}
"""
	_logo_material = ShaderMaterial.new()
	_logo_material.shader = shader
	logo.material = _logo_material
	_sync_logo()

	for label in ["Play", "Options", "Exit"]:
		var button := PixelMenuButton.new()
		button.label_text = label
		button.pressed.connect(_on_button_pressed.bind(label))
		root.add_child(button)
		buttons.append(button)

	root.resized.connect(_on_resized)
	_enter_idle()
	call_deferred("_on_resized")

func _sync_logo() -> void:
	var s := _logo_size() * (1.0 + 2.0 * LOGO_PAD)
	logo.size = s
	_logo_material.set_shader_parameter("logo_tex", logo.texture)
	_logo_material.set_shader_parameter("tex_size", _logo_size())

func _input(event: InputEvent) -> void:
	if dismissed:
		return
	if event is InputEventMouseMotion:
		_on_cursor_activity()
	# Debug: force the menu back to the idle state.
	if event is InputEventKey and event.pressed and event.keycode == KEY_I:
		_enter_idle()

func _process(delta: float) -> void:
	pulse_t += delta
	if logo.texture != _known_logo_texture:
		_on_logo_texture_changed()
	_layout_static()  # cheap; keeps positions correct even if a resize raced us
	if state == State.IDLE and prompt.visible:
		# Slowly fading in and out.
		prompt.modulate.a = 0.45 + 0.45 * sin(pulse_t * 2.0)
	_update_logo_skew(delta)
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

func _update_logo_skew(delta: float) -> void:
	var target_skew := 0.0
	if not dismissed:
		if state == State.IDLE:
			# Skew from left to right and back.
			target_skew = sin(pulse_t * IDLE_SKEW_SPEED) * IDLE_SKEW_AMOUNT
		else:
			# Skew according to the horizontal cursor position.
			var vp := get_viewport().get_visible_rect().size
			var mx := get_viewport().get_mouse_position().x
			target_skew = clamp((mx - vp.x / 2.0) / (vp.x / 2.0), -1.0, 1.0) * ACTIVE_MAX_SKEW
	_logo_skew = lerpf(_logo_skew, target_skew, minf(1.0, delta * SKEW_LERP_SPEED))
	_logo_material.set_shader_parameter("skew_amount", _logo_skew)

func _on_cursor_activity() -> void:
	if state == State.IDLE:
		_enter_active()
	else:
		idle_time = 0.0

func _enter_idle() -> void:
	state = State.IDLE
	idle_time = 0.0
	_stagger_running = false
	prompt.visible = true
	for button in buttons:
		button.fade_out()
	_layout_static()
	_tween_logo(_logo_target_pos())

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
	if root.size != Vector2.ZERO:
		return root.size
	return get_viewport().get_visible_rect().size

func _logo_idle_pos() -> Vector2:
	return (_root_size() - _logo_size()) / 2.0

func _logo_active_pos() -> Vector2:
	return Vector2((_root_size().x - _logo_size().x) / 2.0, LOGO_TOP_MARGIN)

func _logo_target_pos() -> Vector2:
	if state == State.IDLE:
		return _logo_idle_pos()
	return _logo_active_pos()

## p is the visual top-left of the logo texture; the rect is padded by
## LOGO_PAD, so shift it back by that amount.
func _set_logo_pos(p: Vector2) -> void:
	logo.position = p - _logo_size() * LOGO_PAD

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
	# Buttons in a centered column below the logo area.
	var start_y := s.y * BUTTON_START_Y_RATIO
	for i in range(buttons.size()):
		buttons[i].position = Vector2(
			(s.x - BUTTON_WIDTH) / 2.0,
			start_y + i * BUTTON_SPACING
		)

func _on_button_pressed(label: String) -> void:
	match label:
		"Play":
			# TODO: hand control to the game. For now go to the dialogue scene.
			get_tree().change_scene_to_file("res://dialogue/dialogue.tscn")
		"Options":
			# TODO: open the options screen.
			print("Options pressed")
		"Exit":
			get_tree().quit()
