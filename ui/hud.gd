extends CanvasLayer
## Placeholder HUD: HP, ammo, dash cooldown, how many enemies are left, and a message in the middle.
## Reads the player and the enemies every frame, so it needs no wiring. Drop hud.tscn into any level.

const DAMAGE_FLASH_DURATION := 0.36
const DAMAGE_FLASH_OPACITY := 0.82

@onready var stats: Label = $Stats
@onready var message: Label = $Message
@onready var input_debug: Label = $InputDebug
@onready var damage_vignette: ColorRect = $DamageVignette

var _enemies_at_start: int = -1
var _player_seen: bool = false
var _damage_source: PlayerController
var _damage_fade: Tween


func _ready() -> void:
	_watch_damage(get_tree().get_first_node_in_group("player") as PlayerController)


func _process(_delta: float) -> void:
	var enemies := _living_enemies()
	# Enemies still behind enemy doors count too: the level isn't clear until they're out and dead.
	var waiting := EnemyDoor.waiting_in(get_tree())
	if _enemies_at_start < 0:
		_enemies_at_start = enemies.size() + waiting

	var player := get_tree().get_first_node_in_group("player") as PlayerController
	_watch_damage(player)
	if GameManager.game_over_reason == "escaped":
		stats.text = ""
		message.text = GameManager.ending_text(GameManager.ending) + "\n\nEnter to restart"
		input_debug.text = ""
		return
	if player == null or player.is_dead:
		# The player is removed from the level when it dies.
		stats.text = ""
		var ending := "Captured" if GameManager.game_over_reason == "captured" else "You died"
		message.text = ending + "\nEnter to restart" if _player_seen else ""
		input_debug.text = ""
		return
	_player_seen = true

	var pistol := player.pistol
	var ammo := "reloading..." if pistol.is_reloading else "%d / %d" % [pistol.ammo, pistol.magazine_size]
	var dash := "ready" if player.dash_cooldown_left <= 0.0 else "%.1f s" % player.dash_cooldown_left
	stats.text = "HP  %d / %d\nAmmo  %s\nDash  %s\nEnemies  %d" % [
		player.health, player.max_health, ammo, dash, enemies.size() + waiting]

	message.text = _message(player, enemies, waiting)
	input_debug.text = _input_state() if OS.is_debug_build() else ""


func _watch_damage(player: PlayerController) -> void:
	if is_instance_valid(_damage_source):
		if _damage_source == player:
			return
		_damage_source.damage_taken.disconnect(_flash_damage)
	_damage_source = player
	if player:
		player.damage_taken.connect(_flash_damage)


func _flash_damage() -> void:
	if _damage_fade and _damage_fade.is_valid():
		_damage_fade.kill()
	damage_vignette.self_modulate.a = DAMAGE_FLASH_OPACITY
	damage_vignette.show()
	_damage_fade = create_tween().set_ignore_time_scale(true)
	_damage_fade.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_damage_fade.tween_property(damage_vignette, "self_modulate:a", 0.0, DAMAGE_FLASH_DURATION)
	_damage_fade.tween_callback(damage_vignette.hide)


func _living_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	var level := get_tree().current_scene
	if level == null:
		return out
	for node in level.find_children("*", "CharacterBody2D", true, false):
		if node is Enemy and (node as Enemy).current_state != Enemy.State.DEAD:
			out.append(node)
	return out


func _near_exit(player: PlayerController) -> bool:
	var level := get_tree().current_scene
	if level == null:
		return false
	for exit in level.find_children("*", "LevelExit", true, false):
		if (exit as Node2D).global_position.distance_to(player.global_position) < 32.0:
			return true
	return false


## Shows which game keys the game receives right now, to check that input reaches the window.
func _input_state() -> String:
	var held: PackedStringArray = []
	for action in ["MoveUp", "MoveLeft", "MoveDown", "MoveRight", "Shoot", "RaisePot", "Reload", "Dash", "Melee"]:
		if Input.is_action_pressed(action):
			held.append(action)
	# The frame count shows whether the game is running at all (it stops if the editor pauses it).
	return "frame %d   input: %s" % [Engine.get_process_frames(), ", ".join(held) if held.size() > 0 else "-"]


func _message(player: PlayerController, enemies: Array[Enemy], waiting: int) -> String:
	var pot := Honeypot.find(get_tree())
	if player.carried_pot == null and _near_exit(player):
		return "The way out is shut. Bring the pot"
	if _enemies_at_start > 0 and enemies.is_empty() and waiting == 0:
		return "All clear. Get the pot to the exit" if pot and player.carried_pot == null \
			else "All clear. Get to the exit"
	if pot and pot.throws == 0 and pot.pot_state == Honeypot.PotState.GROUND:
		return "Find the pot"
	if not enemies.is_empty() and not GameManager.is_combat_active:
		return "They wait until you shoot"
	# The hold-and-throw hint comes after the first shot (design doc, Basic run).
	if player.carried_pot and not player.carried_pot.was_raised_once:
		return "Hold RMB or Shift to raise the pot, LMB to throw it"
	return ""
