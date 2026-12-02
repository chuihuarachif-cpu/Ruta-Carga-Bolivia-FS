extends RefCounted

var engine := 73.0
var brakes := 37.0
var rubber := 1.0
## Daño interno acumulado por choques (0..1): no se ve por fuera, se nota al conducir. Persistente.
var engine_damage := 0.0
var brake_damage := 0.0
var steering_damage := 0.0
## Lado hacia el que tira la dirección desalineada (-1 izquierda, +1 derecha).
var pull_side := 1.0

func restore(saved: Dictionary) -> void:
	engine = clampf(float(saved.get("engine", 73.0)), 35.0, 135.0)
	brakes = clampf(float(saved.get("brakes", 37.0)), 27.0, 620.0)
	rubber = clampf(float(saved.get("rubber", 1.0)), 0.0, 1.0)
	engine_damage = clampf(float(saved.get("engine_damage", 0.0)), 0.0, 1.0)
	brake_damage = clampf(float(saved.get("brake_damage", 0.0)), 0.0, 1.0)
	steering_damage = clampf(float(saved.get("steering_damage", 0.0)), 0.0, 1.0)
	pull_side = -1.0 if float(saved.get("pull_side", 1.0)) < 0.0 else 1.0

func snapshot() -> Dictionary:
	return {"engine":engine, "brakes":brakes, "rubber":rubber, "engine_damage":engine_damage,
		"brake_damage":brake_damage, "steering_damage":steering_damage, "pull_side":pull_side}

## Un choque de gravedad `severity` (0..1) daña el motor, los frenos y la dirección. `side` es el lado del golpe.
func add_crash_damage(severity: float, side := 1.0) -> void:
	var k := clampf(severity, 0.0, 1.0)
	engine_damage = minf(1.0, engine_damage + k * 0.34)
	brake_damage = minf(1.0, brake_damage + k * 0.30)
	steering_damage = minf(1.0, steering_damage + k * 0.26)
	pull_side = -1.0 if side < 0.0 else 1.0

## Daño medio ponderado (0..1): base del coste de reparación.
func damage_total() -> float:
	return engine_damage * 0.45 + brake_damage * 0.35 + steering_damage * 0.20

func damaged() -> bool:
	return damage_total() > 0.02

func repair() -> void:
	engine_damage = 0.0
	brake_damage = 0.0
	steering_damage = 0.0

## Empuje lateral constante del volante desalineado (a sumar a la dirección, en -1..1).
func steering_pull() -> float:
	return pull_side * steering_damage * 0.075

## `retarder` (0..1) is the engine brake effort: with it on, the service brakes do less of the work.
## `grade` is the road slope along the heading (+ downhill): on long descents the service brakes heat faster.
func simulate(dt: float, meters: float, speed: float, throttle: float, pedal: float, mass: float, loose: bool, locked: bool, retarder := 0.0, grade := 0.0) -> void:
	var load := clampf(mass / 39000.0, 0.17, 2.7)
	var vent := 0.027 + speed * 0.00065
	var work := throttle * (0.55 + load * 0.45)
	engine = clampf(engine + (work * 3.05 * (1.0 + 1.3 * engine_damage) - (engine - 75.0) * vent * (1.0 - 0.35 * engine_damage)) * dt, 43.0, 133.0)
	var heat: float = (1.0 + 4.0 * clampf(grade, 0.0, 0.1)) * (1.0 - 0.45 * clampf(retarder, 0.0, 1.0))
	# Frenos dañados: se calientan más y se enfrían peor (se desvanecen antes).
	brakes = clampf(brakes + (pedal * heat * speed * minf(load, 1.85) * 0.91 * (1.0 + 1.1 * brake_damage)
		- (brakes - 34.0) * (0.017 + speed * 0.00084) * (1.0 - 0.4 * brake_damage)) * dt, 31.0, 600.0)
	var wear := 0.0000034 * (1.45 if loose else 1.0) * lerpf(0.85, 2.80, clampf(load / 2.4, 0, 1))
	rubber = maxf(0.0, rubber - meters * wear * (2.3 if locked else 1.0))

func power_factor() -> float:
	return lerpf(1.0, 0.48, smoothstep(102.0, 129.0, engine)) * (1.0 - 0.5 * engine_damage)

func brake_factor() -> float:
	var fade := lerpf(1.0, 0.49, smoothstep(265.0 - 110.0 * brake_damage, 495.0 - 140.0 * brake_damage, brakes))
	return fade * (1.0 - 0.55 * brake_damage)

func punctured() -> bool:
	return rubber <= 0.0

func cool() -> void:
	engine = minf(engine, 78.0)
	brakes = minf(brakes, 58.0)
