class_name Pistol
extends Node2D

const COVER_MASK := 1 | 4 | 256
const PLAYER_SHOT_MASK := COVER_MASK | 8
const ENEMY_SHOT_MASK := COVER_MASK | 2 | 128
const HITSCAN_RANGE := 2000.0
const ENEMY_BULLET_SPEED_SCALE := 1.0 / 3.0

@export var is_enemy_weapon: bool = false

@export var damage: int = 1
@export var fire_cooldown: float = 0.2
@export var magazine_size: int = 6
@export var reload_time: float = 1.5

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

	if is_enemy_weapon and bullet_scene == null:
		return

	ammo -= 1
	cooldown_remaining = fire_cooldown

	if is_enemy_weapon:
		spawn_bullet()
	else:
		GameManager.start_combat()
		fire_hitscan()
	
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
	var bullet := bullet_scene.instantiate() as Bullet
	bullet.damage = damage
	bullet.speed *= ENEMY_BULLET_SPEED_SCALE
	bullet.direction = muzzle.global_transform.x.normalized()
	bullet.collision_layer = 1 << 5
	bullet.collision_mask = ENEMY_SHOT_MASK

	get_tree().current_scene.add_child(bullet)
	bullet.global_position = muzzle.global_position
	bullet.global_rotation = bullet.direction.angle()
	GunFx.shot(self, muzzle, bullet, false)


func fire_hitscan() -> void:
	var level := get_tree().current_scene
	var space := get_world_2d().direct_space_state
	var start := muzzle.global_position
	var direction := muzzle.global_transform.x.normalized()
	var end := start + direction * HITSCAN_RANGE

	# Cover between the player and the muzzle still blocks a shot.
	var cover := PhysicsRayQueryParameters2D.create(get_parent().global_position, start, COVER_MASK)
	cover.hit_from_inside = true
	var hit := space.intersect_ray(cover)
	if hit.is_empty():
		var ray := PhysicsRayQueryParameters2D.create(start, end, PLAYER_SHOT_MASK)
		ray.hit_from_inside = true
		hit = space.intersect_ray(ray)
		if not hit.is_empty():
			end = hit.position
		BulletTracer.hitscan(level, start, end)

	GunFx.shot(self, muzzle, null, true)
	if not hit.is_empty():
		Bullet.apply_hit(self, hit.collider, hit.position, direction, damage)
