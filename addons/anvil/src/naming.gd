extends RefCounted

static func to_identifier(raw: String) -> String:
	var value := raw.strip_edges().to_pascal_case()
	var identifier := ""

	for character in value:
		if _is_identifier_character(character):
			identifier += character

	if identifier.is_empty():
		return ""

	if identifier[0] in "0123456789":
		identifier = "_" + identifier
	return identifier

static func to_constant_case(identifier: String) -> String:
	return identifier.to_snake_case().to_upper()

static func escape(value: String) -> String:
	return value.c_escape()

static func _is_identifier_character(character: String) -> bool:
	if character == "_":
		return true
	if character >= "a" and character <= "z":
		return true
	if character >= "A" and character <= "Z":
		return true
	return character >= "0" and character <= "9"
