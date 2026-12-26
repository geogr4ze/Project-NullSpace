extends Node2D

const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const PROLOGUE_SCENE: String = "res://scenes/campaign_prologue.tscn"
const TUTORIAL_SCENE: String = "res://scenes/tutorial.tscn"
var tutorial_button: Button

const MAIN_SCENE: String = "res://scenes/main.tscn"
const SANDBOX_SCENE: String = "res://scenes/combat_sandbox.tscn"
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
var settings_menu: SettingsMenu
var loading: bool = false
var campaign_menu: CanvasLayer
var navigation_tween: Tween
var startup_running: bool = false
var startup_fraction: float = 1.0
var startup_tween: Tween
var startup_clips: Array[Control] = []
var startup_edges: Array[ColorRect] = []
var navigation_buttons: Array[Button] = []
const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const CampaignMenu = preload("res://scripts/campaign_menu.gd")

const LoadingScreen = preload("res://scripts/visuals/loading_screen.gd")
var loading_screen: LoadingScreen

## Connect settings and the three-slot campaign selector.
func _ready() -> void:
	navigation_buttons.assign([$start_button, $sandbox_button, $saves_button])
	tutorial_button = Button.new()
	tutorial_button.text = "Tutorial"
	tutorial_button.pressed.connect(_replay_tutorial)
	add_child(tutorial_button)
	settings_menu = SettingsMenu.new()
	settings_menu.name = "settings_menu"
	add_child(settings_menu)
	loading_screen = LoadingScreen.new()
	loading_screen.name = "loading_screen"
	add_child(loading_screen)
	get_viewport().size_changed.connect(_layout_home)
	_layout_home()
	$saves_button.pressed.connect(_open_campaign_menu)
	if Settingscontrol.home_reentry:
		Settingscontrol.home_reentry = false
		_startup()


## Resume the last valid opened save, falling back to the selector if none is resumable.
func _on_button_pressed() -> void:
	if startup_running or loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	var slot: int = Savecontrol.last_opened_slot()
	if slot > 0 and Savecontrol.select_slot(slot):
		_load_campaign(slot)
	else:
		_open_campaign_menu()

## Open one modal campaign selector unless another screen is already active.
func _open_campaign_menu() -> void:
	if startup_running or loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	settings_menu.blocked = true
	settings_menu._layout_gear()
	campaign_menu = CampaignMenu.new()
	add_child(campaign_menu)
	campaign_menu.slot_selected.connect(_load_campaign)
	campaign_menu.dismissed.connect(_show_home_navigation)
	_set_navigation_visible(false)

## Load the chosen campaign after the slot has been selected.
func _load_campaign(_slot: int) -> void:
	if Savecontrol.record.is_empty():
		_load_scene(PROLOGUE_SCENE)
	else:
		_load_scene(MAIN_SCENE)


## Launch isolated training from the home screen without selecting or modifying any save slot.
func _replay_tutorial() -> void:
	if startup_running or loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	Savecontrol.clear_session()
	_load_scene(TUTORIAL_SCENE)


## Start loading the isolated combat sandbox.
func _on_sandbox_pressed() -> void:
	if startup_running or loading or settings_menu.open or is_instance_valid(campaign_menu):
		return
	Savecontrol.clear_session()
	_load_scene(SANDBOX_SCENE)


## Load the selected gameplay scene asynchronously while presenting the centered hologram.
## Reset the run only after resources and presentation are ready.
func _load_scene(scene_path: String) -> void:
	if startup_running or loading or settings_menu.open:
		return
	loading = true
	_set_navigation_visible(false)
	settings_menu.blocked = true
	settings_menu._layout_gear()
	var is_campaign: bool = scene_path in [MAIN_SCENE, PROLOGUE_SCENE]
	if scene_path == TUTORIAL_SCENE:
		is_campaign = Savecontrol.active_slot > 0
	var is_new: bool = Savecontrol.record.is_empty()
	var wave: int = 1 if is_new else int(Savecontrol.record.auto.wave)
	loading_screen.begin(is_campaign, Savecontrol.active_slot, wave, is_new,
		Settingscontrol.loading_quotes.next_quote())

	var request_error: int = ResourceLoader.load_threaded_request(scene_path)
	if request_error != OK:
		_fail_loading("Could not start loading the game.")
		return

	var progress: Array = []
	var load_status: int = ResourceLoader.load_threaded_get_status(scene_path, progress)
	while load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if !progress.is_empty():
			loading_screen.set_progress(float(progress[0]))
		await get_tree().process_frame
		load_status = ResourceLoader.load_threaded_get_status(scene_path, progress)

	if load_status == ResourceLoader.THREAD_LOAD_LOADED:
		var scene: PackedScene = ResourceLoader.load_threaded_get(scene_path) as PackedScene
		if scene != null:
			loading_screen.mark_ready()
			while not loading_screen.ready_to_enter():
				await get_tree().process_frame
			await loading_screen.retract()
			Wavecontrol.reset_run()
			Modecontrol.reset_run()
			Shopcontrol.reset_run()
			Settingscontrol.gameplay_entry = true
			if get_tree().change_scene_to_packed(scene) == OK:
				return
			Settingscontrol.gameplay_entry = false

	_fail_loading("Unable to load the selected game scene.")

## Report a loading error and restore the button and loading state for retry.
func _fail_loading(message: String) -> void:
	push_error(message)
	loading_screen.dismiss()
	$start_button.disabled = false
	$sandbox_button.disabled = false
	$saves_button.disabled = false
	settings_menu.blocked = false
	loading = false
	_show_home_navigation()
	settings_menu._layout_gear()

	
## Center navigation over the shared space backdrop at every viewport size.
func _layout_home() -> void:
	var size: Vector2 = get_viewport_rect().size
	var fit: float = minf(1.0, minf(size.x / 900.0, size.y / 600.0))
	for index: int in navigation_buttons.size():
		var button: Button = navigation_buttons[index]
		var border: int = PixelAlignment.border_width(
			get_viewport().get_final_transform().scaled(Vector2.ONE * fit))
		button.theme = UITheme.build(23, border, 10, 20)
		button.size = Vector2(300, 60)
		button.scale = Vector2.ONE * fit
		button.position = Vector2((size.x - button.size.x * fit) * 0.5,
			size.y * 0.53 + index * 78.0 * fit)
		button.z_index = 1
	tutorial_button.theme = UITheme.build(23)
	tutorial_button.size = Vector2(180, 55)
	tutorial_button.scale = Vector2.ONE * fit
	tutorial_button.position = size - tutorial_button.size * fit - Vector2(20, 20)
	if startup_running:
		_set_startup_reveal(startup_fraction)

## Fade the menu buttons as the save page opens or closes, without changing the background.
func _set_navigation_visible(shown: bool) -> void:
	if navigation_tween != null and navigation_tween.is_valid():
		navigation_tween.kill()
	navigation_tween = create_tween().set_parallel()
	tutorial_button.disabled = not shown
	navigation_tween.tween_property(tutorial_button, "modulate:a", 1.0 if shown else 0.0, 0.18)
	for button: Button in navigation_buttons:
		button.disabled = not shown
		navigation_tween.tween_property(button, "modulate:a", 1.0 if shown else 0.0, 0.18)

## Restore the home navigation after dismissing the save page or a failed load.
func _show_home_navigation() -> void:
	settings_menu.blocked = false
	settings_menu._layout_gear()
	_set_navigation_visible(true)


## Hold a brief background-only intermission, then materialize the home buttons from their centers.
## Keep the authored scene paths by temporarily reparenting the buttons into clipping controls.
func _startup() -> void:
	startup_running = true
	tutorial_button.hide()
	settings_menu.blocked = true
	settings_menu.gear_fraction = 0.0
	settings_menu._layout_gear()
	for button: Button in navigation_buttons:
		button.disabled = true
		var clip: Control = Control.new()
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.clip_contents = true
		clip.z_index = 1
		add_child(clip)
		button.reparent(clip, false)
		var edge: ColorRect = ColorRect.new()
		edge.color = UITheme.BLUE
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.z_index = 2
		add_child(edge)
		startup_clips.append(clip)
		startup_edges.append(edge)
	_set_startup_reveal(0.0)
	startup_tween = create_tween()
	startup_tween.tween_interval(0.32)
	startup_tween.tween_method(_set_startup_reveal, 0.0, 1.0, 0.42)
	await startup_tween.finished
	for index: int in navigation_buttons.size():
		var button: Button = navigation_buttons[index]
		button.reparent(self, true)
		button.modulate.a = 1.0
		startup_clips[index].queue_free()
		startup_edges[index].queue_free()
	startup_clips.clear()
	startup_edges.clear()
	startup_running = false
	tutorial_button.show()
	_layout_home()
	for button: Button in navigation_buttons:
		button.disabled = false
	settings_menu.blocked = false
	settings_menu.gear_requested = true
	var gear_tween: Tween = create_tween()
	gear_tween.tween_method(_set_home_gear, 0.0, 1.0, 0.2)
	await gear_tween.finished

## Reveal fixed-size artwork symmetrically, stagger the buttons, and keep input disabled.
func _set_startup_reveal(progress: float) -> void:
	startup_fraction = progress
	var size: Vector2 = get_viewport_rect().size
	var fit: float = minf(1.0, minf(size.x / 900.0, size.y / 600.0))
	for index: int in navigation_buttons.size():
		var button: Button = navigation_buttons[index]
		var local: float = smoothstep(0.0, 1.0, clampf(progress * 1.4 - index * 0.2, 0.0, 1.0))
		var dimensions: Vector2 = button.size * fit
		var width: float = dimensions.x * local
		var center: Vector2 = Vector2(size.x * 0.5,
			size.y * 0.53 + index * 78.0 * fit)
		var clip: Control = startup_clips[index]
		clip.position = center - Vector2(width * 0.5, 0.0)
		clip.size = Vector2(width, dimensions.y)
		button.position = Vector2((width - dimensions.x) * 0.5, 0.0)
		button.modulate.a = lerpf(0.3, 1.0, local)
		var edge: ColorRect = startup_edges[index]
		edge.position = center - Vector2(UITheme.BORDER * 0.5, 0.0)
		edge.size = Vector2(UITheme.BORDER, dimensions.y)
		edge.modulate.a = 1.0 - local
		edge.visible = progress > 0.0 and local < 1.0

## Drop the gear into its normal top-right slot after the navigation has materialized.
func _set_home_gear(value: float) -> void:
	settings_menu.gear_fraction = value
	settings_menu._layout_gear()
