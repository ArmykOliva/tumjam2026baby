class_name ShieldChaser
extends Chaser
## The bear (SWAT): advances slowly behind its shield and shoots from short range (design doc,
## Chasers). The shield (ChaserShield, its own body in front) blocks shots and punches from the
## front and has its own HP. It turns slowly, so the player can get around it: from the sides and
## the back it is soft, and the thrown pot kills it outright.

## It keeps walking in until it is this close.
@export var close_range: float = 55.0

@onready var shield: ChaserShield = $Shield


func _ready() -> void:
	flank = false
	takes_cover = false
	super()
	add_collision_exception_with(shield)


func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	var distance := distance_to_player()
	if distance > attack_range or not sees_player:
		current_state = State.CHASE
		return

	if distance > close_range:
		walk_to(player.global_position, delta)
	else:
		hold_still()
	try_shoot(turn_toward(player.global_position, delta))
