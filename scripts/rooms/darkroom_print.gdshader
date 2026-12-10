shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D print_texture : source_color, filter_linear_mipmap;
uniform float developed : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 paper = texture(print_texture, UV).rgb * vec3(0.72, 0.62, 0.55);
	float head = 1.0 - smoothstep(0.84, 1.12, length((UV - vec2(0.531, 0.408)) * vec2(38.0, 32.0)));
	float shoulders = 1.0 - smoothstep(0.86, 1.08, length((UV - vec2(0.536, 0.505)) * vec2(18.5, 15.0)));
	float coat = step(0.52, UV.y) * (1.0 - smoothstep(0.032, 0.041, abs(UV.x - 0.535)));
	coat *= 1.0 - smoothstep(0.65, 0.71, UV.y);
	float figure = max(head, max(shoulders, coat));
	ALBEDO = mix(paper, paper * vec3(0.13, 0.11, 0.10), figure * developed);
}
