extends CanvasLayer
## The in-game HUD, all in Fiah's style (drawn for 1280x720, so at half size here):
##   - top left: his health as chunky cells (HPCells): they burst when he's hit, pop back when he
##     heals and beat like a heart when he's low;
##   - bottom left: the ammo of the gun in his hand: her revolver cylinder for the pistol, the stick
##     mag for the SMG (SmgMag), the side saddle for the shotgun (ShellHolder), sitting on the
##     bottom edge; switching guns slides the old one out and the new one in from below; to its
##     right the three gun slots (GunSlots): the guns he has, the one in hand lit.
## No guns on show until he has had the pot (he walks in unarmed). When he dies everything goes and
## the death screen plays (DeathScreen: YOU DIED or CAPTURED, Enter to go again); after the escape
## the ending shows its own text, so the HUD shows nothing.
## Reads the player every frame, so it needs no wiring. Drop hud.tscn into any level.

const MARGIN := 8.0
## Between the HP cells and the gun widget.
const GAP := 8.0
## Between the HP cells and the slots under them.
const SLOTS_GAP := 4.0
## Between the HP cells and the dash meter under them.
const DASH_GAP := 3.0
const SLIDE := 24.0
const SLIDE_TIME := 0.18
## For this long after the level loads the health just shows (a checkpoint sets it after loading).
const SETTLE_TIME := 0.5

@onready var message: Label = $Message

var _player_seen: bool = false
var _hp: HPCells
var _slots: GunSlots
var _widgets := {}  # kind -> the widget showing that gun's ammo
var _shown_kind := ""
var _slide_tweens := {}
## What the shown widget shows, and how far the reload has got (the SMG's mag out / in, the
## shotgun's shells loaded and its pump).
var _rounds: int = -1
var _mag_out: bool = false
var _mag_in: bool = false
var _pumped: bool = false
var _message_text := ""
var _death: DeathScreen
var _dash: DashMeter
var _boss_bar: BossBar
var _time := 0.0


func _ready() -> void:
	message.visible = false  # the death has its own screen now (DeathScreen)
	_death = DeathScreen.new()
	_death.name = "DeathScreen"
	add_child(_death)
	_hp = HPCells.new()
	_hp.name = "HPCells"
	_hp.position = Vector2(MARGIN, MARGIN)
	_hp.scale = Vector2(0.5, 0.5)
	add_child(_hp)
	_dash = DashMeter.new()
	_dash.name = "DashMeter"
	_dash.scale = Vector2(0.5, 0.5)
	_dash.position = Vector2(MARGIN, MARGIN + HPCells.CELL.y * 0.5 + DASH_GAP)
	add_child(_dash)
	_dash.visible = false
	_boss_bar = BossBar.new()
	_boss_bar.name = "BossBar"
	add_child(_boss_bar)
	_slots = GunSlots.new()
	_slots.name = "GunSlots"
	_slots.scale = Vector2(0.5, 0.5)
	add_child(_slots)
	_slots.visible = false
	var revolver := Revolver.new()
	revolver.handles_input = false
	_add_widget("pistol", revolver)
	_add_widget("smg", SmgMag.new())
	_add_widget("shotgun", ShellHolder.new())
	_place_slots()


## Bottom left: the gun's widget sits on the bottom edge (each its own height); the gun slots
## are to the right of the widgets, on the same bottom edge.
func _at(widget: Control) -> Vector2:
	var view := get_viewport().get_visible_rect().size
	return Vector2(MARGIN, view.y - MARGIN - widget.size.y * widget.scale.y).round()


func _place_slots() -> void:
	var view := get_viewport().get_visible_rect().size
	var widest := 0.0
	for kind in _widgets:
		var w: Control = _widgets[kind]
		widest = maxf(widest, w.size.x * w.scale.x)
	_slots.position = Vector2(MARGIN + widest + GAP, view.y - MARGIN - _slots.size.y * _slots.scale.y).round()


func _add_widget(kind: String, widget: Control) -> void:
	widget.name = kind.capitalize() + "Ammo"
	widget.scale = Vector2(0.5, 0.5)
	widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(widget)
	widget.position = _at(widget)
	widget.visible = false
	_widgets[kind] = widget


func _process(delta: float) -> void:
	_time += delta
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if GameManager.game_over_reason == "escaped":
		# the ending reveal and the replay show their own text
		_set_message("")
		_hide_all()
		return
	if player == null or player.is_dead:
		# The player is removed from the level when it dies: the death screen (ui/death_screen.gd).
		if _player_seen and GameManager.is_game_over:
			_death.play(GameManager.game_over_reason)
		_hide_all()
		return
	_player_seen = true
	_set_message("")
	_boss_bar.visible = true
	_boss_bar.track(get_tree())

	_hp.visible = true
	if _time < SETTLE_TIME:
		_hp.snap()
	_hp.set_hp(player.health, player.max_health)
	_dash.visible = true
	_dash.set_charge(1.0 - player.dash_cooldown_left / maxf(player.dash_cooldown, 0.01))
	# No gun on show until he has had the pot: he walks in unarmed.
	if not player.has_had_pot or player.gun == null:
		_slots.visible = false
		_show_kind("")
		return
	_slots.visible = true
	_slots.show_guns(player)
	var gun := player.gun
	if gun.kind != _shown_kind:
		_show_kind(gun.kind, gun)
	_drive(gun)
	if Input.is_action_just_pressed("Shoot") and (gun.ammo <= 0 or gun.is_reloading) \
			and not player.is_pot_raised():
		var widget: Control = _widgets.get(gun.kind)
		if widget and widget.has_method("jam"):
			widget.jam()


func _set_message(text: String) -> void:
	if text == _message_text:
		return
	_message_text = text
	message.text = text
	if text != "":
		# the death line drops in
		message.pivot_offset = message.size / 2.0
		message.modulate.a = 0.0
		message.scale = Vector2(1.6, 1.6)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(message, "modulate:a", 1.0, 0.25)
		tw.tween_property(message, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _hide_all() -> void:
	_boss_bar.visible = false
	_dash.visible = false
	_hp.visible = false
	_slots.visible = false
	_show_kind("")


## Slides the old gun's widget out and the new one in, showing the gun's magazine as it is.
func _show_kind(kind: String, gun: Pistol = null) -> void:
	if kind == _shown_kind:
		return
	if _shown_kind != "" and kind != "" and gun:
		Sfx.play("ui_gun_slide")  # a switch from one gun to another
	if _widgets.has(_shown_kind):
		_slide(_widgets[_shown_kind], false)
	_shown_kind = kind
	_rounds = -1
	_mag_out = false
	_mag_in = false
	_pumped = false
	if gun and _widgets.has(kind):
		var widget: Control = _widgets[kind]
		widget.set_rounds(gun.ammo)
		_rounds = gun.ammo
		_slide(widget, true)


func _slide(widget: Control, show: bool) -> void:
	var old: Tween = _slide_tweens.get(widget)
	if old and old.is_valid():
		old.kill()
	var tw := create_tween().set_parallel(true)
	_slide_tweens[widget] = tw
	if show:
		widget.visible = true
		widget.position = _at(widget) + Vector2(0, SLIDE)
		widget.modulate.a = 0.0
		tw.tween_property(widget, "position", _at(widget), SLIDE_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(widget, "modulate:a", 1.0, SLIDE_TIME * 0.6)
	else:
		tw.tween_property(widget, "position", _at(widget) + Vector2(-SLIDE, 0), SLIDE_TIME * 0.8).set_ease(Tween.EASE_IN)
		tw.tween_property(widget, "modulate:a", 0.0, SLIDE_TIME * 0.8)
		tw.chain().tween_callback(widget.hide)


## Plays what happened to the gun's magazine since the last frame on its widget.
func _drive(gun: Pistol) -> void:
	var widget: Control = _widgets.get(gun.kind)
	if widget == null:
		return
	match gun.kind:
		"pistol":
			_drive_revolver(widget as Revolver, gun)
		"smg":
			_drive_mag(widget as SmgMag, gun)
		"shotgun":
			_drive_shells(widget as ShellHolder, gun)


## The revolver follows the pistol's magazine: a shot turns it one chamber, a finished reload
## spins it back full. Anything else snaps it.
func _drive_revolver(revolver: Revolver, gun: Pistol) -> void:
	if gun.is_reloading:
		return
	var rounds := mini(gun.ammo, Revolver.SLOTS)
	if rounds == _rounds:
		return
	if rounds < _rounds and _rounds - rounds <= 2:
		for i in _rounds - rounds:
			revolver.shoot()
	elif rounds == Revolver.SLOTS and _rounds >= 0:
		revolver.reload()
	else:
		revolver.set_rounds(rounds)
	_rounds = rounds


## The mag drops out as the reload starts and a full one goes in when his hand slams it home
## (reload frame 3, the click).
func _drive_mag(mag: SmgMag, gun: Pistol) -> void:
	if gun.is_reloading:
		if not _mag_out:
			_mag_out = true
			mag.drop()
		if not _mag_in and gun.reload_frame() >= 3:
			_mag_in = true
			mag.insert()
			_rounds = gun.magazine_size
		return
	_mag_out = false
	_mag_in = false
	if gun.ammo == _rounds:
		return
	if gun.ammo < _rounds and _rounds - gun.ammo <= 3:
		for i in _rounds - gun.ammo:
			mag.shoot()
	elif gun.ammo == gun.magazine_size and _rounds >= 0:
		mag.insert()
	else:
		mag.set_rounds(gun.ammo)
	_rounds = gun.ammo


## A shell slides in for every shell his hand pushes in (reload frame 2), the holder kicks at the pump.
func _drive_shells(holder: ShellHolder, gun: Pistol) -> void:
	if gun.is_reloading:
		var steps := gun.reload_steps(gun.magazine_size - gun.ammo)
		var at := mini(int(gun.reload_progress() * steps.size()), steps.size() - 1)
		var loaded := 0
		var pumped := false
		for i in at + 1:
			if steps[i] == 2:
				loaded += 1
			elif steps[i] == 3:
				pumped = true
		var shown := mini(gun.ammo + loaded, gun.magazine_size)
		while _rounds < shown:
			holder.load_shell()
			_rounds += 1
		if pumped and not _pumped:
			_pumped = true
			holder.pump()
		return
	_pumped = false
	if gun.ammo == _rounds:
		return
	if gun.ammo < _rounds and _rounds - gun.ammo <= 2:
		for i in _rounds - gun.ammo:
			holder.shoot()
	elif gun.ammo > _rounds and _rounds >= 0:
		while _rounds < gun.ammo:
			holder.load_shell()
			_rounds += 1
		holder.pump()
	else:
		holder.set_rounds(gun.ammo)
	_rounds = gun.ammo
