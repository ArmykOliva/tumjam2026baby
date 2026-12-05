extends CanvasLayer
## Placeholder HUD: HP, ammo, how many Chasers are left, and a message in the middle.
## Reads the player every frame, so it needs no wiring. Drop hud.tscn into any level.

@onready var stats: Label = $Stats
@onready var message: Label = $Message

var _chasers_at_start: int = -1


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null:
		return

	var chasers := get_tree().get_nodes_in_group("chasers")
	if _chasers_at_start < 0:
		_chasers_at_start = chasers.size()

	var pistol := player.pistol
	var ammo := "reloading..." if pistol.is_reloading else "%d / %d" % [pistol.ammo, pistol.magazine_size]
	stats.text = "HP  %d / %d\nAmmo  %s\nChasers  %d" % [player.hp, player.max_hp, ammo, chasers.size()]

	if player.is_dead:
		message.text = "You died"
	elif _chasers_at_start > 0 and chasers.is_empty():
		message.text = "Room cleared\nEnter to restart"
	elif chasers.size() > 0 and chasers.all(func(c: Chaser) -> bool: return c.state == Chaser.State.PEACEFUL):
		message.text = "They wait until you shoot"
	else:
		message.text = ""
