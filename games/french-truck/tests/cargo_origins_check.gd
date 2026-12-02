extends SceneTree
## Coherencia carga-origen: cada oferta sale de un sitio que existe en ese lugar y los contratos fijos también.
const Career = preload("res://games/french-truck/career/haul_career.gd")
const CargoOrigins = preload("res://games/french-truck/career/cargo_origins.gd")
const PickupSites = preload("res://games/french-truck/world/pickup_sites.gd")

var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var career := Career.new()
	var vehicles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/catalog/vehicles.json"))
	var spec: Dictionary = {}
	for candidate: Dictionary in vehicles.vehicles:
		if candidate.kind == "articulated":
			spec = candidate
			break
	var data := CargoOrigins.data()
	for site: String in data.sites:
		_check(PickupSites.visual_known(String(data.sites[site].visual)) or data.sites[site].visual == "depot", "visual known for " + site)
	var offers_checked := 0
	for place: String in career.graph.places:
		if career.distances[place].is_empty():
			continue
		career.data.location = place
		career.data.home = place
		for type in career.trailers.size():
			var model: Dictionary = career.trailers[type]
			# Toda carga tiene al menos un sitio válido en todo el mapa para cada tipo de remolque.
			var index := career.valid_load_index(model, 0, place)
			_check(CargoOrigins.can_load(String(model.loads[index][3]), place), "%s has a loadable cargo for %s" % [place, model.id])
			for wanted in model.loads.size():
				var offers := career.offers(spec, true, type, wanted, 1)
				_check(not offers.is_empty(), "%s/%s has offers" % [place, model.id])
				for offer: Dictionary in offers:
					if bool(offer.empty):
						continue
					offers_checked += 1
					var sites := CargoOrigins.sites_for(String(offer.cargo_id), place)
					_check(String(offer.site) in sites, "%s: %s loads at %s (%s)" % [place, offer.cargo_id, offer.site, offer.origin])
					_check(offer.origin != "" and not String(offer.origin).begins_with("Acopio de "), "specific origin label: " + String(offer.origin))
	# Ejemplos canónicos pedidos: troncos en el monte, grava en el río, cemento en planta.
	_check("forestal" in CargoOrigins.sites_for("madera", "riberalta"), "logs come from a forest camp in Riberalta")
	_check(CargoOrigins.sites_for("madera", "oruro").is_empty(), "no logs in the Altiplano")
	_check(CargoOrigins.sites_for("grava", "tarija")[0] == "ripiera", "gravel comes from a river bed in Tarija")
	_check(CargoOrigins.sites_for("grava", "uyuni")[0] == "cantera", "gravel comes from a quarry in Uyuni")
	_check(CargoOrigins.label("ripiera", "tarija", "Tarija") == "Ripiera del río Guadalquivir", "river label")
	# Contratos fijos.
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string("res://games/french-truck/data/contracts.json"))
	for job: Dictionary in jobs:
		var origin_place := String(job.map[0])
		var sites := CargoOrigins.sites_for(String(job.cargo_key), origin_place)
		_check(String(job.site) in sites, "contract %s: %s is valid at %s" % [job.id, job.site, origin_place])
		var expected := CargoOrigins.label(String(job.site), origin_place, String(career.graph.places[origin_place].name))
		_check(String(job.origin) == expected, "contract %s origin label matches site (%s)" % [job.id, expected])
	print("CARGO ORIGINS · %d ofertas revisadas · %d errores" % [offers_checked, errors.size()])
	for message in errors:
		push_error(message)
	quit(1 if not errors.is_empty() else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
