class_name PlayerController
extends CharacterBody2D

@export var move_speed: float = 300.0

@onready var pistol: Pistol = $Pistol
@onready var sprite: Sprite2D = $Sprite2D

@export var max_health: int = 5

## What a punch can hit: walls and breakables (layer 1) and enemies (Enemy.tscn uses value 4,
## the enemies layer is 8).
const MELEE_MASK := 1 | 4 | 8

@export_group("Dash")
@export var dash_speed_multiplier: float = 3.0
@export var dash_time: float = 0.25
@export var dash_invulnerable_time: float = 0.3
@export var dash_cooldown: float = 5.0

@export_group("Melee")
@export var melee_damage: int = 1
## How far the punch reaches from the player's centre, in pixels.
@export var melee_reach: float = 28.0
@export var melee_arc_degrees: float = 100.0
@export var melee_cooldown: float = 0.35

var health: int
var is_dead: bool = false

var dash_left: float = 0.0
var dash_cooldown_left: float = 0.0
var invulnerable_left: float = 0.0
var dash_direction: Vector2 = Vector2.RIGHT
var melee_cooldown_left: float = 0.0
var _trail_wait: float = 0.0

func _ready() -> void:
	health = max_health

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	invulnerable_left = maxf(0.0, invulnerable_left - delta)
	melee_cooldown_left = maxf(0.0, melee_cooldown_left - delta)

	handle_dash(delta)
	if is_dashing():
		velocity = dash_direction * move_speed * dash_speed_multiplier
	else:
		handle_movement()
	handle_rotation()
	move_and_slide()
	handle_door_collisions(velocity, delta)
	handle_attack()


func handle_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"MoveLeft",
		"MoveRight",
		"MoveUp",
        "MoveDown"
	)

	velocity = direction * move_speed


## Space: a short burst of speed in the movement direction (or toward the cursor when standing
## still). The player can't be hurt during it.
func handle_dash(delta: float) -> void:
	if Input.is_action_just_pressed("Dash") and dash_cooldown_left <= 0.0:
		var direction := Input.get_vector("MoveLeft", "MoveRight", "MoveUp", "MoveDown")
		dash_direction = direction.normalized() if direction != Vector2.ZERO else Vector2.from_angle(rotation)
		dash_left = dash_time
		dash_cooldown_left = dash_cooldown
		invulnerable_left = dash_invulnerable_time
		_trail_wait = 0.0

	if dash_left > 0.0:
		dash_left -= delta
		_trail_wait -= delta
		if _trail_wait <= 0.0:
			_trail_wait = 0.03
			_spawn_trail_ghost()

	# See-through while invulnerable.
	sprite.self_modulate.a = 0.5 if invulnerable_left > 0.0 else 1.0


func is_dashing() -> bool:
	return dash_left > 0.0


func handle_rotation() -> void:
	look_at(get_global_mouse_position())


func handle_attack() -> void:
	if Input.is_action_just_pressed("Shoot"):
		pistol.shoot()

	if Input.is_action_just_pressed("Reload"):
		pistol.reload()

	if Input.is_action_just_pressed("Melee") and melee_cooldown_left <= 0.0:
		punch()


## E: hits whatever is right in front of the player. A wall in the way takes the hit.
func punch() -> void:
	melee_cooldown_left = melee_cooldown
	var arc := deg_to_rad(melee_arc_degrees)
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	SwingEffect.spawn(level, global_position, rotation, melee_reach, arc, Color(1, 1, 1, 0.8), 0.12)
	var blood := BloodSystem.find(self)
	for target in Melee.swing(get_world_2d(), global_position, rotation, melee_reach, arc,
			MELEE_MASK, [get_rid()]):
		if blood and target is Node2D:
			blood.hit(target, (target as Node2D).global_position, Vector2.from_angle(rotation), melee_damage)
		target.take_damage(melee_damage)


func take_damage(damage: int) -> void:
	if is_dead or invulnerable_left > 0.0:
		return

	health -= damage

	if health <= 0:
		die()


## Medkits call this.
func heal(amount: int) -> void:
	if is_dead:
		return
	health = mini(max_health, health + amount)


func die() -> void:
	is_dead = true
	velocity = Vector2.ZERO

	print("Player died!")

	queue_free()


## A fading copy of the player left behind during a dash.
func _spawn_trail_ghost() -> void:
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.modulate = Color(0.55, 0.8, 1.0, 0.45)
	# right under the player, so it draws above the floor and the blood
	if get_parent():
		get_parent().add_child(ghost)
		get_parent().move_child(ghost, get_index())
	else:
		level.add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)
	
func handle_door_collisions(
	intended_velocity: Vector2,
	delta: float
) -> void:

	if intended_velocity.is_zero_approx():
		return

	for i in range(get_slide_collision_count()):
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()

		if collider is AnimatableBody2D:
			var door = collider.get_parent()

			if door is Door:
				if intended_velocity.dot(collision.get_normal()) < 0:
					door.push_open(
						collision.get_position(),
						intended_velocity,
						delta
					)
