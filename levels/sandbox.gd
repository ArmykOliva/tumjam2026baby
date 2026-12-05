extends Node2D
## Test room: the player, one Chaser of each type and an exit in the bottom-right corner. Bakes the navigation mesh at start from
## the blocks under NavigationRegion2D, so you can move blocks around without re-baking by hand.
## Enter restarts the room.

## The walkable area inside the outer walls.
@export var room: Rect2 = Rect2(16, 16, 608, 352)

@onready var nav_region: NavigationRegion2D = $NavigationRegion2D


func _ready() -> void:
	var polygon := NavigationPolygon.new()
	polygon.agent_radius = 11.0
	polygon.parsed_geometry_type = NavigationPolygon.PARSED_GEOMETRY_STATIC_COLLIDERS
	polygon.parsed_collision_mask = 1
	polygon.add_outline(PackedVector2Array([
		room.position,
		Vector2(room.end.x, room.position.y),
		room.end,
		Vector2(room.position.x, room.end.y),
	]))
	nav_region.navigation_polygon = polygon
	nav_region.bake_navigation_polygon(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		get_tree().reload_current_scene()
