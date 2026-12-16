extends RefCounted

const Naming = preload("naming.gd")

const HINT_MEMBER := "HintString"

static func get_outputs() -> Array:
	return [
		{
			"file": "Anvil.g.cs",
			"namespace": "Anvil",
			"classes": [
				_global_groups(),
				_input_actions(),
				_audio_buses(),
				_bitmask_class("PhysicsLayers2D", "layer_names/2d_physics/", 32, "physics layer"),
				_bitmask_class("PhysicsLayers3D", "layer_names/3d_physics/", 32, "physics layer"),
				_bitmask_class("RenderLayers2D", "layer_names/2d_render/", 20, "render layer"),
				_bitmask_class("RenderLayers3D", "layer_names/3d_render/", 20, "render layer"),
				_bitmask_class("NavigationLayers2D", "layer_names/2d_navigation/", 32, "navigation layer"),
				_bitmask_class("NavigationLayers3D", "layer_names/3d_navigation/", 32, "navigation layer"),
				_bitmask_class("AvoidanceLayers", "layer_names/avoidance/", 32, "avoidance layer"),
			],
		},
		{
			"file": "UidMap.g.cs",
			"namespace": "Anvil",
			"classes": [
				_resource_uids(),
			],
		},
	]

static func _global_groups() -> Dictionary:
	return _string_class("GlobalGroups", _names_with_prefix("global_group/"), "global group")

static func _input_actions() -> Dictionary:
	var names: Array[String] = []
	for action in _names_with_prefix("input/"):
		if not action.begins_with("ui_"):
			names.append(action)
	return _string_class("InputActions", names, "input action")

static func _audio_buses() -> Dictionary:
	var names: Array[String] = []
	for i in AudioServer.get_bus_count():
		names.append(AudioServer.get_bus_name(i))
	return _string_class("AudioBuses", names, "audio bus")

static func _bitmask_class(type_name: String, prefix: String, layer_count: int, kind: String) -> Dictionary:
	var used := _new_scope()
	var members: Array = []

	for layer in range(1, layer_count + 1):
		var setting := "%slayer_%d" % [prefix, layer]
		if not ProjectSettings.has_setting(setting):
			continue

		var layer_name := str(ProjectSettings.get_setting(setting)).strip_edges()
		if layer_name.is_empty():
			continue

		var identifier := _claim(used, type_name, layer_name, kind)
		if identifier.is_empty():
			continue

		members.append({"name": identifier, "type": "uint", "value": 1 << (layer - 1)})

	return {"name": type_name, "members": members}


static func _string_class(type_name: String, raw_names: Array[String], kind: String) -> Dictionary:
	var used := _new_scope()
	var members: Array = []
	var hint := PackedStringArray()

	raw_names.sort()

	for raw_name in raw_names:
		var identifier := _claim(used, type_name, raw_name, kind)
		if identifier.is_empty():
			continue

		members.append({"name": identifier, "type": "string", "value": raw_name})

		if raw_name.contains(","):
			push_warning("Anvil: %s '%s' contains a comma and is excluded from HintString." % [kind, raw_name])
		else:
			hint.append(raw_name)

	return {"name": type_name, "members": members, "hint": hint}

static func _names_with_prefix(prefix: String) -> Array[String]:
	var names: Array[String] = []

	for entry in ProjectSettings.get_property_list():
		var setting := str(entry.get("name", ""))
		if not setting.begins_with(prefix):
			continue

		var name := setting.trim_prefix(prefix)
		if not name.is_empty():
			names.append(name)

	return names

static func _new_scope() -> Dictionary:
	return {HINT_MEMBER: true}

static func _claim(used: Dictionary, type_name: String, raw_name: String, kind: String) -> String:
	var identifier := Naming.to_identifier(raw_name)
	if identifier.is_empty():
		push_warning("Anvil: skipped %s '%s' (no valid C# identifier)." % [kind, raw_name])
		return ""
		
	if identifier == type_name:
		identifier += "_"
		push_warning("Anvil: %s '%s' collides with '%s'; using '%s'." % [kind, raw_name, type_name, identifier])

	if used.has(identifier):
		push_warning("Anvil: skipped duplicate %s '%s' (identifier '%s')." % [kind, raw_name, identifier])
		return ""

	used[identifier] = true
	return identifier

static func _resource_uids() -> Dictionary:
	var extensions := PackedStringArray(["tscn", "res", "tres", "gdshader"])
	var entries: Array[Dictionary] = []
	var missing: Array[String] = []

	for path in _project_files():
		if not extensions.has(path.get_extension().to_lower()):
			continue

		var uid := _uid_text(path)
		if uid.is_empty():
			missing.append(path)
			continue

		entries.append({"path": path, "uid": uid})

	if not missing.is_empty():
		push_warning("Anvil: %d resource(s) have no UID and were skipped: %s" % [missing.size(), ", ".join(missing)])

	entries.sort_custom(func(a, b): return a["path"] < b["path"])

	var used: Dictionary = {}
	var members: Array = []
	for entry in entries:
		var identifier := _claim_path(used, "UidMap", entry["path"], "resource")
		if identifier.is_empty():
			continue
		members.append({"name": identifier, "type": "string", "value": entry["uid"]})

	return {"name": "UidMap", "members": members}

static func _project_files() -> Array[String]:
	var files: Array[String] = []
	if not Engine.is_editor_hint():
		return files

	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem == null:
		return files

	var root := filesystem.get_filesystem()
	if root != null:
		_collect_files(root, files)

	return files

static func _collect_files(directory: EditorFileSystemDirectory, files: Array[String]) -> void:
	for index in directory.get_file_count():
		files.append(directory.get_file_path(index))

	for index in directory.get_subdir_count():
		_collect_files(directory.get_subdir(index), files)

static func _uid_text(path: String) -> String:
	var id := ResourceLoader.get_resource_uid(path)
	if id == ResourceUID.INVALID_ID:
		return ""
	return ResourceUID.id_to_text(id)

static func _claim_path(used: Dictionary, type_name: String, path: String, kind: String) -> String:
	var identifier := Naming.to_identifier(path.get_file().get_basename())
	if identifier.is_empty():
		push_error("Anvil: skipped %s '%s' (no valid C# identifier)." % [kind, path])
		return ""

	if identifier == type_name:
		push_error("Anvil: skipped %s '%s' (name '%s' collides with its class)." % [kind, path, identifier])
		return ""

	if used.has(identifier):
		push_error("Anvil: skipped %s '%s' (name '%s' is already used by '%s'); rename one of them." % [kind, path, identifier, used[identifier]])
		return ""

	used[identifier] = path
	return identifier
