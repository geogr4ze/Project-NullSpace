extends Node
# Run with: godot --headless --path . res://tests/test_runner.tscn -- res://tests/enemy_tactics_test.gd
const Tactics = preload("res://scripts/ai/enemy_tactics.gd")
var failures: int = 0

## Defer the tactics tests until the scene tree is ready.
func _ready() -> void:
	call_deferred("_run")

## Exercise tactical positioning, interception, avoidance and related deterministic helper behavior using test fixtures.
func _run() -> void:
	var player: Vector2 = Vector2(0, 0)
	var tank: Vector2 = Vector2(120, 0)
	_check(Tactics.tank_is_in_front(player, tank, Vector2(270, 0)),
		"Enemy directly behind an on-screen tank should seek cover")
	_check(!Tactics.tank_is_in_front(player, tank, Vector2(70, 0)),
		"Enemy closer to player than tank must continue attacking")
	_check(!Tactics.tank_is_in_front(player, tank, Vector2(135, 0)),
		"Enemy alongside the tank must not treat it as cover")
	_check(!Tactics.tank_is_in_front(player, tank, Vector2(270, 240)),
		"Enemy far off to the side must not treat tank as cover")
	_check(!Tactics.tank_is_in_front(player, Vector2.ZERO, Vector2(270, 0)),
		"Tank at player position is invalid cover")
	_check(!Tactics.tank_is_in_front(player, Vector2(300, 0), Vector2(180, 0)),
		"Tank behind enemy is not cover")
	var center: Vector2 = Tactics.formation_target(player, tank, 0)
	var left: Vector2 = Tactics.formation_target(player, tank, -1)
	var right: Vector2 = Tactics.formation_target(player, tank, 1)
	_check(center.x > tank.x and is_equal_approx(center.y, tank.y),
		"Formation slots must stay behind the tank")
	_check(left.y < center.y and right.y > center.y,
		"Different lanes must spread enemies behind the tank")
	# Turning by interpolation must respect time rather than rendering FPS.
	var one_step: float = Tactics.smooth_heading(0.0, PI / 2.0, 5.0, 1.0 / 60.0)
	_check(one_step > 0.0 and one_step < PI / 2.0,
		"Smooth turning advances without snapping to the destination")
	var sixty_steps: float = 0.0
	for i: int in 60:
		sixty_steps = Tactics.smooth_heading(sixty_steps, PI / 2.0, 5.0, 1.0 / 60.0)
	var thirty_steps: float = 0.0
	for i: int in 30:
		thirty_steps = Tactics.smooth_heading(thirty_steps, PI / 2.0, 5.0, 1.0 / 30.0)
	_check(absf(sixty_steps - thirty_steps) < 0.001,
		"Turn smoothing is independent of rendering frame rate")
	var player_position: Vector2 = Vector2.ZERO
	var tank_position: Vector2 = Vector2(500.0, 0.0)
	var support_position: Vector2 = Vector2(900.0, 150.0)
	var guard_goal: Vector2 = Tactics.tank_defense_target(
		tank_position, player_position, support_position, 150.0, 0.7
	)
	_check((guard_goal - tank_position).dot(
		player_position - tank_position) > 0.0,
		"Protecting a support never makes a tank retreat from the player")
	# The tank evaluates each in-flight projectile's captured weapon mode.
	# Switching the player's active weapon cannot change an existing shot.
	_check(!Tactics.can_evade_weapon(Wavecontrol.ENEMY4, Modecontrol.PRIMARY1),
		"Tank ignores default fire")
	_check(!Tactics.can_evade_weapon(Wavecontrol.ENEMY4, Modecontrol.PRIMARY2),
		"Tank ignores wave fire")
	_check(Tactics.can_evade_weapon(Wavecontrol.ENEMY4, Modecontrol.PRIMARY3),
		"Tank evades the damaging laser")
	for non_tank: int in [
		Wavecontrol.ENEMY1, Wavecontrol.ENEMY2, Wavecontrol.ENEMY3,
		Wavecontrol.ENEMY5, Wavecontrol.ENEMY6
	]:
		_check(Tactics.can_evade_weapon(non_tank, Modecontrol.PRIMARY1),
			"Non-tank enemies still evade default fire")
		_check(Tactics.can_evade_weapon(non_tank, Modecontrol.PRIMARY2),
			"Non-tank enemies still evade wave fire")
		_check(Tactics.can_evade_weapon(non_tank, Modecontrol.PRIMARY3),
			"Non-tank enemies still evade laser fire")
	# Evasion is based on existing bullets and relative motion, not aim.
	var velocity: Vector2 = Vector2(1000, 0)
	var center_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(250, 0), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(center_dodge.y > 0.5 and absf(center_dodge.x) < 0.01,
		"An approaching center hit causes a sideways dodge")
	var side_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(250, -45), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(side_dodge.y < 0.0, "Dodge away from the predicted collision")
	var outside_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(250, 130), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(outside_dodge == Vector2.ZERO, "No dodge for a predicted miss")
	var behind_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(-200, 0), Vector2.ZERO, 100.0, 0.7, -1.0
	)
	_check(behind_dodge == Vector2.ZERO, "No dodge for a receding projectile")
	var far_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(1200, 0), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(far_dodge == Vector2.ZERO, "No dodge beyond prediction horizon")
	var quarter_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(250, 50), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(quarter_dodge.y > 0.0 and quarter_dodge.y < center_dodge.y,
		"Glancing collisions produce weaker dodges")
	var near_dodge: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(100, 0), Vector2.ZERO, 100.0, 0.7, 1.0
	)
	_check(near_dodge.length() > center_dodge.length(), "Earlier impact is more urgent")
	var moving_into_path: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(500, 150), Vector2(0, -300), 30.0, 0.7, -1.0
	)
	_check(moving_into_path.length() > 0.5, "Predict collisions with moving enemies")
	var moving_away: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(500, 0), Vector2(0, 300), 30.0, 0.7, 1.0
	)
	_check(moving_away == Vector2.ZERO, "No dodge when enemy motion avoids collision")
	var equal_velocity: Vector2 = Tactics.projectile_evasion(
		player, velocity, Vector2(100, 0), velocity, 30.0, 0.7, 1.0
	)
	_check(equal_velocity == Vector2.ZERO, "No approach at equal velocities")
	var predicted: Vector2 = Tactics.predicted_intercept(
		Vector2(400, 0), player, Vector2(200, 0), 200.0)
	_check(predicted.x > player.x, "Fast enemies should lead a moving player")
	var retreat: Vector2 = Tactics.ranged_target(Vector2(80, 0), player, 250.0, 450.0, 1.0)
	_check(retreat.x > 80.0, "Ranged enemies should retreat when too close")
	var approach: Vector2 = Tactics.ranged_target(Vector2(900, 0), player, 250.0, 450.0, 1.0)
	_check(approach.x < 900.0, "Ranged enemies should approach when too far away")
	# Railguns hold a safe firing position and retreat inside the viewport.
	var arena: Rect2 = Rect2(155, 155, 1390, 590)
	var distant: Vector2 = Vector2(1450, 450)
	_check(Tactics.railgun_target(distant, Vector2(400, 450), arena, 650.0, 1.0) == distant,
		"Railgun holds its rear firing position instead of closing range")
	var close_ship: Vector2 = Vector2(1000, 450)
	var close_player: Vector2 = Vector2(800, 450)
	var escape: Vector2 = Tactics.railgun_target(close_ship, close_player, arena, 650.0, 1.0)
	_check(escape.distance_to(close_player) > close_ship.distance_to(close_player),
		"Railgun retreats when the player approaches")
	var edge_ship: Vector2 = Vector2(1545, 450)
	var edge_player: Vector2 = Vector2(1400, 450)
	var edge_escape: Vector2 = Tactics.railgun_target(edge_ship, edge_player, arena, 650.0, 1.0)
	_check(edge_escape == Tactics.clamp_to_arena(edge_escape, arena) and
		edge_escape.distance_to(edge_player) > edge_ship.distance_to(edge_player),
		"Railgun retreats sideways at the boundary rather than leaving the screen")
	var entry: Vector2 = Tactics.railgun_target(Vector2(1800, 450), close_player, arena, 650.0, 1.0)
	_check(entry.is_equal_approx(Vector2(1545, 450)), "Railgun enters fully from the right before holding position")
	_test_live_boundary()
	if failures > 0:
		push_error(str(failures) + " enemy tactics tests failed")
	get_tree().quit(1 if failures > 0 else 0)

## Exercise all ordinary hulls in the actual scene; preserve spawn entry and along-edge drift.
func _test_live_boundary() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.ship.set_physics_process(false)
	for type: int in [Wavecontrol.ENEMY1, Wavecontrol.ENEMY2, Wavecontrol.ENEMY3,
			Wavecontrol.ENEMY4, Wavecontrol.ENEMY6]:
		var enemy: EnemyShip = game.spawn_enemy(type, -1, -1, Vector2(800, 450))
		enemy.set_physics_process(false)
		var arena: Rect2 = enemy._hull_arena()
		var edge: Vector2 = Vector2(arena.end.x, arena.get_center().y)
		game.ship.global_position = edge - Vector2(100, 0)
		enemy.global_position = edge
		var escape: Vector2 = enemy._bounded_goal(edge + Vector2(200, 0), arena)
		_check(absf(escape.y - edge.y) > 20.0 and arena.grow(0.01).has_point(escape),
			"Blocked enemy retreat finds a lateral route inside the arena")
		enemy.motion_velocity = Vector2(200, 50)
		enemy.repulsion_velocity = Vector2(300, 0)
		enemy._apply_external_motion(0.1)
		_check(is_equal_approx(enemy.global_position.x, edge.x) and enemy.global_position.y > edge.y
			and enemy.motion_velocity.x == 0.0 and enemy.motion_velocity.y > 0.0,
			"Edge blocks outward inertia but preserves tangential glide")
		enemy.global_position = edge + Vector2(120, 0)
		enemy.motion_velocity = Vector2(-100, 0)
		enemy._apply_external_motion(0.1)
		_check(enemy.global_position.x > edge.x and enemy.global_position.x < edge.x + 120.0,
			"Offscreen entry remains continuous")
		enemy.free()
	game.free()


## Increment failure count and print the supplied description when condition is false.
func _check(condition: bool, description: String) -> void:
	if !condition:
		failures += 1
		printerr("FAIL: " + description)
