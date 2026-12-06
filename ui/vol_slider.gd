class_name VolSlider
extends Control

## Volume slider built like the HP bar frame: vol_bar_edge as-is on the
## left, vol_bar_tile stretched to TILE_WIDTH, flipped edge on the right.
## The vol_slider knob slides along the bar; `value` is 0..1.

signal value_changed(value: float)
## The mouse let go of it (the value is final: save it then).
signal released

const EDGE_PATH := "res://ui/vol_bar_edge.png"
const TILE_PATH := "res://ui/vol_bar_tile.png"
const KNOB_PATH := "res://ui/vol_slider.png"
const TILE_WIDTH := 90.0

@export var value := 1.0:
	set(v):
		value = clampf(v, 0.0, 1.0)
		_update_knob()
		value_changed.emit(value)

var _knob: TextureRect
var _edge_size := Vector2(6, 10)
var _knob_size := Vector2(16, 32)
var _bar_h := 10.0
var _dragging := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var edge := _load_tex(EDGE_PATH, _placeholder(_edge_size, Color.GRAY))
	var tile := _load_tex(TILE_PATH, _placeholder(Vector2(1, 10), Color.DARK_GRAY))
	var knob := _load_tex(KNOB_PATH, _placeholder(_knob_size, Color(0.9, 0.7, 0.2)))
	if edge != null:
		_edge_size = edge.get_size()
	if knob != null:
		_knob_size = knob.get_size()
	_bar_h = _edge_size.y

	var total_w := _edge_size.x * 2.0 + TILE_WIDTH
	custom_minimum_size = Vector2(total_w, maxf(_bar_h, _knob_size.y))
	size = custom_minimum_size
	var bar_y := (size.y - _bar_h) / 2.0

	# Frame: edge as-is, tile, flipped edge.
	var edge_left := TextureRect.new()
	edge_left.texture = edge
	edge_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge_left.size = _edge_size
	edge_left.position = Vector2(0, bar_y)
	add_child(edge_left)

	var tile_rect := TextureRect.new()
	tile_rect.texture = tile
	tile_rect.stretch_mode = TextureRect.STRETCH_TILE
	tile_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile_rect.size = Vector2(TILE_WIDTH, _bar_h)
	tile_rect.position = Vector2(_edge_size.x, bar_y)
	add_child(tile_rect)

	var edge_right := TextureRect.new()
	edge_right.texture = edge
	edge_right.flip_h = true
	edge_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge_right.size = _edge_size
	edge_right.position = Vector2(_edge_size.x + TILE_WIDTH, bar_y)
	add_child(edge_right)

	_knob = TextureRect.new()
	_knob.texture = knob
	_knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_knob.size = _knob_size
	add_child(_knob)
	_update_knob()

func _update_knob() -> void:
	if _knob == null:
		return
	_knob.position = Vector2(
		_edge_size.x + value * TILE_WIDTH - _knob_size.x / 2.0,
		(size.y - _knob_size.y) / 2.0
	)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var was_dragging := _dragging
		_dragging = event.pressed
		if event.pressed:
			_set_from_mouse()
		elif was_dragging:
			released.emit()
	elif event is InputEventMouseMotion and _dragging:
		_set_from_mouse()

func _set_from_mouse() -> void:
	value = clampf((get_local_mouse_position().x - _edge_size.x) / TILE_WIDTH, 0.0, 1.0)

func _load_tex(path: String, placeholder: Texture2D) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return placeholder

func _placeholder(size: Vector2, color: Color) -> Texture2D:
	var img := Image.create(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)
