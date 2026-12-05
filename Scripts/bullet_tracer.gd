class_name BulletTracer
extends Node2D
## A visible streak behind a projectile or the cosmetic head of a hitscan shot.
## When the bullet hits something (or runs out), the head stays where it stopped and the tail
## catches up with it, so the streak looks like it slams into the wall.
## Player bullets are yellow-orange; enemy bullets are red, so incoming fire reads.
## Opaque, saturated colors with a dark edge, not an additive glow: the floors are nearly white,
## and a glow vanishes on white. (The bullet's own light, from GunFx, does the glowing.)
## GunFx.shot() attaches one to every bullet.

## Length of the bright core, in pixels.
const CORE_LENGTH := 12.0
## The fading tail is as long as the bullet flies in this many seconds.
const TAIL_TIME := 0.045
const WIDTH := 2.0
const PLAYER_TRACER_SPEED := 2000.0
const MAX_HITSCAN_TRAVEL_TIME := 0.075
const EDGE := Color(0.12, 0.04, 0.0, 0.6)
const PLAYER_CORE := Color(1.0, 0.92, 0.3)
const PLAYER_GLOW := Color(1.0, 0.5, 0.05)
const ENEMY_CORE := Color(1.0, 0.55, 0.4)
const ENEMY_GLOW := Color(0.9, 0.08, 0.05)

static var _material: CanvasItemMaterial

var bullet: Node2D
var core_color: Color = PLAYER_CORE
var glow_color: Color = PLAYER_GLOW

var _start: Vector2
var _head: Vector2
var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 1000.0
## How far back from the head the streak reaches right now.
var _reach: float = 0.0
var _flying: bool = true


## Normal blending, unaffected by the level's lights: shows the same on white and dark floors.
static func flat() -> CanvasItemMaterial:
	if _material == null:
		_material = CanvasItemMaterial.new()
		_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _material


## Starts a streak behind `bullet`, from where it is now (the muzzle).
static func attach(the_bullet: Node2D, by_player: bool, effect_speed := 1000.0) -> BulletTracer:
	var tracer := BulletTracer.new()
	tracer.bullet = the_bullet
	if not by_player:
		tracer.core_color = ENEMY_CORE
		tracer.glow_color = ENEMY_GLOW
	tracer.material = flat()
	tracer.z_index = 20
	# drawn in level coordinates, not the bullet's (it outlives the bullet for a moment)
	tracer.top_level = true
	var level := the_bullet.get_tree().current_scene
	level.add_child(tracer)
	tracer.add_to_group("bullet_tracers")
	tracer.global_transform = Transform2D.IDENTITY
	tracer._start = the_bullet.global_position
	tracer._head = tracer._start
	if the_bullet is Bullet:
		tracer._dir = (the_bullet as Bullet).direction.normalized()
		tracer._speed = (the_bullet as Bullet).speed
	else:
		tracer._dir = Vector2.from_angle(the_bullet.global_rotation)
		tracer._speed = effect_speed
	return tracer


## Animate the tracer after the shot has already resolved its hit.
static func hitscan(level: Node, from: Vector2, to: Vector2) -> void:
	var distance := from.distance_to(to)
	if distance <= 0.5:
		return
	var duration := minf(distance / PLAYER_TRACER_SPEED, MAX_HITSCAN_TRAVEL_TIME)
	var head := Node2D.new()
	level.add_child(head)
	head.global_position = from
	head.global_rotation = from.angle_to_point(to)
	head.add_to_group("bullets")  # the replay samples this alongside projectile positions
	attach(head, true, distance / duration)
	var travel := head.create_tween()
	travel.tween_property(head, "global_position", to, duration)
	travel.tween_callback(head.queue_free)


func _process(delta: float) -> void:
	if _flying and is_instance_valid(bullet) and not bullet.is_queued_for_deletion():
		_head = bullet.global_position
		_reach = _head.distance_to(_start)
	else:
		# The bullet hit something (its last position is where): the tail catches up.
		if _flying:
			_flying = false
			if is_instance_valid(bullet):
				_head = bullet.global_position
			_reach = _head.distance_to(_start)
		_reach -= _speed * delta
		if _reach <= 0.0:
			queue_free()
			return
	queue_redraw()


func _draw() -> void:
	var tail_length := minf(_speed * TAIL_TIME, _reach)
	if tail_length <= 0.5:
		return
	var tail := _head - _dir * tail_length
	var core := _head - _dir * minf(CORE_LENGTH, tail_length)

	# a dark edge, so it reads on the white floors too
	draw_polyline_colors(PackedVector2Array([tail, _head]),
		PackedColorArray([Color(EDGE, 0.0), EDGE]), WIDTH + 2.0)
	# the fading tail
	draw_polyline_colors(PackedVector2Array([tail, _head]),
		PackedColorArray([Color(glow_color, 0.0), glow_color]), WIDTH)
	# the hot core and head
	if _flying:
		draw_line(core, _head, core_color, WIDTH)
		draw_rect(Rect2(_head - Vector2.ONE, Vector2(2.0, 2.0)), Color.WHITE)
