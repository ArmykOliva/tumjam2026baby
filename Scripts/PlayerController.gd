class_name PlayerController
extends CharacterBody2D
## The player.
##   - WASD walk, Space dash, the body turns to the cursor.
##   - Guns: he starts with the pistol and keeps every gun he picks up (WeaponPickup). LMB fires
##     (held down for the SMG), R reloads, the mouse wheel or 1 / 2 / 3 switch guns. Until he first
##     picks up the honeypot the gun stays lowered: no shooting, no reloading.
##   - Reloading plays the gun's player_reload_body along the reload (Pistol.reload_frame()).
##   - The honeypot (RMB, or Shift on a touchpad): a short tap throws it at the cursor; held, it is
##     raised as a shield for as long as it's held, and lowered when let go. No shooting while
##     it's raised.
##   - E strikes with the gun (a pistol-whip, a stock jab with the SMG or shotgun): the body plays
##     the strike sheet, the blow lands on the swing frame and hits whatever is in front of him, and
##     makes a mess of any body on the floor there. It puts a reload away half done.

## A gun was put in his hand (picked up or switched to).
signal gun_changed(gun: Pistol)

@export var move_speed: float = 300.0

## The pistol he starts with. `gun` is the one in his hand.
@onready var pistol: Pistol = $Pistol
## The look (Look: body, legs, dead body) and its drawn body; the placeholder sprite without one.
@onready var look: CharacterLook = get_node_or_null("Look") as CharacterLook
@onready var sprite: Sprite2D = (look.body if look else $Sprite2D) as Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D

@export var max_health: int = 5

## The gun slots in order: keys 1, 2, 3, and the order the wheel goes through them.
const GUN_SLOTS: Array[String] = ["pistol", "smg", "shotgun"]

## What a punch can hit: walls and breakables (layer 1) and enemies (Enemy.tscn uses value 4,
## the enemies layer is 8).
const MELEE_MASK := 1 | 4 | 8 | 256  # and doors (Daniel): they shatter
## Where enemies can touch the player: enemy bodies (layer 3, shared with low furniture) and the
## Shield Chaser's shield (layer 4). is_touching_enemy() sorts out the furniture.
const TOUCH_MASK := 4 | 8

@export_group("Dash")
@export var dash_speed_multiplier: float = 3.0
@export var dash_time: float = 0.25
@export var dash_invulnerable_time: float = 0.3
@export var dash_cooldown: float = 0.7

@export_group("Hit")
## After a hit nothing can hurt him for this long (s): an SMG burst takes one heart, not three.
## He blinks while it lasts.
@export var hit_grace: float = 3.0

@export_group("Melee")
@export var melee_damage: int = 1
## HP a kill with the strike gives back.
@export var strike_kill_heal: int = 1
## How far the punch reaches from the player's centre, in pixels.
@export var melee_reach: float = 28.0
@export var melee_arc_degrees: float = 100.0
@export var melee_cooldown: float = 0.35
## The strike: the body plays the gun's strike sheet over strike_time seconds, and the blow lands
## strike_hit_time in (the swing frame, frame 1). Frame 0 is the wind-up, the rest share the time left.
@export var strike_time: float = 0.28
@export var strike_hit_time: float = 0.07
## Strike sheets (64 px frames side by side): a pistol-whip for the pistol (and the lowered pose
## before the pot), a stock jab for the SMG and the shotgun.
@export var strike_pistol: Texture2D
@export var strike_lowered: Texture2D
@export var strike_smg: Texture2D
@export var strike_shotgun: Texture2D
## How far a blow shoves whoever it hits (px).
@export var melee_knockback: float = 7.0

@export_group("Guns")
## A moment to bring a gun up after switching to it, before it can fire (s).
@export var switch_time: float = 0.12
## How fast the shove of a gun's recoil dies away (px/s per second).
@export var recoil_damping: float = 2000.0

@export_group("Honeypot")
## RMB / Shift let go before this (s) throws the pot; held longer, the pot is raised as a shield.
@export var pot_tap_time: float = 0.2

@export_group("Sprites")
## Before the pot is picked up (the gun in hand). Guns with their own player_body use that instead.
@export var body_plain: Texture2D
## Carrying the pot on the shoulder, gun in hand.
@export var body_gun: Texture2D
## Two frames: the pot on the shoulder with the gun put away (reloading), the pot held up.
@export var body_pot: Texture2D
## Before he has had the pot: the gun held low by the hip, not aimed.
@export var body_lowered: Texture2D

@export_group("Camera")
## Peter's camera: it leans toward the cursor and tilts a little when he moves sideways.
@export var camera: Camera2D
## Fixed distance of the camera centre from the player, as a fraction of the shorter side of
## what the camera sees.
@export_range(0.0, 0.5, 0.01) var max_look_fraction := 0.12
## Radius around the player, as a multiple of the camera distance, inside which the camera only
## changes sides when the cursor crosses the player on that axis. Keep it at 1 or more.
@export_range(1.0, 3.0, 0.1) var look_hold_zone := 1.5
## How fast the camera swings around the player. Higher = snappier.
@export var look_smoothing := 10.0

@export_group("Camera tilt")
## Largest tilt in either direction, in degrees.
@export_range(0.0, 15.0, 0.5) var max_tilt_degrees := 4.0
## Seconds of continuous sideways movement to go from level to full tilt.
@export_range(0.05, 3.0, 0.05) var tilt_time := 0.4
## Seconds of vertical movement to go from full tilt back to level.
@export_range(0.05, 5.0, 0.05) var tilt_return_time := 1.5
## Higher = snappier, lower = floatier.
@export var tilt_smoothing := 6.0

var _tilt_target := 0.0  # radians, where the tilt is heading
var _tilt := 0.0         # radians, the tilt right now
var _look_dir := Vector2.RIGHT   # where the camera is heading
var _look_angle := 0.0           # where it is right now


var health: int
var is_dead: bool = false
## The honeypot while the player carries it, otherwise null. Set by the Honeypot.
var carried_pot: Honeypot = null:
	set(value):
		carried_pot = value
		if value != null:
			has_had_pot = true
## He has picked up the pot at least once this run. Before that the gun stays lowered (no shooting,
## no reloading); from then on it works, also after the pot is thrown away.
var has_had_pot: bool = false
## The gun in his hand.
var gun: Pistol
## The guns he has, in slot order (GUN_SLOTS).
var guns: Array[Pistol] = []

var dash_left: float = 0.0
var dash_cooldown_left: float = 0.0
var invulnerable_left: float = 0.0
## The grace after a hit (s): he blinks while it lasts.
var hit_grace_left: float = 0.0
var dash_direction: Vector2 = Vector2.RIGHT
var melee_cooldown_left: float = 0.0
var _trail_wait: float = 0.0
## The shove of the last shot, added to his movement until it dies away.
var _recoil: Vector2 = Vector2.ZERO
## How long RMB / Shift has been held with the pot on his shoulder (s); negative when it isn't.
var _pot_hold: float = -1.0
## Seconds into the strike (E); negative when he isn't striking.
var _strike_age: float = -1.0
## The strike's sheet, picked when it starts; and whether its blow has landed yet.
var _strike_sheet: Texture2D
var _strike_landed: bool = false
## Soft footsteps while he walks: seconds until the next one (audio/sfx footstep).
const STEP_TIME := 0.27
## The H cheat raises his hearts up to this many.
const CHEAT_MAX_HEALTH := 10
var _step_wait: float = 0.0


func _ready() -> void:
	max_health += GameManager.bonus_health  # the H cheat's hearts stay for the session
	health = max_health
	for child in get_children():
		if child is Pistol:
			(child as Pistol).visible = false
	guns = [pistol]
	_equip(pistol)
	if camera == null:
		camera = get_node_or_null("Camera2D") as Camera2D
	var to_mouse := get_global_mouse_position() - global_position
	if not to_mouse.is_zero_approx():
		_look_dir = to_mouse.normalized()
	_look_angle = _look_dir.angle()


func _process(delta: float) -> void:
	if not is_dead:
		update_camera(delta)


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	var was_cooling := dash_cooldown_left > 0.0
	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	if was_cooling and dash_cooldown_left <= 0.0:
		_dash_ready()
	invulnerable_left = maxf(0.0, invulnerable_left - delta)
	hit_grace_left = maxf(0.0, hit_grace_left - delta)
	melee_cooldown_left = maxf(0.0, melee_cooldown_left - delta)

	handle_dash(delta)
	if is_dashing():
		velocity = dash_direction * move_speed * dash_speed_multiplier
	else:
		handle_movement()
	velocity += _recoil
	_recoil = _recoil.move_toward(Vector2.ZERO, recoil_damping * delta)
	handle_rotation()
	update_camera_tilt(delta)
	move_and_slide()
	_footsteps(delta)
	handle_door_collisions(velocity, delta)
	handle_pot(delta)
	handle_attack()
	advance_strike(delta)
	update_sprites(delta)


## The mouse wheel and 1 / 2 / 3 switch guns. (Handled as events: a wheel click is pressed and
## let go in the same frame.)
func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		get_viewport().set_input_as_handled()
		cheat_health()
		return
	if event.is_action_pressed("NextWeapon"):
		cycle_gun(1)
	elif event.is_action_pressed("PrevWeapon"):
		cycle_gun(-1)
	else:
		for i in GUN_SLOTS.size():
			if event.is_action_pressed("Weapon%d" % (i + 1)):
				switch_to(GUN_SLOTS[i])


func handle_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"MoveLeft",
		"MoveRight",
		"MoveUp",
        "MoveDown"
	)

	velocity = direction * move_speed


## Space: a short burst of speed in the movement direction (or toward the cursor when standing
## still). The player can't be hurt during it.
func handle_dash(delta: float) -> void:
	if Input.is_action_just_pressed("Dash") and dash_cooldown_left <= 0.0:
		var direction := Input.get_vector("MoveLeft", "MoveRight", "MoveUp", "MoveDown")
		dash_direction = direction.normalized() if direction != Vector2.ZERO else Vector2.from_angle(rotation)
		dash_left = dash_time
		dash_cooldown_left = dash_cooldown
		invulnerable_left = dash_invulnerable_time
		_trail_wait = 0.0
		Sfx.play("dash")

	if dash_left > 0.0:
		dash_left -= delta
		_trail_wait -= delta
		if _trail_wait <= 0.0:
			_trail_wait = 0.03
			_spawn_trail_ghost()

	# See-through while invulnerable (a dash); blinking in the grace after a hit.
	var alpha := 0.5 if invulnerable_left > 0.0 else 1.0
	if hit_grace_left > 0.0 and invulnerable_left > 0.0:
		alpha = 0.3 if fmod(hit_grace_left, 0.2) < 0.1 else 0.9
	sprite.self_modulate.a = alpha
	if look and look.legs:
		look.legs.self_modulate.a = sprite.self_modulate.a


func is_dashing() -> bool:
	return dash_left > 0.0


## The dash is back. Kept subtle (it comes back every 2 s): the HUD's dash meter fills and glints,
## a quiet whoosh-and-pop, his body brightens a touch and a few small sparks drift off him.
func _dash_ready() -> void:
	if sprite:  # the body only (the look's), not the gun or the legs
		sprite.modulate = Color(1.35, 1.32, 1.25)
		create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.18)
	var scene := get_tree().current_scene
	if scene == null:
		return
	# on a layer that follows the camera, so the level's darkness doesn't swallow them
	var layer := CanvasLayer.new()
	layer.name = "DashReady"
	layer.follow_viewport_enabled = true
	layer.layer = 2
	scene.add_child(layer)
	var sparks := DashSparks.new()
	sparks.position = global_position.round()
	layer.add_child(sparks)


## The sparks of _dash_ready: whole pixels jumping out from him, slowing and going out.
class DashSparks extends Node2D:
	const TIME := 0.22
	const COUNT := 5
	var _t: float = 0.0
	var _bits: Array = []  # [position, velocity, colour]

	func _ready() -> void:
		var turn := randf() * TAU
		for i in COUNT:
			var dir := Vector2.from_angle(turn + TAU * i / COUNT + randf_range(-0.2, 0.2))
			var colour := Color(1.0, 0.85, 0.35, 0.7) if i % 2 == 0 else Color(1.0, 1.0, 0.95, 0.7)
			_bits.append([dir * 5.0, dir * randf_range(45.0, 65.0), colour])

	func _process(delta: float) -> void:
		_t += delta
		if _t >= TIME:
			get_parent().queue_free()
			return
		for bit in _bits:
			bit[0] += bit[1] * delta
			bit[1] *= pow(0.02, delta)  # they slow down fast
		queue_redraw()

	func _draw() -> void:
		var k := _t / TIME
		for bit in _bits:
			var size := 1.0
			var colour: Color = bit[2]
			colour.a *= 1.0 - k * k
			draw_rect(Rect2((bit[0] as Vector2).round(), Vector2(size, size)), colour)


## A quiet step every STEP_TIME while he walks (not while dashing: the dash has its whoosh).
func _footsteps(delta: float) -> void:
	if is_dashing() or get_real_velocity().length() < move_speed * 0.3:
		_step_wait = minf(_step_wait, STEP_TIME * 0.3)  # the first step comes soon after starting
		return
	_step_wait -= delta
	if _step_wait <= 0.0:
		_step_wait = STEP_TIME
		Sfx.play("footstep", global_position)


## A shove, e.g. the shotgun's recoil (GunFx calls it). Dies away by itself.
func recoil(push: Vector2) -> void:
	_recoil += push


## Faces the cursor. The gun is held in the right hand, beside the centre, so the player turns a
## little further for the barrel (not his centre) to point at the cursor.
func handle_rotation() -> void:
	var to_mouse := get_global_mouse_position() - global_position
	var angle := to_mouse.angle()
	var barrel := (gun.muzzle.global_position - global_position).rotated(-global_rotation).y
	if to_mouse.length() > absf(barrel) + 1.0:
		angle -= asin(barrel / to_mouse.length())
	rotation = angle


## Picks the body pose for what he holds.
func update_sprites(_delta: float) -> void:
	if is_pot_raised():
		_show_body(body_pot, 2, 1)
	elif is_striking() and _strike_sheet:
		_show_body(_strike_sheet, _strike_frames(), strike_frame())
	elif not has_had_pot and body_lowered:
		_show_body(body_lowered)
	elif gun and gun.is_reloading and gun.player_reload_body:
		# the reload plays along its progress; a cancelled one is back to the pose below at once
		var sheet := gun.player_reload_body
		_show_body(sheet, maxi(1, sheet.get_width() / sheet.get_height()), maxi(0, gun.reload_frame()))
	elif gun and gun.player_body:
		_show_body(gun.player_body)
	elif carried_pot == null:
		_show_body(body_plain)
	else:
		_show_body(body_gun)

	# the legs walk on their own (CharacterLook)


func _show_body(texture: Texture2D, frames: int = 1, frame: int = 0) -> void:
	if texture == null:
		return
	if carried_pot == null:
		texture = _without_pot(texture)
	if look:
		look.show_body(texture, frames, frame)  # with its normal map
		return
	sprite.frame = 0  # first, so the frame is never out of range while hframes changes
	sprite.texture = texture
	sprite.hframes = frames
	sprite.frame = frame


## His drawings have the honeypot on his shoulder. Without it (before he picks it up, after he
## throws it) each one has a copy next to it with the shoulder bare: <name>_nopot.png.
static var _no_pot_cache: Dictionary = {}

static func _without_pot(texture: Texture2D) -> Texture2D:
	var path := texture.resource_path
	if path.is_empty() or not path.ends_with(".png"):
		return texture
	if not _no_pot_cache.has(path):
		var bare := path.trim_suffix(".png") + "_nopot.png"
		_no_pot_cache[path] = load(bare) if ResourceLoader.exists(bare) else texture
	return _no_pot_cache[path]


# --- Guns --------------------------------------------------------------------

## The gun of that kind ("pistol", "smg", "shotgun") he can hold, had or not, or null.
func gun_node(kind: String) -> Pistol:
	for child in get_children():
		if child is Pistol and (child as Pistol).kind == kind:
			return child
	return null


func has_gun(kind: String) -> bool:
	var found := gun_node(kind)
	return found != null and guns.has(found)


## Picks up a gun: he has it from now on, with a full magazine, and it goes in his hand.
## Picking up one he has already refills it. False if he can't hold that kind of gun.
## `mags` > 0: it comes with that many magazines (one loaded, the rest spare) instead of full.
func give_gun(kind: String, mags: int = 0) -> bool:
	var found := gun_node(kind)
	if found == null or is_dead:
		return false
	if not guns.has(found):
		guns.append(found)
		guns.sort_custom(func(a: Pistol, b: Pistol) -> bool:
			return GUN_SLOTS.find(a.kind) < GUN_SLOTS.find(b.kind))
	found.refill()
	if mags > 0 and found.reserve_max >= 0:
		found.reserve = found.magazine_size * (mags - 1)
	_equip(found, true)
	return true


## The gun in his hand is spent (no rounds, no reserve): it's thrown aside and he's back to the
## pistol, which never runs out.
func _drop_spent_gun() -> void:
	var spent := gun
	guns.erase(spent)
	_equip(pistol, true)
	Sfx.play("gun_drop", global_position)


## Puts the gun of that kind in his hand, if he has it.
func switch_to(kind: String) -> void:
	var found := gun_node(kind)
	if found and guns.has(found) and found != gun:
		_equip(found)


## The next (+1) or previous (-1) of his guns, round and round.
func cycle_gun(step: int) -> void:
	if guns.size() < 2:
		return
	var index := guns.find(gun)
	_equip(guns[posmod(index + step, guns.size())])


func _equip(new_gun: Pistol, force: bool = false) -> void:
	if new_gun == gun and not force:
		return
	if gun and gun != new_gun:
		gun.cancel_reload()  # put away half reloaded: the reload starts over next time
		gun.visible = false
	gun = new_gun
	gun.visible = not is_pot_raised()
	gun.cooldown_remaining = maxf(gun.cooldown_remaining, switch_time)
	if gun.ammo <= 0:
		gun.reload()
	if look and is_inside_tree():
		look.kick(-1.5)  # brought up: a little jolt forward
	if not force and is_inside_tree():
		Sfx.play("weapon_switch")
	update_sprites(0.0)
	gun_changed.emit(gun)


func handle_attack() -> void:
	# A big gun with nothing left in it or in reserve: he drops it and goes back to the pistol.
	if gun and gun != pistol and gun.is_spent():
		_drop_spent_gun()
	# The raised pot takes both hands.
	if is_pot_raised():
		return

	if Input.is_action_just_pressed("Melee") and melee_cooldown_left <= 0.0:
		punch()

	# Before he first has the pot, the gun stays lowered: no shooting, no reloading. Nor while the
	# gun is being swung.
	if not has_had_pot or is_striking():
		return

	var trigger := Input.is_action_pressed("Shoot") if gun.automatic else Input.is_action_just_pressed("Shoot")
	var fired := trigger and gun.shoot()
	if fired:
		RunStats.note_shot()  # statistics build
	# a click on an empty (reloading) gun
	if not fired and Input.is_action_just_pressed("Shoot") and (gun.is_reloading or gun.ammo <= 0):
		Sfx.play("dry_fire")

	# Empty: it reloads by itself (whatever emptied it, or stopped the last reload).
	if gun.ammo <= 0 and not gun.is_reloading:
		gun.reload()

	if Input.is_action_just_pressed("Reload"):
		gun.reload()


# --- Honeypot ------------------------------------------------------------------

## RMB (or Shift on a touchpad) with the pot on his shoulder: a tap throws it at the cursor,
## held past pot_tap_time it goes up as a shield until let go. While it is up the gun is put away.
func handle_pot(delta: float) -> void:
	if carried_pot == null:
		_pot_hold = -1.0
	else:
		var held := Input.is_action_pressed("RaisePot")
		if Input.is_action_just_pressed("RaisePot"):
			_pot_hold = 0.0
		if _pot_hold >= 0.0:
			if held:
				_pot_hold += delta
				if _pot_hold >= pot_tap_time:
					carried_pot.set_raised(true)
			else:
				# let go: after a tap it flies, after a hold it comes down
				if _pot_hold < pot_tap_time and not carried_pot.is_raised:
					throw_pot()
				elif carried_pot:
					carried_pot.set_raised(false)
				_pot_hold = -1.0
		elif not held and carried_pot.is_raised:
			carried_pot.set_raised(false)
	gun.visible = not is_pot_raised()


## Throws the pot he carries at the cursor.
func throw_pot() -> void:
	if carried_pot:
		carried_pot.throw_to(get_global_mouse_position())


func is_pot_raised() -> bool:
	return carried_pot != null and carried_pot.is_raised


# --- Melee ---------------------------------------------------------------------

## Where the gun swings in the strike drawings (64 px, facing right, the body's centre at 32, 32):
## around the elbow, the gun's end this far out, from the wind-up angle through the hit to the
## follow-through (degrees, + = toward his right hand side). The smear follows it.
const STRIKE_PIVOT := Vector2(14, 10)
const STRIKE_RADIUS := 17.0
const STRIKE_SWING := {
	"whip": [58.0, -32.0, -72.0],
	"jab": [23.0, -39.0, -48.0],
}


## E: the strike. He swings the gun (a pistol-whip, or a jab with the SMG's or shotgun's stock);
## the blow lands on the swing frame (strike_hit_time in, see land_strike()). It puts a reload
## away half done, like a gun switch.
func punch() -> void:
	melee_cooldown_left = melee_cooldown
	if gun:
		gun.cancel_reload()
	_strike_sheet = _strike_sheet_for()
	_strike_age = 0.0
	_strike_landed = false
	Sfx.play("swing")
	if look:
		look.kick(1.5)  # the wind-up: the body draws back a little
	update_sprites(0.0)


func is_striking() -> bool:
	return _strike_age >= 0.0


## The strike's frame now: 0 (the wind-up) until the blow lands, then the rest evenly.
func strike_frame() -> int:
	if _strike_age < strike_hit_time:
		return 0
	var frames := _strike_frames()
	var rest := (_strike_age - strike_hit_time) / maxf(strike_time - strike_hit_time, 0.001)
	return clampi(1 + int(rest * (frames - 1)), 1, frames - 1)


func _strike_frames() -> int:
	if _strike_sheet == null:
		return 1
	return maxi(1, _strike_sheet.get_width() / maxi(1, _strike_sheet.get_height()))


func _strike_sheet_for() -> Texture2D:
	var sheet: Texture2D = null
	if not has_had_pot and body_lowered:
		sheet = strike_lowered
	elif gun and gun.kind == "smg":
		sheet = strike_smg
	elif gun and gun.kind == "shotgun":
		sheet = strike_shotgun
	return sheet if sheet else strike_pistol


## Plays the strike along; the blow lands when the swing frame comes up. The raised pot takes
## both hands: it stops a strike that hasn't landed.
func advance_strike(delta: float) -> void:
	if not is_striking():
		return
	if is_pot_raised():
		_strike_age = -1.0
		return
	_strike_age += delta
	if not _strike_landed and _strike_age >= strike_hit_time:
		_strike_landed = true
		land_strike()
	if _strike_age >= strike_time:
		_strike_age = -1.0
		# the reload it put away starts again if the gun is empty
		if has_had_pot and gun and gun.ammo <= 0 and not gun.is_reloading:
			gun.reload()


## The blow: hits whatever is right in front of the player. A wall in the way takes the hit. A body
## lying there gets messier with every punch (Scripts/gore.gd). Juice: a smear along the gun's
## path; on a hit a freeze, screen shake, a white star where it lands, a burst of blood and the
## target shoved back.
func land_strike() -> void:
	var arc := deg_to_rad(melee_arc_degrees)
	var facing := Vector2.from_angle(rotation)
	var blood := BloodSystem.find(self)
	var targets := Melee.swing(get_world_2d(), global_position, rotation, melee_reach, arc,
			MELEE_MASK, [get_rid()])
	var landed := false
	for target in targets:
		var to_target := facing
		var contact := global_position + facing * melee_reach * 0.8
		if target is Node2D:
			var offset := (target as Node2D).global_position - global_position
			if offset.length() > 0.5:
				to_target = offset.normalized()
				contact = global_position + to_target * clampf(offset.length() - 6.0, 4.0, melee_reach)
		var person := target is Enemy or target is Patient
		var bleeds := blood != null and target.is_in_group(BloodSystem.BLEEDS)
		landed = landed or person or bleeds
		GunFx.melee_hit(self, contact, to_target, person or bleeds)
		if bleeds:
			blood.hit(target, contact, to_target, melee_damage)
			blood.splatter(contact + to_target * 4.0, to_target, 1.3)  # a meaty extra burst
		if target is CharacterBody2D:
			Melee.knock_back(target as CharacterBody2D, to_target * melee_knockback)
		if target.has_method("set_impact_direction"):
			target.set_impact_direction(to_target)  # a door flies apart away from him
		if target is Enemy:
			# a kill with the strike heals him (the reward for going in close)
			var enemy := target as Enemy
			var was_alive := enemy.current_state != Enemy.State.DEAD
			enemy.take_strike(melee_damage)
			if was_alive and enemy.current_state == Enemy.State.DEAD:
				heal(strike_kill_heal)
		else:
			target.take_damage(melee_damage)
		# Hitting someone starts the fight (Daniel's fix: punches didn't).
		if person:
			GameManager.start_combat()
	if blood and not targets.is_empty():
		blood.shake(4.5 if landed else 2.0)
		blood.hit_stop(0.07 if landed else 0.035)
	var body := Gore.body_in_reach(self, global_position, rotation, melee_reach + Gore.BODY_RADIUS, arc)
	if body:
		Gore.punch_body(body, facing)
	elif targets.is_empty():
		# a bare wall right in front (walls have no take_damage, so Melee.swing skips them): a knock
		var wall := get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(
			global_position, global_position + facing * melee_reach, 1, [get_rid()]))
		if not wall.is_empty():
			Sfx.play("melee_wall", wall.position)
	_strike_smear(not targets.is_empty() or body != null)


## The streak the gun leaves along its swing, in the body's space so it turns with him. Brighter
## and thicker when the blow hits something.
func _strike_smear(hit: bool) -> void:
	var parent: Node2D = look if look else self
	var swing: Array = STRIKE_SWING["jab" if _strike_sheet == strike_smg or _strike_sheet == strike_shotgun else "whip"]
	var color := Color(1, 1, 1, 0.95) if hit else Color(0.92, 0.95, 1.0, 0.55)
	SwingEffect.smear(parent, STRIKE_PIVOT, STRIKE_RADIUS, deg_to_rad(swing[0]), deg_to_rad(swing[2]),
			color, 6.0 if hit else 4.0, 0.07, 0.17 if hit else 0.13)


func take_damage(damage: int) -> void:
	if is_dead or invulnerable_left > 0.0:
		return

	health -= damage
	# the grace: nothing hurts him for a while (an SMG burst, a shotgun blast's pellets: one hit)
	invulnerable_left = maxf(invulnerable_left, hit_grace)
	hit_grace_left = hit_grace

	if health <= 0:
		die()
	else:
		Sfx.play("player_hurt")


## True if an enemy or a shield is touching the player (within `margin` pixels).
## Enemies share their layer with low furniture, so only enemies and shields count.
func is_touching_enemy(margin: float = 2.0) -> bool:
	var circle := CircleShape2D.new()
	circle.radius = (body_shape.shape as CircleShape2D).radius * global_scale.x + margin
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = TOUCH_MASK
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body: Object = hit.collider
		if body is ChaserShield or (body is Enemy and (body as Enemy).current_state != Enemy.State.DEAD):
			return true
	return false


## H, a cheat for anyone who needs it: one more heart (up to CHEAT_MAX_HEALTH) and back to full.
## The extra hearts stay for the session (GameManager.bonus_health), deaths and restarts included.
func cheat_health() -> void:
	if max_health < CHEAT_MAX_HEALTH:
		max_health += 1
		GameManager.bonus_health += 1
	health = max_health
	Sfx.play("ui_hp_heal")


## Medkits call this.
func heal(amount: int) -> void:
	if is_dead:
		return
	health = mini(max_health, health + amount)


## `reason` is "shot", or "captured" when the enemies caught him holding the pot up.
func die(reason: String = "shot") -> void:
	if is_dead:
		return  # shot and caught in the same frame: one death, one body
	is_dead = true
	velocity = Vector2.ZERO
	Sfx.play("player_death")

	print("Player died!")
	_leave_body()
	GameManager.game_over(reason)

	queue_free()


## The camera is the player's child and would go away with him, and the view would jump to the
## level's origin. Leave a node where he fell and give it the camera, which then closes in on him
## a little. The drawn dead body lies there too (left by the look).
func _leave_body() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var body := Node2D.new()
	body.name = "PlayerBody"
	parent.add_child(body)
	parent.move_child(body, get_index())
	body.global_transform = global_transform

	# the drawn dead body itself is left by the look (CharacterLook.dead_sheet)
	if look == null:
		var corpse := sprite.duplicate() as Sprite2D
		corpse.self_modulate = Color(0.75, 0.5, 0.5)
		body.add_child(corpse)

	if camera and camera.get_parent() == self:
		# It trails the player a little (smoothing), and moving it resets that: start it where the
		# view is now, then glide onto the body.
		var seen := camera.get_screen_center_position()
		camera.reparent(body)
		camera.global_position = seen
		camera.reset_smoothing()
		var tween := camera.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(camera, "position", Vector2.ZERO, 0.6)
		tween.tween_property(camera, "zoom", camera.zoom * 1.4, 0.8)
		tween.tween_property(camera, "offset", Vector2.ZERO, 0.6)
		tween.tween_property(camera, "global_rotation", 0.0, 0.8)


## A fading copy of the player left behind during a dash.
func _spawn_trail_ghost() -> void:
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.frame = sprite.frame
	ghost.material = sprite.material
	ghost.modulate = Color(0.55, 0.8, 1.0, 0.45)
	# right under the player, so it draws above the floor and the blood
	if get_parent():
		get_parent().add_child(ghost)
		get_parent().move_child(ghost, get_index())
	else:
		level.add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)

func handle_door_collisions(
	intended_velocity: Vector2,
	delta: float
) -> void:

	if intended_velocity.is_zero_approx():
		return

	for i in range(get_slide_collision_count()):
		var collision = get_slide_collision(i)
		var collider = collision.get_collider()

		if collider is AnimatableBody2D:
			var door = collider.get_parent()

			if door is Door:
				if intended_velocity.dot(collision.get_normal()) < 0:
					door.push_open(
						collision.get_position(),
						intended_velocity,
						delta
					)


func update_camera(delta: float) -> void:
	if camera == null or camera.get_parent() != self:
		return
	var viewport_size := get_viewport_rect().size
	var visible_size := viewport_size / camera.zoom
	var radius := minf(visible_size.x, visible_size.y) * max_look_fraction

	# Cursor relative to the screen centre, in world units. The camera can't change this.
	var from_center := (get_viewport().get_mouse_position() - viewport_size * 0.5) / camera.zoom
	# Cursor relative to the player, as it will be once the camera has settled on _look_dir.
	var to_cursor := from_center + _look_dir * radius

	if to_cursor.length() >= radius * look_hold_zone:
		# Far from the player the angle is stable: follow the cursor.
		_look_dir = to_cursor.normalized()
	else:
		# Near the player: keep the side, and mirror an axis only when the cursor crosses
		# the player on that axis.
		if to_cursor.x * _look_dir.x < 0.0:
			_look_dir.x = -_look_dir.x
		if to_cursor.y * _look_dir.y < 0.0:
			_look_dir.y = -_look_dir.y

	# Swing the angle, never the vector, so the camera stays on its orbit.
	var weight := 1.0 - exp(-look_smoothing * delta)
	_look_angle = lerp_angle(_look_angle, _look_dir.angle(), weight)
	camera.offset = Vector2.from_angle(_look_angle) * radius


func update_camera_tilt(delta: float) -> void:
	if camera == null or camera.get_parent() != self:
		return
	# Intended movement, -1..1 per axis (also during a dash).
	var move := -(get_real_velocity() / move_speed).limit_length(1.0)
	var max_tilt := deg_to_rad(max_tilt_degrees)

	# Godot rotates clockwise for positive angles: moving left (x < 0) turns the camera
	# counter-clockwise, moving right turns it clockwise.
	_tilt_target += move.x * (max_tilt / tilt_time) * delta
	# Moving up or down slowly brings it back towards level.
	_tilt_target = move_toward(_tilt_target, 0.0, absf(move.y) * (max_tilt / tilt_return_time) * delta)
	_tilt_target = clampf(_tilt_target, -max_tilt, max_tilt)

	# Ease the actual angle towards the target so the transitions have no corners.
	_tilt = lerpf(_tilt, _tilt_target, 1.0 - exp(-tilt_smoothing * delta))

	# The camera inherits the player's rotation, which is rewritten every tick to face the
	# cursor. Setting the global rotation makes the tilt independent of that.
	camera.global_rotation = _tilt
