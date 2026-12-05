class_name PlayerController
extends CharacterBody2D

signal hp_changed(hp: int, max_hp: int)
signal died

@export var move_speed: float = 300.0
@export var max_hp: int = 3
## After a hit the player can't be hit again for this long (Damage Recovery in the design doc).
@export var damage_recovery: float = 0.4
## Seconds between dying and the restart.
@export var restart_delay: float = 1.5

@onready var pistol: Pistol = $Pistol
@onready var sprite: Sprite2D = $Sprite2D

var hp: int
var is_dead: bool = false
## "shot" or "captured" once the player is dead.
var death_reason: String = ""
## The honeypot while the player carries it, otherwise null. Set by the Honeypot.
var carried_pot: Honeypot = null
var recovery_left: float = 0.0
var _flash_tween: Tween


func _ready() -> void:
	hp = max_hp
	add_to_group("player")
	pistol.shot_fired.connect(_on_pistol_shot_fired)


func _physics_process(delta: float) -> void:
	recovery_left = maxf(0.0, recovery_left - delta)
	handle_movement()
	handle_rotation()
	move_and_slide()
	handle_pot()
	handle_attack()


func handle_movement() -> void:
	var direction: Vector2 = Input.get_vector(
		"MoveLeft",
		"MoveRight",
		"MoveUp",
        "MoveDown"
	)

	velocity = direction * move_speed


func handle_rotation() -> void:
	look_at(get_global_mouse_position())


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

	if Input.is_action_just_pressed("Reload") and not is_pot_raised():
		pistol.reload()


## Called by bullets (and later melee) that hit the player.
func take_damage(amount: int) -> void:
	if is_dead or recovery_left > 0.0:
		return

	hp = maxi(0, hp - amount)
	recovery_left = damage_recovery
	hp_changed.emit(hp, max_hp)
	_flash(Color(1.0, 0.3, 0.3))

	if hp == 0:
		die("shot")


## Called by the medkit.
func heal(amount: int) -> void:
	if is_dead:
		return

	hp = mini(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)
	_flash(Color(0.4, 1.0, 0.4))


func die(reason: String = "shot") -> void:
	if is_dead:
		return
	is_dead = true
	death_reason = reason
	velocity = Vector2.ZERO
	set_physics_process(false)
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = Color(0.35, 0.35, 0.35)
	died.emit()
	# No checkpoints yet, so restart the whole level.
	get_tree().create_timer(restart_delay).timeout.connect(get_tree().reload_current_scene)


## The first shot turns every Chaser hostile and starts the alarm (design doc, Basic run).
func _on_pistol_shot_fired() -> void:
	get_tree().call_group("chasers", "alert")
	get_tree().call_group("alarm", "set_on", true)


func _flash(color: Color) -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	sprite.modulate = color
	_flash_tween = create_tween()
	_flash_tween.tween_property(sprite, "modulate", Color.WHITE, 0.25)
