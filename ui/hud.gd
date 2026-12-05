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
	if _enemies_at_start < 0:
		_enemies_at_start = enemies.size()

	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null or player.is_dead:
		# The player is removed from the level when it dies.
		stats.text = ""
		message.text = "You died\nEnter to restart" if _player_seen else ""
		input_debug.text = ""
		return
	_player_seen = true

	var pistol := player.pistol
	var ammo := "reloading..." if pistol.is_reloading else "%d / %d" % [pistol.ammo, pistol.magazine_size]
	var dash := "ready" if player.dash_cooldown_left <= 0.0 else "%.1f s" % player.dash_cooldown_left
	stats.text = "HP  %d / %d\nAmmo  %s\nDash  %s\nEnemies  %d" % [
		player.health, player.max_health, ammo, dash, enemies.size()]

	message.text = _message(enemies)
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
	for action in ["MoveUp", "MoveLeft", "MoveDown", "MoveRight", "Shoot", "Reload", "Dash", "Melee"]:
		if Input.is_action_pressed(action):
			held.append(action)
	# The frame count shows whether the game is running at all (it stops if the editor pauses it).
	return "frame %d   input: %s" % [Engine.get_process_frames(), ", ".join(held) if held.size() > 0 else "-"]


func _message(enemies: Array[Enemy]) -> String:
	if _enemies_at_start > 0 and enemies.is_empty():
		return "All clear. Get to the exit"
	if not enemies.is_empty() and not GameManager.is_combat_active:
		return "They wait until you shoot"
	return ""
