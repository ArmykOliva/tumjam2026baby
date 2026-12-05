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

@export_group("Patrol")
## A node whose Marker2D children are the waypoints, walked in order and looped, before the fight.
@export var patrol_route: Node2D
@export var patrol_speed: float = 80.0
## How long to stand at each waypoint.
@export var patrol_wait_time: float = 1.0
@export var waypoint_threshold: float = 4.0

var patrol_points: Array[Marker2D] = []
var patrol_index: int = 0
var patrol_wait_remaining: float = 0.0

@onready var pistol: Pistol = $Pistol
@onready var raycast: RayCast2D = $RayCast2D

var current_state: State = State.PEACEFUL
var player: Node2D
var health: int


func _ready() -> void:
	health = max_health
	add_to_group("enemies")  # the honeypot looks for enemies here

	player = get_tree().get_first_node_in_group("player") as Node2D
	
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

	# The player raised the honeypot: the enemies near him hold fire and close in to capture him
	# (Honeypot.gd). The ones further off keep fighting, so the raised pot has to block their shots.
	# Only once they're hostile: before the first shot or throw they leave him alone.
	var pot := Honeypot.find(get_tree())
	if pot and GameManager.is_combat_active and pot.is_surrounding(self):
		handle_surround(delta, pot)
		move_and_slide()
		return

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


func handle_idle() -> void:
	if can_see_player():
		velocity = Vector2.ZERO
		has_navigation_target = false
		current_state = State.CHASE
		return

	handle_patrol(get_physics_process_delta_time())


func handle_peaceful() -> void:
	# Once the player has the pot, they stop, aim at him and wait for the first shot.
	if (player as PlayerController).carried_pot and can_see_player():
		velocity = Vector2.ZERO
		has_navigation_target = false
		look_at(player.global_position)
		return
	handle_patrol(get_physics_process_delta_time())


## Walks the patrol route (Daniel's patrols): waypoint to waypoint, waiting a moment at each.
## Without a route the enemy stands still.
func handle_patrol(delta: float) -> void:
	if patrol_points.is_empty():
		velocity = Vector2.ZERO
		return

	if patrol_wait_remaining > 0.0:
		patrol_wait_remaining -= delta
		velocity = Vector2.ZERO
		return

	var target := patrol_points[patrol_index].global_position
	if global_position.distance_to(target) <= waypoint_threshold:
		patrol_index = (patrol_index + 1) % patrol_points.size()
		patrol_wait_remaining = patrol_wait_time
		has_navigation_target = false
		velocity = Vector2.ZERO
		return

	navigate_to(target, patrol_speed, delta)


## The pot is raised and this enemy is near the player: hold fire, come at him and surround him.
## Touching him captures him.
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
	var stop := target - global_position.direction_to(target) * 9.0
	create_tween().tween_property(self, "global_position", stop, 0.2).set_ease(Tween.EASE_OUT)


func handle_chase(delta: float) -> void:
	var distance = global_position.distance_to(
		player.global_position
	)

	if distance <= attack_range and can_see_player():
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

	if distance > attack_range or not can_see_player():
		current_state = State.CHASE
		return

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
					
