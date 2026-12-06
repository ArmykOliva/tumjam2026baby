class_name GunFx
extends RefCounted
## Juice for every shot:
##   - a muzzle flash (fx/muzzle_flash.png) with a flash of warm light that throws wall shadows,
##   - a tracer on each bullet that carries a small light,
##   - a casing that flips out of the gun and stays on the floor (brass, or a red shell that the
##     shotgun's pump throws out a moment after the shot),
##   - a kick: the shooter's body jolts back, and the screen shakes on the player's own shots,
##   - sparks, dust and a little flash where a bullet hits a wall or furniture.
## Every kind of gun has its own STYLE: the pistol as before, quick small flashes and brass for the
## SMG, a big blast, smoke and red shells for the shotgun.
## Pistol.shoot() calls shot(), Bullet calls impact(). Hits on people are the blood system's job.
## Reloads (Pistol.reload()): the empty mag drops and stays on the floor (drop_mag), a click and a
## small nudge as the new one goes in (mag_in, rack), a spark per shell and the pump's kick (shell_in,
## pump).

const FLASH := preload("res://fx/muzzle_flash.png")
const CASING := preload("res://fx/casing.png")
const SHELL := preload("res://aseprite/weapons/shell_red.png")
const SHELL_NORMAL := preload("res://aseprite/weapons/shell_red_n.png")
const MAG_PISTOL := preload("res://aseprite/weapons/mag_pistol.png")
const MAG_SMG := preload("res://aseprite/weapons/mag_smg.png")
const WALLS := 1
## Casings stay on the floor; past this many the oldest ones go.
const MAX_CASINGS := 250

## Per kind of gun (Pistol.kind):
##   flash: muzzle flash size (whole pixels), flash_time (s), side_flashes: smaller ones fanned out,
##   light / light_size / light_time: the flash of light, shake: screen shake (the player's shots),
##   kick: how far the body jolts back (px), casing: "brass" or "shell", eject_back: how far
##   behind the muzzle the casing comes out (px), eject_delay: the shotgun's pump (s),
##   smoke: a puff and sparks at the muzzle, tracer: tracer length.
const STYLES := {
	"pistol": {"flash": 1, "flash_time": 0.06, "side_flashes": 0, "light": 1.5, "light_size": 0.6,
		"light_time": 0.09, "shake": 1.4, "kick": 2.0, "casing": "brass", "eject_back": 6.0,
		"eject_delay": 0.0, "smoke": false, "tracer": 1.0},
	"smg": {"flash": 1, "flash_time": 0.035, "side_flashes": 0, "light": 0.9, "light_size": 0.45,
		"light_time": 0.05, "shake": 0.9, "kick": 1.2, "casing": "brass", "eject_back": 8.0,
		"eject_delay": 0.0, "smoke": false, "tracer": 0.8},
	"shotgun": {"flash": 2, "flash_time": 0.09, "side_flashes": 2, "light": 2.6, "light_size": 1.0,
		"light_time": 0.16, "shake": 5.0, "kick": 5.0, "casing": "shell", "eject_back": 13.0,
		"eject_delay": 0.22, "smoke": true, "tracer": 0.7},
}

static var _light_texture: GradientTexture2D
static var _glow: CanvasItemMaterial
static var _casings: Array[Node2D] = []
static var _shell_texture: CanvasTexture


static func style(kind: String) -> Dictionary:
	return STYLES.get(kind, STYLES["pistol"])


## The sound of a shot: the player's pistol / SMG / shotgun, or the enemy's gun by who holds it
## (the owl's sniper rifle, the rifle pig's rifle, everyone else's pistol).
static func shot_sound(gun: Node, by_player: bool) -> String:
	if by_player:
		var kind = gun.get("kind")
		return "%s_shot" % (kind if kind is String and kind != "" else "pistol")
	var shooter := gun.get_parent()
	if shooter is MiniBoss:  # the bosses' own guns sound like the player's
		return "%s_shot" % gun.get("kind")
	if shooter is SniperChaser:
		return "sniper_shot"
	if shooter is RifleChaser:
		return "rifle_shot"
	return "enemy_shot"


## A player's gun sound plays without a position (he is the listener), an enemy's where it is.
static func _gun_sound(sound: String, gun: Node2D, volume_db: float = 0.0) -> void:
	var player_gun: bool = not gun.get("is_enemy_weapon")
	Sfx.play(sound, null if player_gun else gun.global_position, volume_db)


## Everything that happens at the gun when it fires. `bullets`: what this shot fired (one bullet,
## or the shotgun's pellets).
static func shot(gun: Node2D, muzzle: Node2D, bullets: Array, by_player: bool) -> void:
	var level := gun.get_tree().current_scene
	if level == null:
		return
	var kind = gun.get("kind")
	var s := style(kind if kind is String else "pistol")
	var at := muzzle.global_position
	var aim := muzzle.global_rotation

	# the bang (audio/sfx): the player's own guns non-positional, the enemies' where they stand
	Sfx.play(shot_sound(gun, by_player), null if by_player else at)

	# muzzle flash: three frames, in whole-pixel sizes so it stays crisp
	_muzzle_flash(level, at, aim, s.flash, s.flash_time, kind == "smg")
	for i in int(s.side_flashes):
		var side := (1.0 if i % 2 == 0 else -1.0) * (0.35 + 0.1 * float(i / 2))
		_muzzle_flash(level, at, aim + side, 1, s.flash_time * 0.8, true)

	# a flash of light that lights up the room for a moment
	_flash_light(level, at, Color(1.0, 0.78, 0.42), s.light, s.light_size, s.light_time, true)

	# tracers: the bullets' placeholder icons go, bright streaks with small lights come
	for bullet in bullets:
		if is_instance_valid(bullet):
			_tracer(bullet as Node2D, by_player)

	if s.smoke:
		_smoke(level, at, aim)

	if s.casing == "shell":
		_eject_later(level, gun, s)
	else:
		_eject_casing(level, gun, at, aim, CASING, s.eject_back)

	# kick
	var shooter := gun.get_parent()
	var look := shooter.get_node_or_null("Look") as CharacterLook
	if look:
		look.kick(s.kick)
	if by_player:
		var blood := BloodSystem.find(gun)
		if blood:
			blood.shake(s.shake)
		var push = gun.get("recoil_push")
		if push is float and push > 0.0 and shooter.has_method("recoil"):
			shooter.recoil(-Vector2.from_angle(aim) * push)


static func _muzzle_flash(level: Node, at: Vector2, aim: float, size: int, time: float, small: bool) -> void:
	var flash := Sprite2D.new()
	flash.texture = FLASH
	flash.hframes = 3
	flash.centered = false
	flash.offset = Vector2(0, -8)
	flash.material = glow()
	flash.z_index = 20
	flash.scale = Vector2(size, size * (1 if small and randf() < 0.5 else -1 if small else 1))
	level.add_child(flash)
	flash.global_position = at
	flash.global_rotation = aim
	var t := flash.create_tween()
	# the small ones skip the big first frame
	t.tween_property(flash, "frame", 2, time).from(1 if small else 0)
	t.tween_callback(flash.queue_free)


## The bullet's tracer streak (Scripts/bullet_tracer.gd: yellow for the player, red for enemies)
## and a small light on it.
static func _tracer(bullet: Node2D, by_player: bool) -> void:
	var icon := bullet.get_node_or_null("Sprite2D") as CanvasItem
	if icon:
		icon.visible = false
	BulletTracer.attach(bullet, by_player)
	var light_color := Color(1.0, 0.85, 0.55) if by_player else Color(1.0, 0.45, 0.25)
	var bullet_light := _light(light_color, 0.6, 0.26, false)
	bullet.add_child(bullet_light)
	bullet_light.global_scale = Vector2.ONE


## Smoke and sparks blown off the muzzle (the shotgun).
static func _smoke(level: Node, at: Vector2, aim: float) -> void:
	var forward := Vector2.from_angle(aim)
	for i in 2:
		var dust := Sparks.new()
		dust.setup(forward.rotated(randf_range(-0.5, 0.5)), true)
		dust.z_index = 19
		level.add_child(dust)
		dust.global_position = at + forward * 3.0
	var sparks := Sparks.new()
	sparks.setup(forward, false)
	sparks.z_index = 20
	sparks.material = glow()
	level.add_child(sparks)
	sparks.global_position = at


## The shotgun's pump: the empty shell comes out a moment after the shot, and the body jolts a
## little again.
static func _eject_later(level: Node, gun: Node2D, s: Dictionary) -> void:
	var timer := gun.get_tree().create_timer(s.eject_delay, false)
	timer.timeout.connect(func() -> void:
		if not is_instance_valid(gun) or not gun.is_inside_tree() or not is_instance_valid(level):
			return
		var muzzle := gun.get_node_or_null("Muzzle") as Node2D
		if muzzle == null:
			return
		_eject_casing(level, gun, muzzle.global_position, muzzle.global_rotation, shell_texture(),
			s.eject_back, 1.3)
		_gun_sound("shotgun_pump", gun, -4.0)
		var look := gun.get_parent().get_node_or_null("Look") as CharacterLook
		if look:
			look.kick(1.0))


## The red shell with its normal map, so it catches the lights like the rest.
static func shell_texture() -> Texture2D:
	if _shell_texture == null:
		_shell_texture = CanvasTexture.new()
		_shell_texture.diffuse_texture = SHELL
		_shell_texture.normal_texture = SHELL_NORMAL
	return _shell_texture


## A bullet hit something. Walls, furniture and breakables spark and puff dust; people just bleed.
static func impact(from: Node, at: Vector2, direction: Vector2, body: Node) -> void:
	var level := from.get_tree().current_scene
	if level == null or (body and body.is_in_group(BloodSystem.BLEEDS)):
		return
	if body is ChaserShield:
		_shield_impact(level, from, at, direction, body as ChaserShield)
		return
	# a bullet's crack on the wall (the pot makes its own thunks: Honeypot)
	if from is Bullet and not body is Honeypot.Shield:
		Sfx.play("bullet_wall", at)
	var back := at - direction.normalized() * 1.5
	var sparks := Sparks.new()
	sparks.setup(-direction, false)
	sparks.z_index = 20
	sparks.material = glow()
	level.add_child(sparks)
	sparks.global_position = back
	var dust := Sparks.new()
	dust.setup(-direction, true)
	dust.z_index = 19
	level.add_child(dust)
	dust.global_position = back
	var star := ImpactStar.new()
	star.z_index = 21
	star.material = BulletTracer.flat()  # additive would vanish on the white floors
	star.rotation = randf() * TAU
	level.add_child(star)
	star.global_position = back
	_flash_light(level, back, Color(1.0, 0.85, 0.6), 1.2, 0.35, 0.08, false)


## A bullet clangs off a Shield Chaser's shield: a spray of metal sparks, a ricochet streak, a
## big starburst and a white flash of light, a jolt of screen shake and a split-second freeze.
## (The shield itself shakes: ChaserShield.take_damage.) Breaking it hits harder.
static func _shield_impact(level: Node, from: Node, at: Vector2, direction: Vector2, shield: ChaserShield) -> void:
	var dir := direction.normalized()
	var back := at - dir * 1.5
	var breaks := shield.hp <= 1  # this hit breaks it (take_damage comes right after)
	Sfx.play("ricochet", at)  # the clang itself: ChaserShield.take_damage
	var facing := Vector2.from_angle(shield.global_rotation)  # the shield's outer face
	var normal := facing if facing.dot(dir) < 0.0 else -facing

	var sparks := Sparks.new()
	sparks.setup(normal, false, true, 2.0 if breaks else 1.0)
	sparks.z_index = 21
	sparks.material = BulletTracer.flat()
	level.add_child(sparks)
	sparks.global_position = back

	var star := ImpactStar.new()
	star.z_index = 22
	star.material = BulletTracer.flat()
	star.rotation = randf() * TAU
	star.scale = Vector2.ONE * (2.2 if breaks else 1.6)
	level.add_child(star)
	star.global_position = back

	_ricochet(level, from, back, dir.bounce(normal).rotated(randf_range(-0.5, 0.5)))
	if breaks:
		_ricochet(level, from, back, dir.bounce(normal).rotated(randf_range(-1.2, 1.2)))
	_flash_light(level, back, Color(1.0, 0.95, 0.8), 2.0 if breaks else 1.6, 0.5, 0.1, false)

	var blood := BloodSystem.find(from)
	if blood:
		blood.shake(3.5 if breaks else 2.0)
		blood.hit_stop(0.07 if breaks else 0.035)


## A short streak that glances off a hard surface and flies on a little way.
static func _ricochet(level: Node, from: Node, at: Vector2, direction: Vector2) -> void:
	var end := at + direction * randf_range(30.0, 55.0)
	var wall := from.get_tree().root.get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(at, end, WALLS))
	if not wall.is_empty():
		end = wall.position
	var carrier := Node2D.new()
	level.add_child(carrier)
	carrier.global_position = at
	carrier.global_rotation = direction.angle()
	BulletTracer.attach(carrier, true)
	var t := carrier.create_tween()
	t.tween_property(carrier, "global_position", end, at.distance_to(end) / 900.0)
	t.tween_callback(carrier.queue_free)


## Additive, unaffected by the level's lights: flashes and sparks glow.
static func glow() -> CanvasItemMaterial:
	if _glow == null:
		_glow = CanvasItemMaterial.new()
		_glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _glow


static func _light(color: Color, energy: float, size: float, shadows: bool) -> PointLight2D:
	if _light_texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = g
		_light_texture.width = 128
		_light_texture.height = 128
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
	var light := PointLight2D.new()
	light.texture = _light_texture
	light.texture_scale = size * 4.0
	light.color = color
	light.energy = energy
	light.height = 24.0
	light.shadow_enabled = shadows
	light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	return light


## A flash of light at a point that fades out over `time` seconds. For other effects, like the
## honeypot's burst. A `size` of 1.0 lights about 500 px across.
static func flash(level: Node, at: Vector2, color: Color, energy: float, size: float, time: float, shadows := false) -> void:
	_flash_light(level, at, color, energy, size, time, shadows)


static func _flash_light(level: Node, at: Vector2, color: Color, energy: float, size: float, time: float, shadows: bool) -> void:
	var light := _light(color, energy, size, shadows)
	level.add_child(light)
	light.global_position = at
	var t := light.create_tween()
	t.tween_property(light, "energy", 0.0, time).set_ease(Tween.EASE_OUT)
	t.tween_callback(light.queue_free)


## A casing flips out to the right of the gun, spins, bounces once and stays on the floor.
## `back`: how far behind the muzzle it comes out; `throw`: how far it flies (1 = like the pistol's).
static func _eject_casing(level: Node, gun: Node2D, at: Vector2, aim: float, texture: Texture2D = CASING,
		back: float = 6.0, throw: float = 1.0) -> void:
	var casing := Sprite2D.new()
	casing.texture = texture
	# on the floor: above the blood, under walls, furniture and people (like the bodies)
	var blood := BloodSystem.find(gun)
	var parent: Node = blood.get_parent() if blood else level
	parent.add_child(casing)
	if blood:
		parent.move_child(casing, blood.get_index() + 1)
	var right := Vector2.from_angle(aim + PI / 2.0)
	var start := at - Vector2.from_angle(aim) * back
	var end := start + right.rotated(randf_range(-0.5, 0.4)) * randf_range(10.0, 20.0) * throw \
		- Vector2.from_angle(aim) * randf_range(0.0, 6.0)
	var space := gun.get_world_2d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, end, WALLS))
	if not wall.is_empty():
		end = wall.position - (end - start).normalized() * 2.0
	casing.global_position = start
	casing.global_rotation = randf() * TAU
	var t := casing.create_tween().set_parallel(true)
	t.tween_property(casing, "global_position", end, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(casing, "global_rotation", casing.global_rotation + randf_range(8.0, 16.0) * signf(randf() - 0.5), 0.28).set_ease(Tween.EASE_OUT)
	t.tween_property(casing, "scale", Vector2.ONE, 0.28).from(Vector2.ONE * 1.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_keep_on_floor(casing)
	# it tinkles on the floor as it lands (not every brass casing: the SMG would be a wind chime)
	var shell := texture != CASING
	if shell or randf() < 0.6:
		var land := casing.create_tween()
		land.tween_interval(0.2)
		land.tween_callback(func() -> void: Sfx.play("shell_drop" if shell else "casing", end))


# --- Reloads ----------------------------------------------------------------------------------

## The empty mag drops out of the gun's grip, bounces, turns a little and stays on the floor (with the
## casings, under the same cap).
static func drop_mag(gun: Node2D) -> void:
	var level := gun.get_tree().current_scene
	if level == null:
		return
	var kind = gun.get("kind")
	var mag := Sprite2D.new()
	mag.texture = MAG_SMG if kind == "smg" else MAG_PISTOL
	var blood := BloodSystem.find(gun)
	var parent: Node = blood.get_parent() if blood else level
	parent.add_child(mag)
	if blood:
		parent.move_child(mag, blood.get_index() + 1)
	var aim := gun.global_rotation
	# it falls from the grip, a little behind the muzzle, and slides a few pixels off to the side
	var start := gun.global_position + Vector2.from_angle(aim) * 2.0
	var end := start + Vector2.from_angle(aim + PI / 2.0 * signf(randf() - 0.3)).rotated(randf_range(-0.4, 0.4)) 		* randf_range(3.0, 7.0) - Vector2.from_angle(aim) * randf_range(1.0, 4.0)
	var space := gun.get_world_2d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, end, WALLS))
	if not wall.is_empty():
		end = wall.position - (end - start).normalized() * 2.0
	mag.global_position = start
	mag.global_rotation = aim + PI / 2.0
	var t := mag.create_tween().set_parallel(true)
	t.tween_property(mag, "global_position", end, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mag, "global_rotation", mag.global_rotation + randf_range(0.6, 1.6) * signf(randf() - 0.5), 0.35) 		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# drops from the hand to the floor: shrinks onto it and bounces once
	t.tween_property(mag, "scale", Vector2.ONE, 0.35).from(Vector2.ONE * 1.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_keep_on_floor(mag)
	# the release click, then the clatter when it lands
	_gun_sound("mag_out", gun)
	var land := mag.create_tween()
	land.tween_interval(0.24)
	land.tween_callback(func() -> void: Sfx.play("mag_drop", end))


## The new mag clicks in: a tiny spark at the gun and a very small nudge of the camera.
static func mag_in(gun: Node2D) -> void:
	_gun_sound("mag_in", gun)
	_click(gun, 3, Color(1.0, 0.95, 0.8))
	var blood := BloodSystem.find(gun)
	if blood:
		blood.shake(0.6)
	var look := gun.get_parent().get_node_or_null("Look") as CharacterLook
	if look:
		look.kick(-1.0)


## The slide / charging handle racked: a smaller click.
static func rack(gun: Node2D) -> void:
	_gun_sound("slide_rack", gun)
	_click(gun, 2, Color(0.9, 0.9, 0.95))
	var look := gun.get_parent().get_node_or_null("Look") as CharacterLook
	if look:
		look.kick(1.0)


## A shell pushed into the shotgun: a tiny spark.
static func shell_in(gun: Node2D) -> void:
	_gun_sound("shell_in", gun)
	_click(gun, 2, Color(1.0, 0.75, 0.55))


## The shotgun's pump at the end of a reload: a small kick.
static func pump(gun: Node2D) -> void:
	_gun_sound("shotgun_pump", gun)
	_click(gun, 3, Color(1.0, 0.9, 0.7))
	var look := gun.get_parent().get_node_or_null("Look") as CharacterLook
	if look:
		look.kick(2.0)
	var blood := BloodSystem.find(gun)
	if blood:
		blood.shake(1.2)


## A few short bright pixels at the gun.
static func _click(gun: Node2D, count: int, color: Color) -> void:
	var level := gun.get_tree().current_scene
	if level == null:
		return
	var sparks := Sparks.new()
	sparks.setup_click(Vector2.from_angle(gun.global_rotation - PI / 2.0), count, color)
	sparks.z_index = 20
	sparks.material = glow()
	level.add_child(sparks)
	sparks.global_position = gun.global_position + Vector2.from_angle(gun.global_rotation) * 3.0


## Casings and mags stay on the floor, up to MAX_CASINGS; then the oldest go.
static func _keep_on_floor(item: Node2D) -> void:
	# The list is static, so it outlives the level: after a restart it still holds the old level's
	# casings, already freed. Drop those first. (Typed as Node2D, the check itself errored on them.)
	_casings.assign(_casings.filter(func(c: Variant) -> bool: return is_instance_valid(c)))
	_casings.append(item)
	while _casings.size() > MAX_CASINGS:
		_casings.pop_front().queue_free()


## A white-hot starburst where a bullet hits a wall: four rays that shrink away in a few frames.
class ImpactStar extends Node2D:
	const LIFE := 0.07
	var _age: float = 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var t := _age / LIFE
		var long := lerpf(6.0, 2.0, t)
		var short := long * 0.55
		var color := Color(1.0, 0.85, 0.25, 1.0 - t * 0.5)
		var edge := Color(BulletTracer.EDGE, BulletTracer.EDGE.a * (1.0 - t))
		for ray in [Vector2(long, 0), Vector2(0, long), Vector2(short, short) * 0.7, Vector2(short, -short) * 0.7]:
			draw_line(-ray, ray, edge, 3.0)
		for ray in [Vector2(long, 0), Vector2(0, long), Vector2(short, short) * 0.7, Vector2(short, -short) * 0.7]:
			draw_line(-ray, ray, color, 1.0)
		draw_rect(Rect2(-1, -1, 2, 2), Color.WHITE)


## Pixel sparks (bright, fast) or dust (grey, slow) flying back off a wall.
class Sparks extends Node2D:
	var _bits: Array[Dictionary] = []
	var _age: float = 0.0
	var _life: float = 0.2
	var _dust: bool = false
	var _color: Color = Color(1, 1, 1, 0)
	var _metal: bool = false

	## metal: hot orange sparks, more and faster, with a dark edge so they show on white floors
	## (a bullet off a shield); `amount` scales how many.
	func setup(normal: Vector2, dust: bool, metal: bool = false, amount: float = 1.0) -> void:
		_dust = dust
		_metal = metal
		_life = 0.45 if dust else (0.3 if metal else 0.18)
		var count := 5 if dust else (14 if metal else 8)
		for i in int(count * amount):
			var dir := normal.normalized().rotated(randf_range(-1.2, 1.2))
			var speed := randf_range(10.0, 30.0) if dust else (randf_range(110.0, 260.0) if metal else randf_range(70.0, 160.0))
			_bits.append({"pos": Vector2.ZERO, "vel": dir * speed, "life": randf_range(0.6, 1.0) * _life})

	## A small click: a few short, slow pixels of one colour.
	func setup_click(normal: Vector2, count: int, color: Color) -> void:
		_life = 0.12
		_color = color
		for i in count:
			var dir := normal.normalized().rotated(randf_range(-1.4, 1.4))
			_bits.append({"pos": Vector2.ZERO, "vel": dir * randf_range(30.0, 60.0), "life": randf_range(0.6, 1.0) * _life})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _life:
			queue_free()
			return
		for b in _bits:
			b.pos += b.vel * delta
			b.vel *= pow(0.02 if not _dust else 0.3, delta)
		queue_redraw()

	func _draw() -> void:
		for b in _bits:
			var t: float = _age / b.life
			if t >= 1.0:
				continue
			if _dust:
				draw_rect(Rect2(b.pos.round(), Vector2.ONE * (2.0 if t < 0.5 else 1.0)), Color(0.75, 0.74, 0.7, 0.55 * (1.0 - t)))
			elif _color.a > 0.0:
				draw_rect(Rect2(b.pos.round(), Vector2.ONE), Color(_color, 1.0 - t))
			elif _metal:
				var tail: Vector2 = b.pos - b.vel.normalized() * minf(5.0, b.vel.length() * 0.03)
				draw_line(tail.round(), b.pos.round(), Color(BulletTracer.EDGE, BulletTracer.EDGE.a * (1.0 - t)), 3.0)
				draw_line(tail.round(), b.pos.round(), Color(1.0, 0.95 - 0.5 * t, 0.4 - 0.35 * t, 1.0 - t * 0.7), 1.0)
			else:
				var tail: Vector2 = b.pos - b.vel.normalized() * minf(3.0, b.vel.length() * 0.02)
				draw_line(tail.round(), b.pos.round(), Color(1.0, 0.9 - 0.4 * t, 0.5 - 0.4 * t, 1.0 - t), 1.0)



## A melee blow lands at `at`, travelling along `direction`: a white starburst that pops and
## shrinks, a quick white flash of light, and for things that don't bleed (walls, crates, windows)
## a puff of dust and a few sparks. `heavy` = it hit someone.
static func melee_hit(from: Node, at: Vector2, direction: Vector2, heavy: bool) -> void:
	var level := from.get_tree().current_scene
	if level == null:
		return
	# a meaty smack on someone, a dull knock on anything else
	Sfx.play("punch" if heavy else "melee_wall", at)
	var star := PunchStar.new()
	star.big = heavy
	star.z_index = 22
	star.material = BulletTracer.flat()
	star.rotation = direction.angle()
	level.add_child(star)
	star.global_position = at
	_flash_light(level, at, Color(1.0, 0.97, 0.92), 0.8 if heavy else 0.5, 0.2, 0.07, false)
	if not heavy:
		var dust := Sparks.new()
		dust.setup(-direction, true)
		dust.z_index = 19
		level.add_child(dust)
		dust.global_position = at
		var sparks := Sparks.new()
		sparks.setup(-direction, false, false, 0.6)
		sparks.z_index = 20
		sparks.material = glow()
		level.add_child(sparks)
		sparks.global_position = at


## The white impact star of a melee hit: pops up big, then shrinks away. Longer rays along the blow.
class PunchStar extends Node2D:
	const LIFE := 0.13
	var big: bool = true
	var _age: float = 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFE:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var t := _age / LIFE
		var size := (9.0 if big else 6.0) * (1.0 - t * t) * (1.25 if t < 0.25 else 1.0)
		var edge := Color(BulletTracer.EDGE, BulletTracer.EDGE.a * (1.0 - t))
		var white := Color(1, 1, 1, 1.0 - t * 0.6)
		var rays: Array[Vector2] = [Vector2(size, 0), Vector2(0, size * 0.6),
				Vector2(1, 1).normalized() * size * 0.5, Vector2(1, -1).normalized() * size * 0.5]
		for ray in rays:
			draw_line(-ray, ray, edge, 3.0)
		for ray in rays:
			draw_line(-ray, ray, white, 1.0)
		var core := 2.0 if t < 0.5 else 1.0
		draw_rect(Rect2(-core, -core, core * 2.0, core * 2.0), Color.WHITE)
