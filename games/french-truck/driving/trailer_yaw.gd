extends RefCounted
## Articulación dinámica de un remolque (o de un vagón de tren de carretera).
##
## El remolque sigue al pivote (quinta rueda) con la ley cinemática de un péndulo invertido:
## la velocidad lateral del pivote respecto al remolque, dividida por la distancia al grupo de
## ejes, da la velocidad de guiñada deseada. La fuerza lateral de los neumáticos del grupo de
## ejes, con la inercia de guiñada de la carga, se resume en un filtro de segundo orden sobre
## esa velocidad de guiñada: el remolque llega con retraso, un remolque cargado rebasa un poco
## (amortiguamiento bajo) y uno vacío se asienta casi sin rebase. El filtro nunca es más lento
## de lo que exige la estabilidad (wn >= 1.5 g / (2 zeta), g = v / L) y en marcha atrás es casi
## cinemático para que el encaje de la quinta rueda siga siendo controlable.
const SUBSTEP := 1.0 / 240.0
const HARD_LIMIT := 1.45           ## tope de seguridad del ángulo relativo (rad)
const CHAIN_MARGIN := 4.0         ## margen para vagones detrás del primero
const WARN_ANGLE := 0.60           ## por encima y con velocidad: aviso de navaja

var angle := 0.0                   ## rumbo del remolque (mismo convenio que driver.heading)
var rate := 0.0                    ## velocidad de guiñada filtrada (rad/s)
var accel := 0.0                   ## aceleración de guiñada (rad/s²), para la reacción
var load_k := 0.0                  ## 0 vacío ... 1 cargado
var limit := 0.84                  ## ángulo relativo máximo (el tope de seguridad)
var warn := false
var margin := 2.2                  ## margen de estabilidad del filtro (más alto en trenes largos)

func reset(heading: float) -> void:
	angle = heading
	rate = 0.0
	accel = 0.0
	warn = false

## Avanza `dt`. `move_right` y `move_forward` son el desplazamiento del pivote en el marco del
## remolque (m), `lever` la distancia pivote–ejes, `front_heading` el rumbo de la unidad de
## delante. Devuelve el rumbo nuevo del remolque.
func step(dt: float, move_right: float, move_forward: float, lever: float, front_heading: float) -> float:
	if dt <= 0.0 or not is_finite(dt) or lever < 1.0:
		return angle
	var n := maxi(1, ceili(dt / SUBSTEP))
	var h := dt / n
	var speed := move_forward / dt
	# Cada subpaso reutiliza el desplazamiento medio: el marco del remolque cambia poco en 1/60 s.
	var mr := move_right / n
	var reverse := speed < -0.4
	var g := absf(speed) / lever
	var zeta := lerpf(0.95, 0.50, load_k)
	var wn := lerpf(5.5, 3.2, load_k)
	if reverse:
		wn = 14.0
		zeta = 1.0
	else:
		wn = maxf(wn, margin * g / (2.0 * zeta))
	wn = minf(wn, 16.0)
	for i in n:
		var target := -mr / lever / h
		if not is_finite(target):
			target = 0.0
		# r'' + 2 z wn r' + wn^2 r = wn^2 target, integrado semi-implícito.
		accel += (wn * wn * (target - rate) - 2.0 * zeta * wn * accel) * h
		accel = clampf(accel, -40.0, 40.0)
		rate = clampf(rate + accel * h, -3.0, 3.0)
		angle += rate * h
	var rel := wrapf(angle - front_heading, -PI, PI)
	warn = absf(rel) > WARN_ANGLE and absf(speed) > 2.0
	if absf(rel) > limit:
		rel = clampf(rel, -limit, limit)
		angle = front_heading + rel
		rate *= 0.5
		accel = 0.0
	if not is_finite(angle) or not is_finite(rate):
		angle = front_heading
		rate = 0.0
		accel = 0.0
	return angle
