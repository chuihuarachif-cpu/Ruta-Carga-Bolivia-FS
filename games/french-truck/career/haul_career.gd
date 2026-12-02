extends RefCounted
## The save stores the driver's physical location, owned fleet, and unfinished route.

const NETWORK := "res://games/french-truck/data/corridors.json"
const TRAILERS := "res://games/french-truck/catalog/trailers.json"
const HouseModels = preload("res://games/french-truck/houses/house_models.gd")
const CargoOrigins = preload("res://games/french-truck/career/cargo_origins.gd")
const START_BALANCE := 2400
const TRUCK_RENT := 280
const HOUSE_STYLES := ["Adobe con teja", "Ladrillo visto", "Casa con galería"]
const HOUSE_DESCRIPTIONS := ["Muros de tierra y techo de teja", "Ladrillo, zócalo y alero de chapa", "Porche cubierto y muros revocados"]
const MAX_SLOTS := 31
const DIESEL_PRICE := 17.95
const HOTEL_PRICE := 120
const TIRE_SERVICE := 1520
const MAX_LEVEL := 50

# --- Progresión: nivel (XP real) y reputación 0..100 -----------------------------------------
const REP_START := 50.0
const REP_LOW := 30.0
const REP_HIGH := 75.0
## Distancia máxima (km por carretera) que se desbloquea con cada nivel: índice 0 = nivel 1.
const KM_TIERS: Array[float] = [250.0, 400.0, 600.0, 850.0, 1200.0, 1700.0]
## Nivel mínimo por tipo de remolque. Los básicos (caja seca, plataforma, volquete) están disponibles desde el inicio.
const TRAILER_LEVEL := {"dry": 1, "deck": 1, "tipper": 1, "silo": 2, "port": 3, "tanker": 4,
	"reefer": 5, "stock": 6, "carrier": 7, "lowboy": 8}
## Reputación mínima para los remolques delicados o especiales.
const TRAILER_REP := {"tanker": 40, "reefer": 40, "stock": 40, "carrier": 50, "lowboy": 50}
## Dificultad de la carga: multiplica el XP de la entrega.
const TRAILER_DIFFICULTY := {"dry": 1.0, "deck": 1.05, "tipper": 1.05, "silo": 1.1, "port": 1.1,
	"tanker": 1.3, "reefer": 1.25, "stock": 1.3, "carrier": 1.3, "lowboy": 1.45}
const PREMIUM_BONUS := 1.12
const PREMIUM_COUNT := 3
const PREMIUM_REP := 76

var graph: Dictionary
var trailers: Array
var data: Dictionary = {
	"home": "", "location": "", "slots": 2, "owned": {}, "house": 0, "controls": 0,
	"house_style": 0, "rental": {}, "active": {}, "truck": -1, "sleeper": false, "fuel": -1.0, "fatigue": 0.0, "wear": {},
	"driver_name": "Conductor", "modular_style": -1, "startup_version": 0,
	"xp": -1, "reputation": REP_START
}
var distances: Dictionary = {}

func _init() -> void:
	graph = JSON.parse_string(FileAccess.get_file_as_string(NETWORK))
	trailers = JSON.parse_string(FileAccess.get_file_as_string(TRAILERS))
	for key: String in graph.places:
		distances[key] = []
	for road: Dictionary in graph.roads:
		distances[road.a].append(road)
		var reverse := road.duplicate(true)
		reverse.a = road.b
		reverse.b = road.a
		reverse.line.reverse()
		reverse.reverse = true
		distances[reverse.a].append(reverse)

func restore(saved: Variant) -> void:
	if saved is not Dictionary:
		return
	var saved_home := String(saved.get("home", ""))
	var modular := int(saved.get("modular_style", -1))
	if not saved_home.is_empty() and saved_home not in graph.houses and (modular < 0 or not graph.places.has(saved_home)):
		return
	data.merge(saved, true)
	data.house_style = clampi(int(data.house_style), 0, HOUSE_STYLES.size() - 1)
	data.modular_style = clampi(int(data.modular_style), -1, HouseModels.STYLES.size() - 1)
	data.house = clampi(int(data.house), 0, house_max_level() - 1)
	data.driver_name = String(data.driver_name).strip_edges().left(24)
	if String(data.driver_name).is_empty():
		data.driver_name = "Conductor"
	if data.rental is not Dictionary:
		data.rental = {}
	if not graph.places.has(data.location):
		data.location = data.home
	data.reputation = clampf(float(data.get("reputation", REP_START)), 0.0, 100.0)
	data.xp = int(data.get("xp", -1))

## Guardados anteriores no tenían XP: se parte de entregas*120 y nunca por debajo del antiguo nivel (1 + raíz de entregas).
func migrate_progress(deliveries: int) -> void:
	if int(data.xp) >= 0:
		return
	var old_level := 1 + int(floor(sqrt(float(maxi(0, deliveries)))))
	data.xp = maxi(deliveries * 120, xp_for_level(old_level))

func xp() -> int:
	return maxi(0, int(data.xp))

func level() -> int:
	return level_for_xp(xp())

func reputation() -> float:
	return float(data.reputation)

## XP acumulado para llegar al nivel n (nivel 2 ≈ 2-3 trabajos cortos, nivel 10 ≈ 60 trabajos).
static func xp_for_level(n: int) -> int:
	return 0 if n <= 1 else roundi(250.0 * pow(float(n - 1), 1.8))

static func level_for_xp(points: int) -> int:
	var n := 1
	while n < MAX_LEVEL and points >= xp_for_level(n + 1):
		n += 1
	return n

## Datos para barras y textos: nivel, XP, avance 0..1 dentro del nivel y XP que falta.
static func progress_for_xp(points: int) -> Dictionary:
	var n := level_for_xp(points)
	if n == MAX_LEVEL:
		return {"level": n, "xp": points, "ratio": 1.0, "to_next": 0}
	var floor_xp := xp_for_level(n)
	var next_xp := xp_for_level(n + 1)
	return {"level": n, "xp": points, "ratio": clampf(float(points - floor_xp) / float(next_xp - floor_xp), 0.0, 1.0),
		"to_next": maxi(0, next_xp - points)}

## XP de una entrega: crece con los km y la dificultad de la carga; limpia y a tiempo da bonificación (sin penalización).
static func xp_for_job(km: float, trailer_id: String, units: int, clean: bool, on_time := true) -> int:
	var difficulty: float = float(TRAILER_DIFFICULTY.get(trailer_id, 1.0)) * (1.0 + 0.1 * float(maxi(0, units - 1)))
	var bonus := 1.0 + (0.2 if clean else 0.0) + (0.1 if on_time else 0.0)
	return roundi((50.0 + km * 0.25) * difficulty * bonus)

## Suma el XP de una entrega cobrada. Los regresos vacíos no dan XP. Devuelve el XP ganado.
func award_xp(job: Dictionary, clean := true, on_time := true) -> int:
	if bool(job.get("empty", false)):
		return 0
	var gained := xp_for_job(float(job.get("km", 0.0)), String(job.get("model", {}).get("id", "dry")),
		int(job.get("train", 1)), clean, on_time)
	data.xp = xp() + gained
	return gained

## Reputación: entrega limpia +2..+4 (menos cuanto más alta); daño de carga y choques restan. Devuelve el cambio.
func record_delivery(cargo_damage: float, crashes: int) -> float:
	var damage := clampf(cargo_damage, 0.0, 1.0)
	var delta := 0.0
	if damage <= 0.02 and crashes <= 0:
		var rep := reputation()
		delta = 4.0 if rep < 40.0 else (3.0 if rep < 70.0 else 2.0)
	elif damage > 0.02:
		# Los choques ya restaron en record_crash; aquí solo cuenta la carga dañada.
		delta = -minf(15.0, damage * 20.0)
	_change_reputation(delta)
	return delta

## Choque durante el trabajo: restan más si fue culpa del conductor y con severidad (0..1) alta.
func record_crash(at_fault: bool, severity: float) -> float:
	var weight := clampf(severity, 0.0, 1.0)
	var delta := -(2.0 + weight * 8.0) if at_fault else -(0.5 + weight * 2.0)
	_change_reputation(delta)
	return delta

func _change_reputation(delta: float) -> void:
	data.reputation = clampf(reputation() + delta, 0.0, 100.0)

## Multiplicador de pago por nivel: x0.75 al inicio, x1.30 desde el nivel 11.
static func level_multiplier(level: int) -> float:
	return 0.75 + 0.055 * float(clampi(level - 1, 0, 10))

## Multiplicador por reputación: <30 paga menos, 30..75 normal, hasta x1.10 con reputación alta.
static func reputation_multiplier(rep: float) -> float:
	if rep < REP_LOW:
		return 0.9
	return 1.0 if rep <= REP_HIGH else 1.0 + 0.1 * (rep - REP_HIGH) / (100.0 - REP_HIGH)

static func level_for_distance(km: float) -> int:
	for i in KM_TIERS.size():
		if km <= KM_TIERS[i]:
			return i + 1
	return KM_TIERS.size() + 1

static func reputation_for_distance(km: float) -> int:
	return 60 if km > KM_TIERS[4] else (40 if km > KM_TIERS[3] else 0)

## Estimación de diésel de un viaje (mismo consumo que el juego: 0.23 + masa/216000 l/km a pleno gas).
static func fuel_cost(km: float, mass: float) -> float:
	return km * (0.23 + mass / 216000.0) * DIESEL_PRICE

## Motivo del bloqueo o "" si el encargo está disponible.
func lock_reason(level_needed: int, rep_needed: int) -> String:
	var need_level := level_needed > level()
	var need_rep := float(rep_needed) > reputation()
	if need_level and need_rep:
		return "Requiere nivel %d y reputación %d" % [level_needed, rep_needed]
	if need_level:
		return "Requiere nivel %d" % level_needed
	if need_rep:
		return "Requiere reputación %d" % rep_needed
	return ""

func choose_home(key: String, style := 0) -> bool:
	if not String(data.home).is_empty() or key not in graph.houses or style < 0 or style >= HOUSE_STYLES.size():
		return false
	data.home = key
	data.house_style = style
	data.location = key
	return true

## New modular houses can be placed at any road-connected locality.
func choose_modular_home(key: String, style: int) -> bool:
	if not String(data.home).is_empty() or not graph.places.has(key) or style < 0 or style >= HouseModels.STYLES.size():
		return false
	if not distances.has(key) or distances[key].is_empty():
		return false
	data.home = key
	data.location = key
	data.modular_style = style
	data.house = 0
	data.startup_version = 1
	return true

func at_home() -> bool:
	return data.location == data.home and not String(data.home).is_empty()

func place(key: String) -> Dictionary:
	return graph.places[key]

func name_of(key: String) -> String:
	return str(place(key).name)

func house_list() -> Array:
	return graph.houses.map(func(key: String) -> String:
		return "%s · %s" % [place(key).department, place(key).name])

func truck_key(spec: Dictionary, sleeper: bool) -> String:
	return "%s/%s" % [spec.id, "sleeper" if sleeper else "day"]

func rental_quote(spec: Dictionary, sleeper: bool, model: Dictionary, count: int) -> int:
	var units := clampi(count, 1, 5) if spec.kind == "articulated" else 0
	var truck_key_id := truck_key(spec, sleeper)
	var trailer_id := String(model.id) if units > 0 else ""
	var current: Dictionary = data.rental
	var truck_fee := 0 if data.owned.has(truck_key_id) or current.get("truck_key", "") == truck_key_id else TRUCK_RENT
	var owned := 1 if data.owned.has("trailer/" + trailer_id) else 0
	var existing := int(current.get("count", 0)) if current.get("trailer_id", "") == trailer_id else 0
	return truck_fee + maxi(0, units - maxi(owned, existing)) * int(model.rent)

func truck_price(spec: Dictionary, index: int, sleeper: bool) -> int:
	if spec.kind == "rigid":
		return 130000
	return 258000 + index * 30500 + (28000 if sleeper else 0)

func yard_price() -> int:
	return 5700 + maxi(0, int(data.slots) - 2) * 930

func house_max_level() -> int:
	return HouseModels.LEVELS if int(data.modular_style) >= 0 else 4

func house_level() -> int:
	return int(data.house) + 1

func can_upgrade_house() -> bool:
	var next := house_level() + 1
	return next <= house_max_level() and (int(data.modular_style) < 0
		or ResourceLoader.exists(HouseModels.path(int(data.modular_style), next), "PackedScene"))

func house_price() -> int:
	return 11500 + int(data.house) * 12800

## Dijkstra por km desde `start`; el árbol de rutas mínimas se guarda (la red no cambia en la partida),
## así `offers()` no repite la búsqueda para cada destino.
var _trees: Dictionary = {}

func _tree_from(start: String) -> Dictionary:
	if _trees.has(start):
		return _trees[start]
	var costs := {start: 0.0}
	var prior := {}
	var settled := {}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var best := 0
		for i in range(1, queue.size()):
			if float(costs[queue[i]]) < float(costs[queue[best]]):
				best = i
		var current: String = queue[best]
		queue.remove_at(best)
		if settled.has(current):
			continue
		settled[current] = true
		for road: Dictionary in distances[current]:
			var length: float = float(costs[current]) + float(road.km)
			if length >= float(costs.get(road.b, INF)):
				continue
			costs[road.b] = length
			prior[road.b] = road
			queue.append(road.b)
	_trees[start] = prior
	return prior

func route_between(start: String, target: String) -> Array:
	if start == target or not distances.has(start) or not distances.has(target):
		return []
	var prior := _tree_from(start)
	if not prior.has(target):
		return []
	var route: Array = []
	var cursor := target
	while cursor != start:
		var leg: Dictionary = prior[cursor]
		route.push_front(leg)
		cursor = leg.a
	return route

func offers(spec: Dictionary, sleeper: bool, type: int, load_index: int, count: int) -> Array:
	var articulated: bool = spec.kind == "articulated"
	var model: Dictionary = trailers[type]
	var origin: String = data.location
	var initial := place(origin)
	var options: Array = []
	for target: String in graph.places:
		if target == origin:
			continue
		var endpoint := place(target)
		var legs := route_between(origin, target)
		if legs.is_empty() or (not articulated and legs.size() > 2):
			continue
		var load: Array = model.loads[valid_load_index(model, load_index, origin)] if articulated else ["Hortalizas y lácteos", 3900, "nacional", "verduras"]
		var train := clampi(count, 1, 5) if articulated else 0
		options.append(_contract(spec, sleeper, model, origin, target, initial, endpoint, legs, load, train, false))
	options.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a.km) < float(b.km))
	# Reputación baja: menos encargos (solo los cercanos).
	if reputation() < REP_LOW:
		options = options.filter(func(o: Dictionary) -> bool: return float(o.km) <= KM_TIERS[1])
	options.append_array(_premium_offers(options))
	# Los pueblos aislados y los equipos ya pagados siempre tienen un encargo de recuperación.
	if not options.is_empty() and options.all(func(o: Dictionary) -> bool: return bool(o.locked)):
		var trailer_id := String(model.id)
		var equipped: bool = data.rental.get("trailer_id", "") == trailer_id or data.owned.has("trailer/" + trailer_id)
		if not articulated or equipped or lock_reason(int(TRAILER_LEVEL.get(trailer_id, 1)), int(TRAILER_REP.get(trailer_id, 0))).is_empty():
			var nearest: Dictionary = options[0]
			nearest.level_req = 1
			nearest.rep_req = 0
			nearest.locked = false
			nearest.lock_reason = ""
	if not at_home():
		var home: String = data.home
		var legs := route_between(origin, home)
		if not legs.is_empty():
			options.push_front(_contract(spec, sleeper, model, origin, home, initial,
				place(home), legs, ["Regreso vacío a casa", 0, "regreso", ""], 0, true))
			for i in range(1, options.size()):
				if options[i].target == home:
					options.insert(1, options.pop_at(i))
					break
	return options

## "Contrato preferente": copias mejor pagadas de los viajes más largos ya desbloqueados. Por debajo de 76 se muestra
## una sola como vista previa bloqueada.
func _premium_offers(options: Array) -> Array:
	var open: Array = options.filter(func(o: Dictionary) -> bool: return not bool(o.locked) and float(o.km) >= 100.0)
	open.reverse()
	var unlocked := reputation() >= PREMIUM_REP
	var copies: Array = []
	for o: Dictionary in open.slice(0, PREMIUM_COUNT if unlocked else 1):
		var copy: Dictionary = o.duplicate(true)
		copy.premium = true
		copy.tag = "Contrato preferente"
		copy.pay = roundi(float(o.pay) * PREMIUM_BONUS / 5.0) * 5
		copy.pay_mult = float(o.pay_mult) * PREMIUM_BONUS
		copy.rep_req = PREMIUM_REP
		copy.locked = not unlocked
		copy.lock_reason = "" if unlocked else "Requiere reputación %d" % copy.rep_req
		copies.append(copy)
	return copies

## Índice de carga del remolque que puede recogerse en `place` (el pedido si es válido, si no la siguiente).
func valid_load_index(model: Dictionary, wanted: int, place: String) -> int:
	var count: int = model.loads.size()
	for step in count:
		var index := (wanted + step) % count
		if CargoOrigins.can_load(String(model.loads[index][3]), place):
			return index
	return clampi(wanted, 0, count - 1)

## Tipo de sitio de recogida coherente con la carga: aduana si es importada, planta o campo si es nacional.
func pickup_site(load: Array, place: String) -> String:
	var sites := CargoOrigins.sites_for(String(load[3]), place)
	if sites.is_empty():
		return ""
	var customs: Array[String] = ["aduana"]
	for site in sites:
		if (site in customs) == (load[2] == "importado"):
			return site
	return sites[0]

func _contract(spec: Dictionary, sleeper: bool, model: Dictionary, origin: String, target: String,
		initial: Dictionary, endpoint: Dictionary, legs: Array, load: Array, count: int, empty: bool) -> Dictionary:
	var km := 0.0
	var stops: Array = [origin]
	var polyline: Array = []
	for road: Dictionary in legs:
		km += float(road.km)
		stops.append(road.b)
		polyline.append_array(road.line)
	var own_truck: bool = data.owned.has(truck_key(spec, sleeper))
	var truck_fee := 0 if own_truck or not at_home() else 280 + roundi(km * 0.24)
	var hired_trailers := maxi(0, count - (1 if data.owned.has("trailer/" + String(model.id)) else 0))
	var fee := 0 if empty or not data.rental.is_empty() else truck_fee + hired_trailers * (int(model.rent) + roundi(km * 0.13))
	var units := maxi(1, count)
	var tons := float(load[1]) * 0.001
	var unit_rate := float(model.rate) if count > 0 else 0.61
	# Nivel y reputación escalan la parte por kilómetro; la base fija por carga no cambia (así un viaje corto sigue dejando ganancia).
	var pay_mult := level_multiplier(level()) * reputation_multiplier(reputation())
	var pay := roundi((415.0 * units + km * (3.60 + tons * unit_rate * units) * pay_mult) / 5.0) * 5
	var level_req := level_for_distance(km)
	var rep_req := reputation_for_distance(km)
	if count > 0 and not empty:
		level_req = maxi(level_req, int(TRAILER_LEVEL.get(String(model.id), 1)))
		rep_req = maxi(rep_req, int(TRAILER_REP.get(String(model.id), 0)))
	if empty:
		level_req = 1
		rep_req = 0
	var reason := lock_reason(level_req, rep_req)
	var site := "" if empty else pickup_site(load, origin)
	var origin_name := "Acopio de " + String(initial.name) if site.is_empty() else CargoOrigins.label(site, origin, String(initial.name))
	return {
		"from": origin, "target": target, "vehicle": spec.id, "origin": origin_name, "site": site,
		"destination": ("Casa · " if target == data.home else "") + String(endpoint.name),
		"cargo": load[0], "source": load[2], "cargo_id": load[3], "body": "cold" if count == 0 else model.id,
		"model": model, "train": count, "mass": int(load[1]) * units, "legs": legs, "map": stops, "line": polyline,
		"km": km, "pay": 0 if empty else pay, "rent": fee, "empty": empty,
		"pay_mult": pay_mult, "level_req": level_req, "rep_req": rep_req, "locked": not reason.is_empty(),
		"lock_reason": reason, "premium": false, "tag": ""
	}
