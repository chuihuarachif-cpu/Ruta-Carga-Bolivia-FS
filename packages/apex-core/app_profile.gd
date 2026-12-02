extends RefCounted
## Shared loader for app-owned FRENCH profiles, mode lists, and vehicle catalogs.

const REQUIRED_FIELDS := [
	"schema_version", "app_id", "display_name", "android_application_id",
	"version_name", "version_code", "runtime", "catalog", "modes", "save",
	"graphics", "world", "gameplay_scope",
]

static func load_profile(profile_path: String) -> Dictionary:
	var profile: Dictionary = _read_json(profile_path)
	if profile.is_empty():
		return _failure("Profile is missing or invalid JSON: %s" % profile_path)
	for field in REQUIRED_FIELDS:
		if not profile.has(field):
			return _failure("Profile %s is missing '%s'" % [profile_path, field])
	if int(profile["schema_version"]) != 1:
		return _failure("Unsupported profile schema in %s" % profile_path)
	if not _matches(String(profile["app_id"]), "^[a-z0-9]+(?:-[a-z0-9]+)*$"):
		return _failure("Invalid app_id in %s" % profile_path)
	if not _matches(String(profile["android_application_id"]), "^[a-z][a-z0-9_]*(?:\\.[a-z][a-z0-9_]*)+$"):
		return _failure("Invalid Android application ID in %s" % profile_path)

	var profile_dir := profile_path.get_base_dir()
	for key in ["catalog", "modes"]:
		var relative_path := String(profile[key])
		if relative_path.is_absolute_path() or relative_path.begins_with("res://") or relative_path.contains(".."):
			return _failure("Profile path '%s' must be a safe profile-relative path" % key)
		var data_path := profile_dir.path_join(relative_path)
		var referenced: Dictionary = _read_json(data_path)
		if referenced.is_empty():
			return _failure("Referenced %s file is missing or invalid: %s" % [key, data_path])
		if String(referenced.get("app_id", "")) != String(profile["app_id"]):
			return _failure("App ID mismatch between %s and %s" % [profile_path, data_path])

	return {"ok": true, "profile": profile, "error": ""}

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}

static func _matches(value: String, pattern: String) -> bool:
	var regex := RegEx.new()
	if regex.compile(pattern) != OK:
		return false
	return regex.search(value) != null

static func _failure(message: String) -> Dictionary:
	return {"ok": false, "profile": {}, "error": message}
