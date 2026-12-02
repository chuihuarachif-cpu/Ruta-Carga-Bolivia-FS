shader_type spatial;
// Pintura de la flota de tráfico. COLOR.a marca la zona: 1 carrocería, ~0.8 vidrio,
// ~0.4 luz emisiva (faros y pilotos).

// Tinte por instancia (MeshInstance3D.set_instance_shader_parameter): colorea solo la carrocería.
instance uniform vec3 tint = vec3(1.0);

varying vec4 tone;

void vertex() {
	tone = COLOR;
}

void fragment() {
	vec3 c = tone.rgb;
	float k = tone.a;
	if (k < 0.6) {
		ALBEDO = c * 0.55;
		EMISSION = c * 1.35;
		ROUGHNESS = 0.3;
	} else if (k < 0.9) {
		ALBEDO = c;
		ROUGHNESS = 0.1;
		METALLIC = 0.25;
		SPECULAR = 0.9;
	} else {
		ALBEDO = c * tint;
		ROUGHNESS = 0.55;
		METALLIC = 0.12;
	}
}
