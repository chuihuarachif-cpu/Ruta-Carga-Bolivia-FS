shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, shadows_disabled;
// Alfombra de cesped estilo anime: tarjetas con siluetas de hojas (MultiMesh, sin sombras).
// Color de instancia: rgb = tono del bioma (sRGB). El modo (uniform) elige la textura y la paleta.
// UV = coordenadas de la textura (v = 0 en la punta, 1 en la raiz). La base se funde con el terreno,
// las puntas son mas claras y amarillentas, y las tarjetas se hunden en el suelo a la distancia.
uniform sampler2D blades : source_color, filter_linear_mipmap, repeat_disable;
uniform float strength = 1.0;     // 0 apaga el viento (modo fluido)
uniform float fade_start = 62.0;
uniform float fade_end = 86.0;
uniform int mode = 0;             // 0 cesped, 1 macolla con flores, 2 ichu (paja brava)

varying vec3 tone;
varying float wave;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	// Oleadas de viento que cruzan el prado: la fase depende de la posicion mundial.
	float w = sin(dot(origin.xz, vec2(0.11, 0.07)) + TIME * 1.25) * 0.6 + sin(dot(origin.xz, vec2(-0.23, 0.31)) + TIME * 2.3) * 0.4;
	wave = w;
	VERTEX.x += (0.05 + 0.07 * w) * tip * tip * strength;
	VERTEX.z += (0.03 + 0.04 * w) * tip * tip * strength;
	// Hundimiento progresivo lejos de la camara: sin saltos de visibilidad.
	VERTEX.y -= VERTEX.y * smoothstep(fade_start, fade_end, dist) * 0.97;
	tone = COLOR.rgb;
}

vec3 lin(vec3 c) {
	return pow(c, vec3(2.2));
}

void fragment() {
	// Los petalos usan un sesgo de mipmap negativo: a 20-40 m siguen siendo manchas rosas, no puntos grises.
	vec4 t = texture(blades, UV, mode == 1 ? -1.4 : -0.4);
	float cut = mode == 1 ? 0.30 : 0.36;
	if (t.a < cut) {
		discard;
	}
	float height = clamp(1.0 - UV.y, 0.0, 1.0);
	float lum = t.r;
	vec3 base = lin(tone);
	vec3 col;
	if (mode == 2) {
		// Ichu / paja brava: ocre pajizo, raiz parda y puntas claras casi doradas.
		vec3 dry = lin(vec3(0.56, 0.49, 0.30));
		vec3 root = mix(base, dry, 0.7) * vec3(0.46, 0.40, 0.30);
		vec3 mid = mix(base, dry, 0.7) * vec3(0.95, 0.88, 0.70);
		vec3 top = lin(vec3(0.80, 0.72, 0.48)) * 0.92;
		col = mix(root, mid, smoothstep(0.0, 0.40, height));
		col = mix(col, top, smoothstep(0.35, 1.0, height));
		col *= 0.58 + 0.55 * lum;
		col = mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 0.82);
	} else {
		// Paleta suave tipo animacion: raices verde azulado, centro del bioma, puntas amarillo calido.
		vec3 root = base * vec3(0.30, 0.46, 0.44);
		vec3 mid = base * vec3(0.70, 0.80, 0.62);
		vec3 top = base * vec3(1.00, 0.97, 0.62) + vec3(0.012, 0.010, 0.0);
		col = mix(root, mid, smoothstep(0.0, 0.42, height));
		col = mix(col, top, smoothstep(0.40, 1.0, height));
		col *= 0.55 + 0.55 * lum;
		col *= 1.0 + 0.04 * wave * height;
		// Verdes suaves, no de neon: se desatura un poco antes de mezclar los petalos.
		col = mix(vec3(dot(col, vec3(0.30, 0.55, 0.15))), col, 0.70);
		if (mode == 1) {
			float petal = clamp((t.r - t.b) * 8.0, 0.0, 1.0);
			col = mix(col, lin(t.rgb) * 0.92, petal);
		}
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	EMISSION = col * (0.02 + 0.03 * height * height);
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
