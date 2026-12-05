class_name ChaserShield
extends AnimatableBody2D
## The Shield Chaser's shield: a separate body in front of it, so shots and punches from the
## front hit the shield instead. Breaks after `hp` hits. It is on the enemies layer (4), which
## the player's bullets and punches hit but the enemies' own bullets don't.

@export var hp: int = 4

var _flash_tween: Tween


func take_damage(amount: int) -> void:
	hp -= amount
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(1.0, 0.45, 0.45)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.15)
	if hp <= 0:
		queue_free()
