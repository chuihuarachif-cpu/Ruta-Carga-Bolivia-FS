extends SceneTree
## Progresión: XP real y nivel, reputación, bloqueo de encargos y economía del nivel 1.

const Career = preload("res://games/french-truck/career/haul_career.gd")
const UI = preload("res://games/french-truck/ui/ui_theme.gd")

var failures: Array[String] = []
var assertions := 0

func _initialize() -> void:
	call_deferred("_run")

func _fresh(home := "san_lorenzo") -> RefCounted:
	var career: RefCounted = Career.new()
	career.choose_home(home, 0)
	return career

func _run() -> void:
	var spec := {"id": "t", "kind": "articulated"}
	# --- Curva de nivel ---
	_check(Career.level_for_xp(0) == 1 and Career.level_for_xp(Career.xp_for_level(2) - 1) == 1 and Career.level_for_xp(Career.xp_for_level(2)) == 2, "umbral del nivel 2")
	var previous := 0
	var monotonic := true
	for n in range(2, 30):
		monotonic = monotonic and Career.xp_for_level(n) > previous
		previous = Career.xp_for_level(n)
		_check(Career.level_for_xp(previous) == n, "nivel %d empieza en su XP" % n)
	_check(monotonic, "la curva es creciente")
	var career: RefCounted = _fresh()
	var short_job := _offer(career.offers(spec, true, 0, 0, 1), "el_puente")
	_check(not short_job.is_empty(), "hay un encargo corto")
	var gain := Career.xp_for_job(float(short_job.km), "dry", 1, true)
	_check(gain > 0 and gain * 3 >= Career.xp_for_level(2) and gain < Career.xp_for_level(2), "nivel 2 tras 2-3 trabajos cortos (%d XP por trabajo, hace falta %d)" % [gain, Career.xp_for_level(2)])
	# Simulación de carrera: trabajos de distancia creciente según el nivel permitido.
	var sim: RefCounted = _fresh()
	var jobs := 0
	while sim.level() < 10 and jobs < 200:
		var reach := float(Career.KM_TIERS[sim.level() - 1]) if sim.level() <= Career.KM_TIERS.size() else 1000.0
		sim.award_xp({"km": reach * 0.55, "model": {"id": "dry"}, "train": 1, "empty": false}, true)
		jobs += 1
	_check(jobs >= 40 and jobs <= 80, "nivel 10 tras ~60 trabajos (%d)" % jobs)
	_check(Career.xp_for_job(300.0, "dry", 1, true) > Career.xp_for_job(300.0, "dry", 1, false)
		and Career.xp_for_job(300.0, "dry", 1, false) > Career.xp_for_job(300.0, "dry", 1, false, false), "limpio y a tiempo dan bonificación")
	_check(Career.xp_for_job(300.0, "lowboy", 1, true) > Career.xp_for_job(300.0, "dry", 1, true)
		and Career.xp_for_job(600.0, "dry", 1, true) > Career.xp_for_job(300.0, "dry", 1, true), "más km y carga difícil dan más XP")
	_check(career.award_xp({"km": 100.0, "empty": true}) == 0, "el regreso vacío no da XP")
	var grade := UI.progress(Career.xp_for_level(3) + 10)
	_check(int(grade.level) == 3 and float(grade.ratio) > 0.0 and float(grade.ratio) < 0.1 and int(grade.to_next) > 0, "UI.progress usa el XP real")
	var capped_grade := UI.progress(Career.xp_for_level(Career.MAX_LEVEL))
	_check(capped_grade.ratio == 1.0 and capped_grade.to_next == 0, "la barra del nivel máximo queda completa")
	# --- Migración y partidas viejas ---
	for d in [0, 1, 4, 9, 25, 81, 144]:
		var old: RefCounted = _fresh()
		old.restore({"home": "san_lorenzo", "location": "san_lorenzo"})
		_check(int(old.data.xp) == -1 and old.level() == 1 and is_equal_approx(old.reputation(), 50.0), "guardado sin XP/reputación (%d)" % d)
		old.migrate_progress(d)
		var old_level := 1 + int(floor(sqrt(float(d))))
		_check(old.xp() >= d * 120 and old.level() >= old_level, "migración no pierde progreso: %d entregas, nivel viejo %d, nuevo %d" % [d, old_level, old.level()])
		old.migrate_progress(d + 50)
		_check(old.xp() >= d * 120 and old.xp() < (d + 50) * 120 + 1, "la migración solo ocurre una vez")
	var saved: RefCounted = _fresh()
	saved.data.xp = 777
	saved.data.reputation = 64.0
	var loaded: RefCounted = Career.new()
	loaded.restore(JSON.parse_string(JSON.stringify(saved.data)))
	loaded.migrate_progress(99)
	_check(loaded.xp() == 777 and is_equal_approx(loaded.reputation(), 64.0), "XP y reputación guardados se conservan")
	var corrupt: RefCounted = Career.new()
	corrupt.restore({"home": "san_lorenzo", "location": "san_lorenzo", "reputation": 900.0})
	_check(is_equal_approx(corrupt.reputation(), 100.0), "reputación limitada a 0..100")
	# --- Reputación ---
	var rep: RefCounted = _fresh()
	_check(is_equal_approx(rep.reputation(), 50.0), "reputación inicial 50")
	var delta: float = rep.record_delivery(0.0, 0)
	_check(delta >= 2.0 and delta <= 4.0 and is_equal_approx(rep.reputation(), 50.0 + delta), "entrega limpia suma 2..4")
	var before: float = rep.reputation()
	rep.record_delivery(0.30, 0)
	_check(rep.reputation() < before - 3.0, "carga dañada resta")
	before = rep.reputation()
	rep.record_delivery(0.0, 2)
	_check(is_equal_approx(rep.reputation(), before), "con choques no hay bonus (ya restó record_crash)")
	var fault: RefCounted = _fresh()
	var innocent: RefCounted = _fresh()
	fault.record_crash(true, 0.5)
	innocent.record_crash(false, 0.5)
	_check(fault.reputation() < innocent.reputation() and innocent.reputation() < 50.0, "choque culpable resta más que el ajeno")
	for i in 60:
		fault.record_crash(true, 1.0)
	_check(is_equal_approx(fault.reputation(), 0.0), "reputación no baja de 0")
	for i in 60:
		fault.record_delivery(0.0, 0)
	_check(is_equal_approx(fault.reputation(), 100.0), "reputación no pasa de 100")
	# --- Bloqueo por nivel ---
	var l1: RefCounted = _fresh()
	var offers: Array = l1.offers(spec, true, 0, 0, 1)
	var open_count := 0
	var worst_open := 0.0
	var far_locked := 0
	for o: Dictionary in offers:
		if o.empty:
			continue
		if not o.locked:
			open_count += 1
			worst_open = maxf(worst_open, float(o.km))
		elif float(o.km) > 250.0 and not bool(o.premium):
			far_locked += 1
			_check(String(o.lock_reason).begins_with("Requiere nivel"), "motivo de bloqueo: " + String(o.lock_reason))
	_check(open_count >= 2 and worst_open <= 250.0 and far_locked > 15, "nivel 1: %d abiertos hasta %.0f km, %d lejanos bloqueados" % [open_count, worst_open, far_locked])
	for home: String in l1.graph.places:
		var local := Career.new()
		if local.choose_modular_home(home, 0):
			_check(not _first_job(local, spec, 0, 1).is_empty(), "nivel 1 tiene carga básica en " + home)
	var recovery := Career.new()
	recovery.choose_home("san_lorenzo")
	recovery.data.owned["trailer/reefer"] = {}
	var recovery_offers := recovery.offers(spec, true, 1, 0, 1)
	_check(not recovery_offers[0].locked and recovery_offers[1].locked, "un remolque propio bloqueado tiene una sola oferta de recuperación")
	recovery.data.owned.clear()
	recovery.data.rental.trailer_id = "reefer"
	_check(not _first_job(recovery, spec, 1, 1).is_empty(), "un remolque ya rentado tiene una oferta de recuperación")
	for i in l1.trailers.size():
		var id := String(l1.trailers[i].id)
		var tr: Array = l1.offers(spec, true, i, 0, 1)
		var near_locked: bool = _offer(tr, "tarija").locked
		_check(near_locked == (int(Career.TRAILER_LEVEL[id]) > 1 or int(Career.TRAILER_REP.get(id, 0)) > 50), "remolque %s %s en nivel 1" % [id, "bloqueado" if near_locked else "disponible"])
	_check(int(Career.TRAILER_LEVEL["dry"]) == 1 and int(Career.TRAILER_LEVEL["deck"]) == 1 and int(Career.TRAILER_LEVEL["tipper"]) == 1, "básicos desde el nivel 1")
	var tanker := _offer(l1.offers(spec, true, 3, 0, 1), "tarija")
	_check(tanker.locked and String(tanker.lock_reason).contains("nivel 4"), "cisterna pide nivel 4: " + String(tanker.lock_reason))
	var high: RefCounted = _fresh()
	high.data.xp = Career.xp_for_level(8)
	high.data.reputation = 80.0
	var all_open := true
	for o: Dictionary in high.offers(spec, true, 0, 0, 1):
		all_open = all_open and (not o.locked or bool(o.premium) or int(o.level_req) > 8 or int(o.rep_req) > 80)
	_check(all_open, "nivel 8 con reputación alta desbloquea las rutas medias")
	var rep_lock: RefCounted = _fresh()
	rep_lock.data.xp = Career.xp_for_level(8)
	rep_lock.data.reputation = 35.0
	var needs_rep := false
	for o: Dictionary in rep_lock.offers(spec, true, 0, 0, 1):
		needs_rep = needs_rep or String(o.lock_reason).contains("reputación")
	_check(needs_rep, "reputación insuficiente muestra 'Requiere reputación N'")
	# --- Pago ---
	var pay1 := _pay(_fresh(), spec, "camargo")
	var rich: RefCounted = _fresh()
	rich.data.xp = Career.xp_for_level(11)
	rich.data.reputation = 100.0
	var pay2 := _pay(rich, spec, "camargo")
	var poor: RefCounted = _fresh()
	poor.data.reputation = 10.0
	var pay3 := _pay(poor, spec, "camargo")
	_check(pay2 > pay1 * 1.4 and pay3 < pay1, "pago crece con nivel/reputación y baja con mala reputación (%d / %d / %d)" % [pay3, pay1, pay2])
	_check(Career.level_multiplier(1) == 0.75 and Career.level_multiplier(11) * Career.reputation_multiplier(100.0) * Career.PREMIUM_BONUS <= 1.61, "multiplicadores entre x0.75 y x1.6")
	var low_rep: Array = poor.offers(spec, true, 0, 0, 1)
	var capped := true
	for o: Dictionary in low_rep:
		capped = capped and float(o.km) <= 400.0
	_check(capped and low_rep.size() < offers.size(), "reputación baja reduce los encargos (%d vs %d)" % [low_rep.size(), offers.size()])
	var preferred: RefCounted = _fresh()
	preferred.data.xp = Career.xp_for_level(4)
	preferred.data.reputation = 90.0
	var premiums := 0
	for o: Dictionary in preferred.offers(spec, true, 0, 0, 1):
		if o.premium:
			premiums += 1
			_check(not o.locked and o.tag == "Contrato preferente", "contrato preferente disponible")
	_check(premiums == Career.PREMIUM_COUNT, "reputación > 75 agrega %d contratos preferentes (%d)" % [Career.PREMIUM_COUNT, premiums])
	var preview := 0
	for o: Dictionary in l1.offers(spec, true, 0, 0, 1):
		if o.premium:
			preview += 1
			_check(o.locked and String(o.lock_reason).contains("reputación 76"), "vista previa bloqueada del contrato preferente")
	_check(preview == 1, "reputación media muestra una vista previa")
	l1.data.reputation = 75.9
	var fractional: Array = l1.offers(spec, true, 0, 0, 1).filter(func(o: Dictionary) -> bool: return bool(o.premium))
	_check(fractional.size() == 1 and fractional[0].locked and UI.reputation_label(75.9).contains("75/100"),
		"la reputación fraccionaria por debajo de 76 no desbloquea contratos preferentes")
	# --- Economía del nivel 1: pago - diésel - alquiler > 0 ---
	var econ: RefCounted = _fresh()
	var worst := 1.0e9
	var checked := 0
	var dry_model: Dictionary = econ.trailers[0]
	for o: Dictionary in econ.offers(spec, true, 0, 0, 1):
		if o.empty or o.locked or o.premium:
			continue
		var mass := 9000.0 + float(dry_model.tare) + float(o.mass)
		var profit := float(o.pay) - Career.fuel_cost(float(o.km), mass) - float(o.rent)
		worst = minf(worst, profit)
		checked += 1
		_check(profit > 0.0, "trabajo de nivel 1 a %s deja ganancia (%.0f Bs, %.0f km, pago %d, alquiler %d)" % [o.target, profit, o.km, o.pay, o.rent])
	_check(checked >= 2 and Career.START_BALANCE == 2400, "economía de nivel 1 verificada en %d trabajos (peor ganancia %.0f Bs)" % [checked, worst])
	print("PROGRESSION nivel1: %d trabajos, peor ganancia %.0f Bs · nivel 10 en %d trabajos" % [checked, worst, jobs])
	for message in failures:
		push_error(message)
	print("PROGRESSION: ", "PASS" if failures.is_empty() else "FAIL", " · %d checks · %d errors" % [assertions, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _first_job(career: RefCounted, spec: Dictionary, type: int, count: int) -> Dictionary:
	for o: Dictionary in career.offers(spec, true, type, 0, count):
		if not o.empty and not o.locked:
			return o
	return {}

func _offer(options: Array, target: String) -> Dictionary:
	for o: Dictionary in options:
		if o.target == target and not o.empty and not o.premium:
			return o
	return {}

func _pay(career: RefCounted, spec: Dictionary, target: String) -> int:
	return int(_offer(career.offers(spec, true, 0, 0, 1), target).pay)

func _check(passed: bool, note: String) -> void:
	assertions += 1
	if not passed:
		failures.append(note)
