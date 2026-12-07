shader_type canvas_item;

uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float occupied = 0.0;

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 direction = b - a;
	return length(p - a - direction * clamp(dot(p - a, direction) / dot(direction, direction), 0.0, 1.0));
}

void fragment() {
	vec2 center = UV - vec2(0.5);
	float radius = length(center);
	float mask = 1.0 - smoothstep(0.478, 0.5, radius);
	float rim = smoothstep(0.463, 0.493, radius);
	vec2 refraction = center * (0.016 + 0.055 * rim);
	vec3 scene = textureLod(backdrop, SCREEN_UV + refraction, 1.55).rgb;
	vec3 glass = mix(scene, vec3(0.13, 0.17, 0.25), 0.22);
	glass = mix(glass, vec3(0.20, 0.36, 0.38), occupied * 0.28);
	float reflection = rim * mix(0.19, 0.57, clamp(0.5 - center.y * 0.75 - center.x * 0.35, 0.0, 1.0));
	glass = mix(glass, vec3(0.68, 0.75, 0.85), reflection);

	vec2 p = (UV - vec2(0.50, 0.60)) * mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866));
	float icon = min(segment_distance(p, vec2(-0.11, 0.0), vec2(0.065, 0.0)) - 0.043,
		segment_distance(p, vec2(0.075, 0.0), vec2(0.21, 0.0)) - 0.009);
	icon = min(icon, segment_distance(p, vec2(-0.178, -0.055), vec2(-0.178, 0.055)) - 0.009);
	icon = min(icon, segment_distance(p, vec2(-0.178, 0.0), vec2(-0.098, 0.0)) - 0.009);
	glass = mix(glass, vec3(0.77, 0.91, 0.88), occupied * (1.0 - smoothstep(-0.008, 0.008, icon)));
	COLOR = vec4(glass, mask);
}
