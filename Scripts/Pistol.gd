class_name Pistol
extends Node2D
## A gun: every enemy's pistol, and the player's pistol, SMG and shotgun (Scenes/SMG.tscn and
## Scenes/Shotgun.tscn are this scene with other settings). The defaults are the plain pistol.
##   - shoot() fires one shot if it can (not reloading, cooled down, ammo left) and returns true.
##     Automatic guns (the SMG) are fired every frame the trigger is held; the cooldown sets the rate.
##   - A shot is `pellets` bullets: the shotgun's fan out evenly over spread_degrees.
##   - Reloads by itself when the magazine runs dry.
## GunFx (Scripts/gun_fx.gd) adds the juice for each `kind` of gun.

@export var is_enemy_weapon: bool = false

@export var damage: int = 1
@export var fire_cooldown: float = 0.2
@export var magazine_size: int = 6
## Spare rounds beyond the magazine: reloads take from them. -1 = endless (the pistol).
@export var reserve_max: int = -1
@export var reload_time: float = 1.5

@export var bullet_scene: PackedScene

@export_group("Kind")
## Which gun this is. Picks its juice (GunFx), its slot (1 pistol, 2 SMG, 3 shotgun) and its pickup.
@export_enum("pistol", "smg", "shotgun") var kind: String = "pistol"
## Its name in the HUD.
@export var display_name: String = "Pistol"
## Keeps firing while the trigger is held.
@export var automatic: bool = false
## Bullets per shot (the shotgun's pellets).
@export var pellets: int = 1
## The pellets fan out evenly over this angle (degrees).
@export var spread_degrees: float = 0.0
## A random extra angle on every bullet, up to this either way (degrees).
@export var inaccuracy_degrees: float = 0.0
## Bullet speed, random between x and y (px/s). Zero: the bullet scene's own speed.
@export var bullet_speed: Vector2 = Vector2.ZERO
## How long its bullets fly (s), so the shotgun's pellets don't carry far. Zero: the bullet's own.
@export var bullet_lifetime: float = 0.0
## How hard a shot shoves the shooter back (px/s). The player takes it (PlayerController.recoil).
@export var recoil_push: float = 0.0
## The player's body drawn holding this gun (CharacterLook.show_body). Empty: the player's default.
@export var player_body: Texture2D
## The player's body while reloading this gun: 64 px frames side by side, played along the reload
## (reload_frame()). Pistol / SMG: tilt in, mag out, new mag, slam, rack, back. Shotgun: tilt in,
## shell, push (these two again for every shell missing), pump back, pump forward.
@export var player_reload_body: Texture2D

@onready var muzzle: Marker2D = $Muzzle

var ammo: int
var reserve: int = -1
var cooldown_remaining: float = 0.0
var is_reloading: bool = false
## Seconds left until the reload is done.
var reload_left: float = 0.0
## The frames of reload_body this reload goes through, in order (the shotgun's depend on the shells
## missing), and how far it has got (fires the clicks, sparks and pump as it goes).
var _reload_steps: Array[int] = []
var _reload_step: int = -1


func _ready() -> void:
	ammo = magazine_size
	reserve = reserve_max


func _process(delta: float) -> void:
	# An automatic gun keeps the rest of a frame for the next shot, so it fires at its real rate
	# whatever the frame rate is.
	cooldown_remaining = maxf(-1.0 / 60.0 if automatic else 0.0, cooldown_remaining - delta)
	if is_reloading:
		reload_left -= delta
		_advance_reload()
		if reload_left <= 0.0:
			var take := magazine_size - ammo if reserve < 0 else mini(magazine_size - ammo, reserve)
			ammo += take
			if reserve >= 0:
				reserve -= take
			is_reloading = false
			reload_left = 0.0


## Fires one shot if it can. True if it fired.
func shoot() -> bool:
	if is_reloading:
		return false

	if cooldown_remaining > 0.0:
		return false

	if ammo <= 0:
		return false

	if bullet_scene == null:
		return false

	ammo -= 1
	cooldown_remaining = fire_cooldown + minf(cooldown_remaining, 0.0)

	var bullets: Array[Node2D] = []
	var spread := deg_to_rad(spread_degrees)
	for i in pellets:
		var angle := 0.0
		if pellets > 1:
			angle = lerpf(-spread / 2.0, spread / 2.0, float(i) / (pellets - 1))
		if inaccuracy_degrees > 0.0:
			angle += deg_to_rad(randf_range(-inaccuracy_degrees, inaccuracy_degrees))
		bullets.append(spawn_bullet(angle))

	# muzzle flash, light, tracers, casing, kick (Scripts/gun_fx.gd)
	GunFx.shot(self, muzzle, bullets, not is_enemy_weapon)

	if not is_enemy_weapon:
		GameManager.start_combat()
		# the enemies within earshot come to see (Enemy.hear)
		# (from the shooter, not the muzzle: against a wall the muzzle pokes into it)
		if is_inside_tree():
			var shooter := get_parent() as Node2D
			Enemy.hear_shot(get_tree(), shooter.global_position if shooter else muzzle.global_position)

	if ammo == 0:
		reload()
	return true


func reload() -> void:
	if is_reloading or ammo == magazine_size or reserve == 0:
		return
	is_reloading = true
	reload_left = reload_time
	_reload_steps = reload_steps(magazine_size - ammo if reserve < 0 else mini(magazine_size - ammo, reserve))
	_reload_step = -1
	# the empty mag drops out and stays on the floor (the shotgun has none)
	if kind != "shotgun" and is_inside_tree():
		GunFx.drop_mag(self)


## The reload_body frames for a reload with `missing` rounds to load.
func reload_steps(missing: int) -> Array[int]:
	var steps: Array[int] = [0]
	if kind == "shotgun":
		for i in maxi(missing, 1):
			steps.append_array([1, 2])  # hand brings a shell, pushes it in
		steps.append_array([3, 4])  # pump
	else:
		steps.append_array([1, 2, 3, 4, 5])
	return steps


## The frame of player_reload_body to show now, -1 when not reloading.
func reload_frame() -> int:
	if not is_reloading or _reload_steps.is_empty():
		return -1
	var i := mini(int(reload_progress() * _reload_steps.size()), _reload_steps.size() - 1)
	return _reload_steps[i]


## Steps the reload on with its progress: the click as the new mag goes in, a spark per shell, the
## pump's kick. Only the player's guns; an enemy's reload is just the dropped mag.
func _advance_reload() -> void:
	if _reload_steps.is_empty():
		return
	var now := mini(int(reload_progress() * _reload_steps.size()), _reload_steps.size() - 1)
	while _reload_step < now:
		_reload_step += 1
		if is_enemy_weapon or not is_inside_tree():
			continue
		var f := _reload_steps[_reload_step]
		if kind == "shotgun":
			if f == 2:
				GunFx.shell_in(self)
			elif f == 3:
				GunFx.pump(self)
		elif f == 3:
			GunFx.mag_in(self)
		elif f == 4:
			GunFx.rack(self)


## Stops a reload that is under way (the gun was put away). The magazine stays as it was.
func cancel_reload() -> void:
	is_reloading = false
	reload_left = 0.0
	_reload_steps.clear()
	_reload_step = -1


## How far the reload is (0..1), 1 when not reloading.
func reload_progress() -> float:
	if not is_reloading or reload_time <= 0.0:
		return 1.0
	return clampf(1.0 - reload_left / reload_time, 0.0, 1.0)


## Full magazine, no reload (a fresh gun picked up).
func refill() -> void:
	cancel_reload()
	ammo = magazine_size
	reserve = reserve_max


## Out of everything: an empty magazine and no spare rounds (never for an endless gun).
func is_spent() -> bool:
	return reserve == 0 and ammo <= 0


func spawn_bullet(angle_offset: float = 0.0) -> Bullet:
	var bullet: Bullet = bullet_scene.instantiate() as Bullet

	bullet.damage = damage
	bullet.direction = muzzle.global_transform.x.normalized().rotated(angle_offset)
	if bullet_speed != Vector2.ZERO:
		bullet.speed = randf_range(bullet_speed.x, bullet_speed.y)
	if bullet_lifetime > 0.0:
		bullet.lifetime = bullet_lifetime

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

	bullet.global_position = _spawn_point(bullet.collision_mask)
	bullet.global_rotation = bullet.direction.angle()
	return bullet


## Where a bullet starts: the muzzle, unless something it would hit is between the shooter and the
## muzzle (pressed against a wall or a prop the muzzle pokes through it). Then just in front of that,
## so the bullet hits it instead of flying on from the other side.
func _spawn_point(mask: int) -> Vector2:
	var to := muzzle.global_position
	var shooter := get_parent() as Node2D
	if shooter == null or not is_inside_tree():
		return to
	var from := shooter.global_position
	if from.distance_squared_to(to) < 0.01:
		return to
	var query := PhysicsRayQueryParameters2D.create(from, to, mask)
	if shooter is CollisionObject2D:
		query.exclude = [(shooter as CollisionObject2D).get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return (hit.position as Vector2) - from.direction_to(to)
