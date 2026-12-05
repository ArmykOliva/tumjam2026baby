extends CanvasLayer
## Placeholder HUD: HP, ammo, dash cooldown, how many enemies are left, and a message in the middle.
## Reads the player and the enemies every frame, so it needs no wiring. Drop hud.tscn into any level.

@onready var stats: Label = $Stats
@onready var message: Label = $Message
@onready var input_debug: Label = $InputDebug

var _enemies_at_start: int = -1
var _player_seen: bool = false


func _process(_delta: float) -> void:
	var enemies := _living_enemies()
	# Enemies still behind enemy doors count too: the level isn't clear until they're out and dead.
	var waiting := EnemyDoor.waiting_in(get_tree())
	if _enemies_at_start < 0:
		_enemies_at_start = enemies.size() + waiting

	var player := get_tree().get_first_node_in_group("player") as PlayerController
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


func _living_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	var level := get_tree().current_scene
	if level == null:
		return out
	for node in level.find_children("*", "CharacterBody2D", true, false):
		if node is Enemy and (node as Enemy).current_state != Enemy.State.DEAD:
			out.append(node)
	return out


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
