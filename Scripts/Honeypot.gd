class_name Honeypot
extends Node2D
## The honeypot (design doc, Special weapon). Lies on the floor until the player walks over it,
## then the player carries it.
##   - Hold RMB (or Shift, for touchpads): raise it. Once the enemies are hostile (after the
##     first shot or throw), every enemy stops shooting and comes at the player right away,
##     spreading around him (one always from the exit side). If any of them touches him (a Shield
##     Chaser's shield counts), he's captured: game over. Before that they leave him alone.
##   - LMB while raised: throw it at the cursor. Like a shot, it makes everyone hostile. It kills
##     every enemy in the splash and loses 1 HP. Then it lies where it landed until the player
##     picks it up again.
##   - Release RMB / Shift: lower it without throwing. The enemies go back to fighting.
## Its HP is hidden from the player; it decides the ending. The pot flickers into what it
## really is, more often as its HP drops.

signal thrown
signal splashed(position: Vector2, killed: int)
signal captured

enum PotState { GROUND, CARRIED, FLYING }

## While the pot is raised, each enemy heads for a point this much closer to the player than
## it is now, on its own side of him, so they come straight in from all sides.
const APPROACH_STEP := 40.0
## What stops the pot in flight and shields enemies from the splash: walls (layer 1) and closed
## swing doors (layer 9, "doors"). Low furniture doesn't: the pot flies over it. Breakables
## (bottles, crates, plants) share the walls layer, so they're left out by hand (_not_walls).
const WALL_MASK := 1 | 256
## The pot's size in flight, for checking that it fits past walls (no slipping through a corner).
const FLIGHT_RADIUS := 4.0
## Where the pot is in the player's sprites (pixels from his centre, facing right): on his
## shoulder, and held up to throw. The player's sprites draw it there, so its own sprite hides.
const ON_SHOULDER := Vector2(10, -10)
const HELD_UP := Vector2(13, -3)

@export var max_hp: int = 10
@export var throw_range: float = 220.0
@export var throw_speed: float = 450.0
@export var splash_radius: float = 48.0
@export var magnet_radius: float = 28.0
@export var magnet_speed: float = 160.0
@export var pot_texture: Texture2D
@export var real_texture: Texture2D

var hp: int
var pot_state: PotState = PotState.GROUND
var carrier: PlayerController
var is_raised: bool = false
var was_raised_once: bool = false
var throws: int = 0

var _pickup_lock: float = 0.0
var _glitch_wait: float = 0.0
var _glitch_left: float = 0.0
var _splash_left: float = 0.0
var _splash_at: Vector2
var _exit_direction: Vector2 = Vector2.ZERO
var _exit_checked_at: int = -1000

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	hp = max_hp
	add_to_group("honeypot")
	sprite.texture = pot_texture
	_glitch_wait = _next_glitch_wait()


## The pot in the current level, or null.
static func find(tree: SceneTree) -> Honeypot:
	return tree.get_first_node_in_group("honeypot") as Honeypot


## True while the pot in the level is raised.
static func is_raised_in(tree: SceneTree) -> bool:
	var pot := find(tree)
	return pot != null and pot.is_raised


func _physics_process(delta: float) -> void:
	match pot_state:
		PotState.GROUND:
			_on_ground(delta)
		PotState.CARRIED:
			_follow_carrier()

	_update_glitch(delta)
	# While carried, only its glitch shows (small, where the player holds it).
	sprite.visible = pot_state != PotState.CARRIED or _glitch_left > 0.0
	sprite.scale = Vector2.ONE * (0.6 if pot_state == PotState.CARRIED else 1.0)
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


func _follow_carrier() -> void:
	if not is_instance_valid(carrier):
		return
	scale = Vector2.ONE
	if is_raised:
		global_position = carrier.global_position + HELD_UP.rotated(carrier.rotation)
		if GameManager.is_combat_active and carrier.is_touching_enemy() and _capture():
			return
	else:
		global_position = carrier.global_position + ON_SHOULDER.rotated(carrier.rotation)
	rotation = carrier.rotation


## Called every frame by the player with whether RMB / Shift is held.
func set_raised(raised: bool) -> void:
	if pot_state != PotState.CARRIED or raised == is_raised:
		return
	is_raised = raised
	if raised:
		was_raised_once = true
	_set_targets([])


## Where the pot would land if thrown at the target now.
func landing_point(target: Vector2) -> Vector2:
	var from := carrier.global_position if is_instance_valid(carrier) else global_position
	var offset := target - from
	if offset.length() > throw_range:
		offset = offset.normalized() * throw_range
	# Sweep a pot-sized circle along the throw: it stops where it would touch a wall or door.
	var circle := CircleShape2D.new()
	circle.radius = FLIGHT_RADIUS
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, from)
	query.motion = offset
	query.collision_mask = WALL_MASK
	query.exclude = _not_walls()
	var safe: float = get_world_2d().direct_space_state.cast_motion(query)[0]
	return from + offset * safe


## Enemies the splash would hit if the pot landed at the point: in range, and with no wall or
## closed door between them and the point.
func enemies_in_splash(point: Vector2) -> Array[Enemy]:
	var hit: Array[Enemy] = []
	var space := get_world_2d().direct_space_state
	var skip := _not_walls()
	for enemy in _alive_enemies():
		if enemy.global_position.distance_to(point) > splash_radius:
			continue
		var ray := PhysicsRayQueryParameters2D.create(point, enemy.global_position, WALL_MASK, skip)
		if space.intersect_ray(ray).is_empty():
			hit.append(enemy)
	return hit


func throw_to(target: Vector2) -> void:
	if pot_state != PotState.CARRIED or not is_raised:
		return
	# A throw gives him away like a shot does.
	GameManager.start_combat()
	var land := landing_point(target)
	# Held up against a wall, the pot is drawn past it. Then it leaves from his hands instead, so it
	# never starts its flight on the other side.
	var hands := carrier.global_position
	var through := get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(hands, global_position, WALL_MASK, _not_walls()))
	if not through.is_empty():
		global_position = hands
	var flight := clampf(global_position.distance_to(land) / throw_speed, 0.12, 0.5)

	_set_targets([])
	carrier.carried_pot = null
	carrier = null
	is_raised = false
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
	var killed := enemies_in_splash(global_position)
	for enemy in killed:
		enemy.take_damage(1000)  # the splash one-shots, shield or not
	_splash_at = global_position
	_splash_left = 0.4
	pot_state = PotState.GROUND
	z_index = 0
	rotation = 0.0
	_pickup_lock = 0.3
	splashed.emit(global_position, killed.size())
	# Low honey: glitch soon after the hit.
	_glitch_wait = minf(_glitch_wait, 0.6)


## Bodies on the walls layer that aren't walls: the breakables. The pot flies over them.
func _not_walls() -> Array[RID]:
	var out: Array[RID] = []
	var level := get_tree().current_scene
	if level:
		for node in level.find_children("*", "Breakable", true, false):
			out.append((node as CollisionObject2D).get_rid())
	return out


func _capture() -> bool:
	var enemies := _alive_enemies()
	if enemies.is_empty():
		return false
	var player := carrier
	set_raised(false)
	for enemy in enemies:
		if enemy.global_position.distance_to(player.global_position) < 120.0:
			enemy.jump_at(player.global_position)
	captured.emit()
	player.die("captured")
	return true


func _alive_enemies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy.current_state != Enemy.State.DEAD:
			list.append(enemy)
	return list


## Where an enemy should head while the pot is raised: toward the player, spreading out evenly
## around him in the order they already stand, so their paths don't cross. If the level has an
## exit, one of them always comes from the exit side, blocking the escape route.
func surround_point(enemy: Enemy) -> Vector2:
	var center := carrier.global_position if is_instance_valid(carrier) else global_position
	var enemies := _alive_enemies()
	var count := enemies.size()
	if count == 0:
		return center
	var to_exit := _exit_dir(center)
	var start := to_exit.angle() if to_exit != Vector2.ZERO else (enemies[0].global_position - center).angle()
	# Counted round from the exit side, so the enemy nearest that side takes the exit spot.
	var around := func(e: Enemy) -> float:
		return fposmod((e.global_position - center).angle() - start + PI / count, TAU)
	enemies.sort_custom(func(a: Enemy, b: Enemy) -> bool: return around.call(a) < around.call(b))
	var index := enemies.find(enemy)
	if index < 0:
		return enemy.global_position
	var angle := start + TAU * index / count
	var offset := enemy.global_position - center
	var now := offset.angle()
	var step := now + clampf(angle_difference(now, angle), -0.7, 0.7)
	# Always a bit closer than it is now, so it keeps coming in while it moves round to its side.
	return center + Vector2.from_angle(step) * maxf(0.0, offset.length() - APPROACH_STEP)


## Direction from `from` toward the level's exit along the walkable way (ZERO without an exit).
## Worked out a few times a second, not every frame.
func _exit_dir(from: Vector2) -> Vector2:
	var frame := Engine.get_physics_frames()
	if frame - _exit_checked_at < 15:
		return _exit_direction
	_exit_checked_at = frame
	_exit_direction = Vector2.ZERO
	var level := get_tree().current_scene
	if level == null:
		return _exit_direction
	var exits := level.find_children("*", "LevelExit", true, false)
	if exits.is_empty():
		return _exit_direction
	var path := NavigationServer2D.map_get_path(get_world_2d().navigation_map, from,
		(exits[0] as Node2D).global_position, true)
	if path.size() >= 2:
		_exit_direction = path[0].direction_to(path[1])
	return _exit_direction


# --- Visuals ---------------------------------------------------------------

var _targets: Array[Enemy] = []


## Tints the enemies the splash would hit while the pot is raised.
func _set_targets(targets: Array[Enemy]) -> void:
	for enemy in _targets:
		if is_instance_valid(enemy):
			_tint(enemy, Color.WHITE)
	_targets = targets
	for enemy in _targets:
		_tint(enemy, Color(1.0, 0.8, 0.3))


func _tint(enemy: Enemy, color: Color) -> void:
	var enemy_sprite := enemy.get_node_or_null("Sprite2D") as CanvasItem
	if enemy_sprite:
		enemy_sprite.self_modulate = color


func _process(_delta: float) -> void:
	if is_raised and is_instance_valid(carrier):
		_set_targets(enemies_in_splash(landing_point(get_global_mouse_position())))


func _draw() -> void:
	var honey := Color(1.0, 0.72, 0.2)
	# Raised: show where the throw lands and how big the splash is.
	if is_raised and is_instance_valid(carrier):
		var land := to_local(landing_point(get_global_mouse_position()))
		var r := splash_radius / scale.x
		draw_circle(land, r, Color(honey, 0.12))
		draw_arc(land, r, 0.0, TAU, 48, Color(honey, 0.8), 1.0 / scale.x)
		draw_line(Vector2.ZERO, land, Color(honey, 0.25), 1.0 / scale.x)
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
		for node in level.find_children("*", "TwoWorlds", true, false):
			(node as TwoWorlds).glitch()
			break


func _next_glitch_wait() -> float:
	var honey_left := clampf(float(hp) / max_hp, 0.0, 1.0)
	return lerpf(1.5, 8.0, honey_left) * randf_range(0.7, 1.3)
