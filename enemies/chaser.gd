class_name Chaser
extends CharacterBody2D
## Base for every enemy. A Chaser is peaceful until alert() is called (the player's first shot,
## or a Chaser getting hit), then it stays hostile. The enemy types fill in _hostile().
##
## Up close, any hostile Chaser punches instead (see _melee). Some are sent to block the way to
## the exit (see ChaserSquad).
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

@export_group("Melee")
## When the player comes this close (centre to centre), the Chaser stops and hits instead of shooting.
@export var melee_range: float = 24.0
## The visible wind-up before the hit lands. Long enough to dash or step away.
@export var melee_windup: float = 0.35
@export var melee_cooldown: float = 1.0
@export var melee_damage: int = 1
@export var melee_arc_degrees: float = 100.0

var hp: int
var state: State = State.PEACEFUL
var player: PlayerController
var sees_player: bool = false
var seen_for: float = 0.0

@onready var nav: NavigationAgent2D = $NavigationAgent2D
@onready var weapon: Pistol = $Pistol
@onready var sprite: Sprite2D = $Sprite2D

var _flash_tween: Tween
var _melee_left: float = 0.0
var _melee_cooldown_left: float = 0.0
var _windup_fx: SwingEffect


func _ready() -> void:
	hp = max_hp
	add_to_group("chasers")


func _physics_process(delta: float) -> void:
	player = get_tree().get_first_node_in_group("player") as PlayerController
	_melee_cooldown_left = maxf(0.0, _melee_cooldown_left - delta)

	if player == null or player.is_dead:
		velocity = Vector2.ZERO
		_cancel_melee()
		_on_no_target()
	else:
		sees_player = can_see(player.global_position)
		seen_for = seen_for + delta if sees_player else 0.0
		var pot := Honeypot.find(get_tree())
		if pot and pot.is_raised:
			_cancel_melee()
			_surround(delta, pot)
		elif state == State.PEACEFUL:
			_peaceful(delta)
		elif _melee_left > 0.0 or _wants_melee():
			_melee(delta)
		else:
			var spot := ChaserSquad.block_spot(self)
			if spot != Vector2.INF:
				_block(delta, spot)
			else:
				_hostile(delta)

	move_and_slide()


## Before the fight: stand still and keep an eye on the player. Once the player has the pot,
## aim at them and wait for the first shot.
func _peaceful(delta: float) -> void:
	velocity = Vector2.ZERO
	if sees_player:
		var speed := turn_speed if player.carried_pot else turn_speed * 0.3
		turn_toward(player.global_position, delta, speed)


## The player raised the pot: hold fire and take a spot around them, blocking the way out.
func _surround(delta: float, pot: Honeypot) -> void:
	_on_hold_fire()
	var spot := pot.surround_point(self)
	if global_position.distance_to(spot) > 6.0:
		move_to(spot)
		velocity *= 1.3
	else:
		hold_still()
	turn_toward(player.global_position, delta)


## The player is close: stop, wind up (shown as a filling wedge), then hit. Up close the
## Chaser only punches, it doesn't shoot.
func _melee(delta: float) -> void:
	hold_still()
	_on_hold_fire()
	turn_toward(player.global_position, delta)
	var arc := deg_to_rad(melee_arc_degrees)

	if _melee_left <= 0.0:
		if _melee_cooldown_left > 0.0:
			return  # between swings
		_melee_left = melee_windup
		_windup_fx = SwingEffect.spawn(self, global_position, rotation, melee_range, arc,
			Color(1.0, 0.3, 0.3), melee_windup, true)
		return

	_melee_left -= delta
	if _melee_left > 0.0:
		return

	_melee_left = 0.0
	_melee_cooldown_left = melee_cooldown
	SwingEffect.spawn(self, global_position, rotation, melee_range, arc, Color(1.0, 0.3, 0.3, 0.8), 0.12)
	# The player can step out of reach or behind the Chaser during the wind-up.
	var to_player := player.global_position - global_position
	var in_reach := to_player.length() <= melee_range + 4.0
	var in_front := absf(angle_difference(rotation, to_player.angle())) <= arc / 2.0 + 0.2
	if in_reach and in_front and can_see(player.global_position):
		player.take_damage(melee_damage)


func _wants_melee() -> bool:
	return sees_player and global_position.distance_to(player.global_position) <= melee_range


func _cancel_melee() -> void:
	_melee_left = 0.0
	if is_instance_valid(_windup_fx):
		_windup_fx.queue_free()


## The squad picked this Chaser to stand between the player and the exit (see ChaserSquad).
## It holds that spot and shoots from there.
func _block(delta: float, spot: Vector2) -> void:
	_on_hold_fire()
	if global_position.distance_to(spot) > 8.0:
		move_to(spot)
	else:
		hold_still()
	try_shoot(turn_toward(player.global_position, delta))


## Whether the squad may send this Chaser to block the way to the exit.
func blocks_exit() -> bool:
	return true


## Override in each enemy type.
func _hostile(_delta: float) -> void:
	pass


## Override to clean up (for example hide the sniper laser) when there is nobody to fight.
func _on_no_target() -> void:
	pass


## Override to stop an attack in progress (for example the sniper's aim) when told to hold fire.
func _on_hold_fire() -> void:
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
	_cancel_melee()
	# The body stays as a corpse that bullets and people pass through.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	z_index = -1
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = Color(0.25, 0.25, 0.25)
	sprite.self_modulate = Color.WHITE
	weapon.queue_free()
	_on_died()
	died.emit(self)


## The pot is raised for too long: jump onto the player.
func jump_at(target: Vector2) -> void:
	set_physics_process(false)
	_cancel_melee()
	_on_hold_fire()
	var stop := target - global_position.direction_to(target) * 9.0
	var tween := create_tween()
	tween.tween_property(self, "global_position", stop, 0.2).set_ease(Tween.EASE_OUT)


## Tints the Chaser while the pot's splash would hit it.
func set_targeted(targeted: bool) -> void:
	sprite.self_modulate = Color(1.0, 0.8, 0.3) if targeted else Color.WHITE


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
