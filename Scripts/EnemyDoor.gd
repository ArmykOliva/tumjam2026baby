class_name EnemyDoor
extends StaticBody2D
## A door enemies come out of. The player can't go through it: it is a wall (layer 1).
## Once combat starts it sends out the scenes in `enemies`, in that order, one at a time: each
## comes out `spawn_interval` seconds after the one before, as soon as the doorway is clear.
## Reinforcements step out of the doorway and spot the player on their own.
## The door faces right (+x); rotate it so that side points into the room. Put it on a straight
## piece of thin wall: it covers the wall band (pixels 5 to 10 of the tile) and a pixel either side.

signal enemy_spawned(enemy: Enemy)

## The enemies this door sends out, first to last.
@export var enemies: Array[PackedScene] = []
## Seconds from the first shot until the first enemy comes out.
@export var start_delay: float = 1.0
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
const ENTRY_DISTANCE := 32.0
const ENTRY_SPACING := 20.0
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
	GameManager.combat_started.connect(_start)
	if GameManager.is_combat_active:
		_start()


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
		# Send the first enemies deeper into the room to leave space for the next ones.
		var step_out := ENTRY_DISTANCE + remaining() * ENTRY_SPACING
		enemy.entry_target = point + Vector2.from_angle(global_rotation) * step_out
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
