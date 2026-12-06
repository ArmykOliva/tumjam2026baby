class_name RunRecorder
extends Node
## Records the whole run for the real-world replay (design doc, Endings), across checkpoint
## respawns: every life is a Life in the static `lives` (it survives the level reload; Run clears
## it on a new game). 20 times a second: where the player, the pot and the bullets were, and the
## enemies and patients near him (body and legs as drawn, so the replay can walk them as the
## people they were). And everything that happened: every hit and kill (who, where, which way the
## shot went; patients: running, hiding), punches on the dead (Gore), the pot thrown, blocking
## shots, hitting walls, its splash kills.
## best_moments() picks the worst of it, always ending with the escape. Run owns one.

const SAMPLE_RATE := 20.0
## Characters farther than this from the player are not recorded (the replay follows him).
const NEAR := 460.0
## Events closer together than this make one moment.
const COMBO_GAP := 1.6
const LEAD_IN := 1.4
const FOLLOW_THROUGH := 1.4
const MAX_LENGTH := 6.5
## Moments besides the escape.
const MAX_MOMENTS := 7
## What he did with her (thrown, held up as a shield, into a wall, at them) and what he did to the
## dead (beaten): if he did it, the worst of each always makes the moments.
const BABY_USE := ["throw", "block", "wall", "splash"]
const CORPSE_USE := ["punch"]
## Not an event type: a kill whose victim was a mother (_shows).
const MOTHER_KILL := ["mother"]
## Several dead in one moment, said by who they were (_victims_of), the mothers and doctors first.
const VICTIM_ORDER := ["mother", "doctor", "person", "police officer", "SWAT officer", "police marksman"]
const PLURALS := {"mother": "mothers", "doctor": "doctors", "person": "people",
	"police officer": "police officers", "SWAT officer": "SWAT officers", "police marksman": "police marksmen"}
const NUMBER_WORDS := ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
## Each moment of a kind already picked (another police officer, another mother) counts this much
## less for the next pick: the moments show a bit of everything he did, not seven of one thing.
const REPEAT_FACTOR := 0.45
const ESCAPE_LEAD_IN := 2.5
## How bad each thing is, for picking the moments (the worst first).
const SCORE := {"patient": 10.0, "hiding": 4.0, "enemy": 3.0, "unarmed": 2.0, "by_pot": 3.0,
	"punch": 3.5, "throw": 6.0, "block": 5.0, "wall": 2.0, "splash": 2.0}

## One life (up to a death and a respawn, or to the escape).
class Life:
	extends RefCounted
	var frames: Array[Dictionary] = []
	## Per actor (enemy or patient, in the order first seen): {kind, type, dead}.
	var actors: Array[Dictionary] = []
	## Actor index -> {t, pos, dir}: where its body lies.
	var deaths: Dictionary = {}
	## Everything that happened, in order: {type, t, pos, ...} (see the recorder's _event calls).
	var events: Array[Dictionary] = []
	var time: float = 0.0
	## A life he died in: what happened up to its last checkpoint stays (the checkpoint keeps the
	## dead dead); the rest was undone by the respawn. The last life keeps everything.
	var canon_until: float = INF
	var escape_time: float = -1.0
	var pickup_time: float = -1.0
	var index: int = 0

	func is_canon(t: float) -> bool:
		return t <= canon_until


## Every life of this run, oldest first.
static var lives: Array = []
## The recorder recording now (Gore reports punches to it).
static var current: RunRecorder

var life: Life
var recording: bool = true
## Compatibility: the time of this life.
var time: float:
	get: return life.time if life else 0.0

var _sample_wait: float = 0.0
var _index_of: Dictionary = {}  # instance id -> actor index
var _nodes: Array = []  # actor index -> the node (may be freed)
var _health: Dictionary = {}  # actor index -> health last sample
var _state: Dictionary = {}  # actor index -> patient state last sample
var _pot: Honeypot
var _wall_hits: int = 0
var _checkpoint_seen = null


## A new run (a new game, a restart without a checkpoint): forget the old one.
static func clear_run() -> void:
	lives.clear()


func _ready() -> void:
	life = Life.new()
	# The life before this one ended in a death: only what its last checkpoint kept stays.
	if not lives.is_empty():
		var before: Life = lives[-1]
		if before.canon_until == INF:
			before.canon_until = -1.0
	life.index = lives.size()
	lives.append(life)
	current = self
	_checkpoint_seen = _checkpoint_saved()
	_wall_hits = GameManager.pot_wall_hits
	GameManager.enemy_died.connect(_on_enemy_died)
	GameManager.patient_died.connect(_on_patient_died)


func _exit_tree() -> void:
	if current == self:
		current = null


func _physics_process(delta: float) -> void:
	if not recording:
		return
	life.time += delta
	_sample_wait -= delta
	if _sample_wait > 0.0:
		return
	_sample_wait = 1.0 / SAMPLE_RATE
	_sample()


func stop() -> void:
	if recording:
		_sample()
	recording = false


## He reached the door with the pot.
func mark_escape() -> void:
	life.escape_time = life.time
	life.canon_until = INF


func _checkpoint_saved():
	var checkpoint := get_node_or_null("/root/Checkpoint")
	return checkpoint.get("saved") if checkpoint else null


func _event(data: Dictionary) -> void:
	data.t = life.time
	life.events.append(data)


# --- sampling ---------------------------------------------------------------------------------

func _sample() -> void:
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player") as PlayerController
	var pot := Honeypot.find(tree)
	_watch_pot(pot)
	# a checkpoint was saved: what happened so far stays, whatever comes after
	var saved = _checkpoint_saved()
	if saved != null and not is_same(saved, _checkpoint_seen):
		_checkpoint_seen = saved
		life.canon_until = life.time if not (saved as Dictionary).is_empty() else life.canon_until

	var frame := {"t": life.time}
	var centre := Vector2.INF
	if player and is_instance_valid(player):
		centre = player.global_position
		frame.player = _pose_of(player, player.look, player.sprite) + [not player.is_dead]
	if pot:
		frame.pot = [pot.global_position, pot.global_rotation, pot.scale.x, pot.pot_state,
			GameManager.harm_level(), pot.is_raised]
		if life.pickup_time < 0.0 and pot.pot_state == Honeypot.PotState.CARRIED:
			life.pickup_time = life.time
		if GameManager.pot_wall_hits > _wall_hits:
			_wall_hits = GameManager.pot_wall_hits
			_event({"type": "wall", "pos": pot.global_position, "harm": GameManager.harm_level()})

	var actors := {}
	for group in ["enemies", Patient.GROUP]:
		for node in tree.get_nodes_in_group(group):
			var who := node as CharacterBody2D
			if who == null or _dead(who):
				continue
			var index := _register(who)
			var health: int = who.get("health")
			if health < _health.get(index, health):
				_event({"type": "hit", "actor": index, "pos": who.global_position, "dir": _hit_dir(who)})
			_health[index] = health
			if who is Patient:
				_state[index] = (who as Patient).state
			if centre != Vector2.INF and who.global_position.distance_to(centre) > NEAR:
				continue
			var look := who.get_node_or_null("Look") as CharacterLook
			var pose := _pose_of(who, look, who.get_node_or_null("Sprite2D") as Sprite2D)
			pose.append(_state.get(index, 0))
			actors[index] = pose
	frame.actors = actors

	var bullets: Array = []
	for node in tree.get_nodes_in_group("bullets"):
		var bullet := node as Bullet
		if bullet:
			bullets.append([bullet.global_position, bullet.direction])
	frame.bullets = bullets
	life.frames.append(frame)


## [pos, rot, body texture, hframes, vframes, frame, legs texture or null, legs frame, legs rot,
## visible] of a character as drawn now.
func _pose_of(who: Node2D, look: CharacterLook, fallback: Sprite2D) -> Array:
	var body: Sprite2D = fallback
	if look and look.body:
		body = look.body
		if look.attack and look.attack.visible:
			body = look.attack
	if body == null:
		return [who.global_position, who.global_rotation, null, 1, 1, 0, null, 0, 0.0, false]
	var legs: Sprite2D = look.legs if look and look.legs and look.legs.visible else null
	return [body.global_position, body.global_rotation, body.texture, body.hframes, body.vframes,
		body.frame, legs.texture if legs else null, legs.frame if legs else 0,
		legs.global_rotation if legs else 0.0, who.is_visible_in_tree()]


func _dead(who: Node) -> bool:
	if who is Enemy:
		return (who as Enemy).current_state == Enemy.State.DEAD
	if who is Patient:
		return (who as Patient).state == Patient.State.DEAD
	return false


func _register(who: Node2D) -> int:
	var id := who.get_instance_id()
	if _index_of.has(id):
		return _index_of[id]
	var index := life.actors.size()
	_index_of[id] = index
	_nodes.append(who)
	var look := who.get_node_or_null("Look") as CharacterLook
	var body_sheet: Texture2D = look.body_sheet if look else null
	var real := CharacterLook.to_real(body_sheet)
	var type := "patient" if who is Patient else "enemy"
	if real and not real.resource_path.is_empty():
		type = real.resource_path.get_file().get_basename()
	life.actors.append({"kind": "patient" if who is Patient else "enemy", "type": type,
		"dead": look.dead_sheet if look else null})
	_health[index] = who.get("health")
	return index


func _hit_dir(who: Node) -> Vector2:
	var blood := BloodSystem.find(self)
	var dir := blood.last_hit_direction(who) if blood else Vector2.ZERO
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if dir == Vector2.ZERO and player and who is Node2D:
		dir = player.global_position.direction_to((who as Node2D).global_position)
	return dir.normalized()


# --- what happened ----------------------------------------------------------------------------

func _watch_pot(pot: Honeypot) -> void:
	if pot == null or pot == _pot:
		return
	_pot = pot
	pot.thrown.connect(func() -> void:
		_event({"type": "throw", "pos": pot.global_position, "dir": pot.velocity.normalized(),
			"harm": GameManager.harm_level()}))
	pot.blocked.connect(func() -> void:
		_event({"type": "block", "pos": pot.global_position, "harm": GameManager.harm_level()}))
	pot.splashed.connect(_on_splashed)


func _kill(who: Node2D, dir: Vector2, extra: Dictionary) -> void:
	if not recording:
		return
	var index := _register(who)
	var actor: Dictionary = life.actors[index]
	var by_pot := _pot != null and is_instance_valid(_pot) and _pot.pot_state == Honeypot.PotState.FLYING \
		and _pot.global_position.distance_to(who.global_position) < 40.0
	var data := {"type": "kill", "actor": index, "kind": actor.kind, "victim": actor.type,
		"pos": who.global_position, "dir": dir, "by_pot": by_pot}
	data.merge(extra)
	_event(data)
	var death := {"t": life.time, "pos": who.global_position, "dir": dir}
	life.deaths[index] = death
	# it flies back a little before its body is left: the body lies where it ends up
	who.tree_exiting.connect(func() -> void: death.pos = who.global_position, CONNECT_ONE_SHOT)


func _on_enemy_died(enemy: Enemy) -> void:
	_kill(enemy, _hit_dir(enemy), {})


func _on_patient_died(patient: Node2D) -> void:
	# Patient.die turned it to lie along the shot: it faces back the way the shot came
	var dir := -Vector2.from_angle(patient.global_rotation)
	var index := _register(patient)
	_kill(patient, dir, {"state": _state.get(index, Patient.State.CALM)})


func _on_splashed(position: Vector2, killed: int) -> void:
	if not recording:
		return
	_event({"type": "splash", "pos": position, "count": killed, "harm": GameManager.harm_level()})
	for event in life.events:
		if event.type == "kill" and event.t == life.time:
			event.by_pot = true


## Gore.punch_body calls this: a punch on a body on the floor.
static func note_punch(body: Node2D, direction: Vector2) -> void:
	if current == null or not current.recording or body == null:
		return
	var l: Life = current.life
	var best := -1
	var best_distance := 28.0
	for index in l.deaths:
		var d: float = (l.deaths[index].pos as Vector2).distance_to(body.global_position)
		if d < best_distance:
			best = index
			best_distance = d
	var kind := "enemy"
	if best >= 0:
		kind = l.actors[best].kind
	else:
		var sheet = body.get_meta(CharacterLook.SHEET_META, null)
		if sheet is Texture2D and (sheet as Texture2D).resource_path.contains("patients"):
			kind = "patient"
	current._event({"type": "punch", "actor": best, "kind": kind, "pos": body.global_position,
		"dir": direction.normalized(), "count": Gore.punches(body)})


# --- the moments ------------------------------------------------------------------------------

## How bad one event is.
static func score_of(event: Dictionary) -> float:
	match event.type:
		"kill":
			var s: float = SCORE.patient if event.kind == "patient" else SCORE.enemy
			if event.get("state", -1) == Patient.State.HIDING:
				s += SCORE.hiding
			if String(event.get("victim", "")).begins_with("doctor"):
				s += SCORE.unarmed
			if event.get("by_pot", false):
				s += SCORE.by_pot
			return s
		"punch":
			return SCORE.punch + (2.0 if event.kind == "patient" else 0.0)
		"throw":
			return SCORE.throw
		"block":
			return SCORE.block
		"wall":
			return SCORE.wall
		"splash":
			return SCORE.splash + 2.0 * event.count
	return 0.0


## The moments to replay, in the order they happened (life by life), each a Dictionary:
## {life, start, end, score, key (the worst event in it), caption, worst (the worst moment of all:
## it plays in slow motion), escape}. The worst things he did are picked first; the escape is
## always last. Without anything bad (the secret ending), the pickup and the escape.
static func best_moments() -> Array:
	var clusters: Array = []
	# what a respawn undid (after the last checkpoint of a life he died in): only for a mother's
	# death, when there is no other
	var undone: Array = []
	for l in lives:
		var life := l as Life
		for canon in [true, false]:
			var into: Array = clusters if canon else undone
			var group: Array = []
			for event in life.events:
				if life.is_canon(event.t) != canon or score_of(event) <= 0.0:
					continue
				if not group.is_empty() and event.t - group[-1].t > COMBO_GAP:
					into.append(_moment_of(life, group))
					group = []
				group.append(event)
			if not group.is_empty():
				into.append(_moment_of(life, group))
	# the worst first, but a kind already shown counts for less each time
	var chosen: Array = []
	var pool := clusters.duplicate()
	var shown := {}
	while chosen.size() < MAX_MOMENTS and not pool.is_empty():
		var best := 0
		var best_value := -1.0
		for i in pool.size():
			var value: float = pool[i].score * pow(REPEAT_FACTOR, shown.get(pool[i].kind, 0))
			if value > best_value:
				best_value = value
				best = i
		var picked: Dictionary = pool[best]
		pool.remove_at(best)
		chosen.append(picked)
		shown[picked.kind] = shown.get(picked.kind, 0) + 1
	clusters.sort_custom(func(a, b) -> bool: return a.score > b.score)
	undone.sort_custom(func(a, b) -> bool: return a.score > b.score)
	# always in it, if he did it: a mother killed, the baby used, a body beaten
	var musts := [MOTHER_KILL, BABY_USE, CORPSE_USE]
	for kinds in musts:
		if chosen.any(func(m: Dictionary) -> bool: return _shows(m, kinds)):
			continue
		var found: Dictionary = {}
		for c in clusters + (undone if kinds == MOTHER_KILL else []):
			if not chosen.has(c) and _shows(c, kinds):
				found = c
				break
		if found.is_empty():
			continue
		if chosen.size() >= MAX_MOMENTS:
			# the least bad moment makes room, unless it is the only one left showing one of these
			for i in range(chosen.size() - 1, -1, -1):
				var needed := false
				for k: Array in musts:
					if _shows(chosen[i], k) \
							and chosen.filter(func(m: Dictionary) -> bool: return _shows(m, k)).size() == 1:
						needed = true
				if not needed:
					chosen.remove_at(i)
					break
		chosen.append(found)
	chosen.sort_custom(func(a, b) -> bool: return a.score > b.score)
	if not chosen.is_empty():
		chosen[0].worst = true
	var last: Life = lives[-1] if not lives.is_empty() else null
	if chosen.is_empty() and last and last.pickup_time >= 0.0:
		chosen.append({"life": last, "start": maxf(0.0, last.pickup_time - 1.0),
			"end": minf(last.time, last.pickup_time + 2.5), "score": 0.0, "key": {},
			"caption": "He picked her up.", "worst": false, "escape": false})
	chosen.sort_custom(func(a, b) -> bool:
		return a.start < b.start if a.life == b.life else (a.life as Life).index < (b.life as Life).index)
	if last and last.escape_time >= 0.0:
		chosen.append({"life": last, "start": maxf(0.0, last.escape_time - ESCAPE_LEAD_IN),
			"end": last.time + 0.4, "score": 0.0, "key": {}, "first": last.escape_time,
			"last": last.escape_time, "caption": "He walked out with her.", "worst": false,
			"escape": true})
	# Clips that overlap are cut where one ends and the next begins (halfway between their
	# events): they play straight on, one after the other (`follows`: no cut to black).
	var out: Array = []
	for moment in chosen:
		moment.follows = false
		if not out.is_empty() and out[-1].life == moment.life and moment.start < out[-1].end:
			var before: Dictionary = out[-1]
			var cut := clampf((before.get("last", before.end) + moment.get("first", moment.start)) * 0.5,
				before.start + 0.5, moment.end - 0.5)
			before.end = cut
			moment.start = cut
			moment.follows = true
		out.append(moment)
	return out


## What kind of thing a moment is, for the variety: whose death (a mother, a police officer...),
## several at once, what he did with her, or to the dead.
static func _kind_of(key: Dictionary, kills: int) -> String:
	match key.get("type", ""):
		"kill":
			return "several" if kills > 1 else _who(key.get("victim", ""), key.get("kind", ""))
		"punch":
			return "corpse"
	return "baby"


## A moment has one of these in it (event types; MOTHER_KILL: a mother killed).
static func _shows(moment: Dictionary, kinds: Array) -> bool:
	for event in moment.get("group", []):
		if event.type in kinds:
			return true
		if kinds == MOTHER_KILL and event.type == "kill" and event.get("kind", "") == "patient":
			return true
	return false


## Who died in a moment, in words, the mothers and doctors first: "A mother and two police
## officers".
static func _victims_of(group: Array) -> String:
	var count := {}
	for event in group:
		if event.type == "kill":
			var who := _who(event.get("victim", ""), event.get("kind", ""))
			count[who] = count.get(who, 0) + 1
	var parts: Array[String] = []
	for who: String in VICTIM_ORDER:
		var n: int = count.get(who, 0)
		if n == 1:
			parts.append("someone" if who == "person" else "a " + who)
		elif n > 1:
			parts.append("%s %s" % [NUMBER_WORDS[n] if n < NUMBER_WORDS.size() else str(n), PLURALS[who]])
	var text: String = parts[0] if parts.size() == 1 else ", ".join(parts.slice(0, -1)) + " and " + parts[-1]
	return text.left(1).to_upper() + text.substr(1)


static func _moment_of(l: Life, group: Array) -> Dictionary:
	var score := 0.0
	var kills := 0
	var key: Dictionary = group[0]
	for event in group:
		var s := score_of(event)
		score += s
		if s > score_of(key):
			key = event
		if event.type == "kill":
			kills += 1
	if kills > 1:
		score += 3.0 * (kills - 1) * (kills - 1)
	var start: float = maxf(0.0, group[0].t - LEAD_IN)
	var end: float = minf(l.time, group[-1].t + FOLLOW_THROUGH)
	if end - start > MAX_LENGTH:
		start = maxf(0.0, key.t - LEAD_IN - 1.0)
		end = minf(l.time, start + MAX_LENGTH)
	return {"life": l, "start": start, "end": end, "score": score, "key": key,
		"first": group[0].t, "last": group[-1].t, "group": group, "kind": _kind_of(key, kills),
		"caption": caption_of(key, kills, group), "worst": false, "escape": false}


## A few cold words for what happened, one line: who it was and what ("Mother, she was hiding.").
## The replay whispers it over them; it names them, so their body gets no tag of its own.
static func caption_of(key: Dictionary, kills: int, group: Array) -> String:
	var throws := 0
	for event in group:
		throws += 1 if event.type == "throw" else 0
	match key.get("type", ""):
		"kill":
			var who := _who(key.get("victim", ""), key.kind)
			if kills > 1:
				if key.get("by_pot", false):
					return "%s, he threw the baby at them." % _victims_of(group)
				return "%s, in seconds." % _victims_of(group)
			if key.kind == "patient":
				match key.get("state", -1):
					Patient.State.HIDING:
						return "Mother, she was hiding."
					Patient.State.PANIC:
						return "Mother, she was running away."
				return "Mother, she never saw him coming."
			if key.get("by_pot", false):
				return "%s, he threw the baby at him." % (who.left(1).to_upper() + who.substr(1))
			match who:
				"doctor":
					return "Doctor, doing his job."
				"police officer":
					return "Police officer, answering the call."
				"SWAT officer":
					return "SWAT officer, sent in to stop him."
				"police marksman":
					return "Police marksman, there to end it."
			return "Someone, in the wrong place."
		"punch":
			if key.kind == "patient":
				return "Already dead, he kept hitting her."
			return "Already dead, he kept hitting him."
		"throw":
			return "He threw the baby." if throws < 2 else "He threw the baby, again."
		"block":
			return "He held the baby up as a shield."
		"wall":
			return "The baby hit the wall."
		"splash":
			return "He threw the baby at them."
	return ""


## Who someone really was, from their real-world drawing, in a word or two.
static func _who(type: String, kind: String) -> String:
	if kind == "patient" or type.begins_with("woman"):
		return "mother"
	# the real drawing's file name: police, swat, sniper, doctor_walk...
	if type.begins_with("police"):
		return "police officer"
	if type.begins_with("swat"):
		return "SWAT officer"
	if type.begins_with("sniper"):
		return "police marksman"
	if type.begins_with("doctor"):
		return "doctor"
	return "person"


## What someone really was, in a word (the tags on the bodies).
static func tag_of(type: String, kind: String) -> String:
	return _who(type, kind)


## The recorded frame of a life at or just before time t (index).
static func frame_index_at(l: Life, t: float) -> int:
	var low := 0
	var high := l.frames.size() - 1
	while low < high:
		var mid := (low + high + 1) / 2
		if l.frames[mid].t <= t:
			low = mid
		else:
			high = mid - 1
	return low
