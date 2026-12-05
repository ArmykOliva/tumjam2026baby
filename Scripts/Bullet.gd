class_name Bullet
extends Area2D

@export var speed: float = 1000.0
@export var lifetime: float = 2.0

var damage: int = 1
var direction: Vector2 = Vector2.RIGHT

var has_hit: bool = false


func _ready() -> void:
	add_to_group("bullets")  # recorded for the replay
	body_entered.connect(_on_body_entered)

	await get_tree().create_timer(lifetime).timeout
	queue_free()


func _physics_process(delta: float) -> void:
	var motion: Vector2 = direction * speed * delta

	# Sweep the whole path so a bullet cannot skip a thin wall between frames.
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + motion, collision_mask)
	query.hit_from_inside = true  # also catches a bullet that spawns inside a wall
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)

	if not hit.is_empty():
		global_position = hit.position
		_on_body_entered(hit.collider as Node2D)
		return

	global_position += motion


func _on_body_entered(body: Node2D) -> void:
	if has_hit:
		return
	has_hit = true
	apply_hit(self, body, global_position, direction, damage)
	queue_free()


static func apply_hit(source: Node, body: Node, position: Vector2, shot_direction: Vector2,
		amount: int) -> void:
	if body is PlayerController and not body.can_take_damage(amount):
		return
	var blood := BloodSystem.find(source)
	if blood:
		blood.hit(body, position, shot_direction, amount)
	GunFx.impact(source, position, shot_direction, body)
	if body.has_method("take_damage"):
		body.take_damage(amount)
