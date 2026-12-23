shader_type canvas_item;
// Changes the finished picture of the level: turning it around, other colours, and darkness around the player.

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform bool mirrored = false;
uniform bool upside_down = false;
uniform int colours = 0;
uniform int effect = 0;
uniform int dark = 0;
uniform vec2 size = vec2(256.0, 240.0);
// The middle of each player's light, in pixels.
uniform vec2 lights[4];
uniform int light_count = 1;

void fragment() {
	vec2 place = UV;
	if (effect == 1) {
		place.x += sin(UV.y * 25.0 + TIME * 3.0) * 4.0 / size.x;
		place.y += sin(UV.x * 20.0 + TIME * 2.0) * 3.0 / size.y;
	} else if (effect == 2) {
		place = (floor(UV * size / 4.0) * 4.0 + 2.0) / size;
	}
	if (mirrored) {
		place.x = 1.0 - place.x;
	}
	if (upside_down) {
		place.y = 1.0 - place.y;
	}
	place = clamp(place, vec2(0.0), vec2(1.0));
	vec3 colour = textureLod(screen, place, 0.0).rgb;
	float grey = dot(colour, vec3(0.299, 0.587, 0.114));
	if (colours == 1) {
		colour = vec3(grey);
	} else if (colours == 2) {
		// Four shades of green.
		float shade = floor(clamp(grey, 0.0, 0.999) * 4.0) / 3.0;
		colour = mix(vec3(0.06, 0.22, 0.06), vec3(0.61, 0.74, 0.06), shade);
	} else if (colours == 3) {
		colour = vec3(grey) * vec3(1.07, 0.86, 0.62);
	} else if (colours == 4) {
		colour = vec3(1.0) - colour;
	}
	if (effect == 3) {
		colour *= mod(floor(UV.y * size.y), 2.0) < 1.0 ? 1.0 : 0.7;
	}
	if (dark > 0) {
		float radius = dark == 1 ? 88.0 : 48.0;
		float far = 100000.0;
		for (int i = 0; i < light_count; i++) {
			far = min(far, distance(floor(place * size), lights[i]));
		}
		colour *= far < radius ? 1.0 : (far < radius + 10.0 ? 0.4 : 0.0);
	}
	COLOR = vec4(colour, 1.0);
}
