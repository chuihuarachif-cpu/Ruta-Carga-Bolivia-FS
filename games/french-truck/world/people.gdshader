shader_type spatial;
// Peatones animados completamente en la GPU: un solo MultiMesh por sector y sin
// _process. Cada instancia es un tramo de vereda; INSTANCE_CUSTOM guarda
// (fase, ciclos por segundo, longitud del tramo, semilla). La semilla elige hombre o
// mujer (pollera, sombrero bombín, trenzas, aguayo) y la ropa de colores andinos.
// Atributos del vértice: COLOR.a = zona de color (1 fijo, 0 prenda 1, 0.5 prenda 2,
// 0.25 piel), UV.x = miembro (0 cuerpo, 1-2 piernas, 3-4 brazos), UV2 = (eje de giro, prenda).

varying vec3 tint_one;
varying vec3 tint_two;
varying vec3 skin;
varying vec4 shade;

vec3 palette(float k) {
	int i = int(floor(k * 8.0)) % 8;
	if (i == 0) return vec3(0.62, 0.17, 0.12);
	if (i == 1) return vec3(0.12, 0.28, 0.55);
	if (i == 2) return vec3(0.16, 0.42, 0.26);
	if (i == 3) return vec3(0.72, 0.50, 0.10);
	if (i == 4) return vec3(0.52, 0.12, 0.32);
	if (i == 5) return vec3(0.30, 0.17, 0.46);
	if (i == 6) return vec3(0.34, 0.20, 0.12);
	return vec3(0.62, 0.56, 0.44);
}

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float rate = INSTANCE_CUSTOM.y;
	float span = INSTANCE_CUSTOM.z;
	float seed_value = INSTANCE_CUSTOM.w;
	bool woman = fract(seed_value * 7.31) > 0.5;
	tint_one = palette(fract(seed_value * 13.7));
	tint_two = palette(fract(seed_value * 29.3 + 0.37));
	float tone = fract(seed_value * 5.9);
	skin = mix(vec3(0.52, 0.34, 0.22), vec3(0.62, 0.43, 0.29), tone);
	shade = COLOR;
	float cycle = phase + TIME * rate * 6.2831853;
	float progress = (1.0 - cos(cycle)) * 0.5;
	float heading = sin(cycle) > 0.0 ? 1.0 : -1.0;
	float walking = span > 0.1 ? 1.0 : 0.0;
	float gait = walking * (0.35 + 0.65 * abs(sin(cycle)));
	float swing = sin(TIME * 6.2 + seed_value * 40.0) * 0.62 * gait;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float garment = UV2.y;
	if ((garment > 0.5 && garment < 1.5 && woman) || (garment > 1.5 && !woman)) {
		v = vec3(0.0);
	}
	float limb = UV.x;
	if (limb > 0.5) {
		float sign_k = limb < 1.5 ? 1.0 : (limb < 2.5 ? -1.0 : (limb < 3.5 ? -0.8 : 0.8));
		float a = swing * sign_k;
		float c = cos(a);
		float s = sin(a);
		vec2 yz = vec2(v.y - UV2.x, v.z);
		v = vec3(v.x, UV2.x + c * yz.x - s * yz.y, c * yz.y + s * yz.x);
		n = vec3(n.x, c * n.y - s * n.z, c * n.z + s * n.y);
	}
	v.y += abs(sin(TIME * 6.2 + seed_value * 40.0)) * 0.035 * gait;
	if (heading < 0.0) {
		v.xz = -v.xz;
		n.xz = -n.xz;
	}
	v.z -= progress * span;
	VERTEX = v;
	NORMAL = n;
}

void fragment() {
	vec3 base = shade.rgb;
	float zone = shade.a;
	if (zone < 0.12) {
		base = tint_one;
	} else if (zone < 0.4) {
		base = skin;
	} else if (zone < 0.75) {
		base = tint_two;
	}
	ALBEDO = base;
	ROUGHNESS = 0.95;
}
