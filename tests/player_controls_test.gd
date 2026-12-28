extends Node
# Run from repo root:
# godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_controls_test.gd
const Controls = preload("res://scripts/combat/player_controls.gd")
const Player = preload("res://scripts/player.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Anchor = preload("res://scripts/combat/alternate3_well.gd")
const AimIndicator = preload("res://scripts/visuals/secondary_aim_indicator.gd")
const EnergyBall = preload("res://scripts/visuals/alternate3_charge.gd")
const Pulse = preload("res://scripts/combat/alternate2_pulse.gd")
var failures: int = 0

## Defer control tests until scene-tree initialization.
func _ready() -> void:
	call_deferred("_run")

## Exercise mouse-facing rotation, relative movement, laser aiming constraints and configured input mappings with deterministic fixtures.
func _run() -> void:
	var center: Vector2 = Vector2(500.0, 400.0)
	_check(_same_angle(
		Controls.aim_rotation(center, center + Vector2.UP * 100.0, 1.0), 0.0
	), "Mouse above ship aims forward/up")
	_check(_same_angle(
		Controls.aim_rotation(center, center + Vector2.RIGHT * 100.0, 0.0), PI / 2.0
	), "Mouse right of ship aims right")
	_check(_same_angle(
		Controls.aim_rotation(center, center + Vector2.DOWN * 100.0, 0.0), PI
	), "Mouse below ship aims down")
	_check(_same_angle(
		Controls.aim_rotation(center, center + Vector2.LEFT * 100.0, 0.0), -PI / 2.0
	), "Mouse left of ship aims left")
	_check(is_equal_approx(Controls.aim_rotation(center, center, 1.2), 1.2),
		"Coincident cursor does not trigger erratic rotation")
	_check(Controls.screen_move_direction(Vector2.UP).is_equal_approx(Vector2.UP),
		"W always moves upward")
	_check(Controls.screen_move_direction(Vector2.DOWN).is_equal_approx(Vector2.DOWN),
		"S always moves downward")
	_check(Controls.screen_move_direction(Vector2.LEFT).is_equal_approx(Vector2.LEFT),
		"A always moves left")
	_check(Controls.screen_move_direction(Vector2.RIGHT).is_equal_approx(Vector2.RIGHT),
		"D always moves right")
	var diagonal: Vector2 = Controls.screen_move_direction(Vector2(-1, -1))
	_check(is_equal_approx(diagonal.length(), 1.0),
		"Diagonal WASD does not increase movement speed")
	# Non-laser cursor aim remains immediate; holding the laser limits
	# angle changes even if the cursor jumps to the opposite side.
	var charged_rate: float = Controls.laser_turn_rate(0.0)
	var firing_rate: float = Controls.laser_turn_rate(1.0)
	_check(is_equal_approx(charged_rate, deg_to_rad(45.0)),
		"Laser charge begins with a 45-degree/second limit")
	_check(is_equal_approx(firing_rate, deg_to_rad(5.0)),
		"Active laser is capped at 5 degrees/second")
	var release_start_rate: float = Controls.laser_release_turn_rate(0.0)
	var release_middle_rate: float = Controls.laser_release_turn_rate(0.21)
	var release_fast_rate: float = Controls.laser_release_turn_rate(0.42)
	_check(is_equal_approx(release_start_rate, firing_rate),
		"Laser release begins with the current firing turn speed")
	_check(release_middle_rate > release_start_rate and
		release_middle_rate < release_fast_rate,
		"Laser release gradually accelerates toward the cursor")
	_check(is_equal_approx(release_fast_rate, deg_to_rad(540.0)),
		"Release recovery reaches fast aiming after the easing interval")
	_check(is_equal_approx(Controls.laser_release_turn_rate(2.0),
		release_fast_rate),
		"Recovery turn speed is bounded")
	_check(is_equal_approx(Controls.capped_aim_rotation(
		0.0, PI / 2.0, release_start_rate, 1.0 / 60.0
	), release_start_rate / 60.0),
		"First release frame does not snap to a distant cursor")
	_check(charged_rate > firing_rate,
		"Laser rotation becomes slower as the charge progresses")
	_check(is_equal_approx(Controls.laser_turn_rate(0.5),
		(charged_rate + firing_rate) * 0.5),
		"Laser charge turn speed ramps smoothly")
	_check(is_equal_approx(Controls.laser_turn_rate(2.0), firing_rate),
		"Charge progress clamps after laser starts firing")
	var one_frame: float = Controls.capped_aim_rotation(
		0.0, PI / 2.0, firing_rate, 1.0 / 60.0
	)
	_check(is_equal_approx(one_frame, firing_rate / 60.0),
		"Active laser can turn only one allowed frame step")
	var other_direction: float = Controls.capped_aim_rotation(
		0.0, -PI / 2.0, firing_rate, 1.0 / 60.0
	)
	_check(is_equal_approx(other_direction, -firing_rate / 60.0),
		"Laser aims toward the cursor in either direction")
	var wrap_angle: float = Controls.capped_aim_rotation(
		PI - 0.02, -PI + 0.02, firing_rate, 1.0 / 60.0
	)
	_check(wrap_angle > PI - 0.02,
		"Capped laser turn uses shortest angle across -PI/PI")
	var finished: float = Controls.capped_aim_rotation(
		0.0, 0.001, firing_rate, 1.0 / 30.0
	)
	_check(is_equal_approx(finished, 0.001),
		"Laser does not overshoot the desired cursor heading")
	var zero_dt: float = Controls.capped_aim_rotation(
		0.0, 2.0, firing_rate, 0.0
	)
	_check(is_zero_approx(zero_dt),
		"Laser does not rotate without physics time")
	var sixty_steps: float = 0.0
	for step: int in 60:
		sixty_steps = Controls.capped_aim_rotation(
			sixty_steps, PI, firing_rate, 1.0 / 60.0
		)
	var thirty_steps: float = 0.0
	for step: int in 30:
		thirty_steps = Controls.capped_aim_rotation(
			thirty_steps, PI, firing_rate, 1.0 / 30.0
		)
	_check(is_equal_approx(sixty_steps, thirty_steps),
		"Laser turn speed is independent of frame rate")
	_check(Controls.screen_move_direction(Vector2.ZERO).is_zero_approx(),
		"No keypress results in no commanded movement")
	_check(_mapped_to_key("strafe_left", KEY_A), "A is mapped to strafe_left")
	_check(_mapped_to_key("strafe_right", KEY_D), "D is mapped to strafe_right")
	_check(_mapped_to_key("move_forward", KEY_W), "W remains forward")
	_check(_mapped_to_key("move_backward", KEY_S), "S remains backward")
	_check(_mapped_to_mouse("fire", MOUSE_BUTTON_LEFT), "Fire uses left click")
	_check(_mapped_to_mouse("secondary_ability", MOUSE_BUTTON_RIGHT), "Alternate mode uses right click")
	_check(not InputMap.has_action("secondary_charge"), "No separate charge key is needed")
	_check(not _mapped_to_key("fire", KEY_SPACE), "Space does not fire either attack")
	_check(not _mapped_to_key("secondary_ability", KEY_E), "E does not activate secondary")
	_check(_mapped_to_mouse("next_weapon", MOUSE_BUTTON_WHEEL_DOWN), "Scroll down advances")
	_check(_mapped_to_mouse("previous_weapon", MOUSE_BUTTON_WHEEL_UP), "Scroll up reverses")
	_check(_mapped_to_key("select_primary1", KEY_1), "1 selects default")
	_check(_mapped_to_key("select_primary2", KEY_2), "2 selects wave")
	_check(_mapped_to_key("select_primary3", KEY_3), "3 selects laser")
	_check(Controls.cycle_mode([0, 1, 2], 2, 1) == 0, "Cycle wraps forward")
	_check(Controls.cycle_mode([0, 1, 2], 0, -1) == 2, "Cycle wraps backward")
	_check(Controls.cycle_mode([0, 2], 0, 1) == 2, "Cycle skips locked wave")
	_check(Controls.cycle_mode([0], 0, -1) == 0, "Single unlocked mode stays selected")
	await _test_gameplay_inputs()
	_check(is_equal_approx(1.8 * 1.5, 2.7),
		"Speed multiplier scales the base Speed enemy stat to 2.7")
	if failures > 0:
		push_error(str(failures) + " player controls tests failed")
	get_tree().quit(1 if failures > 0 else 0)

## Exercise real viewport input dispatch, weapon selection and dash behavior in the main scene.
## Temporarily disable automatic physics callbacks so assertions control elapsed time.
func _test_gameplay_inputs() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Shopcontrol.bought_primary2 = true
	Shopcontrol.bought_primary3 = true
	Shopcontrol.bought_blades = true
	Shopcontrol.bought_shield = true
	Wavecontrol.reset_run()
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node2D = scene.instantiate() as Node2D
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	player.shield_skin.stop()
	await get_tree().process_frame

	var arena: Vector2 = Vector2(400, 400)
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY3, "Two scroll notches select laser")
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "Scroll down wraps to default")
	_send_mouse(MOUSE_BUTTON_WHEEL_UP, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY3, "Scroll up wraps to laser")

	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = KEY_2
	key_event.pressed = true
	get_viewport().push_input(key_event, true)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY2, "2 selects wave through viewport input")
	Shopcontrol.bought_primary3 = false
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "Wheel skips locked laser")
	Shopcontrol.bought_primary3 = true

	var original_energy: int = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(player.fire_held and player.fire_requested, "Left click starts gameplay firing")
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player._physics_process(1.0 / 60.0)
	_check(player.energy == original_energy - player.energy_cost, "Left click fires a shot")
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "Cannot switch weapons while firing")
	_check(is_equal_approx(player.shot_timer.remaining, 0.5), "Stock cooldown is half a second")
	player._physics_process(0.6)
	_check(player.energy == original_energy - player.energy_cost,
		"Holding the stock gun never repeats fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(0.01)
	_check(player.energy == original_energy - 2 * player.energy_cost,
		"A fresh click fires the next stock shot")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(0.01)
	player._physics_process(0.6)
	_check(player.energy == original_energy - 2 * player.energy_cost,
		"A click during cooldown cannot turn into buffered automatic fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	Shopcontrol.shop_open = true
	Shopcontrol.shopmoney = 1000.0
	_check(Shopcontrol.buy("primary1_autofire") and Shopcontrol.buy("primary1_fire_rate"),
		"Automatic fire and firing frequency are independent purchases")
	Shopcontrol.shop_open = false
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(0.01)
	_check(is_equal_approx(player.shot_timer.remaining, 0.5 / 1.1),
		"Purchased firing frequency reduces the real cooldown")
	player._physics_process(0.46)
	_check(player.energy == original_energy - 4 * player.energy_cost,
		"Purchased automatic fire repeats after cooldown while held")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_check(not player.fire_held, "Releasing left click stops holding Fire")

	# Both charge weapons still respond to the same held Fire input and release.
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	original_energy = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(player.MODE1_CHARGE_TIME)
	_check(player.energy == original_energy - player.energy_cost,
		"Holding left click charges and releases a wave shot")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player._physics_process(1.0 / 60.0)
	_check(is_zero_approx(player.charge_time_m1), "Wave charge resets on release")

	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	original_energy = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(player.LASER_CHARGE_TIME)
	_check(player.primary3_firing and player.energy < original_energy,
		"Holding left click charges and fires the laser")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player._physics_process(1.0 / 60.0)
	_check(not player.primary3_firing and is_zero_approx(player.charge_time_m2),
		"Laser stops and resets charge on release")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)

	# Click a real GUI surface; gameplay must not receive the press or start a shot.
	var overlay: Button = Button.new()
	overlay.position = arena - Vector2(20, 20)
	overlay.size = Vector2(40, 40)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	layer.add_child(overlay)
	await get_tree().process_frame
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(not player.fire_held and not player.fire_requested, "GUI clicks do not fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_send_mouse(MOUSE_BUTTON_RIGHT, true, arena)
	_check(not player.secondary_alt_active, "GUI right-clicks do not enable alternate mode")
	_send_mouse(MOUSE_BUTTON_RIGHT, false, arena)
	# A passing GUI surface must still suppress unhandled combat input.
	overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = arena
	motion.global_position = arena
	get_viewport().push_input(motion, true)
	_send_mouse(MOUSE_BUTTON_RIGHT, true, arena)
	_check(not player.secondary_alt_active, "Passing button does not route right-click to combat")
	_send_mouse(MOUSE_BUTTON_RIGHT, false, arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(not player.fire_requested, "Passing button does not queue primary fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	# Disabled/retracting hitboxes still must not start a shot, even without a hover event.
	overlay.disabled = true
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(not player.fire_held and not player.fire_requested, "Disabled button cannot fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_send_mouse(MOUSE_BUTTON_RIGHT, true, arena)
	_check(not player.secondary_alt_active, "Disabled button cannot trigger alternate mode")
	_send_mouse(MOUSE_BUTTON_RIGHT, false, arena)
	overlay.disabled = false
	overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	overlay.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	overlay.pressed.connect(func() -> void:
		overlay.disabled = true
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.position = Vector2(-100, -100)
	)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(overlay.disabled, "Button press still invokes its GUI action")
	_check(not player.fire_held and not player.fire_requested, "Moving button cannot leak fire")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	layer.free()

	_test_laser_mobility(player)
	_test_charge_input(player, arena)
	_test_dash(player, arena)
	_test_dash_timeout(player, arena)
	_test_anchor(player, main, arena)
	_test_anchor_heat_and_timeout(player, arena)
	_test_wave_recoil(player)
	_test_pulse(player, main, arena)
	_test_secondary_energy(player, main, arena)
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()

## Verify the laser slows steering during charge/fire and recoils once per successful burst.
## Reset the fixture to its initial weapon, heat and velocity afterward.
func _test_laser_mobility(player: Player) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.global_position = Vector2(800, 450)
	player.global_rotation = PI / 2.0
	player.velocity = Vector2.ZERO
	player.laser_heat = 0.0
	player.fire_held = true
	Input.action_press(&"move_forward")
	player.handle_movement(1.0)
	_check(is_equal_approx(player.velocity.length(), player.max_speed * player.LASER_MOVE_MULTIPLIER),
		"Charging laser reduces movement to 30 percent of normal speed")
	_check(player.velocity.normalized().is_equal_approx(Vector2.UP),
		"W moves up even while aiming right")
	Input.action_release(&"move_forward")
	player.global_rotation = 0.0
	player.velocity = Vector2.ZERO
	player.shot_timer.advance(10.0)
	player.primary3_control(player.LASER_CHARGE_TIME)
	_check(player.laser_fired_this_tick and player.velocity.is_equal_approx(
		Vector2.DOWN * player.LASER_RECOIL_SPEED), "First successful shot recoils backward")
	var recoil: Vector2 = player.velocity
	player.shot_timer.advance(1.0)
	player.primary3_control(0.02)
	_check(player.laser_fired_this_tick and player.velocity.is_equal_approx(recoil),
		"Sustained fire never repeats the initial recoil")
	player.fire_held = false
	player.primary3_control(0.0)
	_check(not player.laser_recoil_applied, "Releasing primary resets recoil for the next burst")
	player.velocity = Vector2.ZERO
	Input.action_press(&"move_forward")
	player.handle_movement(1.0)
	Input.action_release(&"move_forward")
	_check(is_equal_approx(player.velocity.length(), player.max_speed),
		"Releasing the laser restores normal movement target")
	player.velocity = Vector2.ZERO
	player.laser_heat = 0.0
	Modecontrol.set_mode(Modecontrol.PRIMARY1)

## Verify left-click routing, cancellation and fresh-button rearming in the arena.
func _test_charge_input(player: Player, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player.shield_conf = true
	player.shield_act = true
	var original_energy: int = player.energy
	_check(player._selected_crosshair() == player.crosshair, "Primary mode uses the original cursor")
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_toggle_alt(arena)
	player.secondary_control(0.2)
	_check(player.secondary_alt_active and not player.secondary_charging
		and not player.fire_held and not player.fire_requested,
		"Right-click interrupts primary fire and a held left-click cannot charge automatically")
	_check(player._selected_crosshair() == player.alternate_crosshair,
		"Idle alternate mode selects the marked cursor without needing a charge")
	_check_movement_available(player, "Idle alternate selection does not lock movement")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_send_space(true)
	_send_space(false)
	_check(not player.secondary_requested, "Space has no combat binding in alternate mode")
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(not player.fire_held and player.secondary_requested,
		"Fresh left-click queues only the alternate attack")
	player.secondary_control(0.2)
	player._update_aim_preview()
	_check(player.secondary_charging and player.aim_indicator.charging,
		"Holding left-click starts charging without holding right-click")
	_toggle_alt(arena)
	_check(not player.secondary_alt_active and not player.secondary_charging
		and not player.aim_indicator.charging and player.shield_act,
		"Second right-click cancels charge, exits alternate mode and restores shield")
	_check(not player.dash_blades.visible, "Cancelling hides charged blades")
	_check(not player.dash_ship_form.visible and player.player_skin.visible,
		"Cancelling restores the original untucked ship")
	_check(player._selected_crosshair() == player.crosshair, "Cancelling restores primary cursor")
	_check_movement_available(player, "Cancelling a charge restores movement")
	_toggle_alt(arena)
	player.secondary_control(1.0)
	_check(not player.secondary_charging, "Held left-click cannot restart a cancelled charge")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(not player.dashing and not player.dash_cooldown and player.energy == original_energy,
		"Releasing cancelled left-click neither fires nor consumes energy")
	# Cancel a queued charge even before the first physics tick.
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(not player.secondary_charging and not player.dashing and not player.secondary_alt_active,
		"Second right-click cancels a queued charge before physics")
	# Switching to alternate mode interrupts a normal primary laser charge without spending energy.
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(0.2)
	_check(player.charge_time_m2 > 0.0, "Primary laser begins charging")
	_toggle_alt(arena)
	player._physics_process(0.2)
	_check(is_zero_approx(player.charge_time_m2) and not player.fire_held
		and player.energy == original_energy, "Switching to alt cancels primary laser charge")
	_toggle_alt(arena)
	player._physics_process(0.2)
	_check(is_zero_approx(player.charge_time_m2), "Primary does not restart while left-click is held")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	Modecontrol.set_mode(Modecontrol.PRIMARY1)

## Verify charge duration, shield state, cursor preview, tap distance and exact dash travel.
func _test_dash(player: Player, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player.global_position = Vector2(350, 350)
	player.shield_conf = true
	player.shield_act = true
	var original_energy: int = player.energy
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(player.secondary_requested, "Left-click queues secondary with alternate mode selected")
	player.secondary_control(Ability.CHARGE_SECONDS * 0.5)
	_check(player.secondary_charging and not player.dashing, "Holding charges without moving")
	_check_charge_movement_lock(player, "Dash charge")
	_check(not player.shield_act and player.energy == original_energy,
		"Dash charge drops shield without consuming energy")
	player._shield_act()
	_check(not player.shield_act, "Shield cannot reactivate while charging dash")
	player._update_aim_preview()
	_check(player.dash_blades.visible and not player.dash_blades.striking
		and is_equal_approx(player.dash_blades.charge, 0.5),
		"Purchased blades grow while charging but cannot strike yet")
	_check(player.aim_indicator.charging and is_equal_approx(player.aim_indicator.fraction, 0.5),
		"Cursor charge ring reflects elapsed charge")
	_check(player.crosshair.get_size().is_equal_approx(Vector2(27, 27)),
		"Gameplay crosshair is slightly enlarged")
	_check(AimIndicator.CURSOR_HOTSPOT.is_equal_approx(Vector2(13, 13)),
		"Enlarged native crosshair retains its exact center hotspot")
	var cursor_bitmap: Image = AimIndicator.crosshair_bitmap()
	_check(cursor_bitmap.get_pixel(13, 13).a == 1.0 and
		cursor_bitmap.get_pixel(13, 13).b > 0.9, "Cursor center is opaque and bright")
	_check(is_zero_approx(cursor_bitmap.get_pixel(0, 0).a),
		"Crosshair background stays transparent")
	var alt_bitmap: Image = player.alternate_crosshair.get_image()
	_check(alt_bitmap.get_size() == cursor_bitmap.get_size() and
		alt_bitmap.get_pixel(13, 13) == cursor_bitmap.get_pixel(13, 13),
		"Alternate cursor preserves the exact primary dimensions and aim point")
	for marker: Vector2i in [
		Vector2i(6, 6), Vector2i(20, 6), Vector2i(6, 20), Vector2i(20, 20)
	]:
		_check(is_zero_approx(cursor_bitmap.get_pixelv(marker).a)
			and alt_bitmap.get_pixelv(marker).a == 1.0
			and alt_bitmap.get_pixelv(marker).b > 0.9,
			"Alternate cursor adds a bright diagonal pixel marker")
	_check(player._selected_crosshair() == player.alternate_crosshair,
		"Charging uses the alternate cursor independently of the charge ring")
	_check(not player.aim_indicator.cooling_down, "Charging and cooldown rings are exclusive")
	player.shield_skin.stop()
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "Mode switching is blocked during charge")

	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(not player.secondary_alt_active, "Firing dash returns to primary mode")
	_check(player.dashing and player.dash_cooldown, "Release starts exactly one dash")
	_check(player.dash_blades.visible and player.dash_blades.striking,
		"Released dash commits the grown blades for combat")
	_check(player.energy == original_energy - 2 and not player.aim_indicator.charging,
		"Dash costs energy once and hides the preview")
	_check(player.aim_indicator.cooling_down and is_zero_approx(player.aim_indicator.fraction),
		"Dash release starts an empty cooldown ring")
	_check(player._selected_crosshair() == player.crosshair,
		"Cooldown remains visible with primary cursor")
	var dash_distance: float = lerpf(Ability.DASH_MIN_DISTANCE, Ability.DASH_MAX_DISTANCE, 0.5)
	_check(is_equal_approx(player.dash_time_remaining * player.DASH_SPEED, dash_distance),
		"Half charge produces half-range dash")
	var start: Vector2 = player.global_position
	var direction: Vector2 = player.dash_direction
	player.global_rotation += PI
	player.handle_movement(0.1)
	_check(player.dash_trail.emitting and not player.dash_trail.local_coords,
		"Dash trail follows the burst in world space")
	_check(player.velocity.is_equal_approx(direction * player.DASH_SPEED),
		"Changing aim does not curve the dash")
	player.handle_movement(1.0)
	var expected: Vector2 = (start + direction * dash_distance).clamp(
		Vector2.ZERO, player.screen_size
	)
	_check(player.global_position.distance_to(expected) < 0.1,
		"Dash stops at its predicted charged distance")
	_check(not player.dashing and not player.dash_trail.emitting and player.shield_act,
		"Dash completion restores shield and stops trail")
	_check(not player.dash_blades.visible and not player.dash_blades.striking,
		"Blade visuals and hit state end with the dash")
	_check(player.velocity.length() <= player.max_speed + 0.001,
		"Normal movement speed returns when dash ends")
	player.dash_control(1.5)
	player._update_aim_preview()
	_check(player.aim_indicator.cooling_down and is_equal_approx(player.aim_indicator.fraction, 0.5),
		"Dash cooldown ring refills at half of the actual cooldown")
	player.dash_control(1.5)
	player._update_aim_preview()
	_check(not player.dash_cooldown and not player.aim_indicator.cooling_down,
		"Dash cooldown expires and hides its ring")

	# Tap and release before one physics tick: always execute the short dash.
	player.shield_skin.stop()
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_toggle_alt(arena)
	player.secondary_control(0.1)
	_check(is_equal_approx(player.dash_time_remaining * player.DASH_SPEED, Ability.DASH_MIN_DISTANCE),
		"Short left-click tap commits a minimum dash before toggling back")
	player.handle_movement(1.0)
	player.dash_control(3.0)
	player.energy = 1
	_check(not player._try_start_dash(player.global_position + Vector2.UP),
		"Insufficient energy prevents dashing")
	_check(player.energy == 1, "Failed dash does not consume energy")
	player.energy = 100
	Shopcontrol.bought_blades = false
	player.global_rotation = 0.0
	_check(player._try_start_dash(player.global_position), "Coincident cursor can dash forward")
	_check(player.dash_direction.is_equal_approx(Vector2.UP), "Coincident cursor uses ship heading")
	_check(not player.dash_blades.visible and not player.dash_blades.striking,
		"Dash is available with both purchase flags disabled, without blades")
	player.handle_movement(1.0)
	Shopcontrol.bought_blades = true
	player.dash_control(3.0)

	# Focus loss must cancel the charge and restore the dropped shield.
	player.shield_skin.stop()
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(0.2)
	player._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not player.secondary_charging and player.shield_act and not player.secondary_alt_active,
		"Focus loss cancels charge, restores shield and returns to primary mode")
	_check(player._selected_crosshair() == player.crosshair,
		"Focus loss restores the primary crosshair")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)

## Verify the expanded dash range, visual-only shake and exact three-second full-charge hold.
## A successful timeout consumes energy once; cancellation or failed activation resets all visuals.
func _test_dash_timeout(player: Player, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player.global_position = Vector2(800, 450)
	player.shield_skin.stop()
	player.velocity = Vector2.ZERO
	player.dash_control(player.DASH_COOLDOWN)
	player.energy = 100
	_check(Ability.DASH_MIN_DISTANCE == 150.0 and Ability.DASH_MAX_DISTANCE == 500.0,
		"Dash minimum and maximum range both increase by 25 percent")
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(Ability.CHARGE_SECONDS)
	player._update_aim_preview(0.1)
	var start: Vector2 = player.global_position
	var muzzle_position: Vector2 = player.muzzle.global_position
	var initial_shake: Vector2 = player.dash_ship_form.position - player.dash_form_rest_position
	_check(not initial_shake.is_zero_approx(), "Tucked ship visibly shakes at full charge")
	_check(player.dash_blades.position.is_equal_approx(
		player.dash_blades_rest_position + initial_shake
	), "Charging blades shake with the tucked ship")
	_check(player.global_position.is_equal_approx(start)
		and player.muzzle.global_position.is_equal_approx(muzzle_position),
		"Shake does not move the player or muzzle")
	player.secondary_control(Ability.DASH_MAX_HOLD_SECONDS - 0.01)
	player._update_aim_preview(0.0)
	_check((player.dash_ship_form.position - player.dash_form_rest_position).length()
		> initial_shake.length(), "Shake intensifies as maximum charge is held")
	_check(player.secondary_charging and not player.dashing and player.energy == 100,
		"Just under three seconds at full charge does not launch")
	player.secondary_control(0.02)
	_check(player.dashing and not player.secondary_charging and not player.secondary_alt_active
		and not player.secondary_held and player.energy == 98,
		"Three seconds at full charge automatically launches once and returns to primary")
	_check(is_equal_approx(player.dash_time_remaining * player.DASH_SPEED, 500.0),
		"Automatic dash commits maximum range")
	_check(player.dash_ship_form.position.is_equal_approx(player.dash_form_rest_position)
		and player.dash_blades.position.is_equal_approx(player.dash_blades_rest_position),
		"Ship and blades reset before actual travel")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(player.energy == 98, "Releasing after automatic dash does not repeat activation")
	player.handle_movement(1.0)
	player.dash_control(player.DASH_COOLDOWN)
	player.shield_skin.stop()

	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(Ability.CHARGE_SECONDS + 1.0)
	player._update_aim_preview(0.1)
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_check(player.dash_ship_form.position.is_equal_approx(player.dash_form_rest_position)
		and player.dash_blades.position.is_equal_approx(player.dash_blades_rest_position)
		and not player.secondary_charging and not player.dashing and player.energy == 98,
		"Cancelling charged dash clears shake without spending energy")

	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(Ability.CHARGE_SECONDS)
	player.energy = 1
	player.secondary_control(Ability.DASH_MAX_HOLD_SECONDS)
	_check(not player.dashing and not player.secondary_charging and player.energy == 1
		and not player.dash_cooldown and player.secondary_alt_active,
		"Timeout with insufficient energy cancels without starting cooldown")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_toggle_alt(arena)
	player.energy = 100


## Verify laser-only placement, capped/tap ranges, cooldown and enemy attraction without heat changes.
func _test_anchor(player: Player, main: Node2D, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.shield_skin.stop()
	player.global_position = Vector2(300, 350)
	player.laser_heat = 1.5
	player.shield_conf = true
	player.shield_act = true
	_check(not player._try_start_dash(arena), "Laser cannot use default dash")
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(2.0)
	_check_charge_movement_lock(player, "Gravity anchor charge")
	_check(not player.shield_act, "Gravity anchor charge retracts the shield")
	_check(not player.dash_ship_form.visible and player.player_skin.visible,
		"Gravity charging preserves the normal laser ship")
	player.primary3_control(0.1)
	player._on_shield_regen_timeout()
	_check(not player.shield_act, "Idle laser and recharge cannot reactivate a charging shield")
	player._update_aim_preview(0.2)
	_check(player.secondary_charging and is_equal_approx(player.aim_indicator.fraction, 1.0),
		"Anchor charge caps and waits for release")
	_check(is_equal_approx(player.aim_indicator.field_radius, Ability.ANCHOR_RADIUS),
		"Anchor preview includes attraction radius")
	_check(not is_instance_valid(player.gravity_anchor), "Anchor does not launch while held")
	_check(player.charge_ball.visible and player.charge_ball.phase == EnergyBall.Phase.CHARGING,
		"Charging visibly forms a ball at the player muzzle")
	_check(is_equal_approx(player.charge_ball.charge, 1.0), "Ball visual reflects charge")
	var previous_animation_time: float = player.charge_ball.elapsed
	player._update_aim_preview(0.1)
	_check(player.charge_ball.elapsed > previous_animation_time,
		"Ball animation continues while charge is capped")
	var launch_position: Vector2 = player.charge_ball.global_position
	_check(player.aim_indicator.origin.is_equal_approx(launch_position),
		"Throw preview starts at the actual visible muzzle ball")
	var predicted: Vector2 = player.aim_indicator.target
	var expected_flight_time: float = (
		player.global_position.distance_to(predicted) / Ability.ANCHOR_THROW_SPEED
	)
	_check(not player.charge_ball.charge_shake.is_zero_approx(),
		"Fully charged ball shakes without moving its launch origin")
	player.velocity = Vector2.ZERO
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(player.velocity.is_equal_approx(
		-launch_position.direction_to(predicted) * player.ANCHOR_RECOIL_SPEED
	), "Gravity launch recoils opposite the actual throw direction")
	_check(player.player_skin.position.is_equal_approx(player.skin_rest_position),
		"Launching restores the ship artwork position")
	_check(not player.secondary_alt_active and player._selected_crosshair() == player.crosshair,
		"Anchor launch restores primary mode and cursor")
	_check(player.shield_act, "Gravity launch restores the eligible shield immediately")
	var anchor: Anchor = player.gravity_anchor
	_check(is_instance_valid(anchor) and not player.aim_indicator.charging,
		"Release launches anchor and clears charge preview")
	if not is_instance_valid(anchor):
		return
	anchor.set_physics_process(false)
	_check(anchor.destination.is_equal_approx(predicted), "Anchor uses preview destination")
	_check(anchor.global_position.is_equal_approx(launch_position) and not player.charge_ball.visible,
		"Release transfers the muzzle ball seamlessly into the flying anchor")
	_check(anchor.visual.phase == EnergyBall.Phase.FLIGHT and anchor.trail.emitting,
		"Flying ball leaves a fading world-space pixel trail")
	_check(is_equal_approx(anchor.flight_duration, expected_flight_time),
		"Launch animation preserves previous travel timing")
	_check(player.aim_indicator.cooling_down and is_zero_approx(player.aim_indicator.fraction),
		"Laser secondary shows its independent cooldown immediately on release")
	_check(is_equal_approx(player.laser_heat, 2.55), "Anchor adds 35 percent maximum heat")
	_check(not player._try_launch_anchor(arena, 0.0), "Anchor cooldown blocks another throw")
	_check_movement_available(player, "Gravity launch restores movement")

	# Launch acceleration and deceleration are deterministic and do not change the endpoint.
	var early_speed: float = Anchor.flight_progress(0.05) - Anchor.flight_progress(0.0)
	var accelerating_speed: float = Anchor.flight_progress(0.10) - Anchor.flight_progress(0.05)
	var late_speed: float = Anchor.flight_progress(1.0) - Anchor.flight_progress(0.95)
	_check(accelerating_speed > early_speed and accelerating_speed > late_speed,
		"Anchor accelerates at launch and decelerates near arrival")
	anchor._physics_process(anchor.flight_duration * 0.5)
	var midpoint: Vector2 = launch_position.lerp(predicted, Anchor.flight_progress(0.5))
	_check(anchor.global_position.is_equal_approx(midpoint) and not anchor.deployed,
		"Flight uses eased, non-linear progress before landing")
	anchor._physics_process(anchor.flight_duration * 0.5 + 0.001)
	_check(anchor.deployed and anchor.global_position.is_equal_approx(anchor.destination),
		"Anchor travels to the exact destination and deploys")
	_check(anchor.visual.phase == EnergyBall.Phase.FIELD and not anchor.trail.emitting,
		"Landing begins the contracting field and stops trail emission")
	_check(is_equal_approx(anchor.visual.field_radius, 200.0),
		"Deployed field visual matches the enlarged 200 px attraction radius")
	_check(is_equal_approx(anchor.remaining, Ability.ANCHOR_DURATION),
		"Field retains the full four-second active lifetime")
	_check(EnergyBall.inward_radius(Ability.ANCHOR_RADIUS, 8.0, 0.2) >
		EnergyBall.inward_radius(Ability.ANCHOR_RADIUS, 8.0, 0.8), "Gravity pulse moves inward")
	_check(EnergyBall.inward_alpha(0.2) > EnergyBall.inward_alpha(0.8) and
		is_zero_approx(EnergyBall.inward_alpha(1.0)), "Inward pixels fade toward the core")
	main.call("spawn_enemy", Wavecontrol.ENEMY1)
	main.call("spawn_enemy", Wavecontrol.ENEMY4)
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemy_ai")
	var basic: EnemyShip = enemies[-2] as EnemyShip
	var tank: EnemyShip = enemies[-1] as EnemyShip
	for enemy: EnemyShip in [basic, tank]:
		enemy.set_physics_process(false)
		enemy.global_position = anchor.global_position + Vector2(175, 0)
	var initial_health: int = basic.health
	anchor._physics_process(0.1)
	_check(basic.gravity_velocity.x < 0.0, "Gravity pulls enemies at the enlarged 175 px distance")
	_check(tank.gravity_velocity.length() < basic.gravity_velocity.length(),
		"Heavier enemy resists gravitational pull")
	_check(basic.health == initial_health, "Gravity does not deal damage")
	basic.gravity_velocity = Vector2.ZERO
	basic.global_position = anchor.global_position + Vector2(201, 0)
	anchor._physics_process(0.1)
	_check(basic.gravity_velocity.is_zero_approx(), "Out-of-range enemy is unaffected")
	anchor._physics_process(4.0)
	_check(anchor.collapsing and not anchor.is_queued_for_deletion(),
		"Expired field begins a visible collapse rather than abruptly despawning")
	basic.gravity_velocity = Vector2.ZERO
	basic.global_position = anchor.global_position + Vector2(100, 0)
	anchor._physics_process(Anchor.COLLAPSE_DURATION * 0.5)
	_check(basic.gravity_velocity.is_zero_approx() and is_zero_approx(anchor.remaining),
		"Visual implosion does not extend attraction")
	_check(anchor.visual.phase == EnergyBall.Phase.COLLAPSING and
		is_equal_approx(anchor.visual.progress, 0.5), "Core collapses over elapsed time")
	anchor._physics_process(Anchor.COLLAPSE_DURATION * 0.5 + 0.001)
	_check(anchor.is_queued_for_deletion(), "Anchor is freed after visual collapse completes")
	anchor.free()
	player.dash_control(Ability.ANCHOR_COOLDOWN)
	player.laser_fired_this_tick = false
	player._update_laser_heat(0.0)
	player._update_laser_heat(10.0)
	_check(player._try_launch_anchor(player.global_position + Vector2.RIGHT * 100.0, 0.0),
		"Anchor cooldown expires")
	anchor = player.gravity_anchor
	_check(is_equal_approx(anchor.destination.distance_to(player.global_position),
		Ability.ANCHOR_MIN_DISTANCE), "Short click throws anchor only minimum range")
	anchor.free()
	# Cancel a gravity charge and confirm the muzzle ball never sticks on the ship.
	player.dash_control(Ability.ANCHOR_COOLDOWN)
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(Ability.CHARGE_SECONDS)
	_check(not player.shield_act, "A repeated full anchor charge retracts the shield")
	player._update_aim_preview(0.1)
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player.secondary_control(0.0)
	_check(not player.secondary_alt_active and not player.charge_ball.visible
		and not player.aim_indicator.charging and player.shield_act,
		"Exiting alternate mode removes the charged ball and preview and restores the shield")
	_check(is_zero_approx(player.gravity_cooldown) and not is_instance_valid(player.gravity_anchor),
		"Cancelled charge starts no cooldown and spawns no anchor")
	_check_movement_available(player, "Cancelling a full anchor charge restores movement")
	# Cancellation respects the existing laser lockout, even if the shield has energy.
	player.primary3_overheated = true
	player.shield_act = false
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player.secondary_control(0.1)
	_toggle_alt(arena)
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_check(not player.shield_act, "Cancellation does not bypass laser overheat shield lockout")
	player.primary3_overheated = false
	player._shield_act()
	basic.free()
	tank.free()

## Verify exact-capacity and insufficient-capacity throws, the five-second full-charge timeout,
## and independent post-overheat shield recovery. Reset all changed player state afterward.
func _test_anchor_heat_and_timeout(player: Player, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.gravity_cooldown = 0.0
	player.laser_heat = player.maxoverheat * 0.66
	player.velocity = Vector2.ZERO
	var energy_before: int = player.energy
	_check(not player._try_launch_anchor(arena, 1.0),
		"Insufficient heat capacity rejects a gravity throw")
	_check(player.energy == energy_before and player.velocity.is_zero_approx()
		and is_zero_approx(player.gravity_cooldown), "Rejected throw has no side effects")
	player.laser_heat = player.maxoverheat * 0.65
	player.secondary_alt_active = true
	player.secondary_held = true
	player.secondary_requested = true
	player.secondary_control(Ability.CHARGE_SECONDS + 4.99)
	_check(player.secondary_charging and not is_instance_valid(player.gravity_anchor),
		"Full charge may be held for just under five seconds")
	player.secondary_control(0.02)
	_check(is_instance_valid(player.gravity_anchor) and not player.secondary_charging
		and not player.secondary_held and not player.secondary_alt_active,
		"Five seconds at full charge automatically launches and returns to primary")
	_check(player.primary3_overheated and not player.shield_act
		and is_equal_approx(player.laser_heat, player.maxoverheat),
		"Exactly the remaining heat capacity triggers lockout")
	_check(player.energy == energy_before - Ability.ANCHOR_ENERGY_COST,
		"Timed-out gravity launch deducts the energy cost exactly once")
	if is_instance_valid(player.gravity_anchor):
		player.gravity_anchor.free()
	player.gravity_cooldown = 0.0
	_check(not player._try_launch_anchor(arena, 0.0), "Lockout rejects another gravity throw")
	player.laser_fired_this_tick = false
	player._update_laser_heat(0.0)
	player._update_laser_heat(10.0)
	_check(not player.primary3_overheated and not player.shield_act,
		"Weapon lockout ends before shield recovery")
	_check(player.energy == energy_before - Ability.ANCHOR_ENERGY_COST,
		"Lockout rejection and passive cooling do not consume more energy")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player._shield_act()
	player._on_shield_regen_timeout()
	_check(not player.shield_act, "Switching mode and regenerating cannot bypass the delay")
	player._advance_shield_recovery(player.OVERHEAT_SHIELD_RECOVERY - 0.01)
	_check(not player.shield_act, "Shield remains offline until delay expires")
	player._advance_shield_recovery(0.02)
	_check(player.shield_act, "Eligible shield restores after the extra delay")
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.laser_heat = player.maxoverheat * 0.66
	player.secondary_alt_active = true
	player.secondary_held = true
	player.secondary_requested = true
	player.secondary_control(Ability.CHARGE_SECONDS + Ability.ANCHOR_MAX_HOLD_SECONDS)
	_check(not player.secondary_charging and not player.secondary_held
		and player.secondary_alt_active and not is_instance_valid(player.gravity_anchor),
		"Insufficient capacity cancels timed-out charge without committing a shot")
	player._cancel_secondary_charge()
	player.secondary_alt_active = false
	player.laser_heat = 0.0


## Verify that charging and failed wave shots produce no impulse, while each successful shot does.
func _test_wave_recoil(player: Player) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	player.global_rotation = 0.0
	player.velocity = Vector2.ZERO
	player.fire_held = true
	player.charge_time_m1 = 0.0
	player.shot_timer.advance(10.0)
	player.primary2_control(player.MODE1_CHARGE_TIME * 0.5)
	_check(player.velocity.is_zero_approx(), "Charging wave does not recoil")
	player.primary2_control(player.MODE1_CHARGE_TIME * 0.5)
	_check(player.velocity.is_equal_approx(Vector2.DOWN * player.WAVE_RECOIL_SPEED),
		"Successful wave shot recoils backward")
	player.fire_held = false
	player.primary2_control(0.0)
	player.velocity = Vector2.ZERO


## Verify an instant right-click pulse, enlarged radius, cooldown and concurrent primary input.
func _test_pulse(player: Player, main: Node2D, arena: Vector2) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	_toggle_alt(arena)
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	_check(not player.secondary_alt_active and player._selected_crosshair() == player.crosshair,
		"Entering wave mode exits charged alternate selection")
	player.shield_skin.stop()
	main.call("spawn_enemy", Wavecontrol.ENEMY1)
	main.call("spawn_enemy", Wavecontrol.ENEMY1)
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemy_ai")
	var inner: EnemyShip = enemies[-2] as EnemyShip
	var outer: EnemyShip = enemies[-1] as EnemyShip
	for enemy: EnemyShip in [inner, outer]:
		enemy.set_physics_process(false)
	inner.global_position = player.global_position + Vector2(300, 0)
	outer.global_position = player.global_position + Vector2(326, 0)
	var hp: int = inner.health
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_toggle_alt(arena)
	_check(is_equal_approx(inner.repulsion_velocity.x, 550.0) and inner.health == hp,
		"One right-click pushes enemies within the expanded 325 px radius without damage")
	_check(inner.is_stunned() and is_equal_approx(inner.stun_remaining, Ability.pulse_stun_duration(300.0) * inner.pulse_stun_multiplier()),
		"Actual wave right-click also stuns the affected enemy")
	_check(outer.repulsion_velocity.is_zero_approx() and not outer.is_stunned(),
		"Pulse excludes targets beyond 325 px")
	_check(is_equal_approx(Pulse.radius_at(0.8), 325.0),
		"Visual pulse reaches its mechanical radius before disappearing")
	_check(player.fire_held and not player.secondary_alt_active and not player.secondary_charging,
		"Pulse preserves primary firing and never enters charged alternate mode")
	_check(player.pulse_cooldown > 0.0 and not player.dashing,
		"Wave uses independent pulse cooldown without charging")
	_check(player.shield_act, "Immediate wave pulse does not retract the shield")
	_check_movement_available(player, "Immediate wave pulse does not lock movement")
	inner.repulsion_velocity = Vector2.ZERO
	_toggle_alt(arena)
	_check(inner.repulsion_velocity.is_zero_approx(), "Repeated right-click cannot bypass cooldown")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player._physics_process(0.0)
	player._update_aim_preview()
	_check(player.aim_indicator.cooling_down and is_zero_approx(player.aim_indicator.fraction),
		"Immediate pulse starts its cooldown ring")
	player.dash_control(Ability.PULSE_COOLDOWN * 0.25)
	player._update_aim_preview()
	_check(is_equal_approx(player.aim_indicator.fraction, 0.25), "Wave cooldown refills correctly")
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player._update_aim_preview()
	_check(not player.aim_indicator.cooling_down, "Switching to a ready mode hides cooldown")
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	player._update_aim_preview()
	_check(player.aim_indicator.cooling_down and is_equal_approx(player.aim_indicator.fraction, 0.25),
		"Returning to wave shows its independent cooldown")
	player.dash_control(Ability.PULSE_COOLDOWN)
	_toggle_alt(arena)
	_check(is_equal_approx(inner.repulsion_velocity.length(), Ability.PULSE_SPEED),
		"Pulse is usable again after cooldown")
	inner.free()
	outer.free()

## Verify exact alternate costs, HUD feedback, insufficient energy guards, charge cancellation,
## exact-capacity thermal lockout and cost-free cooling with zero or positive energy.
func _test_secondary_energy(player: Player, main: Node2D, arena: Vector2) -> void:
	var energy_label: Label = main.get_node("game_hud/energy_count")
	Shopcontrol.bought_shield = true
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	player.reset_for_sandbox(9)
	var before: int = player.get_child_count()
	_check(not player._try_repulsion_pulse() and player.energy == 9
		and is_zero_approx(player.pulse_cooldown) and player.get_child_count() == before,
		"Unaffordable pulse spends nothing, creates no effect and starts no cooldown")
	_check(energy_label.text == "9 — Not enough energy",
		"Unaffordable pulse displays original low-energy warning")
	player.energy = 10
	_check(player._try_repulsion_pulse() and player.energy == 0
		and player.pulse_cooldown == Ability.PULSE_COOLDOWN,
		"Pulse spends exactly 10 energy when activated at the required balance")
	_check(energy_label.text == "0 — Out of energy", "Pulse immediately updates live HUD")
	player.energy = 25
	_check(not player._try_repulsion_pulse() and player.energy == 25,
		"Repeated pulse during cooldown charges nothing")

	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	player.reset_for_sandbox(14)
	player.secondary_alt_active = true
	player._begin_secondary()
	_check(not player.secondary_charging and player.shield_act and player.energy == 14
		and energy_label.text == "14 — Not enough energy",
		"Unaffordable anchor cannot begin charging or suppress the shield")
	player.energy = 15
	player._begin_secondary()
	_check(player.secondary_charging and not player.shield_act and player.energy == 15,
		"Gravity charge retracts shield but consumes no energy")

	# The sandbox can edit balances during a charged hold; release must recheck affordability.
	player.energy = 14
	player.secondary_elapsed = Ability.CHARGE_SECONDS
	player._finish_secondary()
	_check(player.energy == 14 and not player.secondary_charging and player.shield_act
		and not is_instance_valid(player.gravity_anchor) and player.velocity.is_zero_approx()
		and is_zero_approx(player.gravity_cooldown) and is_zero_approx(player.laser_heat),
		"Insufficient energy at release cancels without heat, recoil, cooldown or energy cost")
	_check(energy_label.text == "14 — Not enough energy",
		"Rejected anchor release displays original low-energy warning")

	player.energy = 15
	player.laser_heat = player.maxoverheat * 0.66
	_check(not player._try_launch_anchor(arena, 1.0) and player.energy == 15
		and is_zero_approx(player.gravity_cooldown),
		"Insufficient heat capacity never consumes the affordable energy cost")
	player.laser_heat = player.maxoverheat * 0.65
	_check(player._try_launch_anchor(arena, 1.0) and player.energy == 0
		and player.gravity_cooldown == Ability.ANCHOR_COOLDOWN
		and player.primary3_overheated and is_equal_approx(player.laser_heat, player.maxoverheat),
		"Successful anchor deducts exactly 15 energy and still triggers exact-capacity lockout")
	_check(energy_label.text == "0 — Out of energy", "Anchor immediately updates live HUD")
	player._update_laser_heat(0.0)
	player._update_laser_heat(10.0)
	_check(player.energy == 0 and is_zero_approx(player.laser_heat)
		and not player.primary3_overheated and player.shield_recovery_remaining > 0.0,
		"Free cooling exits thermal lockout even with no energy")
	player.energy = 30
	player.laser_heat = 1.5
	player._update_laser_heat(1.0)
	_check(player.energy == 30 and player.laser_heat < 1.5,
		"Passive cooling does not deduct energy even when energy is available")


## Assert that a charge stops both existing velocity and new WASD input at the same position.
## Releases the synthetic movement inputs before returning.
func _check_charge_movement_lock(player: Player, label: String) -> void:
	var start: Vector2 = player.global_position
	player.velocity = Vector2(120.0, -80.0)
	Input.action_press(&"move_forward")
	Input.action_press(&"strafe_right")
	player.handle_movement(0.2)
	Input.action_release(&"move_forward")
	Input.action_release(&"strafe_right")
	_check(player.velocity.is_zero_approx() and player.global_position.is_equal_approx(start),
		label + " rejects WASD and stops residual drift")

## Assert that WASD produces motion outside charged states; restore the fixture's position/velocity.
func _check_movement_available(player: Player, label: String) -> void:
	var start: Vector2 = player.global_position
	player.velocity = Vector2.ZERO
	Input.action_press(&"move_forward")
	player.handle_movement(0.2)
	Input.action_release(&"move_forward")
	_check(not player.velocity.is_zero_approx(), label)
	player.global_position = start
	player.velocity = Vector2.ZERO

## Dispatch a mouse event at viewport-local position for input-map and GUI integration checks.
func _send_mouse(button: MouseButton, pressed: bool, location: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = location
	event.global_position = location
	get_viewport().push_input(event, true)

## Click and release the right mouse button once at the supplied arena position.
func _toggle_alt(location: Vector2) -> void:
	_send_mouse(MOUSE_BUTTON_RIGHT, true, location)
	_send_mouse(MOUSE_BUTTON_RIGHT, false, location)

## Dispatch Space to verify that the former charge shortcut is no longer bound.
func _send_space(pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.pressed = pressed
	get_viewport().push_input(event, true)

## Return whether an input action contains a mouse event matching the supplied button.
func _mapped_to_mouse(action_name: String, expected: MouseButton) -> bool:
	if not InputMap.has_action(action_name):
		return false
	for event: InputEvent in InputMap.action_get_events(action_name):
		if event is InputEventMouseButton and event.button_index == expected:
			return true
	return false

## Return whether the named input action contains a physical key event matching the supplied key.
func _mapped_to_key(action_name: String, expected: Key) -> bool:
	if !InputMap.has_action(action_name):
		return false
	for event: InputEvent in InputMap.action_get_events(action_name):
		if event is InputEventKey and event.physical_keycode == expected:
			return true
	return false

## Compare angles in radians modulo a full revolution using a small tolerance.
func _same_angle(first: float, second: float) -> bool:
	return absf(wrapf(first - second, -PI, PI)) < 0.0001

## Record and print a failing control assertion.
func _check(ok: bool, label: String) -> void:
	if !ok:
		failures += 1
		printerr("FAIL: " + label)
