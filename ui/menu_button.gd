class_name PixelMenuButton
extends Control

## A menu button assembled from ui/button_corner.png + ui/button_wall.png,
## with diamonds at the corners. Builds itself in stages (see play_build):
## 4 corners -> vertical wall expansion to 64px -> horizontal to 128px
## -> diamonds -> fades from white to its normal color.

signal pressed

const CORNER := preload("res://ui/button_corner.png")
const WALL := preload("res://ui/button_wall.png")
const DIAMOND := preload("res://ui/button_diamond.png")

const FINAL_SIZE := Vector2(256, 64)
const CORNER_SIZE := Vector2(4, 4)
const WALL_THICK := 4.0
const DIAMOND_SIZE := Vector2(7, 16)
const DIAMONDS_PER_CORNER := 2
const DIAMOND_SPACING := 10.0

@export var label_text: String = "":
		set(value):
			label_text = value
			if is_node_ready():
				_label.text = value
				_center_label()

## The color the button fades to once it has finished building.
@export var normal_color := Color(0.95, 0.72, 0.2):  # honey amber
		set(value):
			normal_color = value
			if _built and not _hovered:
				modulate = normal_color

@export var text_color := Color.WHITE  # white reads well on the black inner fill
## The built size and the label's pixel size: the main menu's (1280 x 720) by default; the pause
## menu, drawn on the 640 x 360 game screen, makes them smaller.
@export var button_size := FINAL_SIZE
@export var label_scale := 3
## Between one corner diamond popping in and the next.
@export var diamond_interval := 0.03
@export var hover_color := Color(1.0, 0.88, 0.45)
@export var build_step_time := 0.3
@export var color_fade_time := 0.45
@export var typewriter_interval := 0.07

var _corners: Array[TextureRect] = []       # TL, TR, BL, BR
var _walls: Array[TextureRect] = []         # top, bottom, left, right
var _fill: ColorRect
var _diamonds: Array[TextureRect] = []
var _label: PixelLabel
var _built := false
var _building := false
var _hovered := false
var _active_tween: Tween
var _anim_generation := 0  # bumped on every play_build/fade_out to cancel stale tweens
var _sound_player: AudioStreamPlayer

const HOVER_SOUND := "res://menu_sound/btn_hover.wav"
const CLICK_SOUND := "res://menu_sound/btn_start.wav"

func _ready() -> void:
	custom_minimum_size = button_size
	size = button_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_nodes()
	_layout(0.0, 0.0)
	visible = false
	modulate.a = 0.0
	_sound_player = AudioStreamPlayer.new()
	_sound_player.bus = "SFX"  # the SFX slider sets it (Scripts/Settings.gd)
	add_child(_sound_player)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

func _build_nodes() -> void:
	_fill = ColorRect.new()
	_fill.color = Color.BLACK
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill)

	# Walls: top, bottom, left, right. The wall sprite is 1x4 and tiles seamlessly.
	for i in 4:
		var wall := TextureRect.new()
		wall.texture = WALL
		wall.stretch_mode = TextureRect.STRETCH_TILE
		wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(wall)
		_walls.append(wall)

	# Corners: TL, TR, BL, BR.
	var flips := [
		Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)
	]
	for i in 4:
		var corner := TextureRect.new()
		corner.texture = CORNER
		corner.flip_h = flips[i].x == 1
		corner.flip_v = flips[i].y == 1
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(corner)
		_corners.append(corner)

	# Diamonds, DIAMONDS_PER_CORNER at each corner.
	for corner_i in 4:
		for d in DIAMONDS_PER_CORNER:
			var diamond := TextureRect.new()
			diamond.texture = DIAMOND
			diamond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			diamond.pivot_offset = DIAMOND_SIZE / 2.0
			diamond.scale = Vector2.ZERO
			diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(diamond)
			_diamonds.append(diamond)

	_label = PixelLabel.new()
	_label.pixel_scale = label_scale
	_label.text = label_text
	_label.color = text_color
	add_child(_label)
	_center_label()

func _center_label() -> void:
	if _label == null:
		return
	_label.position = ((button_size - _label.size) / 2.0).round()

## v: vertical expansion 0..1, h: horizontal expansion 0..1.
## At (0,0) the four corners form a tiny 8x8 block in the center.
func _layout(v: float, h: float) -> void:
	var center := button_size / 2.0
	var half_w := lerpf(CORNER_SIZE.x, button_size.x / 2.0, h)
	var half_h := lerpf(CORNER_SIZE.y, button_size.y / 2.0, v)

	var corner_pos := [
		center - Vector2(half_w, half_h),  # TL
		center + Vector2(half_w - CORNER_SIZE.x, -half_h),  # TR
		center + Vector2(-half_w, half_h - CORNER_SIZE.y),  # BL
		center + Vector2(half_w - CORNER_SIZE.x, half_h - CORNER_SIZE.y),  # BR
	]
	for i in 4:
		_corners[i].position = corner_pos[i]
		_corners[i].size = CORNER_SIZE

	# Walls.
	_walls[0].position = Vector2(center.x - half_w + CORNER_SIZE.x, center.y - half_h)
	_walls[0].size = Vector2(2.0 * half_w - 2.0 * CORNER_SIZE.x, WALL_THICK)  # top
	_walls[1].position = Vector2(center.x - half_w + CORNER_SIZE.x, center.y + half_h - WALL_THICK)
	_walls[1].size = Vector2(2.0 * half_w - 2.0 * CORNER_SIZE.x, WALL_THICK)  # bottom
	_walls[2].position = Vector2(center.x - half_w, center.y - half_h + CORNER_SIZE.y)
	_walls[2].size = Vector2(WALL_THICK, 2.0 * half_h - 2.0 * CORNER_SIZE.y)  # left
	_walls[3].position = Vector2(center.x + half_w - WALL_THICK, center.y - half_h + CORNER_SIZE.y)
	_walls[3].size = Vector2(WALL_THICK, 2.0 * half_h - 2.0 * CORNER_SIZE.y)  # right
	for wall in _walls:
		wall.visible = wall.size.x > 0.5 and wall.size.y > 0.5

	# Black inner fill grows together with the button.
	_fill.position = Vector2(center.x - half_w + CORNER_SIZE.x, center.y - half_h + CORNER_SIZE.y)
	_fill.size = Vector2(
		maxf(0.0, 2.0 * half_w - 2.0 * CORNER_SIZE.x),
		maxf(0.0, 2.0 * half_h - 2.0 * CORNER_SIZE.y)
	)
	_fill.visible = _fill.size.x > 0.5 and _fill.size.y > 0.5

	# Diamonds straddle each corner along the horizontal edge.
	var idx := 0
	for corner_i in 4:
		var corner_center: Vector2 = corner_pos[corner_i] + CORNER_SIZE / 2.0
		for d in DIAMONDS_PER_CORNER:
			var offset := (d - (DIAMONDS_PER_CORNER - 1) / 2.0) * DIAMOND_SPACING
			_diamonds[idx].position = corner_center + Vector2(offset, 0.0) - DIAMOND_SIZE / 2.0
			_diamonds[idx].size = DIAMOND_SIZE
			idx += 1

## Plays the full build animation, then fades from white to normal_color.
func play_build() -> void:
	if _building or _built:
		return
	_building = true
	_built = false
	_anim_generation += 1
	_kill_active_tween()
	visible = true
	modulate = Color.WHITE  # everything appears white while building
	_layout(0.0, 0.0)
	for diamond in _diamonds:
		diamond.scale = Vector2.ZERO
	_label.text = ""  # label is typed in later, character by character

	# 1. Expand vertically with the walls until 64px tall.
	_active_tween = create_tween()
	_active_tween.tween_method(func(t: float) -> void: _layout(t, 0.0), 0.0, 1.0, build_step_time) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	if not _building:
		return

	# 2. Expand horizontally until 128px wide.
	_active_tween = create_tween()
	_active_tween.tween_method(func(t: float) -> void: _layout(1.0, t), 0.0, 1.0, build_step_time) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	if not _building:
		return

	# 3. Pop in the diamonds at the corners.
	for diamond in _diamonds:
		var dt := create_tween()
		dt.tween_property(diamond, "scale", Vector2.ONE, 0.15) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(diamond_interval).timeout
	if not _building:
		return

	# 4. Type the label onto the button, one character at a time.
	_label.text = ""
	for i in range(label_text.length()):
		_label.text = label_text.substr(0, i + 1)
		_center_label()
		await get_tree().create_timer(typewriter_interval).timeout
		if not _building:
			return

	# 5. Fade from white to the normal color.
	_built = true
	_building = false
	_active_tween = create_tween()
	_active_tween.tween_property(self, "modulate", normal_color, color_fade_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

## Fades the button out and resets it so it can be built again later.
func fade_out() -> void:
	_building = false
	_built = false
	_hovered = false
	_anim_generation += 1
	var gen := _anim_generation
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	await _active_tween.finished
	if gen != _anim_generation:
		return  # a play_build started meanwhile; don't hide it
	visible = false
	_layout(0.0, 0.0)
	for diamond in _diamonds:
		diamond.scale = Vector2.ZERO
	_label.text = ""
	_center_label()
	modulate = Color.WHITE
	modulate.a = 0.0

func is_built() -> bool:
	return _built

func is_building() -> bool:
	return _building

func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null

func _play_sound(path: String) -> void:
	if ResourceLoader.exists(path):
		_sound_player.stream = load(path)
		_sound_player.play()

## Highlighted as if the mouse were on it (keys moving through a menu), or not.
func set_hovered(on: bool) -> void:
	if on:
		_on_mouse_entered()
	else:
		_on_mouse_exited()

## Pressed from the keyboard: the same as a click, once it's built.
func press() -> void:
	if _built:
		_play_sound(CLICK_SOUND)
		pressed.emit()

func _on_mouse_entered() -> void:
	_hovered = true
	if _built:
		_play_sound(HOVER_SOUND)
		create_tween().tween_property(self, "modulate", hover_color, 0.12)

func _on_mouse_exited() -> void:
	_hovered = false
	if _built:
		create_tween().tween_property(self, "modulate", normal_color, 0.12)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
			and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and _built:
		_play_sound(CLICK_SOUND)
		pressed.emit()
