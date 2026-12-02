shader_type spatial;
render_mode cull_disabled;
// Calzada, tablones y arcen de grava. UV.x cruza la calzada (0 a 1) y UV.y es el offset de ruta.
// Asfalto con grano de agregado, manchas, parches de bacheo, grietas transversales, huella de
// llantas y bordes desgastados. Lineas con antialias por fwidth.

uniform vec4 base_color : source_color = vec4(0.28, 0.29, 0.30, 1.0);
uniform sampler2D surface_pattern : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool timber = false;
uniform bool lane_markings = true;
uniform bool gravel = false;
varying vec3 surface_position;

float painted_line(float distance_from_line, float half_width, float pixel_width) {
	return 1.0 - smoothstep(max(0.0, half_width - pixel_width), half_width + pixel_width, distance_from_line);
}

float cell_hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = surface_position.xz;
	float near_detail = 1.0 - smoothstep(24.0, 120.0, length(VERTEX));
	float patches = texture(surface_pattern, p * 0.071).r;
	float broad = texture(surface_pattern, p * 0.0173 + vec2(0.4, 0.2)).r;
	if (gravel) {
		float stones = texture(surface_pattern, p * vec2(7.3, 7.3)).r;
		float dust = texture(surface_pattern, p * vec2(1.9, 2.3) + vec2(0.3, 0.8)).r;
		float lateral_g = abs(UV.x - 0.5) * 2.0;
		vec3 dirt = base_color.rgb * (0.86 + patches * 0.24 + (dust - 0.5) * 0.30 * near_detail);
		float pebble = smoothstep(0.58, 0.74, stones) * near_detail;
		dirt = mix(dirt, base_color.rgb * 1.38, pebble * 0.55);
		dirt *= 1.0 - smoothstep(0.48, 0.60, stones) * 0.12 * near_detail;
		// Se oscurece y se pierde en el borde exterior.
		dirt *= 1.0 - smoothstep(0.55, 1.0, lateral_g) * 0.22;
		ALBEDO = dirt;
		ROUGHNESS = 1.0;
		SPECULAR = 0.05;
	} else {
		float grain = texture(surface_pattern, p * (timber ? vec2(0.14, 1.45) : vec2(2.9))).r;
		float coarse = texture(surface_pattern, p * (timber ? vec2(0.3, 0.4) : vec2(9.7, 9.1)) + vec2(0.5, 0.1)).r;
		float variation = 0.90 + patches * 0.18 + (broad - 0.5) * 0.14
			+ ((grain - 0.5) * 0.30 + (coarse - 0.5) * 0.22) * near_detail;
		if (timber) {
			float board = fract(UV.y / 0.38);
			variation *= 1.0 - 0.23 * near_detail * (1.0 - smoothstep(0.01, 0.09, min(board, 1.0 - board)));
		}
		vec3 paved = base_color.rgb * variation;
		if (lane_markings && !timber) {
			float lateral = abs(UV.x - 0.5);
			// Huella de llantas, mancha de aceite en el eje del carril y bordes aclarados por el sol.
			float wheel_track = max(1.0 - smoothstep(0.025, 0.075, abs(lateral - 0.145)),
				1.0 - smoothstep(0.029, 0.085, abs(lateral - 0.345)));
			paved *= 1.0 - wheel_track * (0.10 + patches * 0.05);
			float oil = (1.0 - smoothstep(0.0, 0.032, abs(lateral - 0.25))) * smoothstep(0.62, 0.9, broad);
			paved *= 1.0 - oil * 0.18;
			// Parches de bacheo rectangulares, en coordenadas de la carretera.
			vec2 road = vec2(UV.x * 10.4, UV.y);
			vec2 cell = floor(road / vec2(4.2, 23.0));
			float roll = cell_hash(cell);
			vec2 local = road - cell * vec2(4.2, 23.0);
			vec2 size = vec2(1.4 + cell_hash(cell + 7.0) * 2.4, 3.0 + cell_hash(cell + 3.0) * 8.0);
			vec2 origin = vec2(cell_hash(cell + 11.0) * (4.2 - size.x), cell_hash(cell + 5.0) * (23.0 - size.y));
			vec2 inside = step(origin, local) * step(local, origin + size);
			float patch_mask = inside.x * inside.y * step(0.74, roll);
			paved *= 1.0 + patch_mask * (roll > 0.88 ? -0.20 : 0.11);
			// Grietas transversales: isolineas de un ruido estirado a lo ancho.
			float crack_noise = texture(surface_pattern, vec2(UV.x * 0.9, UV.y * 0.071) + vec2(0.2, 0.6)).r;
			float crack_pixel = clamp(fwidth(UV.y) * 0.02, 0.0016, 0.012);
			float crack = (1.0 - smoothstep(0.0, 0.0065 + crack_pixel, abs(crack_noise - 0.5))) * near_detail;
			paved *= 1.0 - crack * 0.42;
			// Borde del asfalto: se aclara, se rompe y se mezcla con la grava.
			float rough_edge = smoothstep(0.466 + (grain - 0.5) * 0.05, 0.50, lateral);
			paved = mix(paved, base_color.rgb * vec3(1.55, 1.40, 1.15), rough_edge * 0.55);
			float pixel_width = clamp(fwidth(UV.x) * 0.5, 0.0007, 0.022);
			float edge = painted_line(abs(lateral - 0.452), 0.0072, pixel_width);
			float dash = mod(UV.y, 12.0);
			float dash_pixel = clamp(fwidth(UV.y) * 0.5, 0.02, 1.6);
			float dashed = smoothstep(3.0 - dash_pixel, 3.0 + dash_pixel, dash)
				* (1.0 - smoothstep(7.0 - dash_pixel, 7.0 + dash_pixel, dash));
			float center = dashed * painted_line(lateral, 0.0115, pixel_width);
			float worn = 0.74 + 0.26 * smoothstep(0.25, 0.65, coarse * 0.6 + grain * 0.4 + patches * 0.3);
			float paint = worn * (1.0 - smoothstep(280.0, 520.0, length(VERTEX)));
			paved = mix(paved, vec3(0.72, 0.70, 0.64), edge * paint);
			paved = mix(paved, vec3(0.92, 0.52, 0.04), center * paint);
		} else if (lane_markings) {
			float lateral = abs(UV.x - 0.5);
			float pixel_width = clamp(fwidth(UV.x) * 0.5, 0.0007, 0.022);
			float edge = painted_line(abs(lateral - 0.465), 0.0060, pixel_width);
			paved = mix(paved, vec3(0.77, 0.73, 0.64), edge * 0.8);
		}
		ALBEDO = paved;
		ROUGHNESS = timber ? 0.9 : 0.93;
		SPECULAR = timber ? 0.12 : 0.22;
	}
}
