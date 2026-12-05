
class_name Door
extends Node2D

@export_group("Door Physics")
@export var max_open_angle: float = 90.0
@export var push_force: float = 1500.0
@export var spring_strength: float = 12.0
@export var damping: float = 4.0
@export var max_angular_velocity: float = 300.0

@export_group("Navigation")
@export var navigation_region: NavigationRegion2D
@export var navigation_angle: float = 70.0
@export var rebake_angle_threshold: float = 10.0

@onready var leaf: AnimatableBody2D = $Leaf
@onready var obstacle: NavigationObstacle2D = $Leaf/NavigationObstacle2D

var angular_velocity: float = 0.0

var last_baked_angle: float = 0.0
var navigation_dirty: bool = false


func _ready() -> void:
	obstacle.avoidance_enabled = false
	obstacle.affect_navigation_mesh = false


func _physics_process(delta: float) -> void:
	var angle = leaf.rotation_degrees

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
	if next_angle > max_open_angle:
		next_angle = max_open_angle
		angular_velocity = 0.0

	elif next_angle < -max_open_angle:
		next_angle = -max_open_angle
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
