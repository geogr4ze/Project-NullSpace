extends Node

const Player = preload("res://scripts/player.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Controls = preload("res://scripts/combat/player_controls.gd")
const Projectile = preload("res://scripts/player_projectile.gd")
var failures: int = 0

## Defer integration tests until the game autoloads and physics world are available.
func _ready() -> void:
	call_deferred("_run")

## Exercise the actual pulse, enemy combat paths, recoveries and demand-driven support field.
func _run() -> void:
	Shopcontrol.reset_run()
	Shopcontrol.bought_primary2 = true
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	await get_tree().process_frame
	await _test_pulse(main, player)
	await _test_support(main, player)
	_test_gliding(main, player)
	await _test_contact(main, player)
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	get_tree().quit(1 if failures > 0 else 0)

## Check a real wave pulse across enemy types, including preserved heavy knockback resistance.
## Tests suppressed tank damage handling, attack cancellation, timing and nonlinear recovery.
func _test_pulse(main: Node2D, player: Player) -> void:
	Modecontrol.set_mode(Modecontrol.PRIMARY2)
	var origin: Vector2 = Vector2(800, 450)
	player.global_position = origin
	var basic: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, origin + Vector2(220, 0))
	var speedy: EnemyShip = _spawn(main, Wavecontrol.ENEMY2, origin - Vector2(220, 0))
	var tank: EnemyShip = _spawn(main, Wavecontrol.ENEMY4, origin + Vector2(0, -220))
	var rail: EnemyShip = _spawn(main, Wavecontrol.ENEMY5, origin + Vector2(0, 220))
	var mine: EnemyShip = _spawn(main, Wavecontrol.ENEMY6, origin + Vector2(160, 150))
	var support: EnemyShip = _spawn(main, Wavecontrol.ENEMY3, origin + Vector2(-160, -150))
	var outside: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, origin + Vector2(326, 0))
	var edge: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, origin + Vector2(325, 0))
	var center: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, origin)
	var targets: Array[EnemyShip] = [basic, speedy, tank, rail, mine, support]
	rail.railgun_entered = true
	rail.get_node("RGShootTimer").start(2.0)
	rail.warning_RG()
	mine._on_mine_timer_timeout()
	_check(mine.mine_attack_active, "Mine windup begins before the pulse")
	var interrupted_windup: Tween = mine.mine_attack_tween
	tank.tank_shield_hp = 13
	var mine_speed: float = mine.mine_attack_base_speed
	_check(basic.pulse_stun_multiplier() == 0.75 and speedy.pulse_stun_multiplier() == 1.0
		and support.pulse_stun_multiplier() == 1.0 and mine.pulse_stun_multiplier() == 1.5
		and tank.pulse_stun_multiplier() == 2.0 and rail.pulse_stun_multiplier() == 2.0,
		"Hull size classes increase stun duration")
	var startup_hp: Dictionary = {}
	for enemy: EnemyShip in targets:
		startup_hp[enemy.type] = enemy.health
		enemy.motion_velocity = Vector2(100, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(player._try_repulsion_pulse(), "Right-click pulse can activate in wave mode")
	_check(is_equal_approx(player.pulse_cooldown, Ability.PULSE_COOLDOWN),
		"Pulse stun retains its original cooldown")
	for enemy: EnemyShip in targets:
		_check(enemy.is_stunned() and is_equal_approx(
			enemy.stun_remaining, Ability.pulse_stun_duration(origin.distance_to(enemy.global_position))
				* enemy.pulse_stun_multiplier()
		), "Pulse stuns every in-range enemy type")
		_check(enemy.health == startup_hp[enemy.type]
			and enemy.motion_velocity.is_equal_approx(Vector2(100, 0)),
			"Pulse preserves existing momentum without doing damage")
		var expected_speed: float = Ability.PULSE_SPEED * enemy._secondary_force_multiplier()
		_check(is_equal_approx(enemy.repulsion_velocity.length(), expected_speed),
			"Pulse retains original normal/heavy knockback strength")
		_check(is_instance_valid(enemy.stun_sparks) and enemy.stun_sparks.emitting
			and not enemy.stun_sparks.local_coords
			and enemy.stun_sparks.color_ramp.sample(0.0).is_equal_approx(
				Color(1.0, 1.0, 0.0, 0.95)
			)
			and is_zero_approx(enemy.stun_sparks.color_ramp.sample(1.0).a),
			"Yellow sparks emit in world space and fade to transparent")
	_check(is_equal_approx(center.stun_remaining, 2.25)
		and is_equal_approx(edge.stun_remaining, 0.75),
		"Pulse includes its center and exact radius with maximum and minimum durations")
	_check(is_equal_approx(Ability.pulse_stun_duration(162.5), 1.5)
		and is_equal_approx(Ability.pulse_stun_duration(81.25), 2.125)
		and is_equal_approx(Ability.pulse_stun_duration(243.75), 1.125),
		"Stun duration follows quadratic falloff at quarter-radius intervals")
	_check(not outside.is_stunned() and outside.repulsion_velocity.is_zero_approx(),
		"Targets beyond the expanded 325 px radius are unaffected")
	_check(not tank.is_tank_shield_active() and tank.tank_shield_hp == 13,
		"Tank's shield drops without losing stored shield HP")
	_check(not support.support_field_can_heal(), "Stunned support cannot heal")
	_check(rail.get_node("RGShootTimer").paused and not rail.warning_sign.visible,
		"Railgun firing timer pauses and warning disappears")
	_check(mine.get_node("MineTimer").paused and not mine.mine_attack_active
		and mine.mine_attack_tween == null and not interrupted_windup.is_valid()
		and is_equal_approx(mine.speed, mine_speed),
		"Stun cancels pending mine deployment and restores its normal speed")
	# In this same tick, an old shield collider can still appear in a swept query even
	# though its logical defense is down. Neither rays nor blades may hit that phantom.
	var bullet: Projectile = (load("res://scenes/player_projectile.tscn") as PackedScene).instantiate()
	bullet.configure_mode(Modecontrol.PRIMARY1)
	bullet.position = tank.global_position + Vector2(90, 20)
	main.add_child(bullet)
	bullet.set_physics_process(false)
	bullet.previous_position = tank.global_position + Vector2(90, -20)
	bullet._physics_process(0.0)
	player.dash_blades.begin_dash(1.0)
	var blade_origin: Vector2 = tank.global_position + Vector2(110, 40)
	player.dash_blades.sweep(blade_origin, blade_origin, 0.0)
	_check(bullet.hit_targets.is_empty()
		and not player.dash_blades.hit_targets.has(tank.get_instance_id()),
		"Projectile and blade sweeps ignore the suppressed shield outside its actual hull")
	player.dash_blades.end_dash()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(tank.get_node("TankShield/ShieldCollision").disabled,
		"Tank shield's physics collision also retracts")
	tank._on_tank_shield_body_entered(bullet)
	_check(tank.health == startup_hp[Wavecontrol.ENEMY4] and bullet.hit_targets.is_empty(),
		"A suppressed shield callback cannot create a phantom hull hit")
	tank.intercept_projectile(bullet)
	_check(tank.health == startup_hp[Wavecontrol.ENEMY4] - bullet.damage
		and tank.tank_shield_hp == 13, "Ordinary shots damage the exposed hull")
	var hp_before_blade: int = tank.health
	tank.receive_dash_blade_hit(6)
	_check(tank.health == hp_before_blade - 6 and tank.tank_shield_hp == 13,
		"Blades can damage a stunned tank without damaging its shield")

	var emitted: Dictionary = {"shots": 0, "mines": 0}
	var on_shot: Callable = func(_bullet: RigidBody2D): emitted["shots"] += 1
	var on_mine: Callable = func(_mine: RigidBody2D): emitted["mines"] += 1
	Signalbus.shot_RG.connect(on_shot)
	Signalbus.mine_dispense.connect(on_mine)
	rail._on_shoot_timer_timeout()
	mine._on_mine_timer_timeout()
	mine._release_mine()
	_check(emitted["shots"] == 0 and emitted["mines"] == 0 and not mine.mine_attack_active,
		"Stunned railguns and mineships cannot fire or deploy")

	basic.rotation = 0.2
	var start_position: Vector2 = basic.global_position
	var start_heading: float = basic.rotation
	var start_velocity: Vector2 = basic.motion_velocity
	for index: int in 12:
		basic._physics_process(1.0 / 60.0)
	_check(basic.is_stunned() and basic.global_position.x > start_position.x
		and basic.motion_velocity.length() < start_velocity.length()
		and basic.motion_velocity.length() > 0.0 and is_equal_approx(basic.rotation, start_heading),
		"Knockback and decaying momentum move the stunned enemy without steering")
	var remaining: float = basic.stun_remaining
	basic.apply_stun(0.1)
	_check(is_equal_approx(basic.stun_remaining, remaining), "A shorter stun never cuts recovery short")
	basic.apply_stun(Ability.PULSE_STUN_MAX_SECONDS)
	_check(is_equal_approx(basic.stun_remaining, Ability.PULSE_STUN_MAX_SECONDS),
		"A second stun refreshes duration")
	basic.repulsion_velocity = Vector2.ZERO
	basic._physics_process(basic.stun_remaining)
	_check(not basic.is_stunned() and not basic.stun_sparks.emitting
		and is_equal_approx(basic.rotation, start_heading),
		"Stun expires without snapping heading; sparks stop emitting")
	basic._physics_process(0.05)
	var first: float = absf(wrapf(basic.rotation - start_heading, -PI, PI))
	start_heading = basic.rotation
	basic._physics_process(0.05)
	var second: float = absf(wrapf(basic.rotation - start_heading, -PI, PI))
	_check(first > 0.0 and second > first and first < 0.15,
		"Recovery accelerates turning nonlinearly instead of snapping to the target")
	for index: int in 30:
		basic._physics_process(0.05)
	var desired: float = (player.global_position - basic.global_position).angle()
	_check(absf(wrapf(basic.rotation - desired, -PI, PI)) < 0.1,
		"Recovered enemy smoothly converges on its normal target heading")

	# Expiration resumes the existing defense and attack rules rather than refilling shield HP.
	for enemy: EnemyShip in [tank, rail, mine]:
		enemy.repulsion_velocity = Vector2.ZERO
		enemy._physics_process(enemy.stun_remaining)
	_check(not tank.is_tank_shield_active() and tank.tank_shield_hp == 13,
		"Unbroken shield stays down after stun, preserving stored HP")
	tank._physics_process(1.99)
	_check(not tank.is_tank_shield_active(), "Shield remains down for two seconds")
	tank._physics_process(0.01)
	_check(tank.is_tank_shield_active(), "Unbroken shield deploys after the recovery delay")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not tank.get_node("TankShield/ShieldCollision").disabled,
		"Tank collision returns after recovery")
	_check(not rail.get_node("RGShootTimer").paused and not mine.get_node("MineTimer").paused,
		"Attack timers resume after stun")
	rail._on_shoot_timer_timeout()
	_check(emitted["shots"] == 1, "Recovered railgun can fire")
	mine._on_mine_timer_timeout()
	_check(mine.mine_attack_active, "Recovered mineship can begin a new windup")
	var recovered_windup: Tween = mine.mine_attack_tween
	recovered_windup.custom_step(2.2)
	_check(emitted["mines"] == 1 and not mine.mine_attack_active,
		"Recovered mineship completes a new real windup and deploys once")
	Signalbus.shot_RG.disconnect(on_shot)
	Signalbus.mine_dispense.disconnect(on_mine)

	# A shield that was already broken stays dropped until its original regeneration.
	tank.tank_shield_hp = 0
	tank._sync_tank_shield()
	tank.apply_stun(1.0)
	tank._physics_process(tank.stun_remaining)
	_check(not tank.is_tank_shield_active(), "Stun expiry cannot restore a broken shield")
	tank.apply_stun(1.0)
	tank._on_shield_regen_timeout()
	_check(not tank.is_tank_shield_active() and tank.tank_shield_hp == tank.max_tank_shield_hp,
		"Regeneration during stun cannot prematurely deploy the shield")
	tank._physics_process(tank.stun_remaining)
	_check(not tank.is_tank_shield_active(), "Regenerated shield respects post-stun delay")
	tank._physics_process(1.0)
	tank.apply_stun(0.2)
	tank._physics_process(0.2)
	tank._physics_process(1.0)
	_check(not tank.is_tank_shield_active(), "Renewed stun restarts the full delay")
	tank._physics_process(1.0)
	_check(tank.is_tank_shield_active(), "A regenerated shield deploys after renewed delay")
	for enemy: EnemyShip in targets + [outside, edge, center]:
		enemy.free()

## Verify healing using real sensor overlaps and deterministic per-provider physics steps.
func _test_support(main: Node2D, player: Player) -> void:
	player.global_position = Vector2(150, 150)
	var support: EnemyShip = _spawn(main, Wavecontrol.ENEMY3, Vector2(1000, 450))
	var ally: EnemyShip = _spawn(main, Wavecontrol.ENEMY4, Vector2(1200, 450))
	var second_ally: EnemyShip = _spawn(main, Wavecontrol.ENEMY4, Vector2(1100, 500))
	var distant: EnemyShip = _spawn(main, Wavecontrol.ENEMY4, Vector2(1600, 450))
	distant.health = 10
	await get_tree().physics_frame
	await get_tree().physics_frame
	support._update_support_field(0.25)
	_check(not support.support_field.visible, "A distant wounded ally cannot activate the field")
	ally.health = 74
	second_ally.health = 60
	support._update_support_field(0.125)
	_check(support.support_field_active and support.support_field.visible
		and is_equal_approx(support.support_field_progress, 0.5),
		"Any injured ally activates the existing gradual field expansion")
	support._update_support_field(0.125)
	_check(support.support_field_can_heal() and ally.health == 74,
		"Deployment consumes time without awarding unearned HP")
	for index: int in 60:
		support._update_support_field(1.0 / 60.0)
	_check(ally.health == 75 and second_ally.health == 61 and distant.health == 10,
		"One field heals every injured ally at one HP/s, capped at maximum")
	second_ally.health = 75
	support._update_support_field(2.9)
	_check(support.support_field_can_heal(), "Idle field remains active for three seconds")
	ally.health = 74
	support._update_support_field(0.1)
	_check(is_equal_approx(support.support_retraction_remaining, 3.0),
		"New healing demand resets the idle countdown")
	ally.health = 75
	support._update_support_field(2.9)
	_check(support.support_field_can_heal(), "Reset countdown grants a fresh three seconds")
	support._update_support_field(0.1)
	_check(not support.support_field_active, "Field begins retraction at three seconds")
	support._update_support_field(0.25)
	_check(not support.support_field.visible, "Field fully retracts after its existing animation")

	var extra_supports: Array[EnemyShip] = []
	for index: int in 3:
		extra_supports.append(_spawn(main, Wavecontrol.ENEMY3, Vector2(1050 + index * 20, 450)))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var providers: Array[EnemyShip] = [support]
	providers.append_array(extra_supports)
	ally.health = 20
	second_ally.health = 20
	for provider: EnemyShip in providers:
		provider._update_support_field(0.25)
	for count: int in range(1, 5):
		var previous_hp: int = ally.health
		var previous_second_hp: int = second_ally.health
		for provider: EnemyShip in providers.slice(0, count):
			provider._update_support_field(1.0)
		_check(ally.health == previous_hp + count and second_ally.health == previous_second_hp + count,
			"%d overlapping fields add %d HP/s to each injured ally" % [count, count])

	# Each support has its own healing progress, and cannot target itself.
	support.health = 10
	extra_supports[0].health = 10
	support._update_support_field(1.0)
	_check(support.health == 10 and extra_supports[0].health == 11,
		"Support heals another support but never itself")
	extra_supports[0]._update_support_field(1.0)
	_check(support.health == 11 and extra_supports[0].health == 11,
		"Other support independently returns healing")
	support._update_support_field(0.5)
	support.apply_stun(2.0)
	_check(not support.support_field_can_heal() and not support.support_field.visible
		and support.support_heal_progress.is_empty(),
		"Stun immediately retracts and cancels only this provider's pending healing")
	var hp_before: int = ally.health
	for provider: EnemyShip in providers:
		provider._update_support_field(1.0)
	_check(ally.health == hp_before + 3, "Three unstunned providers keep healing")
	extra_supports[0].receive_dash_blade_hit(1000)
	hp_before = ally.health
	for provider: EnemyShip in providers:
		provider._update_support_field(1.0)
	_check(ally.health == hp_before + 2, "Destroyed provider stops without disabling others")
	providers.erase(extra_supports[0])
	extra_supports.remove_at(0)

	support._physics_process(support.stun_remaining)
	support._update_support_field(0.25)
	hp_before = ally.health
	support._update_support_field(0.5)
	_check(support.support_field_can_heal() and ally.health == hp_before,
		"Recovered support deploys with demand but no stale healing credit")
	support._update_support_field(0.5)
	_check(ally.health == hp_before + 1, "Recovered support contributes its independent rate")
	ally.health = 74
	for provider: EnemyShip in providers:
		provider._update_support_field(1.0)
	_check(ally.health == 75, "Overlapping fields never exceed maximum HP")

	# An injured ally leaving the field starts the delay; re-entry restores demand.
	ally.health = 20
	ally.global_position = Vector2(1600, 450)
	second_ally.health = 75
	for provider: EnemyShip in providers:
		if provider.alive:
			provider.health = int(provider.hpbar.max_value)
	await get_tree().physics_frame
	await get_tree().physics_frame
	hp_before = ally.health
	support._update_support_field(2.0)
	_check(ally.health == hp_before and support.support_field_can_heal(),
		"An ally outside the sensor gets no healing during the idle delay")
	ally.global_position = Vector2(1200, 450)
	await get_tree().physics_frame
	await get_tree().physics_frame
	support._update_support_field(1.0)
	_check(ally.health == hp_before + 1
		and is_equal_approx(support.support_retraction_remaining, 3.0),
		"An injured ally re-entering the sensor resets delay and resumes healing")
	# Verify exact current-position detection without waiting for physics overlap updates.
	ally.global_position = support.global_position + Vector2(324, 0)
	hp_before = ally.health
	support._update_support_field(1.0)
	_check(ally.health == hp_before and is_equal_approx(support.support_retraction_remaining, 2.0),
		"Just outside the visible radius cannot heal even if the hull overlaps")
	ally.global_position = support.global_position + Vector2(323, 0)
	support._update_support_field(1.0)
	_check(ally.health == hp_before + 1, "Entering the radius immediately restores demand")

	# An interrupted retraction reverses continuously from its current visual scale.
	ally.health = int(ally.hpbar.max_value)
	support._update_support_field(3.125)
	_check(not support.support_field_active and is_equal_approx(support.support_field_progress, 0.5),
		"An oversized tick counts only time after the three-second delay toward retraction")
	ally.health -= 1
	support._update_support_field(0.0625)
	_check(support.support_field_active and is_equal_approx(support.support_field_progress, 0.75),
		"New demand reverses mid-retraction without snapping")
	support._update_support_field(0.0625)
	_check(support.support_field_can_heal() and ally.health == int(ally.hpbar.max_value) - 1,
		"Re-expansion finishes before awarding healing")
	support._update_support_field(1.0)
	_check(ally.health == int(ally.hpbar.max_value), "Healing resumes after re-expansion")

	for enemy: EnemyShip in providers + [ally, second_ally, distant]:
		if is_instance_valid(enemy):
			enemy.free()

## Verify all role-specific movement uses the same inertial response as the player.
func _test_gliding(main: Node2D, player: Player) -> void:
	player.global_position = Vector2(1000, 450)
	var delta: float = 1.0 / 60.0
	for enemy_type: int in [Wavecontrol.ENEMY1, Wavecontrol.ENEMY2, Wavecontrol.ENEMY4,
			Wavecontrol.ENEMY3, Wavecontrol.ENEMY5, Wavecontrol.ENEMY6]:
		var enemy: EnemyShip = _spawn(main, enemy_type, Vector2(700, 450))
		if enemy_type == Wavecontrol.ENEMY5:
			enemy.railgun_entered = true
		enemy.decision_timer = 100.0
		enemy.motion_velocity = Vector2.ZERO
		enemy._physics_process(delta)
		var first: Vector2 = enemy.motion_velocity
		var limit: float = enemy.speed
		if enemy_type == Wavecontrol.ENEMY5:
			limit = enemy.RAILGUN_RETREAT_SPEED
		_check(first.length() > 0.0 and first.length() <= limit * 1.5 * delta + 0.001,
			"Enemy type %d accelerates from rest at the shared glide rate" % enemy_type)
		var old: Vector2 = first.normalized() * limit
		enemy.motion_velocity = -old
		enemy._physics_process(delta)
		_check(enemy.motion_velocity.dot(old) < 0.0,
			"Enemy type %d retains momentum during a direction reversal" % enemy_type)
		# Stun must use the same zero-thrust glide, rather than discarding velocity.
		var initial_velocity: Vector2 = Vector2(100, 0)
		enemy.motion_velocity = initial_velocity
		enemy.apply_stun(3.0)
		_check(enemy.motion_velocity.is_equal_approx(initial_velocity),
			"Stun retains velocity for type %d" % enemy_type)
		var before_coast: Vector2 = enemy.global_position
		enemy._physics_process(0.1)
		_check(enemy.motion_velocity.is_equal_approx(Vector2(85, 0))
			and enemy.global_position.is_equal_approx(before_coast + Vector2(8.5, 0)),
			"Stunned type %d glides at the player deceleration rate" % enemy_type)
		enemy.apply_stun(3.0)
		enemy._physics_process(0.1)
		_check(enemy.motion_velocity.is_equal_approx(Vector2(72.25, 0)),
			"Renewed stun continues deceleration instead of resetting velocity")
		enemy.free()
	var coasting: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, player.global_position)
	coasting.decision_timer = 100.0
	coasting.motion_velocity = Vector2(20, 0)
	coasting._physics_process(0.1)
	_check(coasting.motion_velocity.is_equal_approx(Vector2(17, 0)),
		"A real enemy with zero desired thrust preserves decaying momentum")
	var original_acceleration: float = player.acceleration
	player.acceleration = 0.8
	coasting.motion_velocity = Vector2(100, 0)
	coasting.apply_stun(3.0)
	coasting._physics_process(0.1)
	_check(coasting.motion_velocity.is_equal_approx(Vector2(92, 0)),
		"Enemy stun coasting follows the actual player acceleration, including tuning changes")
	player.acceleration = original_acceleration
	coasting.free()
	var drifting: Vector2 = Controls.glide_velocity(Vector2(100, 0), Vector2.ZERO, 1.5, 0.1)
	_check(drifting.is_equal_approx(Vector2(85, 0)),
		"Zero thrust gradually decelerates rather than instantly stopping")
	_check(Controls.glide_velocity(Vector2(100, 0), Vector2(0, 100), 1.5, 0.1)
		.is_equal_approx(Vector2(85, 15)), "Directional changes smoothly blend velocity components")

## Check that stunned overlapping enemies do not inflict contact damage and recover normally.
func _test_contact(main: Node2D, player: Player) -> void:
	player.global_position = Vector2(600, 450)
	var enemy: EnemyShip = _spawn(main, Wavecontrol.ENEMY1, player.global_position)
	enemy.rotation = 0.0
	enemy.apply_stun(Ability.PULSE_STUN_MAX_SECONDS)
	var hits: Array[int] = [0]
	var record_hit: Callable = func(): hits[0] += 1
	Signalbus.hit.connect(record_hit)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(enemy.overlaps_body(player) and hits[0] == 0,
		"An overlapping stunned enemy cannot cause contact damage")
	enemy.detect_player()
	_check(hits[0] == 0, "A direct contact handler cannot bypass the stun")
	enemy._physics_process(enemy.stun_remaining)
	await get_tree().create_timer(1.1, false).timeout
	_check(hits[0] == 1, "Contact damage resumes on its existing interval after recovery")
	Signalbus.hit.disconnect(record_hit)
	enemy.free()

## Spawn a real registered enemy with manual physics stepping for deterministic tests.
func _spawn(main: Node2D, enemy_type: int, location: Vector2) -> EnemyShip:
	main.call("spawn_enemy", enemy_type)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1] as EnemyShip
	enemy.set_physics_process(false)
	enemy.global_position = location
	return enemy

## Record a failed assertion and continue to expose independent regressions.
func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + label)
