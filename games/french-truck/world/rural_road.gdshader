shader_type spatial;

uniform vec4 road_color : source_color = vec4(0.50, 0.38, 0.26, 1.0);
uniform bool cobbles = false;
varying vec2 ground_position;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float coarse = grain(floor(ground_position * 5.1));
	float detail = grain(floor(ground_position * 40.0));
	float amount = 1.0 - smoothstep(20.0, 90.0, length(VERTEX));
	float shade = 0.96 + (coarse * 0.12 + detail * 0.04 - 0.08) * amount;
	if (cobbles) {
		vec2 grid = ground_position * vec2(3.55, 4.35);
		grid.x += mod(floor(grid.y), 2.0) * 0.5;
		vec2 cell = fract(grid) - 0.5;
		float boundary = max(abs(cell.x), abs(cell.y)) + 0.21 * min(abs(cell.x), abs(cell.y));
		float edge = smoothstep(0.49, 0.55, boundary);
		float stone = 0.91 + grain(floor(grid)) * 0.18;
		shade *= mix(1.0, stone * (1.0 - edge * 0.28), amount);
	}
	ALBEDO = road_color.rgb * shade;
	ROUGHNESS = 0.95;
}
