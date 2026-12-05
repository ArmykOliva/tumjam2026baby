class_name ChaserShield
extends AnimatableBody2D
## The Shield Chaser's shield. A separate body in front of the Chaser, so the player's bullets
## hit it instead of the Chaser when they come from the front. Breaks after `hp` hits.

signal broken

@export var hp: int = 4

var _flash_tween: Tween


func take_damage(amount: int) -> void:
	hp -= amount
	get_tree().call_group("chasers", "alert")

	if hp <= 0:
		broken.emit()
		queue_free()
		return

	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(1.0, 0.35, 0.35)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.2)
