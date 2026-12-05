class_name ChaserShield
extends AnimatableBody2D
## The Shield Chaser's (the bear's) riot shield: a separate body in front of it, so shots and
## punches from the front hit the shield instead. Breaks after `hp` hits. It is on the enemies
## layer (4), which the player's bullets and punches hit but the enemies' own bullets don't.
## The shield is its own sprite (Sprite2D, aseprite/weapons/riot_shield.png, lit with its normal
## map). Every hit flashes it white, knocks it back and rattles it; bullets also throw metal
## sparks and a ricochet off it (GunFx.impact). When it breaks it bursts into pieces and sparks.
## In the real world the SWAT officer's drawing already holds a shield, so this one hides there.

@export var hp: int = 4

## How far a hit knocks the shield back, in pixels, and how long it rattles.
const SHAKE_BACK := 4.0
const SHAKE_TIME := 0.22
const NORMAL := preload("res://aseprite/weapons/riot_shield_n.png")

var _shake_tween: Tween
var _two_worlds: TwoWorlds


func _ready() -> void:
	var sprite := _sprite()
	if sprite and sprite.texture and not sprite.texture is CanvasTexture:
		var lit := CanvasTexture.new()
		lit.diffuse_texture = sprite.texture
		lit.normal_texture = NORMAL
		sprite.texture = lit
	var level := get_tree().current_scene
	if level:
		for node in level.find_children("*", "", true, false):
			if node is TwoWorlds:
				_two_worlds = node
				break


func _process(_delta: float) -> void:
	var sprite := _sprite()
	if sprite and _two_worlds:
		sprite.visible = not _two_worlds.is_real()


func take_damage(amount: int) -> void:
	hp -= amount
	_shake()
	Sfx.play("shield_clang", global_position)
	if hp <= 0:
		Sfx.play("shield_break", global_position)
		_shatter()
		queue_free()


func _sprite() -> Sprite2D:
	return get_node_or_null("Sprite2D") as Sprite2D


## Pieces of the shield fly off forward-ish and stay on the floor, with sparks and a little shake.
func _shatter() -> void:
	var sprite := _sprite()
	if sprite == null or sprite.texture == null:
		return
	var at := sprite.global_position
	var away := Vector2.from_angle(global_rotation)  # the way it faces
	var texture := sprite.texture
	if texture is CanvasTexture:
		texture = (texture as CanvasTexture).diffuse_texture
	var debris := Debris.spawn(self, null, at)
	if debris:
		debris.chunks(texture, Rect2(Vector2.ZERO, texture.get_size()), at, away, 1.4)
	Debris.sparks(self, at, away)
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(3.0)


func _shake() -> void:
	var sprite := _sprite()
	if sprite == null:
		return
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	# The sprite sits inside the enemy's 0.1 scale: offsets in its parent's space are 10x smaller.
	var k := 1.0 / maxf(0.01, absf(global_scale.x))
	sprite.modulate = Color(3.0, 3.0, 3.0)  # white flash
	# Knocked straight back (-x is backwards), then rattles side to side and settles. The tween
	# belongs to the sprite, so it dies with it if the shield breaks mid-shake.
	_shake_tween = sprite.create_tween()
	_shake_tween.set_parallel(true)
	_shake_tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)
	_shake_tween.set_parallel(false)
	var steps := [Vector2(-SHAKE_BACK, 1.5), Vector2(-SHAKE_BACK * 0.5, -2.0), Vector2(-1.0, 1.5),
		Vector2(0.5, -1.0), Vector2(-0.5, 0.5), Vector2.ZERO]
	var step_time := SHAKE_TIME / steps.size()
	sprite.position = steps[0] * k
	for i in range(1, steps.size()):
		_shake_tween.tween_property(sprite, "position", steps[i] * k, step_time)
