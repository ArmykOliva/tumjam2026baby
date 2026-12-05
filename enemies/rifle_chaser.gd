class_name RifleChaser
extends Chaser
## Aims and shoots from medium range. When it can't see the player (they're behind cover),
## it walks until it can.

@export var min_range: float = 110.0
@export var max_range: float = 230.0


func _hostile(delta: float) -> void:
	var to_player := player.global_position - global_position
	var distance := to_player.length()

	if not sees_player or distance > max_range:
		move_to(player.global_position)
	elif distance < min_range:
		move_to(global_position - to_player.normalized() * 48.0)
	else:
		hold_still()

	try_shoot(turn_toward(player.global_position, delta))
