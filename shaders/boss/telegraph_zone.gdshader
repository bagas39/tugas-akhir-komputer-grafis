// Boss attack telegraph (fill + rim). The silhouette of the damage polygon is never touched; only how it is filled changes
// per warning state so the three states read without relying on hue:
//   state 0 TRACK : sparse diagonal stripes drifting along the zone, dashed rim   ("still aiming")
//   state 1 LOCKED: static cross-hatch with a slow breathing pulse, solid rim    ("aim is fixed, move now")
//   state 2 ACTIVE: solid fill, solid rim, no pattern                            ("damage is happening")
// Patterns live in world XZ so they stay still while the fill grows. No fast flashing (slowest pulse >= 0.5 s period).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.7, 0.1, 0.5);
uniform int state = 0;
uniform bool rim = false;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float stripe(float coord, float duty) {
	return 1.0 - step(duty, fract(coord));
}

void fragment() {
	vec2 p = world_xz;
	float mask;
	if (rim) {
		// Checker cells make a dashed edge whatever the edge orientation.
		float dashed = abs(stripe(p.x * 1.4, 0.5) - stripe(p.y * 1.4, 0.5));
		mask = state == 0 ? mix(0.15, 1.0, dashed) : 1.0;
	} else if (state == 0) {
		mask = mix(0.3, 1.0, stripe((p.x + p.y) * 0.9 - TIME * 0.35, 0.4));
	} else if (state == 1) {
		float a = stripe((p.x + p.y) * 1.3, 0.4);
		float b = stripe((p.x - p.y) * 1.3, 0.4);
		float pulse = 0.9 + 0.1 * sin(TIME * 4.0);
		mask = mix(0.3, 1.0, max(a, b)) * pulse;
	} else {
		mask = 1.0;
	}
	ALBEDO = color.rgb;
	ALPHA = color.a * mask;
}
