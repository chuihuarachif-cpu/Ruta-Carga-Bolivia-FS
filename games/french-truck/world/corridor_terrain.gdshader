shader_type spatial;
// Relieve de la ruta. Atributos de la malla:
//   COLOR.rgb = color de la vegetacion del bioma (sRGB), COLOR.a = tendencia a nieve
//   UV  = (distancia lateral con signo a la carretera, offset de ruta)
//   UV2 = (altura sobre la calzada, rojez de la roca)
// Mezcla hierba, grava, roca estratificada y nieve; el ruido macro rompe la repeticion.

uniform sampler2D surface_pattern : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 rock_grey : source_color = vec3(0.47, 0.43, 0.39);
uniform vec3 rock_red : source_color = vec3(0.62, 0.27, 0.19);
uniform vec3 gravel_color : source_color = vec3(0.56, 0.47, 0.34);
uniform vec3 snow_color : source_color = vec3(0.92, 0.95, 0.99);
uniform vec3 haze_color : source_color = vec3(0.66, 0.78, 0.86);

varying vec3 world_pos;
varying vec3 tint;
varying float lateral;
varying float rel_height;
varying float redness;
varying float snow_prone;
varying float steepness;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR.rgb;
	snow_prone = COLOR.a;
	lateral = abs(UV.x);
	rel_height = UV2.x;
	redness = UV2.y;
	steepness = 1.0 - clamp(normalize(NORMAL).y, 0.0, 1.0);
}

float cell_hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

vec3 to_linear(vec3 c) {
	return pow(c, vec3(2.2));
}

void fragment() {
	vec2 p = world_pos.xz;
	float macro = texture(surface_pattern, p * 0.0023 + vec2(0.13, 0.71)).r;
	float broad = texture(surface_pattern, p * 0.0091 + vec2(0.37, 0.29)).r;
	float mid = texture(surface_pattern, p * 0.043).r;
	float dist = length(VERTEX);
	float near_detail = 1.0 - smoothstep(28.0, 150.0, dist);
	float fine = texture(surface_pattern, p * 0.37 + vec2(0.61, 0.17)).r;
	float blades = texture(surface_pattern, p * 2.9 + vec2(0.11, 0.53)).r;
	float blade_detail = 1.0 - smoothstep(14.0, 60.0, dist);
	vec3 base = to_linear(tint);
	// Parches de pasto vivo, seco y sombra de matorral.
	float lush = smoothstep(0.34, 0.66, macro * 0.65 + broad * 0.35);
	vec3 meadow = mix(base * vec3(0.68, 0.77, 0.52), base * vec3(1.03, 1.02, 0.84), lush);
	meadow *= 0.86 + (mid - 0.5) * 0.48 + (fine - 0.5) * 0.30 * near_detail + (blades - 0.5) * 0.50 * blade_detail;
	// Pinceladas anisotropas y manchas claras: el prado lejano se ve pintado, no liso.
	float stroke = texture(surface_pattern, p * vec2(0.55, 0.09) + vec2(0.27, 0.43)).r;
	float stroke2 = texture(surface_pattern, p * vec2(0.09, 0.5) + vec2(0.71, 0.19)).r;
	meadow *= 0.88 + (stroke - 0.5) * 0.34 + (stroke2 - 0.5) * 0.20;
	meadow = mix(meadow, meadow * vec3(1.20, 1.12, 0.78), smoothstep(0.58, 0.82, mid * 0.6 + stroke * 0.4) * 0.55);
	// Petalos rosados dispersos en parches, solo en pasto verde (no en el ocre del altiplano).
	float green_biome = smoothstep(0.0, 0.10, tint.g - tint.r * 0.97);
	float fleck = texture(surface_pattern, p * 1.15 + vec2(0.52, 0.08)).r;
	float flower_zone = smoothstep(0.52, 0.72, broad * 0.6 + macro * 0.4) * green_biome * (1.0 - smoothstep(60.0, 190.0, dist));
	meadow = mix(meadow, vec3(0.80, 0.34, 0.46), smoothstep(0.80, 0.86, fleck) * flower_zone * 0.65);
	meadow = mix(meadow, vec3(0.86, 0.84, 0.72), smoothstep(0.86, 0.90, texture(surface_pattern, p * 1.7 + vec2(0.9, 0.4)).r) * flower_zone * 0.45);
	// Roca por pendiente, con estratos horizontales y vetas verticales de erosion.
	float steep = smoothstep(0.10, 0.34, steepness + (broad - 0.5) * 0.16);
	float strata = sin(world_pos.y * 1.35 + mid * 5.0 + macro * 9.0) * 0.5 + 0.5;
	float streak = texture(surface_pattern, vec2((world_pos.x + world_pos.z) * 0.11, world_pos.y * 0.012) + vec2(0.31, 0.07)).r;
	vec3 rock = mix(rock_grey, rock_red, clamp(redness, 0.0, 1.0));
	float strata_fade = 1.0 - smoothstep(70.0, 260.0, dist);
	rock *= 0.74 + (0.22 * strata + (streak - 0.5) * 0.34) * strata_fade + (mid - 0.5) * 0.25;
	// Por encima de la linea de nieve la roca es mas fria y oscura.
	float alpine = smoothstep(26.0, 80.0, rel_height) * snow_prone;
	rock = mix(rock, rock * vec3(0.70, 0.76, 0.88), alpine);
	vec3 color = mix(meadow, rock, steep);
	color = mix(vec3(dot(color, vec3(0.3, 0.55, 0.15))), color, 0.88);
	// Grava y tierra pisada junto a la carretera.
	float verge = 1.0 - smoothstep(6.5, 6.8 + broad * 0.2, lateral);
	vec3 gravel = gravel_color * (0.82 + (fine - 0.5) * 0.35 * near_detail + (mid - 0.5) * 0.3);
	color = mix(color, gravel, verge * 0.85 * (1.0 - steep * 0.5));
	// Nieve: altura relativa, y solo donde la pendiente la sostiene. En paredes
	// empinadas queda roca vista con vetas de nieve en las canaletas.
	float line = 46.0 - 18.0 * snow_prone;
	float cover = smoothstep(line, line + 34.0, rel_height + (broad - 0.5) * 34.0 + (mid - 0.5) * 12.0 + (streak - 0.5) * 8.0);
	float hold = 1.0 - smoothstep(0.16, 0.46, steepness + (mid - 0.5) * 0.22);
	float gully = smoothstep(0.55, 0.85, streak) * smoothstep(0.12, 0.40, steepness) * 0.55;
	float snow = snow_prone * cover * clamp(hold + gully, 0.0, 1.0);
	snow = smoothstep(0.05, 0.85, snow);
	vec3 snow_shade = snow_color * (0.86 + (fine - 0.5) * 0.14 * near_detail) * mix(vec3(0.90, 0.95, 1.0), vec3(1.0), hold);
	color = mix(color, snow_shade, snow);
	ROUGHNESS = 0.97;
	SPECULAR = 0.08 + snow * 0.25;
	// El borde del corredor se funde con la bruma del horizonte.
	float edge = smoothstep(230.0, 330.0, lateral) * 0.8;
	ALBEDO = color * (1.0 - edge);
	EMISSION = haze_color * edge * 0.75;
}
