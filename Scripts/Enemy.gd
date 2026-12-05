class_name Enemy
extends CharacterBody2D

enum State {
	PEACEFUL,
	IDLE,
	CHASE,
	ATTACK,
	DEAD
}

@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D

@export_group("Navigation")
@export var path_update_interval: float = 0.2

var path_update_remaining: float = 0.0
var has_navigation_target: bool = false

@export var move_speed: float = 180.0
@export var detection_range: float = 400.0
@export var attack_range: float = 250.0
@export var max_health: int = 3
## Continuous line of sight needed before this enemy can fire.
@export_range(0.01, 2.0, 0.01) var reaction_time: float = 0.5

@onready var pistol: Pistol = $Pistol
@onready var raycast: RayCast2D = $RayCast2D

var current_state: State = State.PEACEFUL
var player: Node2D
var health: int
var sees_player: bool = false
var seen_for: float = 0.0

var _awareness: AwarenessIndicator


func _ready() -> void:
	health = max_health
	_awareness = AwarenessIndicator.new()
	_awareness.name = "AwarenessIndicator"
	_awareness.material = BulletTracer.flat()
	_awareness.z_index = 25
	_awareness.hide()
	add_child(_awareness)
	add_to_group("enemies")  # the honeypot looks for enemies here

	player = get_tree().get_first_node_in_group("player") as Node2D
	
	GameManager.combat_started.connect(_on_combat_started)

	if GameManager.is_combat_active:
		_on_combat_started()


func _physics_process(delta: float) -> void:
	if current_state == State.DEAD:
		return

	if not is_instance_valid(player):
		_update_awareness(false, delta)
		return

	# The player raised the honeypot: everyone holds fire and closes in (Honeypot.gd). Only once
	# they're hostile: before the first shot or throw they leave him alone.
	var pot := Honeypot.find(get_tree())
	if pot and pot.is_raised and GameManager.is_combat_active:
		_update_awareness(false, delta)
		handle_surround(delta, pot)
		move_and_slide()
		return

	_update_awareness(GameManager.is_combat_active and can_see_player(), delta)
	match current_state:
		State.PEACEFUL:
			handle_peaceful()

		State.IDLE:
			handle_idle()

		State.CHASE:
			handle_chase(delta)

		State.ATTACK:
			handle_attack()

	var intended_velocity = velocity

	move_and_slide()
	handle_door_collisions(intended_velocity, delta)
	if _awareness.visible:
		_awareness.global_transform = Transform2D(0.0, global_position + Vector2(0, -21))


func _update_awareness(visible_target: bool, delta: float) -> void:
	sees_player = visible_target
	seen_for = minf(seen_for + delta, reaction_time) if sees_player else 0.0
	_awareness.set_progress(1.0 if has_spotted_player() else seen_for / reaction_time)


func has_spotted_player() -> bool:
	return sees_player and (seen_for >= reaction_time or is_equal_approx(seen_for, reaction_time))


func handle_idle() -> void:
	velocity = Vector2.ZERO

	if sees_player:
		current_state = State.CHASE
		
		
func handle_peaceful() -> void:
	velocity = Vector2.ZERO
	# Once the player has the pot, they aim at him and wait for the first shot.
	if (player as PlayerController).carried_pot and can_see_player():
		look_at(player.global_position)


## The pot is raised: hold fire, come at the player and surround him. Touching him captures him.
func handle_surround(delta: float, pot: Honeypot) -> void:
	navigate_to(pot.surround_point(self), move_speed * 1.3, delta)
	# The walkable area stops short of walls and furniture, and he can stand just off it (in a
	# doorway, against a desk). Past the end of the path, walk straight at him.
	if velocity == Vector2.ZERO:
		velocity = global_position.direction_to(player.global_position) * move_speed * 1.3
	look_at(player.global_position)


## The capture: jump onto the player.
func jump_at(target: Vector2) -> void:
	set_physics_process(false)
	_awareness.hide()
	var stop := target - global_position.direction_to(target) * 9.0
	create_tween().tween_property(self, "global_position", stop, 0.2).set_ease(Tween.EASE_OUT)


func handle_chase(delta: float) -> void:
	var distance = global_position.distance_to(
		player.global_position
	)

	if distance <= attack_range and sees_player:
		velocity = Vector2.ZERO
		has_navigation_target = false
		current_state = State.ATTACK
		return

	navigate_to(player.global_position, move_speed, delta)


func handle_attack() -> void:
	velocity = Vector2.ZERO

	look_at(player.global_position)

	var distance = global_position.distance_to(
		player.global_position
	)

	if distance > attack_range or not sees_player:
		current_state = State.CHASE
		return

	if has_spotted_player():
		pistol.shoot()


func can_see_player() -> bool:
	var distance = global_position.distance_to(
		player.global_position
	)

	if distance > detection_range:
		return false

	raycast.target_position = raycast.to_local(
		player.global_position
	)

	raycast.force_raycast_update()

	return raycast.get_collider() == player


func take_damage(damage: int) -> void:
	if current_state == State.DEAD:
		return

	health -= damage

	if health <= 0:
		die()


func die() -> void:
	current_state = State.DEAD
	GameManager.enemy_killed(self)  # the secret ending needs nobody dead; the replay records it
	velocity = Vector2.ZERO
	queue_free()
	
func _on_combat_started() -> void:
	if current_state == State.PEACEFUL:
		current_state = State.IDLE
		
		
func navigate_to(
	target: Vector2,
	speed: float,
	delta: float
) -> void:

	if NavigationServer2D.map_get_iteration_id(
		navigation_agent.get_navigation_map()
	) == 0:
		velocity = Vector2.ZERO
		return

	path_update_remaining -= delta

	if not has_navigation_target or path_update_remaining <= 0.0:
		navigation_agent.target_position = target
		path_update_remaining = path_update_interval
		has_navigation_target = true

	if navigation_agent.is_navigation_finished():
		velocity = Vector2.ZERO
		return

	var next_position = navigation_agent.get_next_path_position()
	var direction = global_position.direction_to(next_position)

	velocity = direction * speed

	if direction != Vector2.ZERO:
		look_at(next_position)
		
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


class AwarenessIndicator extends Node2D:
	const OUTLINE := Color(0.17, 0.025, 0.035)
	const TRACK := Color(0.48, 0.12, 0.15)
	const RED := Color(1.0, 0.18, 0.24)
	const WHITE := Color(1.0, 0.96, 0.92)

	var progress: float = 0.0


	func set_progress(value: float) -> void:
		if value == progress:
			return
		progress = value
		visible = progress > 0.0
		queue_redraw()


	func _draw() -> void:
		draw_circle(Vector2.ZERO, 7.0, OUTLINE)
		if progress >= 1.0:
			draw_circle(Vector2.ZERO, 5.5, RED)
			draw_rect(Rect2(-1, -4, 2, 5), WHITE)
			draw_rect(Rect2(-1, 2, 2, 2), WHITE)
		else:
			draw_arc(Vector2.ZERO, 5.0, 0.0, TAU, 24, TRACK, 1.5)
			draw_arc(Vector2.ZERO, 5.0, -PI / 2.0, TAU * progress - PI / 2.0, 24, RED, 1.5)
