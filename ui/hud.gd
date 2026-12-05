extends CanvasLayer
## Placeholder HUD: HP, the gun in hand and its ammo, dash cooldown, how many enemies are left, and
## a message in the middle. Bottom left: the gun panel (the gun, a pip per round, the 1 2 3 slots).
## Reads the player and the enemies every frame, so it needs no wiring. Drop hud.tscn into any level.

const HELP := "WASD move  LMB shoot  Wheel / 1 2 3 guns  R reload  Space dash  E punch\nRMB tap: throw the pot   RMB hold: block with it"

@onready var stats: Label = $Stats
@onready var message: Label = $Message
@onready var input_debug: Label = $InputDebug
@onready var help: Label = get_node_or_null("Help") as Label

var _enemies_at_start: int = -1
var _player_seen: bool = false
var _gun_panel: GunPanel
## Fiah's HP bar (top left) and revolver cylinder (bottom left, while the pistol is in hand), drawn
## for 1280x720, so at half size here.
var _hp_bar: HPBar
var _revolver: Revolver
var _revolver_rounds: int = -1


func _ready() -> void:
	if help:
		help.text = HELP
		help.offset_top = -34.0
	_gun_panel = GunPanel.new()
	_gun_panel.name = "GunPanel"
	_gun_panel.anchor_top = 1.0
	_gun_panel.anchor_bottom = 1.0
	_gun_panel.offset_left = 8.0
	_gun_panel.offset_top = -70.0
	_gun_panel.offset_right = 240.0
	_gun_panel.offset_bottom = -30.0
	_gun_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gun_panel)
	_hp_bar = HPBar.new()
	_hp_bar.name = "HPBar"
	_hp_bar.position = Vector2(8, 6)
	_hp_bar.scale = Vector2(0.5, 0.5)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hp_bar)
	stats.offset_top += 34.0
	stats.offset_bottom += 34.0
	_revolver = Revolver.new()
	_revolver.name = "Revolver"
	_revolver.handles_input = false
	_revolver.scale = Vector2(0.5, 0.5)
	_revolver.position = Vector2(10, get_viewport().get_visible_rect().size.y - 70.0 - 64.0)
	_revolver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_revolver)


func _process(_delta: float) -> void:
	var enemies := _living_enemies()
	# Enemies still behind enemy doors count too: the level isn't clear until they're out and dead.
	var waiting := EnemyDoor.waiting_in(get_tree())
	if _enemies_at_start < 0:
		_enemies_at_start = enemies.size() + waiting

	var player := get_tree().get_first_node_in_group("player") as PlayerController
	# No gun on show until he has had the pot: he walks in unarmed.
	_gun_panel.player = player if player and not player.is_dead and player.has_had_pot else null
	if GameManager.game_over_reason == "escaped":
		stats.text = ""
		message.text = GameManager.ending_text(GameManager.ending) + "\n\nEnter to restart"
		input_debug.text = ""
		_gun_panel.player = null
		_hp_bar.visible = false
		_revolver.visible = false
		return
	if player == null or player.is_dead:
		# The player is removed from the level when it dies.
		stats.text = ""
		var ending := "Captured" if GameManager.game_over_reason == "captured" else "You died"
		message.text = ending + "\nEnter to restart" if _player_seen else ""
		input_debug.text = ""
		_hp_bar.visible = false
		_revolver.visible = false
		return
	_player_seen = true

	var gun := player.gun
	var ammo := "reloading..." if gun.is_reloading else "%d / %d" % [gun.ammo, gun.magazine_size]
	var dash := "ready" if player.dash_cooldown_left <= 0.0 else "%.1f s" % player.dash_cooldown_left
	stats.text = "%s  %s\nDash  %s\nEnemies  %d" % [
		gun.display_name, ammo, dash, enemies.size() + waiting]
	_hp_bar.visible = true
	_hp_bar.max_hp = player.max_health
	_hp_bar.hp = player.health
	if player.has_had_pot:
		_update_revolver(gun)
	else:
		_revolver.visible = false
		stats.text = "Dash  %s\nEnemies  %d" % [dash, enemies.size() + waiting]

	message.text = _message(player, enemies, waiting)
	input_debug.text = _input_state() if OS.is_debug_build() else ""


## The revolver follows the pistol's magazine: a shot turns it one chamber, a finished reload
## spins it back full. Anything else (switching back to the pistol) snaps it.
func _update_revolver(gun: Pistol) -> void:
	_revolver.visible = gun.kind == "pistol"
	if not _revolver.visible:
		_revolver_rounds = -1
		return
	if gun.is_reloading:
		return
	var rounds := mini(gun.ammo, Revolver.SLOTS)
	if rounds == _revolver_rounds:
		return
	if rounds == _revolver_rounds - 1:
		_revolver.shoot()
	elif rounds == Revolver.SLOTS and _revolver_rounds >= 0:
		_revolver.reload()
	else:
		_revolver.set_rounds(rounds)
	_revolver_rounds = rounds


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
	# The throw-and-block hint comes after the first shot (design doc, Basic run).
	if player.carried_pot and not player.carried_pot.was_raised_once:
		return "Tap RMB or Shift to throw the pot, hold it to block bullets"
	return ""


## The gun in his hand (its floor drawing, twice the size), a pip per round in the magazine (red
## shells for the shotgun) that refill while he reloads, and the 1 2 3 slots: the guns he has are
## lit, the one in hand brightest. Pops when he switches.
class GunPanel extends Control:
	const BRASS := Color(0.86, 0.68, 0.3)
	const SHELL := Color(0.78, 0.18, 0.16)
	const EMPTY := Color(0.2, 0.2, 0.22, 0.8)
	const SLOTS := ["pistol", "smg", "shotgun"]

	var player: PlayerController:
		set(value):
			if value == player:
				return
			if player and player.gun_changed.is_connected(_on_gun_changed):
				player.gun_changed.disconnect(_on_gun_changed)
			player = value
			if player:
				player.gun_changed.connect(_on_gun_changed)
	var _pop: float = 0.0

	func _on_gun_changed(_gun: Pistol) -> void:
		_pop = 1.0

	func _process(delta: float) -> void:
		_pop = maxf(0.0, _pop - delta * 5.0)
		queue_redraw()

	func _draw() -> void:
		if player == null or player.gun == null:
			return
		var gun := player.gun
		var font := get_theme_default_font()
		# slots
		for i in SLOTS.size():
			var kind: String = SLOTS[i]
			var colour := Color(0.35, 0.35, 0.38, 0.8)
			if player.has_gun(kind):
				colour = Color(0.85, 0.85, 0.85)
			if gun.kind == kind:
				colour = Color(1.0, 0.85, 0.4)
			_text(font, Vector2(i * 10, 8), str(i + 1), 9, colour)
		# the gun, popping up a little when it's new in his hand
		var texture: Texture2D = WeaponPickup.TEXTURES.get(gun.kind)
		var x := 0.0
		if texture:
			var icon_size := texture.get_size() * (2.0 + _pop * 0.5)
			var icon_at := Vector2(0, 28) - Vector2(0, icon_size.y / 2.0) \
				- Vector2(icon_size.x - texture.get_size().x * 2.0, 0) / 2.0
			draw_texture_rect(texture, Rect2(icon_at.round(), icon_size.round()), false)
			x = texture.get_size().x * 2.0 + 4.0
		# rounds: filled for what's in the magazine (filling up while reloading)
		var shown := gun.ammo
		if gun.is_reloading:
			shown = int(gun.reload_progress() * gun.magazine_size)
		var shell := gun.kind == "shotgun"
		var pip := Vector2(3, 6) if shell else Vector2(2, 5)
		var step := pip.x + 1.0
		var per_row := maxi(1, int((size.x - x) / step))
		for i in (0 if gun.kind == "pistol" else gun.magazine_size):
			var row := floori(float(i) / per_row)
			var col := i % per_row
			var at := Vector2(x + col * step, 22 + row * (pip.y + 2))
			var filled := i < shown
			var colour := (SHELL if shell else BRASS) if filled else EMPTY
			if filled and gun.is_reloading:
				colour = Color(colour, 0.55)
			draw_rect(Rect2(at, pip), colour)
			if filled and shell:
				draw_rect(Rect2(at + Vector2(0, pip.y - 2), Vector2(pip.x, 2)), BRASS)  # the brass base
		var label := "%s  %d/%d" % [gun.display_name.to_upper(), gun.ammo, gun.magazine_size]
		if gun.is_reloading:
			label = "%s  RELOADING" % gun.display_name.to_upper()
		_text(font, Vector2(x, 18), label, 9, Color(1, 1, 1))

	func _text(font: Font, at: Vector2, text: String, font_size: int, colour: Color) -> void:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0, 0, 0))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
