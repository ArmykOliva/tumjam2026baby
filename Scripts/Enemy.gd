class_name Enemy
extends CharacterBody2D

enum State {
	PEACEFUL,
	IDLE,
	CHASE,
	ATTACK,
	DEAD
}

enum AttackType {
	RANGED,
	MELEE
}

@export_group("Attack")
@export var attack_type: AttackType = AttackType.RANGED

@export var detection_range: float = 400.0

@export var melee_range: float = 18.0
@export var melee_damage: int = 1
@export var melee_cooldown: float = 0.8

@export var attack_range: float = 250.0

@export var aim_rotation_speed: float = 240.0

@export var max_health: int = 3

var melee_cooldown_remaining: float = 0.0

@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D

var intended_velocity: Vector2 = Vector2.ZERO

@export_group("Navigation")
@export var path_update_interval: float = 0.2

var path_update_remaining: float = 0.0
var has_navigation_target: bool = false

@export var move_speed: float = 180.0

@export_group("Patrol")

@export var patrol_route: Node2D
@export var patrol_speed: float = 80.0
@export var patrol_wait_time: float = 1.0
@export var waypoint_threshold: float = 4.0

var patrol_points: Array[Marker2D] = []
var patrol_index: int = 0
var patrol_wait_remaining: float = 0.0

@onready var pistol: Pistol = get_node_or_null("Pistol") as Pistol
@onready var raycast: RayCast2D = $RayCast2D

var current_state: State = State.PEACEFUL
var player: Node2D
var health: int


func _ready() -> void:
	health = max_health
	add_to_group("enemies")  # the honeypot looks for enemies here

	player = get_tree().get_first_node_in_group("player") as Node2D
	
	if attack_type == AttackType.MELEE and pistol != null:
		pistol.hide()
		
	navigation_agent.velocity_computed.connect(_on_velocity_computed)
	
	GameManager.combat_started.connect(_on_combat_started)

	if GameManager.is_combat_active:
		_on_combat_started()
		
	if patrol_route != null:
		for child in patrol_route.get_children():
			if child is Marker2D:
				patrol_points.append(child)


func _physics_process(delta: float) -> void:
	if current_state == State.DEAD:
		return

	if not is_instance_valid(player):
		return
		
	melee_cooldown_remaining = maxf(0.0, melee_cooldown_remaining - delta)

	# The player raised the honeypot: everyone holds fire and closes in (Honeypot.gd).
	var pot := Honeypot.find(get_tree())
	if pot and pot.is_raised:
		handle_surround(delta, pot)
	else:
		match current_state:
			State.PEACEFUL:
				handle_peaceful(delta)

			State.IDLE:
				handle_idle(delta)

			State.CHASE:
				handle_chase(delta)

			State.ATTACK:
				handle_attack(delta)

	intended_velocity = velocity
	navigation_agent.velocity = velocity


func handle_idle(delta: float) -> void:
	if can_see_player():
		velocity = Vector2.ZERO
		has_navigation_target = false
		current_state = State.CHASE
		return

	handle_patrol(delta)
		
		
func handle_peaceful(delta: float) -> void:
	handle_patrol(delta)
	# Once the player has the pot, they aim at him and wait for the first shot.
	if (player as PlayerController).carried_pot and can_see_player():
		look_at(player.global_position)


## The pot is raised: hold fire, come at the player and surround him. Touching him captures him.
func handle_surround(delta: float, pot: Honeypot) -> void:
	navigate_to(pot.surround_point(self), move_speed * 1.3, delta)
	look_at(player.global_position)


## The capture: jump onto the player.
func jump_at(target: Vector2) -> void:
	set_physics_process(false)
	var stop := target - global_position.direction_to(target) * 9.0
	create_tween().tween_property(self, "global_position", stop, 0.2).set_ease(Tween.EASE_OUT)


func handle_chase(delta: float) -> void:
	var distance = global_position.distance_to(
		player.global_position
	)

	if distance <= get_attack_range() and can_see_player():
		velocity = Vector2.ZERO
		has_navigation_target = false
		current_state = State.ATTACK
		return

	navigate_to(player.global_position, move_speed, delta)


func handle_attack(delta: float) -> void:
	velocity = Vector2.ZERO

	var distance = global_position.distance_to(
		player.global_position
	)

	if distance > get_attack_range() or not can_see_player():
		current_state = State.CHASE
		return

	match attack_type:
		AttackType.RANGED:
			handle_aim(delta)

			if is_instance_valid(pistol):
				pistol.shoot()

		AttackType.MELEE:
			look_at(player.global_position)
			melee_attack()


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

func get_attack_range() -> float:
	if attack_type == AttackType.MELEE:
		return melee_range

	return attack_range
	
func melee_attack() -> void:
	if melee_cooldown_remaining > 0.0:
		return

	melee_cooldown_remaining = melee_cooldown

	if player.has_method("take_damage"):
		player.take_damage(melee_damage)
		
func handle_patrol(delta: float) -> void:
	if patrol_points.is_empty():
		velocity = Vector2.ZERO
		return

	if patrol_wait_remaining > 0.0:
		patrol_wait_remaining -= delta
		velocity = Vector2.ZERO
		return

	var target = patrol_points[patrol_index].global_position

	if global_position.distance_to(target) <= waypoint_threshold:
		patrol_index = (patrol_index + 1) % patrol_points.size()

		patrol_wait_remaining = patrol_wait_time
		has_navigation_target = false
		velocity = Vector2.ZERO
		return

	navigate_to(target, patrol_speed, delta)
	
func handle_aim(delta: float) -> void:
	var target_angle = global_position.direction_to(
		player.global_position
	).angle()

	global_rotation = rotate_toward(
		global_rotation,
		target_angle,
		deg_to_rad(aim_rotation_speed) * delta
	)
	
func _on_velocity_computed(safe_velocity: Vector2) -> void:
	if current_state == State.DEAD:
		return

	if not is_physics_processing():
		return

	if not is_instance_valid(player):
		return

	velocity = safe_velocity

	move_and_slide()

	handle_door_collisions(
		intended_velocity,
		get_physics_process_delta_time()
	)
