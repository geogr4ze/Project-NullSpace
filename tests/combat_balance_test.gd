extends Node

const Player = preload("res://scripts/player.gd")
const EnemyBullet = preload("res://scripts/enemy5_projectile.gd")
const Mine = preload("res://scripts/enemy6_mine.gd")
const Squad = preload("res://scripts/ai/enemy_squad_manager.gd")
var failures: int = 0


## Run balance checks after the scene tree and autoloads initialize.
func _ready() -> void:
	call_deferred("_run")


## Exercise the real campaign scene with deterministic positions and disabled automatic ticks.
## Cleanup all fixtures and report failure via the test process exit code.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var arena: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(arena)
	var player: Player = arena.ship
	player.set_physics_process(false)
	var center: Vector2 = player.get_viewport_rect().get_center()
	player.global_position = center
	var manager: Squad = arena.get_node("EnemySquadManager")
	manager.set_physics_process(false)
	_test_mobility(player)
	_test_laser(player)
	_test_tanks(arena, player, center)
	_test_flanks(arena, player, manager, center)
	_test_rail_spacing(arena, player, center)
	_test_orbs(arena, player, manager, center)
	_test_mine_damage(arena, center)
	arena.free()
	print("Combat balance tests: ", failures, " failures")
	get_tree().quit(1 if failures else 0)


## Spawn a registered enemy at a world point and freeze its automatic movement and timers.
func _spawn(arena: Node2D, type: int, point: Vector2) -> EnemyShip:
	var enemy: EnemyShip = arena.spawn_enemy(type, -1, -1, point)
	enemy.set_physics_process(false)
	enemy.get_node("RGShootTimer").stop()
	enemy.get_node("MineTimer").stop()
	return enemy


## Verify shield-only damage, hull slow duration, nonstacking repeated hits,
## the independent world-space SPEAR impulse, and the longer shield clock.
func _test_mobility(player: Player) -> void:
	player.max_shield = 50
	player.shield = 50
	player.shield_conf = true
	player.shield_act = true
	player.velocity = Vector2(0, 120)
	player.damage_taken(Player.RAILGUN, Vector2.INF, Vector2.RIGHT)
	_check(player.shield == 25 and player.health == player.max_health
		and player.hull_slow_remaining == 0.0 and player.velocity == Vector2(0, 120),
		"Shield damage leaves existing momentum and thrust unchanged")
	_check(player.spear_knockback == Vector2.RIGHT * Player.SPEAR_KNOCKBACK_SPEED,
		"SPEAR produces independent additive world-space knockback")
	_check(is_equal_approx(player.shield_regen_timer.wait_time, 20.0),
		"Player shield waits twenty seconds before recovery")
	var initial: Vector2 = player.global_position
	player.handle_movement(1.0 / 60.0)
	_check(player.global_position.x > initial.x and player.global_position.y > initial.y,
		"Knockback adds movement without canceling prior perpendicular glide")
	player.spear_knockback = Vector2.ZERO
	player.shield_act = false
	player.velocity = Vector2(0, 100)
	player.damage_taken(Player.BASIC)
	_check(is_equal_approx(player.hull_slow_remaining, 0.3) and player.velocity.is_equal_approx(Vector2(0, 60)),
		"Hull damage immediately reduces mobility for 0.3 seconds")
	player.damage_taken(Player.BASIC)
	_check(player.velocity.is_equal_approx(Vector2(0, 60)) and is_equal_approx(player.hull_slow_remaining, 0.3),
		"Repeated hull hits refresh rather than multiply slowdown")
	player.handle_movement(0.15)
	player.handle_movement(0.15)
	_check(is_zero_approx(player.hull_slow_remaining), "Hull slow expires in active time")
	player.reset_for_sandbox(150)


## Verify the beam is solid until its tapered endpoint and preserves its real range.
func _test_laser(player: Player) -> void:
	var core: Line2D = player.laser_beam.get_node("Core")
	var length: float = Shopcontrol.projectile_range(Modecontrol.PRIMARY3)
	_check(core.points[-1] == Vector2(0, -length)
		and is_equal_approx(core.points[1].y, -length + player.LASER_FIZZLE_LENGTH)
		and core.gradient.sample(0.5).a > 0.99 and core.gradient.sample(1.0).a == 0.0
		and core.width_curve.sample(0.5) > 0.99 and core.width_curve.sample(1.0) == 0.0,
		"Laser tapers and fizzles at the purchased maximum range")


## Verify a simultaneous antenna volley, parallel stock shots, purple flashes, additive recoil,
## fixed damage, unchanged sound and no warning; verify cooldown, stun and flash reuse.
func _test_tanks(arena: Node2D, player: Player, center: Vector2) -> void:
	var tank: EnemyShip = _spawn(arena, Wavecontrol.ENEMY4, center - Vector2(300, 0))
	tank.rotation = 0.0
	tank.motion_velocity = Vector2(18.0, 42.0)
	var initial_velocity: Vector2 = tank.motion_velocity
	player.primary1_shot_audio.stop()
	var shots: Array[EnemyBullet] = []
	var observe: Callable = func(body: RigidBody2D) -> void:
		shots.append(body as EnemyBullet)
	Signalbus.shot_RG.connect(observe)
	tank._update_tank_attack(7.9)
	_check(shots.is_empty() and tank.motion_velocity == initial_velocity,
		"Tank does not fire or recoil early")
	tank._update_tank_attack(0.11)
	_check(shots.size() == 2 and not tank.warning_sign.visible,
		"Tank fires both barrels simultaneously without a warning after eight seconds")
	_check(tank.motion_velocity.is_equal_approx(
		initial_velocity + Vector2.LEFT * 2.0 * Player.PRIMARY1_RECOIL_SPEED),
		"Both shots contribute ordinary backward recoil without cancelling existing glide")
	if shots.size() == 2:
		_check_tank_volley(tank, shots, 0)
		_check(shots[0].position.distance_to(shots[1].position) > 18.0,
			"Parallel shots originate from distinct cockpit antennas")
		var shot_audio: AudioStreamPlayer2D = player.primary1_shot_audio.world_voices[0].node
		_check(shot_audio.playing and shot_audio.stream.resource_path
			== "res://assets/audio/primary1_shot.wav"
			and shot_audio.global_position.distance_to(tank.tank_muzzles[0].global_position)
				< 0.01, "Tank retains the existing positional Ion Blaster sound")
		player.shield_act = false
		var before: int = player.health
		for bullet: EnemyBullet in shots:
			bullet._on_area_2d_body_entered(player)
			bullet._on_area_2d_body_entered(player)
			_check(bullet.is_queued_for_deletion(), "Tank bullet disappears on contact")
		_check(player.health == before - 6 and player.spear_knockback == Vector2.ZERO,
			"Each antenna's projectile deals three damage only once")
	var initial_flashes: Array = tank.tank_muzzle_flashes.duplicate()
	for flash in tank.tank_muzzle_flashes:
		flash._process(flash.DURATION)
		_check(not flash.visible and not flash.is_processing(),
			"Each muzzle flash expires and stops processing like the player's flash")
	tank._update_tank_attack(7.9)
	_check(shots.size() == 2, "No second volley before cooldown finishes")
	tank.rotation = PI * 0.5
	initial_velocity = tank.motion_velocity
	tank._update_tank_attack(0.11)
	_check(shots.size() == 4 and tank.tank_muzzle_flashes == initial_flashes,
		"Next volley reuses the two existing flash nodes")
	_check(tank.motion_velocity.is_equal_approx(
		initial_velocity + Vector2.UP * 2.0 * Player.PRIMARY1_RECOIL_SPEED),
		"Recoil follows the actual barrel direction after a turn")
	if shots.size() == 4:
		_check_tank_volley(tank, shots, 2)
	tank.apply_stun(1.0)
	tank._update_tank_attack(10.0)
	_check(shots.size() == 4, "Stunned Tank does not fire")
	_check(tank.get_node("%ShieldRegen").wait_time == 18.0,
		"Broken Tank shield cooldown increased to eighteen seconds")
	Signalbus.shot_RG.disconnect(observe)
	for bullet: EnemyBullet in shots:
		bullet.queue_free()
	tank.free()
	player.reset_for_sandbox(150)
	player.global_position = center


## Inspect two observed bullets and their reusable flashes in the firing tick.
## Requires a ready Tank and two shots starting at first_shot; does not advance physics.
func _check_tank_volley(tank: EnemyShip, shots: Array[EnemyBullet], first_shot: int) -> void:
	var heading: Vector2 = Vector2.RIGHT.rotated(tank.global_rotation)
	var stock_speed: float = absf(Modecontrol.modes[Modecontrol.PRIMARY1]["bullet_speed"])
	for index: int in tank.tank_muzzles.size():
		var bullet: EnemyBullet = shots[first_shot + index]
		var muzzle: Marker2D = tank.tank_muzzles[index]
		var flash = tank.tank_muzzle_flashes[index]
		_check(bullet.tank_shot and bullet.position.is_equal_approx(muzzle.global_position)
			and bullet.linear_velocity.distance_to(heading * stock_speed) < 0.01
			and bullet.get_node("Sprite2D").texture == EnemyBullet.TANK_SHOT_TEXTURE
			and not bullet.trail.emitting, "Each barrel launches a parallel stock purple shot")
		_check(flash.visible and flash.is_processing() and flash.flash_alpha() == 1.0
			and flash.global_position.is_equal_approx(muzzle.global_position)
			and Vector2.UP.rotated(flash.global_rotation).is_equal_approx(heading)
			and flash.outer_tint == flash.PURPLE and flash.middle_tint == flash.LAVENDER
			and flash.inner_tint == flash.PALE_PURPLE, "Purple flash starts at each actual muzzle")
		for spark_velocity: Vector2 in flash.spark_velocities:
			_check(spark_velocity.normalized().dot(heading) > 0.8,
				"Each flash emits forward sparks")


## Verify all Razor Wings launch when staging expires even with a stalled member,
## and a ship within 150 pixels always targets the player, including during staging.
func _test_flanks(arena: Node2D, player: Player, manager: Squad, center: Vector2) -> void:
	var wings: Array[EnemyShip] = []
	for index: int in 5:
		var wing: EnemyShip = _spawn(arena, Wavecontrol.ENEMY2,
			center + Vector2(350 + index * 20, 0))
		wings.append(wing)
	var tank: EnemyShip = _spawn(arena, Wavecontrol.ENEMY4, center + Vector2(200, 0))
	wings[0].cover_tank = tank
	manager._assign_protectors()
	_check(wings[0].flank_state == 1 and wings[0]._movement_goal() != player.global_position,
		"Razor Wing flanks stage despite valid covering tank")
	wings[1].global_position = center + Vector2(149, 0)
	_check(wings[1]._movement_goal() == player.global_position,
		"Within 150 pixels, a staging Razor Wing attacks directly")
	manager.pincer_staging_seconds = 0.0
	manager._assign_protectors()
	for wing: EnemyShip in wings:
		_check(wing.flank_state == 2, "All Razor Wings attack on deadline")
		wing.free()
	tank.free()


## Verify closely grouped and exactly overlapping SPEARs independently separate.
func _test_rail_spacing(arena: Node2D, player: Player, center: Vector2) -> void:
	player.global_position = center - Vector2(500, 0)
	var a: EnemyShip = _spawn(arena, Wavecontrol.ENEMY5, center + Vector2(320, 0))
	var b: EnemyShip = _spawn(arena, Wavecontrol.ENEMY5, a.global_position)
	a.railgun_entered = true
	b.railgun_entered = true
	a._update_ai_decision()
	b._update_ai_decision()
	_check(a.separation.length() > 0.9 and a.separation.dot(b.separation) < -0.9,
		"Overlapping SPEARs choose opposing separation directions")
	b.global_position += Vector2(0, 110)
	a._update_ai_decision()
	b._update_ai_decision()
	_check(a.separation.y < 0.0 and b.separation.y > 0.0,
		"SPEARs keep spreading beyond ordinary enemy spacing")
	a.free()
	b.free()
	player.global_position = center


## Verify independent ORB destinations, longer deployment intervals and unique Tank escort.
func _test_orbs(arena: Node2D, player: Player, manager: Squad, center: Vector2) -> void:
	var a: EnemyShip = _spawn(arena, Wavecontrol.ENEMY6, center + Vector2(100, 0))
	var b: EnemyShip = _spawn(arena, Wavecontrol.ENEMY6, center + Vector2(110, 0))
	var first: Vector2 = a._movement_goal()
	var second: Vector2 = b._movement_goal()
	_check(first.distance_to(second) > 100.0, "Nearby ORBs choose different patrol cells")
	player.global_position += Vector2(0, 180)
	_check(a._movement_goal() == first and b._movement_goal() == second,
		"ORB patrol destinations are independent of player movement")
	_check(a.get_node("MineTimer").wait_time >= 12.0
		and a.get_node("MineTimer").wait_time <= 30.0, "ORB cooldown range increased")
	b.free()
	var tank1: EnemyShip = _spawn(arena, Wavecontrol.ENEMY4, a.position + Vector2(-80, 0))
	var tank2: EnemyShip = _spawn(arena, Wavecontrol.ENEMY4, a.position + Vector2(80, 0))
	manager._assign_protectors()
	_check((tank1.protection_target == a) != (tank2.protection_target == a),
		"Exactly one Tank may escort an ORB")
	var escort: EnemyShip = tank1 if tank1.protection_target == a else tank2
	_check(is_equal_approx(escort._movement_goal().distance_to(a.global_position),
		escort.TANK_SCREENING_DISTANCE), "Escort screens the ORB from the player")
	tank1.free()
	tank2.free()
	a.free()
	player.global_position = center


## Verify each enemy in the active mine radius receives exactly two hull damage
## including a Tank, and entering enemies receive damage only once per blast.
func _test_mine_damage(arena: Node2D, center: Vector2) -> void:
	var inside: EnemyShip = _spawn(arena, Wavecontrol.ENEMY4, center + Vector2(150, 0))
	var outside: EnemyShip = _spawn(arena, Wavecontrol.ENEMY3, center + Vector2(400, 0))
	var mine: Mine = load("res://scenes/enemy6_mine.tscn").instantiate()
	mine.position = center
	arena.add_child(mine)
	var inside_hp: int = inside.health
	var outside_hp: int = outside.health
	mine.explosion()
	mine._show_blast_hold(0.1)
	_check(inside.health == inside_hp - 2 and outside.health == outside_hp,
		"Mine deals two damage once to enemies inside its radius")
	outside.global_position = center + Vector2(0, 150)
	mine._show_blast_hold(0.2)
	mine._show_blast_hold(0.3)
	_check(outside.health == outside_hp - 2 and inside.health == inside_hp - 2,
		"An enemy entering the blast is damaged once, without repeated damage")
	mine.free()
	inside.free()
	outside.free()


## Record each failed assertion without interrupting the remaining checks.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
