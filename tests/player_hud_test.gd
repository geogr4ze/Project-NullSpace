extends Node

const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const Player = preload("res://scripts/player.gd")
const ButtonControls = preload("res://scripts/combat_controls.gd")
const Glyphs = preload("res://scripts/visuals/hud_glyphs.gd")
var failures: int = 0

## Defer the HUD test until normal autoload initialization.
func _ready() -> void:
	call_deferred("_run")

## Exercise the real main scene, enlarged HUD, icon-only counters, animation reversals,
## residual heat, vital feedback and proximity fade.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Shopcontrol.bought_primary2 = true
	Shopcontrol.bought_primary3 = true
	Shopcontrol.bought_shield = true
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player")
	player.set_physics_process(false)
	await get_tree().process_frame
	var ui = main.get_node("game_hud")
	var status: StatusHUD = ui.status_hud
	status.set_process(false)
	_test_style(status)
	var base: float = ui.get_node("energy_count").position.y
	_check(status.BAR_SIZES[0].x >= 340 and status.BAR_SIZES[0].y >= 37
		and status.BAR_SIZES[1].x >= 285 and status.BAR_SIZES[2].x >= 245
		and status.ICON_SIZE >= 29 and status.COUNTER_FONT_SIZE >= 30,
		"All compact HUD rows, icons and values are visibly enlarged")
	_check(status.BAR_SIZES[0].x > status.BAR_SIZES[1].x
		and status.BAR_SIZES[1].x > status.BAR_SIZES[2].x,
		"Health remains the longest bar and secondary rows retain compact sizing")
	_check(not player.has_node("Node2D/Healthbar") and not player.has_node("Node2D/Shieldbar")
		and not player.has_node("Mode2_overheat/Overheatbar"),
		"All original ship-local bars are removed")
	_check(not player.has_node("Node2D") and not player.has_node("Mode2_overheat"),
		"Empty legacy bar parents are removed")
	ui.update_energy(42)
	ui.update_money(125)
	ui.update_score(800)
	_check(ui.get_node("energy_count").text == "42" and ui.get_node("money_count").text == "$125"
		and ui.get_node("score_count").text == "800", "Counters keep values without word labels")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.09)
	var intermediate: float = ui.get_node("energy_count").position.y
	_check(intermediate > base and intermediate < base + status.COUNTER_SHIFT,
		"Counters slide down before heat fully expands")
	status._process(0.21)
	_check(is_equal_approx(status.transition, 1.0) and is_equal_approx(
		ui.get_node("energy_count").position.y, base + status.COUNTER_SHIFT),
		"Heat expansion completes with counters displaced")
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	status._process(0.12)
	_check(status.transition > 0.0 and status.transition < 1.0, "Exit retracts smoothly")
	var reverse_start: float = status.transition
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.03)
	_check(status.transition > reverse_start and status.transition < 1.0,
		"Rapid mode switches reverse smoothly")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	status._process(0.3)
	_check(is_zero_approx(status.transition)
		and is_equal_approx(ui.get_node("energy_count").position.y, base),
		"Leaving laser restores the compact layout")
	_test_retained_heat(player, status, base, ui.get_node("energy_count"))
	_test_overheat_warning(player, status, base, ui.get_node("energy_count"))
	_test_vitals(player, status)
	_test_live_caps(player, status)
	player.global_position = Vector2(30, 15)
	status._process(1.0)
	_check(status.row_opacity[0] < 0.5 and status.row_opacity[0] >= status.MIN_OPACITY,
		"Nearby HUD fades but remains readable")
	player.global_position = Vector2(800, 450)
	status._process(1.0)
	_check(status.row_opacity[0] > 0.99, "Opacity returns when the ship moves away")
	ui.update_wave(17)
	_check(ui.wave_label.text == "Wave: 17", "Wave message remains intact")
	ui.update_energy_low(2)
	_check(ui.get_node("energy_count").text.contains("Not enough energy"),
		"Insufficient energy warning is preserved")
	await _test_button_layout(main, player, status)
	main.free()
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	get_tree().quit(1 if failures else 0)

## Verify distinct binary pixel masks and that the bold bar font fits the existing tracks.
## The supplied HUD must already be configured.
func _test_style(status: StatusHUD) -> void:
	var seen: Dictionary = {}
	for kind: int in Glyphs.Kind.values():
		var mask: PackedByteArray = Glyphs.icon_mask(kind)
		var encoded: String = mask.hex_encode()
		_check(mask.size() == 18 * 18 and mask.count(1) > 0
			and mask.count(0) > 0 and mask.count(0) + mask.count(1) == mask.size(),
			"Glyph %d uses a nonempty fine binary pixel mask" % kind)
		_check(not seen.has(encoded), "Glyph %d has a distinct silhouette" % kind)
		seen[encoded] = true
		_check(mask == Glyphs.icon_mask(kind), "Glyph %d retains its cached mask" % kind)
	_test_broken_shield_mask()
	var weight_tag: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	_check(status.bar_font.base_font == status.FONT
		and status.bar_font.variation_opentype.get(weight_tag, 0) == 700,
		"Bar values use the bold weight of the shared font family")
	for counter: Label in status.counters:
		_check(counter.get_theme_font("font") == status.FONT,
			"Counters keep the original font and weight")
	_check(status.BAR_NUMBER_COLOR == Color.WHITE and status.BAR_NUMBER_OUTLINE == 3,
		"Numbers retain white text and a subtle dark outline")
	var examples: Array[String] = ["50 / 50", "25 / 25", "100%"]
	for index: int in examples.size():
		var font_size: int = 25 if index == 0 else 22
		var width: float = status.bar_font.get_string_size(
			examples[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		_check(width + 2.0 * status.BAR_NUMBER_OUTLINE <= status.BAR_SIZES[index].x - 8.0,
			"Bold value fits the unchanged gauge width")
		var height: float = status.bar_font.get_height(font_size) + 2.0 * status.BAR_NUMBER_OUTLINE
		_check(height <= status.BAR_SIZES[index].y - 2.0 * PixelAlignment.border_width(
			Transform2D.IDENTITY), "Bold text and outline fit inside the gauge border")

## Verify the broken shield is two substantial, disconnected fragments with a visible gap,
## unlike the single connected intact shield. Read only the cached masks.
func _test_broken_shield_mask() -> void:
	var intact: PackedByteArray = Glyphs.icon_mask(Glyphs.Kind.SHIELD)
	var broken: PackedByteArray = Glyphs.icon_mask(Glyphs.Kind.BROKEN_SHIELD)
	var fragments: Array[int] = _component_sizes(broken)
	_check(_component_sizes(intact).size() == 1, "Intact shield remains a single silhouette")
	_check(fragments.size() == 2 and fragments[0] >= 20 and fragments[1] >= 20,
		"Broken shield has exactly two substantial fragments")
	var side: int = Glyphs.PIXEL_GRID_SIZE
	var middle: int = floori(side / 2.0)
	for y: int in side:
		_check(broken[y * side + middle - 1] == 0 and broken[y * side + middle] == 0,
			"Broken shield keeps a visible two-pixel-wide gap at row %d" % y)

## Return the pixel counts of all eight-connected components in a square glyph mask.
## Copy the valid binary mask first so the cached glyph is not mutated.
func _component_sizes(mask: PackedByteArray) -> Array[int]:
	var remaining: PackedByteArray = mask.duplicate()
	var side: int = Glyphs.PIXEL_GRID_SIZE
	var sizes: Array[int] = []
	for index: int in remaining.size():
		if remaining[index] == 0:
			continue
		var pending: Array[Vector2i] = [Vector2i(index % side, floori(float(index) / side))]
		remaining[index] = 0
		var count: int = 0
		while not pending.is_empty():
			var pixel: Vector2i = pending.pop_back()
			count += 1
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var neighbor: Vector2i = pixel + Vector2i(dx, dy)
					if not Rect2i(0, 0, side, side).has_point(neighbor):
						continue
					var neighbor_index: int = neighbor.y * side + neighbor.x
					if remaining[neighbor_index] != 0:
						remaining[neighbor_index] = 0
						pending.append(neighbor)
		sizes.append(count)
	return sizes

## Verify positive heat retains the expanded HUD in either other mode until cooling reaches zero.
func _test_retained_heat(player: Player, status: StatusHUD, base: float, energy: Label) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.laser_heat = 1.0
	status._process(0.3)
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player._update_laser_heat(0.2)
	status._process(0.5)
	_check(player.laser_heat > 0.0 and is_equal_approx(status.transition, 1.0)
		and is_equal_approx(energy.position.y, base + status.COUNTER_SHIFT),
		"Residual heat keeps the bar and counters expanded outside Mode 3")
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	player._update_laser_heat(0.2)
	status._process(0.5)
	_check(is_equal_approx(status.transition, 1.0), "Mode 2 also retains positive heat")
	player._update_laser_heat(10.0)
	status._process(0.1)
	_check(is_zero_approx(player.laser_heat) and status.transition > 0.0
		and status.transition < 1.0, "Cooling to zero triggers the normal exit animation")
	status._process(0.3)
	_check(is_zero_approx(status.transition) and is_equal_approx(energy.position.y, base),
		"Fully cooled heat retracts and restores the original counter positions")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.3)
	_check(is_equal_approx(status.transition, 1.0), "Mode 3 shows heat even at zero")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	status._process(0.3)

## Drive the real laser heat/lockout callbacks and check the synchronized warning,
## bounded steam lifecycle and mode-switch behavior without changing weapon logic.
func _test_overheat_warning(player: Player, status: StatusHUD, base: float, energy: Label) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.laser_heat = player.maxoverheat - 0.05
	status._process(0.3)
	_check(status._heat_tint() == status.HEAT and status._steam_pixel_count() == 0,
		"High heat below lockout remains steady amber without steam")
	player.laser_fired_this_tick = true
	player._update_laser_heat(0.1)
	player.laser_fired_this_tick = false
	status._process(0.0)
	_check(player.primary3_overheated and is_equal_approx(player.laser_heat, player.maxoverheat)
		and status._heat_tint().is_equal_approx(status.OVERHEAT_RED)
		and status._steam_pixel_count() == 1,
		"Actual overheat lockout starts the pulse at red and emits steam")
	var half_period: float = status.OVERHEAT_PULSE_SECONDS * 0.5
	player._update_laser_heat(half_period)
	status._process(half_period)
	_check(player.primary3_overheated and status._heat_tint().is_equal_approx(status.HEAT)
		and status._steam_pixel_count() > 1,
		"Forced cooling reaches amber halfway through the pulse and continues emitting")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player._update_laser_heat(half_period)
	status._process(half_period)
	_check(player.primary3_overheated and player.laser_heat > 0.0
		and status._heat_tint().is_equal_approx(status.OVERHEAT_RED)
		and status._steam_pixel_count() == status.STEAM_PIXEL_COUNT
		and is_equal_approx(status.transition, 1.0),
		"Red pulse and bounded steam continue outside Mode 3 until cooled")
	_test_steam_style(status)
	player._update_laser_heat(10.0)
	status._process(0.1)
	_check(not player.primary3_overheated and is_zero_approx(player.laser_heat)
		and status._heat_tint() == status.HEAT and status._steam_pixel_count() == 0
		and is_zero_approx(status.overheat_elapsed) and status.transition < 1.0,
		"Lockout end resets warning and steam and starts the existing heat retraction")
	status._process(0.3)
	_check(is_zero_approx(status.transition) and is_equal_approx(energy.position.y, base),
		"Warning never changes the resting counter layout")

## Verify steam pixels rise, drift, grow and fade with age and with HUD proximity opacity.
func _test_steam_style(status: StatusHUD) -> void:
	var origin: Vector2 = status._bar_icon_origin(2)
	var fresh: Rect2 = status._steam_pixel_bounds(origin, 0.0, 0)
	var older: Rect2 = status._steam_pixel_bounds(origin, 0.75, 0)
	var alternate: Rect2 = status._steam_pixel_bounds(origin, 0.75, 1)
	_check(older.position.y < fresh.position.y and older.position.x < fresh.position.x
		and older.size.x > fresh.size.x and alternate.position.x > origin.x + 15.0,
		"Steam pixels drift in alternating directions, rise and grow")
	var full_alpha: Color = status._steam_pixel_tint(0.0, 1.0)
	var aged_alpha: Color = status._steam_pixel_tint(0.75, 1.0)
	var nearby_alpha: Color = status._steam_pixel_tint(0.0, status.MIN_OPACITY)
	_check(aged_alpha.a < full_alpha.a
		and is_equal_approx(nearby_alpha.a, full_alpha.a * status.MIN_OPACITY)
		and is_zero_approx(status._steam_pixel_tint(1.0, 1.0).a),
		"Steam fades with age and the heat icon's opacity")

## Verify real damage/regeneration callbacks update numbers immediately but animate fill only.
## This fixture keeps the player alive and uses the real health and shield caps.
func _test_vitals(player: Player, status: StatusHUD) -> void:
	player._advance_shield_recovery(player.OVERHEAT_SHIELD_RECOVERY)
	player.shield_conf = true
	player.shield_act = true
	player.shield = player.max_shield
	status._process(0.4)
	_check(status._shield_icon_index() == 1, "Available shield uses the normal icon")
	player.damage_taken(Player.RAILGUN)
	status._process(0.0)
	_check(player.shield == 0 and is_zero_approx(status.shield_display.fill_fraction)
		and is_equal_approx(status.shield_display.trail_fraction, 1.0)
		and status.shield_display.flash_strength() > 0.0,
		"Shield depletion cuts the solid fill immediately and starts damage feedback")
	_check(status._shield_icon_index() == status.BROKEN_SHIELD_ICON,
		"Depleted shield uses the cracked icon")
	status._process(0.25)
	_check(is_equal_approx(status.shield_display.trail_fraction, 1.0)
		and is_zero_approx(status.shield_display.flash_strength()),
		"Shield trail lingers after its shorter flash has ended")
	status._process(0.2)
	_check(status.shield_display.trail_fraction > 0.0
		and status.shield_display.trail_fraction < 1.0,
		"Shield trail shrinks smoothly after its hold")
	status._process(0.2)
	_check(is_zero_approx(status.shield_display.trail_fraction),
		"Shield damage trail reaches the depleted value")
	Wavecontrol.wave_active = true
	player._on_shield_regen_timeout()
	Wavecontrol.wave_active = false
	status._process(0.0)
	var shield_target: float = float(player.shield) / player.max_shield
	_check(player.shield == 5 and status.shield_display.points == player.shield
		and is_zero_approx(status.shield_display.fill_fraction)
		and status._shield_icon_index() == 1,
		"Shield number and icon react immediately while recovery fill waits to animate")
	status._process(0.2)
	_check(status.shield_display.fill_fraction > 0.0
		and status.shield_display.fill_fraction < shield_target,
		"Halfway through recovery shield fill is between previous and current HP")
	status._process(0.2)
	_check(is_equal_approx(status.shield_display.fill_fraction, shield_target),
		"Shield fill reaches its target after 0.4 seconds")

	player.shield_act = false
	player.health = player.max_health
	status._process(0.4)
	player.damage_taken(Player.RAILGUN)
	status._process(0.0)
	var health_target: float = float(player.health) / player.max_health
	_check(player.health > 0 and is_equal_approx(status.health_display.fill_fraction, health_target)
		and is_equal_approx(status.health_display.trail_fraction, 1.0)
		and status.health_display.flash_strength() > 0.0,
		"Hull damage immediately updates solid fill, trail and icon flash")
	status._process(0.65)
	_check(is_equal_approx(status.health_display.trail_fraction, health_target),
		"Hull damage trail clears after the hold and drain")
	player.hit_timer = 0.0
	Wavecontrol.wave_active = true
	player._on_healing_timer_timeout()
	Wavecontrol.wave_active = false
	status._process(0.1)
	var first_recovery: float = status.health_display.fill_fraction
	_check(status.health_display.points == player.health and first_recovery > health_target
		and first_recovery < float(player.health) / player.max_health,
		"Hull HP updates immediately while the solid bar grows")
	Wavecontrol.wave_active = true
	player._on_healing_timer_timeout()
	Wavecontrol.wave_active = false
	status._process(0.0)
	_check(is_equal_approx(status.health_display.fill_fraction, first_recovery),
		"Consecutive regeneration starts from the current fill without jumping")
	status._process(0.4)
	_check(is_equal_approx(status.health_display.fill_fraction,
		float(player.health) / player.max_health), "Hull recovery reaches the newest target")
	Wavecontrol.wave_active = true
	player._on_healing_timer_timeout()
	Wavecontrol.wave_active = false
	status._process(0.1)
	player.shield_act = false
	player.damage_taken(Player.BASIC)
	status._process(0.0)
	_check(is_equal_approx(status.health_display.fill_fraction,
		float(player.health) / player.max_health)
		and status.health_display.trail_fraction > status.health_display.fill_fraction,
		"Damage during recovery immediately reflects the latest real health")
	# A changed capacity is not damage and cannot create a phantom loss trail.
	var old_max_health: int = player.max_health
	var old_health: int = player.health
	player._on_ship_upgraded("hull")
	status._process(0.0)
	_check(player.max_health == old_max_health + 10 and player.health == old_health + 10,
		"Hull upgrade updates live capacity and points without a legacy bar")
	_check(is_equal_approx(status.health_display.trail_fraction,
		status.health_display.fill_fraction) and is_zero_approx(status.health_display.flash_strength()),
		"Capacity upgrades reset the visual fraction without a false damage flash")

## Verify regeneration is capped by live capacities after the original bars are removed.
## The player has already acquired a shield; finish with both resources full.
func _test_live_caps(player: Player, status: StatusHUD) -> void:
	var old_max_shield: int = player.max_shield
	var old_shield: int = player.shield
	player._on_ship_upgraded("shield")
	_check(player.max_shield == old_max_shield + 5 and player.shield == old_shield + 5,
		"Shield upgrade updates live capacity and points")
	player.health = player.max_health - 1
	player.hit_timer = 0.0
	player.healing_timer.start()
	Wavecontrol.wave_active = true
	player._on_healing_timer_timeout()
	Wavecontrol.wave_active = false
	_check(player.health == player.max_health and player.healing_timer.is_stopped(),
		"Hull healing reaches live capacity and stops the timer")
	player.shield = player.max_shield - 1
	player.shield_act = false
	player.shield_regen_timer.start()
	Wavecontrol.wave_active = true
	player._on_shield_regen_timeout()
	Wavecontrol.wave_active = false
	_check(player.shield == player.max_shield and player.shield_regen_timer.is_stopped()
		and player.shield_act, "Shield regeneration clamps to live capacity and activates")
	status._process(0.4)
	_check(is_equal_approx(status.health_display.fill_fraction, 1.0)
		and is_equal_approx(status.shield_display.fill_fraction, 1.0),
		"HUD tracks upgraded live capacities")

## Exercise action control styling and real wave lifecycle while the heat layout changes.
## Advance independent slide tweens deterministically without relying on frame rate.
func _test_button_layout(main: Node2D, player: Player, status: StatusHUD) -> void:
	var ui = main.get_node("game_hud")
	var buttons: ButtonControls = ui.get_node("combat_controls")
	var shop_tab: Control = buttons.get_node("shop_tab")
	var shop_button: Button = shop_tab.get_node("shop_button")
	var play_tab: Control = buttons.get_node("play_tab")
	var play_button: Button = play_tab.get_node("play_button")
	var auto_tab: Control = buttons.get_node("autoplay_tab")
	var auto_button: Button = auto_tab.get_node("autoplay_button")
	var score: Label = ui.get_node("score_count")
	for button: Button in [shop_button, play_button, auto_button]:
		var style: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
		var transform: Transform2D = (get_viewport().get_final_transform()
			* button.get_global_transform_with_canvas())
		_check(button.size == Vector2(70, 70) and is_instance_valid(button.get_node("Glyph"))
			and style != null and style.border_width_left >= 3
			and style.border_width_left == maxi(3, PixelAlignment.border_width(transform)),
			"Each 70 px button has the new metallic HUD style and shared glyph")
	var cool_y: float = shop_tab.position.y
	var shop_x: float = shop_tab.position.x
	var bottom_y: float = play_tab.position.y
	_check(is_equal_approx(cool_y, score.position.y + score.size.y + status.SHOP_GAP),
		"Shop docks directly below the score counter")
	var row_updates: Array[float] = []
	var record_row: Callable = func(row_y: float) -> void: row_updates.append(row_y)
	status.shop_row_changed.connect(record_row)
	status._process(0.1)
	_check(row_updates.is_empty(), "Unchanged shop row does not emit redundant updates")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.3)
	status._process(0.1)
	_check(row_updates.size() == 1, "Heat expansion emits one new row, not repeated updates")
	status.shop_row_changed.disconnect(record_row)
	_check(is_equal_approx(shop_tab.position.y, cool_y + status.COUNTER_SHIFT)
		and is_equal_approx(play_tab.position.y, bottom_y),
		"Shop follows the counters; wave controls retain their bottom-left dock")
	# Hover retains horizontal motion without disturbing the animated row.
	buttons._on_button_3_mouse_entered()
	buttons.tab_tweens[shop_tab].custom_step(0.1)
	var transform: Transform2D = (get_viewport().get_final_transform()
		* buttons.get_global_transform_with_canvas())
	var pixel: float = 1.0 / PixelAlignment.display_scale(transform)
	_check(absf(shop_tab.position.x - shop_x - buttons.HOVER_DISTANCE) <= pixel,
		"Visible shop hover slides outward, rounded to a display pixel")
	buttons._on_button_3_mouse_exited()
	buttons.tab_tweens[shop_tab].custom_step(0.1)
	_check(is_equal_approx(shop_tab.position.x, shop_x), "Shop returns from hover")
	# Confirm the real button press still opens the shop, not just a visual tab.
	shop_button.pressed.emit()
	_check(Shopcontrol.shop_open and not get_tree().paused,
		"The themed shop button opens the live shop")
	var shop: Node = null
	for child: Node in ui.get_children():
		if child.has_method("_purchase"):
			shop = child
			break
	_check(is_instance_valid(shop), "Shop scene is still attached")
	if is_instance_valid(shop):
		shop.call("_on_button_pressed")
		await shop.get("transition").finished
		await get_tree().process_frame
	_check(not Shopcontrol.shop_open and not get_tree().paused,
		"Shop closes without changing the simulation pause state")
	# A real external wave start must retract the shop too.
	Wavecontrol.spawn_enemy()
	_check(Wavecontrol.wave_active and not buttons.shop_available
		and shop_button.disabled and shop_button.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Wave start disables shop input before it retracts")
	buttons.tab_tweens[shop_tab].custom_step(0.5)
	var retract_x: float = shop_tab.position.x
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	status._process(0.3)
	_check(is_equal_approx(shop_tab.position.x, retract_x)
		and is_equal_approx(shop_tab.position.y, cool_y),
		"Cooling changes the vertical shop row without restarting horizontal retraction")
	buttons.tab_tweens[shop_tab].custom_step(0.6)
	_check(shop_tab.position.x + shop_tab.size.x < 0.0,
		"Shop retracts fully offscreen during a wave")
	shop_button.pressed.emit()
	_check(not Shopcontrol.shop_open, "Retracted shop cannot open during waves")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	status._process(0.3)
	_check(shop_tab.position.x + shop_tab.size.x < 0.0
		and is_equal_approx(shop_tab.position.y, score.position.y + score.size.y + status.SHOP_GAP),
		"Hidden shop follows the updated counters without reappearing")
	Wavecontrol.reset_run()
	Signalbus.wave_complete.emit(1)
	buttons.tab_tweens[shop_tab].custom_step(1.1)
	_check(buttons.shop_available and not shop_button.disabled
		and is_equal_approx(shop_tab.position.x, shop_x)
		and is_equal_approx(shop_tab.position.y, cool_y + status.COUNTER_SHIFT),
		"Shop reappears between waves at its latest row")
	player.global_position = shop_tab.get_global_rect().get_center()
	status._process(1.0)
	_check(shop_tab.modulate.a < 0.5 and shop_tab.modulate.a >= status.MIN_OPACITY,
		"Themed shop button retains independent proximity fading")
	player.global_position = Vector2(800, 450)
	status._process(1.0)
	_check(shop_tab.modulate.a > 0.99, "Shop regains opacity away from the ship")
	auto_button.pressed.emit()
	_check(buttons.auto_start and Wavecontrol.wave_active and shop_button.disabled
		and not play_button.disabled and auto_button.disabled,
		"Autoplay starts a wave, keeps pause available and retracts shop")
	play_button.pressed.emit()
	_check(not buttons.auto_start and shop_button.disabled and play_button.disabled,
		"Stopping autoplay during a wave does not reveal shop")
	Wavecontrol.reset_run()
	Signalbus.wave_complete.emit(1)
	play_button.pressed.emit()
	_check(Wavecontrol.wave_active and shop_button.disabled and play_button.disabled
		and auto_button.disabled, "Manual button wave start retracts all controls via the signal")
	Wavecontrol.reset_run()

## Record a failing test condition and print its description.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
