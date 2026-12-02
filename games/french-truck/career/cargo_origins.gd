extends RefCounted
## Dónde se carga cada mercancía en Bolivia: tipo de sitio de recogida por lugar (data/cargo_origins.json).

const PATH := "res://games/french-truck/data/cargo_origins.json"

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data

## Tipos de sitio válidos (en orden de preferencia) para cargar `cargo` en `place`.
static func sites_for(cargo: String, place: String) -> Array[String]:
	var found: Array[String] = []
	var entry: Variant = data().cargo.get(cargo)
	if entry == null:
		return found
	for rule: Dictionary in entry.rules:
		var places: Variant = rule.places
		var listed: bool = places is String or place in places
		if listed and place not in rule.get("except", []):
			found.append(String(rule.site))
	var fallback := String(entry.fallback)
	if not fallback.is_empty() and fallback not in found:
		found.append(fallback)
	return found

static func can_load(cargo: String, place: String) -> bool:
	return not sites_for(cargo, place).is_empty()

static func visual(site: String) -> String:
	return String(data().sites.get(site, {}).get("visual", "depot"))

## Nombre del sitio, p. ej. "Campamento forestal de Riberalta" o "Ripiera del río Beni".
static func label(site: String, place_key: String, place_name: String) -> String:
	var template := String(data().sites.get(site, {}).get("label", "Depósito de %s"))
	if "%r" in template:
		return template.replace("%r", String(data().rivers.get(place_key, place_name)))
	return template % place_name
