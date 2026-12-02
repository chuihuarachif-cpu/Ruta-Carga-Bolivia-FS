shader_type spatial;
// Material compartido de los edificios fusionados por sector (MultiMesh).
// El alfa del color de instancia elige el acabado:
//   1.00 liso | 0.93 revoque con manchas | 0.85 ladrillo visto
//   0.70 teja | 0.55 calamina | 0.40 emisivo | 0.25 torre de vidrio
//   0.34 apartamentos (ventanas con marco) | 0.16 ventana corrida | 0.08 oficina de hormigón
// Las coordenadas son locales de la instancia, así el patrón sigue cada muro.

varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 seed_pos;
varying float view_depth;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local_pos = (VERTEX + vec3(0.0, 0.5, 0.0)) * size;
	local_normal = NORMAL;
	seed_pos = MODEL_MATRIX[3].xyz;
	view_depth = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec3 base = COLOR.rgb;
	float kind = COLOR.a;
	float near = 1.0 - smoothstep(24.0, 58.0, view_depth);
	vec3 n = abs(local_normal);
	bool roof = n.y > 0.45;
	vec2 face = roof ? local_pos.xz : vec2(n.x > n.z ? local_pos.z : local_pos.x, local_pos.y);
	float seed = hash21(floor(seed_pos.xz * 0.5) + 3.1);
	vec3 albedo = base;
	float rough = 0.9;
	if (kind >= 0.30 && kind < 0.38 && !roof) {
		// Bloque de apartamentos: ventanas con marco y antepecho de color, cada 3,1 m.
		vec2 grid = face / vec2(3.0, 2.9);
		vec2 cell = fract(grid);
		float pane = step(0.2, cell.x) * step(cell.x, 0.8) * step(0.34, cell.y) * step(cell.y, 0.86);
		float frame = step(0.14, cell.x) * step(cell.x, 0.86) * step(0.28, cell.y) * step(cell.y, 0.9);
		vec3 wall = base * (0.94 + value_noise(face * 1.3 + seed * 20.0) * 0.1);
		vec3 glass = vec3(0.16, 0.24, 0.30) + vec3(0.2) * cell.y;
		albedo = mix(wall, vec3(0.93, 0.92, 0.86), frame);
		albedo = mix(albedo, glass, pane);
		float lit = hash21(floor(grid) + seed * 17.0);
		EMISSION = vec3(0.25, 0.19, 0.09) * pane * step(0.88, lit);
		rough = 0.8;
	} else if (kind >= 0.30 && kind < 0.97) {
		float soft = value_noise(face * 1.7 + seed * 40.0);
		float grain = value_noise(face * 9.0 + seed * 11.0);
		albedo = base * (0.92 + soft * 0.13 + (grain - 0.5) * 0.06 * near);
	}
	if (kind < 0.30 && !roof) {
		if (kind < 0.12) {
			// Oficina de hormigón con ventanas perforadas.
			vec2 grid = face / vec2(2.4, 3.1);
			vec2 cell = fract(grid);
			float pane = step(0.2, cell.x) * step(cell.x, 0.8) * step(0.3, cell.y) * step(cell.y, 0.8);
			float lit = hash21(floor(grid) + seed * 53.0);
			albedo = mix(base * (0.92 + 0.1 * value_noise(face * 2.0 + seed * 9.0)), vec3(0.13, 0.19, 0.24) + vec3(0.12) * cell.y, pane);
			EMISSION = vec3(0.22, 0.17, 0.08) * pane * step(0.86, lit);
			rough = 0.75;
		} else if (kind < 0.20) {
			// Ventanas corridas horizontales con antepechos.
			vec2 grid = face / vec2(3.3, 3.1);
			vec2 cell = fract(grid);
			float band = step(0.28, cell.y) * step(cell.y, 0.82) * step(0.035, cell.x) * step(cell.x, 0.965);
			float lit = hash21(floor(grid) + seed * 31.0);
			albedo = mix(base * 1.04, vec3(0.16, 0.24, 0.30) + vec3(0.18) * cell.y + base * 0.12, band);
			EMISSION = vec3(0.2, 0.16, 0.08) * band * step(0.88, lit);
			rough = 0.5;
		} else {
			// Retícula métrica compartida: montantes, reflejos y algunas oficinas iluminadas.
			vec2 grid = face / vec2(1.65, 3.1);
			vec2 cell = fract(grid);
			float pane = step(0.075, cell.x) * step(cell.x, 0.925) * step(0.07, cell.y) * step(cell.y, 0.92);
			float office = hash21(floor(grid) + seed * 71.0);
			vec3 glass = base * (0.78 + 0.25 * cell.y + office * 0.12);
			albedo = mix(base * 0.38, glass, pane);
			EMISSION = vec3(0.20, 0.16, 0.09) * pane * step(0.82, office);
			rough = 0.38;
		}
	} else if (kind > 0.78 && kind < 0.90) {
		vec2 tile = face * vec2(3.9, 13.5);
		tile.x += mod(floor(tile.y), 2.0) * 0.5;
		vec2 cell = fract(tile);
		float edge = min(min(cell.x, 1.0 - cell.x) * 1.7, min(cell.y, 1.0 - cell.y));
		float brick = smoothstep(0.06, 0.16, edge);
		float tone = 0.86 + hash21(floor(tile)) * 0.28;
		vec3 mortar = vec3(0.66, 0.60, 0.52);
		vec3 detailed = mix(mortar, base * tone, brick);
		albedo = mix(base * 0.97, detailed, near);
	} else if (kind > 0.62 && kind <= 0.78) {
		float wave = 0.5 + 0.5 * sin(local_pos.z * 24.0 + (roof ? 0.0 : local_pos.x * 24.0));
		float row = smoothstep(0.0, 0.12, fract(local_pos.x * 1.6 + local_pos.z * 0.3));
		albedo = base * mix(0.80, 1.06, wave * near + (1.0 - near) * 0.5) * mix(0.9, 1.0, row);
	} else if (kind > 0.48 && kind <= 0.62) {
		float rib = 0.5 + 0.5 * sin((roof ? local_pos.z : local_pos.x) * 30.0);
		float rust = smoothstep(0.55, 0.85, value_noise(face * 0.9 + seed * 17.0));
		albedo = mix(base, vec3(0.50, 0.30, 0.20), rust * 0.55) * mix(0.84, 1.06, rib * near + (1.0 - near) * 0.5);
		rough = 0.55;
	} else if (kind >= 0.38 && kind <= 0.48) {
		EMISSION = base * 1.15;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}
