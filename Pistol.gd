class_name Pistol
extends Node2D

signal shot_fired

@export var is_enemy_weapon: bool = false

@export var damage: int = 1
@export var fire_cooldown: float = 0.2
@export var magazine_size: int = 6
@export var reload_time: float = 1.5

@export var bullet_scene: PackedScene
@export var bullet_speed: float = 1000.0
## Random spread in degrees each side of the aim. Enemies use it so their shots can miss.
@export var spread_degrees: float = 0.0

@onready var muzzle: Marker2D = $Muzzle

var ammo: int
var cooldown_remaining: float = 0.0
var is_reloading: bool = false


func _ready() -> void:
	ammo = magazine_size


func _process(delta: float) -> void:
	cooldown_remaining = maxf(0.0, cooldown_remaining - delta)


func shoot() -> void:
	if is_reloading:
		return

	if cooldown_remaining > 0.0:
		return

	if ammo <= 0:
		return

	if bullet_scene == null:
		return

	ammo -= 1
	cooldown_remaining = fire_cooldown

	spawn_bullet()
	shot_fired.emit()

	if ammo == 0:
		reload()


func reload() -> void:
	if is_reloading or ammo == magazine_size:
		return

	is_reloading = true

	# A timer callback instead of await: if the gun is freed while reloading
	# (its owner died), the callback is simply dropped.
	get_tree().create_timer(reload_time).timeout.connect(_finish_reload)


func _finish_reload() -> void:
	ammo = magazine_size
	is_reloading = false


func spawn_bullet() -> void:
	var bullet: Bullet = bullet_scene.instantiate() as Bullet

	bullet.damage = damage
	bullet.speed = bullet_speed
	var spread := deg_to_rad(randf_range(-spread_degrees, spread_degrees))
	bullet.direction = muzzle.global_transform.x.normalized().rotated(spread)

	bullet.collision_layer = 0
	bullet.collision_mask = 0

	# Oba projektily naráží do stěn
	bullet.set_collision_mask_value(1, true)
	bullet.set_collision_mask_value(3, true)

	if is_enemy_weapon:
		bullet.set_collision_layer_value(6, true)
		bullet.set_collision_mask_value(2, true)
		bullet.set_collision_mask_value(8, true)
	else:
		bullet.set_collision_layer_value(5, true)
		bullet.set_collision_mask_value(4, true)

	get_tree().current_scene.add_child(bullet)

	bullet.global_position = muzzle.global_position
	bullet.global_rotation = bullet.direction.angle()
