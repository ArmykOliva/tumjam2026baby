extends AnimatableBody2D


func take_damage(damage: int) -> void:
	var door = get_parent() as Door

	if door != null:
		door.take_damage(damage)
		
func set_impact_direction(direction: Vector2) -> void:
	var door = get_parent() as Door

	if door != null:
		door.impact_direction = direction.normalized()
