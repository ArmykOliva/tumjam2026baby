@tool
class_name SandboxBlock
extends StaticBody2D
## A plain grey wall block for test levels: set `size` and it builds its own collision and drawing.
## It is on the walls layer, so it blocks walking, bullets and sight, and the navigation bake
## cuts it out of the walkable area.

@export var size: Vector2 = Vector2(32, 32):
	set(value):
		size = value
		_build()
@export var color: Color = Color(0.6, 0.6, 0.6)

var _shape: CollisionShape2D


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_build()


func _build() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = CollisionShape2D.new()
		_shape.shape = RectangleShape2D.new()
		add_child(_shape)
	(_shape.shape as RectangleShape2D).size = size
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-size / 2.0, size), color)
	draw_rect(Rect2(-size / 2.0, size), Color(0.15, 0.15, 0.15), false, 1.0)
