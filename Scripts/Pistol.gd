class_name Pistol
extends Node2D

@export var is_enemy_weapon: bool = false

@export var damage: int = 1
@export var fire_cooldown: float = 0.2
@export var magazine_size: int = 6
@export var reload_time: float = 1.5
@export var bullet_spread: float = 0.0

@export var bullet_scene: PackedScene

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
	
	if not is_enemy_weapon:
		GameManager.start_combat()
	
	if ammo == 0:
		reload()


func reload() -> void:
	if is_reloading or ammo == magazine_size:
		return

	is_reloading = true

	print("Reloading...")

	await get_tree().create_timer(reload_time).timeout

	ammo = magazine_size
	is_reloading = false

	print("Reload complete! Ammo: ", ammo)
	
func spawn_bullet() -> void:
	var bullet: Bullet = bullet_scene.instantiate() as Bullet

	bullet.damage = damage
	var direction = muzzle.global_transform.x.normalized()

	var spread = deg_to_rad(bullet_spread)

	bullet.direction = direction.rotated(
		randf_range(-spread, spread)
	)

	bullet.collision_layer = 0
	bullet.collision_mask = 0

	# Oba projektily naráží do stěn
	bullet.set_collision_mask_value(1, true)
	bullet.set_collision_mask_value(3, true)
	bullet.set_collision_mask_value(9, true)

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

	# muzzle flash, light, tracer, casing, kick (Scripts/gun_fx.gd)
	GunFx.shot(self, muzzle, bullet, not is_enemy_weapon)
