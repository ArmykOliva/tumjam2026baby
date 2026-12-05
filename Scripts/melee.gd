class_name Melee
extends RefCounted
## Close-range hits: the player's punch (and enemies, if they get one).


## Swings in front of `from` toward `angle` and returns every node with take_damage() the swing
## reaches. Rays fan out over the arc and each stops at the first thing it touches, so a wall in the way
## takes the hit instead of whoever stands behind it.
static func swing(world: World2D, from: Vector2, angle: float, reach: float, arc: float,
		mask: int, exclude: Array[RID]) -> Array[Node]:
	const RAYS := 7
	var space := world.direct_space_state
	var hit: Array[Node] = []
	for i in RAYS:
		var ray_angle := angle + lerpf(-arc / 2.0, arc / 2.0, float(i) / (RAYS - 1))
		var to := from + Vector2.from_angle(ray_angle) * reach
		var result := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, mask, exclude))
		if result.is_empty():
			continue
		var body := result.collider as Node
		if body and body.has_method("take_damage") and not hit.has(body):
			hit.append(body)
	return hit


## Shoves a body `push` px over `time` seconds (easing out), stopping at walls. For a blow's
## knockback; the body's own movement goes on as usual meanwhile.
static func knock_back(body: CharacterBody2D, push: Vector2, time: float = 0.09) -> void:
	if body == null or not body.is_inside_tree() or body.is_queued_for_deletion():
		return
	var done := [0.0]  # how much of the push is done (0..1)
	var step := func(f: float) -> void:
		if not is_instance_valid(body) or not body.is_inside_tree():
			return
		body.move_and_collide(push * (f - done[0]))
		done[0] = f
	body.create_tween().tween_method(step, 0.0, 1.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
