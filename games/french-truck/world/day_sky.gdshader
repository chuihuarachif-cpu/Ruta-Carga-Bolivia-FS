shader_type sky;
// Cielo diurno procedural: degradado horizonte-cenit, sol con halo, cumulos fbm
// sin mosaico y dos cordilleras lejanas. No usa TIME: la radiancia (ambiente)
// se calcula una sola vez y la deriva de nubes llega por la uniforme cloud_time.

uniform sampler2D cloud_field : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_direction = vec3(0.40, 0.75, 0.52);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.80, 0.90);
uniform vec3 zenith_color : source_color = vec3(0.08, 0.34, 0.76);
uniform float cloud_time = 0.0;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.42;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.45;
uniform float range_height : hint_range(0.0, 2.0) = 1.0;
uniform vec3 range_tint : source_color = vec3(0.36, 0.43, 0.55);
// 1.0 en calidad Fluida: sin distorsion de nubes, sin pasada de luz de nube y sin detalle fino de cordillera (15 -> 9 lecturas).
uniform float cheap : hint_range(0.0, 1.0) = 0.0;

float ridge_profile(float azimuth, float row, float cycles) {
	float u = azimuth / 6.2831853 * cycles;
	float broad = texture(cloud_field, vec2(u, row)).r;
	float mid = texture(cloud_field, vec2(u * 2.7 + 0.37, row + 0.21)).r;
	float fine = cheap > 0.5 ? 0.5 : texture(cloud_field, vec2(u * 7.3 + 0.11, row + 0.43)).r;
	// Cresta "ridged": el pliegue 1-|2r-1| afila las cumbres y deja valles anchos.
	float folded = 1.0 - abs(mid * 2.0 - 1.0);
	return clamp(broad * 0.95 + folded * 0.34 + (fine - 0.5) * 0.12 - 0.30, 0.0, 1.0);
}

void sky() {
	float up = EYEDIR.y;
	float facing_sun = max(dot(EYEDIR, normalize(sun_direction)), 0.0);
	float lift = pow(clamp(up, 0.0, 1.0), 0.52);
	vec3 sky_color = mix(horizon_color, zenith_color, smoothstep(0.0, 0.95, lift));
	// Velo calido alrededor del sol, disco y halo.
	sky_color += vec3(0.20, 0.13, 0.05) * pow(facing_sun, 6.0);
	sky_color += vec3(0.42, 0.30, 0.14) * pow(facing_sun, 42.0);
	vec3 haze = mix(horizon_color, vec3(0.86, 0.90, 0.92), 0.35);
	if (!AT_CUBEMAP_PASS) {
		float az = atan(EYEDIR.x, EYEDIR.z);
		// Cordilleras: la lejana es azul palido y nevada, la cercana mas baja y oscura.
		float far_h = (0.028 + 0.105 * pow(ridge_profile(az, 0.13, 1.0), 1.3)) * range_height;
		float near_h = (0.010 + 0.050 * pow(ridge_profile(az + 1.9, 0.57, 2.0), 1.15)) * range_height;
		float aa = max(fwidth(up) * 1.4, 0.0009);
		float far_mask = 1.0 - smoothstep(far_h - aa, far_h + aa, up);
		float near_mask = 1.0 - smoothstep(near_h - aa, near_h + aa, up);
		if (up > -0.02) {
			// Cordillera lejana: roca gris azulada con perspectiva aerea; la nieve
			// solo corona las cumbres y baja en vetas por las laderas iluminadas.
			float frac_far = clamp(up / max(far_h, 0.001), 0.0, 1.0);
			float crest = texture(cloud_field, vec2(az * 0.9 + up * 3.0, 0.7)).r;
			float vein = texture(cloud_field, vec2(az * 2.2, up * 0.5 + 0.2)).r;
			float sun_side = clamp(dot(vec2(sin(az), cos(az)), normalize(sun_direction.xz)), -1.0, 1.0);
			float shade = (0.74 + 0.20 * sun_side) * (0.74 + 0.36 * frac_far) * (0.92 + 0.16 * vein);
			vec3 far_rock = mix(vec3(0.52, 0.52, 0.56), range_tint * 1.25, 0.45) * shade;
			float snow_line = mix(1.2, 0.60, snow_amount) + (crest - 0.5) * 0.30 - (vein - 0.5) * 0.18;
			float snow_far = smoothstep(snow_line, snow_line + 0.22, frac_far) * step(0.02, snow_amount);
			vec3 snow_tone = vec3(0.90, 0.94, 1.0) * (0.90 + 0.10 * sun_side);
			vec3 far_color = mix(far_rock, snow_tone, snow_far * 0.88);
			// Perspectiva aerea: lo bajo se funde con la bruma azulada del horizonte.
			far_color = mix(far_color, haze * vec3(0.92, 0.97, 1.04), 0.55 * (1.0 - frac_far) + 0.28);
			sky_color = mix(sky_color, far_color, far_mask);
			float frac_near = clamp(up / max(near_h, 0.001), 0.0, 1.0);
			vec3 near_color = mix(range_tint * 0.80, haze, 0.46 * (1.0 - frac_near) + 0.22);
			sky_color = mix(sky_color, near_color, near_mask);
		}
		if (up > 0.004) {
			float height = up + 0.12;
			vec2 p = EYEDIR.xz / height * 0.30 + vec2(0.37, 0.61) + vec2(cloud_time * 0.0040, cloud_time * 0.0016);
			vec2 warp = cheap > 0.5 ? vec2(0.0) : vec2(texture(cloud_field, p * 0.11 + 0.31).r, texture(cloud_field, p * 0.11 + 0.67).r) - 0.5;
			vec2 q = (p + warp * 0.18) * 0.22;
			float body = texture(cloud_field, q).r * 0.64
				+ texture(cloud_field, q * 2.3 + vec2(0.17, 0.41)).r * 0.26
				+ texture(cloud_field, q * 5.1 + vec2(0.53, 0.07)).r * 0.10;
			float threshold = mix(0.66, 0.46, cloud_cover);
			float density = smoothstep(threshold, threshold + 0.10, body);
			vec2 toward = sun_direction.xz * 0.006;
			float lit_body = body;
			if (cheap < 0.5) {
				lit_body = texture(cloud_field, q + toward).r * 0.64
					+ texture(cloud_field, (q + toward) * 2.3 + vec2(0.17, 0.41)).r * 0.26 + body * 0.10;
			}
			float shade = clamp(0.66 + (body - lit_body) * 5.0 + (body - threshold) * 1.2, 0.0, 1.0);
			if (cheap > 0.5) shade = clamp(0.72 + (body - threshold) * 2.0, 0.0, 1.0);
			vec3 cloud_color = mix(vec3(0.62, 0.71, 0.84), vec3(1.0, 0.99, 0.96), shade);
			cloud_color = mix(cloud_color, vec3(1.0, 0.94, 0.82), 0.22 * pow(facing_sun, 3.0) * shade);
			float distance_fade = smoothstep(0.004, 0.20, up);
			cloud_color = mix(cloud_color, haze, (1.0 - distance_fade) * 0.55);
			sky_color = mix(sky_color, cloud_color, density * distance_fade * 0.95);
		}
		sky_color += vec3(1.0, 0.92, 0.72) * smoothstep(0.99940, 0.99975, facing_sun);
	}
	vec3 below = mix(haze * 0.98, vec3(0.52, 0.62, 0.62), smoothstep(0.0, 0.35, -up));
	COLOR = up < 0.0 ? mix(below, sky_color, 0.0) : sky_color;
	if (up < 0.0 && up > -0.02) {
		COLOR = mix(sky_color, below, smoothstep(0.0, -0.02, up));
	}
}
