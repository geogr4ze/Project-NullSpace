extends Node

const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const Pickup = preload("res://scripts/energy.gd")
const PlayerBullet = preload("res://scripts/bullet.gd")
const EnemyBullet = preload("res://scripts/enemy_bullet.gd")
const EnemyMine = preload("res://scripts/enemy_mine.gd")

var failures: int = 0


## Start the sandbox integration checks once the test tree and autoloads are ready.
func _ready() -> void:
	call_deferred("_run")


## Exercise the live sandbox scene, manual spawn controls, campaign isolation and menu entry.
func _run() -> void:
	Wavecontrol.test_enable = true
	var sandbox: Sandbox = (load("res://scenes/combat_sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	sandbox.ship.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel = sandbox.sandbox_panel
	_check(_enemies(sandbox).is_empty(), "legacy test mode cannot spawn automatic enemies")
	Wavecontrol.test_enable = false
	_check(Wavecontrol.finished and not Wavecontrol.can_start_wave()
		and not sandbox.hud.get_node("Buttons").visible and not sandbox.hud.wave_label.visible,
		"campaign progression and controls are disabled")
	_check(Shopcontrol.bought_mode1 and Shopcontrol.bought_mode2 and Shopcontrol.bought_shield
		and sandbox.ship.energy == Sandbox.STARTING_ENERGY, "all weapons and energy available")
	_check(panel.enemy_selector.item_count == Wavecontrol.enemies.size(),
		"enemy selector follows the enemy registry")

	var center: Vector2 = sandbox.get_viewport_rect().size * Vector2(0.40, 0.6)
	for index: int in panel.enemy_selector.item_count:
		panel.enemy_selector.select(index)
		var enemy_type: int = panel.enemy_selector.get_selected_id()
		var before: int = _enemies(sandbox).size()
		sandbox._spawn_selected(enemy_type, 1, center)
		var enemies: Array[EnemyShip] = _enemies(sandbox)
		_check(enemies.size() == before + 1 and enemies[-1].type == enemy_type,
			"spawn selected type %d" % enemy_type)
		var enemy: EnemyShip = enemies[-1]
		enemy.set_physics_process(false)
		_check(enemy.campaign_generation == -1 and enemy.campaign_spawn_id == -1,
			"sandbox enemy has no campaign identity")

	panel.enemy_selector.select(0)
	panel.quantity.value = 2
	panel.location_selector.select(0)
	_click(panel.spawn_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	var enemies: Array[EnemyShip] = _enemies(sandbox)
	_check(enemies.size() == Wavecontrol.enemies.size() + 2, "batch spawns requested quantity")
	for enemy: EnemyShip in enemies.slice(-2):
		_check(not sandbox._arena_bounds().has_point(enemy.position),
			"edge spawn is outside viewport")
		enemy.set_physics_process(false)
	panel.location_selector.select(1)
	panel.quantity.value = 1
	panel._on_spawn_pressed()
	_click(center, MOUSE_BUTTON_RIGHT)
	_check(panel.placement_kind == panel.Placement.NONE and not sandbox.ship.secondary_alt_active
		and _enemies(sandbox).size() == enemies.size(), "right-click cancels without alt fire")
	panel._on_spawn_pressed()
	_click(center, MOUSE_BUTTON_LEFT)
	enemies = _enemies(sandbox)
	_check(enemies.size() == Wavecontrol.enemies.size() + 3
		and enemies[-1].position.is_equal_approx(center), "arena click places selected enemy")
	_check(not sandbox.ship.fire_held and not sandbox.ship.fire_requested,
		"manual placement does not start primary fire")
	enemies[-1].set_physics_process(false)
	panel.quantity.value = 2
	panel._on_energy_pressed()
	_click(center + Vector2(400, -220), MOUSE_BUTTON_LEFT)
	_check(_pickups(sandbox) == 2, "manual energy placement spawns ordinary pickups")
	panel._toggle_panel()
	await get_tree().process_frame
	_check(not panel.body.visible and panel.placement_kind == panel.Placement.NONE,
		"panel collapses and releases arena input")
	panel._toggle_panel()
	await get_tree().process_frame
	_check(panel.body.visible, "panel expands again")

	# Test cleanup with actual projectiles and mines, retaining ordinary pickups.
	sandbox._on_shot()
	var railgun_shot: RigidBody2D = (load("res://scenes/enemy_bullet.tscn") as PackedScene).instantiate()
	var mine: RigidBody2D = (load("res://scenes/enemy_mine.tscn") as PackedScene).instantiate()
	sandbox.add_child(railgun_shot)
	sandbox.add_child(mine)
	panel._on_clear_pressed()
	await get_tree().process_frame
	_check(_enemies(sandbox).is_empty() and _pickups(sandbox) == 2,
		"clear removes enemies without deleting pickups")
	for child: Node in sandbox.get_children():
		_check(not (child is PlayerBullet or child is EnemyBullet or child is EnemyMine),
			"clear removes every projectile and mine")
	_check(Wavecontrol.enemy_kc == 0 and Wavecontrol.wave == 1 and sandbox.score == 0,
		"cleanup does not assign kills or advance waves")

	sandbox._spawn_selected(Wavecontrol.BASIC, 1, center)
	var ship_position: Vector2 = sandbox.ship.position
	Modecontrol.set_mode(Modecontrol.MODE2)
	sandbox.ship.health = 0
	sandbox.ship._check_hull_death()
	_check(sandbox.ship.death and not get_tree().paused and not sandbox.run_finished,
		"death does not pause sandbox or end the campaign")
	sandbox.ship.shield = 0
	sandbox.ship.energy = 0
	sandbox.ship.laser_heat = sandbox.ship.maxoverheat
	sandbox.ship.m2_kill = true
	sandbox.ship.shield_recovery_remaining = 2.0
	sandbox.ship.gravity_cooldown = 3.0
	sandbox.ship.pulse_cooldown = 3.0
	sandbox.ship.dash_cooldown = true
	panel._on_reset_pressed()
	_check(not sandbox.ship.death and sandbox.ship.health == sandbox.ship.max_health
		and sandbox.ship.shield == sandbox.ship.max_shield and sandbox.ship.shield_act
		and sandbox.ship.energy == Sandbox.STARTING_ENERGY, "reset restores player resources")
	_check(sandbox.ship.laser_heat == 0.0 and not sandbox.ship.m2_kill
		and sandbox.ship.shield_recovery_remaining == 0.0
		and sandbox.ship.gravity_cooldown == 0.0 and sandbox.ship.pulse_cooldown == 0.0
		and not sandbox.ship.dash_cooldown, "reset clears alternate and overheat cooldowns")
	_check(sandbox.ship.position == ship_position and Modecontrol.mode == Modecontrol.MODE2
		and _enemies(sandbox).size() == 1, "reset keeps ship location, mode and enemies")
	# A genuine kill can reward the player, but must not alter the campaign.
	var remaining: EnemyShip = _enemies(sandbox)[0]
	remaining.receive_dash_blade_hit(remaining.health)
	_check(Wavecontrol.enemy_kc == 0 and Wavecontrol.wave == 1 and sandbox.score > 0,
		"ordinary sandbox kills reward the player but do not advance waves")
	sandbox.free()
	_check(Wavecontrol.can_start_wave() and Wavecontrol.wave == 1
		and Modecontrol.mode == Modecontrol.DEFAULT and Shopcontrol.shopmoney == 0.0,
		"leaving sandbox restores campaign defaults")
	await _test_navigation()
	print("Combat sandbox checks complete; failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Exercise the actual menu button and return action; keep the test outside the changing scene.
func _test_navigation() -> void:
	var tree: SceneTree = get_tree()
	var runner: Node = get_parent()
	reparent(tree.root)
	var menu: Node2D = (load("res://scenes/start_page.tscn") as PackedScene).instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	runner.queue_free()
	_check(menu.get_node("SandboxButton").pressed.is_connected(menu._on_sandbox_pressed),
		"main menu exposes the sandbox entry")
	menu.get_node("SandboxButton").pressed.emit()
	var entered: bool = await _wait_for_scene("res://scenes/combat_sandbox.tscn")
	_check(entered, "main menu loads sandbox through the real button")
	if not entered:
		return
	var sandbox: Sandbox = tree.current_scene as Sandbox
	sandbox.sandbox_panel.exit_requested.emit()
	var returned: bool = await _wait_for_scene("res://scenes/start_page.tscn")
	_check(returned and Wavecontrol.can_start_wave(), "return action restores the main menu")
	if not returned:
		return
	tree.current_scene.get_node("Button").pressed.emit()
	var campaign_started: bool = await _wait_for_scene("res://scenes/main.tscn")
	_check(campaign_started, "ordinary campaign still loads through Start")
	if campaign_started:
		_check(Wavecontrol.wave == 1 and Wavecontrol.can_start_wave()
			and tree.current_scene.get_node("UI/Buttons").visible,
			"campaign starts with ordinary controls and fresh wave state")


## Wait at most five seconds for the requested current scene to finish changing.
func _wait_for_scene(path: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		var current: Node = get_tree().current_scene
		if current != null and current.scene_file_path == path:
			return true
		await get_tree().process_frame
	return false


## Return live direct-child enemy instances in their insertion order.
func _enemies(arena: Node) -> Array[EnemyShip]:
	var enemies: Array[EnemyShip] = []
	for child: Node in arena.get_children():
		if child is EnemyShip and not child.is_queued_for_deletion():
			enemies.append(child)
	return enemies


## Count energy pickups that have not been queued for deletion.
func _pickups(arena: Node) -> int:
	var count: int = 0
	for child: Node in arena.get_children():
		if child is Pickup and not child.is_queued_for_deletion():
			count += 1
	return count


## Route an actual mouse press and release through the viewport's GUI/input handling.
func _click(location: Vector2, button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.position = location
		event.global_position = location
		event.pressed = pressed
		get_viewport().push_input(event, true)


## Record failed assertions without preventing later integration checks.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
