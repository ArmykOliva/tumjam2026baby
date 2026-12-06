
class_name Door
extends Node2D

@export_group("Door Physics")
@export var max_open_angle: float = 90.0
@export var push_force: float = 1500.0
@export var spring_strength: float = 12.0
@export var damping: float = 4.0
@export var max_angular_velocity: float = 300.0

@export_group("Health")
@export var max_health: int = 3

var health: int
var is_destroyed: bool = false

@export_group("Destruction")
@export var debris_columns: int = 4
@export var debris_rows: int = 2
@export var debris_min_speed: float = 30.0
@export var debris_max_speed: float = 100.0
@export var debris_spread_angle: float = 65.0

var impact_direction: Vector2 = Vector2.ZERO

@onready var door_sprite: Sprite2D = $Leaf/Sprite2D

@export_group("Navigation")
var navigation_region: NavigationRegion2D
@export var navigation_angle: float = 70.0
@export var rebake_angle_threshold: float = 10.0

@onready var leaf: AnimatableBody2D = $Leaf
@onready var obstacle: NavigationObstacle2D = $Leaf/NavigationObstacle2D

var angular_velocity: float = 0.0

var last_baked_angle: float = 0.0
var navigation_dirty: bool = false

## Sounds (Sfx): it swings open from rest, flaps back through the frame, bangs against its stop,
## takes a hit, splinters. Quiet for a moment after each so a wobble doesn't chatter.
const SOUND_GAP := 0.22
var _sound_left: float = 0.0
var _still: bool = true

## A faint green on every doorway, so the way on reads at a glance (the exit's sign is brighter).
const GLOW_COLOR := Color(0.3, 1.0, 0.5)
const GLOW_ENERGY := 0.5
## How far (px) the green spills around the doorway.
const GLOW_REACH := 26.0
static var _glow_texture: GradientTexture2D


func _ready() -> void:
	health = max_health
	_add_glow()

	obstacle.avoidance_enabled = false
	obstacle.affect_navigation_mesh = false

	navigation_region = get_tree().get_first_node_in_group(
        "navigation_region"
	) as NavigationRegion2D


func _physics_process(delta: float) -> void:
	if is_destroyed:
		if navigation_dirty:
			rebake_after_destruction()
		return
	
	var angle = leaf.rotation_degrees
	_sound_left -= delta

	# Spring force towards closed position
	var spring_force = -angle * spring_strength

	# Damping reduces oscillation
	var damping_force = -angular_velocity * damping

	# Update angular velocity
	angular_velocity += (
		spring_force + damping_force
	) * delta

	angular_velocity = clampf(
		angular_velocity,
		-max_angular_velocity,
		max_angular_velocity
	)

	# Update door rotation
	var next_angle = angle + angular_velocity * delta

	# Limit maximum opening angle
	var speed := absf(angular_velocity)
	if _still and speed > 60.0:
		_door_sound("door_swing", linear_to_db(clampf(speed / 250.0, 0.4, 1.0)))
	elif signf(next_angle) != signf(angle) and angle != 0.0 and speed > 110.0:
		_door_sound("door_swing", linear_to_db(clampf(speed / 300.0, 0.25, 0.7)))
	_still = speed < 15.0

	if next_angle > max_open_angle:
		next_angle = max_open_angle
		if angular_velocity > 90.0:
			_sound_left = 0.0  # a bang isn't swallowed by the swing that led to it
			_door_sound("door_slam", linear_to_db(clampf(angular_velocity / max_angular_velocity, 0.35, 1.0)))
		angular_velocity = 0.0

	elif next_angle < -max_open_angle:
		next_angle = -max_open_angle
		if angular_velocity < -90.0:
			_sound_left = 0.0
			_door_sound("door_slam", linear_to_db(clampf(-angular_velocity / max_angular_velocity, 0.35, 1.0)))
		angular_velocity = 0.0

	# Stop small oscillations
	if absf(next_angle) < 0.1 and absf(angular_velocity) < 0.5:
		next_angle = 0.0
		angular_velocity = 0.0

	leaf.rotation_degrees = next_angle

	update_navigation()


func push_open(
	contact_position: Vector2,
	push_direction: Vector2,
	delta: float
) -> void:
	if is_destroyed:
		return
	
	var lever = contact_position - leaf.global_position

	var torque = lever.normalized().cross(
		push_direction.normalized()
	)

	# Transfer energy to the door
	angular_velocity += torque * push_force * delta

	angular_velocity = clampf(
		angular_velocity,
		-max_angular_velocity,
		max_angular_velocity
	)


func update_navigation() -> void:
	var angle = leaf.rotation_degrees
	var affects_navigation = absf(angle) >= navigation_angle

	if obstacle.affect_navigation_mesh != affects_navigation:
		obstacle.affect_navigation_mesh = affects_navigation
		navigation_dirty = true

	if affects_navigation:
		if absf(angle - last_baked_angle) >= rebake_angle_threshold:
			navigation_dirty = true

	if not navigation_dirty:
		return

	if not is_instance_valid(navigation_region):
		return

	if navigation_region.is_baking():
		return

	navigation_dirty = false
	last_baked_angle = angle

	navigation_region.bake_navigation_polygon()
	
func take_damage(damage: int) -> void:
	if is_destroyed:
		return

	print("Door HP before: ", health)
	print("Received damage: ", damage)

	health -= damage

	print("Door HP after: ", health)

	if health <= 0:
		is_destroyed = true
		_sound_left = 0.0
		_door_sound("door_break")
		destroy.call_deferred()
	else:
		_sound_left = 0.0
		_door_sound("door_hit")


func _door_sound(sound: String, volume_db := 0.0) -> void:
	if _sound_left > 0.0:
		return
	_sound_left = SOUND_GAP
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.play(sound, leaf.global_position if is_instance_valid(leaf) else global_position, volume_db)


func destroy() -> void:
	angular_velocity = 0.0

	spawn_debris()

	obstacle.affect_navigation_mesh = false

	leaf.queue_free()

	navigation_dirty = true
	
func rebake_after_destruction() -> void:
	if not is_instance_valid(navigation_region):
		return

	if navigation_region.is_baking():
		return

	navigation_dirty = false
	navigation_region.bake_navigation_polygon()

	queue_free()
	

func spawn_debris() -> void:
	if door_sprite.texture == null:
		return

	var source_rect: Rect2

	if door_sprite.region_enabled:
		source_rect = door_sprite.region_rect
	else:
		source_rect = Rect2(
			Vector2.ZERO,
			door_sprite.texture.get_size()
		)

	var piece_size = source_rect.size / Vector2(
		debris_columns,
		debris_rows
	)

	var sprite_rect = door_sprite.get_rect()
	var level = get_tree().current_scene

	for y in range(debris_rows):
		for x in range(debris_columns):
			var debris = DoorDebris.new()

			debris.texture = door_sprite.texture
			debris.region_enabled = true

			var offset = Vector2(x, y) * piece_size

			debris.region_rect = Rect2(
				source_rect.position + offset,
				piece_size
			)

			level.add_child(debris)

			var local_position = (
				sprite_rect.position
				+ offset
				+ piece_size * 0.5
			)

			debris.global_transform = door_sprite.global_transform

			debris.global_position = door_sprite.to_global(
				local_position
			)

			var direction: Vector2

			if impact_direction.is_zero_approx():
				direction = Vector2.from_angle(randf_range(0.0, TAU))
			else:
				var spread = deg_to_rad(debris_spread_angle)

				direction = impact_direction.rotated(randf_range(-spread, spread))

			debris.velocity = direction * randf_range(
				debris_min_speed,
				debris_max_speed
			)

			debris.angular_velocity = randf_range(
				-360.0,
				360.0
			)

			debris.z_index = 0


## The green: a soft light in the middle of the doorway, on the frame (not the leaf), so it stays
## put while the door swings and after it's smashed.
func _add_glow() -> void:
	if _glow_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = gradient
		_glow_texture.width = 64
		_glow_texture.height = 64
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
	var light := PointLight2D.new()
	light.name = "DoorGlow"
	light.texture = _glow_texture
	light.texture_scale = GLOW_REACH * 2.0 / 64.0
	light.color = GLOW_COLOR
	light.energy = GLOW_ENERGY
	light.height = 12.0
	light.position = Vector2(13, 0)  # the middle of the doorway (the leaf is 26 px from its hinge)
	add_child(light)
