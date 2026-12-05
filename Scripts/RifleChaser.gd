class_name RifleChaser
extends Chaser
## The rifle pig: aims and shoots from medium range (design doc, Chasers). Like the pistol pig it
## shoots a short burst, ducks into cover nearby and pops out again (Enemy.take_cover), and with a
## partner one of the two comes from the side (Enemy.chase_point). Backs off if the player comes
## too close.

## Closer than this, it steps back while shooting.
@export var min_range: float = 90.0


func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	if _in_cover():
		take_cover(delta)
		return
	var distance := distance_to_player()
	if distance > attack_range or not sees_player:
		current_state = State.CHASE
		return

	if distance < min_range:
		walk_to(global_position + player.global_position.direction_to(global_position) * 48.0, delta)
	else:
		hold_still()
	if try_shoot(turn_toward(player.global_position, delta)):
		after_shot()
