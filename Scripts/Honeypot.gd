class_name Honeypot
extends Node2D
## The honeypot (design doc, Special weapon). Lies on the floor until the player walks over it,
## then he carries it on his shoulder.
##   - Hold RMB (or Shift, for touchpads): raise it. It is held up in front of him and works as a
##     shield: enemy bullets from the front stop on it, but every bullet it stops costs it honey
##     (block_cost). The enemies near him (within surround_radius) stop shooting and close in,
##     spreading around him (one always from the exit side). If any of them touches him (a Shield
##     Chaser's shield counts), he's captured: game over. The enemies further off keep shooting.
##     All of this only once the enemies are hostile (after the first shot or throw); before
##     that they leave him alone.
##   - Tap RMB / Shift (shorter than PlayerController.pot_tap_time): throw it at the cursor, from
##     the shoulder. Like a shot, it makes everyone hostile. It flies in a straight line, fast and spinning,
##     bounces off walls, furniture and doors, and slows down until it stops. While it is fast,
##     any enemy it hits dies, and it bounces off the body and goes on slower. Where it first
##     hits something (or where it stops, if it hits nothing) it bursts: every enemy within
##     splash_radius dies. Each throw costs 1 HP. Then it lies where it stopped until the player
##     picks it up again.
##   - Release RMB / Shift: lower it without throwing. The enemies go back to fighting.
## Its HP is hidden from the player; it decides the ending (in the real world it is a baby).

signal thrown
signal splashed(position: Vector2, killed: int)
signal captured
## The raised pot stopped a bullet.
signal blocked

enum PotState { GROUND, CARRIED, FLYING }

## While the pot is raised, each enemy closing in heads for a point this much closer to the
## player than it is now, on its own side of him, so they come straight in from all sides.
const APPROACH_STEP := 40.0
## An enemy that is closing in keeps on until it is this much further out than surround_radius,
## so it doesn't flip between closing in and shooting at the edge.
const SURROUND_SLACK := 24.0
## Where the pot is in the player's sprites (pixels from his centre, facing right): on his
## shoulder, and held up to throw. The player's sprites draw it there, so its own sprite hides.
const ON_SHOULDER := Vector2(10, -10)
const HELD_UP := Vector2(13, -3)

## What the flying pot bounces off: walls (layer 1), low furniture (layer 3) and doors (layer 9).
const BOUNCE_MASK := 1 | 4 | 256
## What it hits on the way: enemies and the Shield Chaser's shield (layer 4).
const ENEMY_MASK := 8
## The raised pot's body is on the honeypot layer (8), which only the enemies' bullets hit.
const SHIELD_LAYER := 128
## Size of the flying pot, and of the raised pot as a shield (px). The shield sits on the
## player's line of sight (the pot is held a little to the side), wide enough to cover his body.
const RADIUS := 5.0
## Flying fast, it hits an enemy this close to its path (much wider than the pot looks: the throw
## should land), while walls and doorways still only see RADIUS.
const HIT_RADIUS := 13.0
const SHIELD_RADIUS := 8.0
## Slower than this (px/s) it has stopped.
const REST_SPEED := 6.0
## A drop of honey every this many pixels while it flies.
const TRAIL_STEP := 6.0
const SPLASH_RING_TIME := 0.4
const BLOCK_FLASH_TIME := 0.12
const HONEY := Color(1.0, 0.72, 0.2)
const HONEY_LIGHT := Color(1.0, 0.7, 0.28)
## The pot's glow (a warm light on it): its energy with no honey left and with all of it, and
## its reach (px).
const GLOW_EMPTY := 0.12
const GLOW_FULL := 1.15
const GLOW_REACH := 46.0

## Lying in a crib (the nursery): the crib's rails are drawn over it and it's a little smaller,
## until he first picks it up.
@export var in_crib := true
const CRIB_RAILS := preload("res://tiles/crib_rails.png")
const IN_CRIB_SCALE := 0.65
var _crib: Sprite2D

@export var max_hp: int = 10
@export var splash_radius: float = 60.0
@export var magnet_radius: float = 28.0
@export var magnet_speed: float = 160.0
## The pot's look.
@export var pot_texture: Texture2D
## The real-world look (the baby), for later.
@export var real_texture: Texture2D

@export_group("Throw")
## How fast it leaves his hands (px/s).
@export var throw_speed: float = 500.0
## How much of the player's own speed toward the throw it takes along.
@export var carry_over: float = 0.5
## While faster than this (px/s), any enemy it touches dies.
@export var kill_speed: float = 70.0
## How it slows down: a fixed part (px/s per second) plus a part that grows with its speed.
@export var friction: float = 220.0
@export var drag: float = 1.0
## The share of its speed it keeps when it bounces off a wall, furniture or a door.
@export var wall_bounce: float = 0.55

@export_group("Raised")
## Enemies closer than this to the player (px) stop shooting and close in while the pot is up.
@export var surround_radius: float = 140.0
## Honey (HP) lost for each bullet the raised pot stops.
@export var block_cost: int = 1

var hp: int
var pot_state: PotState = PotState.GROUND
var carrier: PlayerController
var is_raised: bool = false
var was_raised_once: bool = false
var throws: int = 0
## Speed and direction while it flies (px/s).
var velocity: Vector2 = Vector2.ZERO

var _spin: float = 0.0
## This throw has already burst.
var _splashed: bool = false
## Bodies this throw is done with: killed enemies and smashed breakables (they go away at the
## end of the frame, so they are skipped until then).
var _done_with: Array[RID] = []
## The bosses this throw has hit already: a boss takes the pot once a throw (MiniBoss).
var _bosses_hit: Array[Enemy] = []
var _trail_distance: float = 0.0
var _pickup_lock: float = 0.0
var _splash_left: float = 0.0
var _splash_at: Vector2
var _flash_left: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _squash_tween: Tween
## Instance ids of the enemies closing in while the pot is raised.
var _closing_in: Dictionary = {}
var _exit_direction: Vector2 = Vector2.ZERO
var _exit_checked_at: int = -1000
var _circle: CircleShape2D
var _hit_circle: CircleShape2D
var _shield: Shield
var _glow: PointLight2D
## Seconds of sputtering left (after a blocked bullet), and the flare (1 = a burst, fading).
var _glow_flicker: float = 0.0
var _glow_flare: float = 0.0
## The last place the glow could shine from without a wall cutting it off (LightClear).
var _glow_clear := Vector2.INF

@onready var sprite: Sprite2D = $Sprite2D


## The raised pot's body. Enemy bullets hit the honeypot layer and call take_damage() on what
## they hit; on this, the pot blocks the shot.
class Shield extends StaticBody2D:
	var pot: Honeypot

	func take_damage(_damage: int) -> void:
		pot.block_shot()


func _ready() -> void:
	hp = max_hp
	add_to_group("honeypot")
	sprite.texture = pot_texture
	if in_crib:
		_crib = Sprite2D.new()
		_crib.name = "CribRails"
		_crib.texture = CRIB_RAILS
		_crib.z_index = 1
		add_child(_crib)
		# it hums to him until he picks it up (effects/honey_hum.gd)
		var hum := HoneyHum.new()
		hum.name = "HoneyHum"
		hum.pot = self
		add_child(hum)
	_circle = CircleShape2D.new()
	_circle.radius = RADIUS
	_hit_circle = CircleShape2D.new()
	_hit_circle.radius = HIT_RADIUS

	_shield = Shield.new()
	_shield.name = "Shield"
	_shield.pot = self
	_shield.collision_layer = 0  # only while raised
	_shield.collision_mask = 0
	_shield.position = Vector2(0.0, -HELD_UP.y)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = SHIELD_RADIUS
	shape.shape = circle
	_shield.add_child(shape)
	add_child(_shield)
	_make_glow()


## The pot in the current level, or null.
static func find(tree: SceneTree) -> Honeypot:
	return tree.get_first_node_in_group("honeypot") as Honeypot


## True while the pot in the level is raised.
static func is_raised_in(tree: SceneTree) -> bool:
	var pot := find(tree)
	return pot != null and pot.is_raised


func _physics_process(delta: float) -> void:
	match pot_state:
		PotState.GROUND:
			_on_ground(delta)
		PotState.CARRIED:
			_follow_carrier()
		PotState.FLYING:
			_fly(delta)
	_update_shield()
	_update_sprite(delta)
	_update_glow(delta)
	if _splash_left > 0.0:
		_splash_left -= delta
		queue_redraw()


func _on_ground(delta: float) -> void:
	_pickup_lock = maxf(0.0, _pickup_lock - delta)
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	if player == null or player.is_dead or _pickup_lock > 0.0:
		return
	var distance := global_position.distance_to(player.global_position)
	if distance > magnet_radius:
		return
	global_position = global_position.move_toward(player.global_position, magnet_speed * delta)
	if distance < 10.0:
		_pick_up(player)


func _pick_up(player: PlayerController) -> void:
	carrier = player
	player.carried_pot = self
	pot_state = PotState.CARRIED
	Sfx.play("pot_pickup")
	z_index = 1


func _follow_carrier() -> void:
	if not is_instance_valid(carrier) or carrier.is_dead:
		is_raised = false  # nobody holds it up any more
		return
	if is_raised:
		global_position = carrier.global_position + HELD_UP.rotated(carrier.rotation)
		if GameManager.is_combat_active and carrier.is_touching_enemy() and _capture():
			return
	else:
		global_position = carrier.global_position + ON_SHOULDER.rotated(carrier.rotation)
	rotation = carrier.rotation


## Called every frame by the player with whether RMB / Shift is held.
func set_raised(raised: bool) -> void:
	if pot_state != PotState.CARRIED or raised == is_raised:
		return
	is_raised = raised
	if raised:
		was_raised_once = true
		Sfx.play("pot_pickup", null, -5.0, 0.85)  # heaved up as a shield: the pickup's lift, lower
	else:
		_closing_in.clear()
	_update_shield()


## Only the raised pot stops bullets.
func _update_shield() -> void:
	var layer := SHIELD_LAYER if pot_state == PotState.CARRIED and is_raised else 0
	if _shield.collision_layer != layer:
		_shield.collision_layer = layer


## A bullet hit the raised pot: it stops there, and the pot loses honey.
## (The bullet makes the sparks itself, Scripts/gun_fx.gd.)
func block_shot() -> void:
	if pot_state != PotState.CARRIED or not is_raised:
		return
	hp -= block_cost
	_flash_left = BLOCK_FLASH_TIME
	Sfx.play("pot_block", global_position)
	_squash_hit(0.25)
	var out := Vector2.from_angle(rotation)
	var blood := BloodSystem.find(self)
	if blood:
		blood.splatter(global_position + out * 4.0, out.rotated(randf_range(-0.7, 0.7)), 0.3)
		blood.shake(2.0)
	var level := get_tree().current_scene
	if level:
		GunFx.flash(level, global_position, HONEY_LIGHT, 1.0, 0.35, 0.08)
	blocked.emit()


## Enemies the splash would hit if the pot burst at the point: in range, with no wall or closed
## door between them and the point.
func enemies_in_splash(point: Vector2) -> Array[Enemy]:
	var hit: Array[Enemy] = []
	var space := get_world_2d().direct_space_state
	for enemy in _alive_enemies():
		if enemy.global_position.distance_to(point) <= splash_radius \
				and not _splash_blocked(space, point, enemy.global_position):
			hit.append(enemy)
	return hit


## What stops the splash: walls (layer 1) and doors (layer 9). Breakables share the walls layer
## (plants, crates, coolers), but they don't shelter anyone, so the ray passes through them.
const SPLASH_BLOCK_MASK := 1 | 256

func _splash_blocked(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2) -> bool:
	var skip: Array[RID] = []
	for i in 8:
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, SPLASH_BLOCK_MASK, skip))
		if hit.is_empty():
			return false
		if hit.collider is Breakable:
			skip.append(hit.rid)
			continue
		return true
	return false


# --- Throw -----------------------------------------------------------------

## Throws the pot toward the target, straight and fast: from his shoulder (a tap on RMB) or
## raised.
func throw_to(target: Vector2) -> void:
	if pot_state != PotState.CARRIED or not is_instance_valid(carrier):
		return
	# A throw gives him away like a shot does.
	GameManager.start_combat()
	var player := carrier
	var facing := Vector2.from_angle(player.rotation)
	_done_with.clear()
	_bosses_hit.clear()

	# From where he holds it, but never from inside a wall he is standing against.
	var start := player.global_position
	var reach := global_position - start
	var fraction: float = get_world_2d().direct_space_state.cast_motion(
		_query(start, reach, BOUNCE_MASK))[0]
	start += reach * fraction
	# At the cursor; straight ahead if the cursor is on top of the pot or behind it.
	var aim := target - start
	var direction := aim.normalized() if aim.length() > 8.0 and aim.dot(facing) > 0.0 else facing
	var speed := throw_speed + maxf(0.0, player.velocity.dot(direction)) * carry_over

	player.carried_pot = null
	carrier = null
	is_raised = false
	_closing_in.clear()
	pot_state = PotState.FLYING
	_update_shield()
	global_position = start
	velocity = direction * speed
	_spin = randf_range(14.0, 20.0) * (1.0 if randf() < 0.5 else -1.0)
	_splashed = false
	_trail_distance = 0.0
	z_index = 1
	hp -= 1
	throws += 1
	Sfx.play("pot_throw", start)
	thrown.emit()
	_hit_point_blank(direction)


## Moves the flying pot for one frame: straight on until it touches something, bounces, goes on.
func _fly(delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var time_left := delta
	var moved := 0.0
	for _i in 4:  # at most a few contacts in one frame
		var motion := velocity * time_left
		if motion.length_squared() < 0.0001:
			break
		var query := _query(global_position, motion, BOUNCE_MASK | ENEMY_MASK)
		var fractions := space.cast_motion(query)
		var safe: float = fractions[0]
		# Fast, it takes out an enemy its wide hit circle reaches before it touches anything else.
		if velocity.length() > kill_speed:
			var hit := _enemy_on_path(motion)
			if not hit.is_empty() and float(hit.fraction) <= safe:
				global_position += motion * float(hit.fraction)
				moved += motion.length() * float(hit.fraction)
				time_left *= 1.0 - float(hit.fraction)
				var to_enemy := global_position.direction_to((hit.enemy as Enemy).global_position)
				_touch(hit.enemy, hit.rid, hit.point, -to_enemy if not to_enemy.is_zero_approx() else -velocity.normalized())
				continue
		global_position += motion * safe
		moved += motion.length() * safe
		if safe >= 1.0:
			break
		time_left *= 1.0 - safe
		# What it touched, and which way that faces.
		query.transform = Transform2D(0.0, global_position + motion * (float(fractions[1]) - safe))
		query.motion = Vector2.ZERO
		query.margin = 0.05
		var info := space.get_rest_info(query)
		var normal: Vector2 = info.get("normal", Vector2.ZERO)
		if normal.dot(velocity) > 0.0:
			normal = -normal
		if normal.is_zero_approx():
			normal = -velocity.normalized()
		var body: Object = instance_from_id(info.collider_id) if not info.is_empty() else null
		_touch(body, info.get("rid", RID()), info.get("point", global_position), normal.normalized())

	_drip(moved)
	var speed := maxf(0.0, velocity.length() - (friction + drag * velocity.length()) * delta)
	velocity = velocity.normalized() * speed
	# It spins slower as it slows down.
	_spin = clampf(_spin * pow(0.5, delta), -speed * 0.06, speed * 0.06)
	rotation += _spin * delta
	if speed < REST_SPEED:
		_come_to_rest()


## The flying pot touched something.
func _touch(body: Object, rid: RID, point: Vector2, normal: Vector2) -> void:
	var speed := velocity.length()
	var fast := speed > kill_speed
	var direction := velocity / maxf(speed, 0.001)

	if body is Enemy:
		var enemy := body as Enemy
		if fast and enemy.current_state != Enemy.State.DEAD:
			_kill(enemy, point, direction)
			_done_with.append(rid)
		# Off the body: it keeps most of its speed along it and comes back only a little.
		var into := normal * velocity.dot(normal)
		velocity = (velocity - into) * 0.75 - into * 0.3
		_spin = -_spin * 0.8
		_squash_hit(speed / throw_speed)
		_first_impact(direction)
		return

	if body is Breakable and fast and not (body as Breakable).is_broken:
		# Smashes straight through.
		var breakable := body as Breakable
		breakable.take_damage(breakable.hp)
		_done_with.append(rid)
		velocity *= 0.7
		GunFx.impact(self, point, direction, breakable)
		var blood := BloodSystem.find(self)
		if blood:
			blood.splatter(global_position, direction, 0.4)
			blood.shake(3.0)
		_first_impact(direction)
		return

	_bounce(body, point, normal)
	_first_impact(velocity.normalized())


## The first live enemy (not a shield) the wide hit circle touches along `motion`:
## {fraction, enemy, rid, point}, or empty.
func _enemy_on_path(motion: Vector2) -> Dictionary:
	var space := get_world_2d().direct_space_state
	var exclude: Array[RID] = _done_with.duplicate()
	for _k in 4:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = _hit_circle
		query.transform = Transform2D(0.0, global_position)
		query.motion = motion
		query.collision_mask = ENEMY_MASK
		query.exclude = exclude
		var fractions := space.cast_motion(query)
		if float(fractions[0]) >= 1.0:
			return {}
		query.transform = Transform2D(0.0, global_position + motion * float(fractions[1]))
		query.motion = Vector2.ZERO
		var info := space.get_rest_info(query)
		if info.is_empty():
			return {}
		var body := instance_from_id(info.collider_id)
		if body is Enemy and (body as Enemy).current_state != Enemy.State.DEAD:
			return {fraction = float(fractions[0]), enemy = body, rid = info.rid, point = info.point}
		exclude.append(info.rid)
	return {}


## Off a wall, furniture, a door or a shield.
func _bounce(body: Object, point: Vector2, normal: Vector2) -> void:
	var into := -velocity.dot(normal)  # how hard it hit (px/s)
	var direction := velocity.normalized()
	velocity = velocity.bounce(normal) * wall_bounce
	_spin = -_spin * 0.7 + randf_range(-4.0, 4.0)
	if into > 20.0:  # a clonk, softer the slower it hits (not the splash's first contact: that has its own)
		Sfx.play("pot_bounce", point, clampf(linear_to_db(into / kill_speed), -18.0, 0.0))
	_squash_hit(into / throw_speed)

	if body is AnimatableBody2D and (body as Node).get_parent() is Door:
		# one push, as hard as the hit
		((body as Node).get_parent() as Door).push_open(point, direction, into / 3000.0)
	if body is ChaserShield and into > kill_speed:
		(body as ChaserShield).take_damage(1)
	if into > kill_speed:
		GunFx.impact(self, point, -normal, body as Node)  # sparks and dust off the wall
	var blood := BloodSystem.find(self)
	if blood and into > 20.0:
		blood.splatter(global_position, velocity, clampf(into / throw_speed * 0.6, 0.15, 0.6))
		blood.shake(2.0 if into > kill_speed else 1.0)


func _kill(enemy: Enemy, point: Vector2, direction: Vector2) -> void:
	var blood := BloodSystem.find(self)
	if blood:
		blood.hit(enemy, point, direction, 3)  # also aims the death splatter the way it flew
		blood.splatter(point + direction * 4.0, direction, 1.6)  # a meaty extra burst
		blood.hit_stop(0.09)
		blood.shake(6.0)
	var level := get_tree().current_scene
	if level:
		GunFx.flash(level, point, HONEY_LIGHT, 1.6, 0.8, 0.15, true)
	_pot_hit(enemy)


## The pot's hit: anyone else dies; a boss takes it once a throw (half his health, MiniBoss).
func _pot_hit(enemy: Enemy) -> void:
	if enemy is MiniBoss:
		if _bosses_hit.has(enemy):
			return
		_bosses_hit.append(enemy)
	enemy.take_damage(1000)


## Thrown with an enemy right on the pot: the throw starts inside him, so hit him first.
func _hit_point_blank(direction: Vector2) -> void:
	var query := _query(global_position, Vector2.ZERO, ENEMY_MASK)
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		var enemy := hit.collider as Enemy
		if enemy and enemy.current_state != Enemy.State.DEAD:
			_kill(enemy, global_position, direction)
			_done_with.append(hit.rid)
			velocity *= 0.6
			_first_impact(direction)


func _first_impact(direction: Vector2) -> void:
	if not _splashed:
		_splash(global_position, direction)


## The burst: kills every enemy within splash_radius. Once per throw.
func _splash(at: Vector2, direction: Vector2) -> void:
	_splashed = true
	Sfx.play("pot_splash", at)
	var killed := enemies_in_splash(at)
	for enemy in killed:
		_pot_hit(enemy)  # the splash one-shots, shield or not (a boss: half, once a throw)
	var blood := BloodSystem.find(self)
	if blood:
		blood.death(at, direction, 2.0)
		blood.pool(at, splash_radius * 0.4, 1.5)
		blood.shake(6.5)
		blood.hit_stop(0.08)
	var level := get_tree().current_scene
	if level:
		GunFx.flash(level, at, HONEY_LIGHT, 2.4, 1.0, 0.3, true)
	_splash_at = at
	_splash_left = SPLASH_RING_TIME
	queue_redraw()
	# the crash is heard around (Enemy.hear)
	Enemy.hear_shot(get_tree(), at, 0.8)
	splashed.emit(at, killed.size())


func _come_to_rest() -> void:
	velocity = Vector2.ZERO
	_spin = 0.0
	if not _splashed:
		_splash(global_position, Vector2.ZERO)
	pot_state = PotState.GROUND
	z_index = 0
	_pickup_lock = 0.4


## A thin trail of honey drops behind the flying pot.
func _drip(moved: float) -> void:
	_trail_distance += moved
	if _trail_distance < TRAIL_STEP or velocity.length() < 40.0:
		return
	_trail_distance = 0.0
	var blood := BloodSystem.find(self)
	if blood:
		var at := global_position + Vector2(randfn(0.0, 1.0), randfn(0.0, 1.0))
		blood.pool(at, randf_range(0.6, 1.2), 0.2)


func _query(from: Vector2, motion: Vector2, mask: int) -> PhysicsShapeQueryParameters2D:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _circle
	query.transform = Transform2D(0.0, from)
	query.motion = motion
	query.collision_mask = mask
	query.exclude = _done_with
	return query


# --- Enemies closing in ----------------------------------------------------

func _capture() -> bool:
	var enemies := _alive_enemies()
	if enemies.is_empty():
		return false
	var player := carrier
	set_raised(false)
	for enemy in enemies:
		if enemy.global_position.distance_to(player.global_position) < 120.0:
			enemy.jump_at(player.global_position)
	captured.emit()
	player.die("captured")
	return true


func _alive_enemies() -> Array[Enemy]:
	var list: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy.current_state != Enemy.State.DEAD:
			list.append(enemy)
	return list


## True if the enemy should hold fire and close in: the pot is raised and the enemy is within
## surround_radius of the player (a little further once it is already closing in).
## Enemy._physics_process asks this every frame.
func is_surrounding(enemy: Enemy) -> bool:
	if not is_raised or not is_instance_valid(carrier) or enemy.current_state == Enemy.State.DEAD:
		return false
	if not enemy.is_hunting():
		return false  # it doesn't know where he is
	var id := enemy.get_instance_id()
	var limit := surround_radius + (SURROUND_SLACK if _closing_in.has(id) else 0.0)
	if enemy.global_position.distance_to(carrier.global_position) <= limit:
		_closing_in[id] = true
		return true
	_closing_in.erase(id)
	return false


## Where an enemy closing in should head: toward the player, spreading out evenly around him
## with the others closing in, in the order they already stand, so their paths don't cross.
## If the level has an exit, one of them always comes from the exit side, blocking the escape.
func surround_point(enemy: Enemy) -> Vector2:
	var center := carrier.global_position if is_instance_valid(carrier) else global_position
	var enemies: Array[Enemy] = [enemy]
	for other in _alive_enemies():
		if other != enemy and is_surrounding(other):
			enemies.append(other)
	var count := enemies.size()
	var to_exit := _exit_dir(center)
	var start := to_exit.angle() if to_exit != Vector2.ZERO else (enemies[0].global_position - center).angle()
	# Counted round from the exit side, so the enemy nearest that side takes the exit spot.
	var around := func(e: Enemy) -> float:
		return fposmod((e.global_position - center).angle() - start + PI / count, TAU)
	enemies.sort_custom(func(a: Enemy, b: Enemy) -> bool: return around.call(a) < around.call(b))
	var index := enemies.find(enemy)
	var angle := start + TAU * index / count
	var offset := enemy.global_position - center
	var now := offset.angle()
	var step := now + clampf(angle_difference(now, angle), -0.7, 0.7)
	# Always a bit closer than it is now, so it keeps coming in while it moves round to its side.
	return center + Vector2.from_angle(step) * maxf(0.0, offset.length() - APPROACH_STEP)


## Direction from `from` toward the level's exit along the walkable way (ZERO without an exit).
## Worked out a few times a second, not every frame.
func _exit_dir(from: Vector2) -> Vector2:
	var frame := Engine.get_physics_frames()
	if frame - _exit_checked_at < 15:
		return _exit_direction
	_exit_checked_at = frame
	_exit_direction = Vector2.ZERO
	var level := get_tree().current_scene
	if level == null:
		return _exit_direction
	var exits := level.find_children("*", "LevelExit", true, false)
	if exits.is_empty():
		return _exit_direction
	var path := NavigationServer2D.map_get_path(get_world_2d().navigation_map, from,
		(exits[0] as Node2D).global_position, true)
	if path.size() >= 2:
		_exit_direction = path[0].direction_to(path[1])
	return _exit_direction


# --- Visuals ---------------------------------------------------------------

func _update_sprite(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	var carried := pot_state == PotState.CARRIED
	# While carried, the player's sprites draw the pot; its own sprite only flashes up when the
	# raised pot stops a bullet.
	sprite.visible = not carried or _flash_left > 0.0
	sprite.scale = _squash * (0.6 if carried else 1.0)
	if _crib:
		if pot_state != PotState.GROUND:
			_crib.queue_free()  # taken out of the crib: the crib tile stays, the rails go with the pot
			_crib = null
		else:
			sprite.scale *= IN_CRIB_SCALE
	if carried:
		var t := _flash_left / BLOCK_FLASH_TIME
		sprite.modulate = Color(1.0 + 3.0 * t, 1.0 + 3.0 * t, 1.0 + 3.0 * t, t)
	else:
		sprite.modulate = Color.WHITE


## The glow: a warm light on the pot, as bright as the honey left in it. It sputters when the
## raised pot stops a bullet and flares up when it's thrown and when it bursts.
func _make_glow() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_glow = PointLight2D.new()
	_glow.name = "Glow"
	_glow.texture = texture
	_glow.texture_scale = GLOW_REACH * 2.0 / 64.0
	_glow.color = HONEY_LIGHT
	_glow.shadow_enabled = true
	_glow.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_glow.height = 20.0
	add_child(_glow)
	blocked.connect(func() -> void: _glow_flicker = 0.3)
	thrown.connect(func() -> void: _glow_flare = maxf(_glow_flare, 0.5))
	splashed.connect(func(_at: Vector2, _killed: int) -> void: _glow_flare = 1.0)


func _update_glow(delta: float) -> void:
	_glow_flicker = maxf(0.0, _glow_flicker - delta)
	_glow_flare = maxf(0.0, _glow_flare - delta * 2.5)
	var honey := clampf(float(hp) / max_hp, 0.0, 1.0)
	var energy := lerpf(GLOW_EMPTY, GLOW_FULL, honey)
	if _glow_flicker > 0.0:
		energy *= randf_range(0.1, 1.2)
	energy += 1.6 * _glow_flare
	_glow.energy = energy
	# The light is a child: undo the pot's own scale so the reach stays the same.
	var reach := GLOW_REACH * (1.0 + 0.8 * _glow_flare)
	_glow.texture_scale = reach * 2.0 / 64.0 / maxf(0.1, absf(scale.x))
	# Against a wall (on his shoulder as he hugs one, or thrown into it) the pot can sit inside the
	# wall's shadow shape, and the wall would cut its light off in a straight line: the light stays
	# where it was last clear.
	if LightClear.blocked(get_tree(), global_position) and _glow_clear != Vector2.INF:
		_glow.global_position = _glow_clear
	else:
		_glow.position = Vector2.ZERO
		_glow_clear = global_position


## A quick squash and wobble back, harder for a harder hit (0..1).
func _squash_hit(strength: float) -> void:
	var s := clampf(strength, 0.1, 1.0) * 0.4
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash = Vector2(1.0 - s, 1.0 + s)
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "_squash", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	# The burst: a flash of honey and a ring that spreads to the edge of the splash.
	if _splash_left <= 0.0:
		return
	var t := 1.0 - _splash_left / SPLASH_RING_TIME
	var grow := 1.0 - (1.0 - t) * (1.0 - t)
	var center := to_local(_splash_at)
	var radius := splash_radius * (0.3 + 0.7 * grow)
	draw_circle(center, radius, Color(HONEY, 0.22 * (1.0 - t)))
	draw_arc(center, radius, 0.0, TAU, 48, Color(HONEY, 1.0 - t), 2.0)
