// Two worlds in one shader.
// Real world: the art exactly as drawn, in full colour.
// Delusion: Superhot style. Every category (floor, walls, enemies, blood...) has its own material
// with one flat colour: the art's brightness picks a shade between delusion_dark and delusion_light.
// Colour can also spread back out from a point (reveal) or flash in for a moment (glitch).
shader_type canvas_item;

// This category's colour in the delusion.
uniform vec3 delusion_light : source_color = vec3(0.85);
uniform vec3 delusion_dark : source_color = vec3(0.45);
// Optional different drawing for the delusion (same layout as the node's texture), for things
// whose shape changes there: disguised props, animals instead of guards, the honeypot.
uniform bool use_delusion_tex = false;
uniform sampler2D delusion_tex : filter_nearest;

// 0 = delusion everywhere, 1 = real world everywhere. In between crossfades.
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
	vec4 real = texture(TEXTURE, UV) * vertex_color;
	vec4 source = use_delusion_tex ? texture(delusion_tex, UV) * vertex_color : real;
	float lum = clamp(dot(source.rgb, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
	vec4 delusion = vec4(mix(delusion_dark, delusion_light, lum), source.a);

	float inside = reveal_radius > 0.0
		? clamp((reveal_radius - distance(world_pos, reveal_origin)) / edge_width + 0.5, 0.0, 1.0)
		: 0.0;
	float in_circle = inside > 0.0 ? step(hash(floor(world_pos / edge_block)), inside) : 0.0;
	COLOR = mix(delusion, real, max(in_circle, real_amount));
}
