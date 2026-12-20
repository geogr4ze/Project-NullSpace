extends Node

const Main = preload("res://scripts/main.gd")
const Player = preload("res://scripts/player.gd")
const Projectile = preload("res://scripts/bullet.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Anchor = preload("res://scripts/combat/gravity_anchor.gd")
const Pulse = preload("res://scripts/combat/repulsion_pulse.gd")
const Pickup = preload("res://scripts/energy.gd")
const Shop = preload("res://scripts/shop.gd")
const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
var failures: int = 0

## Defer the regression test until the autoloads exist.
func _ready() -> void:
	call_deferred("_run")

## Verify the actual paused shop, purchases, locks, runtime effects, caps, economy and reset.
func _run() -> void:
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var player: Player = main.ship
	player.set_physics_process(false)
	await get_tree().process_frame
	_check(player.health == 50 and player.shield == 0 and not player.shield_conf
		and not player.shield_skin.visible and not Shopcontrol.bought_blades,
		"Campaign starts with unmodified hull, no shield and no blades")
	Modecontrol.set_mode(Modecontrol.MODE1)
	Modecontrol.set_mode(Modecontrol.MODE2)
	player.mode_requests.append(&"next_weapon")
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.DEFAULT, "Both locked modes reject direct and wheel selection")
	var position_before: Vector2 = player.position
	_check(player._try_start_dash(position_before + Vector2.UP * 500, 1.0)
		and not player.dash_blades.striking, "The base dash works without purchased blades")
	player.handle_movement(1.0)
	var stock_position: Vector2 = player.position
	var stock_shot: Projectile = _projectile(main, Modecontrol.DEFAULT)
	_check(stock_shot.damage == 1 and stock_shot.pierce == 1,
		"Stock gun fires a single-hit, one-damage projectile")
	stock_shot.free()
	Shopcontrol.shopmoney = 1000000.0
	_check(not Shopcontrol.buy("hull"), "Purchases fail while the shop is closed")
	main.hud.get_node("Buttons").shop_control()
	var shop: Shop = main.hud.get_node("Shop")
	await get_tree().create_timer(0.25, true).timeout
	_check(get_tree().paused and Shopcontrol.shop_open and player.position == stock_position,
		"Overlay pauses the existing player without replacing or moving it")
	_check(shop.panel.get_rect().size.x <= main.get_viewport_rect().size.x
		and shop.panel.get_rect().size.y <= main.get_viewport_rect().size.y,
		"Shop panel fits the gameplay viewport")
	_check(shop.tab_buttons.size() == 3 and not shop.tab_buttons.has("Shockwave")
		and not shop.tab_buttons.has("Heavy Armament"), "Initially only three tabs are present")
	_check(not shop.upgrade_buttons.has("shield") and not shop.upgrade_buttons.has("dash_damage"),
		"Locked equipment upgrades are hidden in the Ship tab")
	var status: StatusHUD = main.hud.status_hud
	_check(is_zero_approx(status.shield_transition)
		and is_equal_approx(status._missing_shield_space(), status.SHIELD_ROW_SHIFT),
		"Unpurchased shield does not occupy a HUD row")
	await _check_shop_width(shop)
	var balance: float = Shopcontrol.shopmoney
	_check(not Shopcontrol.buy("wave_damage") and not Shopcontrol.buy("shield")
		and not Shopcontrol.buy("invalid") and Shopcontrol.shopmoney == balance,
		"Locked or unknown IDs never spend credits")
	shop._select("Equipment")
	shop.upgrade_buttons["unlock_mode1"].pressed.emit()
	_check(Shopcontrol.bought_mode1 and shop.tab_buttons.has("Shockwave")
		and not shop.tab_buttons.has("Heavy Armament"), "Wave purchase reveals only Shockwave")
	shop.upgrade_buttons["unlock_mode2"].pressed.emit()
	Modecontrol.set_mode(Modecontrol.MODE2)
	status._process(0.3)
	_check(is_zero_approx(status.shield_transition)
		and is_equal_approx(status._bar_position(2).y, status.BAR_POSITIONS[1].y),
		"Heat docks directly below hull while the shield is still locked")
	var collapsed_y: float = status.counters[0].position.y
	shop.upgrade_buttons["unlock_shield"].pressed.emit()
	shop.upgrade_buttons["unlock_blades"].pressed.emit()
	_check(shop.tab_buttons.size() == 5 and player.shield_conf and player.shield == 25
		and Shopcontrol.bought_blades, "All equipment is available after real purchases")
	_check(not Shopcontrol.buy("unlock_blades"), "Equipment cannot be bought twice")
	status._process(0.09)
	_check(status.shield_transition > 0.0 and status.shield_transition < 1.0
		and is_equal_approx(status.transition, 1.0)
		and status.counters[0].position.y > collapsed_y
		and status.counters[0].position.y < collapsed_y + status.SHIELD_ROW_SHIFT,
		"Shield expands while moving the existing heat row and counters")
	status._process(0.21)
	_check(is_equal_approx(status.shield_transition, 1.0)
		and is_equal_approx(status._bar_position(2).y, status.BAR_POSITIONS[2].y),
		"Shield and heat occupy separate rows once expanded")
	Modecontrol.set_mode(Modecontrol.DEFAULT)
	status._process(0.3)
	shop._select("Ship")
	await _check_shop_width(shop)
	_check(shop.upgrade_buttons.has("shield") and shop.upgrade_buttons.has("dash_damage")
		and shop.upgrade_buttons.has("autofire"),
		"Purchased shield and blades reveal their upgrade tracks")
	shop.upgrade_buttons["hull"].pressed.emit()
	_check(player.health == 60 and player.max_health == 60
		and Shopcontrol.upgrade_cost("hull") == 81, "Hull upgrade applies and escalates price")
	for id: String in ["shield", "move_speed", "acceleration", "hull_regen", "weapon",
			"bullet_pierce", "bullet_speed", "bullet_size", "bullet_range", "dash_speed",
			"dash_distance", "dash_charge", "dash_cooldown", "dash_damage", "blade_size",
			"wave_damage", "wave_width", "wave_charge", "stun_radius", "stun_duration",
			"stun_energy", "laser_range", "laser_width", "laser_damage", "laser_charge",
			"heat_capacity", "anchor_radius", "anchor_duration", "anchor_force", "anchor_energy",
			"energy", "reward", "collection"]:
		_check(Shopcontrol.buy(id), "Purchase valid upgrade: " + id)
	_check(player.max_shield == 30 and is_equal_approx(player.max_speed, 486.0)
		and is_equal_approx(player.maxoverheat, 3.3)
		and player.healing_timer.wait_time < player.healdelay,
		"Live hull, shield, mobility and thermal capacities reflect purchases")
	_check(player._dash_speed() > player.DASH_SPEED
		and player._pulse_energy_cost() == Ability.PULSE_ENERGY_COST - 1
		and player._anchor_energy_cost() == Ability.ANCHOR_ENERGY_COST - 1,
		"Dash and secondary efficiency tracks affect activation values")
	var beam: Line2D = player.laser_beam.get_node("BlueBand")
	_check(is_equal_approx(beam.points[1].y, -Shopcontrol.projectile_range(Modecontrol.MODE2))
		and is_equal_approx(beam.width, 26.4), "Laser artwork tracks purchased range and width")
	_check(is_equal_approx(Shopcontrol.money_multi, 1.1)
		and is_equal_approx(Shopcontrol.energy_multi, 1.25), "Resource multipliers update")
	var old_money: float = Shopcontrol.shopmoney
	main._on_money(100)
	_check(is_equal_approx(Shopcontrol.shopmoney, old_money + 110.0), "Kill credits use multiplier")
	_check(shop.balance_label.text == "$%d" % int(Shopcontrol.shopmoney),
		"Overlay balance reflects live income")
	shop._on_button_pressed()
	await get_tree().create_timer(0.25, true).timeout
	_check(not get_tree().paused and not Shopcontrol.shop_open and player.position == stock_position,
		"Closing preserves the actual arena and player")
	status._process(status.TRANSITION_SECONDS)
	_check(is_equal_approx(status.shield_transition, 1.0)
		and is_zero_approx(status._missing_shield_space()),
		"Purchased shield restores its HUD row after expansion")
	var projectile: Projectile = _projectile(main, Modecontrol.DEFAULT)
	_check(projectile.damage == 2 and projectile.pierce == 2
		and is_equal_approx(projectile.travel_limit, 1120.0), "Projectile captures live upgrades")
	projectile.free()
	var wave: Projectile = _projectile(main, Modecontrol.MODE1)
	_check(wave.damage == 3 and wave.get_node("Skin").scale.x > 0.12,
		"Wave geometry and damage respond to upgrades")
	wave.free()
	var anchor: Anchor = Anchor.new()
	anchor.configure(Vector2(200, 300), Vector2(300, 300))
	main.add_child(anchor)
	_check(is_equal_approx(anchor.field_radius, 220.0)
		and is_equal_approx(anchor.field_duration, 4.4)
		and is_equal_approx(anchor.pull_speed, 374.0), "Gravity field captures its upgraded stats")
	anchor.free()
	var pulse: Pulse = Pulse.new()
	pulse.configure(Vector2(100, 100))
	main.add_child(pulse)
	_check(is_equal_approx(pulse.pulse_radius, 357.5), "Pulse uses the upgraded real radius")
	pulse.free()
	var pickup: Pickup = load("res://scenes/energy.tscn").instantiate()
	pickup.position = Vector2(100, 100)
	main.add_child(pickup)
	await get_tree().process_frame
	var sensor: CollisionShape2D = pickup.get_node("PickupArea/CollisionShape2D")
	var base: CapsuleShape2D = sensor.get_meta("base_shape")
	_check(is_equal_approx(sensor.shape.radius, base.radius * 1.2), "Collection sensor is upgraded")
	pickup.free()
	Modecontrol.set_mode(Modecontrol.MODE2)
	_check(Modecontrol.mode == Modecontrol.MODE2, "Purchased modes can be selected")
	main.free()
	_test_catalogue()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	_check(Shopcontrol.upgrade_levels.is_empty() and Shopcontrol.shopmoney == 0.0
		and not Shopcontrol.bought_mode1 and not Shopcontrol.bought_mode2
		and not Shopcontrol.bought_blades and not Shopcontrol.bought_shield,
		"Starting another run resets all purchases and multipliers")
	get_tree().quit(1 if failures else 0)

## Verify each category's purchase buttons fit the scroll region at full and compact widths.
## Resize the overlay itself to simulate smaller viewports without changing the arena.
func _check_shop_width(shop: Shop) -> void:
	var original_size: Vector2 = shop.overlay.size
	var original_tab: String = shop.active_tab
	for width: float in [original_size.x, 880.0, 640.0]:
		shop.overlay.size.x = width
		await get_tree().process_frame
		for tab: String in Shopcontrol.TABS:
			if not Shopcontrol.tab_available(tab):
				continue
			shop._select(tab)
			await get_tree().process_frame
			await get_tree().process_frame
			var right_edge: float = shop.scroll.get_v_scroll_bar().get_global_rect().position.x
			for button: Button in shop.upgrade_buttons.values():
				_check(button.get_global_rect().end.x <= right_edge + 0.5,
					"%s purchases fit within the scroll area at width %d" % [tab, width])
			var panel_right: float = shop.panel.get_global_rect().end.x
			for button: Button in shop.tab_buttons.values():
				_check(button.get_global_rect().end.x <= panel_right - 20.0 + 0.5,
					"Tabs stay within panel padding at width %d" % width)
			_check(shop.exit_button.get_global_rect().end.x <= panel_right - 20.0 + 0.5
				and shop.balance_label.get_global_rect().end.x <= panel_right - 20.0 + 0.5,
				"Header stays within panel padding at width %d" % width)
			_check(panel_right <= width + 0.5,
				"Panel stays inside the viewport at width %d" % width)
	shop.overlay.size = original_size
	shop._select(original_tab)
	await get_tree().process_frame

## Create a projectile using the real scene and capture the selected mode's purchased stats.
func _projectile(main: Main, mode: int) -> Projectile:
	var projectile: Projectile = main.bullet_scene.instantiate()
	projectile.configure_mode(mode)
	projectile.position = Vector2(400, 400)
	main.add_child(projectile)
	projectile.set_physics_process(false)
	return projectile

## Enumerate each price and cap using the normal purchase API; compare complete cost to campaign income.
func _test_catalogue() -> void:
	Shopcontrol.reset_run()
	Shopcontrol.shop_open = true
	Shopcontrol.shopmoney = 1000000.0
	var starting_balance: float = Shopcontrol.shopmoney
	for id: String in Shopcontrol.UPGRADES:
		var count: int = Shopcontrol.UPGRADES[id]["max"]
		var prior: int = 0
		for level: int in count:
			var cost: int = Shopcontrol.upgrade_cost(id)
			_check(cost > prior and Shopcontrol.buy(id), "Cost and purchase for %s tier %d" % [id, level])
			prior = cost
		_check(not Shopcontrol.buy(id), "Track respects cap: " + id)
	var total: float = starting_balance - Shopcontrol.shopmoney
	var earned: float = 0.0
	for definition: Dictionary in Wavecontrol.campaign.slice(0, 49):
		for enemy_type: int in definition["counts"]:
			earned += definition["counts"][enemy_type] * Wavecontrol.enemies[enemy_type]["reward"]
	_check(total > earned * 1.5 * 1.8, "Even theoretical max reward cannot buy most of catalogue")
	Shopcontrol.reset_run()
	Shopcontrol.shop_open = true
	Shopcontrol.shopmoney = 1.0
	_check(not Shopcontrol.buy("hull") and Shopcontrol.shopmoney == 1.0,
		"Insufficient credits never produce negative balances")

## Record a failed assertion without preventing later regression checks.
func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
