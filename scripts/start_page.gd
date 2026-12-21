extends Node2D

const MAIN_SCENE: String = "res://scenes/main.tscn"
const SANDBOX_SCENE: String = "res://scenes/combat_sandbox.tscn"
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
var settings_menu: SettingsMenu
var loading: bool = false

@onready var loading_bar: ProgressBar = $"Loading Bar"
@onready var filler_text: Label = $%FillerText

## Connect the existing Settings button and keep the unimplemented Saves button disabled.
func _ready() -> void:
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	add_child(settings_menu)
	$Button2.pressed.connect(settings_menu.show_menu)
	$Button3.disabled = true


## Start loading the ordinary campaign.
func _on_button_pressed() -> void:
	_load_scene(MAIN_SCENE)


## Start loading the isolated combat sandbox.
func _on_sandbox_pressed() -> void:
	_load_scene(SANDBOX_SCENE)


## Load the selected gameplay scene once, disabling both navigation buttons during loading.
func _load_scene(scene_path: String) -> void:
	if loading or settings_menu.open:
		return
	loading = true
	$Button.disabled = true
	$SandboxButton.disabled = true
	$Button2.disabled = true
	settings_menu.blocked = true
	loading_bar.visible = true
	loading_bar.value = 0.0
	filler_text.text = "Preparing ship..."

	var request_error: int = ResourceLoader.load_threaded_request(scene_path)
	if request_error != OK:
		_fail_loading("Could not start loading the game.")
		return

	var progress: Array = []
	var load_status: int = ResourceLoader.load_threaded_get_status(scene_path, progress)
	while load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if !progress.is_empty():
			loading_bar.value = clampf(float(progress[0]) * loading_bar.max_value, 0.0, loading_bar.max_value)
		await get_tree().process_frame
		load_status = ResourceLoader.load_threaded_get_status(scene_path, progress)

	if load_status == ResourceLoader.THREAD_LOAD_LOADED:
		var scene: PackedScene = ResourceLoader.load_threaded_get(scene_path) as PackedScene
		if scene != null:
			loading_bar.value = loading_bar.max_value
			Wavecontrol.reset_run()
			Modecontrol.reset_run()
			Shopcontrol.reset_run()
			if get_tree().change_scene_to_packed(scene) == OK:
				return

	_fail_loading("Unable to load the selected game scene.")

## Report a loading error and restore the button and loading state for retry.
func _fail_loading(message: String) -> void:
	push_error(message)
	filler_text.text = "Loading failed"
	$Button.disabled = false
	$SandboxButton.disabled = false
	$Button2.disabled = false
	settings_menu.blocked = false
	loading = false
