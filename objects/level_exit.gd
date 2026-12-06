class_name LevelExit
extends Area2D
## The way out. Emits player_exited when the player walks through.
## It only opens for the player carrying the pot (design doc, Endings: get to the exit alive and
## carrying the honeypot). Then walking in ends the level: everything freezes, he walks out to
## the other, who is waiting outside, and they talk (ui/ending/confrontation.gd); then the illusion
## breaks (ui/ending/ending_reveal.gd): the pot was a baby.
## Walking up to it without the pot, the voice tells him to go back for it (Story.exit_without_pot).
## It glows green like an exit sign (a small EXIT plate over the door and a soft green light),
## brighter once he has the pot and it opens.

signal player_exited(player: PlayerController)

## Shuts the doorway while the player has no pot. A wall (layer 1): nobody gets through.
var _barrier_shape: CollisionShape2D
## How close (px) to the shut doorway the voice tells him to go back for the pot.
const NAG_REACH := 22.0
const EXIT_GREEN := Color(0.3, 1.0, 0.5)
## How far (px) the green light reaches, and how bright it is shut / open.
const GLOW_REACH := 44.0
const GLOW_SHUT := 0.55
const GLOW_OPEN := 1.1

var _glow: PointLight2D
var _sign: Node2D
var _open: bool = false
var _clock: float = 0.0
var _flicker: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_make_barrier()
	_make_sign()


func _process(delta: float) -> void:
	_clock += delta
	# a fluorescent hum: a slow breath, now and then a quick flicker
	if _flicker <= 0.0 and randf() < delta * 0.25:
		_flicker = 0.12
	_flicker = maxf(0.0, _flicker - delta)
	var breath := 0.88 + 0.12 * sin(_clock * 2.2)
	var dip := 0.45 if _flicker > 0.0 and fmod(_clock, 0.06) < 0.03 else 1.0
	if _glow:
		var target := GLOW_OPEN if _open else GLOW_SHUT
		_glow.energy = target * breath * dip
	if _sign:
		_sign.modulate = Color(1, 1, 1, 0.75 + 0.25 * dip) * (1.25 if _open else 1.0)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var open := player != null and player.carried_pot != null
	_open = open
	if _barrier_shape and _barrier_shape.disabled != open:
		_barrier_shape.set_deferred("disabled", open)


## The green: a soft light on the floor around the door, and an unlit EXIT plate over it.
func _make_sign() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_glow = PointLight2D.new()
	_glow.name = "ExitGlow"
	_glow.texture = texture
	_glow.texture_scale = GLOW_REACH * 2.0 / 64.0
	_glow.color = EXIT_GREEN
	_glow.energy = GLOW_SHUT
	_glow.height = 16.0
	add_child(_glow)

	_sign = Node2D.new()
	_sign.name = "ExitSign"
	_sign.z_index = 3
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sign.material = unlit
	add_child(_sign)
	var label := PixelLabel.new()
	label.pixel_scale = 1
	label.text = "EXIT"
	label.color = Color(0.75, 1.0, 0.8)
	label.use_parent_material = true
	var pad := Vector2(2, 2)
	var plate := ColorRect.new()
	plate.color = Color(0.05, 0.42, 0.18)
	plate.size = label.custom_minimum_size + pad * 2.0
	plate.use_parent_material = true
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim := ColorRect.new()
	rim.color = Color(0.02, 0.16, 0.07)
	rim.size = plate.size + Vector2(2, 2)
	rim.position = -Vector2(1, 1)
	rim.use_parent_material = true
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign.add_child(rim)
	_sign.add_child(plate)
	plate.add_child(label)
	label.position = pad
	# centred over the door, just above it
	var half_door := 6.0
	var area_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if area_shape and area_shape.shape is RectangleShape2D:
		half_door = (area_shape.shape as RectangleShape2D).size.y / 2.0
	# just inside the room from the door (the exit's -Y is the room side), kept upright whichever
	# wall the exit is in
	_sign.position = Vector2(0.0, -half_door - plate.size.y / 2.0 - 3.0)
	_sign.rotation = -rotation
	for part in [rim, plate]:
		part.position -= (plate.size / 2.0).round()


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
	if ending == "secret":
		reveal.play()  # nobody is waiting for him out there
		return
	# The other is waiting outside: he walks out to him, they talk, and then the reveal
	# (ui/ending/confrontation.gd; Run takes it on from there after the reveal).
	var meeting := Confrontation.new()
	meeting.setup(ending, harm, GameManager.enemies_killed + GameManager.patients_killed,
			GameManager.patients_killed, GameManager.pot_throws)
	get_tree().current_scene.add_child(meeting)
	await meeting.meet(player, pot, self)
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
