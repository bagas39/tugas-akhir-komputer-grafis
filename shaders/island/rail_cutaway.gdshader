shader_type spatial;
render_mode cull_back;
// Retaining walls of Pulau 3: stone that dithers away along the camera -> player sightline (visual only, colliders untouched).

uniform vec4 albedo : source_color = vec4(0.29, 0.3, 0.33, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.95;
uniform vec3 player_pos = vec3(0.0);
uniform float cut_radius = 3.2;
uniform float cut_fade = 2.2;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 target = player_pos + vec3(0.0, 1.0, 0.0);
	vec3 ab = target - cam;
	float t = clamp(dot(world_pos - cam, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	float d = length(world_pos - (cam + ab * t));
	float keep = smoothstep(cut_radius, cut_radius + cut_fade, d);
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (t < 1.0 && keep < dither) {
		discard;
	}
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
}
