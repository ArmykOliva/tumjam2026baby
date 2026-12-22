extends Node
## The story layer (autoload "Story"): the voices in his head, the story beats and the tutorial.
##
##  - Voices: whispers on screen (ui/voices.tscn). While he plays: ambient ones on a random
##    timer, scripted ones per story beat, and reactions to what he does: picking up the pot, the
##    first kill, the pot stopping a bullet, a throw, killing patients, the pot running low on
##    honey, dying, escaping. Anything else can whisper too: Story.whisper("honey...").
##  - Story beats: StoryTrigger areas in the level call Story.trigger(id). See trigger() for the
##    ids and what each one does.
##  - Tutorial prompts at the bottom of the screen (ui/tutorial.tscn): shoot at the penguins at
##    the door, throw and block with the pot after them, block when the pigs arrive.
##  - Short dialogues during play (dialogue/dialogue.tscn): the game pauses while they run.
## What it puts on screen goes into the current scene, so a restart or a new scene clears it.
## A level is any scene with a player in it (group "player").

signal beat_triggered(id: String)
signal dialogue_closed

const VOICES := preload("res://ui/voices.tscn")
const TUTORIAL := preload("res://ui/tutorial.tscn")
const DIALOGUE := preload("res://dialogue/dialogue.tscn")

## Ambient whispers, by how far he is.
const CALM: Array[String] = [
	"honeypot...", "sweet honeypot", "get the honeypot", "find it", "it's close", "you can smell it",
	"it's waiting for you", "sweet, sweet honeypot", "honeypot... honeypot...",
]
const CARRYING: Array[String] = [
	"it's yours", "don't let them take it", "they want to take it from you",
	"walk. just walk", "you're doing so well", "sweet honeypot",
]
const FIGHTING: Array[String] = [
	"don't let them", "they want to take it from you", "you're doing so well", "keep going",
	"it's yours", "nobody takes it from you", "faster", "don't stop",
	"they want it too",
]
const LEAKING: Array[String] = ["it's leaking", "careful", "don't spill it"]

## Seconds between ambient whispers (calm, fighting).
const AMBIENT_CALM := Vector2(12.0, 22.0)
const AMBIENT_FIGHT := Vector2(9.0, 16.0)
## Reactions to the same kind of thing come no closer together than this.
const REACTION_GAP := 2.5

## Things he has learned this game; their prompts don't come back after a restart.
var learned: Dictionary = {}
## Dialogues already played this game (after a restart the voices say it instead).
var dialogues_seen: Dictionary = {}

var _scene: Node
var _level: bool = false
var _voices: Voices
var _tutorial: Tutorial
var _dialogue: Node
var _player: PlayerController
var _pot: Honeypot
## Per level (reset on restart):
var _fired: Dictionary = {}
var _ambient_left: float = 3.0
var _last_lines: Array[String] = []
var _had_pot: bool = false
var _kills: int = 0
var _patients_seen: int = 0
var _low_said: Dictionary = {}
var _reaction_at: Dictionary = {}
var _groups_seen: Dictionary = {}
var _throws: int = 0
var _blocks: int = 0
var _raised_for: float = 0.0
## Prompts waiting for their turn ([id, seconds]), and the breather between two prompts.
const PROMPT_GAP := 0.8
var _waiting: Array = []
var _prompt_gap: float = 0.0
var _pending: Dictionary = {}  # prompt id -> true while it waits for him to carry the pot
var _prompt_left: Dictionary = {}  # prompt id -> seconds before it goes by itself
var _fade_next: Color = Color(0, 0, 0, 0)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	var gm := get_node_or_null("/root/GameManager")
	if gm:
		gm.enemy_died.connect(_on_enemy_died)
		gm.game_over_started.connect(_on_game_over)
		gm.escaped.connect(_on_escaped)
		gm.combat_started.connect(_on_combat_started)


## A new game from the menu: forget what he learned.
func new_game() -> void:
	learned.clear()
	dialogues_seen.clear()


## The next scene starts by fading in from this colour (the intro fades the hospital in from white).
func fade_in_next_scene(color: Color) -> void:
	_fade_next = color


# --- Story beats -------------------------------------------------------------------------------

## A story beat (StoryTrigger calls this when he walks in). Returns false for an unknown id.
##   enter_hospital  he walks into the hospital: the voices tell him to get the honey
##   pickup_room     the room with the pot: "there... it's yours"
##   penguins_door   the penguin doctors at the door try to stop him: a short dialogue, then
##                   the prompt to shoot (LMB)
##   after_penguins  past them (also when all of group story_penguins are dead): the prompts to
##                   throw (tap RMB) and block (hold RMB) with the pot
##   pigs_arrive     the pig police come in shooting (group story_pigs): the prompt to block
##                   their bullets with the pot (goes once a bullet is blocked)
##   boss_smg        the security office: the helmeted pig with the SMG (MiniBoss)
##   smg_room        more of them, hiding
##   boss_shotgun    the boiler room: the helmeted bear with the shotgun (MiniBoss)
##   patients_room   the patients' ward: the voices keep him from looking at them
##   exit_near       nearly out: "bring it to me"
func trigger(id: String) -> bool:
	_check_scene()
	_fired[id] = true
	beat_triggered.emit(id)
	match id:
		"enter_hospital":
			whisper("get the honeypot...", "player")
			whisper("sweet honeypot", "edge", false, 1.8)
			whisper("it's here. somewhere.", "edge", false, 4.0)
		"pickup_room":
			whisper("there. can you smell it?", "player")
			if _player and _player.carried_pot:
				whisper("it's yours now", "edge", false, 1.5)
			else:
				whisper("sweet, sweet honeypot", "edge", false, 1.5)
				whisper("take it. it's yours", "edge", false, 3.2)
		"penguins_door":
			_penguins_door()
		"after_penguins":
			whisper("good. good.", "player")
			whisper("you're doing so well", "edge", false, 1.6)
			_teach_pot()
		"pigs_arrive":
			whisper("pigs. they'll shoot", "player")
			whisper("hold it up. it keeps you safe", "edge", false, 1.4)
			_queue_prompt("block", 40.0)
		"boss_smg":
			whisper("that one's bigger", "player")
			whisper("he has a bigger gun. take it", "edge", false, 1.4)
		"smg_room":
			whisper("they hide in here", "edge")
		"boss_shotgun":
			whisper("a bear. a big one", "player")
			whisper("take what he's holding", "edge", false, 1.4)
		"patients_room":
			whisper("they want it too", "edge")
		"cafeteria":
			whisper("they're hungry", "edge")
			whisper("let them have it", "player", false, 1.4)
		"storeroom":
			whisper("close now. closer", "edge")
		"waiting_room":
			whisper("nearly out", "edge")
			whisper("look up", "player", false, 1.6)
		"gallery":
			whisper("they're waiting at the end", "edge")
			whisper("keep your head down", "player", false, 1.4)
		"pharmacy":
			whisper("so many little bottles...", "edge")
			whisper("big ones. careful", "player", false, 1.5)
		"exit_near":
			whisper("almost there...", "edge")
			whisper("bring it to me", "center", true, 0.8)
		_:
			push_warning("Story: no beat called '%s'" % id)
			return false
	return true


func has_fired(id: String) -> bool:
	return _fired.has(id)


## A miniboss went down and dropped its gun (MiniBoss).
func boss_down(_weapon: String) -> void:
	whisper("good. take it", "edge", false, 0.5)
	whisper("it's yours now", "player", false, 1.8)


## He walked up to the way out without the pot (objects/level_exit.gd): it stays shut, and the
## voice sends him back for it. Not again for a few seconds, so walking along the door isn't a
## stream of words.
func exit_without_pot() -> void:
	var now := Time.get_ticks_msec()
	if now - _no_pot_said_at < NO_POT_GAP_MS and _no_pot_said_at > 0:
		return
	_no_pot_said_at = now
	whisper("not without the honeypot", "center", true)
	whisper("go back. get the pot", "player", false, 1.2)

const NO_POT_GAP_MS := 6000
var _no_pot_said_at: int = 0


func _penguins_door() -> void:
	# They can only talk if one of them is still alive and nobody has started shooting yet.
	if _alive_in_group("story_penguins") == 0 or GameManager.is_combat_active:
		_show_shoot_prompt()
		return
	if not dialogues_seen.has("penguins_door"):
		dialogues_seen["penguins_door"] = true
		var text := ""
		if _player and _player.carried_pot:
			text = "<name PENGUIN>Sir! Sir, put the ba- SQUAWK! SQUAWK!<end>"
		else:
			text = "<name PENGUIN>Sir! You can't be in- SQUAWK!<end>"
		say(text, _show_shoot_prompt)
	else:
		whisper("they want to take it from you", "player")
		whisper("don't let them", "edge", false, 1.4)
		_show_shoot_prompt()


func _alive_in_group(group: String) -> int:
	var alive := 0
	for node in get_tree().get_nodes_in_group(group):
		if node is Enemy and (node as Enemy).current_state != Enemy.State.DEAD:
			alive += 1
	return alive


func _show_shoot_prompt() -> void:
	if learned.has("shoot") or (_level and GameManager.is_combat_active):
		return
	RunStats.note_shoot_prompt_shown()  # statistics build
	_show("shoot", 20.0)


## After the penguins: how to use the pot (once he has it).
func _teach_pot() -> void:
	if _fired.has("_pot_lesson"):
		return
	_fired["_pot_lesson"] = true
	_queue_prompt("throw", 25.0)


# --- Voices --------------------------------------------------------------------------------

## Whispers a line in the current scene. where: "edge", "player", "center" or "top"
## (ui/voices.gd). big: twice the size. delay: seconds from now (dropped if the scene changes).
func whisper(line: String, where: String = "edge", big: bool = false, delay: float = 0.0) -> void:
	if GameManager.game_over_reason == "escaped":
		return  # after the escape the voices are gone (also lines still waiting on a delay)
	if delay > 0.0:
		var scene_id := _scene_id()
		get_tree().create_timer(delay, true).timeout.connect(func() -> void:
			if _scene_id() == scene_id:
				whisper(line, where, big))
		return
	var v := voices()
	if v:
		v.say(line, where, big)


func _scene_id() -> int:
	var scene := get_tree().current_scene
	return scene.get_instance_id() if scene else 0


## The voices layer of the current scene (made on first use).
func voices() -> Voices:
	_check_scene()
	if _voices == null or not is_instance_valid(_voices):
		var scene := get_tree().current_scene
		if scene == null:
			return null
		_voices = VOICES.instantiate()
		scene.add_child(_voices)
	return _voices


func tutorial() -> Tutorial:
	_check_scene()
	if _tutorial == null or not is_instance_valid(_tutorial):
		var scene := get_tree().current_scene
		if scene == null:
			return null
		_tutorial = TUTORIAL.instantiate()
		scene.add_child(_tutorial)
	return _tutorial


## How many whispers are on screen.
func whisper_count() -> int:
	return _voices.count() if _voices and is_instance_valid(_voices) else 0


func _ambient(delta: float) -> void:
	if _dialogue or GameManager.is_game_over:
		return
	_ambient_left -= delta
	if _ambient_left > 0.0:
		return
	var range_s := AMBIENT_FIGHT if GameManager.is_combat_active else AMBIENT_CALM
	_ambient_left = randf_range(range_s.x, range_s.y)
	var pool: Array[String] = CALM
	if GameManager.is_combat_active:
		pool = FIGHTING
	elif _player and _player.carried_pot:
		pool = CARRYING
	if _pot and _pot.hp <= _pot.max_hp / 2 and randf() < 0.4:
		pool = LEAKING
	var where := "player" if randf() < 0.3 else "edge"
	whisper(_pick(pool), where)
	# sometimes a second voice right after the first, overlapping
	if randf() < 0.25:
		whisper(_pick(pool), "edge", false, randf_range(0.5, 1.2))


## A line from the pool, not one of the last few.
func _pick(pool: Array[String]) -> String:
	var options := pool.filter(func(l: String) -> bool: return not l in _last_lines)
	if options.is_empty():
		options = pool
	var line: String = options.pick_random()
	_last_lines.append(line)
	if _last_lines.size() > 4:
		_last_lines.pop_front()
	return line


## A reaction to something he did, at most every REACTION_GAP seconds per kind.
func _react(kind: String, lines: Array, where: String = "player", chance: float = 1.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_reaction_at.get(kind, -100.0)) < REACTION_GAP or randf() > chance:
		return
	_reaction_at[kind] = now
	whisper(lines.pick_random(), where)
	_ambient_left = maxf(_ambient_left, 3.0)  # not straight after


# --- Dialogue during play --------------------------------------------------------------------

## A short dialogue over the game (dialogue/dialogue.gd format). The game pauses until it's
## clicked through; then on_done runs.
func say(text: String, on_done: Callable = Callable()) -> void:
	if _dialogue:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var d := DIALOGUE.instantiate()
	d.dialogue_text = text
	d.next_scene = ""
	d.layer = 20
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.event.connect(_on_dialogue_event)
	_dialogue = d
	scene.add_child(d)
	get_tree().paused = true
	await d.dialogue_finished
	if is_instance_valid(d):
		var root := d.get_node_or_null("Root") as Control
		if root:
			var tween := d.create_tween()
			tween.tween_property(root, "modulate:a", 0.0, 0.2)
			tween.tween_callback(d.queue_free)
		else:
			d.queue_free()
	# Unpause a moment later, so the click that closed it doesn't count as a shot.
	await get_tree().create_timer(0.2, true).timeout
	_dialogue = null
	if get_tree().current_scene == scene and not GameManager.is_game_over:
		get_tree().paused = false
	dialogue_closed.emit()
	if on_done.is_valid() and get_tree().current_scene == scene:
		on_done.call()


func is_in_dialogue() -> bool:
	return _dialogue != null


func _on_dialogue_event(event_name: String) -> void:
	match event_name:
		_:
			whisper(event_name.replace("_", " "), "edge")


# --- Tutorial ------------------------------------------------------------------------------

const PROMPTS := {
	"shoot": ["lmb", "LMB", "SHOOT"],
	"throw": ["rmb_tap", "TAP RMB", "THROW THE HONEYPOT AT ENEMIES"],
	"hold": ["rmb_hold", "HOLD RMB", "BLOCK BULLETS WITH IT"],
	"block": ["rmb_hold", "HOLD RMB", "BLOCK THEIR BULLETS WITH THE HONEYPOT"],
	"move": ["key", "WASD", "MOVE"],
	"dash": ["key", "SPACE", "DASH"],
	"strike": ["key", "E", "STRIKE"],
	"reload": ["key", "R", "RELOAD"],
	"switch": ["wheel", "WHEEL", "SWITCH GUNS"],
}


## Shows a prompt; it goes by itself after `seconds` if he never does it. Only one at a time:
## if another is up (or one just went), this one waits its turn (_waiting).
func _show(id: String, seconds: float) -> void:
	if learned.has(id) or _prompt_left.has(id):
		return
	if not _prompt_left.is_empty() or _prompt_gap > 0.0:
		for w in _waiting:
			if w[0] == id:
				return
		_waiting.append([id, seconds])
		return
	var t := tutorial()
	if t == null:
		return
	var p: Array = PROMPTS[id]
	t.show_prompt(id, p[0], p[1], p[2])
	_prompt_left[id] = seconds


## Shows a prompt once he carries the pot.
func _queue_prompt(id: String, seconds: float) -> void:
	if learned.has(id):
		return
	_pending[id] = seconds


## He did it: the prompt goes (with a flash) and won't come back this game.
func _learn(id: String) -> void:
	learned[id] = true
	_pending.erase(id)
	if _prompt_left.has(id):
		_prompt_gap = PROMPT_GAP
	_prompt_left.erase(id)
	_waiting = _waiting.filter(func(w: Array) -> bool: return w[0] != id)
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.hide_prompt(id, true)


func _drop_prompt(id: String) -> void:
	_pending.erase(id)
	if _prompt_left.has(id):
		_prompt_gap = PROMPT_GAP
	_prompt_left.erase(id)
	_waiting = _waiting.filter(func(w: Array) -> bool: return w[0] != id)
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.hide_prompt(id, false)


func prompt_showing(id: String) -> bool:
	return _tutorial != null and is_instance_valid(_tutorial) and _tutorial.has_prompt(id)


func _update_tutorial(delta: float) -> void:
	_prompt_gap = maxf(0.0, _prompt_gap - delta)
	if _prompt_left.is_empty() and _prompt_gap <= 0.0 and not _waiting.is_empty():
		var next: Array = _waiting.pop_front()
		_show(next[0], next[1])
	var carrying := _player != null and _player.carried_pot != null
	for id in _pending.keys():
		# the throw is taught with someone to throw it at (in an empty hallway it means nothing)
		if carrying and (id != "throw" or _enemy_near(_player.global_position, THROW_TEACH_REACH)):
			var seconds: float = _pending[id]
			_pending.erase(id)
			if id == "block":
				_drop_prompt("hold")  # the same lesson, said for the pigs
			_show(id, seconds)
	for id in _prompt_left.keys():
		_prompt_left[id] -= delta
		if _prompt_left[id] <= 0.0:
			_drop_prompt(id)
	# Holding the pot up for a moment is enough for "hold".
	if _pot and _pot.is_raised:
		_raised_for += delta
		if _raised_for > 0.7 and prompt_showing("hold"):
			_learn("hold")
	# The penguins are down: no need to tell him to shoot, and on to the pot.
	if _group_cleared("story_penguins"):
		if prompt_showing("shoot"):
			_drop_prompt("shoot")
		if not _fired.has("after_penguins"):
			trigger("after_penguins")
	if _group_cleared("story_pigs") and (prompt_showing("block") or _pending.has("block")):
		_drop_prompt("block")


## True once the group had living enemies in this level and now has none.
func _group_cleared(group: String) -> bool:
	var alive := 0
	for node in get_tree().get_nodes_in_group(group):
		if node is Enemy and (node as Enemy).current_state != Enemy.State.DEAD:
			alive += 1
	if alive > 0:
		_groups_seen[group] = true
		return false
	return _groups_seen.get(group, false)


# --- Watching the level ------------------------------------------------------------------------

func _process(delta: float) -> void:
	_check_scene()
	if not _level or get_tree().paused:
		return
	_watch_player()
	_watch_controls(delta)
	_watch_pot()
	_watch_patients()
	_update_tutorial(delta)
	_ambient(delta)


func _check_scene() -> void:
	var scene := get_tree().current_scene
	if scene == _scene:
		return
	_scene = scene
	_voices = null
	_tutorial = null
	_dialogue = null
	_player = null
	_pot = null
	_fired.clear()
	_low_said.clear()
	_reaction_at.clear()
	_groups_seen.clear()
	_pending.clear()
	_prompt_left.clear()
	_waiting.clear()
	_prompt_gap = 0.0
	_last_lines.clear()
	_had_pot = false
	_kills = 0
	_throws = 0
	_blocks = 0
	_raised_for = 0.0
	_patients_seen = _patients_killed()
	_ambient_left = randf_range(2.5, 4.0)
	_level = scene != null and get_tree().get_first_node_in_group("player") != null
	if scene and _fade_next.a > 0.0:
		_fade_in(scene, _fade_next)
		_fade_next = Color(0, 0, 0, 0)


func _fade_in(scene: Node, color: Color) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	scene.add_child.call_deferred(layer)
	var tween := layer.create_tween()
	tween.tween_interval(0.25)
	tween.tween_property(rect, "color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(layer.queue_free)


func _watch_player() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as PlayerController
	if _player == null or _player.is_dead:
		return
	# The first time he picks it up (later pick-ups after a throw stay quiet).
	if _player.carried_pot and not _had_pot:
		_had_pot = true
		_pickup_moment()
		whisper(["it's yours", "sweet honeypot"].pick_random(), "edge", false, 2.2)


func _watch_pot() -> void:
	if _pot == null or not is_instance_valid(_pot):
		_pot = Honeypot.find(get_tree())
		if _pot == null:
			return
		if _pot.has_signal("blocked"):
			_pot.blocked.connect(_on_pot_blocked)
		if _pot.has_signal("thrown"):
			_pot.thrown.connect(_on_pot_thrown)
		if _pot.has_signal("splashed"):
			_pot.splashed.connect(_on_pot_splashed)
	if not _pot.is_raised:
		_raised_for = 0.0
	var hp: int = _pot.hp
	if hp <= 0:
		_low_once("empty", "no... no...")
	elif hp <= maxi(1, _pot.max_hp / 4):
		_low_once("quiet", "careful...")
	elif hp <= _pot.max_hp / 2:
		_low_once("leaking", "it's leaking...")


func _low_once(key: String, line: String) -> void:
	if _low_said.has(key):
		return
	_low_said[key] = true
	whisper(line, "player")


func _patients_killed() -> int:
	var gm := get_node_or_null("/root/GameManager")
	if gm and "patients_killed" in gm:
		return int(gm.get("patients_killed"))
	return 0


func _watch_patients() -> void:
	var n := _patients_killed()
	if n <= _patients_seen:
		_patients_seen = n
		return
	var first := _patients_seen == 0
	_patients_seen = n
	if first:
		whisper("they were in the way", "player")
		whisper("only the honeypot matters", "edge", false, 1.4)
	else:
		_react("patient", ["only the honeypot matters", "they would have taken it"], "player", 0.7)


# --- Reactions ---------------------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	# A bullet from the player's gun (the player_bullets layer, 5): he shot.
	if _level and node is Bullet and (node as Bullet).get_collision_layer_value(5):
		_on_player_shot()


func _on_player_shot() -> void:
	if prompt_showing("shoot") or not learned.has("shoot"):
		_learn("shoot")


func _on_combat_started() -> void:
	if prompt_showing("shoot"):
		_learn("shoot")


func _on_enemy_died(_enemy: Node) -> void:
	if not _level:
		return
	_kills += 1
	if _kills == 1:
		whisper("good.", "player")
		_reaction_at["kill"] = Time.get_ticks_msec() / 1000.0
	else:
		_react("kill", ["another one", "good", "keep going", "more"], "player", 0.35)


func _on_pot_blocked() -> void:
	_blocks += 1
	if prompt_showing("block") or _pending.has("block"):
		_learn("block")
	if prompt_showing("hold"):
		_learn("hold")
	if _blocks == 1:
		whisper("careful! don't spill it", "player")
		_reaction_at["block"] = Time.get_ticks_msec() / 1000.0
	else:
		_react("block", ["careful", "it's leaking"], "player", 0.4)


func _on_pot_thrown() -> void:
	_throws += 1
	if prompt_showing("throw") or _pending.has("throw"):
		_learn("throw")
	if _throws == 1:
		_react("throw", ["careful with it!"], "player")
	else:
		_react("throw", ["not like that", "pick it up. pick it up"], "player", 0.3)


func _on_pot_splashed(_at: Vector2, killed: int) -> void:
	if killed >= 2:
		_react("splash", ["sweet...", "so sweet", "yes"], "player", 0.6)


func _on_game_over() -> void:
	if not _level:
		return
	_pending.clear()
	_prompt_left.clear()
	_waiting.clear()
	_prompt_gap = 0.0
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.hide_all()
	if GameManager.game_over_reason in ["shot", "captured"]:
		# the voices go quiet; its "again." is on the death screen (ui/death_screen.gd)
		if _voices and is_instance_valid(_voices):
			_voices.hush(0.3)


func _on_escaped(_ending: String) -> void:
	if not _level:
		return
	_pending.clear()
	_prompt_left.clear()
	_waiting.clear()
	_prompt_gap = 0.0
	if _tutorial and is_instance_valid(_tutorial):
		_tutorial.hide_all()
	# The voices stop dead, mid-word (the ending reveal, ui/ending/ending_reveal.gd). From
	# here on whisper() says nothing; the reveal says its one last line itself.
	if _voices and is_instance_valid(_voices):
		for w in _voices.whispers():
			w.queue_free()


# --- The controls, taught when they matter -------------------------------------------------------

var _controls_scene: Node
var _level_time: float = 0.0
var _start_position := Vector2.INF
var _gun_kind: String = ""
var _dash_shown: bool = false


func _watch_controls(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene != _controls_scene:
		_controls_scene = scene
		_level_time = 0.0
		_start_position = Vector2.INF
		_gun_kind = ""
		_dash_shown = false
	if _player == null or not is_instance_valid(_player) or _player.is_dead:
		return
	_level_time += delta
	if _start_position == Vector2.INF:
		_start_position = _player.global_position
	# WASD first
	if not learned.has("move"):
		if _player.global_position.distance_to(_start_position) > 48.0:
			_learn("move")
		elif _level_time > 1.5 and not prompt_showing("move"):
			_show("move", 30.0)
	# SPACE once it's useful: the first time he gets hurt (after he has learned to shoot)
	if not learned.has("dash"):
		if _player.is_dashing():
			_learn("dash")
		elif not _dash_shown and learned.has("shoot") and _player.health < _player.max_health:
			_dash_shown = true  # only once per level
			_show("dash", 12.0)
	# E: once he can shoot, when someone (or a body) is within reach
	if not learned.has("strike") and learned.has("shoot"):
		if Input.is_action_just_pressed("Melee"):
			_learn("strike")
		elif not prompt_showing("strike") and _someone_near(_player.global_position, 56.0):
			_show("strike", 10.0)
	# the wheel: once he owns a second gun (reloading is automatic: no prompt for it)
	var gun = _player.get("gun")
	if gun and _player.get("has_had_pot"):
		var kind: String = gun.kind
		if not learned.has("switch"):
			if prompt_showing("switch") and _gun_kind != "" and kind != _gun_kind:
				_learn("switch")
			elif _player.guns.size() >= 2 and not prompt_showing("switch"):
				_show("switch", 14.0)
		_gun_kind = kind


## A living enemy this close (the throw prompt waits for one).
const THROW_TEACH_REACH := 200.0

func _enemy_near(at: Vector2, reach: float) -> bool:
	for node in get_tree().get_nodes_in_group("enemies"):
		if node is Enemy and (node as Enemy).current_state != Enemy.State.DEAD 				and (node as Node2D).global_position.distance_to(at) < reach:
			return true
	return false


func _someone_near(at: Vector2, reach: float) -> bool:
	for group in ["enemies", "bodies"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and (node as Node2D).global_position.distance_to(at) < reach:
				return true
	for node in get_tree().current_scene.find_children("*", "CharacterBody2D", true, false):
		if node is Patient and (node as Node2D).global_position.distance_to(at) < reach:
			return true
	return false


# --- The first pickup ------------------------------------------------------------------------

const PICKUP_TEXT := "sweet honeypot"
const PICKUP_ZOOM := 1.6

## He has it: the camera leans in and "sweet honey pot" rises over him. On a layer that follows
## the camera, so the dark start doesn't swallow it.
func _pickup_moment() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var scene := get_tree().current_scene
	Sfx.play("honey_moment")
	var cam := get_viewport().get_camera_2d()
	if cam:
		var base := cam.zoom
		var zoom := create_tween()
		zoom.tween_property(cam, "zoom", base * PICKUP_ZOOM, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		zoom.tween_interval(1.4)
		zoom.tween_property(cam, "zoom", base, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var layer := CanvasLayer.new()
	layer.name = "PickupMoment"
	layer.follow_viewport_enabled = true
	layer.layer = 2
	scene.add_child(layer)
	var at := _player.global_position

	# the words: honey, with a dark shadow, popping in, rising and fading
	var words := Node2D.new()
	layer.add_child(words)
	words.position = at + Vector2(0, -36)
	for shadow in [true, false]:
		var label := PixelLabel.new()
		label.pixel_scale = 1
		label.text = PICKUP_TEXT
		label.color = Color(0.25, 0.12, 0.0, 0.9) if shadow else Color(1.0, 0.82, 0.3)
		words.add_child(label)
		label.position = -label.size / 2.0 + (Vector2(1, 1) if shadow else Vector2.ZERO)
	words.scale = Vector2(0.2, 0.2)
	words.modulate.a = 0.0
	var tw := words.create_tween()
	tw.tween_property(words, "scale", Vector2(1.15, 1.15), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(words, "modulate:a", 1.0, 0.12)
	tw.tween_property(words, "scale", Vector2.ONE, 0.12)
	tw.tween_property(words, "position", words.position + Vector2(0, -8), 1.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(words, "modulate:a", 0.0, 0.5)
	tw.tween_callback(layer.queue_free)
