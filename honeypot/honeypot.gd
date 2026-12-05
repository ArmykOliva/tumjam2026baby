class_name Honeypot
extends Node2D
## The honeypot (design doc, Special weapon). Lies on the floor until the player walks over it,
## then the player carries it.
##   - Hold RMB (or Shift, for touchpads): raise it. Chasers stop shooting, surround the player and
##     close in. The first one to touch the player captures him (game over). A warning shows once
##     one is within warn_distance.
##   - LMB while raised: throw it at the cursor. It kills every Chaser in the splash and loses
##     1 HP. Then it lies where it landed until the player picks it up again.
##   - Release RMB / Shift: lower it without throwing.
## Its HP is hidden from the player; it decides the ending. The pot flickers into what it
## really is, more often as its HP drops.

signal thrown
signal splashed(position: Vector2, killed: int)
signal captured

enum PotState { GROUND, CARRIED, FLYING }

@export var max_hp: int = 10
@export var throw_range: float = 220.0
@export var throw_speed: float = 450.0
@export var splash_radius: float = 48.0
@export var magnet_radius: float = 28.0
@export var magnet_speed: float = 160.0
## While the pot is raised, the Chasers' ring starts this far from the player...
@export var surround_radius: float = 64.0
## ...and shrinks to nothing over this many seconds, so they close in.
@export var close_in_time: float = 5.0
## A Chaser this close (centre to centre) touches the player: captured.
## Bodies stop at about 14 px apart (two 7 px radii), so keep it above that.
@export var touch_distance: float = 18.0
## The warning shows once a Chaser is this close.
@export var warn_distance: float = 40.0
@export var pot_texture: Texture2D
@export var real_texture: Texture2D

var hp: int
var pot_state: PotState = PotState.GROUND
var carrier: PlayerController
var is_raised: bool = false
var hold_time: float = 0.0
var was_raised_once: bool = false
var throws: int = 0

var _pickup_lock: float = 0.0
var _glitch_wait: float = 0.0
var _glitch_left: float = 0.0
var _splash_left: float = 0.0
var _splash_at: Vector2

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	hp = max_hp
	add_to_group("honeypot")
	sprite.texture = pot_texture
	_glitch_wait = _next_glitch_wait()


## The pot in the current level, or null.
static func find(tree: SceneTree) -> Honeypot:
	return tree.get_first_node_in_group("honeypot") as Honeypot


func _physics_process(delta: float) -> void:
	match pot_state:
		PotState.GROUND:
			_on_ground(delta)
		PotState.CARRIED:
			_follow_carrier(delta)

	_update_glitch(delta)
	if _splash_left > 0.0:
		_splash_left -= delta
	queue_redraw()


func _on_ground(delta: float) -> void:
	_pickup_lock = maxf(0.0, _pickup_lock - delta)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null or player.is_dead or _pickup_lock > 0.0:
		return
	var distance := global_position.distance_to(player.global_position)
	if distance > magnet_radius:
		return
	global_position = global_position.move_toward(player.global_position, magnet_speed * delta)
	if distance < 10.0:
		_pick_up(player)


func _pick_up(player: PlayerController) -> void:
	carrier = player
	player.carried_pot = self
	pot_state = PotState.CARRIED
	z_index = 1


func _follow_carrier(delta: float) -> void:
	if not is_instance_valid(carrier):
		return
	if is_raised:
		global_position = carrier.global_position + Vector2(12, 0).rotated(carrier.rotation)
		scale = Vector2.ONE * 1.25
		hold_time += delta
		if nearest_chaser_distance() <= touch_distance and _capture():
			return
	else:
		global_position = carrier.global_position + Vector2(-4, 8).rotated(carrier.rotation)
		scale = Vector2.ONE * 0.8
	rotation = carrier.rotation


## Called every frame by the player with whether RMB is held.
func set_raised(raised: bool) -> void:
	if pot_state != PotState.CARRIED or raised == is_raised:
		return
	is_raised = raised
	hold_time = 0.0
	if raised:
		was_raised_once = true
	_set_targets([])


## How far from the player the Chasers' ring is now. Shrinks while the pot stays raised.
func ring_radius() -> float:
	return surround_radius * clampf(1.0 - hold_time / close_in_time, 0.0, 1.0)


## Distance from the player to the closest Chaser, or INF.
func nearest_chaser_distance() -> float:
	var center := carrier.global_position if is_instance_valid(carrier) else global_position
	var nearest := INF
	for chaser in _alive_chasers():
		nearest = minf(nearest, chaser.global_position.distance_to(center))
	return nearest


func is_warning() -> bool:
	return is_raised and nearest_chaser_distance() <= warn_distance


## Where the pot would land if thrown at the target now.
func landing_point(target: Vector2) -> Vector2:
	var from := carrier.global_position if is_instance_valid(carrier) else global_position
	var offset := target - from
	if offset.length() > throw_range:
		offset = offset.normalized() * throw_range
	var to := from + offset
	var hit := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(from, to, Chaser.SIGHT_MASK))
	if not hit.is_empty():
		to = hit.position - offset.normalized() * 6.0
	return to


## Chasers the splash would hit if the pot landed at the point.
func chasers_in_splash(point: Vector2) -> Array[Chaser]:
	var hit: Array[Chaser] = []
	for chaser in _alive_chasers():
		if chaser.global_position.distance_to(point) <= splash_radius:
			hit.append(chaser)
	return hit


func throw_to(target: Vector2) -> void:
	if pot_state != PotState.CARRIED or not is_raised:
		return
	var land := landing_point(target)
	var flight := clampf(global_position.distance_to(land) / throw_speed, 0.12, 0.5)

	_set_targets([])
	carrier.carried_pot = null
	carrier = null
	is_raised = false
	hold_time = 0.0
	pot_state = PotState.FLYING
	thrown.emit()

	var tween := create_tween()
	tween.tween_property(self, "global_position", land, flight)
	# A small hop in scale so it reads as an arc from above.
	var hop := create_tween()
	hop.tween_property(self, "scale", Vector2.ONE * 1.6, flight * 0.5).set_ease(Tween.EASE_OUT)
	hop.tween_property(self, "scale", Vector2.ONE, flight * 0.5).set_ease(Tween.EASE_IN)
	tween.tween_callback(_land)


func _land() -> void:
	hp -= 1
	throws += 1
	var killed := chasers_in_splash(global_position)
	for chaser in killed:
		chaser.take_damage(1000)  # the splash one-shots, shield or not
	_splash_at = global_position
	_splash_left = 0.4
	pot_state = PotState.GROUND
	z_index = 0
	rotation = 0.0
	_pickup_lock = 0.3
	splashed.emit(global_position, killed.size())
	# Low honey: glitch soon after the hit.
	_glitch_wait = minf(_glitch_wait, 0.6)


func _capture() -> bool:
	var chasers := _alive_chasers()
	if chasers.is_empty():
		return false
	var player := carrier
	set_raised(false)
	for chaser in chasers:
		chaser.jump_at(player.global_position)
	captured.emit()
	player.die("captured")
	return true


func _alive_chasers() -> Array[Chaser]:
	var list: Array[Chaser] = []
	for node in get_tree().get_nodes_in_group("chasers"):
		list.append(node as Chaser)
	return list


## The spot a Chaser should take while the pot is raised: evenly around the player,
## in the order they already stand, so their paths don't cross. If the level has an exit,
## one spot is always on the way to it, so the ring blocks the escape route.
func surround_point(chaser: Chaser) -> Vector2:
	var center := carrier.global_position if is_instance_valid(carrier) else global_position
	var chasers := _alive_chasers()
	var count := chasers.size()
	var to_exit := ChaserSquad.exit_direction(get_tree())
	var start := to_exit.angle() if to_exit != Vector2.ZERO else (chasers[0].global_position - center).angle()
	# Counted round from the exit side, so the Chaser nearest that side takes the exit spot.
	var around := func(c: Chaser) -> float:
		return fposmod((c.global_position - center).angle() - start + PI / count, TAU)
	chasers.sort_custom(func(a: Chaser, b: Chaser) -> bool: return around.call(a) < around.call(b))
	var index := chasers.find(chaser)
	if index < 0:
		return chaser.global_position
	var angle := start + TAU * index / count
	# Walk around the ring toward the spot instead of straight through the player.
	var now := (chaser.global_position - center).angle()
	var step := now + clampf(angle_difference(now, angle), -0.7, 0.7)
	return center + Vector2.from_angle(step) * ring_radius()


# --- Visuals ---------------------------------------------------------------

var _targets: Array[Chaser] = []


func _set_targets(targets: Array[Chaser]) -> void:
	for chaser in _targets:
		if is_instance_valid(chaser):
			chaser.set_targeted(false)
	_targets = targets
	for chaser in _targets:
		chaser.set_targeted(true)


func _process(_delta: float) -> void:
	if is_raised and is_instance_valid(carrier):
		_set_targets(chasers_in_splash(landing_point(get_global_mouse_position())))


func _draw() -> void:
	var honey := Color(1.0, 0.72, 0.2)
	# Raised: show where the throw lands and how big the splash is.
	if is_raised and is_instance_valid(carrier):
		var land := to_local(landing_point(get_global_mouse_position()))
		var r := splash_radius / scale.x
		draw_circle(land, r, Color(honey, 0.12))
		draw_arc(land, r, 0.0, TAU, 48, Color(honey, 0.8), 1.0 / scale.x)
		draw_line(Vector2.ZERO, land, Color(honey, 0.25), 1.0 / scale.x)
		# The ring the Chasers are closing in on: faint, then blinking red once one is close.
		if not _alive_chasers().is_empty():
			var alpha := 0.3
			if is_warning():
				alpha = 0.95 if int(hold_time * 8.0) % 2 == 0 else 0.5
			var player_local := to_local(carrier.global_position)
			draw_arc(player_local, maxf(ring_radius(), touch_distance) / scale.x, 0.0, TAU, 48,
				Color(1, 0.2, 0.2, alpha), 1.5 / scale.x)
	# Splash ring after landing.
	if _splash_left > 0.0:
		var t := 1.0 - _splash_left / 0.4
		draw_arc(to_local(_splash_at), splash_radius * (0.4 + 0.6 * t), 0.0, TAU, 48,
			Color(honey, 1.0 - t), 2.0)


## The pot briefly shows what it really is. More often as its HP drops.
func _update_glitch(delta: float) -> void:
	if _glitch_left > 0.0:
		_glitch_left -= delta
		if _glitch_left <= 0.0:
			sprite.texture = pot_texture
		return
	_glitch_wait -= delta
	if _glitch_wait > 0.0:
		return
	_glitch_wait = _next_glitch_wait()
	_glitch_left = 0.1
	if real_texture:
		sprite.texture = real_texture
	# If the level has the two-worlds switch, flash the real world too.
	var level := get_tree().current_scene
	if level:
		for node in level.find_children("*", "Node", true, false):
			if node is TwoWorlds:
				(node as TwoWorlds).glitch()
				break


func _next_glitch_wait() -> float:
	var honey_left := clampf(float(hp) / max_hp, 0.0, 1.0)
	return lerpf(1.5, 8.0, honey_left) * randf_range(0.7, 1.3)
