shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float opacity = 0.30;

void fragment() {
	vec2 offset = abs(UV * 2.0 - 1.0);
	vec2 edge = max(offset - vec2(0.40, 0.66), vec2(0.0));
	float coverage = 1.0 - smoothstep(0.0, 0.42, length(edge));
	ALBEDO = vec3(0.05, 0.08, 0.08);
	ALPHA = coverage * coverage * opacity;
}
