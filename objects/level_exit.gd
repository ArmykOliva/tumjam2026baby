class_name LevelExit
extends Area2D
## The way out. Emits player_exited when the player walks through.
## It only opens for the player carrying the pot (design doc, Endings: get to the exit alive and
## carrying the honeypot). Then walking in ends the level: he walks out through the door, the
## enemies stop, the real world spreads out from the door, and the ending shows.

signal player_exited(player: PlayerController)

## Seconds the player takes to walk out through the door.
const WALK_OUT_TIME := 0.45
## How far past the door he walks before he's gone.
const WALK_OUT_DISTANCE := 28.0

## Shuts the doorway while the player has no pot. A wall (layer 1): nobody gets through.
var _barrier_shape: CollisionShape2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_make_barrier()


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var open := player != null and player.carried_pot != null
	if _barrier_shape and _barrier_shape.disabled != open:
		_barrier_shape.set_deferred("disabled", open)


func _make_barrier() -> void:
	var area_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if area_shape == null:
		return
	var barrier := StaticBody2D.new()
	barrier.name = "Barrier"
	barrier.collision_layer = 1
	barrier.collision_mask = 0
	_barrier_shape = CollisionShape2D.new()
	_barrier_shape.shape = area_shape.shape
	_barrier_shape.transform = area_shape.transform
	barrier.add_child(_barrier_shape)
	add_child(barrier)


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerController:
		player_exited.emit(body)
		var player := body as PlayerController
		if player.carried_pot and not player.is_dead and not GameManager.is_game_over:
			_escape(player)


func _escape(player: PlayerController) -> void:
	var pot := player.carried_pot
	pot.set_raised(false)
	GameManager.escape(_ending(pot))

	# Out of the fight: no more hits, no more input, and the enemies stop where they are.
	player.invulnerable_left = INF
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		(enemy as Enemy).velocity = Vector2.ZERO
		enemy.set_physics_process(false)

	# He walks through the door and out of sight (the camera stays with him).
	var beyond := global_position + player.global_position.direction_to(global_position) * WALK_OUT_DISTANCE
	var tween := create_tween()
	tween.tween_property(player, "global_position", beyond, WALK_OUT_TIME)
	tween.tween_callback(func() -> void:
		if player.look:
			player.look.visible = false  # body and legs
		else:
			player.sprite.visible = false)

	# The illusion falls away: the real world spreads out from the door. Not in the secret
	# ending, where nothing happened to reveal.
	if GameManager.ending != "secret":
		var level := get_tree().current_scene
		for node in level.find_children("*", "TwoWorlds", true, false):
			(node as TwoWorlds).reveal(global_position, 2.5)
			break


## Secret: no shot fired and nobody died. Good: the pot still has honey. Bad: it's empty.
func _ending(pot: Honeypot) -> String:
	if not GameManager.is_combat_active and GameManager.enemies_killed == 0:
		return "secret"
	return "good" if pot.hp >= 1 else "bad"
