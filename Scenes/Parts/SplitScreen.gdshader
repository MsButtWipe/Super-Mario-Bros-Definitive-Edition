shader_type canvas_item;
// Two pictures of the level, with a line between them.

uniform sampler2D first : filter_nearest;
uniform sampler2D second : filter_nearest;
uniform vec2 size = vec2(256.0, 240.0);
uniform vec2 point;
uniform vec2 way = vec2(1.0, 0.0);
uniform float line = 1.0;

void fragment() {
	float side = dot(UV * size - point, way);
	COLOR = side < 0.0 ? texture(first, UV) : texture(second, UV);
	COLOR.rgb *= step(line, abs(side));
	COLOR.a = 1.0;
}
