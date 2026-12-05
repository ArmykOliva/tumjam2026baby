@tool
class_name Breakable
extends StaticBody2D
## Blocks walking and bullets until it runs out of hp, then turns into debris you can walk over.
## Uses the same damage system as Bullet: anything that hits it calls take_damage(damage).
## Pick what it looks like with `kind`.
##
## Juice: every hit flashes it white and knocks it about a little. When it breaks it bursts into
## pixel chunks cut from its own sprite that fly, spin, bounce and stay on the floor, with dust, a
## small screen shake and a short freeze. Each kind adds its own: a sputtering light and sparks
## from a monitor, water from the cooler, drip fluid from the IV stand, leaves and soil from the
## plant, paper from the boxes, bolts and sparks from the wheelchair (effects/debris.gd).

signal broken

enum Kind { IV_STAND, MONITOR, PLANT, WATER_COOLER, BOXES, TROLLEY }

const T := 16
const ROW_INTACT := 1
const ROW_BROKEN := 2

const SHAKE_ON_HIT := 1.0
const SHAKE_ON_BREAK := 3.5
const HIT_STOP_ON_BREAK := 0.045

@export var kind := Kind.IV_STAND:
	set(value):
		kind = value
		_update_sprite()

@export var hp: int = 1

var navigation_region: NavigationRegion2D

var is_broken := false

var _nudge: Tween


func _ready() -> void:
	_update_sprite()

	if not Engine.is_editor_hint():
		navigation_region = get_tree().get_first_node_in_group(
            "navigation_region"
		) as NavigationRegion2D


func take_damage(damage: int) -> void:
	if is_broken:
		return

	hp -= damage

	var direction := _hit_direction()

	if hp > 0:
		_hit_feedback(direction)
		return

	is_broken = true

	$CollisionShape2D.set_deferred("disabled", true)

	_shatter(direction)

	_update_sprite()

	broken.emit()

	update_navigation.call_deferred()


func update_navigation() -> void:
	if not is_instance_valid(navigation_region):
		return

	while navigation_region.is_baking():
		await navigation_region.bake_finished

		if not is_instance_valid(navigation_region):
			return

	navigation_region.bake_navigation_polygon()


func _update_sprite() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D

	if sprite:
		sprite.region_rect = Rect2(
			int(kind) * T,
			(ROW_BROKEN if is_broken else ROW_INTACT) * T,
			T,
			T
		)


# ------------------------------------------------------------------ juice
## Which way the blow came from: the bullet that is hitting it right now, or else from the player
## (a punch), or else any way.
func _hit_direction() -> Vector2:
	if not is_inside_tree():
		return Vector2.RIGHT
	var best: Node2D = null
	var best_dist := 40.0
	for node in get_tree().get_nodes_in_group("bullets"):
		var b := node as Node2D
		if b and b.global_position.distance_to(global_position) < best_dist:
			best_dist = b.global_position.distance_to(global_position)
			best = b
	if best and best.get("direction") is Vector2:
		return (best.get("direction") as Vector2).normalized()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(global_position) > 0.5:
		return player.global_position.direction_to(global_position)
	return Vector2.RIGHT.rotated(randf() * TAU)


## A hit that doesn't break it yet: a white flash, a knock in the hit direction and a little
## wobble back, and a few chips.
func _hit_feedback(direction: Vector2) -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or not is_inside_tree():
		return
	_flash(sprite)
	if _nudge and _nudge.is_valid():
		_nudge.kill()
	sprite.position = Vector2.ZERO
	_nudge = sprite.create_tween()
	_nudge.tween_property(sprite, "position", (direction * 2.0).round(), 0.03)
	for i in 3:
		_nudge.tween_property(sprite, "position", Vector2(randi_range(-1, 1), randi_range(-1, 1)), 0.03)
	_nudge.tween_property(sprite, "position", Vector2.ZERO, 0.04)
	var debris := Debris.spawn(self, sprite.material, global_position)
	debris.bits(_chip_colours(), 3, global_position, direction, Vector2(30, 80), Vector2(1, 2))
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(SHAKE_ON_HIT)


func _flash(sprite: Sprite2D) -> void:
	sprite.modulate = Color(4, 4, 4, 1)
	sprite.create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.1)


## It breaks: chunks of its own sprite fly out, dust, shake, a short freeze, and whatever this kind
## of thing has inside.
func _shatter(direction: Vector2) -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or not is_inside_tree():
		return
	if _nudge and _nudge.is_valid():
		_nudge.kill()
	sprite.position = Vector2.ZERO
	_flash(sprite)
	var at := global_position
	var debris := Debris.spawn(self, sprite.material, at)
	# the intact drawing, cut into chunks
	debris.chunks(sprite.texture, sprite.region_rect, at, direction, 1.0)
	Debris.dust(self, at, direction, 10)

	match kind:
		Kind.MONITOR:
			debris.bits(PackedColorArray([Color(0.55, 0.95, 0.6), Color(0.85, 0.95, 1.0), Color(0.3, 0.32, 0.36)]),
				10, at, direction, Vector2(50, 150), Vector2(1, 2))
			Debris.sparks(self, at, direction)
			Debris.sparks(self, at, -direction)
			Debris.flicker(self, at, Color(0.6, 0.9, 1.0), 2.6, true)
		Kind.WATER_COOLER:
			var water := PackedColorArray([Color(0.55, 0.8, 1.0, 0.85), Color(0.75, 0.9, 1.0, 0.8), Color(0.4, 0.65, 0.95, 0.85)])
			debris.bits(water, 34, at, direction, Vector2(30, 150), Vector2(1, 2), 0.0, true, 1.6, 8.0, Vector2(40, 130))
			debris.puddle(at + direction * 6.0, 11.0, Color(0.5, 0.72, 0.95, 0.55), 1.6)
			debris.bits(PackedColorArray([Color(0.85, 0.95, 1.0), Color(0.6, 0.8, 1.0)]), 8, at, direction,
				Vector2(40, 120), Vector2(1, 3))
		Kind.IV_STAND:
			var fluid := PackedColorArray([Color(0.85, 0.95, 0.75, 0.8), Color(0.95, 1.0, 0.85, 0.75)])
			debris.bits(fluid, 16, at, direction, Vector2(25, 110), Vector2(1, 2), 0.0, true, 1.1, 10.0)
			debris.puddle(at + direction * 4.0, 6.0, Color(0.85, 0.95, 0.75, 0.45), 1.0)
			debris.bits(PackedColorArray([Color(0.8, 0.82, 0.85), Color(0.6, 0.62, 0.66)]), 6, at, direction,
				Vector2(40, 120), Vector2(1, 2))
		Kind.PLANT:
			var leaves := PackedColorArray([Color(0.3, 0.62, 0.25), Color(0.42, 0.75, 0.3), Color(0.22, 0.5, 0.2)])
			debris.bits(leaves, 16, at, direction, Vector2(30, 90), Vector2(2, 3), 22.0, false, 1.3, 9.0, Vector2(50, 110))
			var soil := PackedColorArray([Color(0.36, 0.24, 0.15), Color(0.45, 0.3, 0.18), Color(0.28, 0.18, 0.11)])
			debris.bits(soil, 22, at, direction, Vector2(20, 90), Vector2(1, 2), 0.0, false, 1.2, 3.0, Vector2(10, 50))
			debris.puddle(at, 5.0, Color(0.3, 0.2, 0.12, 0.9), 0.4)
			Debris.dust(self, at, direction, 8, Color(0.45, 0.33, 0.22, 0.45))
		Kind.BOXES:
			var paper := PackedColorArray([Color(0.95, 0.95, 0.92), Color(0.88, 0.88, 0.84), Color(0.98, 0.96, 0.85)])
			debris.bits(paper, 18, at, direction, Vector2(30, 110), Vector2(2, 3), 30.0, false, 1.4, 10.0, Vector2(60, 140))
			debris.bits(PackedColorArray([Color(0.72, 0.55, 0.35), Color(0.6, 0.45, 0.28)]), 8, at, direction,
				Vector2(40, 120), Vector2(2, 3))
		Kind.TROLLEY:
			debris.bits(PackedColorArray([Color(0.7, 0.72, 0.76), Color(0.4, 0.42, 0.46), Color(0.2, 0.2, 0.22)]),
				10, at, direction, Vector2(60, 170), Vector2(1, 2))
			Debris.sparks(self, at, direction)

	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(SHAKE_ON_BREAK)
		blood.hit_stop(HIT_STOP_ON_BREAK)
	GunFx.flash(get_tree().current_scene, at, Color(1.0, 0.92, 0.8), 0.6, 0.25, 0.12)


func _chip_colours() -> PackedColorArray:
	match kind:
		Kind.PLANT:
			return PackedColorArray([Color(0.3, 0.62, 0.25), Color(0.42, 0.75, 0.3)])
		Kind.BOXES:
			return PackedColorArray([Color(0.72, 0.55, 0.35), Color(0.95, 0.95, 0.92)])
		Kind.WATER_COOLER:
			return PackedColorArray([Color(0.6, 0.82, 1.0, 0.9), Color(0.85, 0.95, 1.0)])
	return PackedColorArray([Color(0.75, 0.77, 0.8), Color(0.45, 0.47, 0.5)])
