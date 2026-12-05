class_name SwingEffect
extends Node2D
## The look of a melee swing. Frees itself after `duration`.
##   - A smear (smear()): a crescent that follows the gun's path around a pivot, like the streak a
##     fast swing leaves in a drawing: its head races ahead along the arc, the tail catches up and
##     it fades. The player's strike uses it.
##   - A hit (spawn()): a filled wedge that fades out.
##   - A warning (an attacker winding up): a wedge that fills up until the hit lands.

var radius: float = 20.0
var arc: float = PI / 2.0
var color: Color = Color.WHITE
var duration: float = 0.12
var warning: bool = false

## Smear: from_angle -> to_angle around the node's origin, the head reaching to_angle after `sweep`
## seconds; `width` is how thick the crescent gets at its head (px).
var is_smear: bool = false
var from_angle: float = 0.0
var to_angle: float = 0.0
var sweep: float = 0.06
var width: float = 5.0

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


## A smear around `pivot` (in `parent`'s space, so it turns with it) sweeping from `from_angle` to
## `to_angle` (radians, in `parent`'s space) at `radius` px.
static func smear(parent: Node2D, pivot: Vector2, radius: float, from_angle: float, to_angle: float,
		color: Color, width: float, sweep: float, duration: float) -> SwingEffect:
	var fx := SwingEffect.new()
	fx.is_smear = true
	fx.radius = radius
	fx.from_angle = from_angle
	fx.to_angle = to_angle
	fx.color = color
	fx.width = width
	fx.sweep = sweep
	fx.duration = duration
	fx.z_index = 3
	fx.position = pivot
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(_age / duration, 0.0, 1.0)
	if is_smear:
		_draw_smear(t)
	elif warning:
		draw_arc(Vector2.ZERO, radius, -arc / 2.0, arc / 2.0, 16, Color(color, 0.4 + 0.5 * t), 1.0)
		_wedge(radius * t, Color(color, 0.3))
	else:
		_wedge(radius, Color(color, color.a * (1.0 - t)))


func _draw_smear(t: float) -> void:
	var s := clampf(_age / sweep, 0.0, 1.0)
	var head := lerpf(from_angle, to_angle, 1.0 - pow(1.0 - s, 3.0))
	# the tail lags behind, then catches up with the head as the smear fades
	var tail := lerpf(from_angle, head, clampf((_age - sweep * 0.5) / maxf(duration - sweep * 0.5, 0.001), 0.0, 1.0))
	if absf(head - tail) < 0.02:
		return
	var fade := 1.0 - smoothstep(0.45, 1.0, t)
	var steps := 14
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var core_outer := PackedVector2Array()
	var core_inner := PackedVector2Array()
	for i in steps + 1:
		var k := float(i) / steps  # 0 at the tail, 1 at the head
		var a := lerpf(tail, head, k)
		var thick := width * (0.15 + 0.85 * k * k) * (1.0 - 0.4 * t)
		var dir := Vector2.from_angle(a)
		outer.append(dir * (radius + 1.0))
		inner.append(dir * (radius + 1.0 - thick))
		core_outer.append(dir * (radius + 0.5))
		core_inner.append(dir * (radius + 0.5 - thick * 0.45))
	inner.reverse()
	core_inner.reverse()
	# a thin dark rim on the outside, so the streak reads on the white floors too
	draw_polyline(outer, Color(0.1, 0.08, 0.12, 0.35 * fade), 1.0)
	draw_colored_polygon(outer + inner, Color(color, color.a * 0.55 * fade))
	draw_colored_polygon(core_outer + core_inner, Color(color, color.a * fade))


func _wedge(r: float, c: Color) -> void:
	if r < 1.0:
		return
	var points := PackedVector2Array([Vector2.ZERO])
	for i in 13:
		points.append(Vector2.from_angle(lerpf(-arc / 2.0, arc / 2.0, i / 12.0)) * r)
	draw_colored_polygon(points, c)
