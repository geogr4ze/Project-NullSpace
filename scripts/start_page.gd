extends Node2D

const MAIN_SCENE: String = "res://scenes/main.tscn"
const SANDBOX_SCENE: String = "res://scenes/combat_sandbox.tscn"
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
var settings_menu: SettingsMenu
var loading: bool = false
var campaign_menu: CanvasLayer
var navigation_tween: Tween
const CampaignMenu = preload("res://scripts/campaign_menu.gd")

@onready var loading_bar: ProgressBar = $"Loading Bar"
@onready var filler_text: Label = $%FillerText

## Connect settings and the three-slot campaign selector.
func _ready() -> void:
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	add_child(settings_menu)
	get_viewport().size_changed.connect(_layout_home)
	_layout_home()
	$Button3.pressed.connect(_open_campaign_menu)


## Resume the last valid opened save, falling back to the selector if none is resumable.
func _on_button_pressed() -> void:
	if loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	var slot: int = Savecontrol.last_opened_slot()
	if slot > 0 and Savecontrol.select_slot(slot):
		_load_campaign(slot)
	else:
		_open_campaign_menu()

## Open one modal campaign selector unless another screen is already active.
func _open_campaign_menu() -> void:
	if loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	campaign_menu = CampaignMenu.new()
	add_child(campaign_menu)
	campaign_menu.slot_selected.connect(_load_campaign)
	campaign_menu.dismissed.connect(_show_home_navigation)
	_set_navigation_visible(false)

## Load the chosen campaign after the slot has been selected.
func _load_campaign(_slot: int) -> void:
	_load_scene(MAIN_SCENE)


## Start loading the isolated combat sandbox.
func _on_sandbox_pressed() -> void:
	Savecontrol.clear_session()
	_load_scene(SANDBOX_SCENE)


## Load the selected gameplay scene once, disabling both navigation buttons during loading.
func _load_scene(scene_path: String) -> void:
	if loading or settings_menu.open:
		return
	loading = true
	_set_navigation_visible(false)
	settings_menu.blocked = true
	settings_menu._layout_gear()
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
	loading_bar.hide()
	$Button.disabled = false
	$SandboxButton.disabled = false
	$Button3.disabled = false
	settings_menu.blocked = false
	loading = false
	_show_home_navigation()
	settings_menu._layout_gear()

	
## Center navigation over the shared space backdrop at every viewport size.
func _layout_home() -> void:
	var size: Vector2 = get_viewport_rect().size
	var fit: float = minf(1.0, minf(size.x / 900.0, size.y / 600.0))
	loading_bar.size = Vector2(minf(size.x * 0.8, 1000.0), 42.0)
	loading_bar.position = (size - loading_bar.size) * 0.5
	filler_text.size.x = loading_bar.size.x
	var buttons: Array[Button] = [$Button, $SandboxButton, $Button3]
	for index: int in buttons.size():
		var button: Button = buttons[index]
		button.theme = CampaignMenu.menu_theme()
		button.size = Vector2(300, 60) * fit
		button.position = Vector2((size.x - button.size.x) * 0.5,
			size.y * 0.53 + index * 78.0 * fit)
		button.z_index = 1

## Fade the menu buttons as the save page opens or closes, without changing the background.
func _set_navigation_visible(shown: bool) -> void:
	if navigation_tween != null and navigation_tween.is_valid():
		navigation_tween.kill()
	navigation_tween = create_tween().set_parallel()
	for button: Button in [$Button, $SandboxButton, $Button3]:
		button.disabled = not shown
		navigation_tween.tween_property(button, "modulate:a", 1.0 if shown else 0.0, 0.18)

## Restore the home navigation after dismissing the save page or a failed load.
func _show_home_navigation() -> void:
	_set_navigation_visible(true)
