class_name ChaserSquad
extends RefCounted
## Teamwork between the Chasers (design doc, Gameplay loop: "coordinate to block escape routes").
##
## A few times a second it finds the player's way to the exit on the navigation mesh and picks
## one or two hostile Chasers to stand on that way, a bit ahead of the player. Shield Chasers
## are picked first, Snipers never. The others keep fighting their own way.
## It also tells the Honeypot which way the exit is, so the surround ring blocks that side.
##
## Needs a LevelExit in the level (it adds itself to the "exit" group). No exit: no blocking.

## How far ahead of the player, along the way to the exit, the blockers stand.
const BLOCK_DISTANCE := 90.0
## Closer to the exit than this, nobody runs to block any more: it's a straight fight.
const MIN_BLOCK_DISTANCE := 40.0
## Two blockers stand this far apart, side by side across the way.
const PAIR_SPACING := 36.0
const MAX_BLOCKERS := 2
## Re-plan every this many physics frames.
const PLAN_EVERY := 15

static var _planned_at: int = -1000
static var _spots: Dictionary = {}  # Chaser instance id -> Vector2
static var _exit_direction: Vector2 = Vector2.ZERO


## Where this Chaser should stand to block the player, or Vector2.INF if it has no blocking job.
static func block_spot(chaser: Chaser) -> Vector2:
	_refresh(chaser.get_tree())
	return _spots.get(chaser.get_instance_id(), Vector2.INF)


## The direction from the player toward the exit along the walkable way, or ZERO without an exit.
static func exit_direction(tree: SceneTree) -> Vector2:
	_refresh(tree)
	return _exit_direction


static func _refresh(tree: SceneTree) -> void:
	var frame := Engine.get_physics_frames()
	if frame - _planned_at < PLAN_EVERY and frame >= _planned_at:
		return
	_planned_at = frame
	_plan(tree)


static func _plan(tree: SceneTree) -> void:
	var previous := _spots.duplicate()
	_spots.clear()
	_exit_direction = Vector2.ZERO

	var player := tree.get_first_node_in_group("player") as PlayerController
	var exit := tree.get_first_node_in_group("exit") as Node2D
	if player == null or exit == null or player.is_dead:
		return

	var map := player.get_world_2d().navigation_map
	var path := NavigationServer2D.map_get_path(map, player.global_position, exit.global_position, true)
	if path.size() < 2:
		return
	_exit_direction = path[0].direction_to(path[1])

	var length := _path_length(path)
	var along := minf(BLOCK_DISTANCE, length * 0.7)
	if along < MIN_BLOCK_DISTANCE:
		return

	var candidates: Array[Chaser] = []
	for node in tree.get_nodes_in_group("chasers"):
		var chaser := node as Chaser
		if chaser.state == Chaser.State.HOSTILE and chaser.blocks_exit():
			candidates.append(chaser)
	if candidates.is_empty():
		return

	# One blocker, or two side by side once there are enough Chasers to spare them.
	var count := mini(MAX_BLOCKERS, ceili(candidates.size() / 2.0))
	var center := _point_along(path, along)
	var across := _direction_at(path, along).orthogonal()
	var spots: Array[Vector2] = [center]
	if count == 2:
		spots = [center + across * PAIR_SPACING / 2.0, center - across * PAIR_SPACING / 2.0]

	for spot in spots:
		spot = NavigationServer2D.map_get_closest_point(map, spot)
		var best: Chaser = null
		var best_cost := INF
		for chaser in candidates:
			var cost := chaser.global_position.distance_to(spot)
			if chaser is ShieldChaser:
				cost *= 0.5  # the shield belongs in the doorway
			if previous.has(chaser.get_instance_id()):
				cost *= 0.7  # keep the same blockers, so they don't swap back and forth
			if cost < best_cost:
				best_cost = cost
				best = chaser
		_spots[best.get_instance_id()] = spot
		candidates.erase(best)


static func _path_length(path: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


static func _point_along(path: PackedVector2Array, distance: float) -> Vector2:
	for i in range(1, path.size()):
		var step := path[i - 1].distance_to(path[i])
		if distance <= step:
			return path[i - 1].move_toward(path[i], distance)
		distance -= step
	return path[path.size() - 1]


static func _direction_at(path: PackedVector2Array, distance: float) -> Vector2:
	for i in range(1, path.size()):
		var step := path[i - 1].distance_to(path[i])
		if distance <= step or i == path.size() - 1:
			return path[i - 1].direction_to(path[i])
		distance -= step
	return Vector2.RIGHT
