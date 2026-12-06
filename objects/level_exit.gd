class_name LevelExit
extends Area2D
## The way out. Emits player_exited when the player walks through.
## It only opens for the player carrying the pot (design doc, Endings: get to the exit alive and
## carrying the honeypot). Then walking in ends the level: he stops in the doorway, everything
## freezes, and the illusion breaks (ui/ending/ending_reveal.gd): the pot was a baby.
## Walking up to it without the pot, the voice tells him to go back for it (Story.exit_without_pot).

signal player_exited(player: PlayerController)

## Shuts the doorway while the player has no pot. A wall (layer 1): nobody gets through.
var _barrier_shape: CollisionShape2D
## How close (px) to the shut doorway the voice tells him to go back for the pot.
const NAG_REACH := 22.0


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

	# A little further out: walking up to it without the pot, the voice sends him back for it.
	var nag := Area2D.new()
	nag.name = "NoPotNag"
	nag.collision_layer = 0
	nag.collision_mask = 2
	var nag_shape := CollisionShape2D.new()
	nag_shape.transform = area_shape.transform
	if area_shape.shape is RectangleShape2D:
		var rect := RectangleShape2D.new()
		rect.size = (area_shape.shape as RectangleShape2D).size + Vector2(NAG_REACH, NAG_REACH) * 2.0
		nag_shape.shape = rect
	else:
		var circle := CircleShape2D.new()
		circle.radius = NAG_REACH * 2.0
		nag_shape.shape = circle
	nag.add_child(nag_shape)
	add_child(nag)
	nag.body_entered.connect(func(body: Node2D) -> void:
		var player := body as PlayerController
		if player and player.carried_pot == null and not player.is_dead and not GameManager.is_game_over:
			Story.exit_without_pot())


func _on_body_entered(body: Node2D) -> void:
	if body is PlayerController:
		player_exited.emit(body)
		var player := body as PlayerController
		if player.carried_pot and not player.is_dead and not GameManager.is_game_over:
			_escape(player)


## He made it out with the pot. forced_harm (debug, F7): play the reveal at this harm level
## instead (-1 = the secret ending).
func _escape(player: PlayerController, forced_harm: int = -2) -> void:
	var pot := player.carried_pot
	pot.set_raised(false)
	var ending := _ending(pot)
	var harm: int = 0 if ending == "secret" else GameManager.harm_level()
	if forced_harm != -2:
		harm = maxi(forced_harm, 0)
		ending = "secret" if forced_harm < 0 else ("bad" if harm >= 4 else "good")
	GameManager.harm = harm

	# Out of the fight: no more hits, no more input, and the enemies stop where they are.
	# He stops in the doorway (EndingReveal freezes the whole level).
	player.invulnerable_left = INF
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		(enemy as Enemy).velocity = Vector2.ZERO
		enemy.set_physics_process(false)

	# The reveal is in the tree before the escape is announced, so Run can wait for it.
	var reveal := EndingReveal.new()
	reveal.setup(player, pot, harm, ending)
	get_tree().current_scene.add_child(reveal)
	GameManager.escape(ending)
	reveal.play()


## Debug (Run, F7): ends the level here as if he had walked out, at a chosen harm level.
func debug_escape(player: PlayerController, harm: int) -> void:
	if player.carried_pot == null or player.is_dead or GameManager.is_game_over:
		return
	_escape(player, harm)


## Secret: no shot fired and nobody died. Bad: she's dead (the pot is empty, or it was used
## that hard). Good: she's alive.
func _ending(pot: Honeypot) -> String:
	if not GameManager.is_combat_active and GameManager.enemies_killed == 0:
		return "secret"
	return "bad" if pot.hp <= 0 or GameManager.harm_level() >= 4 else "good"
