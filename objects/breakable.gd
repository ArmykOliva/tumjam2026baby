@tool
class_name Breakable
extends StaticBody2D
## Blocks walking and bullets until it runs out of hp, then turns into debris you can walk over.
## Uses the same damage system as Bullet: anything that hits it calls take_damage(damage).
## Pick what it looks like with `kind`.
##
## Juice: every hit flashes it white and knocks it about a little. When it breaks it bursts into
## pixel chunks cut from its own sprite that fly, spin, bounce and stay on the floor, with dust, a
## small screen shake and a short freeze. Each kind adds its own: a sputtering light and sparks
## from a monitor, water from the cooler, drip fluid from the IV stand, leaves and soil from the
## plant, paper from the boxes, bolts and sparks from the wheelchair (effects/debris.gd).
##
## The newer kinds (art in tiles/objects2.png, same layout: row 0 intact, row 1 broken):
##   OXYGEN_TANK  goes up in a fireball: kills enemies in blast_radius (not through walls), sets
##                off other tanks and breakables, blows out windows, scorches the floor.
##   EXTINGUISHER bursts into a white cloud and flies about the room spinning.
##   VENDING      spills cans, snacks and glass, sputters out.
##   AQUARIUM     shatters: a flood of water and fish flopping on the floor.
##   MED_SHELF    rains bottles, pills and pill boxes.
##   TV           plays static (and glows) until it bursts in sparks and glass.
##   DESK_LAMP    sits on a desk and lights it; breaks and goes dark.
##   GURNEY       rolls when it's shot or pushed (so does the wheelchair, TROLLEY), and can run
##                someone over.

signal broken

enum Kind { IV_STAND, MONITOR, PLANT, WATER_COOLER, BOXES, TROLLEY,
	OXYGEN_TANK, EXTINGUISHER, VENDING, AQUARIUM, MED_SHELF, TV, DESK_LAMP, GURNEY }

## The first kind drawn on the second sheet (tiles/objects2.png).
const FIRST_SHEET2 := Kind.OXYGEN_TANK
const SHEET1 := preload("res://tiles/objects_lit.tres")
const SHEET2 := preload("res://tiles/objects2_lit.tres")
const PLAYER_RADIUS := 7.0
const HALF := 6.0

const T := 16
const ROW_INTACT := 1
const ROW_BROKEN := 2

## Sounds (audio/sfx, through the Sfx autoload): a hit per material, a break per kind.
const HIT_SOUND := {
	Kind.IV_STAND: "obj_hit_metal", Kind.MONITOR: "obj_hit_plastic", Kind.PLANT: "obj_hit_ceramic",
	Kind.WATER_COOLER: "obj_hit_plastic", Kind.BOXES: "obj_hit_wood", Kind.TROLLEY: "obj_hit_metal",
	Kind.OXYGEN_TANK: "obj_hit_metal", Kind.EXTINGUISHER: "obj_hit_metal", Kind.VENDING: "obj_hit_metal",
	Kind.AQUARIUM: "obj_hit_glass", Kind.MED_SHELF: "obj_hit_glass", Kind.TV: "obj_hit_plastic",
	Kind.DESK_LAMP: "obj_hit_metal", Kind.GURNEY: "obj_hit_metal",
}
const BREAK_SOUND := {
	Kind.IV_STAND: "obj_break_iv", Kind.MONITOR: "obj_break_monitor", Kind.PLANT: "obj_break_plant",
	Kind.WATER_COOLER: "obj_break_cooler", Kind.BOXES: "obj_break_boxes", Kind.TROLLEY: "obj_break_wheelchair",
	Kind.OXYGEN_TANK: "obj_break_oxygen", Kind.EXTINGUISHER: "obj_break_extinguisher",
	Kind.VENDING: "obj_break_vending", Kind.AQUARIUM: "obj_break_aquarium", Kind.MED_SHELF: "obj_break_medshelf",
	Kind.TV: "obj_break_tv", Kind.DESK_LAMP: "obj_break_lamp", Kind.GURNEY: "obj_break_gurney",
}

const SHAKE_ON_HIT := 1.0
const SHAKE_ON_BREAK := 3.5
const HIT_STOP_ON_BREAK := 0.045

@export var kind := Kind.IV_STAND:
	set(value):
		kind = value
		_update_sprite()

@export var hp: int = 1

## Oxygen tank: how far the blast reaches (px).
@export var blast_radius := 60.0

var navigation_region: NavigationRegion2D

var is_broken := false

var _nudge: Tween
## Rolling (gurney, wheelchair): how fast it's going, and how far it went since it stopped last.
var _roll := Vector2.ZERO
var _rolled := 0.0
var _light: PointLight2D
var _static: Node2D
## The wheels' rumble while it rolls (gurney, wheelchair).
var _roll_sound: AudioStreamPlayer2D


func _ready() -> void:
	_update_sprite()

	if not Engine.is_editor_hint():
		add_to_group("breakables")
		navigation_region = get_tree().get_first_node_in_group(
            "navigation_region"
		) as NavigationRegion2D
		_add_extras()
	set_physics_process(not Engine.is_editor_hint() and _rolls())


func _rolls() -> bool:
	return kind == Kind.GURNEY or kind == Kind.TROLLEY


## The lamp's light, the TV's static and glow.
func _add_extras() -> void:
	match kind:
		Kind.DESK_LAMP:
			_light = _make_light(Color(1.0, 0.8, 0.5), 0.75, 0.9)
			_light.position = Vector2(2, -2)
		Kind.TV:
			_light = _make_light(Color(0.6, 0.75, 1.0), 0.45, 0.8)
			_light.position = Vector2(0, 4)
			_static = TvStatic.new()
			add_child(_static)
			# the static hisses until the set bursts (freed with _static)
			Debris.loop_sound(_static, "obj_tv_static_loop", -6.0, 220.0)
			var sprite := get_node_or_null("Sprite2D") as Sprite2D
			if sprite:
				_static.material = sprite.material


func _make_light(colour: Color, energy: float, size: float) -> PointLight2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 96
	tex.height = 96
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var light := PointLight2D.new()
	light.texture = tex
	light.texture_scale = size
	light.color = colour
	light.energy = energy
	light.height = 20.0
	add_child(light)
	return light


func take_damage(damage: int) -> void:
	if is_broken:
		return

	hp -= damage

	var direction := _hit_direction()

	if hp > 0:
		_sound(HIT_SOUND.get(kind, ""))
		_hit_feedback(direction)
		if _rolls():
			push(direction * 150.0)
		return

	is_broken = true
	_sound(BREAK_SOUND.get(kind, ""))
	_roll_rumble(0.0)

	$CollisionShape2D.set_deferred("disabled", true)

	_shatter(direction)

	_update_sprite()

	broken.emit()

	update_navigation.call_deferred()


## Gives it a shove (rolling kinds only): it rolls off at `velocity` and slows down.
func push(velocity: Vector2) -> void:
	if is_broken or not _rolls():
		return
	_roll = velocity
	collision_mask = 1 | 8 | 256
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if is_broken:
		set_physics_process(false)
		return
	# the player leaning into it pushes it along
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var to_me := global_position - player.global_position
		var reach := HALF + PLAYER_RADIUS + 2.5
		if absf(to_me.x) < reach and absf(to_me.y) < reach:
			var input := Input.get_vector("MoveLeft", "MoveRight", "MoveUp", "MoveDown")
			if input != Vector2.ZERO and input.normalized().dot(to_me.normalized()) > 0.4:
				var want := input.normalized() * 95.0
				if _roll.length() < want.length():
					_roll = want
					collision_mask = 1 | 8 | 256
	_roll_rumble(_roll.length())
	if _roll.length() < 4.0:
		_roll = Vector2.ZERO
		if _rolled > 4.0:
			_rolled = 0.0
			update_navigation.call_deferred()
		return
	var hit := move_and_collide(_roll * delta)
	_rolled += (_roll * delta).length()
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite:
		sprite.rotation = lerp_angle(sprite.rotation, clampf(_roll.x * 0.002, -0.12, 0.12), 0.3)
	if hit:
		var body := hit.get_collider()
		if body and body.is_in_group("enemies") and _roll.length() > 90.0 and body.has_method("take_damage"):
			body.take_damage(1)
			var blood := BloodSystem.find(self)
			if blood:
				blood.shake(2.0)
		if _roll.length() > 40.0:
			_sound(HIT_SOUND.get(kind, ""), linear_to_db(clampf(_roll.length() / 200.0, 0.2, 1.0)))
		var normal := hit.get_normal()
		_roll = (_roll.bounce(normal) if normal.is_normalized() else -_roll) * 0.35
		if sprite:
			_hit_feedback(-normal if normal.is_normalized() else -_roll.normalized())
	_roll *= pow(0.25, delta)


## Plays one of the sounds (the Sfx autoload) at this object.
func _sound(sound: String, volume_db := 0.0) -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx and sound != "":
		sfx.play(sound, global_position, volume_db)


## The rolling rumble follows the speed: louder and higher the faster it goes, off when it stops.
func _roll_rumble(speed: float) -> void:
	if speed < 4.0:
		if _roll_sound and _roll_sound.playing:
			_roll_sound.stop()
		return
	if _roll_sound == null:
		_roll_sound = Debris.loop_sound(self, "obj_roll_loop", -80.0, 400.0, false)
		if _roll_sound == null:
			return
	_roll_sound.volume_db = linear_to_db(clampf(speed / 160.0, 0.05, 1.0)) - 2.0
	_roll_sound.pitch_scale = clampf(0.75 + speed / 400.0, 0.75, 1.3)
	if not _roll_sound.playing:
		_roll_sound.play()


func update_navigation() -> void:
	if not is_instance_valid(navigation_region):
		return

	while navigation_region.is_baking():
		await navigation_region.bake_finished

		if not is_instance_valid(navigation_region):
			return

	navigation_region.bake_navigation_polygon()


func _update_sprite() -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D

	if sprite:
		if int(kind) >= FIRST_SHEET2:
			sprite.texture = SHEET2
			sprite.region_rect = Rect2((int(kind) - FIRST_SHEET2) * T, (1 if is_broken else 0) * T, T, T)
		else:
			sprite.texture = SHEET1
			sprite.region_rect = Rect2(
				int(kind) * T,
				(ROW_BROKEN if is_broken else ROW_INTACT) * T,
				T,
				T
			)


# ------------------------------------------------------------------ juice
## Which way the blow came from: the bullet that is hitting it right now, or else from the player
## (a punch), or else any way.
func _hit_direction() -> Vector2:
	if not is_inside_tree():
		return Vector2.RIGHT
	var best: Node2D = null
	var best_dist := 40.0
	for node in get_tree().get_nodes_in_group("bullets"):
		var b := node as Node2D
		if b and b.global_position.distance_to(global_position) < best_dist:
			best_dist = b.global_position.distance_to(global_position)
			best = b
	if best and best.get("direction") is Vector2:
		return (best.get("direction") as Vector2).normalized()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(global_position) > 0.5:
		return player.global_position.direction_to(global_position)
	return Vector2.RIGHT.rotated(randf() * TAU)


## A hit that doesn't break it yet: a white flash, a knock in the hit direction and a little
## wobble back, and a few chips.
func _hit_feedback(direction: Vector2) -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or not is_inside_tree():
		return
	_flash(sprite)
	if _nudge and _nudge.is_valid():
		_nudge.kill()
	sprite.position = Vector2.ZERO
	_nudge = sprite.create_tween()
	_nudge.tween_property(sprite, "position", (direction * 2.0).round(), 0.03)
	for i in 3:
		_nudge.tween_property(sprite, "position", Vector2(randi_range(-1, 1), randi_range(-1, 1)), 0.03)
	_nudge.tween_property(sprite, "position", Vector2.ZERO, 0.04)
	var debris := Debris.spawn(self, sprite.material, global_position)
	debris.bits(_chip_colours(), 3, global_position, direction, Vector2(30, 80), Vector2(1, 2))
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(SHAKE_ON_HIT)


func _flash(sprite: Sprite2D) -> void:
	sprite.modulate = Color(4, 4, 4, 1)
	sprite.create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.1)


## It breaks: chunks of its own sprite fly out, dust, shake, a short freeze, and whatever this kind
## of thing has inside.
func _shatter(direction: Vector2) -> void:
	var sprite := get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or not is_inside_tree():
		return
	if _nudge and _nudge.is_valid():
		_nudge.kill()
	sprite.position = Vector2.ZERO
	_flash(sprite)
	var at := global_position
	var debris := Debris.spawn(self, sprite.material, at)
	# the intact drawing, cut into chunks (the extinguisher flies off whole instead)
	var intact := Rect2(sprite.region_rect.position.x, 0 if kind >= FIRST_SHEET2 else ROW_INTACT * T, T, T)
	if kind != Kind.EXTINGUISHER:
		debris.chunks(sprite.texture, intact, at, direction, 2.2 if kind == Kind.OXYGEN_TANK else 1.0)
	Debris.dust(self, at, direction, 10)
	if is_instance_valid(_light):
		Debris.flicker(self, _light.global_position, _light.color, 0.5 if kind == Kind.DESK_LAMP else 1.2, true)
		_light.queue_free()
	if is_instance_valid(_static):
		_static.queue_free()
	var glass := PackedColorArray([Color(0.78, 0.9, 0.95), Color(0.92, 0.97, 1.0), Color(0.6, 0.78, 0.86)])

	match kind:
		Kind.MONITOR:
			debris.bits(PackedColorArray([Color(0.55, 0.95, 0.6), Color(0.85, 0.95, 1.0), Color(0.3, 0.32, 0.36)]),
				10, at, direction, Vector2(50, 150), Vector2(1, 2))
			Debris.sparks(self, at, direction)
			Debris.sparks(self, at, -direction)
			Debris.flicker(self, at, Color(0.6, 0.9, 1.0), 2.6, true)
		Kind.WATER_COOLER:
			var water := PackedColorArray([Color(0.55, 0.8, 1.0, 0.85), Color(0.75, 0.9, 1.0, 0.8), Color(0.4, 0.65, 0.95, 0.85)])
			debris.bits(water, 34, at, direction, Vector2(30, 150), Vector2(1, 2), 0.0, true, 1.6, 8.0, Vector2(40, 130))
			debris.puddle(at + direction * 6.0, 11.0, Color(0.5, 0.72, 0.95, 0.55), 1.6)
			debris.bits(PackedColorArray([Color(0.85, 0.95, 1.0), Color(0.6, 0.8, 1.0)]), 8, at, direction,
				Vector2(40, 120), Vector2(1, 3))
		Kind.IV_STAND:
			var fluid := PackedColorArray([Color(0.85, 0.95, 0.75, 0.8), Color(0.95, 1.0, 0.85, 0.75)])
			debris.bits(fluid, 16, at, direction, Vector2(25, 110), Vector2(1, 2), 0.0, true, 1.1, 10.0)
			debris.puddle(at + direction * 4.0, 6.0, Color(0.85, 0.95, 0.75, 0.45), 1.0)
			debris.bits(PackedColorArray([Color(0.8, 0.82, 0.85), Color(0.6, 0.62, 0.66)]), 6, at, direction,
				Vector2(40, 120), Vector2(1, 2))
		Kind.PLANT:
			var leaves := PackedColorArray([Color(0.3, 0.62, 0.25), Color(0.42, 0.75, 0.3), Color(0.22, 0.5, 0.2)])
			debris.bits(leaves, 16, at, direction, Vector2(30, 90), Vector2(2, 3), 22.0, false, 1.3, 9.0, Vector2(50, 110))
			var soil := PackedColorArray([Color(0.36, 0.24, 0.15), Color(0.45, 0.3, 0.18), Color(0.28, 0.18, 0.11)])
			debris.bits(soil, 22, at, direction, Vector2(20, 90), Vector2(1, 2), 0.0, false, 1.2, 3.0, Vector2(10, 50))
			debris.puddle(at, 5.0, Color(0.3, 0.2, 0.12, 0.9), 0.4)
			Debris.dust(self, at, direction, 8, Color(0.45, 0.33, 0.22, 0.45))
		Kind.BOXES:
			var paper := PackedColorArray([Color(0.95, 0.95, 0.92), Color(0.88, 0.88, 0.84), Color(0.98, 0.96, 0.85)])
			debris.bits(paper, 18, at, direction, Vector2(30, 110), Vector2(2, 3), 30.0, false, 1.4, 10.0, Vector2(60, 140))
			debris.bits(PackedColorArray([Color(0.72, 0.55, 0.35), Color(0.6, 0.45, 0.28)]), 8, at, direction,
				Vector2(40, 120), Vector2(2, 3))
		Kind.TROLLEY:
			debris.bits(PackedColorArray([Color(0.7, 0.72, 0.76), Color(0.4, 0.42, 0.46), Color(0.2, 0.2, 0.22)]),
				10, at, direction, Vector2(60, 170), Vector2(1, 2))
			Debris.sparks(self, at, direction)
		Kind.OXYGEN_TANK:
			_explode(at, debris)
			return
		Kind.EXTINGUISHER:
			Debris.dust(self, at, direction, 30, Color(0.96, 0.97, 1.0, 0.75), 2.2)
			Debris.spinner(self, sprite.material, sprite.texture, intact, at, direction)
			debris.bits(PackedColorArray([Color(0.97, 0.97, 0.97), Color(0.88, 0.9, 0.92)]), 40, at, direction,
				Vector2(20, 120), Vector2(1, 2), 0.0, true, 2.4, 4.0)
		Kind.VENDING:
			var cans := PackedColorArray([Color(0.9, 0.24, 0.24), Color(0.24, 0.47, 0.9), Color(0.94, 0.78, 0.24),
				Color(0.31, 0.78, 0.43), Color(0.94, 0.94, 0.96)])
			debris.bits(cans, 16, at, direction, Vector2(50, 170), Vector2(2, 3), 0.0, false, 1.2, 8.0)
			debris.bits(glass, 22, at, direction, Vector2(60, 190), Vector2(1, 2))
			debris.bits(PackedColorArray([Color(0.6, 0.35, 0.2), Color(0.95, 0.85, 0.3)]), 10, at, direction,
				Vector2(30, 110), Vector2(2, 2), 10.0)
			debris.puddle(at + direction * 8.0, 8.0, Color(0.35, 0.18, 0.08, 0.6), 1.4)
			Debris.sparks(self, at, direction)
			Debris.flicker(self, at, Color(0.9, 0.5, 0.5), 1.6, true)
		Kind.AQUARIUM:
			var water := PackedColorArray([Color(0.45, 0.7, 1.0, 0.85), Color(0.7, 0.88, 1.0, 0.8), Color(0.35, 0.6, 0.95, 0.85)])
			debris.bits(water, 60, at, direction, Vector2(30, 190), Vector2(1, 3), 0.0, true, 2.2, 8.0, Vector2(30, 120))
			debris.puddle(at + direction * 8.0, 24.0, Color(0.45, 0.68, 0.95, 0.5), 2.2)
			debris.bits(glass, 26, at, direction, Vector2(50, 180), Vector2(1, 2))
			debris.bits(PackedColorArray([Color(0.25, 0.62, 0.3), Color(0.35, 0.75, 0.35)]), 8, at, direction,
				Vector2(20, 80), Vector2(1, 3), 8.0)
			debris.fish(3, at, direction)
		Kind.MED_SHELF:
			var meds := PackedColorArray([Color(0.6, 0.35, 0.15), Color(0.95, 0.95, 0.95), Color(0.35, 0.6, 0.88),
				Color(0.9, 0.35, 0.35), Color(0.98, 0.86, 0.35), Color(0.47, 0.8, 0.55)])
			debris.bits(meds, 22, at, direction, Vector2(40, 160), Vector2(2, 3), 0.0, false, 1.4, 10.0)
			var pills := PackedColorArray([Color(1, 1, 1), Color(1.0, 0.7, 0.8), Color(1.0, 0.95, 0.5), Color(0.6, 0.85, 1.0)])
			debris.bits(pills, 45, at, direction, Vector2(30, 170), Vector2(1, 1), 0.0, false, 2.0, 9.0)
			debris.bits(PackedColorArray([Color(0.96, 0.96, 0.92), Color(0.85, 0.9, 0.95)]), 8, at, direction,
				Vector2(30, 100), Vector2(2, 3), 25.0)
			debris.puddle(at + direction * 5.0, 5.0, Color(0.6, 0.25, 0.3, 0.55), 1.0)
		Kind.TV:
			debris.bits(glass, 20, at, direction, Vector2(60, 180), Vector2(1, 2))
			debris.bits(PackedColorArray([Color(0.2, 0.2, 0.22), Color(0.35, 0.35, 0.4)]), 8, at, direction,
				Vector2(40, 130), Vector2(1, 2))
			Debris.sparks(self, at, direction)
			Debris.sparks(self, at, -direction)
			Debris.sparks(self, at, direction.orthogonal())
			GunFx.flash(get_tree().current_scene, at, Color(0.7, 0.85, 1.0), 1.4, 0.3, 0.2)
		Kind.DESK_LAMP:
			debris.bits(PackedColorArray([Color(1.0, 0.97, 0.85), Color(0.95, 0.95, 0.95)]), 10, at, direction,
				Vector2(40, 140), Vector2(1, 1))
			debris.bits(PackedColorArray([Color(0.16, 0.43, 0.35), Color(0.35, 0.66, 0.55)]), 5, at, direction,
				Vector2(40, 120), Vector2(1, 2))
			Debris.sparks(self, at, direction)
		Kind.GURNEY:
			debris.bits(PackedColorArray([Color(0.7, 0.72, 0.76), Color(0.4, 0.42, 0.46), Color(0.2, 0.2, 0.22)]),
				12, at, direction, Vector2(60, 170), Vector2(1, 2))
			debris.bits(PackedColorArray([Color(0.95, 0.96, 0.98), Color(0.5, 0.7, 0.8)]), 14, at, direction,
				Vector2(30, 110), Vector2(2, 3), 18.0)
			Debris.sparks(self, at, direction)

	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(SHAKE_ON_BREAK)
		blood.hit_stop(HIT_STOP_ON_BREAK)
	GunFx.flash(get_tree().current_scene, at, Color(1.0, 0.92, 0.8), 0.6, 0.25, 0.12)


## The oxygen tank goes up: a fireball, everyone in reach (not behind a wall) dies, other
## breakables in reach break (more tanks go up after a beat), windows blow out, the floor scorches.
func _explode(at: Vector2, debris: Debris) -> void:
	Debris.fireball(self, at, blast_radius * 0.5)
	debris.puddle(at, 15.0, Color(0.07, 0.06, 0.05, 0.8), 0.25)
	debris.bits(PackedColorArray([Color(0.1, 0.09, 0.08), Color(0.2, 0.18, 0.15)]), 26, at, Vector2.ZERO,
		Vector2(40, 200), Vector2(1, 2), 0.0, false, 3.0, 4.0)
	for i in 4:
		Debris.sparks(self, at, Vector2.RIGHT.rotated(TAU * i / 4.0 + randf()))
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node2D
		if e and e.global_position.distance_to(at) < blast_radius and _in_the_open(at, e.global_position) \
				and e.has_method("take_damage"):
			e.take_damage(10)
	for node in get_tree().get_nodes_in_group("breakables"):
		var b := node as Breakable
		if b and b != self and not b.is_broken and b.global_position.distance_to(at) < blast_radius \
				and _in_the_open(at, b.global_position):
			var dist := b.global_position.distance_to(at)
			get_tree().create_timer(0.05 + dist / blast_radius * 0.15).timeout.connect(_blast_hit.bind(b, at))
	for node in get_tree().get_nodes_in_group("glass"):
		var g := node as Node2D
		if g and g.global_position.distance_to(at) < blast_radius * 1.2 and g.has_method("shatter") \
				and not g.get("is_broken"):
			g.shatter(at.direction_to(g.global_position))
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(9.0)
		blood.hit_stop(0.09)


static func _blast_hit(b: Breakable, at: Vector2) -> void:
	if not is_instance_valid(b) or b.is_broken:
		return
	if b._rolls():
		b.push(at.direction_to(b.global_position) * 260.0)
		b.take_damage(2)
	else:
		b.take_damage(b.hp)


## No wall between the two points (furniture doesn't stop a blast).
func _in_the_open(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	return not (hit.collider is TileMapLayer and (hit.collider as TileMapLayer).name == "Walls")


func _chip_colours() -> PackedColorArray:
	match kind:
		Kind.PLANT:
			return PackedColorArray([Color(0.3, 0.62, 0.25), Color(0.42, 0.75, 0.3)])
		Kind.BOXES:
			return PackedColorArray([Color(0.72, 0.55, 0.35), Color(0.95, 0.95, 0.92)])
		Kind.WATER_COOLER, Kind.AQUARIUM:
			return PackedColorArray([Color(0.6, 0.82, 1.0, 0.9), Color(0.85, 0.95, 1.0)])
		Kind.VENDING:
			return PackedColorArray([Color(0.6, 0.12, 0.16), Color(0.8, 0.9, 0.95)])
		Kind.MED_SHELF:
			return PackedColorArray([Color(1, 1, 1), Color(0.9, 0.35, 0.35), Color(0.35, 0.6, 0.88)])
		Kind.TV:
			return PackedColorArray([Color(0.16, 0.16, 0.18), Color(0.8, 0.85, 0.9)])
	return PackedColorArray([Color(0.75, 0.77, 0.8), Color(0.45, 0.47, 0.5)])


## Static on the TV's screen: grey snow that changes every few frames, with a rolling bar.
class TvStatic extends Node2D:
	var _t := 0.0
	var _bar := 0.0

	func _process(delta: float) -> void:
		_t -= delta
		_bar = fmod(_bar + delta * 6.0, 7.0)
		if _t <= 0.0:
			_t = 0.06
			queue_redraw()

	func _draw() -> void:
		for y in range(-3, 2):
			for x in range(-5, 5):
				var v := randf_range(0.35, 1.0)
				if int(_bar) - 3 == y:
					v = minf(1.0, v + 0.3)
				draw_rect(Rect2(x, y, 1, 1), Color(v, v, v))
