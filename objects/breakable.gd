@tool
class_name Breakable
extends StaticBody2D
## Blocks walking and bullets until it runs out of hp, then turns into debris you can walk over.
## Uses the same damage system as Bullet: anything that hits it calls take_damage(damage).
## Pick what it looks like with `kind`.

signal broken

enum Kind { IV_STAND, MONITOR, PLANT, WATER_COOLER, BOXES, TROLLEY }

const T := 16
const ROW_INTACT := 1  # rows in objects.png
const ROW_BROKEN := 2

@export var kind := Kind.IV_STAND:
	set(value):
		kind = value
		_update_sprite()
@export var hp: int = 1

var is_broken := false


func _ready() -> void:
	_update_sprite()


func take_damage(damage: int) -> void:
	if is_broken:
		return
	hp -= damage
	if hp > 0:
		return
	is_broken = true
	$CollisionShape2D.set_deferred("disabled", true)
	_update_sprite()
	broken.emit()


func _update_sprite() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite:
		sprite.region_rect = Rect2(int(kind) * T, (ROW_BROKEN if is_broken else ROW_INTACT) * T, T, T)
