class_name Chaser
extends Enemy
## Base for the design doc's enemy types (Shield, Rifle, Sniper). Builds on Daniel's Enemy:
## same states, navigation, health and combat start. Adds what the types share:
##   - they turn at a limited speed, so the player can get around them,
##   - they only shoot once aimed and after seeing the player for reaction_time,
##   - they can walk while keeping their aim (walk_to).
## The types override handle_chase() and handle_attack().

## How fast it turns to aim, in radians per second.
@export var turn_speed: float = 5.0
## How long it has to see the player before it fires, so it never shoots on the first frame.
@export var reaction_time: float = 0.3

## What stops a bullet before it reaches the player: walls (layer 1), and low furniture and the
## other enemies (layer 3). Sight ignores those, so seeing the player doesn't mean the shot is clear.
const SHOT_MASK := 1 | 4
## A bullet is a small circle, not a line; check the shot with a circle a bit wider than one.
const SHOT_RADIUS := 3.0

var seen_for: float = 0.0
var sees_player: bool = false


func _physics_process(delta: float) -> void:
	if current_state != State.DEAD and is_instance_valid(player):
		sees_player = can_see_player()
		seen_for = seen_for + delta if sees_player else 0.0
	super(delta)


## Turns toward the target. Returns true once it is aimed within `tolerance` degrees.
func turn_toward(target: Vector2, delta: float, speed: float = turn_speed,
		tolerance: float = 6.0) -> bool:
	var wanted := global_position.direction_to(target).angle()
	rotation = rotate_toward(rotation, wanted, speed * delta)
	return absf(angle_difference(rotation, wanted)) < deg_to_rad(tolerance)


## Walks along the navigation mesh without turning to face the way (it keeps its aim).
func walk_to(target: Vector2, delta: float, speed: float = move_speed) -> void:
	var facing := rotation
	navigate_to(target, speed, delta)
	rotation = facing


func hold_still() -> void:
	velocity = Vector2.ZERO
	has_navigation_target = false


## Shoots if it is aimed, has seen the player for at least reaction_time, and nothing is in the
## way of the shot.
func try_shoot(aimed: bool) -> void:
	if aimed and sees_player and seen_for >= reaction_time and has_clear_shot():
		pistol.shoot()


## True if a bullet would reach the player from here: no wall or furniture in between.
func has_clear_shot() -> bool:
	return clear_shot_from(global_position)


## True if a Chaser standing at `from` and aimed at the player would hit him. Checks from where
## its gun would be once aimed, so turning doesn't change the answer.
func clear_shot_from(from: Vector2) -> bool:
	var gun_reach := global_position.distance_to(pistol.muzzle.global_position)
	var muzzle := from + from.direction_to(player.global_position) * gun_reach
	var circle := CircleShape2D.new()
	circle.radius = SHOT_RADIUS
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, muzzle)
	query.motion = player.global_position - muzzle
	query.collision_mask = SHOT_MASK
	query.exclude = [get_rid()]
	# Fraction of the way it gets before touching something; a gun poking into a desk gets 0.
	return get_world_2d().direct_space_state.cast_motion(query)[0] >= 1.0


func distance_to_player() -> float:
	return global_position.distance_to(player.global_position)
