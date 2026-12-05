class_name ShieldChaser
extends Chaser
## Walks up close behind its shield and shoots from short range.
## The shield (its own body, see chaser_shield.gd) covers 90° in front and has its own HP.
## It turns slowly, so the player can get around the shield.

@export var close_range: float = 70.0
@export var fire_range: float = 170.0

@onready var shield: ChaserShield = $Shield


func _ready() -> void:
	super()
	add_collision_exception_with(shield)


func _hostile(delta: float) -> void:
	var distance := global_position.distance_to(player.global_position)

	if not sees_player or distance > close_range:
		move_to(player.global_position)
	else:
		hold_still()

	var aimed := turn_toward(player.global_position, delta)
	if distance <= fire_range:
		try_shoot(aimed)


func _on_died() -> void:
	if is_instance_valid(shield):
		shield.queue_free()
