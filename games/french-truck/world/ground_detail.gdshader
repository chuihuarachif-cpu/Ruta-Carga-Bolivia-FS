shader_type spatial;
// Suelo generico (patios, cerros). Mezcla hierba y roca por pendiente, nieve por altura
// y rompe la repeticion con ruido macro de tres escalas.

uniform vec4 ground_color : source_color = vec4(0.33, 0.40, 0.23, 1.0);
uniform sampler2D surface_pattern : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool snow_caps = false;
varying vec3 terrain_position;
varying float slope;
varying float ridge_height;

void vertex() {
	terrain_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = 1.0 - normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
	ridge_height = VERTEX.y;
}

void fragment() {
	vec2 p = terrain_position.xz * mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84));
	float macro = texture(surface_pattern, p * 0.0041 + vec2(0.31, 0.12)).r;
	float broad = texture(surface_pattern, p * 0.016).r;
	float fine = texture(surface_pattern, p * 0.21 + vec2(0.29, 0.74)).r;
	float blades = texture(surface_pattern, p * 2.3 + vec2(0.52, 0.18)).r;
	float dist = length(VERTEX);
	float near_detail = 1.0 - smoothstep(32.0, 135.0, dist);
	float blade_detail = 1.0 - smoothstep(12.0, 55.0, dist);
	float gravel = smoothstep(0.08, 0.38, slope + (broad - 0.5) * 0.26);
	vec3 vegetation = ground_color.rgb * COLOR.rgb;
	vegetation = mix(vegetation * vec3(0.80, 0.86, 0.70), vegetation * vec3(1.12, 1.07, 0.88), smoothstep(0.30, 0.70, macro));
	vec3 stone = mix(vegetation, vec3(0.34, 0.30, 0.25), 0.48);
	vec3 terrain = mix(vegetation, stone, gravel);
	if (snow_caps) {
		float snow = smoothstep(0.30, 0.49, ridge_height + (broad - 0.5) * 0.40 - slope * 0.13);
		terrain = mix(terrain, vec3(0.77, 0.83, 0.86), snow);
	}
	float variation = (broad - 0.5) * 0.38 + (fine - 0.5) * near_detail * 0.28 + (blades - 0.5) * blade_detail * 0.30;
	ALBEDO = terrain * (1.0 + variation);
	ROUGHNESS = 0.96;
	SPECULAR = 0.10;
}
