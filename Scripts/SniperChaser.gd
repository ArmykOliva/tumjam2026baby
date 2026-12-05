class_name SniperChaser
extends Chaser
## The owl: holds a long sightline from its post (it sees far, detection_range). Once it knows where
## the player is it finds a spot with a long shot, aims with a visible laser (the warning before it
## fires, aim_time), fires once it is aimed, then relocates: runs to cover and reloads there, and
## looks for a new spot (design doc, Chasers). One shot kills it.

enum Phase { SEEK, AIM, RETREAT, RELOAD }

## It won't take the shot from closer than this; it looks for a spot further away first.
@export var min_range: float = 110.0
## The furthest spot it looks for. The hospital's rooms are small; past this most shots are blocked.
@export var max_range: float = 300.0
@export var aim_time: float = 1.0
@export var reload_time: float = 2.0
## Turn speed while aiming. Slower than the player can run, so moving dodges the shot.
@export var aim_turn_speed: float = 2.0
@export var laser_length: float = 900.0

var phase: Phase = Phase.SEEK
var timer: float = 0.0
var cover: Vector2
## Where it is walking to get a clear long shot, or INF while it has none picked.
var firing_spot: Vector2 = Vector2.INF
var _spot_age: float = 0.0
## The aim tone: a beep while the laser shows, faster in the last 0.3 s (audio/sfx sniper_aim).
var _beep_left: float = 0.0

@onready var laser: Line2D = $Laser


func _ready() -> void:
	flank = false
	takes_cover = false
	super()
	laser.visible = false
	# the warning must read in the dark: the level's lights don't shade it
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	laser.material = unshaded


## Lost him: the aim drops, it searches and goes back to its post (Enemy).
func start_search() -> void:
	laser.visible = false
	phase = Phase.SEEK
	firing_spot = Vector2.INF
	super()


func handle_chase(delta: float) -> void:
	_snipe(delta)


func handle_attack() -> void:
	_snipe(get_physics_process_delta_time())


## Near the player with the pot raised: drop the aim (no shot) and close in like the others.
func handle_surround(delta: float, pot: Honeypot) -> void:
	laser.visible = false
	if phase == Phase.AIM:
		phase = Phase.SEEK
	super(delta, pot)


func _snipe(delta: float) -> void:
	# The sniper runs its own phases; it never uses Enemy's ATTACK state.
	current_state = State.CHASE
	match phase:
		Phase.SEEK:
			_seek(delta)
		Phase.AIM:
			_aim(delta)
		Phase.RETREAT:
			walk_to(cover, delta)
			turn_toward(player.global_position, delta)
			if navigation_agent.is_navigation_finished():
				phase = Phase.RELOAD
				timer = reload_time
		Phase.RELOAD:
			hold_still()
			turn_toward(player.global_position, delta)
			timer -= delta
			if timer <= 0.0:
				phase = Phase.SEEK


## Takes the shot from here if it can; otherwise walks to a spot that has a clear long shot.
func _seek(delta: float) -> void:
	if sees_player and distance_to_player() >= min_range and has_clear_shot():
		hold_still()
		firing_spot = Vector2.INF
		phase = Phase.AIM
		timer = aim_time
		turn_toward(player.global_position, delta)
		return

	# Pick a new spot when it has none, got there without a shot (the player moved), or took too long.
	_spot_age += delta
	if firing_spot == Vector2.INF or global_position.distance_to(firing_spot) < 6.0 or _spot_age > 3.0:
		firing_spot = _find_firing_spot()
		_spot_age = 0.0

	if firing_spot != Vector2.INF:
		walk_to(firing_spot, delta)
	else:
		# No spot with a shot right now: wait and look again soon, rather than walk up to him.
		hold_still()
		_spot_age = 2.0
	turn_toward(player.global_position, delta)


## The nearest walkable spot (by route) with a clear shot at the player from at least min_range.
## Samples points around the player at long range, since that is where such spots are.
func _find_firing_spot() -> Vector2:
	var map := navigation_agent.get_navigation_map()
	var best := Vector2.INF
	var best_distance := INF

	var longest := minf(max_range, detection_range * 0.9)
	for i in 48:
		var want := last_known + Vector2.from_angle(randf() * TAU) \
			* randf_range(min_range + 30.0, longest)
		var point := NavigationServer2D.map_get_closest_point(map, want)
		var to_player := point.distance_to(last_known)
		# A margin past min_range: it stops a few pixels short of the spot when it walks there.
		if to_player < min_range + 20.0 or to_player > longest:
			continue
		if not clear_shot_from(point):
			continue
		var route := NavigationServer2D.map_get_path(map, global_position, point, true)
		if route.is_empty() or route[route.size() - 1].distance_to(point) > 8.0:
			continue
		var distance := 0.0
		for j in range(1, route.size()):
			distance += route[j - 1].distance_to(route[j])
		if distance < best_distance:
			best_distance = distance
			best = point

	return best


func _aim(delta: float) -> void:
	hold_still()
	if not sees_player or not has_clear_shot():
		laser.visible = false
		phase = Phase.SEEK
		return

	if stagger_left > 0.0:
		return
	# Long shots need a tight aim: 6 degrees off misses by a body width at 150 px.
	var aimed := turn_toward(player.global_position, delta, aim_turn_speed, 1.5)
	timer -= delta
	_update_laser()

	# The laser stays on until it is really aimed, so the shot never comes from nowhere.
	if timer <= 0.0 and aimed:
		pistol.shoot()
		laser.visible = false
		cover = _find_cover()
		phase = Phase.RETREAT


func _update_laser() -> void:
	var from := pistol.muzzle.global_position
	var to := from + global_transform.x.normalized() * laser_length
	var hit := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(from, to, 1))
	if not hit.is_empty():
		to = hit.position
	laser.points = PackedVector2Array([to_local(from), to_local(to)])
	if not laser.visible:
		_beep_left = 0.0
	laser.visible = true
	_beep_left -= get_physics_process_delta_time()
	if _beep_left <= 0.0:
		_beep_left = 0.1 if timer < 0.3 else 0.24
		Sfx.play("sniper_aim", global_position, 0.0, 1.0 if timer >= 0.3 else 1.19)
	# Blink in the last 0.3 s: the shot is coming.
	laser.modulate.a = 0.35 if timer < 0.3 and int(timer * 20.0) % 2 == 0 else 1.0


## A point the player can't see that the sniper can walk to, as close as possible (by the
## walking route) and not too close to the player.
func _find_cover() -> Vector2:
	var space := get_world_2d().direct_space_state
	var map := navigation_agent.get_navigation_map()
	var best := global_position + player.global_position.direction_to(global_position) * 80.0
	var best_distance := INF

	for i in 32:
		var point := NavigationServer2D.map_get_random_point(map, navigation_agent.navigation_layers, true)
		if point.distance_to(player.global_position) < 140.0:
			continue
		var query := PhysicsRayQueryParameters2D.create(player.global_position, point, 1)
		if space.intersect_ray(query).is_empty():
			continue  # the player can see it, so it is not cover
		# Random points can land on parts of the level it can't walk to; the route has to arrive.
		var route := NavigationServer2D.map_get_path(map, global_position, point, true)
		if route.is_empty() or route[route.size() - 1].distance_to(point) > 8.0:
			continue
		var distance := 0.0
		for j in range(1, route.size()):
			distance += route[j - 1].distance_to(route[j])
		if distance < best_distance:
			best_distance = distance
			best = point

	return best
