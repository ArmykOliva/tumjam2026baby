class_name LightClear
## Walls and tall furniture cast shadows: their tiles' occluders (tileset.tres, the Walls and Props
## layers). A light whose centre is inside one of those is cut off along a straight line (the
## shadow covers it from the inside). Lights that move (the honeypot's glow) ask here and stay
## where it's clear.


## Whether this point (global) is inside a wall's or a prop's occluder in the current level.
static func blocked(tree: SceneTree, at: Vector2) -> bool:
	var scene := tree.current_scene if tree else null
	if scene == null:
		return false
	for layer_name in ["Walls", "Props"]:
		var layer := scene.get_node_or_null(layer_name) as TileMapLayer
		if layer == null:
			continue
		var local := layer.to_local(at)
		var cell := layer.local_to_map(local)
		var data := layer.get_cell_tile_data(cell)
		if data == null:
			continue
		var centre := layer.map_to_local(cell)
		for i in data.get_occluder_polygons_count(0):
			var occluder := data.get_occluder_polygon(0, i)
			if occluder and Geometry2D.is_point_in_polygon(local - centre, occluder.polygon):
				return true
	return false
