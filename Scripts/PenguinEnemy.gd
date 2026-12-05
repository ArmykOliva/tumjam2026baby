class_name PenguinEnemy
extends Chaser
## The penguin doctor: no gun, it slaps with a flipper (melee). Builds on Daniel's Enemy through
## Chaser: peaceful until the fight starts, then it runs at the player along the navigation mesh
## (faster than the gunmen) and, once close (attack_range), slaps him. The slap is an animation
## (CharacterLook.play_attack); the blow lands on its hit frame, on whatever is in front by then,
## so the player can still step or dash out of the way while it winds up.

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

@onready var look: CharacterLook = $Look

var cooldown_left: float = 0.0


func _ready() -> void:
	super()
	look.attack_hit.connect(_on_slap_landed)
	look.attack_finished.connect(func() -> void: cooldown_left = slap_cooldown)


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	super(delta)


## Close to the player: stand, face him and slap. Back to the chase once he gets away.
func handle_attack() -> void:
	var delta := get_physics_process_delta_time()
	hold_still()
	turn_toward(player.global_position, delta, slap_turn_speed)
	if look.is_attacking():
		return  # mid-slap: it finishes the swing first
	if distance_to_player() > attack_range * 1.25 or not sees_player:
		current_state = State.CHASE
		return
	if cooldown_left <= 0.0:
		look.play_attack()


## The slap's hit frame: hits what is in front of it now, with blood like the player's punch.
func _on_slap_landed() -> void:
	if current_state == State.DEAD or not is_inside_tree():
		return
	var pot := Honeypot.find(get_tree())
	if pot and pot.is_raised:
		return  # the pot is up: everyone holds back (Enemy.handle_surround)
	var blood := BloodSystem.find(self)
	var direction := Vector2.from_angle(global_rotation)
	for target in Melee.swing(get_world_2d(), global_position, global_rotation, slap_reach,
			deg_to_rad(slap_arc_degrees), SLAP_MASK, [get_rid()]):
		if blood and target is Node2D:
			blood.hit(target, (target as Node2D).global_position, direction, slap_damage)
		target.take_damage(slap_damage)
