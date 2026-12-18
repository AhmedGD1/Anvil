@tool
extends EditorPlugin

const Generator = preload("src/generator.gd")

const MENU_LABEL := "Generate Anvil IDs"
const DEBOUNCE_SECONDS := 1.0

var _timer: Timer

func _enter_tree() -> void:
	_timer = Timer.new()

	_timer.one_shot = true
	_timer.wait_time = DEBOUNCE_SECONDS
	_timer.timeout.connect(_generate)
	add_child(_timer)

	ProjectSettings.settings_changed.connect(_schedule)
	add_tool_menu_item(MENU_LABEL, _generate)

	_schedule()

func _exit_tree() -> void:
	if ProjectSettings.settings_changed.is_connected(_schedule):
		ProjectSettings.settings_changed.disconnect(_schedule)

	remove_tool_menu_item(MENU_LABEL)

	_timer.stop()
	_timer.queue_free()

func _schedule() -> void:
	_timer.start()

func _generate() -> void:
	Generator.generate(get_script().resource_path.get_base_dir())
