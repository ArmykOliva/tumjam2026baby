class_name Chaser
extends CharacterBody2D
## Base for every enemy. A Chaser is peaceful until alert() is called (the player's first shot,
## or a Chaser getting hit), then it stays hostile. The enemy types fill in _hostile().
##
## Each Chaser scene needs: Sprite2D, Pistol (with is_enemy_weapon on) and NavigationAgent2D.
## The level needs a NavigationRegion2D so they can walk around walls.

signal died(chaser: Chaser)

enum State { PEACEFUL, HOSTILE, DEAD }

## Walls block sight. Low furniture (layer 3) doesn't.
const SIGHT_MASK := 1

@export var max_hp: int = 3
@export var move_speed: float = 70.0
## How fast it turns to aim, in radians per second. Slow turning lets the player flank it.
@export var turn_speed: float = 5.0
@export var sight_range: float = 450.0
## How long it has to see the player before it fires, so it never shoots on the first frame.
@export var reaction_time: float = 0.35

var hp: int
var state: State = State.PEACEFUL
var player: PlayerController
var sees_player: bool = false
var seen_for: float = 0.0

@onready var nav: NavigationAgent2D = $NavigationAgent2D
@onready var weapon: Pistol = $Pistol
@onready var sprite: Sprite2D = $Sprite2D

var _flash_tween: Tween


func _ready() -> void:
	hp = max_hp
	add_to_group("chasers")


func _physics_process(delta: float) -> void:
	player = get_tree().get_first_node_in_group("player") as PlayerController

	if player == null or player.is_dead:
		velocity = Vector2.ZERO
		_on_no_target()
	else:
		sees_player = can_see(player.global_position)
		seen_for = seen_for + delta if sees_player else 0.0
		if state == State.PEACEFUL:
			_peaceful(delta)
		else:
			_hostile(delta)

	move_and_slide()


## Before the fight: stand still and keep an eye on the player.
func _peaceful(delta: float) -> void:
	velocity = Vector2.ZERO
	if sees_player:
		turn_toward(player.global_position, delta, turn_speed * 0.3)


## Override in each enemy type.
func _hostile(_delta: float) -> void:
	pass


## Override to clean up (for example hide the sniper laser) when there is nobody to fight.
func _on_no_target() -> void:
	pass


## Override to clean up when this Chaser dies.
func _on_died() -> void:
	pass


func alert() -> void:
	if state == State.PEACEFUL:
		state = State.HOSTILE


## Called by bullets (and later melee and the honeypot) that hit this Chaser.
func take_damage(amount: int) -> void:
	if state == State.DEAD:
		return

	hp -= amount
	flash(sprite)
	get_tree().call_group("chasers", "alert")

	if hp <= 0:
		die()


func die() -> void:
	state = State.DEAD
	remove_from_group("chasers")
	velocity = Vector2.ZERO
	set_physics_process(false)
	# The body stays as a corpse that bullets and people pass through.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	z_index = -1
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = Color(0.25, 0.25, 0.25)
	weapon.queue_free()
	_on_died()
	died.emit(self)


## True if no wall is between this Chaser and the target, and the target is in sight range.
func can_see(target: Vector2) -> bool:
	if global_position.distance_to(target) > sight_range:
		return false
	var query := PhysicsRayQueryParameters2D.create(global_position, target, SIGHT_MASK)
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Turns toward the target. Returns true once it is aimed at it.
func turn_toward(target: Vector2, delta: float, speed: float = turn_speed) -> bool:
	var wanted := global_position.direction_to(target).angle()
	rotation = rotate_toward(rotation, wanted, speed * delta)
	return absf(angle_difference(rotation, wanted)) < deg_to_rad(6.0)


## Walks toward the target along the navigation mesh. Call it every frame.
func move_to(target: Vector2) -> void:
	if nav.target_position.distance_to(target) > 6.0:
		nav.target_position = target
	if nav.is_navigation_finished():
		velocity = Vector2.ZERO
		return
	velocity = global_position.direction_to(nav.get_next_path_position()) * move_speed


func hold_still() -> void:
	velocity = Vector2.ZERO


## Shoots if it is aimed, sees the player and has seen them for at least reaction_time.
func try_shoot(aimed: bool) -> void:
	if aimed and sees_player and seen_for >= reaction_time:
		weapon.shoot()


func flash(item: CanvasItem) -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	item.modulate = Color(1.0, 0.35, 0.35)
	_flash_tween = create_tween()
	_flash_tween.tween_property(item, "modulate", Color.WHITE, 0.2)
