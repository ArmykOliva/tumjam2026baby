class_name Enemy
extends CharacterBody2D
## Every enemy (Daniel's base; the pig police use it as is, the other types build on it through
## Chaser). Before the fight (PEACEFUL) they patrol and leave the player alone. The fight
## (GameManager.combat_started) is the alarm: from then on each one is on guard (IDLE), but it only
## comes for him once it knows where he is, Hotline style:
##   - it SEES him: line of sight within detection_range and inside its view cone in front
##     (view_cone_degrees), or anywhere around it closer than close_sense,
##   - it HEARS him: his gunshots within hear_range (only hear_through_walls with a wall between),
##   - an ally dies near it (ally_death_range, in sight), or it gets hit.
## Then it reacts (NOTICE): a "!" pops over its head and it turns to him for notice_time before it
## attacks (CHASE / ATTACK, the types' own fighting). When it loses him it goes to where it last saw
## (or heard) him, searches there (SEARCH, a "?") and walks back to its post (RETURN: its spawn
## point, or its patrol). It never follows him more than `leash` px from its post unless it still
## sees him.
## The pig's own fighting (handle_chase / handle_attack here): it shoots a short burst, ducks into
## cover nearby where he can't see it, and pops out again; two pigs hunting him together split up
## and one comes at him from the side.

enum State {
	PEACEFUL,
	IDLE,
	CHASE,
	ATTACK,
	DEAD,
	NOTICE,
	SEARCH,
	RETURN,
}

## What blocks sight and sound: walls (layer 1) and doors (layer 9).
const WALL_MASK := 1 | 256

@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D
## The velocity it wanted this frame, before avoidance changed it (for pushing doors).
var _intended_velocity: Vector2 = Vector2.ZERO

@export_group("Navigation")
@export var path_update_interval: float = 0.2

var path_update_remaining: float = 0.0
var has_navigation_target: bool = false

@export var move_speed: float = 180.0
@export var detection_range: float = 400.0
@export var attack_range: float = 250.0
@export var max_health: int = 3

@export_group("Awareness")
## The view cone in front of it, in degrees. Outside it, it only notices him very close.
@export var view_cone_degrees: float = 120.0
## Closer than this it notices him whichever way it faces (still not through walls).
@export var close_sense: float = 40.0
## How far it hears his gunshots, and how far with a wall in between.
@export var hear_range: float = 260.0
@export var hear_through_walls: float = 120.0
## How long it takes to react once it notices him (random between x and y), in seconds.
@export var notice_time: Vector2 = Vector2(0.22, 0.32)
## Out of sight this long, it gives up the chase and searches.
@export var lose_time: float = 3.0
## How long it searches where it lost him before it walks back.
@export var search_time: float = 2.5
## It never chases further than this from its post unless it still sees him.
@export var leash: float = 450.0
## An ally dying within this range, in sight, makes it notice.
@export var ally_death_range: float = 220.0

@export_group("Hits")
## Damage from a shot is multiplied by this (a fragile type dies to one shot).
@export var shot_damage_multiplier: int = 1
## Damage a strike (the player's E) deals to it.
@export var strike_damage: int = 2
## How far a hit shoves it (px) and how long it staggers (no moving, no shooting).
@export var hit_knockback: float = 3.0
@export var stagger_time: float = 0.18
## How far it flies back along the killing shot (px).
@export var death_fling: float = 10.0

@export_group("Pig")
## The pig's burst: shots before it ducks into cover (random between x and y).
@export var burst_shots: Vector2i = Vector2i(2, 3)
## How fast it turns to aim (degrees a second): it doesn't snap onto him, so running across its
## sights makes it miss (Nerdiel's "enemies have a chance of missing").
@export var aim_rotation_speed: float = 240.0
## How long it stays in cover before it pops out again (random between x and y).
@export var cover_time: Vector2 = Vector2(0.7, 1.2)
@export var takes_cover: bool = true
## Hunting him with another one nearby, one of the two comes at him from the side.
@export var flank: bool = true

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

## Its post: where it stood when the level started (or where it came in), and its facing there.
var home: Vector2
var home_rotation: float
## Where it last saw (or heard) the player, and how long it hasn't seen him.
var last_known: Vector2
var lost_for: float = 0.0
## It has a line of sight to him this frame (within detection_range; the cone is not checked).
var sees_now: bool = false
var notice_left: float = 0.0
var search_left: float = 0.0
var return_for: float = 0.0
var stagger_left: float = 0.0
var mark: NoticeMark

var _search_base: float = 0.0
var _burst_left: int = 0
var _cover_point: Vector2 = Vector2.INF
var _cover_left: float = 0.0


func _ready() -> void:
	health = max_health
	add_to_group("enemies")  # the honeypot looks for enemies here
	home = global_position
	home_rotation = global_rotation
	last_known = global_position
	mark = NoticeMark.attach(self)

	player = get_tree().get_first_node_in_group("player") as Node2D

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

	stagger_left = maxf(0.0, stagger_left - delta)
	_update_awareness(delta)

	# The player raised the honeypot: the hunting enemies near him hold fire and close in to capture
	# him (Honeypot.gd). The ones further off keep fighting, so the raised pot has to block their
	# shots. The ones that don't know where he is stay where they are.
	var pot := Honeypot.find(get_tree())
	if pot and is_hunting() and pot.is_surrounding(self):
		handle_surround(delta, pot)
		move_and_slide()
		return

	if stagger_left > 0.0:
		# hit: it reels for a moment (no walking, no shooting)
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Lost him: after lose_time out of sight, or past its leash, it searches.
	if is_hunting() and not sees_now and not _in_cover():
		if lost_for > lose_time or global_position.distance_to(home) > leash:
			start_search()

	match current_state:
		State.PEACEFUL:
			handle_peaceful()

		State.IDLE:
			handle_idle()

		State.NOTICE:
			handle_notice(delta)

		State.CHASE:
			handle_chase(delta)

		State.ATTACK:
			handle_attack()

		State.SEARCH:
			handle_search(delta)

		State.RETURN:
			handle_return(delta)

	# walk round the others (Nerdiel's avoidance): the navigation agent works out a velocity that
	# doesn't run into its neighbours and the move happens in _on_velocity_computed
	_intended_velocity = velocity
	if navigation_agent.avoidance_enabled:
		navigation_agent.velocity = velocity
	else:
		move_and_slide()
		handle_door_collisions(_intended_velocity, delta)


func _on_velocity_computed(safe_velocity: Vector2) -> void:
	if current_state == State.DEAD or not is_physics_processing() or not is_inside_tree():
		return
	if not is_instance_valid(player):
		return
	velocity = safe_velocity
	move_and_slide()
	handle_door_collisions(_intended_velocity, get_physics_process_delta_time())


# --- Awareness ---------------------------------------------------------------------------------

## Hunting: it knows where he is and fights (CHASE or ATTACK).
func is_hunting() -> bool:
	return current_state == State.CHASE or current_state == State.ATTACK


## Hunting, or reacting to him right now.
func is_aware() -> bool:
	return is_hunting() or current_state == State.NOTICE


## Looks for him every frame. Hunting, it keeps track of where he is while it sees him; on guard,
## it notices him in its view cone (or right next to it).
func _update_awareness(delta: float) -> void:
	sees_now = can_see_player()
	if is_hunting() or current_state == State.NOTICE:
		if sees_now:
			last_known = player.global_position
			lost_for = 0.0
		else:
			lost_for += delta
		return
	if current_state == State.SEARCH and sees_now:
		notice(player.global_position, true)  # already suspicious: it reacts faster
	elif (current_state == State.IDLE or current_state == State.RETURN) and spots_player():
		notice(player.global_position)


## It sees him now and he is in its view cone, or right next to it.
func spots_player() -> bool:
	if not sees_now:
		return false
	var to_player := player.global_position - global_position
	if to_player.length() <= close_sense:
		return true
	var facing := Vector2.from_angle(global_rotation)
	return absf(facing.angle_to(to_player)) <= deg_to_rad(view_cone_degrees) * 0.5


## It noticed him (at `at`): it stops, turns to him with a "!" over its head, and attacks after
## notice_time. Only on guard (IDLE, SEARCH, RETURN); hunting already, it just learns where he is.
func notice(at: Vector2, quick: bool = false) -> void:
	if current_state == State.DEAD or current_state == State.PEACEFUL:
		return
	last_known = at
	lost_for = 0.0
	if is_aware():
		return
	current_state = State.NOTICE
	notice_left = 0.2 if quick else randf_range(notice_time.x, notice_time.y)
	velocity = Vector2.ZERO
	has_navigation_target = false
	_clear_cover()
	if mark:
		mark.pop("!", notice_left + 0.35)
	Sfx.play("notice", global_position)


## Straight to the hunt, knowing where he is (an enemy door's reinforcements).
func alert_to(at: Vector2) -> void:
	if current_state == State.DEAD:
		return
	last_known = at
	lost_for = 0.0
	current_state = State.CHASE
	has_navigation_target = false


func handle_notice(delta: float) -> void:
	velocity = Vector2.ZERO
	var wanted := global_position.direction_to(last_known).angle()
	rotation = rotate_toward(rotation, wanted, 14.0 * delta)
	notice_left -= delta
	if notice_left <= 0.0:
		current_state = State.CHASE
		has_navigation_target = false


## Lost him: it stands where it lost him and looks around, then walks back to its post.
func start_search() -> void:
	current_state = State.SEARCH
	search_left = search_time
	velocity = Vector2.ZERO
	has_navigation_target = false
	_search_base = rotation
	_clear_cover()
	if mark:
		mark.pop("?", search_time - 0.3)


func handle_search(delta: float) -> void:
	velocity = Vector2.ZERO
	search_left -= delta
	# looks left and right
	rotation = _search_base + sin((search_time - search_left) * 2.6) * 0.9
	if search_left <= 0.0:
		current_state = State.RETURN
		return_for = 0.0
		has_navigation_target = false


func handle_return(delta: float) -> void:
	return_for += delta
	var target := home
	if not patrol_points.is_empty():
		target = patrol_points[patrol_index].global_position
	if global_position.distance_to(target) <= 6.0 or return_for > 15.0 \
			or (has_navigation_target and navigation_agent.is_navigation_finished()):
		current_state = State.IDLE
		velocity = Vector2.ZERO
		has_navigation_target = false
		return
	navigate_to(target, maxf(patrol_speed, move_speed * 0.55), delta)


## Hears a gunshot of the player's at `at`: every enemy close enough reacts (Pistol.shoot, the
## pot's burst). `loudness` scales the ranges.
static func hear_shot(tree: SceneTree, at: Vector2, loudness: float = 1.0) -> void:
	for node in tree.get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy and enemy.is_inside_tree():
			enemy.hear(at, loudness)


func hear(at: Vector2, loudness: float = 1.0) -> void:
	if current_state == State.DEAD or current_state == State.PEACEFUL:
		return
	var distance := global_position.distance_to(at)
	if distance > hear_range * loudness:
		return
	if distance > hear_through_walls * loudness and wall_between(at):
		return
	if is_aware():
		if not sees_now:
			last_known = at
			lost_for = 0.0
		return
	notice(at, current_state == State.SEARCH)


## True if a wall or a door is between it and `point`.
func wall_between(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, point, WALL_MASK, [get_rid()])
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# --- On guard, before the fight -----------------------------------------------------------------

func handle_idle() -> void:
	if patrol_points.is_empty():
		velocity = Vector2.ZERO
		rotation = rotate_toward(rotation, home_rotation, 4.0 * get_physics_process_delta_time())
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


# --- The pig's fight ------------------------------------------------------------------------------

func handle_chase(delta: float) -> void:
	var distance = global_position.distance_to(player.global_position)

	if sees_now and distance <= attack_range:
		velocity = Vector2.ZERO
		has_navigation_target = false
		current_state = State.ATTACK
		return

	# Got to where it last knew him and he's not here: search.
	if not sees_now and (global_position.distance_to(last_known) < 10.0
			or (has_navigation_target and navigation_agent.is_navigation_finished())):
		start_search()
		return

	navigate_to(chase_point(), move_speed, delta)


## Where it heads while chasing: where he is (or was last seen), or with a partner, his side.
func chase_point() -> Vector2:
	if not flank:
		return last_known
	var partner := _flank_partner()
	if partner == null or get_instance_id() < partner.get_instance_id():
		return last_known
	# The partner comes straight; this one comes in from the side, 80 px off the partner's line.
	var axis := partner.global_position.direction_to(last_known)
	var side := axis.orthogonal()
	if side.dot(global_position - last_known) < 0.0:
		side = -side
	var point := last_known + side * 80.0
	var map := navigation_agent.get_navigation_map()
	if NavigationServer2D.map_get_iteration_id(map) > 0:
		point = NavigationServer2D.map_get_closest_point(map, point)
	if global_position.distance_to(point) < 12.0:
		return last_known
	return point


func _flank_partner() -> Enemy:
	var best: Enemy = null
	var best_distance := 160.0
	for node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other == self or not other.flank or not other.is_hunting():
			continue
		var d := global_position.distance_to(other.global_position)
		if d < best_distance:
			best_distance = d
			best = other
	return best


func handle_attack() -> void:
	if _in_cover():
		take_cover(get_physics_process_delta_time())
		return

	velocity = Vector2.ZERO

	var wanted := global_position.direction_to(player.global_position).angle()
	rotation = rotate_toward(rotation, wanted, deg_to_rad(aim_rotation_speed) * get_physics_process_delta_time())

	var distance = global_position.distance_to(player.global_position)

	if distance > attack_range or not sees_now:
		current_state = State.CHASE
		return

	if pistol.shoot():
		after_shot()


## Counts the burst down; at its end the pig ducks into cover.
func after_shot() -> void:
	if not takes_cover:
		return
	if _burst_left <= 0:
		_burst_left = randi_range(burst_shots.x, burst_shots.y)
	_burst_left -= 1
	if _burst_left <= 0:
		_duck()


func _in_cover() -> bool:
	return _cover_point != Vector2.INF or _cover_left > 0.0


func _clear_cover() -> void:
	_cover_point = Vector2.INF
	_cover_left = 0.0


## Picks a spot nearby that he can't see and runs there. No such spot: it stays and fights.
func _duck() -> void:
	var map := navigation_agent.get_navigation_map()
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return
	var space := get_world_2d().direct_space_state
	var best := Vector2.INF
	var best_distance := 130.0
	for i in 20:
		var want := global_position + Vector2.from_angle(randf() * TAU) * randf_range(24.0, 90.0)
		var point := NavigationServer2D.map_get_closest_point(map, want)
		if point.distance_to(player.global_position) < 50.0:
			continue
		var ray := PhysicsRayQueryParameters2D.create(player.global_position, point, WALL_MASK)
		if space.intersect_ray(ray).is_empty():
			continue  # he can see it
		var route := NavigationServer2D.map_get_path(map, global_position, point, true)
		if route.is_empty() or route[route.size() - 1].distance_to(point) > 6.0:
			continue
		var length := 0.0
		for j in range(1, route.size()):
			length += route[j - 1].distance_to(route[j])
		if length < best_distance:
			best_distance = length
			best = point
	if best != Vector2.INF:
		_cover_point = best
		_cover_left = randf_range(cover_time.x, cover_time.y)
		has_navigation_target = false


## Runs to the cover spot, waits there, then pops out (back to the chase, which comes out to
## where it can see him).
func take_cover(delta: float) -> void:
	lost_for = 0.0  # it knows where he is
	if _cover_point != Vector2.INF:
		navigate_to(_cover_point, move_speed * 1.15, delta)
		if global_position.distance_to(_cover_point) < 6.0 or navigation_agent.is_navigation_finished():
			_cover_point = Vector2.INF
			velocity = Vector2.ZERO
		return
	velocity = Vector2.ZERO
	rotation = rotate_toward(rotation, global_position.direction_to(last_known).angle(), 8.0 * delta)
	_cover_left -= delta
	# he walked round the corner: out at once
	if sees_now and global_position.distance_to(player.global_position) < attack_range:
		_cover_left = minf(_cover_left, 0.12)
	if _cover_left <= 0.0:
		_clear_cover()
		current_state = State.CHASE
		has_navigation_target = false


func can_see_player() -> bool:
	var distance = global_position.distance_to(player.global_position)

	if distance > detection_range:
		return false

	raycast.target_position = raycast.to_local(player.global_position)

	raycast.force_raycast_update()

	return raycast.get_collider() == player


# --- Hits ---------------------------------------------------------------------------------------

## A shot (or the pot, or anything else that hurts).
func take_damage(damage: int) -> void:
	if current_state == State.DEAD:
		return
	health -= damage * shot_damage_multiplier
	_hurt()


## The player's strike (E).
func take_strike(_damage: int) -> void:
	if current_state == State.DEAD:
		return
	health -= strike_damage
	_hurt()


func _hurt() -> void:
	if health <= 0:
		die()
		return
	# Getting hurt is the fight, and it knows where it came from.
	if not GameManager.is_combat_active:
		GameManager.start_combat()
	var direction := _hit_direction()
	Melee.knock_back(self, direction * hit_knockback, 0.08)
	stagger_left = stagger_time
	if is_instance_valid(player):
		notice(player.global_position, true)


## The way the last hit went (the blood system remembers it), else away from the player.
func _hit_direction() -> Vector2:
	var blood := BloodSystem.find(self)
	var direction := blood.last_hit_direction(self) if blood else Vector2.ZERO
	if direction == Vector2.ZERO and is_instance_valid(player):
		direction = player.global_position.direction_to(global_position)
	return direction.normalized()


func die() -> void:
	current_state = State.DEAD
	GameManager.enemy_killed(self)  # the secret ending needs nobody dead; the replay records it
	if not GameManager.is_combat_active:
		GameManager.start_combat()
	velocity = Vector2.ZERO
	if mark:
		mark.hide_mark()
	_alert_allies()
	# It flies back a little along the killing blow, then its look leaves the body there.
	collision_layer = 0
	collision_mask = 1
	var push := _hit_direction() * death_fling
	var done := [0.0]
	var step := func(f: float) -> void:
		if is_inside_tree():
			move_and_collide(push * (f - done[0]))
			done[0] = f
	var tween := create_tween()
	tween.tween_method(step, 0.0, 1.0, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(queue_free)


## The others who see it die notice the player.
func _alert_allies() -> void:
	if not is_instance_valid(player):
		return
	for node in get_tree().get_nodes_in_group("enemies"):
		var other := node as Enemy
		if other == null or other == self or other.current_state == State.DEAD:
			continue
		if other.global_position.distance_to(global_position) > other.ally_death_range:
			continue
		if other.wall_between(global_position):
			continue
		other.notice(player.global_position)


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
