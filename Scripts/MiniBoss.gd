class_name MiniBoss
extends Chaser
## A miniboss, alone in its own room: the helmeted pig with an SMG (Scenes/PigBoss.tscn) and the
## helmeted bear with a pump shotgun (Scenes/BearBoss.tscn).
##   - Tough: lots of health, hardly staggers, the thrown pot takes a big chunk instead of killing.
##   - Its name and health sit at the top of the screen once the fight is on (ui/boss_bar.gd).
##   - Fights in bursts: fires `burst` shots, then pauses, moving all the while (the pig keeps its
##     distance and circles, the bear walks in).
##   - Half-way down its helmet flies off (its own sprite, so it can) and it gets angrier: faster,
##     shorter pauses.
##   - Dies dropping its gun with `drop_mags` magazines (WeaponPickup.mags): the way to get it.

signal health_changed(health: int, max_health: int)
signal helmet_lost
signal defeated

@export var boss_name: String = "SERGEANT"
@export_enum("smg", "shotgun") var drop_weapon: String = "smg"
@export var drop_mags: int = 2

@export_group("Fight")
## Shots in one burst (random between x and y), then a pause (seconds, random between x and y).
@export var burst: Vector2i = Vector2i(6, 9)
@export var burst_pause: Vector2 = Vector2(0.7, 1.1)
## The pig stays between these distances from the player and circles; 0 = walks in like the bear.
@export var keep_range: Vector2 = Vector2(90.0, 170.0)
## The bear walks in until this close.
@export var close_range: float = 0.0
## How much of his whole health a thrown pot takes (once a throw, its splash included).
@export var pot_share: float = 0.5
## After the helmet's off: speed and fire rate times this, pauses times 1 / this.
@export var enraged: float = 1.35

@export_group("Helmet")
@export var helmet_texture: Texture2D
@export var helmet_normal: Texture2D
## Where the helmet sits on the body drawing (px from the drawing's centre).
@export var helmet_at: Vector2 = Vector2(-1, 0)

var helmet_on: bool = true
var _helmet: Sprite2D
var _shots_left: int = 0
var _pause_left: float = 0.0
var _circle_dir: float = 1.0
var _circle_flip: float = 1.5


func _ready() -> void:
	flank = false
	takes_cover = false
	super()
	add_to_group("bosses")
	_shots_left = randi_range(burst.x, burst.y)
	_make_helmet()


func _make_helmet() -> void:
	if helmet_texture == null:
		return
	var look := get_node_or_null("Look") as CharacterLook
	var holder: Node2D = look.body if look and look.body else get_node_or_null("Sprite2D") as Node2D
	if holder == null:
		return
	var lit := CanvasTexture.new()
	lit.diffuse_texture = helmet_texture
	lit.normal_texture = helmet_normal
	_helmet = Sprite2D.new()
	_helmet.name = "Helmet"
	_helmet.texture = lit
	_helmet.position = helmet_at
	holder.add_child(_helmet)


func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	var distance := distance_to_player()
	if distance > attack_range or not sees_player:
		current_state = State.CHASE
		return
	_move(distance, delta)
	var aimed := turn_toward(player.global_position, delta)
	if _pause_left > 0.0:
		_pause_left -= delta
		return
	if try_shoot(aimed):
		_shots_left -= 1
		if _shots_left <= 0:
			_shots_left = randi_range(burst.x, burst.y)
			_pause_left = randf_range(burst_pause.x, burst_pause.y) / (1.0 if helmet_on else enraged)


func _move(distance: float, delta: float) -> void:
	if close_range > 0.0:  # the bear: straight at him
		if distance > close_range:
			walk_to(player.global_position, delta)
		else:
			hold_still()
		return
	# the pig: back off when he's close, come closer when he's far, circle him in between
	var away := player.global_position.direction_to(global_position)
	if distance < keep_range.x:
		walk_to(global_position + away * 48.0, delta)
	elif distance > keep_range.y:
		walk_to(player.global_position, delta)
	else:
		_circle_flip -= delta
		if _circle_flip <= 0.0:
			_circle_flip = randf_range(1.2, 2.4)
			_circle_dir = -_circle_dir
		walk_to(global_position + away.orthogonal() * _circle_dir * 40.0, delta)


## Shots hurt as usual; the thrown pot (Honeypot: once a throw, its splash included) takes
## pot_share of his whole health instead of killing him: two throws and he's down.
func take_damage(damage: int) -> void:
	if current_state == State.DEAD:
		return
	if damage >= 100:
		health -= ceili(max_health * pot_share)
		_hurt()
	else:
		super(damage)
	_after_hit()


func take_strike(damage: int) -> void:
	if current_state == State.DEAD:
		return
	super(damage)
	_after_hit()


func _after_hit() -> void:
	health_changed.emit(maxi(health, 0), max_health)
	if helmet_on and health > 0 and health <= max_health * 0.5:
		_lose_helmet()


## Half-way down: the helmet flies off along the hit, spinning, and lands on the floor. It gets
## angrier.
func _lose_helmet() -> void:
	helmet_on = false
	move_speed *= enraged
	pistol.fire_cooldown /= enraged
	helmet_lost.emit()
	Sfx.play("shield_clang", global_position)
	var blood := BloodSystem.find(self)
	if blood:
		blood.shake(3.5)
		blood.hit_stop(0.06)
	if _helmet == null or not is_instance_valid(_helmet):
		return
	var level := get_tree().current_scene
	var start := _helmet.global_position
	var spin := _helmet.global_rotation
	var helmet := _helmet
	_helmet = null
	helmet.get_parent().remove_child(helmet)
	level.add_child(helmet)
	helmet.global_position = start
	helmet.global_rotation = spin
	helmet.scale = Vector2.ONE
	helmet.z_index = 3
	var sparks := GunFx.Sparks.new()
	sparks.setup(_hit_direction(), false)
	sparks.z_index = 20
	sparks.material = GunFx.glow()
	level.add_child(sparks)
	sparks.global_position = start
	var direction := _hit_direction().rotated(randf_range(-0.7, 0.7))
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT.rotated(randf() * TAU)
	var land := start + direction * randf_range(26.0, 36.0)
	var fly := helmet.create_tween().set_parallel()
	fly.tween_property(helmet, "global_position", land, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fly.tween_property(helmet, "global_rotation", spin + TAU * 1.5 * signf(randf() - 0.5), 0.42).set_ease(Tween.EASE_OUT)
	fly.tween_property(helmet, "scale", Vector2.ONE * 1.5, 0.18).set_ease(Tween.EASE_OUT)
	fly.chain().tween_property(helmet, "scale", Vector2.ONE, 0.24).set_ease(Tween.EASE_IN)
	fly.chain().tween_callback(func() -> void:
		Sfx.play("obj_hit_metal", land)
		helmet.z_index = 0)


func die() -> void:
	if current_state == State.DEAD:
		return
	var at := global_position
	super()
	defeated.emit()
	health_changed.emit(0, max_health)
	if _helmet and is_instance_valid(_helmet):
		_helmet.visible = false
	_drop_gun.call_deferred(at)


## Its gun lands where it fell, with drop_mags magazines (WeaponPickup.mags).
func _drop_gun(at: Vector2) -> void:
	var level := get_tree().current_scene
	if level == null:
		return
	var pickup := WeaponPickup.drop(level, drop_weapon, drop_mags, at)
	if pickup:
		Story.boss_down(drop_weapon)
