class_name DoorDebris
extends Sprite2D

var velocity: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0

var friction: float = 250.0
var angular_friction: float = 600.0

var bounce_factor: float = 0.4

# Collision Layer 1 - Walls
const WALL_MASK: int = 1


func _physics_process(delta: float) -> void:
	var next_position = global_position + velocity * delta

	if not velocity.is_zero_approx():
		var query = PhysicsRayQueryParameters2D.create(
			global_position,
			next_position,
			WALL_MASK
		)

		var hit = get_world_2d().direct_space_state.intersect_ray(query)

		if hit.is_empty():
			global_position = next_position
		else:
			global_position = hit.position + hit.normal * 3.0

			velocity = velocity.bounce(hit.normal) * bounce_factor
			angular_velocity *= 0.5

	rotation_degrees += angular_velocity * delta

	velocity = velocity.move_toward(
		Vector2.ZERO,
		friction * delta
	)

	angular_velocity = move_toward(
		angular_velocity,
		0.0,
		angular_friction * delta
	)

	if velocity.is_zero_approx() and absf(angular_velocity) < 0.1:
		set_physics_process(false)
