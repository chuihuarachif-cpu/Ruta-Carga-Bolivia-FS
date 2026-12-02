shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Agua turquesa: profundidad por distancia lateral a la orilla (UV.x = lateral con
// signo respecto a la carretera), bolsas profundas por ruido, orilla clara con espuma
// suave, ondas a dos escalas y reflejo fresnel del cielo.

uniform vec4 water_color : source_color = vec4(0.10, 0.62, 0.60, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.24, 0.32, 1.0);
uniform vec3 sky_color : source_color = vec3(0.52, 0.74, 0.92);
uniform vec3 shallow_color : source_color = vec3(0.46, 0.86, 0.72);
uniform float fresnel_cap = 0.62;
uniform float foam_amount = 1.0;
uniform float specular_amount = 0.7;
uniform float roughness_base = 0.12;
uniform sampler2D surface_pattern : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float flow_speed = 1.0;
varying vec3 world;
varying float shore_distance;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shore_distance = max(abs(UV.x) - 7.0, 0.0);
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME * flow_speed;
	float dist = length(VERTEX);
	vec2 slow = texture(surface_pattern, p * vec2(0.021, 0.034) + vec2(t * 0.006, t * 0.012)).rg;
	// Ondas a dos escalas: marejada ancha y rizado fino que se apaga con la distancia.
	float swell = texture(surface_pattern, p * vec2(0.062, 0.048) + vec2(t * 0.010, -t * 0.007)).r;
	float ripple_a = texture(surface_pattern, p * vec2(0.19, 0.27) + vec2(0.23 - t * 0.021, t * 0.017)).r;
	float ripple_b = texture(surface_pattern, p * vec2(0.37, 0.31) + vec2(t * 0.019, 0.61 + t * 0.026)).r;
	float fine_fade = 1.0 - smoothstep(40.0, 180.0, dist);
	vec2 slope = vec2(ripple_a - 0.5, ripple_b - 0.5) * (0.20 + 0.26 * fine_fade)
		+ (slow - 0.5) * 0.16 + vec2(swell - 0.5, 0.5 - swell) * 0.20;
	vec3 world_normal = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.4);
	// Profundidad: baja cerca de la orilla, mas honda hacia el centro, con bolsas.
	float depth = smoothstep(2.0, 52.0, shore_distance) * 0.7 + (slow.x - 0.5) * 0.55 + (swell - 0.5) * 0.25;
	depth = clamp(depth + 0.18, 0.0, 1.0);
	vec3 body = mix(water_color.rgb, deep_color.rgb, smoothstep(0.18, 0.80, depth));
	float shallow = 1.0 - smoothstep(0.0, 14.0, shore_distance + (swell - 0.5) * 9.0);
	body = mix(body, shallow_color, shallow * 0.38);
	// Espuma: banda suave en la orilla y crestas tenues de las ondas.
	float band = (1.0 - smoothstep(0.4, 3.4, shore_distance + (ripple_a - 0.5) * 3.0))
		* smoothstep(0.30, 0.62, ripple_b + 0.2 * sin(t * 0.8 + shore_distance));
	float crest = smoothstep(0.66, 0.84, ripple_a * 0.6 + ripple_b * 0.5) * fine_fade;
	float foam = clamp(band * 0.7 + crest * 0.20, 0.0, 0.85) * foam_amount;
	body = mix(body, vec3(0.80, 0.93, 0.92), foam);
	// Reflejo del cielo: mas visible a rasante, con un velo base en toda la lamina.
	vec3 reflection = mix(sky_color * 0.92, sky_color * vec3(1.05, 1.06, 1.08), fresnel);
	ALBEDO = mix(body, reflection, clamp(fresnel * 0.66 + 0.05 - shallow * 0.04, 0.0, fresnel_cap));
	EMISSION = body * 0.06;
	ROUGHNESS = mix(roughness_base, 0.30, foam);
	SPECULAR = specular_amount;
	METALLIC = 0.0;
}
