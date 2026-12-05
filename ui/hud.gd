extends CanvasLayer
## Placeholder HUD: HP, ammo, dash cooldown, how many Chasers are left, and a message in the middle.
## Reads the player and the pot every frame, so it needs no wiring. Drop hud.tscn into any level.
## The pot's HP is hidden on purpose (design doc), so it is not shown.

@onready var stats: Label = $Stats
@onready var message: Label = $Message
@onready var input_debug: Label = $InputDebug

var _chasers_at_start: int = -1


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null:
		return
	var pot := Honeypot.find(get_tree())

	var chasers := get_tree().get_nodes_in_group("chasers")
	if _chasers_at_start < 0:
		_chasers_at_start = chasers.size()

	var pistol := player.pistol
	var ammo := "reloading..." if pistol.is_reloading else "%d / %d" % [pistol.ammo, pistol.magazine_size]
	var dash := "ready" if player.dash_cooldown_left <= 0.0 else "%.1f s" % player.dash_cooldown_left
	stats.text = "HP  %d / %d\nAmmo  %s\nDash  %s\nChasers  %d" % [
		player.hp, player.max_hp, ammo, dash, chasers.size()]

	message.text = _message(player, pot, chasers)
	input_debug.text = _input_state() if OS.is_debug_build() else ""


## Shows which game keys the game receives right now, to check that input reaches the window.
func _input_state() -> String:
	var held: PackedStringArray = []
	for action in ["MoveUp", "MoveLeft", "MoveDown", "MoveRight", "Shoot", "RaisePot", "Reload", "Dash", "Melee"]:
		if Input.is_action_pressed(action):
			held.append(action)
	# The frame count shows whether the game is running at all (it stops if the editor pauses it).
	return "frame %d   input: %s" % [Engine.get_process_frames(), ", ".join(held) if held.size() > 0 else "-"]


func _message(player: PlayerController, pot: Honeypot, chasers: Array[Node]) -> String:
	if player.is_dead:
		return "Captured" if player.death_reason == "captured" else "You died"
	if pot and pot.is_warning():
		return "They're about to jump you. Lower the pot!  %.1f" % pot.time_to_capture()
	if _chasers_at_start > 0 and chasers.is_empty():
		return "Room cleared. Take the pot to the exit" if player.carried_pot else "Room cleared. Get the pot to the exit"
	if pot and pot.pot_state == Honeypot.PotState.GROUND and pot.throws == 0 and player.carried_pot == null:
		return "Pick up the pot"
	var peaceful := chasers.size() > 0 and chasers.all(
		func(c: Chaser) -> bool: return c.state == Chaser.State.PEACEFUL)
	if peaceful:
		return "They wait until you shoot"
	# The hold-and-throw hint comes after the first shot (design doc, Basic run).
	if player.carried_pot and not pot.was_raised_once:
		return "Hold RMB or Shift to raise the pot, LMB to throw it"
	return ""
