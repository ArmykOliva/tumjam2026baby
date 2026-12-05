class_name RifleChaser
extends Chaser
## Aims and shoots from medium range (design doc, Chasers). Backs off if the player comes too
## close. When the player is behind cover it walks until it can see him (Enemy's chase).

## Closer than this, it steps back while shooting.
@export var min_range: float = 90.0


func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	var distance := distance_to_player()
	if distance > attack_range or not sees_player:
		current_state = State.CHASE
		return

	if distance < min_range:
		walk_to(global_position + player.global_position.direction_to(global_position) * 48.0, delta)
	else:
		hold_still()
	try_shoot(turn_toward(player.global_position, delta))
