extends Node

const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const Pickup = preload("res://scripts/energy.gd")
const Portal = preload("res://scripts/portal.gd")
const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const PlayerBullet = preload("res://scripts/player_projectile.gd")
const EnemyBullet = preload("res://scripts/enemy5_projectile.gd")
const EnemyMine = preload("res://scripts/enemy6_mine.gd")

var failures: int = 0


## Start the sandbox integration checks once the test tree and autoloads are ready.
func _ready() -> void:
	call_deferred("_run")


## Exercise the live sandbox scene, manual spawn/clear controls, isolation and menu entry.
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
	var buttons = sandbox.hud.get_node("combat_controls")
	_check(Wavecontrol.sandbox_mode and Wavecontrol.finished and not Wavecontrol.can_start_wave()
		and not buttons.tab_shown[buttons.get_node("play_tab")]
		and not buttons.tab_shown[buttons.get_node("autoplay_tab")]
		and buttons.shop_available, "campaign autoplay is disabled but shop is available")
	_check(not Shopcontrol.bought_primary2 and not Shopcontrol.bought_primary3
		and not Shopcontrol.bought_shield and not Shopcontrol.bought_blades
		and sandbox.ship.energy == Sandbox.STARTING_ENERGY, "stock loadout and test energy")
	_check(panel.enemy_selector.item_count == Wavecontrol.enemies.size(),
		"enemy selector follows the enemy registry")

	await _test_balances_shop_and_fade(sandbox)
	if panel.transition != null and panel.transition.is_running():
		await panel.transition.finished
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
	panel.quantity.get_line_edit().text = "2"
	panel.location_selector.select(0)
	_click(panel.spawn_button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	var enemies: Array[EnemyShip] = _enemies(sandbox)
	_check(enemies.size() == Wavecontrol.enemies.size() + 2, "batch spawns requested quantity")
	for enemy: EnemyShip in enemies.slice(-2):
		_check(enemy.position.x > sandbox._arena_bounds().end.x,
			"automatic enemy spawn is outside the right edge")
		enemy.set_physics_process(false)
	panel.location_selector.select(1)
	panel.quantity.get_line_edit().text = "1"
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
	panel.quantity.get_line_edit().text = "2"
	panel._on_energy_pressed()
	_click(center + Vector2(400, -220), MOUSE_BUTTON_LEFT)
	_check(_portals(sandbox).size() == 2 and _pickups(sandbox) == 0,
		"manual energy placement opens actual portals without immediate pickups")
	for portal: Portal in _portals(sandbox):
		_check(portal.sprite.animation == "Appearing" and not portal.closing,
			"portal starts the original opening animation")
	await get_tree().create_timer(1.1).timeout
	_check(_pickups(sandbox) == 2, "original portal timers release ordinary energy pickups")
	panel._toggle_panel()
	await panel.transition.finished
	await get_tree().process_frame
	_check(not panel.body.visible and panel.placement_kind == panel.Placement.NONE,
		"panel collapses and releases arena input")
	panel._toggle_panel()
	await panel.transition.finished
	await get_tree().process_frame
	_check(panel.body.visible, "panel expands again")

	# Test cleanup with actual projectiles and mines, retaining ordinary pickups.
	sandbox.ship.shot_timer.advance(2.0)
	_check(sandbox.ship.fire() and sandbox.ship.primary1_muzzle_flash.visible,
		"Actual sandbox primary shot creates a muzzle flash")
	var railgun_shot: RigidBody2D = (load("res://scenes/enemy5_projectile.tscn") as PackedScene).instantiate()
	var mine: RigidBody2D = (load("res://scenes/enemy6_mine.tscn") as PackedScene).instantiate()
	sandbox.add_child(railgun_shot)
	sandbox.add_child(mine)
	panel._on_clear_pressed()
	_check(not sandbox.ship.primary1_muzzle_flash.visible
		and not sandbox.ship.primary1_muzzle_flash.is_processing()
		and not sandbox.ship.primary1_shot_audio.playing,
		"Arena clear immediately stops muzzle flash and primary shot audio")
	await get_tree().process_frame
	_check(_enemies(sandbox).is_empty() and _pickups(sandbox) == 2,
		"clear removes enemies without deleting pickups")
	for child: Node in sandbox.get_children():
		_check(not (child is PlayerBullet or child is EnemyBullet or child is EnemyMine),
			"clear removes every projectile and mine")
	_check(Wavecontrol.enemy_kc == 0 and Wavecontrol.wave == 1 and sandbox.score == 0,
		"cleanup does not assign kills or advance waves")

	sandbox._spawn_selected(Wavecontrol.ENEMY1, 1, center)
	var ship_position: Vector2 = sandbox.ship.position
	Shopcontrol.shop_open = true
	Shopcontrol.shopmoney += 435.0
	_check(Shopcontrol.buy("unlock_primary3") and Shopcontrol.buy("unlock_shield"),
		"Purchase equipment for death/reset fixture")
	Shopcontrol.shop_open = false
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	sandbox.ship.health = 0
	sandbox.ship._check_hull_death()
	_check(sandbox.ship.death and not get_tree().paused and not sandbox.run_finished,
		"death does not pause sandbox or end the campaign")
	sandbox.ship.shield = 0
	sandbox.ship.energy = 345
	sandbox.ship.laser_heat = sandbox.ship.maxoverheat
	sandbox.ship.primary3_overheated = true
	sandbox.ship.shield_recovery_remaining = 2.0
	sandbox.ship.gravity_cooldown = 3.0
	sandbox.ship.pulse_cooldown = 3.0
	sandbox.ship.dash_cooldown = true
	panel._on_reset_pressed()
	_check(not sandbox.ship.death and sandbox.ship.health == sandbox.ship.max_health
		and sandbox.ship.shield == sandbox.ship.max_shield and sandbox.ship.shield_act
		and sandbox.ship.energy == 345, "reset restores hull/shield and preserves edited energy")
	_check(sandbox.ship.laser_heat == 0.0 and not sandbox.ship.primary3_overheated
		and sandbox.ship.shield_recovery_remaining == 0.0
		and sandbox.ship.gravity_cooldown == 0.0 and sandbox.ship.pulse_cooldown == 0.0
		and not sandbox.ship.dash_cooldown, "reset clears alternate and overheat cooldowns")
	_check(sandbox.ship.position == ship_position and Modecontrol.mode == Modecontrol.PRIMARY3
		and _enemies(sandbox).size() == 1, "reset keeps ship location, mode and enemies")
	await _test_progression_reset(sandbox)
	# A genuine kill can reward the player, but must not alter the campaign.
	var remaining: EnemyShip = _enemies(sandbox)[0]
	remaining.receive_dash_blade_hit(remaining.health)
	_check(Wavecontrol.enemy_kc == 0 and Wavecontrol.wave == 1 and sandbox.score > 0,
		"ordinary sandbox kills reward the player but do not advance waves")
	await _test_selectable_waves(sandbox, center)
	sandbox.free()
	_check(not Wavecontrol.sandbox_mode and Wavecontrol.can_start_wave() and Wavecontrol.wave == 1
		and Modecontrol.mode == Modecontrol.PRIMARY1 and Shopcontrol.shopmoney == 0.0,
		"leaving sandbox restores campaign defaults")
	await _test_navigation()
	print("Combat sandbox checks complete; failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Exercise typed resource edits, a real shop purchase and exact shared HUD opacity.
func _test_balances_shop_and_fade(sandbox: Sandbox) -> void:
	var panel = sandbox.sandbox_panel
	var ship: CharacterBody2D = sandbox.ship
	var buttons = sandbox.hud.get_node("combat_controls")
	# Confirm actual typed values are committed by the Set buttons.
	panel.energy_value.get_line_edit().text = "345"
	panel._on_set_energy_pressed()
	panel.money_value.get_line_edit().text = "100"
	panel._on_set_money_pressed()
	_check(sandbox.ship.energy == 345 and sandbox.hud.get_node("energy_count").text == "345"
		and Shopcontrol.shopmoney == 100.0
		and sandbox.hud.get_node("money_count").text == "$100",
		"resource edits update the real ship, shop balance and HUD")

	var previous_position: Vector2 = ship.position
	var bounds: Rect2 = panel.panel.get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, panel.panel.size
	)
	_check(sandbox.get_viewport_rect().encloses(bounds), "expanded panel fits the viewport")
	var shop_bounds: Rect2 = buttons.get_node("shop_tab").get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, buttons.get_node("shop_tab").size)
	_check(bounds.position.x < sandbox.get_viewport_rect().size.x * 0.5
		and bounds.position.y >= shop_bounds.end.y,
		"Sandbox controls dock below Upgrade Bay on the left")
	var original_size: Vector2 = panel.root.size
	panel.root.size = Vector2(640, 360)
	await get_tree().process_frame
	var compact_bounds: Rect2 = panel.panel.get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, panel.panel.size)
	_check(Rect2(Vector2.ZERO, panel.root.size).grow(0.5).encloses(compact_bounds),
		"Sandbox panel remains inside a short, narrow viewport")
	panel.root.size = original_size
	await get_tree().process_frame
	ship.global_position = sandbox.get_canvas_transform().affine_inverse() * bounds.get_center()
	sandbox.hud.status_hud._process(1.0)
	_check(is_equal_approx(panel.panel.modulate.a, StatusHUD.MIN_OPACITY),
		"sandbox fades to the existing HUD minimum at player overlap")
	ship.global_position = sandbox.get_canvas_transform().affine_inverse() * Vector2(1300, 700)
	sandbox.hud.status_hud._process(1.0)
	_check(is_equal_approx(panel.panel.modulate.a, 1.0),
		"sandbox regains opacity as the player moves away")
	ship.position = previous_position

	buttons.shop_control()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(Shopcontrol.shop_open and not get_tree().paused and not panel.visible,
		"real sandbox shop opens without pausing and hides sandbox controls")
	var shop = sandbox.hud.get_node_or_null("Shop")
	_check(shop != null, "actual upgrade shop is instantiated")
	if shop == null:
		get_tree().paused = false
		Shopcontrol.shop_open = false
		return
	var capacity: int = sandbox.ship.max_health
	shop._purchase("hull")
	shop._confirm_purchase()
	_check(Shopcontrol.shopmoney == 55.0 and Shopcontrol.upgrade_level("hull") == 1
		and sandbox.ship.max_health == capacity + 10
		and sandbox.hud.get_node("money_count").text == "$55",
		"real shop spends edited cash, applies the upgrade and refreshes HUD")
	shop._on_button_pressed()
	await shop.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused and not Shopcontrol.shop_open and panel.visible,
		"closing the live shop restores the sandbox panel")


## Buy representative upgrades and reset progression using the real sandbox action.
## Verify cached player/pickup values, old projectiles, resource fields, and preserved enemies.
func _test_progression_reset(sandbox: Sandbox) -> void:
	var panel = sandbox.sandbox_panel
	var ship = sandbox.ship
	var buttons = sandbox.hud.get_node("combat_controls")
	var pickup: Pickup = load("res://scenes/energy.tscn").instantiate()
	pickup.position = Vector2(1400, 100)
	sandbox.add_child(pickup)
	panel.money_value.get_line_edit().text = "1000000"
	panel._on_set_money_pressed()
	buttons.shop_control()
	var shop = sandbox.hud.get_node("Shop")
	for id: String in ["unlock_blades", "unlock_primary2", "hull", "shield", "hull_regen",
			"move_speed", "acceleration", "heat_capacity", "primary3_range", "primary1_damage",
			"primary1_autofire", "primary1_accuracy", "collection", "energy", "reward"]:
		_check(Shopcontrol.buy(id), "Reset fixture purchases " + id)
	await _test_individual_reset(sandbox, shop, pickup)
	shop._on_button_pressed()
	await shop.transition.finished
	await get_tree().process_frame
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	sandbox._on_shot()
	var old_shot: PlayerBullet = sandbox.get_children()[-1]
	old_shot.linear_velocity = Vector2.ZERO
	old_shot.set_physics_process(false)
	var enemy: EnemyShip = _enemies(sandbox)[0]
	var collider: CollisionShape2D = pickup.get_node("PickupArea/CollisionShape2D")
	var base: CapsuleShape2D = collider.get_meta("base_shape")
	await get_tree().process_frame
	_check(is_equal_approx(collider.shape.radius, base.radius * 1.2),
		"Collection upgrade applies to existing sandbox pickups")
	var previous_position: Vector2 = ship.position
	panel._on_reset_progression_pressed()
	await get_tree().process_frame
	_check(Shopcontrol.upgrade_levels.is_empty() and not Shopcontrol.bought_primary2
		and not Shopcontrol.bought_primary3 and not Shopcontrol.bought_shield
		and not Shopcontrol.bought_blades and Shopcontrol.shopmoney == 0.0
		and Shopcontrol.money_multi == 1.0 and Shopcontrol.energy_multi == 1.0
		and is_equal_approx(Shopcontrol.spread, 0.05), "All purchased progression is removed")
	_check(Shopcontrol.shop_tab == "ship" and Shopcontrol.shop_scroll_positions.is_empty(),
		"Full sandbox progression reset also clears remembered shop navigation")
	_check(Modecontrol.mode == Modecontrol.PRIMARY1 and ship.health == 50 and ship.max_health == 50
		and ship.shield == 0 and ship.max_shield == 0 and not ship.shield_conf
		and not ship.shield_skin.visible and ship.max_speed == ship.BASE_MAX_SPEED
		and ship.acceleration == ship.PlayerControlsScript.GLIDE_ACCELERATION
		and ship.maxoverheat == ship.BASE_HEAT_CAPACITY
		and ship.healing_timer.wait_time == ship.healdelay
		and ship.shield_regen_timer.wait_time == ship.SHIELD_REGEN_SECONDS, "All cached stats return to stock")
	_check(ship.energy == Sandbox.STARTING_ENERGY and panel.energy_value.value == ship.energy
		and panel.money_value.value == 0 and sandbox.hud.get_node("money_count").text == "$0"
		and sandbox.hud.get_node("energy_count").text == str(ship.energy),
		"Reset restores starting energy, cash, resource editors and HUD")
	_check(ship.position == previous_position and _enemies(sandbox).has(enemy)
		and Wavecontrol.sandbox_mode and is_equal_approx(collider.shape.radius, base.radius)
		and not is_instance_valid(old_shot),
		"Reset preserves arena setup and reverses live pickup range")
	for child: Node in sandbox.get_children():
		_check(not child is PlayerBullet, "Old upgraded projectiles are removed")
	_check(is_equal_approx(sandbox.bullet_speed, Modecontrol.modes[Modecontrol.PRIMARY1]["bullet_speed"])
		and is_equal_approx(ship.laser_beam.get_node("BlueBand").points[-1].y, -1400.0),
		"Live weapon configuration and laser geometry are reset")
	ship.shot_timer.remaining = 0.0
	_check(ship.fire(), "Stock gun remains usable after progression reset")
	for child: Node in sandbox.get_children():
		if child is PlayerBullet:
			_check(child.damage == 1 and child.pierce == 1 and child.travel_limit == 1000.0,
				"New shots use stock values after reset")
			child.queue_free()
	pickup.queue_free()


## Verify individual refund buttons, exact prices, dependency removal and live stat rollback.
## Restore the fixture purchases afterwards so the full reset test still covers all tracks.
func _test_individual_reset(sandbox: Sandbox, shop, pickup: Pickup) -> void:
	var ship = sandbox.ship
	shop._select("ship")
	var window: Window = get_window()
	var original_size: Vector2i = window.size
	var original_mode: Window.ContentScaleMode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	await shop.transition.finished
	for viewport_size: Vector2i in [Vector2i(640, 360), Vector2i(1280, 720)]:
		window.size = viewport_size
		await get_tree().process_frame
		await get_tree().process_frame
		var edge: float = shop.scroll.get_v_scroll_bar().get_global_rect().position.x
		for button: Button in shop.reset_buttons.values():
			var bounds: Rect2 = button.get_global_rect()
			_check(bounds.end.x <= edge + 0.5, "Windowed sandbox reset button fits")
	window.size = original_size
	window.content_scale_mode = original_mode
	await get_tree().process_frame
	await get_tree().process_frame
	_check(shop.reset_buttons.has("hull") and not shop.reset_buttons["hull"].disabled
		and shop.reset_buttons["alternate1_speed"].disabled, "Owned and unowned reset controls")
	_check(Shopcontrol.buy("hull"), "Purchase second hull tier")
	var cash: float = Shopcontrol.shopmoney
	var paid: int = 0
	for level: int in Shopcontrol.upgrade_level("hull"):
		paid += Shopcontrol.tier_cost("hull", level)
	shop.reset_buttons["hull"].pressed.emit()
	_check(Shopcontrol.shopmoney == cash + paid and ship.max_health == ship.BASE_HULL
		and ship.health <= ship.max_health and Shopcontrol.upgrade_level("primary1_damage") > 0
		and Shopcontrol.upgrade_level("hull") == 0 and shop.reset_buttons["hull"].disabled,
		"Hull refund restores all tiers without changing other purchases")
	shop._select("economy")
	shop.reset_buttons["collection"].pressed.emit()
	await get_tree().process_frame
	var collider: CollisionShape2D = pickup.get_node("PickupArea/CollisionShape2D")
	var base: CapsuleShape2D = collider.get_meta("base_shape")
	_check(is_equal_approx(collider.shape.radius, base.radius), "Live pickup range returns to stock")
	shop.reset_buttons["reward"].pressed.emit()
	_check(Shopcontrol.money_multi == 1.0, "Money multiplier restores its stock value")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	shop._select("equipment")
	shop.reset_buttons["unlock_primary3"].pressed.emit()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1 and not Shopcontrol.bought_primary3
		and not shop.tab_buttons.has("primary3")
		and Shopcontrol.upgrade_level("primary3_range") == 0
		and Shopcontrol.upgrade_level("heat_capacity") == 0
		and ship.maxoverheat == ship.BASE_HEAT_CAPACITY,
		"Equipment reset refunds dependents and safely unequips the locked mode")
	shop.reset_buttons["unlock_shield"].pressed.emit()
	_check(not ship.shield_act and not ship.shield_conf and ship.max_shield == 0
		and not ship.shield_skin.visible and Shopcontrol.upgrade_level("shield") == 0,
		"Shield refund removes capacity and visuals")
	for id: String in ["hull", "collection", "reward", "unlock_primary3", "primary3_range",
			"heat_capacity", "unlock_shield", "shield"]:
		_check(Shopcontrol.buy(id), "Re-purchase reset fixture: " + id)
	shop._select("primary3")
	await get_tree().process_frame
	Shopcontrol.remember_shop_navigation("primary3", 80)
	_check(Shopcontrol.reset_upgrade("unlock_primary3") and shop.active_tab == "equipment"
		and not Shopcontrol.shop_scroll_positions.has("primary3"),
		"Removing a selected weapon tab falls back to Equipment and discards its scroll")
	for id: String in ["unlock_primary3", "primary3_range", "heat_capacity"]:
		_check(Shopcontrol.buy(id), "Restore Heavy Armament fixture: " + id)

## Spawn a full capped roster through actual timers, preserve manual spawns,
## complete without advancing, then verify repeat selection and cancellation.
func _test_selectable_waves(sandbox: Sandbox, center: Vector2) -> void:
	var panel = sandbox.sandbox_panel
	var buttons = sandbox.hud.get_node("combat_controls")
	panel.wave_selector.get_line_edit().text = "7"
	panel._on_wave_pressed()
	var definition: Dictionary = Wavecontrol.campaign[6]
	_check(Wavecontrol.wave_active and Wavecontrol.wave == 7
		and is_equal_approx(Wavecontrol.spawnrate, float(definition["spawn_interval"]))
		and Wavecontrol.max_alive == int(definition["max_alive"])
		and panel.wave_button.disabled and not buttons.shop_available,
		"actual selected wave uses campaign cadence, cap and shop visibility")
	_check(not _portals(sandbox).is_empty(), "starting a selected wave opens normal energy portals")
	_check(not Wavecontrol.start_sandbox_wave(8), "overlapping selected wave is rejected")
	sandbox._spawn_selected(Wavecontrol.ENEMY6, 1, center)
	var manual: EnemyShip = _enemies(sandbox)[-1]
	manual.set_physics_process(false)
	# Accelerate only this test, after verifying the real configured cadence.
	Wavecontrol.spawnrate = 0.01
	var roster: Dictionary = {}
	var seen: Dictionary = {}
	var deadline: int = Time.get_ticks_msec() + 5000
	# Let the normal scheduler fill the simultaneous-enemy cap before defeating any.
	while Wavecontrol.spawned_enemy_count < Wavecontrol.max_alive and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		for enemy: EnemyShip in _enemies(sandbox):
			enemy.set_physics_process(false)
	_check(Wavecontrol.spawned_enemy_count == Wavecontrol.max_alive
		and Wavecontrol.outstanding_spawns.size() == Wavecontrol.max_alive
		and _enemies(sandbox).size() == Wavecontrol.max_alive + 1,
		"selected wave stops spawning at its own cap while manual enemy coexists")
	await get_tree().create_timer(0.08).timeout
	_check(Wavecontrol.spawned_enemy_count == Wavecontrol.max_alive,
		"full capacity blocks additional selected-wave spawns")
	deadline = Time.get_ticks_msec() + 5000
	while Wavecontrol.wave_active and Time.get_ticks_msec() < deadline:
		for enemy: EnemyShip in _enemies(sandbox):
			if enemy.campaign_spawn_id < 0 or seen.has(enemy.campaign_spawn_id):
				continue
			seen[enemy.campaign_spawn_id] = true
			roster[enemy.type] = int(roster.get(enemy.type, 0)) + 1
			enemy.receive_dash_blade_hit(enemy.health)
		await get_tree().process_frame
	_check(roster == definition["counts"] and not Wavecontrol.wave_active
		and Wavecontrol.wave == 7 and Wavecontrol.finished and buttons.shop_available
		and not panel.wave_button.disabled and not sandbox.run_finished,
		"exact roster completes in place, restores shop and does not advance")
	_check(is_instance_valid(manual) and manual.alive,
		"independent manual enemy remains after wave completion")
	await get_tree().create_timer(0.12).timeout
	_check(Wavecontrol.wave == 7 and not Wavecontrol.wave_active,
		"no subsequent wave starts automatically")

	panel.wave_selector.get_line_edit().text = "50"
	panel._on_wave_pressed()
	_check(Wavecontrol.wave == 50 and Wavecontrol.wave_active,
		"final wave can be selected directly without playing prior waves")
	var generation: int = Wavecontrol.spawn_generation
	var energy_generation: int = sandbox.energy_generation
	# Cancel while a roster and its delayed portal sequence are both pending.
	panel._on_clear_pressed()
	await get_tree().create_timer(0.35).timeout
	_check(not Wavecontrol.wave_active and Wavecontrol.finished
		and Wavecontrol.spawn_generation != generation and sandbox.energy_generation != energy_generation
		and _enemies(sandbox).is_empty() and _portals(sandbox).is_empty()
		and buttons.shop_available and not panel.wave_button.disabled,
		"clear cancels all pending wave and portal spawns and restores shop")
	panel.wave_selector.get_line_edit().text = "7"
	panel._on_wave_pressed()
	_check(Wavecontrol.wave == 7 and Wavecontrol.wave_active
		and Wavecontrol.spawned_enemy_count == 0, "same wave can be replayed from a fresh roster")
	panel._on_clear_pressed()
	await get_tree().process_frame
	await _test_final_wave_completion(sandbox)


## Complete the final wave through its real roster and ensure no campaign victory signal escapes.
func _test_final_wave_completion(sandbox: Sandbox) -> void:
	var panel = sandbox.sandbox_panel
	var victories: Array[bool] = []
	var observe: Callable = func(won: bool) -> void:
		victories.append(won)
	Signalbus.game_over.connect(observe)
	panel.wave_selector.get_line_edit().text = "50"
	panel._on_wave_pressed()
	Wavecontrol.spawnrate = 0.001
	var total: int = int(Wavecontrol.campaign[49]["total"])
	var deadline: int = Time.get_ticks_msec() + 10000
	while Wavecontrol.wave_active and Time.get_ticks_msec() < deadline:
		for enemy: EnemyShip in _enemies(sandbox):
			enemy.set_physics_process(false)
			# Direct hull damage avoids testing tank-shield combat here.
			enemy._take_damage(enemy.health)
		await get_tree().process_frame
	Signalbus.game_over.disconnect(observe)
	_check(Wavecontrol.enemy_kc == total and Wavecontrol.wave == 50
		and not Wavecontrol.wave_active and victories.is_empty()
		and not get_tree().paused and not panel.wave_button.disabled,
		"final selected wave completes without a campaign victory or game over")
	panel._on_clear_pressed()


## Return live direct-child portal nodes, excluding ones already queued for deletion.
func _portals(arena: Node) -> Array[Portal]:
	var portals: Array[Portal] = []
	for child: Node in arena.get_children():
		if child is Portal and not child.is_queued_for_deletion():
			portals.append(child)
	return portals


## Exercise the actual menu button and return action; keep the test outside the changing scene.
func _test_navigation() -> void:
	var tree: SceneTree = get_tree()
	var runner: Node = get_parent()
	reparent(tree.root)
	var menu: Node2D = (load("res://scenes/start_page.tscn") as PackedScene).instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	runner.queue_free()
	_check(menu.get_node("sandbox_button").pressed.is_connected(menu._on_sandbox_pressed),
		"main menu exposes the sandbox entry")
	menu.get_node("sandbox_button").pressed.emit()
	var entered: bool = await _wait_for_scene("res://scenes/combat_sandbox.tscn")
	_check(entered, "main menu loads sandbox through the real button")
	if not entered:
		return
	var sandbox: Sandbox = tree.current_scene as Sandbox
	while sandbox.hud.powering_up:
		await tree.process_frame
	sandbox.sandbox_panel.exit_requested.emit()
	_check(sandbox.hud.settings_menu.confirming and tree.paused,
		"Sandbox return action requires confirmation")
	sandbox.hud.settings_menu._confirm_home()
	var returned: bool = await _wait_for_scene("res://scenes/start_page.tscn")
	_check(returned and Wavecontrol.can_start_wave(), "return action restores the main menu")
	if not returned:
		return
	var home = tree.current_scene
	if home.startup_tween != null and home.startup_tween.is_running():
		await home.startup_tween.finished
	await tree.process_frame
	Savecontrol.directory = "user://sandbox_navigation_test_%d" % Time.get_ticks_usec()
	tree.current_scene.get_node("start_button").pressed.emit()
	var chooser: CanvasLayer = tree.current_scene.campaign_menu
	chooser._select(1)
	await chooser.transition.finished
	chooser._confirm_difficulty(1, Savecontrol.NORMAL)
	var prologue_started: bool = await _wait_for_scene("res://scenes/campaign_prologue.tscn")
	_check(prologue_started, "New campaign begins with the cinematic")
	if prologue_started:
		tree.current_scene._finish()
	var training_started: bool = await _wait_for_scene("res://scenes/tutorial.tscn")
	_check(training_started, "First campaign starts isolated flight training")
	if training_started:
		tree.current_scene._show_step(tree.current_scene.Step.SHOP)
		Shopcontrol.set_shop_open(true)
		_check(Shopcontrol.shopmoney == 500 and Shopcontrol.buy_batch({"hull": 1, "move_speed": 1}),
			"training shop credits and multiple purchases are available")
		Shopcontrol.set_shop_open(false)
		tree.current_scene._finish_training()
	var campaign_started: bool = await _wait_for_scene("res://scenes/main.tscn")
	_check(campaign_started, "ordinary campaign still loads through Start")
	if campaign_started:
		while tree.current_scene.hud.powering_up:
			await tree.process_frame
		_check(Wavecontrol.wave == 1 and Wavecontrol.can_start_wave()
			and tree.current_scene.get_node("game_hud/combat_controls").visible
			and Shopcontrol.shopmoney == 0 and Shopcontrol.upgrade_level("hull") == 0
			and Shopcontrol.upgrade_level("move_speed") == 0,
			"campaign starts with ordinary controls, fresh wave state and no practice purchases")
	Savecontrol.delete_slot(1)
	DirAccess.remove_absolute(Savecontrol.directory.path_join("last_slot"))
	DirAccess.remove_absolute(Savecontrol.directory)
	Savecontrol.clear_session()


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
