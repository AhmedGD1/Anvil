@tool
extends EditorPlugin

const Generator = preload("src/generator.gd")

const MENU_LABEL := "Generate Anvil IDs"
const DEBOUNCE_SECONDS := 1.0

var _timer: Timer
var _filesystem: EditorFileSystem

func _enter_tree() -> void:
	_timer = Timer.new()

	_timer.one_shot = true
	_timer.wait_time = DEBOUNCE_SECONDS
	_timer.timeout.connect(_generate)
	add_child(_timer)

	_filesystem = EditorInterface.get_resource_filesystem()
	if _filesystem != null:
		_filesystem.filesystem_changed.connect(_schedule)

	ProjectSettings.settings_changed.connect(_schedule)
	add_tool_menu_item(MENU_LABEL, _generate)

	_schedule()

func _exit_tree() -> void:
	if ProjectSettings.settings_changed.is_connected(_schedule):
		ProjectSettings.settings_changed.disconnect(_schedule)

	if is_instance_valid(_filesystem) and _filesystem.filesystem_changed.is_connected(_schedule):
		_filesystem.filesystem_changed.disconnect(_schedule)

	remove_tool_menu_item(MENU_LABEL)

	_timer.stop()
	_timer.queue_free()

func _schedule() -> void:
	_timer.start()

func _generate() -> void:
	if is_instance_valid(_filesystem) and _filesystem.is_scanning():
		_schedule()
		return

	Generator.generate(get_script().resource_path.get_base_dir())
