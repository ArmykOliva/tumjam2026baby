class_name PenguinEnemy
extends Chaser
## The penguin doctor: no gun, it slaps with a flipper (melee). Fragile: one shot or two strikes.
## Once it knows where he is it rushes him along the navigation mesh, zig-zagging while it sees him
## (harder to hit than to dodge), and once close (attack_range) winds up (a red flash and a lean
## back: the tell) and slaps. The slap is an animation (CharacterLook.play_attack); the blow lands
## on its hit frame, on whatever is in front by then, so the player can still step or dash out of
## the way while it winds up.

## What a slap hits: walls and breakables (layer 1, a wall in the way takes the hit) and the player
## (layer 2). Not the other enemies.
const SLAP_MASK := 1 | 2

@export var slap_damage: int = 1
## How far the slap reaches from the penguin's centre, in pixels.
@export var slap_reach: float = 22.0
@export var slap_arc_degrees: float = 110.0
## Rest after a slap before the next one, in seconds.
@export var slap_cooldown: float = 0.8
## How fast it turns to keep facing the player while it is close, in radians per second.
@export var slap_turn_speed: float = 10.0
## The tell before the slap: it flashes and leans back this long, then swings.
@export var windup_time: float = 0.22
## The zig-zag while it rushes him: how far it swerves (0..1 of its speed) and how fast.
@export var zigzag: float = 0.75
@export var zigzag_rate: float = 9.0

@onready var look: CharacterLook = $Look

var cooldown_left: float = 0.0
var windup_left: float = -1.0
var _zig: float = 0.0


func _ready() -> void:
	flank = false
	takes_cover = false
	super()
	_zig = randf() * TAU
	look.attack_hit.connect(_on_slap_landed)
	look.attack_finished.connect(func() -> void: cooldown_left = slap_cooldown)


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	super(delta)


## The rush: Enemy's chase, swerving side to side while it sees him and is still a few steps off.
func handle_chase(delta: float) -> void:
	super(delta)
	if current_state != State.CHASE or not sees_player or velocity.is_zero_approx():
		return
	if distance_to_player() < 30.0:
		return
	_zig += delta * zigzag_rate
	var ahead := velocity.normalized()
	var swerve := ahead + ahead.orthogonal() * sin(_zig) * zigzag
	velocity = swerve.normalized() * move_speed * 1.1


## Close to the player: stand, face him, wind up and slap. Back to the chase once he gets away.
func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	hold_still()
	turn_toward(player.global_position, delta, slap_turn_speed)
	if look.is_attacking():
		return  # mid-slap: it finishes the swing first
	if windup_left >= 0.0:
		windup_left -= delta
		if windup_left < 0.0:
			_end_windup()
			look.play_attack()
		return
	if distance_to_player() > attack_range * 1.25 or not sees_player:
		current_state = State.CHASE
		return
	if cooldown_left <= 0.0 and stagger_left <= 0.0:
		_start_windup()


## The tell: a red flash and a lean back before the swing.
func _start_windup() -> void:
	windup_left = windup_time
	Sfx.play("slap_windup", global_position)
	look.modulate = Color(2.2, 0.7, 0.6)
	look.kick(-3.0)
	var tween := look.create_tween()
	tween.tween_property(look, "modulate", Color(1.6, 0.9, 0.8), windup_time)


func _end_windup() -> void:
	windup_left = -1.0
	look.modulate = Color.WHITE


func start_search() -> void:
	_end_windup()
	super()


## The slap's hit frame: hits what is in front of it now, with blood like the player's punch.
func _on_slap_landed() -> void:
	if current_state == State.DEAD or not is_inside_tree():
		return
	var pot := Honeypot.find(get_tree())
	if pot and pot.is_raised:
		return  # the pot is up: everyone holds back (Enemy.handle_surround)
	var blood := BloodSystem.find(self)
	var direction := Vector2.from_angle(global_rotation)
	var targets := Melee.swing(get_world_2d(), global_position, global_rotation, slap_reach,
			deg_to_rad(slap_arc_degrees), SLAP_MASK, [get_rid()])
	# the flipper connects with a slap, or whooshes through the air
	Sfx.play("slap" if not targets.is_empty() else "swing", global_position)
	for target in targets:
		if blood and target is Node2D:
			blood.hit(target, (target as Node2D).global_position, direction, slap_damage)
		target.take_damage(slap_damage)
