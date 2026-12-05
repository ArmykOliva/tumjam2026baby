class_name PlayerController
extends CharacterBody2D

@export var move_speed: float = 300.0

@onready var pistol: Pistol = $Pistol
## The look (Look: body, legs, dead body) and its drawn body; the placeholder sprite without one.
@onready var look: CharacterLook = get_node_or_null("Look") as CharacterLook
@onready var sprite: Sprite2D = (look.body if look else $Sprite2D) as Sprite2D
@onready var body_shape: CollisionShape2D = $CollisionShape2D

@export var max_health: int = 5

## What a punch can hit: walls and breakables (layer 1) and enemies (Enemy.tscn uses value 4,
## the enemies layer is 8).
const MELEE_MASK := 1 | 4 | 8
## Where enemies can touch the player: enemy bodies (layer 3, shared with low furniture) and the
## Shield Chaser's shield (layer 4). is_touching_enemy() sorts out the furniture.
const TOUCH_MASK := 4 | 8

@export_group("Dash")
@export var dash_speed_multiplier: float = 3.0
@export var dash_time: float = 0.25
@export var dash_invulnerable_time: float = 0.3
@export var dash_cooldown: float = 5.0

@export_group("Melee")
@export var melee_damage: int = 1
## How far the punch reaches from the player's centre, in pixels.
@export var melee_reach: float = 28.0
@export var melee_arc_degrees: float = 100.0
@export var melee_cooldown: float = 0.35

@export_group("Sprites")
## Before the pot is picked up.
@export var body_plain: Texture2D
## Carrying the pot on the shoulder, gun in hand.
@export var body_gun: Texture2D
## Two frames: the pot on the shoulder with the gun put away (reloading), the pot held up.
@export var body_pot: Texture2D

@export_group("Camera")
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
var carried_pot: Honeypot = null

var dash_left: float = 0.0
var dash_cooldown_left: float = 0.0
var invulnerable_left: float = 0.0
var dash_direction: Vector2 = Vector2.RIGHT
var melee_cooldown_left: float = 0.0
var _trail_wait: float = 0.0

func _ready() -> void:
	health = max_health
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

	dash_cooldown_left = maxf(0.0, dash_cooldown_left - delta)
	invulnerable_left = maxf(0.0, invulnerable_left - delta)
	melee_cooldown_left = maxf(0.0, melee_cooldown_left - delta)

	handle_dash(delta)
	if is_dashing():
		velocity = dash_direction * move_speed * dash_speed_multiplier
	else:
		handle_movement()
	handle_rotation()
	update_camera_tilt(delta)
	move_and_slide()
	handle_door_collisions(velocity, delta)
	handle_pot()
	handle_attack()
	update_sprites(delta)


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

	if dash_left > 0.0:
		dash_left -= delta
		_trail_wait -= delta
		if _trail_wait <= 0.0:
			_trail_wait = 0.03
			_spawn_trail_ghost()

	# See-through while invulnerable.
	sprite.self_modulate.a = 0.5 if invulnerable_left > 0.0 else 1.0
	if look and look.legs:
		look.legs.self_modulate.a = sprite.self_modulate.a


func is_dashing() -> bool:
	return dash_left > 0.0


## Faces the cursor. The gun is held in the right hand, beside the centre, so the player turns a
## little further for the barrel (not his centre) to point at the cursor.
func handle_rotation() -> void:
	var to_mouse := get_global_mouse_position() - global_position
	var angle := to_mouse.angle()
	var barrel := (pistol.muzzle.global_position - global_position).rotated(-global_rotation).y
	if to_mouse.length() > absf(barrel) + 1.0:
		angle -= asin(barrel / to_mouse.length())
	rotation = angle


## Picks the body pose for what he holds.
func update_sprites(_delta: float) -> void:
	if carried_pot == null:
		_show_body(body_plain)
	elif is_pot_raised():
		_show_body(body_pot, 2, 1)
	elif pistol.is_reloading:
		_show_body(body_pot, 2, 0)
	else:
		_show_body(body_gun)

	# the legs walk on their own (CharacterLook)


func _show_body(texture: Texture2D, frames: int = 1, frame: int = 0) -> void:
	if texture == null:
		return
	if look:
		look.show_body(texture, frames, frame)  # with its normal map
		return
	sprite.frame = 0  # first, so the frame is never out of range while hframes changes
	sprite.texture = texture
	sprite.hframes = frames
	sprite.frame = frame


## Hold RMB (or Shift on a touchpad) to raise the pot. While it is raised the gun is put away.
func handle_pot() -> void:
	if carried_pot:
		carried_pot.set_raised(Input.is_action_pressed("RaisePot"))
	pistol.visible = not is_pot_raised()


func is_pot_raised() -> bool:
	return carried_pot != null and carried_pot.is_raised


func handle_attack() -> void:
	if Input.is_action_just_pressed("Shoot"):
		if is_pot_raised():
			carried_pot.throw_to(get_global_mouse_position())
		else:
			pistol.shoot()

	# The raised pot takes both hands.
	if is_pot_raised():
		return

	if Input.is_action_just_pressed("Reload"):
		pistol.reload()

	if Input.is_action_just_pressed("Melee") and melee_cooldown_left <= 0.0:
		punch()


## E: hits whatever is right in front of the player. A wall in the way takes the hit.
func punch() -> void:
	melee_cooldown_left = melee_cooldown
	var arc := deg_to_rad(melee_arc_degrees)
	var level := get_tree().current_scene if get_tree().current_scene else get_parent()
	SwingEffect.spawn(level, global_position, rotation, melee_reach, arc, Color(1, 1, 1, 0.8), 0.12)
	var blood := BloodSystem.find(self)
	for target in Melee.swing(get_world_2d(), global_position, rotation, melee_reach, arc,
			MELEE_MASK, [get_rid()]):
		if blood and target is Node2D:
			blood.hit(target, (target as Node2D).global_position, Vector2.from_angle(rotation), melee_damage)
		target.take_damage(melee_damage)


func take_damage(damage: int) -> void:
	if is_dead or invulnerable_left > 0.0:
		return

	health -= damage

	if health <= 0:
		die()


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


## Medkits call this.
func heal(amount: int) -> void:
	if is_dead:
		return
	health = mini(max_health, health + amount)


## `reason` is "shot", or "captured" when the enemies caught him holding the pot up.
func die(reason: String = "shot") -> void:
	is_dead = true
	velocity = Vector2.ZERO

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

	if camera:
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
