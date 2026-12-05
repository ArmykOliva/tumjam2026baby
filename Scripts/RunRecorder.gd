class_name RunRecorder
extends Node
## Records the run for the real-world replay (design doc, Endings): where the player, the
## enemies, the pot and the bullets were, 30 times a second, plus the kills and pot splashes.
## At the end, best_moments() picks short clips around the kills, multi-kills first, and always
## ends with the escape through the door. Run owns one.

const SAMPLE_RATE := 30.0
## Kills less than this far apart count as one moment (a combo).
const COMBO_GAP := 1.5
## Seconds shown before the first kill and after the last kill of a moment.
const LEAD_IN := 1.5
const FOLLOW_THROUGH := 1.0
const MAX_MOMENTS := 3
## The escape clip starts this long before the player reached the door.
const ESCAPE_LEAD_IN := 2.0

## Each frame: {t,
##   player: [pos, rot, alive, visible, texture, hframes, vframes, frame],
##   pot: [pos, rot, scale, state, harm] or missing (harm: how hurt the baby is by then, 0..4),
##   enemies: [[pos, rot, frame], ...] in the order of `enemies` (null once gone or not yet
##   there; frame is its body's frame: gun lowered or drawn),
##   bullets: [[pos, dir], ...]}.
var frames: Array[Dictionary] = []
## Every enemy seen so far, in order (doors add more during the run).
var enemies: Array[Enemy] = []
## Per enemy: {texture, scale, hframes, vframes} of its drawn body, so the replay can draw it
## after it's gone.
var enemy_looks: Array[Dictionary] = []
## Per enemy index: {t, pos, rot} where it died. The replay leaves its body there.
var deaths: Dictionary = {}
## {t, pos, by_pot} for every kill; {t, pos, count} for every pot splash.
var kills: Array[Dictionary] = []
var splashes: Array[Dictionary] = []
var pickup_time: float = -1.0
## When the player reached the exit with the pot, or -1. Set by Run.
var escape_time: float = -1.0
var time: float = 0.0
var recording: bool = true

var _sample_wait: float = 0.0
var _index_of: Dictionary = {}  # Enemy -> index in `enemies`


func _ready() -> void:
	GameManager.enemy_died.connect(_on_enemy_died)


func _physics_process(delta: float) -> void:
	if not recording:
		return
	time += delta
	_sample_wait -= delta
	if _sample_wait > 0.0:
		return
	_sample_wait = 1.0 / SAMPLE_RATE
	_sample()


func stop() -> void:
	if recording:
		_sample()
	recording = false


func _sample() -> void:
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") as PlayerController
	var pot := Honeypot.find(tree)
	_register_new_enemies()

	var frame := {"t": time}
	if player:
		var body := player.sprite  # the look's body, or the placeholder sprite
		frame.player = [player.global_position, player.global_rotation, not player.is_dead,
			body.is_visible_in_tree(), body.texture, body.hframes, body.vframes, body.frame]
	if pot:
		if not pot.splashed.is_connected(_on_splashed):
			pot.splashed.connect(_on_splashed)
		frame.pot = [pot.global_position, pot.global_rotation, pot.scale.x, pot.pot_state,
			GameManager.harm_level()]
		if pickup_time < 0.0 and pot.pot_state == Honeypot.PotState.CARRIED:
			pickup_time = time

	var states: Array = []
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.current_state != Enemy.State.DEAD:
			var body := _body_of(enemy)
			states.append([enemy.global_position, enemy.global_rotation, body.frame if body else 0])
		else:
			states.append(null)
	frame.enemies = states

	var bullets: Array = []
	for node in tree.get_nodes_in_group("bullets"):
		var bullet := node as Bullet
		bullets.append([bullet.global_position, bullet.direction])
	frame.bullets = bullets
	frames.append(frame)


func _register_new_enemies() -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if _index_of.has(enemy):
			continue
		_index_of[enemy] = enemies.size()
		enemies.append(enemy)
		var body := _body_of(enemy)
		enemy_looks.append({"texture": body.texture if body else null,
			"scale": body.global_scale if body else Vector2.ONE,
			"hframes": body.hframes if body else 1, "vframes": body.vframes if body else 1})


## The sprite that draws the enemy: its look's body (CharacterLook), or the old Sprite2D.
func _body_of(enemy: Enemy) -> Sprite2D:
	var look := enemy.get_node_or_null("Look") as CharacterLook
	if look and look.body:
		return look.body
	return enemy.get_node_or_null("Sprite2D") as Sprite2D


func _on_enemy_died(enemy: Enemy) -> void:
	if not recording:
		return
	_register_new_enemies()
	kills.append({"t": time, "pos": enemy.global_position, "by_pot": false})
	if _index_of.has(enemy):
		deaths[_index_of[enemy]] = {"t": time, "pos": enemy.global_position, "rot": enemy.global_rotation}


func _on_splashed(position: Vector2, killed: int) -> void:
	splashes.append({"t": time, "pos": position, "count": killed})
	# The pot kills its enemies just before it sends this signal, in the same frame.
	for kill in kills:
		if kill.t == time:
			kill.by_pot = true


## The moments worth replaying as [start, end] times, in the order they happened.
## Kills close together make one moment; moments with more kills (and pot kills) win.
## With no kills at all (nobody died), the moment the player picked up the pot.
## If the player escaped, the last moment is always him walking out through the door.
func best_moments() -> Array[Vector2]:
	var groups: Array[Array] = []
	for kill in kills:
		if groups.is_empty() or kill.t - groups[-1][-1].t > COMBO_GAP:
			groups.append([kill])
		else:
			groups[-1].append(kill)

	var scored: Array = []
	for group in groups:
		var score := float(group.size() * group.size())
		for kill in group:
			if kill.by_pot:
				score += 0.5
		scored.append({"score": score, "start": group[0].t - LEAD_IN, "end": group[-1].t + FOLLOW_THROUGH})
	scored.sort_custom(func(a, b) -> bool: return a.score > b.score)

	var escaped := escape_time >= 0.0
	var moments: Array[Vector2] = []
	for entry in scored.slice(0, MAX_MOMENTS - 1 if escaped else MAX_MOMENTS):
		moments.append(Vector2(maxf(0.0, entry.start), minf(time, entry.end)))
	if moments.is_empty() and pickup_time >= 0.0:
		moments.append(Vector2(maxf(0.0, pickup_time - 1.0), minf(time, pickup_time + 2.0)))
	if escaped:
		# Runs to the end of the recording: through the door and gone.
		moments.append(Vector2(maxf(0.0, escape_time - ESCAPE_LEAD_IN), time))
	moments.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	# Clips that overlap play as one.
	var merged: Array[Vector2] = []
	for moment in moments:
		if not merged.is_empty() and moment.x <= merged[-1].y:
			merged[-1].y = maxf(merged[-1].y, moment.y)
		else:
			merged.append(moment)
	return merged


## The recorded frame at or just before time t (index), for the replay to interpolate from.
func frame_index_at(t: float) -> int:
	var low := 0
	var high := frames.size() - 1
	while low < high:
		var mid := (low + high + 1) / 2
		if frames[mid].t <= t:
			low = mid
		else:
			high = mid - 1
	return low
