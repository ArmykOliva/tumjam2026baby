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

	# The bullet moves ~17 px per frame and walls are only 6 px thick, so check the
	# whole path of this frame with a ray instead of only where the bullet lands.
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + motion, collision_mask)
	query.hit_from_inside = true  # also catches a bullet that spawns inside a wall
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	hit = WindowGlass.through(self, query, hit)  # glass shatters, the bullet flies on (objects/window_glass.gd)

	if not hit.is_empty():
		global_position = hit.position
		_on_body_entered(hit.collider as Node2D)
		return

	global_position += motion


func _on_body_entered(body: Node2D) -> void:
	if has_hit or WindowGlass.lets_through(self, body):  # glass: see objects/window_glass.gd
		return
	has_hit = true

	# Blood, hit flash, shake (only for things in the "bleeds" group, like the player and enemies).
	var blood := BloodSystem.find(self)
	if blood:
		blood.hit(body, global_position, direction, damage)

	# sparks and dust on walls and furniture (Scripts/gun_fx.gd)
	GunFx.impact(self, global_position, direction, body)

	if body.has_method("take_damage"):
		body.take_damage(damage)
	
	if body.has_method("set_impact_direction"):
		body.set_impact_direction(direction)

	queue_free()
