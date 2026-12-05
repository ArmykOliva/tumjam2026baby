// Draws a node in the hive look (its own texture) or the real look (real_tex),
// or a mix of both while the real world spreads out from a point.
// real_tex must have exactly the same layout and size as the node's own texture.
shader_type canvas_item;

uniform sampler2D real_tex : filter_nearest;
// 0 = hive everywhere, 1 = real everywhere. In between crossfades.
uniform float real_amount : hint_range(0.0, 1.0) = 0.0;
// The real world shows inside this circle (world pixels).
uniform vec2 reveal_origin = vec2(0.0);
uniform float reveal_radius = 0.0;
// Width of the ragged edge of the circle, and the size of its pixel blocks.
uniform float edge_width = 24.0;
uniform float edge_block = 2.0;

varying vec2 world_pos;
varying vec4 vertex_color;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vertex_color = COLOR;
}

void fragment() {
	vec4 hive = texture(TEXTURE, UV);
	vec4 real = texture(real_tex, UV);
	float inside = reveal_radius > 0.0
		? clamp((reveal_radius - distance(world_pos, reveal_origin)) / edge_width + 0.5, 0.0, 1.0)
		: 0.0;
	float in_circle = inside > 0.0 ? step(hash(floor(world_pos / edge_block)), inside) : 0.0;
	COLOR = mix(hive, real, max(in_circle, real_amount)) * vertex_color;
}
