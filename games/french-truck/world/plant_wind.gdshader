shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Viento barato solo en vertices para plantas con MultiMesh: el balanceo crece con la altura de la
// malla (base fija), las hojas (UV.x = 1) aletean mas que el tronco y la fase sale de la posicion
// mundial de cada instancia, asi que no se mueven al unisono. Sin texturas; el color es el de vertice
// por el de instancia, igual que antes (StandardMaterial3D, rugosidad 0.92, sin brillo).
uniform sampler2D leaf_texture : source_color, filter_linear_mipmap;
uniform float sway = 0.02;     // desplazamiento maximo en la copa, como fraccion de la altura real
uniform float flutter = 0.012; // aleteo de las hojas, como fraccion de la altura real
uniform float strength = 1.0;  // 0 apaga el viento (modo fluido)

void vertex() {
	vec3 m0 = MODEL_MATRIX[0].xyz;
	vec3 m1 = MODEL_MATRIX[1].xyz;
	vec3 m2 = MODEL_MATRIX[2].xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sx2 = max(dot(m0, m0), 1e-4);
	float sy2 = max(dot(m1, m1), 1e-4);
	float sz2 = max(dot(m2, m2), 1e-4);
	float height = sqrt(sy2);
	float hn = clamp(VERTEX.y, 0.0, 1.5);
	float phase = origin.x * 0.31 + origin.z * 0.47;
	float t = TIME;
	// Dos senos: racha lenta y racha rapida; siempre algo de inclinacion hacia el viento.
	float gust = 0.62 + 0.26 * sin(t * 0.85 + phase) + 0.12 * sin(t * 2.2 + phase * 1.7);
	float leaf = min(UV.x, 1.0);
	float flap = sin(t * 3.4 + phase * 2.3 + VERTEX.x * 11.0 + VERTEX.z * 7.0);
	float flap2 = sin(t * 4.1 + phase * 1.3 + VERTEX.z * 9.0);
	vec3 push = vec3(0.82, 0.0, 0.57) * (sway * gust * hn * hn * height);
	push += vec3(flap * 0.7, flap2 * 0.25, flap * 0.5) * (flutter * leaf * hn * height);
	push *= strength;
	VERTEX += vec3(dot(m0, push) / sx2, dot(m1, push) / sy2, dot(m2, push) / sz2);
}

void fragment() {
	if (UV.x > 1.5) {
		vec4 foliage = texture(leaf_texture, vec2(UV.x - 2.0, UV.y));
		if (foliage.a < 0.5) discard;
		ALBEDO = COLOR.rgb * foliage.rgb;
	} else {
		ALBEDO = COLOR.rgb;
	}
	ROUGHNESS = 0.92;
	SPECULAR = 0.0;
}
