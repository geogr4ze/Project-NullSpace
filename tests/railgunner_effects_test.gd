extends Node

const Player = preload("res://scripts/player.gd")
const RailgunBullet = preload("res://scripts/enemy_bullet.gd")
const MuzzleFlash = preload("res://scripts/visuals/railgun_muzzle_flash.gd")
const WavePixelTrail = preload("res://scripts/visuals/wave_pixel_trail.gd")

var failures: int = 0

## Run the integration checks after autoloads and viewport initialization.
func _ready() -> void:
	call_deferred("_run")


## Verify railgun movement, guarded firing, recoil and cosmetic projectile/flash lifecycle.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	main.call("spawn_enemy", Wavecontrol.RAILGUN)
	var rail: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1] as EnemyShip
	rail.set_physics_process(false)
	rail.get_node("RGShootTimer").stop()
	await get_tree().process_frame
	_test_movement(rail, player)
	_test_predictive_aim(rail, player)
	await _test_shot(main, rail, player)
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	get_tree().quit(1 if failures > 0 else 0)


## Verify entry and retreat/dodge speed caps are exactly 80% of their previous values.
func _test_movement(rail: EnemyShip, player: Player) -> void:
	_check(is_equal_approx(rail.RAILGUN_ENTRY_SPEED, 110.0 * 0.8)
		and is_equal_approx(rail.RAILGUN_RETREAT_SPEED, 190.0 * 0.8),
		"Both role-specific movement caps are reduced by 20 percent")
	var arena: Rect2 = rail._railgun_arena()
	var center: Vector2 = arena.get_center()
	var step: float = 1.0 / 60.0
	var glide_fraction: float = 1.5 * step
	player.global_position = center
	rail.global_position = Vector2(arena.position.x - 150.0, center.y)
	rail.railgun_entered = false
	rail.decision_timer = 100.0
	rail.motion_velocity = Vector2.ZERO
	rail.incoming_dodge = Vector2.UP
	rail._physics_process(step)
	_check(rail.motion_velocity.is_equal_approx(
		Vector2.RIGHT * rail.RAILGUN_ENTRY_SPEED * glide_fraction
	), "Entering ship glides toward the arena at the reduced entry speed")

	rail.railgun_entered = true
	rail.global_position = center - Vector2(150, 0)
	rail.motion_velocity = Vector2.ZERO
	rail.incoming_dodge = Vector2.ZERO
	rail._physics_process(step)
	_check(is_equal_approx(rail.motion_velocity.length(),
		rail.RAILGUN_RETREAT_SPEED * glide_fraction),
		"Ordinary retreat uses the reduced speed cap")
	rail.motion_velocity = Vector2.ZERO
	rail.incoming_dodge = Vector2.UP
	rail._physics_process(step)
	_check(is_equal_approx(rail.motion_velocity.length(),
		rail.RAILGUN_RETREAT_SPEED * glide_fraction)
		and rail.motion_velocity.y < 0.0, "Evasive steering uses the same reduced speed cap")
	rail.incoming_dodge = Vector2.ZERO


## Verify the hull leads a laterally moving player on either side and turns smoothly.
## For a stationary player, prediction returns to the direct heading.
func _test_predictive_aim(rail: EnemyShip, player: Player) -> void:
	var center: Vector2 = rail._railgun_arena().get_center()
	var step: float = 1.0 / 60.0
	rail.railgun_entered = true
	rail.stun_recovery_elapsed = rail.STUN_RECOVERY_SECONDS
	player.global_position = center + Vector2(250.0, 0.0)
	for side: float in [-1.0, 1.0]:
		rail.global_position = center - Vector2(250.0, 0.0)
		rail.global_rotation = 0.0
		rail.motion_velocity = Vector2.ZERO
		player.velocity = Vector2(0.0, side * 450.0)
		var lead_heading: float = rail._railgun_aim_heading()
		rail._physics_process(step)
		_check(rail.global_rotation * side > 0.0
			and absf(rail.global_rotation) < absf(lead_heading),
			"Hull turns smoothly toward the predicted target on either side")
	player.velocity = Vector2.ZERO
	var direct_heading: float = rail.global_position.direction_to(player.global_position).angle()
	_check(is_equal_approx(rail._railgun_aim_heading(), direct_heading),
		"Stationary target uses its direct heading")


## Exercise actual emitted projectiles, check no effects occur on denied shots,
## and prove a successful shot applies one opposite-direction impulse with fading visuals.
func _test_shot(main: Node2D, rail: EnemyShip, player: Player) -> void:
	var shots: Array[RailgunBullet] = []
	var observe: Callable = func(body: RigidBody2D) -> void:
		shots.append(body as RailgunBullet)
	Signalbus.shot_RG.connect(observe)
	var center: Vector2 = rail._railgun_arena().get_center()
	rail.global_position = center - Vector2(150, 0)
	rail.global_rotation = 0.2
	player.global_position = center + Vector2(100, 60)
	player.velocity = Vector2(0, 95)
	var before: Vector2 = Vector2(10, -5)
	rail.motion_velocity = before
	rail.railgun_entered = false
	rail._on_shoot_timer_timeout()
	_check(shots.is_empty() and rail.motion_velocity == before and _flashes(main).is_empty(),
		"Entering railgun cannot fire, recoil or flash")
	rail.railgun_entered = true
	rail.apply_stun(2.0)
	rail._on_shoot_timer_timeout()
	_check(shots.is_empty() and rail.motion_velocity == before and _flashes(main).is_empty(),
		"Stunned railgun cannot fire, recoil or flash")
	rail.stun_remaining = 0.0
	rail._finish_stun()
	rail.motion_velocity = before
	var muzzle: Vector2 = rail.railgun_muzzle.global_position
	var heading: float = rail.global_rotation
	var barrel: Vector2 = rail.global_position.direction_to(muzzle)
	rail._on_shoot_timer_timeout()
	Signalbus.shot_RG.disconnect(observe)
	_check(shots.size() == 1, "A successful firing event creates exactly one projectile")
	var flashes: Array[MuzzleFlash] = _flashes(main)
	_check(flashes.size() == 1, "A successful firing event creates exactly one muzzle flash")
	if shots.is_empty() or flashes.is_empty():
		return
	var bullet: RailgunBullet = shots[0]
	bullet.set_physics_process(false)
	var flash: MuzzleFlash = flashes[0]
	_check(is_equal_approx(bullet.linear_velocity.length(), absf(rail.RGbullet_speed))
		and is_equal_approx(rail.RGbullet_speed, -1000.0), "Projectile speed remains unchanged")
	_check(rail.motion_velocity.is_equal_approx(
		before - bullet.linear_velocity.normalized() * rail.RAILGUN_RECOIL_SPEED
	) and is_equal_approx(rail.RAILGUN_RECOIL_SPEED, 150.0),
		"Recoil is one 150 px/s impulse opposite the actual barrel direction")
	_check(is_equal_approx(rail.global_rotation, heading), "Firing recoil does not snap ship aim")
	_check(bullet.global_position.is_equal_approx(muzzle)
		and bullet.linear_velocity.normalized().is_equal_approx(barrel),
		"Projectile originates at the muzzle and travels directly along the visible barrel")
	_check(flash.global_position.is_equal_approx(muzzle)
		and is_equal_approx(flash.global_rotation, bullet.global_rotation),
		"Muzzle flash starts at the actual muzzle and aligns with the projectile")
	_check(is_equal_approx(flash.flash_alpha(), 1.0) and is_equal_approx(flash.DURATION, 0.15)
		and flash.spark_velocities.size() == 10, "Flash begins bright with directional pixels")
	flash._process(0.075)
	_check(is_equal_approx(flash.flash_alpha(), 0.5), "Flash fades over its 0.15-second lifetime")
	flash._process(0.075)
	_check(flash.is_queued_for_deletion(), "Muzzle flash automatically expires")

	# With thrust disabled, the newly applied recoil uses normal inertial deceleration.
	var recoil: Vector2 = rail.motion_velocity
	rail.apply_stun(1.0)
	rail._physics_process(0.1)
	_check(rail.motion_velocity.is_equal_approx(recoil * 0.85),
		"Recoil decays smoothly through the existing gliding response")

	var collider: CollisionShape2D = bullet.get_node("Area2D/CollisionShape2D")
	var shape: CapsuleShape2D = collider.shape as CapsuleShape2D
	_check(shape.radius == 9.0 and shape.height == 48.0
		and collider.position.is_equal_approx(Vector2(0, 14)),
		"Projectile keeps the original damage collision shape")
	var start_alpha: float = bullet.glow.self_modulate.a
	bullet._update_glow(bullet.GLOW_PERIOD * 0.5)
	_check(bullet.glow.visible and bullet.glow.self_modulate.a > start_alpha
		and bullet.glow.self_modulate.a <= bullet.GLOW_ALPHA_MAX + 0.001,
		"Projectile glow pulses within its restrained intensity range")
	var trail: WavePixelTrail = bullet.trail
	_check(trail.emitting and not trail.pixels.is_empty()
		and trail.lifetime <= 0.15 and trail.pixel_tint.is_equal_approx(Color8(151, 71, 255)),
		"Projectile has a short, continuous, authored violet pixel trail")
	_check(trail.pixel_color(trail.lifetime * 0.5).a < trail.pixel_color(0.0).a
		and is_zero_approx(trail.pixel_color(trail.lifetime).a),
		"Projectile trail fades away without fading in")
	var first = trail.pixels[0]
	var original: Vector2 = first.world_position
	var drift: Vector2 = first.velocity
	bullet.global_position += bullet.linear_velocity * 0.04
	trail.advance(0.04)
	_check(first.world_position.is_equal_approx(original + drift * 0.04),
		"Wake pixels stay in world space as the projectile moves")

	# Trigger a real player overlap so reparenting is tested during the physics callback.
	var hits: Array[int] = []
	var on_hit: Callable = func() -> void:
		hits.append(1)
		# Simulate a duplicate notification in the same tick.
		bullet._on_area_2d_body_entered(player)
	Signalbus.enemy_bullet_hit.connect(on_hit)
	var id: int = bullet.get_instance_id()
	bullet.linear_velocity = Vector2.ZERO
	bullet.global_position = player.global_position
	for frame: int in 3:
		await get_tree().physics_frame
	await get_tree().process_frame
	Signalbus.enemy_bullet_hit.disconnect(on_hit)
	_check(hits.size() == 1 and not is_instance_id_valid(id),
		"Actual projectile overlap hits the player only once and consumes the projectile")
	_check(is_instance_valid(trail) and trail.get_parent() == main and not trail.emitting,
		"Wake detaches and survives projectile deletion")
	if is_instance_valid(trail):
		trail._process(trail.lifetime + 0.01)
		_check(trail.is_queued_for_deletion(), "Detached wake cleans up after fading")


## Return only the temporary railgun flashes currently owned by the gameplay scene.
func _flashes(main: Node2D) -> Array[MuzzleFlash]:
	var result: Array[MuzzleFlash] = []
	for child: Node in main.get_children():
		if child is MuzzleFlash:
			result.append(child as MuzzleFlash)
	return result


## Record and print a failed assertion.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
