class_name SwingEffect
extends Node2D
## Placeholder look for a melee swing. Frees itself after `duration`.
##   - A hit: a filled wedge that fades out.
##   - A warning (an attacker winding up): a wedge that fills up until the hit lands.

var radius: float = 20.0
var arc: float = PI / 2.0
var color: Color = Color.WHITE
var duration: float = 0.12
var warning: bool = false

var _age: float = 0.0


## Adds a swing to `parent` at a global position and angle. Pass the attacker as the parent to
## make the swing follow it.
static func spawn(parent: Node, at: Vector2, angle: float, radius: float, arc: float,
		color: Color, duration: float, warning: bool = false) -> SwingEffect:
	var fx := SwingEffect.new()
	fx.radius = radius
	fx.arc = arc
	fx.color = color
	fx.duration = duration
	fx.warning = warning
	fx.z_index = 2
	parent.add_child(fx)
	fx.global_position = at
	fx.global_rotation = angle
	return fx


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / duration, 0.0, 1.0)
	if warning:
		draw_arc(Vector2.ZERO, radius, -arc / 2.0, arc / 2.0, 16, Color(color, 0.4 + 0.5 * t), 1.0)
		_wedge(radius * t, Color(color, 0.3))
	else:
		_wedge(radius, Color(color, color.a * (1.0 - t)))


func _wedge(r: float, c: Color) -> void:
	if r < 1.0:
		return
	var points := PackedVector2Array([Vector2.ZERO])
	for i in 13:
		points.append(Vector2.from_angle(lerpf(-arc / 2.0, arc / 2.0, i / 12.0)) * r)
	draw_colored_polygon(points, c)
