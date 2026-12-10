shader_type canvas_item;

uniform float shrink_amt = 0.0;
uniform float red_amt = 0.0;
uniform float elapsed = 0.0;
uniform int style = 0;

float noise_cell(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float close = shrink_amt;
	float fade = 1.0 - close;
	float edge = smoothstep(0.25, 1.35, r);
	float distance_to_center = r;
	float detail = 0.0;
	vec3 ink = vec3(0.27, 0.035, 0.028);

	if (style == 1 || style == 2) {
		// The rush leaves long streaks that converge toward the center.
		float angle = atan(p.y, p.x + 0.00001);
		float streak = noise_cell(vec2(floor(angle * 35.0), 0.0));
		float sweep = fract(r * 1.9 - elapsed * 2.1 + streak);
		detail = smoothstep(0.73, 1.0, streak) * smoothstep(0.2, 1.25, r) * pow(sweep, 3.0);
		distance_to_center = length(p * vec2(0.65, 1.32));
		ink = style == 1 ? vec3(0.84, 0.065, 0.025) : vec3(0.20, 0.78, 0.91);
	} else if (style == 3) {
		// Black cross-strokes swallow the scene like the entity's scribble.
		float a = abs(sin(72.0 * (p.y + 0.68 * p.x) + 2.7 * sin(p.x * 17.0)));
		float b = abs(sin(59.0 * (p.y - 0.82 * p.x) + 2.2 * sin(p.y * 19.0)));
		detail = max(smoothstep(0.91, 1.0, a), smoothstep(0.92, 1.0, b)) * smoothstep(0.1, 1.0, r);
		distance_to_center += detail * 0.45;
		ink = vec3(0.035, 0.035, 0.029);
	} else if (style == 4) {
		// Motion cuts off as the picture collapses into a narrow horizontal slit.
		distance_to_center = max(abs(p.y) * 1.65, abs(p.x) * 0.65);
		detail = exp(-abs(p.y) * 36.0) * smoothstep(0.0, 0.35, close);
		ink = vec3(0.72, 0.07, 0.045);
	} else if (style == 5) {
		// Light leaks through a set of locker vents while the edges close.
		distance_to_center = max(abs(p.x) * 1.4, abs(p.y) * 0.52);
		detail = smoothstep(0.64, 0.90, cos((p.y + 0.1) * 29.0)) * (1.0 - smoothstep(0.16, 0.64, abs(p.x)));
		ink = vec3(0.35, 0.42, 0.36);
	} else if (style == 6) {
		// The mimic leaves a second, slightly displaced outline.
		float left = length(p + vec2(0.13, 0.015));
		float right = length(p - vec2(0.13, 0.015));
		float contour = mix(0.93, 0.22, close);
		detail = exp(-abs(left - contour) * 36.0) + exp(-abs(right - contour) * 36.0);
		distance_to_center = max(left, right) + 0.028 * sin(p.y * 20.0);
		ink = mix(vec3(0.53, 0.59, 0.47), vec3(0.40, 0.28, 0.56), smoothstep(-0.2, 0.2, p.x));
	} else if (style == 7) {
		distance_to_center += noise_cell(floor(UV * vec2(52.0, 30.0))) * 0.16;
		detail = 0.55 * edge;
		ink = vec3(0.006, 0.008, 0.015);
		close = max(close, min(elapsed * 0.29, 0.37));
	} else if (style == 8) {
		// A single warm pressure ring, then drifting fragments.
		float ring = mix(0.11, 1.83, min(elapsed * 1.65, 1.0));
		float fragments = noise_cell(floor((p + vec2(0.0, -elapsed * 0.17)) * 55.0));
		detail = exp(-abs(r - ring) * 14.0) * 0.8 + smoothstep(0.975, 1.0, fragments) * edge;
		ink = vec3(0.87, 0.47, 0.16);
	}

	float boundary = mix(1.45, -0.14, pow(close, 0.72));
	float shadow = smoothstep(boundary - 0.12, boundary + 0.07, distance_to_center) * smoothstep(0.0, 0.22, close);
	float wash = red_amt * (0.05 + edge * 0.34);
	float accent = min(detail * fade * 0.74, 0.78);
	float opacity = max(shadow, max(wash, accent));
	COLOR = vec4(ink * (1.0 - shadow), opacity);
}
