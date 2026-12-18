extends RefCounted

const Naming = preload("naming.gd")

const HINT_MEMBER := "HintString"

static func get_outputs() -> Array:
	var classes: Array = [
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
	]

	var outputs: Array = [
		{
			"file": "anvil.gd",
			"class_name": "Anvil",
			"classes": classes,
		},
	]

	if _has_csharp_project():
		outputs.append({
			"file": "Anvil.g.cs",
			"namespace": "Anvil",
			"classes": classes,
		})

	return outputs

static func _has_csharp_project() -> bool:
	var root := DirAccess.open("res://")
	if root == null:
		return false

	for file in root.get_files():
		if file.get_extension().to_lower() == "csproj":
			return true

	return false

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
		push_warning("Anvil: skipped %s '%s' (no valid identifier)." % [kind, raw_name])
		return ""
		
	if identifier == type_name:
		identifier += "_"
		push_warning("Anvil: %s '%s' collides with '%s'; using '%s'." % [kind, raw_name, type_name, identifier])

	if used.has(identifier):
		push_warning("Anvil: skipped duplicate %s '%s' (identifier '%s')." % [kind, raw_name, identifier])
		return ""

	used[identifier] = true
	return identifier
