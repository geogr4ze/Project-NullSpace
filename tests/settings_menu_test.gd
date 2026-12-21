extends Node

const Main = preload("res://scripts/main.gd")
const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const SettingsMenu = preload("res://scripts/settings/settings_menu.gd")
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
	_check(menu.launch_button.visible, "Campaign HUD exposes the Settings button")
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
	menu._select_tab("Audio")
	var slider: HSlider = menu.setting_controls["master"]
	slider.value = 37
	_check(Settingscontrol.value("master") == 37, "Actual audio slider changes Master")
	menu._select_tab("Gameplay")
	var toggle: CheckButton = menu.setting_controls["damage_numbers"]
	toggle.button_pressed = true
	_check(Settingscontrol.value("damage_numbers"), "Actual gameplay toggle enables damage readouts")
	menu._ask_home()
	_check(menu.confirming and get_tree().paused, "Home requires explicit confirmation")
	menu._cancel_home()
	menu.close_menu()
	await menu.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused and not menu.open and menu.launch_button.visible,
		"Resume restores gameplay and HUD without changing the current scene")
	Wavecontrol.stop_run()
	arena.spawn_enemy(Wavecontrol.BASIC)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
	enemy.set_physics_process(false)
	enemy._take_damage(1)
	enemy._take_damage(1)
	var numbers: Array[Node] = get_tree().get_nodes_in_group("damage_readouts")
	_check(numbers.size() == 1 and numbers[0].amount == 2 and enemy.health == 1,
		"Optional damage readouts aggregate registered damage without changing mechanics")
	Settingscontrol.set_value("particles", 0)
	Settingscontrol.set_value("glow", 0)
	_check(Settingscontrol.particle_count(50) == 0 and enemy.ship_glow.modulate.a == 0.0,
		"Visual intensity settings affect actual cosmetic work and halo opacity")
	arena.free()
	Wavecontrol.reset_run()
	var sandbox: Sandbox = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(sandbox)
	sandbox.ship.set_physics_process(false)
	await get_tree().process_frame
	sandbox.sandbox_panel._on_exit_pressed()
	var sandbox_menu: SettingsMenu = sandbox.hud.settings_menu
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
	await tree.scene_changed
	await tree.process_frame
	_check(tree.current_scene.scene_file_path == Settingscontrol.HOME and not tree.paused
		and Wavecontrol.wave == 1 and Shopcontrol.shopmoney == 0.0
		and Settingscontrol.value("master") == 37, "Confirmed home clears run but preserves preferences")
	var home_menu: SettingsMenu = tree.current_scene.settings_menu
	tree.current_scene.get_node("Button2").pressed.emit()
	_check(home_menu.open and not tree.paused, "Home Settings works without pausing the menu")
	Settingscontrol.reset_defaults()
	Settingscontrol.persist = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	tree.quit(1 if failures > 0 else 0)


## Check real buses, conflict detection, saved values, restored bindings and defaults.
func _test_preferences() -> void:
	Settingscontrol.set_value("master", 42)
	Settingscontrol.set_value("music", 0)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.42))
		and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "Audio buses use linear sliders")
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_K
	_check(Settingscontrol.rebind("shop", key).is_empty()
		and Settingscontrol.binding_name("shop") == "K", "Rebinding applies to InputMap")
	_check(not Settingscontrol.rebind("next_wave", key).is_empty(),
		"A conflicting binding is rejected")
	Settingscontrol.values["master"] = 100
	InputMap.action_erase_events("shop")
	Settingscontrol.load_preferences()
	_check(Settingscontrol.value("master") == 42 and Settingscontrol.binding_name("shop") == "K",
		"Preferences and rebound input restore from their separate settings file")
	Settingscontrol.reset_defaults()
	_check(Settingscontrol.value("master") == 100 and Settingscontrol.binding_name("shop") == "M"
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
			menu._select_tab(tab)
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
