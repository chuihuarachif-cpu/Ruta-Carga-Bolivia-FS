extends "res://games/french-truck/characters/truck_driver.gd"
## Conductor controlable a pie: avanza hacia donde le indican, sigue el suelo y mueve brazos y piernas
## según la velocidad real (no al chocar con la casa, la reja o el camión).

const SPEED := 1.6
const TURN_RATE := 11.0

var heading := 0.0
var speed := 0.0
var _stride := 0.0

func setup(ground_height: Callable, at: Vector3, yaw: float) -> void:
	_surface = ground_height
	build_body()
	heading = yaw
	rotation.y = yaw
	at.y = float(_surface.call(at))
	global_position = at
	_pose(0.0, 0.0)

## `direction` es un vector del mundo (plano XZ) de largo 0..1; `resolve` empuja el punto fuera de los obstáculos.
func walk(dt: float, direction: Vector3, resolve: Callable) -> void:
	var move := Vector3(direction.x, 0.0, direction.z)
	if move.length() > 1.0:
		move = move.normalized()
	var before := global_position
	if move.length() > 0.04:
		heading = lerp_angle(heading, atan2(-move.x, -move.z), 1.0 - exp(-TURN_RATE * dt))
		var next: Vector3 = resolve.call(before + move * SPEED * dt)
		next.y = float(_surface.call(next))
		global_position = next
	rotation.y = heading
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	speed = moved / maxf(dt, 0.0001)
	_stride += moved * 4.4
	_pose(clampf(speed / SPEED, 0.0, 1.0), dt)

func _pose(amount: float, _dt: float) -> void:
	_gait(_stride, amount)
	global_position.y = float(_surface.call(global_position)) + ground_offset()
