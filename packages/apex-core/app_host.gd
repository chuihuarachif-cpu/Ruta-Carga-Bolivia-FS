extends Node3D
## Loads an app profile and mounts an existing Apex mode without copying it.

const AppProfile = preload("res://packages/apex-core/app_profile.gd")

@export_file("*.json") var profile_path := ""
@export var gameplay_scene: PackedScene

func _ready() -> void:
	var result := AppProfile.load_profile(profile_path)
	if not result["ok"]:
		push_error("French app could not start: %s" % result["error"])
		return
	if gameplay_scene == null:
		push_error("French app profile has no gameplay scene: %s" % profile_path)
		return
	var profile: Dictionary = result["profile"]
	set_meta("app_id", profile["app_id"])
	set_meta("android_application_id", profile["android_application_id"])
	DisplayServer.window_set_title(String(profile["display_name"]))
	add_child(gameplay_scene.instantiate())
