class_name SniperChaser
extends Chaser
## Finds a spot with a long-range shot, aims with a visible laser (the warning before it fires),
## fires once, then runs to cover and reloads there.

enum Phase { SEEK, AIM, RETREAT, RELOAD }

@export var min_range: float = 200.0
@export var aim_time: float = 1.0
@export var reload_time: float = 2.0
## Turn speed while aiming. Slower than the player can run, so moving dodges the shot.
@export var aim_turn_speed: float = 2.0
@export var laser_length: float = 900.0

var phase: Phase = Phase.SEEK
var timer: float = 0.0
var cover: Vector2

@onready var laser: Line2D = $Laser


func _ready() -> void:
	super()
	laser.visible = false


func _hostile(delta: float) -> void:
	match phase:
		Phase.SEEK:
			_seek(delta)
		Phase.AIM:
			_aim(delta)
		Phase.RETREAT:
			move_to(cover)
			turn_toward(player.global_position, delta)
			if nav.is_navigation_finished():
				phase = Phase.RELOAD
				timer = reload_time
		Phase.RELOAD:
			hold_still()
			turn_toward(player.global_position, delta)
			timer -= delta
			if timer <= 0.0:
				phase = Phase.SEEK


func _seek(delta: float) -> void:
	var to_player := player.global_position - global_position
	var distance := to_player.length()

	if sees_player and distance >= min_range:
		hold_still()
		phase = Phase.AIM
		timer = aim_time
	elif sees_player:
		move_to(global_position - to_player.normalized() * 64.0)  # too close: back away
	else:
		move_to(player.global_position)

	turn_toward(player.global_position, delta)


func _aim(delta: float) -> void:
	hold_still()
	if not sees_player:
		laser.visible = false
		phase = Phase.SEEK
		return

	turn_toward(player.global_position, delta, aim_turn_speed)
	timer -= delta
	_update_laser()

	if timer <= 0.0:
		weapon.shoot()
		laser.visible = false
		cover = _find_cover()
		phase = Phase.RETREAT


func _update_laser() -> void:
	var from := weapon.muzzle.global_position
	var to := from + global_transform.x * laser_length
	var hit := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(from, to, SIGHT_MASK))
	if not hit.is_empty():
		to = hit.position
	laser.points = PackedVector2Array([to_local(from), to_local(to)])
	laser.visible = true
	# Blink in the last 0.3 s: the shot is coming.
	laser.modulate.a = 0.35 if timer < 0.3 and int(timer * 20.0) % 2 == 0 else 1.0


## A reachable point the player can't see, close to the sniper and not too close to the player.
func _find_cover() -> Vector2:
	var space := get_world_2d().direct_space_state
	var map := get_world_2d().navigation_map
	var best := global_position - global_position.direction_to(player.global_position) * 80.0
	var best_distance := INF

	for i in 32:
		var point := NavigationServer2D.map_get_random_point(map, nav.navigation_layers, true)
		if point.distance_to(player.global_position) < 140.0:
			continue
		var query := PhysicsRayQueryParameters2D.create(player.global_position, point, SIGHT_MASK)
		if space.intersect_ray(query).is_empty():
			continue  # the player can see it, so it is not cover
		var distance := global_position.distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = point

	return best


## Snipers keep their distance; they never stand in the doorway.
func blocks_exit() -> bool:
	return false


func _on_no_target() -> void:
	laser.visible = false
	phase = Phase.SEEK


func _on_hold_fire() -> void:
	laser.visible = false
	if phase == Phase.AIM:
		phase = Phase.SEEK


func _on_died() -> void:
	laser.visible = false
