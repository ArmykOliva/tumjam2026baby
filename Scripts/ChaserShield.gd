class_name ChaserShield
extends AnimatableBody2D
## The Shield Chaser's shield: a separate body in front of it, so shots and punches from the
## front hit the shield instead. Breaks after `hp` hits. It is on the enemies layer (4), which
## the player's bullets and punches hit but the enemies' own bullets don't.
## Every hit shakes it: the shield is drawn in the bearer's body sprite (CharacterLook), so that
## sprite jolts back and rattles, and flashes white. Bullets also throw metal sparks and a
## ricochet off it (GunFx.impact).

@export var hp: int = 4

## How far a hit knocks the shield back, in pixels, and how long it rattles.
const SHAKE_BACK := 4.0
const SHAKE_TIME := 0.22

var _shake_tween: Tween


func take_damage(amount: int) -> void:
	hp -= amount
	_shake()
	if hp <= 0:
		queue_free()


## What draws the shield: the bearer's look body, or the old shield sprite.
func _sprite() -> Node2D:
	var look := get_parent().get_node_or_null("Look") as CharacterLook
	if look and look.body:
		return look.body
	return get_node_or_null("Sprite2D") as Node2D


func _shake() -> void:
	var sprite := _sprite()
	if sprite == null:
		return
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	# white flash
	sprite.modulate = Color(3.0, 3.0, 3.0)
	# Knocked straight back (the sprite's -x is backwards), then rattles side to side and settles.
	# The tween belongs to the sprite, so it dies with it if the shield breaks mid-shake.
	_shake_tween = sprite.create_tween()
	_shake_tween.set_parallel(true)
	_shake_tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)
	_shake_tween.set_parallel(false)
	var steps := [Vector2(-SHAKE_BACK, 1.5), Vector2(-SHAKE_BACK * 0.5, -2.0), Vector2(-1.0, 1.5),
		Vector2(0.5, -1.0), Vector2(-0.5, 0.5), Vector2.ZERO]
	var step_time := SHAKE_TIME / steps.size()
	sprite.position = steps[0]
	for i in range(1, steps.size()):
		_shake_tween.tween_property(sprite, "position", steps[i], step_time)
