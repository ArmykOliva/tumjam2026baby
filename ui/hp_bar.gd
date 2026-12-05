class_name HPBar
extends Control

## HP bar: frame from hp_bar_edges.png (right edge as-is, left edge flipped)
## with hp_bar_tile.png stretched to INNER_WIDTH between them. A yellow fill
## beneath the frame shows hp / max_hp from left to right.

const EDGE_PATH := "res://ui/hp_bar_edges.png"
const TILE_PATH := "res://ui/hp_bar_tile.png"
const INNER_WIDTH := 232.0  # tile stretch between the two edges
const FILL_COLOR := Color(1.0, 0.85, 0.1)

@export var max_hp: int = 3:
	set(value):
		max_hp = maxi(1, value)
		_update_fill()
@export var hp: int = 3:
	set(value):
		hp = value
		_update_fill()

var _fill: ColorRect
var _edge_left: TextureRect
var _edge_right: TextureRect
var _tile: TextureRect

func _ready() -> void:
	var edge := _load_tex(EDGE_PATH, _placeholder(6, 64, Color(0.9, 0.9, 0.9)))
	var tile := _load_tex(TILE_PATH, _placeholder(1, 64, Color(0.6, 0.6, 0.6)))
	var edge_size: Vector2 = edge.get_size() if edge != null else Vector2(6, 64)
	var bar_h: float = edge_size.y

	custom_minimum_size = Vector2(edge_size.x * 2.0 + INNER_WIDTH, bar_h)
	size = custom_minimum_size

	# Yellow HP fill beneath the frame, spanning the full width so it also
	# fills behind the edges (the frame draws on top of it).
	_fill = ColorRect.new()
	_fill.color = FILL_COLOR
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.position = Vector2.ZERO
	_fill.size = Vector2(edge_size.x * 2.0 + INNER_WIDTH, bar_h)
	add_child(_fill)

	# Frame: left edge flipped, tile stretched to 116px, right edge as-is.
	_tile = TextureRect.new()
	_tile.texture = tile
	_tile.stretch_mode = TextureRect.STRETCH_TILE
	_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tile.position = Vector2(edge_size.x, 0)
	_tile.size = Vector2(INNER_WIDTH, bar_h)
	add_child(_tile)

	_edge_left = TextureRect.new()
	_edge_left.texture = edge
	_edge_left.flip_h = false
	_edge_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_left.position = Vector2.ZERO
	_edge_left.size = edge_size
	add_child(_edge_left)

	_edge_right = TextureRect.new()
	_edge_right.texture = edge
	_edge_right.flip_h = true  # both edges flipped horizontally
	_edge_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_right.position = Vector2(edge_size.x + INNER_WIDTH, 0)
	_edge_right.size = edge_size
	add_child(_edge_right)

	_update_fill()

func _update_fill() -> void:
	if _fill == null:
		return
	_fill.size.x = size.x * clampf(float(hp) / float(max_hp), 0.0, 1.0)

func _load_tex(path: String, placeholder: Texture2D) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return placeholder

func _placeholder(w: int, h: int, color: Color) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)
