class_name PlayerController
extends CharacterBody2D

signal hp_changed(hp: int, max_hp: int)
signal died
signal dashed

## What a punch can hit: walls and breakables (layer 1) and Chasers (layer 4).
const MELEE_MASK := 1 | 8
## Chaser bodies and the Shield Chaser's shield (layer 4).
const ENEMY_MASK := 8

@export var move_speed: float = 300.0
@export var max_hp: int = 3
## After a hit the player can't be hit again for this long (Damage Recovery in the design doc).
@export var damage_recovery: float = 0.4
## Seconds between dying and the restart.
@export var restart_delay: float = 1.5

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

@onready var pistol: Pistol = $Pistol
@onready var sprite: Sprite2D = $Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D

var hp: int
var is_dead: bool = false
## "shot" or "captured" once the player is dead.
var death_reason: String = ""
## The honeypot while the player carries it, otherwise null. Set by the Honeypot.
var carried_pot: Honeypot = null
var recovery_left: float = 0.0
var dash_left: float = 0.0
var dash_cooldown_left: float = 0.0
var invulnerable_left: float = 0.0
var dash_direction: Vector2 = Vector2.RIGHT
var melee_cooldown_left: float = 0.0
var _trail_wait: float = 0.0
var _flash_tween: Tween


func _ready() -> void:
	hp = max_hp
	add_to_group("player")
	pistol.shot_fired.connect(_on_pistol_shot_fired)


func _physics_process(delta: float) -> void:
	recovery_left = maxf(0.0, recovery_left - delta)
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
	handle_pot()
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
		dashed.emit()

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


## Hold RMB (or Shift on a touchpad) to raise the pot. While it is raised the gun is put away.
func handle_pot() -> void:
	if carried_pot:
		carried_pot.set_raised(Input.is_action_pressed("RaisePot"))
	pistol.visible = not is_pot_raised()


func is_pot_raised() -> bool:
	return carried_pot != null and carried_pot.is_raised


func handle_attack() -> void:
	if Input.is_action_just_pressed("Shoot"):
		if is_pot_raised():
			carried_pot.throw_to(get_global_mouse_position())
		else:
			pistol.shoot()

	if Input.is_action_just_pressed("Reload") and not is_pot_raised():
		pistol.reload()

	# The raised pot takes both hands.
	if Input.is_action_just_pressed("Melee") and melee_cooldown_left <= 0.0 and not is_pot_raised():
		punch()


## E: hits whatever is right in front of the player. A shield or a wall in the way takes the hit.
func punch() -> void:
	melee_cooldown_left = melee_cooldown
	var arc := deg_to_rad(melee_arc_degrees)
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	SwingEffect.spawn(level, global_position, rotation, melee_reach, arc, Color(1, 1, 1, 0.8), 0.12)
	for target in Melee.swing(get_world_2d(), global_position, rotation, melee_reach, arc,
			MELEE_MASK, [get_rid()]):
		target.take_damage(melee_damage)


## True if a living Chaser or a shield is touching the player (within `margin` pixels).
## Dead Chasers don't count: they lose their collision layer.
func is_touching_enemy(margin: float = 2.0) -> bool:
	var circle := CircleShape2D.new()
	circle.radius = (body_shape.shape as CircleShape2D).radius * global_scale.x + margin
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = ENEMY_MASK
	query.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## Called by bullets (and later melee) that hit the player.
func take_damage(amount: int) -> void:
	if is_dead or recovery_left > 0.0 or invulnerable_left > 0.0:
		return

	hp = maxi(0, hp - amount)
	recovery_left = damage_recovery
	hp_changed.emit(hp, max_hp)
	_flash(Color(1.0, 0.3, 0.3))

	if hp == 0:
		die("shot")


## Called by the medkit.
func heal(amount: int) -> void:
	if is_dead:
		return

	hp = mini(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)
	_flash(Color(0.4, 1.0, 0.4))


func die(reason: String = "shot") -> void:
	if is_dead:
		return
	is_dead = true
	death_reason = reason
	velocity = Vector2.ZERO
	set_physics_process(false)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = Color(0.35, 0.35, 0.35)
	died.emit()
	# No checkpoints yet, so restart the whole level.
	get_tree().create_timer(restart_delay).timeout.connect(get_tree().reload_current_scene)


## The first shot turns every Chaser hostile and starts the alarm (design doc, Basic run).
func _on_pistol_shot_fired() -> void:
	get_tree().call_group("chasers", "alert")
	get_tree().call_group("alarm", "set_on", true)


## A fading copy of the player left behind during a dash.
func _spawn_trail_ghost() -> void:
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.modulate = Color(0.55, 0.8, 1.0, 0.45)
	ghost.z_index = -1
	level.add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)


func _flash(color: Color) -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = color
	_flash_tween = create_tween()
	_flash_tween.tween_property(sprite, "modulate", Color.WHITE, 0.25)
