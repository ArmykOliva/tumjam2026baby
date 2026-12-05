class_name Melee
extends RefCounted
## Close-range hits, shared by the player's punch and the Chasers.


## Swings in front of `from` toward `angle` and returns every node with take_damage() the swing
## reaches. Rays fan out over the arc and each stops at the first thing it touches, so a wall or
## a Shield Chaser's shield in the way takes the hit instead of whoever stands behind it.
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
