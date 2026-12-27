extends Node

const Main = preload("res://scripts/main.gd")
const Player = preload("res://scripts/player.gd")
const Projectile = preload("res://scripts/player_projectile.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Anchor = preload("res://scripts/combat/alternate3_well.gd")
const Pulse = preload("res://scripts/combat/alternate2_pulse.gd")
const Pickup = preload("res://scripts/energy.gd")
const Shop = preload("res://scripts/shop.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
var failures: int = 0

## Defer the regression test until the autoloads exist.
func _ready() -> void:
	call_deferred("_run")

## Verify the actual live shop, purchases, locks, runtime effects, caps, economy and reset.
func _run() -> void:
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var player: Player = main.ship
	player.set_physics_process(false)
	await get_tree().process_frame
	await _check_windowed_hud(main)
	_check(player.health == 50 and player.shield == 0 and not player.shield_conf
		and not player.shield_skin.visible and not Shopcontrol.bought_blades,
		"Campaign starts with unmodified hull, no shield and no blades")
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.mode_requests.append(&"next_weapon")
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "Both locked modes reject direct and wheel selection")
	var position_before: Vector2 = player.position
	_check(player._try_start_dash(position_before + Vector2.UP * 500, 1.0)
		and not player.dash_blades.striking, "The base dash works without purchased blades")
	player.handle_movement(1.0)
	var stock_position: Vector2 = player.position
	var stock_shot: Projectile = _projectile(main, Modecontrol.PRIMARY1)
	_check(stock_shot.damage == 1 and stock_shot.pierce == 1,
		"Stock gun fires a single-hit, one-damage projectile")
	var stock_scale: Vector2 = stock_shot.get_node("Skin").scale
	var stock_collision: Transform2D = stock_shot.get_node("CollisionShape2D").transform
	stock_shot.free()
	var stock_wave: Projectile = _projectile(main, Modecontrol.PRIMARY2)
	var wave_scale: Vector2 = stock_wave.get_node("Skin").scale
	var wave_collision: Transform2D = stock_wave.get_node("CollisionShape2D").transform
	stock_wave.free()
	var stock_laser: Projectile = _projectile(main, Modecontrol.PRIMARY3)
	var laser_collision: Transform2D = stock_laser.get_node("CollisionShape2D").transform
	stock_laser.free()
	Shopcontrol.shopmoney = 1000000.0
	_check(not Shopcontrol.buy("hull"), "Purchases fail while the shop is closed")
	var buttons = main.hud.get_node("combat_controls")
	player.fire_held = true
	player.fire_requested = true
	player.shot_timer.start(1.0)
	buttons.shop_control()
	var shop: Shop = main.hud.get_node("Shop")
	_check(is_zero_approx(shop.reveal_fraction) and shop.reveal_frame.clip_contents
		and shop.reveal_frame.size.x == shop.panel.size.x
		and shop.reveal_frame.size.y < shop.panel.size.y,
		"Opening starts as a full-width top line, with a fixed-size clipped panel")
	var top: Vector2 = shop.layout_frame.position
	shop.transition.custom_step(0.05)
	_check(shop.reveal_fraction > 0.0 and shop.reveal_fraction < 1.0
		and shop.layout_frame.position == top and shop.panel.scale == Vector2.ONE,
		"Shop grows down from a stationary top edge without scaling its artwork")
	await shop.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused and Shopcontrol.shop_open and player.position == stock_position,
		"Overlay keeps the existing arena and does not pause the game")
	_check(buttons.get_node("play_tab/play_button").disabled
		and buttons.get_node("autoplay_tab/autoplay_button").disabled
		and buttons.get_node("shop_tab/shop_button").disabled, "Shop visibly disables wave controls")
	buttons.play_pause_control()
	buttons.autoplay_control()
	Wavecontrol.spawn_enemy()
	_check(not Wavecontrol.wave_active and not buttons.auto_start,
		"Manual, autoplay and direct wave requests cannot start during shopping")
	var energy_before: int = player.energy
	var fire_event: InputEventAction = InputEventAction.new()
	fire_event.action = &"fire"
	fire_event.pressed = true
	player._unhandled_input(fire_event)
	player._physics_process(0.1)
	_check(not player.fire_held and not player.fire_requested and player.energy == energy_before
		and player.shot_timer.remaining < 1.0 and not player.fire(),
		"Shop clears held combat input while cooldowns continue ticking")
	# Manual physics advancement can complete a previously committed dash.
	stock_position = player.position
	_check(shop.panel.get_rect().size.x <= main.get_viewport_rect().size.x
		and shop.panel.get_rect().size.y <= main.get_viewport_rect().size.y,
		"Shop panel fits the gameplay viewport")
	_check(shop.reset_buttons.is_empty() and not Shopcontrol.can_reset_upgrade("hull"),
		"Campaign shop does not expose sandbox refunds")
	_check(shop.tab_buttons.size() == 3 and not shop.tab_buttons.has("primary2")
		and not shop.tab_buttons.has("primary3"), "Initially only three tabs are present")
	_check(not shop.upgrade_buttons.has("shield") and not shop.upgrade_buttons.has("alternate1_damage"),
		"Locked equipment upgrades are hidden in the Ship tab")
	var status: StatusHUD = main.hud.status_hud
	status.set_process(false)
	_check(is_zero_approx(status.shield_transition)
		and is_equal_approx(status._missing_shield_space(), status.SHIELD_ROW_SHIFT),
		"Unpurchased shield does not occupy a HUD row")
	await _check_shop_layout(shop)
	var balance: float = Shopcontrol.shopmoney
	_check(not Shopcontrol.buy("primary2_damage") and not Shopcontrol.buy("shield")
		and not Shopcontrol.buy("invalid") and not Shopcontrol.buy("bullet_size")
		and not Shopcontrol.buy("wave_width") and not Shopcontrol.buy("laser_width")
		and Shopcontrol.shopmoney == balance,
		"Locked or unknown IDs never spend credits")
	shop._select("equipment")
	await get_tree().process_frame
	var plus: Button = shop.upgrade_buttons["unlock_primary2"]
	var tier = shop.segment_rows["unlock_primary2"][0]
	tier.set_process(false)
	var plus_position: Vector2 = plus.global_position
	plus.pressed.emit()
	tier.set_process(false)
	_check(tier.fill_fraction == 0.0 and tier.fill_target == 1.0,
		"Queued tier retargets its fill without snapping")
	tier._process(0.035)
	_check(tier.fill_fraction > 0.0 and tier.fill_fraction < 1.0,
		"Tier fill moves smoothly using the HUD response")
	await get_tree().process_frame
	_check(shop.upgrade_buttons["unlock_primary2"] == plus
		and plus.global_position.is_equal_approx(plus_position),
		"Adding a pending tier never moves or replaces its plus button")
	_check(not Shopcontrol.bought_primary2 and Shopcontrol.shopmoney == balance,
		"Pending purchase does not alter balance or build")
	var shown: float = tier.fill_fraction
	shop._remove_pending("unlock_primary2")
	tier.set_process(false)
	tier._process(0.035)
	_check(tier.fill_fraction < shown and tier.fill_fraction > 0.0,
		"Removing a pending tier smoothly reverses its fill")
	tier._process(1.0)
	_check(tier.fill_fraction == 0.0, "Removed tier finishes empty")
	await get_tree().process_frame
	_check(plus.global_position.is_equal_approx(plus_position),
		"Removing a pending tier leaves the plus button stationary")
	_check(shop.pending.is_empty(), "Pending tier can be removed")
	shop.upgrade_buttons["unlock_primary2"].pressed.emit()
	shop.purchase_button.pressed.emit()
	var target: float = Shopcontrol.shopmoney
	_check(shop.displayed_balance > target, "Confirmed purchase starts at old displayed balance")
	shop.balance_tween.custom_step(0.15)
	_check(shop.displayed_balance < balance and shop.displayed_balance > target,
		"Credit display counts down toward actual balance")
	shop.balance_tween.custom_step(0.6)
	_check(is_equal_approx(shop.displayed_balance, target), "Credit animation reaches exact balance")
	_check(Shopcontrol.bought_primary2 and shop.tab_buttons.has("primary2")
		and not shop.tab_buttons.has("primary3"), "Wave purchase reveals only Shockwave")
	shop.upgrade_buttons["unlock_primary3"].pressed.emit()
	shop.purchase_button.pressed.emit()
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.3)
	_check(is_zero_approx(status.shield_transition)
		and is_equal_approx(status._bar_position(2).y, status.BAR_POSITIONS[1].y),
		"Heat docks directly below hull while the shield is still locked")
	var collapsed_y: float = status.counters[0].position.y
	shop.upgrade_buttons["unlock_shield"].pressed.emit()
	shop.upgrade_buttons["unlock_blades"].pressed.emit()
	shop.purchase_button.pressed.emit()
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
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	status._process(0.3)
	shop._select("ship")
	await _check_shop_layout(shop)
	_check(shop.upgrade_buttons.has("shield") and shop.upgrade_buttons.has("alternate1_damage")
		and shop.upgrade_buttons.has("primary1_autofire"),
		"Purchased shield and blades reveal their upgrade tracks")
	shop.upgrade_buttons["hull"].pressed.emit()
	shop.purchase_button.pressed.emit()
	_check(player.health == 60 and player.max_health == 60
		and Shopcontrol.upgrade_cost("hull") == 68, "Hull upgrade applies and escalates price")
	for id: String in ["shield", "move_speed", "acceleration", "hull_regen", "primary1_damage",
			"primary1_pierce", "primary1_speed", "primary1_range", "alternate1_speed",
			"alternate1_distance", "alternate1_charge", "alternate1_cooldown", "alternate1_damage", "alternate1_blade_size",
			"primary2_damage", "primary2_charge", "alternate2_radius", "alternate2_duration",
			"alternate2_energy", "primary3_range", "primary3_damage", "primary3_charge",
			"heat_capacity", "alternate3_radius", "alternate3_duration", "alternate3_force", "alternate3_energy",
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
	_check(is_equal_approx(beam.points[-1].y, -Shopcontrol.projectile_range(Modecontrol.PRIMARY3))
		and is_equal_approx(beam.width, 24.0), "Laser range changes but beam width remains fixed")
	_check(is_equal_approx(Shopcontrol.money_multi, 1.1)
		and is_equal_approx(Shopcontrol.energy_multi, 1.25), "Resource multipliers update")
	# Let the last purchase's deferred rebuild settle before simulating user scrolling.
	await get_tree().process_frame
	await get_tree().process_frame
	shop.scroll.scroll_vertical = 160
	var ship_offset: int = shop.scroll.scroll_vertical
	shop._select("primary3")
	await get_tree().process_frame
	await get_tree().process_frame
	shop.scroll.scroll_vertical = 120
	var heavy_offset: int = shop.scroll.scroll_vertical
	_check(ship_offset > 0 and heavy_offset > 0, "Both upgrade categories have scrollable contents")
	shop._on_button_pressed()
	await shop.transition.finished
	await get_tree().process_frame
	buttons.shop_control()
	shop = main.hud.get_node("Shop")
	await shop.transition.finished
	await get_tree().process_frame
	_check(shop.active_tab == "primary3" and shop.scroll.scroll_vertical == heavy_offset,
		"Reopening restores the previous active tab and scroll position")
	shop._select("ship")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(shop.scroll.scroll_vertical == ship_offset, "Each tab remembers its own scroll position")
	var old_money: float = Shopcontrol.shopmoney
	var existing_button: Button = shop.upgrade_buttons["hull"]
	main._on_money(100)
	_check(shop.upgrade_buttons["hull"] == existing_button,
		"Background income refreshes price availability without replacing active controls")
	_check(is_equal_approx(Shopcontrol.shopmoney, old_money + 110.0), "Kill credits use multiplier")
	_check(shop.balance_label.text == "$%d" % int(Shopcontrol.shopmoney),
		"Overlay balance reflects live income")
	var rounded_before: int = Shopcontrol.shopmoney
	main._on_money(5)
	_check(Shopcontrol.shopmoney == rounded_before + 6,
		"Fractional kill reward rounds to nearest integer after multiplier")
	_check(shop.balance_label.text == main.hud.get_node("money_count").text,
		"Shop and HUD show the same rounded balance")
	shop._on_button_pressed()
	await shop.transition.finished
	await get_tree().process_frame
	_check(not get_tree().paused and not Shopcontrol.shop_open and player.position == stock_position,
		"Closing preserves the actual arena and player")
	_check(not buttons.get_node("play_tab/play_button").disabled
		and not buttons.get_node("autoplay_tab/autoplay_button").disabled,
		"Closing restores eligible Play and Autoplay controls")
	status._process(status.TRANSITION_SECONDS)
	_check(is_equal_approx(status.shield_transition, 1.0)
		and is_zero_approx(status._missing_shield_space()),
		"Purchased shield restores its HUD row after expansion")
	var projectile: Projectile = _projectile(main, Modecontrol.PRIMARY1)
	_check(projectile.damage == 2 and projectile.pierce == 2
		and is_equal_approx(projectile.travel_limit, 1120.0), "Projectile captures live upgrades")
	projectile.free()
	var wave: Projectile = _projectile(main, Modecontrol.PRIMARY2)
	_check(wave.damage == 3 and wave.get_node("Skin").scale.is_equal_approx(wave_scale)
		and wave.get_node("CollisionShape2D").transform.is_equal_approx(wave_collision),
		"Wave damage upgrades preserve authored width and hitbox")
	wave.free()
	var laser: Projectile = _projectile(main, Modecontrol.PRIMARY3)
	_check(laser.damage > Modecontrol.modes[Modecontrol.PRIMARY3]["damage"]
		and laser.get_node("CollisionShape2D").transform.is_equal_approx(laser_collision),
		"Laser damage upgrades preserve the projectile collision dimensions")
	laser.free()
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
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	_check(Modecontrol.mode == Modecontrol.PRIMARY3, "Purchased modes can be selected")
	_test_laser_cycle(player)
	main.free()
	_test_catalogue()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	_check(Shopcontrol.upgrade_levels.is_empty() and Shopcontrol.shopmoney == 0.0
		and not Shopcontrol.bought_primary2 and not Shopcontrol.bought_primary3
		and not Shopcontrol.bought_blades and not Shopcontrol.bought_shield,
		"Starting another run resets all purchases and multipliers")
	get_tree().quit(1 if failures else 0)

## Exercise the real root-window resize path and verify scaled HUD docks and wave position.
## Restore the project's authored stretch mode and window dimensions before combat tests.
func _check_windowed_hud(main: Main) -> void:
	var window: Window = get_window()
	var original_size: Vector2i = window.size
	var original_mode: Window.ContentScaleMode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(900, 500)
	await get_tree().process_frame
	await get_tree().process_frame
	var viewport_bounds: Rect2 = window.get_visible_rect()
	main.hud.update_wave(50)
	var wave_bounds: Rect2 = _bounds(main.hud.wave_label)
	var buttons: Node = main.hud.get_node("combat_controls")
	for path: String in ["play_tab/play_button", "autoplay_tab/autoplay_button", "shop_tab/shop_button"]:
		_check(viewport_bounds.grow(0.5).encloses(_bounds(buttons.get_node(path))),
			"Window resize keeps HUD action inside the viewport: " + path)
	_check(main.hud.scale.x < 1.0 and viewport_bounds.grow(0.5).encloses(wave_bounds)
		and absf(wave_bounds.get_center().x - viewport_bounds.get_center().x) < 1.0,
		"Actual short window scales and centers the HUD")
	window.size = original_size
	window.content_scale_mode = original_mode
	await get_tree().process_frame
	await get_tree().process_frame

## Return the transformed viewport bounds of a control, including responsive layout scale.
func _bounds(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

## Check the header, tabs, scroll region, labels and controls in real two-dimensional layouts.
## Resize the actual root window with scaling disabled to expose constrained logical viewports.
func _check_shop_layout(shop: Shop) -> void:
	var window: Window = get_window()
	var original_window_size: Vector2i = window.size
	var original_mode: Window.ContentScaleMode = window.content_scale_mode
	var original_size: Vector2 = shop.overlay.size
	var original_tab: String = shop.active_tab
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for viewport_size: Vector2 in [original_size, Vector2(1280, 720),
			Vector2(1000, 560), Vector2(880, 450), Vector2(640, 360), Vector2(700, 900)]:
		window.size = Vector2i(viewport_size)
		await get_tree().process_frame
		await get_tree().process_frame
		var transform: Transform2D = (window.get_final_transform()
			* shop.layout_frame.get_global_transform_with_canvas())
		_check(shop.minimum_border == PixelAlignment.border_width(transform)
			and (shop.minimum_border == 6
				or shop.minimum_border * PixelAlignment.display_scale(transform) >= 1.499),
			"Shop borders adapt to display scale without consuming content")
		_check(shop.overlay.size.is_equal_approx(viewport_size),
			"Actual window resize updates the shop overlay")
		for tab: String in Shopcontrol.TABS:
			if not Shopcontrol.tab_available(tab):
				continue
			shop._select(tab)
			await get_tree().process_frame
			await get_tree().process_frame
			var context: String = "%s at %s" % [tab, viewport_size]
			_check(shop.layout_frame.size.x <= shop.MAX_PANEL_WIDTH + 1.0,
				"Shop caps its logical width to avoid empty horizontal space")
			var panel_bounds: Rect2 = _bounds(shop.panel)
			var header_bounds: Rect2 = _bounds(shop.exit_button.get_parent())
			var tabs_bounds: Rect2 = _bounds(shop.tab_row)
			var scroll_bounds: Rect2 = _bounds(shop.scroll)
			_check(Rect2(Vector2.ZERO, viewport_size).grow(0.5).encloses(panel_bounds),
				"Panel inside viewport: " + context)
			_check(panel_bounds.grow(0.5).encloses(header_bounds)
				and panel_bounds.grow(0.5).encloses(tabs_bounds)
				and panel_bounds.grow(0.5).encloses(scroll_bounds)
				and header_bounds.end.y <= tabs_bounds.position.y + 0.5
				and tabs_bounds.end.y <= scroll_bounds.position.y + 0.5,
				"Header, tabs and scroll region are distinct and contained: " + context)
			var right_edge: float = _bounds(shop.scroll.get_v_scroll_bar()).position.x
			for button: Button in shop.upgrade_buttons.values():
				var controls: Control = button.get_parent()
				var details: Control = controls.get_parent().get_child(0)
				_check(_bounds(button).end.x <= right_edge + 0.5
					and _bounds(details).end.x <= right_edge + 0.5
					and not _bounds(controls).grow(-0.5).intersects(_bounds(details)),
					"Purchase controls and description do not overlap: " + context)
				_check(details.get_theme_constant("separation") <= 4,
					"Upgrade title and description use compact spacing")
				var title: Control = details.get_child(0)
				var effect: Control = details.get_child(1)
				_check(_bounds(title).end.y <= _bounds(effect).position.y + 0.5,
					"Title and effect fit in separate rows: " + context)
			for button: Button in shop.reset_buttons.values():
				_check(_bounds(button).end.x <= right_edge + 0.5,
					"Sandbox reset control fits: " + context)
			for button: Button in shop.tab_buttons.values():
				_check(tabs_bounds.grow(0.5).encloses(_bounds(button)),
					"Tabs are fully within their container: " + context)
			_check(header_bounds.grow(0.5).encloses(_bounds(shop.exit_button))
				and header_bounds.grow(0.5).encloses(_bounds(shop.balance_label)),
				"Balance and close button fit header: " + context)
			shop.scroll.scroll_vertical = int(shop.scroll.get_v_scroll_bar().max_value)
			await get_tree().process_frame
			var last: Control = shop.upgrade_buttons.values()[-1]
			_check(_bounds(last).end.y <= scroll_bounds.end.y + 0.5,
				"Last upgrade is reachable by scrolling: " + context)
	window.size = original_window_size
	window.content_scale_mode = original_mode
	shop._select(original_tab)
	await get_tree().process_frame
	await get_tree().process_frame

## Create a projectile using the real scene and capture the selected mode's purchased stats.
func _projectile(main: Main, mode: int) -> Projectile:
	var projectile: Projectile = main.bullet_scene.instantiate()
	projectile.configure_mode(mode)
	projectile.position = Vector2(400, 400)
	main.add_child(projectile)
	projectile.set_physics_process(false)
	return projectile

## Exercise actual shot deductions, heat thresholds, insufficient energy and pickup reward.
func _test_laser_cycle(player: Player) -> void:
	for band: Vector2 in [Vector2(0.0, 3), Vector2(0.3749, 3), Vector2(0.375, 6),
			Vector2(0.4999, 6), Vector2(0.5, 10), Vector2(0.7499, 10),
			Vector2(0.75, 14), Vector2(1.0, 14)]:
		_check(Shopcontrol.laser_energy_cost(band.x) == int(band.y), "Laser heat band")
	# Earlier assertions tested the capacity upgrade; restore stock heat for this cycle.
	player.maxoverheat = player.BASE_HEAT_CAPACITY
	player.laser_heat = 0.0
	player.energy = 5000
	var shots: int = 0
	player.shot_timer.remaining = 0.0
	while not player.primary3_overheated and shots < 200:
		player.shot_timer.advance(1.0 / 60.0)
		player.laser_fired_this_tick = player.fire()
		player._update_laser_heat(1.0 / 60.0)
		shots += 1
	var spent: int = 5000 - player.energy
	_check(player.primary3_overheated and spent >= 990 and spent <= 1030,
		"Stock laser firing cycle costs approximately 1000 energy, actual %d" % spent)
	player.energy = 13
	player.shot_timer.remaining = 0.0
	_check(not player.fire() and player.energy == 13, "Hot laser rejects insufficient energy")
	player._on_energy()
	_check(player.energy == 63, "40 pickup energy scales by the purchased 1.25 multiplier")
	Shopcontrol.shop_open = true
	for index: int in 5:
		_check(Shopcontrol.buy("primary3_efficiency"), "Laser efficiency tier purchase")
	_check(Shopcontrol.laser_energy_cost(0.9) == 7 and Shopcontrol.laser_energy_cost(0.0) == 2,
		"Maximum laser efficiency halves rounded per-projectile cost")
	Shopcontrol.shop_open = false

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
	_check(total == 54448.0 and earned == 24896.0, "Catalogue and base campaign income")
	var wallet: float = 0.0
	var reward_level: int = 0
	for definition: Dictionary in Wavecontrol.campaign.slice(0, 49):
		for enemy_type: int in definition["counts"]:
			wallet += definition["counts"][enemy_type] * Wavecontrol.enemies[enemy_type]["reward"] \
				* (1.0 + reward_level * 0.1)
		while reward_level < 5 and wallet >= Shopcontrol.tier_cost("reward", reward_level):
			wallet -= Shopcontrol.tier_cost("reward", reward_level)
			reward_level += 1
	_check(reward_level == 5 and wallet / total >= 0.59 and wallet / total <= 0.61,
		"Early reward investment leaves around 60 percent of full catalogue cost")
	_check(not Shopcontrol.reset_upgrade("hull"), "Campaign refunds are rejected")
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
