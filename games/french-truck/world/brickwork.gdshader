shader_type spatial;

varying vec3 wall_position;
varying vec3 wall_normal;

void vertex() {
	wall_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 normal_axis = abs(wall_normal);
	vec2 surface = vec2(normal_axis.x > normal_axis.z ? wall_position.z : wall_position.x, wall_position.y);
	vec2 tile = surface * vec2(3.55, 10.4);
	tile.x += mod(floor(tile.y), 2.0) * 0.5;
	vec2 cell = fract(tile);
	float edge = min(min(cell.x, 1.0 - cell.x) * 1.65, min(cell.y, 1.0 - cell.y));
	float brick = smoothstep(0.065, 0.145, edge);
	float variation = fract(sin(dot(floor(tile), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 clay = mix(vec3(0.40, 0.18, 0.10), vec3(0.62, 0.32, 0.18), variation);
	float bevel = smoothstep(0.08, 0.2, cell.y) * 0.25 + 0.75;
	vec3 close_color = mix(vec3(0.29, 0.24, 0.20), clay * bevel, brick);
	float fade = smoothstep(18.0, 49.0, length(VERTEX));
	ALBEDO = mix(close_color, vec3(0.49, 0.24, 0.13), fade);
	ROUGHNESS = 0.94;
}
