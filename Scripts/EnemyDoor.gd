class_name EnemyDoor
extends StaticBody2D
## A door enemies come out of. The player can't go through it: it is a wall (layer 1).
## Once the fight is on (GameManager.combat_started) AND the fight is here: the player comes within
## wake_radius of the door, or an enemy within wake_radius of it is hunting him. Then it sends out
## the scenes in `enemies`, in that order, one at a time: each comes out `spawn_interval` seconds
## after the one before, as soon as the doorway is clear. They are reinforcements: they come out
## knowing where he is (and walk back to the door if they lose him).
## The door faces right (+x); rotate it so that side points into the room. Put it on a straight
## piece of thin wall: it covers the wall band (pixels 5 to 10 of the tile) and a pixel either side.

signal enemy_spawned(enemy: Enemy)

## The enemies this door sends out, first to last.
@export var enemies: Array[PackedScene] = []
## Seconds from waking up until the first enemy comes out.
@export var start_delay: float = 1.0
## It wakes when the player (or a hunting enemy) is this close, in pixels.
@export var wake_radius: float = 320.0
## How much longer than wake_radius the walk to him may be (round furniture and corners).
const WALK_SLACK := 1.3
## Seconds between one enemy and the next.
@export var spawn_interval: float = 1.5
## How far in front of the door they appear, in pixels.
@export var spawn_distance: float = 16.0
## The enemy scenes are built at 10x size and placed in levels at 0.1.
@export var enemy_scale: float = 0.1
## Where the spawned enemies go. Empty: the level's "Enemies" node, or else the door's parent.
@export var enemy_parent: NodePath
@export var closed_texture: Texture2D
@export var open_texture: Texture2D

## Enemy bodies (layer 4 "enemies", value 8; older scenes used layer 3, value 4). The next one
## waits until none of them is in the doorway.
const ENEMY_MASK := 4 | 8
const DOORWAY_RADIUS := 10.0
## How long the door shows open when an enemy comes out.
const OPEN_TIME := 0.5

## How many of `enemies` have come out so far.
var spawned: int = 0
var _started: bool = false
var _wait: float = 0.0
var _open_left: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("enemy_doors")
	sprite.texture = closed_texture


## How many enemies all the doors in the level still have to send out.
static func waiting_in(tree: SceneTree) -> int:
	var count := 0
	for door in tree.get_nodes_in_group("enemy_doors"):
		count += (door as EnemyDoor).remaining()
	return count


func remaining() -> int:
	return enemies.size() - spawned


## Where the next enemy appears: just in front of the door.
func spawn_point() -> Vector2:
	return global_position + Vector2.from_angle(global_rotation) * spawn_distance


## The fight is here: the player is near, or an enemy near the door is hunting him. Near means on
## the door's side, by walking: in the room behind the wall it doesn't wake (the enemies would come
## out already knowing where he is, as if they'd seen him through the wall).
func _should_wake() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and _near(player.global_position):
		return true
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy and enemy.is_hunting() and _near(enemy.global_position):
			return true
	return false


## Within wake_radius of the doorway, counted along the floor (a wall in between makes it far).
func _near(at: Vector2) -> bool:
	var from := spawn_point()
	if from.distance_to(at) > wake_radius:
		return false
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) == 0:
		return true
	var path := NavigationServer2D.map_get_path(map, from, at, true)
	if path.is_empty():
		return false
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length <= wake_radius * WALK_SLACK


func _start() -> void:
	if _started:
		return
	_started = true
	_wait = start_delay


func _physics_process(delta: float) -> void:
	if _open_left > 0.0:
		_open_left -= delta
		if _open_left <= 0.0:
			sprite.texture = closed_texture

	if not _started and GameManager.is_combat_active and remaining() > 0 and _should_wake():
		_start()
	if not _started or remaining() <= 0 or GameManager.is_game_over:
		return
	_wait -= delta
	if _wait > 0.0 or not _doorway_clear():
		return

	var scene := enemies[spawned]
	spawned += 1
	_wait = spawn_interval
	if scene:
		_spawn(scene)


func _spawn(scene: PackedScene) -> void:
	var parent := _enemy_parent()
	var point := spawn_point()
	# On the walkable area, so it can find its way from the first frame.
	var map := get_world_2d().navigation_map
	if NavigationServer2D.map_get_iteration_id(map) > 0:
		point = NavigationServer2D.map_get_closest_point(map, point)

	var enemy := scene.instantiate() as Node2D
	enemy.scale = Vector2.ONE * enemy_scale
	enemy.rotation = global_rotation - parent.global_rotation
	enemy.position = parent.to_local(point)
	parent.add_child(enemy)

	sprite.texture = open_texture
	_open_left = OPEN_TIME
	if enemy is Enemy:
		# Straight to the hunt (not on guard, which waits to see him): it leaves the doorway at once
		# and heads for the player, and the next one can come out.
		var player := get_tree().get_first_node_in_group("player") as Node2D
		(enemy as Enemy).alert_to(player.global_position if player else point)
		enemy_spawned.emit(enemy)


func _enemy_parent() -> Node2D:
	if not enemy_parent.is_empty() and get_node_or_null(enemy_parent) is Node2D:
		return get_node(enemy_parent)
	var level := get_tree().current_scene
	if level and level.get_node_or_null("Enemies") is Node2D:
		return level.get_node("Enemies")
	return get_parent() as Node2D


func _doorway_clear() -> bool:
	var circle := CircleShape2D.new()
	circle.radius = DOORWAY_RADIUS
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, spawn_point())
	query.collision_mask = ENEMY_MASK
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		if hit.collider is Enemy:
			return false
	return true
