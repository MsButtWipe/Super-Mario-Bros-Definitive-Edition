shader_type canvas_item;
// Enemies that another player sent: without colour, and a bit bluish.

void fragment() {
	vec4 colour = texture(TEXTURE, UV);
	float light = dot(colour.rgb, vec3(0.35, 0.5, 0.15));
	COLOR = vec4(mix(vec3(0.16, 0.18, 0.26), vec3(0.93, 0.95, 1.0), light), colour.a * COLOR.a);
}
