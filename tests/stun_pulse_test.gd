extends Node

const Player = preload("res://scripts/player.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Projectile = preload("res://scripts/bullet.gd")
var failures: int = 0

## Defer integration tests until the game autoloads and physics world are available.
func _ready() -> void:
	call_deferred("_run")

## Exercise the actual pulse, enemy combat paths, recoveries and demand-driven support field.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	await get_tree().process_frame
	await _test_pulse(main, player)
	await _test_support(main, player)
	await _test_contact(main, player)
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	get_tree().quit(1 if failures > 0 else 0)

## Check a real wave pulse across enemy types, including preserved heavy knockback resistance.
## Tests suppressed tank damage handling, attack cancellation, timing and nonlinear recovery.
func _test_pulse(main: Node2D, player: Player) -> void:
	Modecontrol.set_mode(Modecontrol.MODE1)
	var origin: Vector2 = Vector2(800, 450)
	player.global_position = origin
	var basic: EnemyShip = _spawn(main, Wavecontrol.BASIC, origin + Vector2(220, 0))
	var speedy: EnemyShip = _spawn(main, Wavecontrol.SPEED, origin - Vector2(220, 0))
	var tank: EnemyShip = _spawn(main, Wavecontrol.TANK, origin + Vector2(0, -220))
	var rail: EnemyShip = _spawn(main, Wavecontrol.RAILGUN, origin + Vector2(0, 220))
	var mine: EnemyShip = _spawn(main, Wavecontrol.MINESHIP, origin + Vector2(160, 150))
	var support: EnemyShip = _spawn(main, Wavecontrol.SUPPORT, origin + Vector2(-160, -150))
	var outside: EnemyShip = _spawn(main, Wavecontrol.BASIC, origin + Vector2(251, 0))
	var targets: Array[EnemyShip] = [basic, speedy, tank, rail, mine, support]
	rail.railgun_entered = true
	rail.get_node("RGShootTimer").start(2.0)
	rail.warning_RG()
	mine._on_mine_timer_timeout()
	_check(mine.mine_attack_active, "Mine windup begins before the pulse")
	var interrupted_windup: Tween = mine.mine_attack_tween
	tank.tank_shield_hp = 13
	var mine_speed: float = mine.mine_attack_base_speed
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
			enemy.stun_remaining, Ability.PULSE_STUN_SECONDS
		), "Pulse stuns every in-range enemy type")
		_check(enemy.health == startup_hp[enemy.type] and enemy.motion_velocity.is_zero_approx(),
			"Pulse freezes active motion without doing damage")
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
	_check(not outside.is_stunned() and outside.repulsion_velocity.is_zero_approx(),
		"Targets beyond the original 250 px radius are unaffected")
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
	var bullet: Projectile = (load("res://scenes/bullet.tscn") as PackedScene).instantiate()
	bullet.configure_mode(Modecontrol.DEFAULT)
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
	_check(tank.health == startup_hp[Wavecontrol.TANK] and bullet.hit_targets.is_empty(),
		"A suppressed shield callback cannot create a phantom hull hit")
	tank.intercept_projectile(bullet)
	_check(tank.health == startup_hp[Wavecontrol.TANK] - bullet.damage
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
	for index: int in 12:
		basic._physics_process(1.0 / 60.0)
	_check(basic.is_stunned() and basic.global_position.x > start_position.x
		and basic.motion_velocity.is_zero_approx() and is_equal_approx(basic.rotation, start_heading),
		"Knockback moves the stunned enemy without self-propelled steering or angle changes")
	var remaining: float = basic.stun_remaining
	basic.apply_stun(0.1)
	_check(is_equal_approx(basic.stun_remaining, remaining), "A shorter stun never cuts recovery short")
	basic.apply_stun(Ability.PULSE_STUN_SECONDS)
	_check(is_equal_approx(basic.stun_remaining, Ability.PULSE_STUN_SECONDS),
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
	_check(tank.is_tank_shield_active() and tank.tank_shield_hp == 13,
		"Unbroken shield restores exactly its prior HP")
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
	_check(tank.is_tank_shield_active(), "A regenerated shield deploys after stun")
	for enemy: EnemyShip in targets + [outside]:
		enemy.free()

## Exercise the existing detection radius using actual physics area overlaps and healing timers.
func _test_support(main: Node2D, player: Player) -> void:
	player.global_position = Vector2(150, 150)
	var support: EnemyShip = _spawn(main, Wavecontrol.SUPPORT, Vector2(1000, 450))
	var ally: EnemyShip = _spawn(main, Wavecontrol.TANK, Vector2(1200, 450))
	var distant: EnemyShip = _spawn(main, Wavecontrol.TANK, Vector2(1500, 450))
	distant.health = 10
	await get_tree().physics_frame
	await get_tree().physics_frame
	support._update_support_field(0.25)
	_check(not support.support_field.visible and not support.support_field_can_heal(),
		"Support field is retracted with only a distant wounded ally")
	ally.health = 38
	support._update_support_field(0.25)
	_check(not support.support_field_active, "An ally above half HP does not activate healing")
	ally.health = 10
	support._update_support_field(0.125)
	_check(support.support_field_active and support.support_field.visible
		and is_equal_approx(support.support_field_progress, 0.5)
		and ally.health == 10, "A wounded ally triggers a gradual field expansion")
	support._update_support_field(0.125)
	_check(support.support_field_can_heal() and ally.health == 11
		and not distant._is_supported(), "Fully deployed field heals only allies in range")

	support.apply_stun(Ability.PULSE_STUN_SECONDS)
	_check(not support.support_field_can_heal() and not ally._is_supported(),
		"Stun disables healing immediately while field retracts")
	support._update_support_field(0.125)
	_check(support.support_field.visible and is_equal_approx(support.support_field_progress, 0.5),
		"Stun reuses the same graded support-field transition")
	support._update_support_field(0.125)
	_check(not support.support_field.visible, "Field is fully retracted during stun")
	await get_tree().create_timer(1.1, false).timeout
	_check(ally.health == 11, "Pending heal timer cannot restore HP while the provider is stunned")
	support._physics_process(support.stun_remaining)
	support._update_support_field(0.25)
	_check(support.support_field_can_heal() and ally.health == 12,
		"Recovered support redeploys only when a low-HP ally remains")
	ally.health = 60
	support._update_support_field(0.25)
	_check(not support.support_field.visible and not ally._is_supported(),
		"Field retracts when no in-range ally needs healing")
	support.apply_stun(1.0)
	support._physics_process(support.stun_remaining)
	support._update_support_field(0.25)
	_check(not support.support_field.visible, "Recovery alone cannot activate an unneeded field")
	ally.health = 10
	support._update_support_field(0.25)
	_check(support.support_field_can_heal(), "Field redeploys for a newly wounded ally")
	ally.global_position = Vector2(1550, 450)
	await get_tree().physics_frame
	await get_tree().physics_frame
	support._update_support_field(0.25)
	_check(not support.support_field.visible, "Leaving the detection radius also retracts the field")
	for enemy: EnemyShip in [support, ally, distant]:
		enemy.free()

## Check that stunned overlapping enemies do not inflict contact damage and recover normally.
func _test_contact(main: Node2D, player: Player) -> void:
	player.global_position = Vector2(600, 450)
	var enemy: EnemyShip = _spawn(main, Wavecontrol.BASIC, player.global_position)
	enemy.rotation = 0.0
	enemy.apply_stun(Ability.PULSE_STUN_SECONDS)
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
