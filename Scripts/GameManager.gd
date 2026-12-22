extends Node

signal combat_started
signal game_over_started
signal escaped(ending: String)
## An enemy died (the replay records it before it's freed).
signal enemy_died(enemy: Enemy)
## An innocent patient died (Patient.gd, just before it's freed). Patients nearby panic.
signal patient_died(patient: Node2D)

var is_combat_active: bool = false
## Options menu: the camera shake on hits and kills (BloodSystem.shake) on or off.
var screen_shake: bool = true
## Hearts the H cheat added (PlayerController.cheat_health); they stay for the whole session.
var bonus_health: int = 0
## True once the player has died, until the level restarts.
var is_game_over: bool = false
## Why the run ended: "shot", "captured" (caught holding the pot up), or "escaped" (walked out
## with the pot).
var game_over_reason: String = ""
## How many enemies died this run. The secret ending needs none.
var enemies_killed: int = 0
## How many innocent patients died this run (they are not enemies).
var patients_killed: int = 0
## After an escape: "secret", "good" or "bad" (design doc, Endings).
var ending: String = ""

## How the pot was used this run. In the real world it is a baby: the honey it lost is her
## blood, every block and throw hurt her. The ending reveal shows it (harm_level()).
var pot_blocks: int = 0
var pot_throws: int = 0
## Hard bounces off walls, furniture, doors and bodies while it flew.
var pot_wall_hits: int = 0
var pot_splash_kills: int = 0
## Share of the pot's honey lost (0..1).
var pot_honey_lost: float = 0.0
## How hurt she is at the escape: 0 untouched .. 4 dead. Set by LevelExit.
var harm: int = 0
## Debug builds (F7 in a level): the reveal plays at this harm level next (-1 = secret).
var debug_harm: int = 1

## Weights: points of harm per thing done to her. Honey lost counts in tenths of the pot (a
## block or a throw costs one each), a hard hit and a kill in the splash add a little.
const HARM_PER_HONEY := 10.0
const HARM_PER_WALL_HIT := 0.3
const HARM_PER_SPLASH_KILL := 0.15
## Harm points that reach levels 1, 2, 3 and 4.
const HARM_STEPS: Array[float] = [0.01, 3.0, 5.5, 8.5]
## Faster than this (px/s), a bounce counts as a hard hit.
const HARD_HIT_SPEED := 120.0

var _pot: Honeypot
var _pot_velocity := Vector2.ZERO


func _ready() -> void:
	# Keep listening for Enter even if the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)
	Settings.load_all()  # the saved volumes and screen shake (Scripts/Settings.gd)


# --- What the pot went through ----------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is Honeypot:
		var pot := node as Honeypot
		_pot = pot
		pot.blocked.connect(func() -> void: pot_blocks += 1)
		pot.thrown.connect(func() -> void: pot_throws += 1)
		pot.splashed.connect(func(_at: Vector2, killed: int) -> void: pot_splash_kills += killed)


## Watches the flying pot for hard bounces (it has no signal for them).
func _physics_process(_delta: float) -> void:
	if _pot == null or not is_instance_valid(_pot):
		_pot = null
		return
	if _pot.max_hp > 0 and not is_game_over:
		pot_honey_lost = clampf(1.0 - float(_pot.hp) / _pot.max_hp, 0.0, 1.0)
	var v := _pot.velocity if _pot.pot_state == Honeypot.PotState.FLYING else Vector2.ZERO
	if _pot_velocity.length() > HARD_HIT_SPEED and v != Vector2.ZERO 			and _pot_velocity.normalized().dot(v.normalized()) < 0.5:
		pot_wall_hits += 1
	_pot_velocity = v


## Harm points so far (see the HARM_ weights).
func harm_score() -> float:
	return pot_honey_lost * HARM_PER_HONEY + pot_wall_hits * HARM_PER_WALL_HIT 		+ pot_splash_kills * HARM_PER_SPLASH_KILL


## How hurt she is now: 0 untouched, 1 lightly hurt, 2 hurt, 3 badly hurt, 4 dead (also
## whenever the pot is empty).
func harm_level() -> int:
	if _pot and is_instance_valid(_pot) and _pot.hp <= 0:
		return 4
	if pot_honey_lost >= 1.0:
		return 4
	var score := harm_score()
	var level := 0
	for step in HARM_STEPS:
		if score >= step:
			level += 1
	return level


func start_combat() -> void:
	if is_combat_active:
		return

	is_combat_active = true
	combat_started.emit()
	# The alarm lights in the level start flashing.
	get_tree().call_group("alarm", "set_on", true)


## When the player died (ms): a click restarts only a moment after, not the held trigger.
var _over_at := 0
const CLICK_DELAY_MS := 700


## The player died. Enter (or a click) restarts the level from here.
func game_over(reason: String = "shot") -> void:
	if is_game_over:
		return

	is_game_over = true
	game_over_reason = reason
	_over_at = Time.get_ticks_msec()
	game_over_started.emit()


## The player walked out with the pot. Ends the run like a game over (the doors stop, Enter
## restarts), but with an ending instead of a death.
func escape(the_ending: String) -> void:
	if is_game_over:
		return
	is_game_over = true
	game_over_reason = "escaped"
	ending = the_ending
	escaped.emit(ending)


func enemy_killed(enemy: Enemy) -> void:
	enemies_killed += 1
	enemy_died.emit(enemy)


## A patient calls this when it dies.
func patient_killed(patient: Node2D) -> void:
	patients_killed += 1
	patient_died.emit(patient)


## The ending's words (design doc, Endings): short and cold. The reveal and the replay show
## them. level: how hurt she is (defaults to this run's).
func ending_text(the_ending: String, level: int = -1) -> String:
	if the_ending == "secret":
		return "Good ending\nHe's taking her back."
	match harm if level < 0 else level:
		0:
			return "She's asleep.\nShe never knew."
		1:
			return "She's crying.\nShe's alive."
		2:
			return "She's bleeding.\nShe's crying, quietly."
		3:
			return "She's breathing.\nBarely."
		_:
			return "She isn't moving."


## Reloads the current level from the start. This node lives on between scenes, so its own
## state is reset here too, or the enemies would start the new run already hostile.
func restart() -> void:
	reset_run()
	get_tree().reload_current_scene()


## Back to the state of a run that hasn't started (the ending does this before the menu).
func reset_run() -> void:
	is_combat_active = false
	is_game_over = false
	game_over_reason = ""
	enemies_killed = 0
	patients_killed = 0
	ending = ""
	pot_blocks = 0
	pot_throws = 0
	pot_wall_hits = 0
	pot_splash_kills = 0
	pot_honey_lost = 0.0
	harm = 0
	_pot = null
	_pot_velocity = Vector2.ZERO
	RunStats.note_reset()  # statistics build: respawn after a death, or an abandoned run
	get_tree().paused = false


## F11: full screen on and off, anywhere (it starts full screen: project.godot, display/window/size/mode).
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,
				DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_game_over or game_over_reason == "escaped":
		return  # the ending plays to the end and goes to the menu itself
	var enter: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]
	# a click too, but not one still held from the fight (only a moment after dying)
	var click: bool = event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and Time.get_ticks_msec() - _over_at > CLICK_DELAY_MS
	if enter or click:
		get_viewport().set_input_as_handled()
		restart()
