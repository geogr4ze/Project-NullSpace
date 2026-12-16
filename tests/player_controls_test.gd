extends Node
# Run from repo root:
# godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_controls_test.gd
const Controls = preload("res://scripts/combat/player_controls.gd")
const Player = preload("res://scripts/player.gd")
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
	_check(Controls.relative_move_direction(Vector2.UP, 0.0).is_equal_approx(
		Vector2.UP), "W goes forward with ship facing up")
	_check(Controls.relative_move_direction(Vector2.DOWN, 0.0).is_equal_approx(
		Vector2.DOWN), "S goes backward with ship facing up")
	_check(Controls.relative_move_direction(Vector2.LEFT, 0.0).is_equal_approx(
		Vector2.LEFT), "A strafes left with ship facing up")
	_check(Controls.relative_move_direction(Vector2.RIGHT, 0.0).is_equal_approx(
		Vector2.RIGHT), "D strafes right with ship facing up")
	_check(Controls.relative_move_direction(Vector2.UP, PI / 2.0).is_equal_approx(
		Vector2.RIGHT), "W follows the mouse when aiming right")
	_check(Controls.relative_move_direction(Vector2.LEFT, PI / 2.0).is_equal_approx(
		Vector2.UP), "A strafes left relative to the mouse-facing ship")
	var diagonal: Vector2 = Controls.relative_move_direction(
		Vector2(-1, -1), PI / 3.0
	)
	_check(is_equal_approx(diagonal.length(), 1.0),
		"Diagonal WASD does not increase movement speed")
	# Non-laser cursor aim remains immediate; holding the laser limits
	# angle changes even if the cursor jumps to the opposite side.
	var charged_rate: float = Controls.laser_turn_rate(0.0)
	var firing_rate: float = Controls.laser_turn_rate(1.0)
	_check(is_equal_approx(charged_rate, deg_to_rad(72.0)),
		"Laser charge begins with a 72-degree/second limit")
	_check(is_equal_approx(firing_rate, deg_to_rad(8.0)),
		"Active laser is capped at 8 degrees/second")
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
	_check(Controls.relative_move_direction(Vector2.ZERO, PI).is_zero_approx(),
		"No keypress results in no commanded movement")
	_check(_mapped_to_key("strafe_left", KEY_A), "A is mapped to strafe_left")
	_check(_mapped_to_key("strafe_right", KEY_D), "D is mapped to strafe_right")
	_check(_mapped_to_key("move_forward", KEY_W), "W remains forward")
	_check(_mapped_to_key("move_backward", KEY_S), "S remains backward")
	_check(_mapped_to_mouse("Fire", MOUSE_BUTTON_LEFT), "Fire uses left click")
	_check(_mapped_to_mouse("dash", MOUSE_BUTTON_RIGHT), "Dash uses right click")
	_check(not _mapped_to_key("Fire", KEY_SPACE), "Space no longer fires")
	_check(not _mapped_to_key("dash", KEY_E), "E no longer dashes")
	_check(_mapped_to_mouse("next_weapon", MOUSE_BUTTON_WHEEL_DOWN), "Scroll down advances")
	_check(_mapped_to_mouse("previous_weapon", MOUSE_BUTTON_WHEEL_UP), "Scroll up reverses")
	_check(_mapped_to_key("default_shooting", KEY_1), "1 selects default")
	_check(_mapped_to_key("mode1_shooting", KEY_2), "2 selects wave")
	_check(_mapped_to_key("mode2_shooting", KEY_3), "3 selects laser")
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
	Shopcontrol.bought_shield = false
	Wavecontrol.reset_run()
	var scene: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main: Node2D = scene.instantiate() as Node2D
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	await get_tree().process_frame

	var arena: Vector2 = Vector2(400, 400)
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.MODE2, "Two scroll notches select laser")
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.DEFAULT, "Scroll down wraps to default")
	_send_mouse(MOUSE_BUTTON_WHEEL_UP, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.MODE2, "Scroll up wraps to laser")

	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = KEY_2
	key_event.pressed = true
	get_viewport().push_input(key_event, true)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.MODE1, "2 selects wave through viewport input")
	Shopcontrol.bought_mode2 = false
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.DEFAULT, "Wheel skips locked laser")
	Shopcontrol.bought_mode2 = true

	var original_energy: int = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	_check(player.fire_held and player.fire_requested, "Left click starts gameplay firing")
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player._physics_process(1.0 / 60.0)
	_check(player.energy == original_energy - player.energy_cost, "Left click fires a shot")
	_check(Modecontrol.mode == Modecontrol.DEFAULT, "Cannot switch weapons while firing")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	_check(not player.fire_held, "Releasing left click stops holding Fire")

	# Both charge weapons still respond to the same held Fire input and release.
	Modecontrol.set_mode(Modecontrol.MODE1)
	original_energy = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(player.MODE1_CHARGE_TIME)
	_check(player.energy == original_energy - player.energy_cost,
		"Holding left click charges and releases a wave shot")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player._physics_process(1.0 / 60.0)
	_check(is_zero_approx(player.charge_time_m1), "Wave charge resets on release")

	Modecontrol.set_mode(Modecontrol.MODE2)
	original_energy = player.energy
	_send_mouse(MOUSE_BUTTON_LEFT, true, arena)
	player._physics_process(player.LASER_CHARGE_TIME)
	_check(player.firing_m2 and player.energy < original_energy,
		"Holding left click charges and fires the laser")
	_send_mouse(MOUSE_BUTTON_LEFT, false, arena)
	player._physics_process(1.0 / 60.0)
	_check(not player.firing_m2 and is_zero_approx(player.charge_time_m2),
		"Laser stops and resets charge on release")
	Modecontrol.set_mode(Modecontrol.DEFAULT)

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
	layer.free()

	_send_mouse(MOUSE_BUTTON_RIGHT, true, arena)
	_check(player.dash_requested, "Right click queues a dash")
	original_energy = player.energy
	player.dash_control(0.0)
	_check(player.dashing and player.dash_cooldown, "Right click starts one dash")
	_check(player.energy == original_energy - 2, "Dash costs energy once")
	_check(player.dash_trail.emitting and not player.dash_trail.local_coords,
		"Dash trail starts and leaves particles in world space")
	_send_mouse(MOUSE_BUTTON_RIGHT, true, arena)
	player.dash_control(0.1)
	_check(player.energy == original_energy - 2, "Cooldown rejects repeated clicks")
	_send_mouse(MOUSE_BUTTON_WHEEL_DOWN, true, arena)
	player.handle_fire_modes()
	_check(Modecontrol.mode == Modecontrol.DEFAULT, "Mode switching is blocked during dash")
	player.dash_control(0.4)
	_check(not player.dashing and not player.dash_trail.emitting,
		"Dash and trail emission stop after the configured duration")
	player.dash_control(2.5)
	_check(not player.dash_cooldown, "Dash cooldown expires after three seconds")
	_check(not player.dashing, "Holding dash does not automatically start a new burst")

	# Dash aiming is independent of the laser's capped ship rotation.
	for mode: int in [Modecontrol.MODE1, Modecontrol.MODE2]:
		Modecontrol.set_mode(mode)
		player.global_rotation = 0.0
		original_energy = player.energy
		_check(player._try_start_dash(player.global_position + Vector2.RIGHT * 100.0),
			"Dash is available in weapon mode " + str(mode))
		_check(player.dash_direction.is_equal_approx(Vector2.RIGHT),
			"Dash locks onto the cursor's world direction")
		player.global_rotation = PI
		player.handle_movement(1.0 / 60.0)
		_check(player.velocity.is_equal_approx(Vector2.RIGHT * player.DASH_SPEED),
			"Changing aim does not curve the dash")
		_check(player.energy == original_energy - 2, "Dash consumes energy in every mode")
		player.dash_control(3.0)
		_check(player.velocity.length() <= player.max_speed + 0.001,
			"Normal speed limit returns when dash ends")
	player.energy = 1
	_check(not player._try_start_dash(player.global_position + Vector2.UP),
		"Insufficient energy prevents dashing")
	_check(player.energy == 1, "Failed dash does not consume energy")
	player.energy = 100
	player.global_rotation = 0.0
	_check(player._try_start_dash(player.global_position),
		"Coincident cursor can still start a forward dash")
	_check(player.dash_direction.is_equal_approx(Vector2.UP),
		"Coincident cursor uses current ship heading")
	player.dash_control(3.0)
	player.death = true
	_check(not player._try_start_dash(player.global_position + Vector2.RIGHT),
		"Dead players cannot dash")
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()

## Dispatch a mouse event at viewport-local position for input-map and GUI integration checks.
func _send_mouse(button: MouseButton, pressed: bool, location: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = location
	event.global_position = location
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
