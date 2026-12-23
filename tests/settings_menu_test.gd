extends Node

const Main = preload("res://scripts/main.gd")
const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
const DamageNumber = preload("res://scripts/visuals/damage_number.gd")
const Player = preload("res://scripts/player.gd")
const Glyphs = preload("res://scripts/visuals/hud_glyphs.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const FILE: String = "user://nullspace_settings_test.cfg"
var failures: int = 0


## Start after the live autoloads initialize, with an isolated preferences file.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


## Exercise preferences, menu input, layout, pause and the real scene transition.
func _run() -> void:
	Settingscontrol.config_path = FILE
	Settingscontrol.persist = true
	Settingscontrol.reset_defaults()
	_test_preferences()
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	var arena: Main = load("res://scenes/main.tscn").instantiate()
	add_child(arena)
	arena.ship.set_physics_process(false)
	await get_tree().process_frame
	var menu: SettingsMenu = arena.hud.settings_menu
	_check(arena.ship.energy == 150 and arena.hud.get_node("energy_count").text == "150",
		"Campaign starts at exactly 150 energy in both state and HUD")
	menu.set_process(false)
	_test_gear(menu)
	_test_fps(arena)
	menu.set_process(true)
	arena.ship.fire_held = true
	Wavecontrol.spawnrate = 0.01
	Wavecontrol.spawn_enemy()
	menu.show_menu()
	_check(get_tree().paused and not arena.ship.fire_held and menu.open
		and is_zero_approx(menu.fraction), "Settings pause gameplay and clear held combat input")
	var spawned: int = Wavecontrol.spawned_enemy_count
	await menu.transition.finished
	await get_tree().create_timer(0.08, true).timeout
	_check(Wavecontrol.spawned_enemy_count == spawned, "Active reinforcement timer is paused")
	_check(menu.reveal.clip_contents and menu.reveal.size.is_equal_approx(menu.panel.size),
		"Opened settings use a fully revealed fixed-size panel")
	await _test_layout(menu)
	var saved_volume: int = Settingscontrol.value("master_volume")
	menu._select_tab("audio")
	_check(menu.tab_changing and menu.fraction == 1.0,
		"Tab transition retracts only settings content")
	await menu.content_tween.finished
	await get_tree().process_frame
	var slider: HSlider = menu.setting_controls["master_volume"]
	_check(Settingscontrol.value("master_volume") == saved_volume,
		"Animated slider values do not write preferences")
	if menu.content_tween.is_running():
		await menu.content_tween.finished
	_check(slider.value == saved_volume, "Slider settles at the saved value")
	slider.value = 37
	_check(Settingscontrol.value("master_volume") == 37, "Actual audio slider changes Master")
	_check(slider.get_theme_stylebox("slider").get_minimum_size().y >= 14
		and slider.get_theme_stylebox("grabber_area").get_minimum_size().y >= 14
		and slider.get_theme_icon("grabber").get_size() == Vector2(14, 24),
		"Audio slider uses a visible filled track and rectangular pixel handle")
	await menu._select_tab("gameplay")
	var toggle: Button = menu.setting_controls["damage_numbers"]
	_check(toggle.text == "OFF" and toggle.size_flags_horizontal == Control.SIZE_SHRINK_BEGIN,
		"Off state is explicit and the toggle does not stretch across the row")
	toggle.button_pressed = true
	_check(Settingscontrol.value("damage_numbers") and toggle.text == "ON"
		and toggle.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT,
		"Actual gameplay toggle enables damage readouts and changes its pixel state")
	menu._ask_reset()
	_check(menu.confirm_reset and Settingscontrol.value("master_volume") == 37,
		"Reset first requests confirmation without changing preferences")
	menu._cancel_home()
	_check(Settingscontrol.value("master_volume") == 37, "Cancellation preserves preferences")
	var outer_fraction: float = menu.fraction
	menu._ask_home()
	_check(menu.fraction == outer_fraction, "Return confirmation does not reopen outer panel")
	_check(menu.confirming and get_tree().paused, "Home requires explicit confirmation")
	menu._cancel_home()
	menu.close_menu()
	await menu.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused and not menu.open and not menu.launch_button.visible,
		"Resume restores gameplay and HUD without changing the current scene")
	Wavecontrol.stop_run()
	var enemy: EnemyShip = await _test_damage_lifetime(arena)
	Settingscontrol.set_value("particle_density", 0)
	Settingscontrol.set_value("glow_intensity", 0)
	_check(Settingscontrol.particle_count(50) == 0 and enemy.ship_glow.modulate.a == 0.0,
		"Visual intensity settings affect actual cosmetic work and halo opacity")
	arena.free()
	Wavecontrol.reset_run()
	var sandbox: Sandbox = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(sandbox)
	sandbox.ship.set_physics_process(false)
	await get_tree().process_frame
	var sandbox_menu: SettingsMenu = sandbox.hud.settings_menu
	sandbox_menu.set_process(false)
	_test_gear(sandbox_menu)
	sandbox_menu._update_gear(sandbox_menu.root.size * Vector2(1, 0) + Vector2(-1, 1), 1.0)
	_check(sandbox_menu.launch_button.get_global_rect().end.y
		< sandbox.sandbox_panel.panel.get_global_rect().position.y,
		"The reserved gear slot avoids the sandbox control panel")
	_check(sandbox.ship.energy == Sandbox.STARTING_ENERGY,
		"Sandbox retains its original 10,000 starting energy")
	sandbox_menu.set_process(true)
	sandbox.sandbox_panel._on_exit_pressed()
	_check(sandbox_menu.open and sandbox_menu.confirming and get_tree().paused,
		"Sandbox's original exit control opens the same confirmation")
	sandbox_menu._cancel_home()
	sandbox_menu.close_menu()
	await sandbox_menu.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused, "Sandbox cancellation restores simulation")
	sandbox.free()
	# The test runner is the current scene. Create a real arena as its current scene
	# while this test remains a root child to observe successful navigation.
	var tree: SceneTree = get_tree()
	var runner: Node = tree.current_scene
	get_parent().remove_child(self)
	tree.root.add_child(self)
	runner.queue_free()
	var current: Main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(current)
	tree.current_scene = current
	await tree.process_frame
	Shopcontrol.shopmoney = 123.0
	current.hud.settings_menu.show_menu()
	current.hud.settings_menu._ask_home()
	current.hud.settings_menu._confirm_home()
	await tree.process_frame
	await current.hud.settings_menu.transition.finished
	await tree.process_frame
	_check(current.hud.power_down and Shopcontrol.shopmoney == 123.0,
		"Paused shutdown renders a countdown without reducing real credits")
	if current.hud.shutdown_tween != null and current.hud.shutdown_tween.is_running():
		current.hud.shutdown_tween.custom_step(0.17)
		_check(int(current.hud.get_node("money_count").text.trim_prefix("$")) < 123
			and Shopcontrol.shopmoney == 123.0, "Displayed money counts down independently")
	await tree.scene_changed
	await tree.process_frame
	_check(tree.current_scene.scene_file_path == Settingscontrol.HOME and not tree.paused
		and Wavecontrol.wave == 1 and Shopcontrol.shopmoney == 0.0
		and Settingscontrol.value("master_volume") == 37, "Confirmed home clears run but preserves preferences")
	var home = tree.current_scene
	_check(home.startup_running and home.settings_menu.gear_fraction == 0.0,
		"Home return begins with a background-only intermission")
	if home.startup_tween != null and home.startup_tween.is_running():
		await home.startup_tween.finished
	await tree.create_timer(0.25, true).timeout
	var home_menu: SettingsMenu = home.settings_menu
	_check(home_menu.launch_button.visible and not home_menu.launch_button.disabled,
		"Home keeps its top-right settings button visible")
	home_menu.launch_button.pressed.emit()
	_check(home_menu.open and not tree.paused, "Home Settings works without pausing the menu")
	home_menu._ask_reset()
	home_menu._confirm_reset()
	_check(Settingscontrol.value("master_volume") != 37, "Confirming reset restores defaults")
	Settingscontrol.persist = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	tree.quit(1 if failures > 0 else 0)


## Check top-right placement, partial animation, hysteresis, click-through and retraction.
## Feed deterministic pointer positions rather than relying on the headless OS cursor.
func _test_gear(menu: SettingsMenu) -> void:
	var button: Button = menu.launch_button
	var far := Vector2(20, 200)
	var near := Vector2(menu.root.size.x - 1, 1)
	menu._update_gear(far, 1.0)
	_check(not button.visible and button.disabled
		and button.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Retracted gear is completely hidden and cannot capture shots")
	menu._update_gear(near, menu.GEAR_SECONDS * 0.5)
	_check(button.visible and button.disabled and menu.gear_fraction > 0.0
		and menu.gear_fraction < 1.0, "Gear drops down smoothly without a premature hitbox")
	menu._update_gear(near, 1.0)
	var fit: float = PixelAlignment.hud_fit(menu.root.size)
	_check(button.visible and not button.disabled and button.text.is_empty()
		and is_equal_approx(button.position.y, PixelAlignment.GEAR_MARGIN * fit)
		and is_equal_approx(button.position.x, PixelAlignment.snap_point(
			Vector2(menu.root.size.x - (PixelAlignment.GEAR_SIZE + PixelAlignment.GEAR_MARGIN)
				* fit, 0), get_viewport().get_final_transform()).x),
		"Fully exposed pixel gear is the only clickable top-right launcher")
	var mask: PackedByteArray = Glyphs.icon_mask(Glyphs.Kind.SETTINGS)
	_check(mask.count(1) > 60 and mask[9 * Glyphs.PIXEL_GRID_SIZE + 9] == 0,
		"Gear glyph has substantial native pixels and a hollow center")
	menu._update_gear(far, menu.GEAR_SECONDS * 0.5)
	_check(button.visible and button.disabled and menu.gear_fraction < 1.0,
		"Moving away smoothly retracts and disables the gear")
	menu._update_gear(far, 1.0)
	_check(not button.visible and is_zero_approx(menu.gear_fraction),
		"Gear fully retracts outside the trigger zone")


## Test the FPS counter against the identical hull opacity, font, layout and preference.
func _test_fps(arena: Main) -> void:
	var status = arena.hud.status_hud
	_check(not status.fps_label.visible, "FPS is hidden by default")
	Settingscontrol.set_value("show_fps", true)
	var prior: Vector2 = arena.ship.global_position
	arena.ship.global_position = Vector2(100, 30)
	status._process(1.0)
	_check(status.fps_label.visible and status.fps_label.text.ends_with(" FPS")
		and status.fps_label.position.x > status.BAR_POSITIONS[0].x + status.BAR_SIZES[0].x
		and status.fps_label.position.y == status.BAR_POSITIONS[0].y
		and is_equal_approx(status.fps_label.modulate.a, status.row_opacity[0])
		and status.fps_label.modulate.a < 1.0,
		"FPS sits beside hull HP and fades exactly with the hull row")
	arena.ship.global_position = prior
	status._process(1.0)
	_check(is_equal_approx(status.fps_label.modulate.a, status.row_opacity[0]),
		"FPS and hull retain exactly the same proximity opacity")
	Settingscontrol.set_value("show_fps", false)
	_check(not status.fps_label.visible, "Disabling FPS removes it immediately")


## Exercise real enemy and player damage after effects expire or are evicted by the visual cap.
func _test_damage_lifetime(arena: Main) -> EnemyShip:
	arena.spawn_enemy(Wavecontrol.ENEMY4)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
	enemy.set_physics_process(false)
	var health: int = enemy.health
	enemy._take_damage(1)
	enemy._take_damage(1)
	var prior: WeakRef = enemy.damage_readout
	var effect: Node2D = prior.get_ref()
	_check(effect.amount == 2 and enemy.health == health - 2,
		"Optional damage readouts aggregate registered damage without changing mechanics")
	effect._process(DamageNumber.DURATION + 0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(prior.get_ref() == null, "Expired readout releases its weak reference")
	enemy._take_damage(1)
	_check(enemy.damage_readout.get_ref().amount == 1 and enemy.health == health - 3,
		"Next enemy hit recreates the expired readout without the reported type error")
	var evicted: WeakRef = enemy.damage_readout
	for index: int in DamageNumber.MAX_ACTIVE + 2:
		DamageNumber.record(enemy, null, 1, false)
	_check(get_tree().get_node_count_in_group("damage_readouts") <= DamageNumber.MAX_ACTIVE,
		"Same-frame damage readouts respect the cosmetic cap")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(evicted.get_ref() == null, "Evicted effect cannot leave a dangling typed reference")
	enemy._take_damage(1)
	_check(enemy.damage_readout.get_ref().amount == 1 and enemy.health == health - 4,
		"Next enemy hit also recreates a capped readout")
	arena.ship.damage_taken(Player.BASIC)
	var player_prior: WeakRef = arena.ship.damage_readout
	player_prior.get_ref()._process(DamageNumber.DURATION + 0.01)
	await get_tree().process_frame
	await get_tree().process_frame
	var player_health: int = arena.ship.health
	arena.ship.damage_taken(Player.BASIC)
	_check(player_prior.get_ref() == null and arena.ship.damage_readout.get_ref() != null
		and arena.ship.health < player_health,
		"Player's later hull damage safely recreates its expired readout")
	return enemy


## Check real buses, conflict detection, saved values, restored bindings and defaults.
func _test_preferences() -> void:
	Settingscontrol.set_value("master_volume", 42)
	Settingscontrol.set_value("music_volume", 0)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.42))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Audio buses use linear sliders")
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_K
	_check(Settingscontrol.rebind("shop", key).is_empty()
		and Settingscontrol.binding_name("shop") == "K", "Rebinding applies to InputMap")
	_check(not Settingscontrol.rebind("next_wave", key).is_empty(),
		"A conflicting binding is rejected")
	# Re-create an older settings file using the prior persisted identifiers.
	var legacy: ConfigFile = ConfigFile.new()
	_check(legacy.load(Settingscontrol.config_path) == OK, "Read settings fixture")
	for preference: String in Settingscontrol.LEGACY_SETTINGS:
		var old_key: String = Settingscontrol.LEGACY_SETTINGS[preference]
		legacy.set_value("settings", old_key, legacy.get_value("settings", preference))
		legacy.erase_section_key("settings", preference)
	for action: String in Settingscontrol.LEGACY_ACTIONS:
		var old_action: String = Settingscontrol.LEGACY_ACTIONS[action]
		legacy.set_value("bindings", old_action, legacy.get_value("bindings", action))
		legacy.erase_section_key("bindings", action)
	_check(legacy.save(Settingscontrol.config_path) == OK, "Write legacy settings fixture")
	Settingscontrol.values["master_volume"] = 100
	InputMap.action_erase_events("shop")
	Settingscontrol.load_preferences()
	_check(Settingscontrol.value("master_volume") == 42 and Settingscontrol.binding_name("shop") == "K",
		"Preferences and rebound input restore from their separate settings file")
	Settingscontrol.reset_defaults()
	_check(Settingscontrol.value("master_volume") == 100 and Settingscontrol.binding_name("shop") == "M"
		and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Reset restores defaults")


## Verify every category fits inside multiple short and narrow real viewport sizes.
func _test_layout(menu: SettingsMenu) -> void:
	var window: Window = get_window()
	var original: Vector2i = window.size
	var mode: Window.ContentScaleMode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size: Vector2i in [Vector2i(640, 360), Vector2i(880, 450), Vector2i(1280, 720)]:
		window.size = size
		await get_tree().process_frame
		await get_tree().process_frame
		var bounds: Rect2 = Rect2(menu.frame.position, menu.panel.size * menu.frame.scale)
		_check(bounds.end.x <= menu.root.size.x + 1 and bounds.end.y <= menu.root.size.y + 1
			and bounds.position.x >= 0 and bounds.position.y >= 0, "Panel fits %s" % size)
		for tab: String in menu.TABS:
			await menu._select_tab(tab)
			await get_tree().process_frame
			await get_tree().process_frame
			for control: Control in menu.setting_controls.values():
				_check(control.get_global_rect().end.x <= menu.scroll.get_global_rect().end.x + 1,
					"Setting stays inside scroll width: " + tab)
	window.size = original
	window.content_scale_mode = mode
	await get_tree().process_frame
	await get_tree().process_frame


## Record failures without aborting later checks.
func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
