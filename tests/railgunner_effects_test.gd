extends Node

const Player = preload("res://scripts/player.gd")
const RailgunBullet = preload("res://scripts/enemy5_projectile.gd")
const MuzzleFlash = preload("res://scripts/visuals/enemy5_muzzle_flash.gd")
const WavePixelTrail = preload("res://scripts/visuals/primary2_trail.gd")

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
	main.call("spawn_enemy", Wavecontrol.ENEMY5)
	var rail: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1] as EnemyShip
	rail.set_physics_process(false)
	rail.get_node("RGShootTimer").stop()
	await get_tree().process_frame
	_test_movement(rail, player)
	_test_predictive_aim(rail, player)
	rail.railgun_entered = true
	rail.get_node("RGShootTimer").start(2.0)
	rail.warning_RG()
	_check(rail.railgun_warning_line.visible, "Short muzzle-aligned warning displays before shot")
	for angle: float in [0.0, PI / 4.0, PI / 2.0, PI]:
		rail.rotation = angle
		rail.warning_sign.global_rotation = 0.0
		var dots: Array[Rect2] = rail._railgun_warning_dots()
		var center: Vector2 = rail.railgun_warning_line.to_local(rail.warning_sign.global_position)
		_check(dots.size() > 1 and is_zero_approx(dots[0].position.x)
			and is_equal_approx(dots[-1].end.x, 200.0),
			"Dashes extend from the muzzle to 200 pixels with a gap")
		_check(center.x > 0.0 and absf(center.y) < 0.01,
			"Upright warning symbol is centered in front of the barrel")
		_check(rail.railgun_warning_line.global_position.is_equal_approx(
			rail.railgun_muzzle.global_position), "Warning starts at the actual muzzle")
		for index: int in dots.size():
			var dot: Rect2 = dots[index]
			_check(is_zero_approx(fposmod(dot.position.x, rail.RAILGUN_DASH_SPACING)),
				"Dash intervals remain even at every heading")
			_check(center.distance_to(center.clamp(dot.position, dot.end)) >= rail.warning_clearance,
				"Warning dot does not overlap the upright symbol")
	rail.get_node("RGShootTimer").start(10.0)
	rail.warning_RG()
	_check(not rail.railgun_warning_line.visible, "Warning disappears outside windup")
	rail.get_node("RGShootTimer").stop()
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


## Exercise emitted spatial shots, denied shots, aligned recoil while steering and stunned,
## smooth steering recovery, arena bounds, and the original fading projectile visuals.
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
	_check(shots.is_empty() and rail.motion_velocity == before and _flashes(main).is_empty()
		and rail.railgun_recoil_velocity == Vector2.ZERO
		and rail.railgun_recoil_lock_remaining == 0.0, "Entering railgun cannot fire, recoil or flash")
	rail.railgun_entered = true
	rail.apply_stun(2.0)
	rail._on_shoot_timer_timeout()
	_check(shots.is_empty() and rail.motion_velocity == before and _flashes(main).is_empty()
		and rail.railgun_recoil_velocity == Vector2.ZERO
		and rail.railgun_recoil_lock_remaining == 0.0, "Stunned railgun cannot fire, recoil or flash")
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
	var shot_audio: AudioStreamPlayer2D = player.primary1_shot_audio.world_voices[0].node
	_check(shot_audio.playing and shot_audio.stream.resource_path == "res://assets/audio/enemy5_shot.wav"
		and shot_audio.global_position.distance_to(muzzle) < 0.01,
		"Actual railgun launch starts spatial audio at the muzzle")
	_check(is_equal_approx(bullet.linear_velocity.length(), absf(rail.RGbullet_speed))
		and is_equal_approx(rail.RGbullet_speed, -1000.0), "Projectile speed remains unchanged")
	var kick_direction: Vector2 = -bullet.linear_velocity.normalized()
	_check(rail.motion_velocity.is_equal_approx(before)
		and rail.railgun_recoil_velocity.is_equal_approx(kick_direction * rail.RAILGUN_RECOIL_SPEED)
		and is_equal_approx(rail.RAILGUN_RECOIL_SPEED, 150.0),
		"Shot starts an independent 150 px/s backward kick without replacing normal velocity")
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

	# Strong sideways momentum and an active dodge cannot redirect the initial kick.
	var lateral: Vector2 = kick_direction.orthogonal()
	rail.motion_velocity = lateral * rail.RAILGUN_RETREAT_SPEED
	rail.incoming_dodge = lateral
	rail.decision_timer = 100.0
	var step: float = 1.0 / 60.0
	var origin: Vector2 = rail.global_position
	rail._physics_process(step)
	var displacement: Vector2 = rail.global_position - origin
	_check(displacement.dot(kick_direction) > 0.0
		and absf(displacement.dot(lateral)) < 0.01,
		"Actual initial displacement follows recoil despite simultaneous lateral steering")
	rail.global_rotation += PI * 0.5
	origin = rail.global_position
	rail._physics_process(step)
	displacement = rail.global_position - origin
	_check(displacement.dot(kick_direction) > 0.0
		and absf(displacement.dot(lateral)) < 0.01,
		"Turning the hull after firing does not rotate the world-space kick")

	# Stun continues to decay both movement and the existing kick using the glide response.
	var recoil: Vector2 = rail.railgun_recoil_velocity
	var movement: Vector2 = rail.motion_velocity
	rail.apply_stun(1.0)
	rail._physics_process(0.1)
	_check(rail.railgun_recoil_velocity.is_equal_approx(recoil * 0.85)
		and rail.motion_velocity.is_equal_approx(movement * 0.85),
		"Stun preserves recoil direction and smoothly decays both velocity components")
	rail.stun_remaining = 0.0
	rail._finish_stun()

	# As the kick window expires, the effective lateral motion blends back to full speed.
	rail.motion_velocity = lateral * 100.0
	origin = rail.global_position
	rail._apply_external_motion(step)
	var restored: float = (rail.global_position - origin).dot(lateral) / step
	_check(restored > 0.0 and restored < 100.0,
		"Steering gradually returns rather than snapping back after the kick")
	for index: int in 20:
		rail._apply_external_motion(step)
	origin = rail.global_position
	rail._apply_external_motion(step)
	_check(is_zero_approx(rail.railgun_recoil_lock_remaining)
		and absf((rail.global_position - origin).dot(lateral) / step - 100.0) < 0.1,
		"Normal lateral movement is fully restored after the recovery")
	_test_recoil_boundary(main, rail, player)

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
	player.max_shield = 50
	player.shield = 50
	player.shield_conf = true
	player.shield_act = true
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
	var splash: CombatImpact = main.get_node_or_null("ShieldImpact")
	_check(player.shield == 25 and player.shield_act and is_instance_valid(splash),
		"Surviving shield absorbs damage and leaves a purple impact")
	if is_instance_valid(splash):
		_check(splash.pixel_tint.is_equal_approx(Color8(151, 71, 255))
			and splash.pixels.size() >= 40 and splash.pixels.size() <= 50 and not splash.emitting,
			"Railgun absorption emits a heavy purple fan")
		splash._process(splash.lifetime + 0.01)
		_check(splash.is_queued_for_deletion(), "Shield impact disappears after fading")
	var breaker: RailgunBullet = load("res://scenes/enemy5_projectile.tscn").instantiate()
	breaker.position = player.position + Vector2.RIGHT * 40
	main.add_child(breaker)
	breaker._on_area_2d_body_entered(player)
	var break_splash: CombatImpact = get_tree().get_nodes_in_group("combat_impact")[-1]
	_check(player.shield == 0 and not player.shield_act and breaker.is_queued_for_deletion()
		and break_splash != splash and break_splash.breaking and break_splash.shield_hit
		and break_splash.pixels.size() > 48,
		"Shield-breaking railgun is consumed and creates a larger break splash")
	var piercing: RailgunBullet = load("res://scenes/enemy5_projectile.tscn").instantiate()
	piercing.position = player.position + Vector2(40, 18)
	main.add_child(piercing)
	piercing.linear_velocity = Vector2.LEFT * 1000.0
	var hull: int = player.health
	piercing._on_area_2d_body_entered(player)
	piercing._on_area_2d_body_entered(player)
	var exit_splash: CombatImpact = get_tree().get_nodes_in_group("combat_impact")[-1]
	_check(player.health == hull - 25 and not piercing.is_queued_for_deletion()
		and not piercing.hit and piercing.trail.emitting
		and piercing.linear_velocity.is_equal_approx(Vector2.LEFT * 1000.0),
		"Exposed hull takes damage once and the railgun continues through unchanged")
	_check(not exit_splash.shield_hit and exit_splash.direction == Vector2.LEFT
		and exit_splash.global_position.x < player.global_position.x
		and is_equal_approx(exit_splash.global_position.y, piercing.global_position.y),
		"Hull penetration emits directional debris at the exit side")
	for pixel in exit_splash.pixels:
		_check(pixel.velocity.dot(Vector2.LEFT) > 0.0, "Hull debris moves with projectile")
	piercing.queue_free()
	_check(is_instance_valid(trail) and trail.get_parent() == main and not trail.emitting,
		"Wake detaches and survives projectile deletion")
	if is_instance_valid(trail):
		trail._process(trail.lifetime + 0.01)
		_check(trail.is_queued_for_deletion(), "Detached wake cleans up after fading")


## Verify the enlarged steering box, real corner shots, natural glide back and hard hull limit.
## Keeps the original movement/aim test fixture isolated by freeing extra shots and flashes.
func _test_recoil_boundary(main: Node2D, rail: EnemyShip, player: Player) -> void:
	var bounds: Rect2 = rail._railgun_arena()
	var outer: Rect2 = rail._hull_arena()
	var old_bounds: Rect2 = rail._inset_arena(rail.railgun_margin)
	_check(bounds.size.is_equal_approx(old_bounds.size + Vector2.ONE * 40.0),
		"Normal Full HD steering box expands by twenty pixels on each side")
	var step: float = 1.0 / 60.0
	var shots: Array[RailgunBullet] = []
	var observe: Callable = func(body: RigidBody2D) -> void:
		shots.append(body as RailgunBullet)
	Signalbus.shot_RG.connect(observe)
	player.global_position = bounds.get_center()
	player.velocity = Vector2.ZERO
	rail.railgun_entered = true
	for corner: Vector2 in [bounds.position, bounds.end,
			Vector2(bounds.end.x, bounds.position.y), Vector2(bounds.position.x, bounds.end.y)]:
		rail.global_position = corner
		rail.motion_velocity = Vector2.ZERO
		rail.repulsion_velocity = Vector2.ZERO
		rail.gravity_velocity = Vector2.ZERO
		rail.railgun_recoil_velocity = Vector2.ZERO
		rail.railgun_recoil_lock_remaining = 0.0
		rail.global_rotation = corner.direction_to(player.global_position).angle()
		rail._on_shoot_timer_timeout()
		var kick: Vector2 = rail.railgun_recoil_velocity.normalized()
		rail._apply_external_motion(step)
		var displacement: Vector2 = rail.global_position - corner
		_check(not bounds.grow(0.01).has_point(rail.global_position)
			and outer.grow(0.01).has_point(rail.global_position)
			and displacement.dot(kick) > 0.0 and absf(displacement.cross(kick)) < 0.01
			and rail.railgun_recoil_velocity.length() > 0.0,
			"An actual corner shot kicks backward beyond the movement box without clipping")
		# Even extreme outward dodge/separation cannot keep the SPEAR outside its box.
		rail.separation = kick
		rail.incoming_dodge = kick
		rail.decision_timer = 100.0
		var reentered: bool = false
		for tick: int in 360:
			var previous: Vector2 = rail.global_position
			rail._physics_process(step)
			_check(outer.grow(0.01).has_point(rail.global_position),
				"Recoil and recovery remain hull-safe")
			_check(rail.global_position.distance_to(previous) <= 6.0,
				"Recoil recovery glides without a positional snap")
			if bounds.grow(0.01).has_point(rail.global_position):
				reentered = true
				break
		_check(reentered, "Normal steering returns to the movement box despite outward dodge")
		if not shots.is_empty():
			shots[-1].queue_free()
	_check(shots.size() == 4, "A fully entered SPEAR can fire from every corner")
	Signalbus.shot_RG.disconnect(observe)
	for flash: MuzzleFlash in _flashes(main):
		flash.queue_free()

	# Without a firing kick, ordinary movement and gravity cannot cross the steering box.
	rail.global_position = bounds.position
	rail.motion_velocity = Vector2(-100.0, -100.0)
	rail.gravity_velocity = Vector2(-300.0, -300.0)
	rail.railgun_recoil_velocity = Vector2.ZERO
	rail.railgun_recoil_lock_remaining = 0.0
	rail._apply_external_motion(step)
	_check(rail.global_position.is_equal_approx(bounds.position),
		"Normal thrust and external forces cannot escape the steering box")

	# Repeated enhanced shots can reach the physical screen limit; never slide sideways there.
	rail.global_position = Vector2(outer.position.x + 0.5, outer.get_center().y)
	rail.motion_velocity = Vector2.ZERO
	rail.railgun_recoil_velocity = Vector2(-1.0, -1.0).normalized() * rail.RAILGUN_RECOIL_SPEED
	rail.railgun_recoil_lock_remaining = 0.3
	var start: Vector2 = rail.global_position
	rail._apply_external_motion(step)
	_check(outer.grow(0.01).has_point(rail.global_position)
		and rail.railgun_recoil_velocity == Vector2.ZERO
		and rail.global_position.distance_to(start + Vector2(-0.5, -0.5)) < 0.01,
		"Physical hull limit stops the kick at first contact without redirecting it")
	rail.separation = Vector2.ZERO
	rail.incoming_dodge = Vector2.ZERO
	# The true screen corner is beveled so half the hull remains visible.
	rail.global_position = rail._clamp_hull_goal(outer.position, outer)
	start = rail.global_position
	rail.railgun_recoil_velocity = Vector2(-1.0, -1.0).normalized() * rail.RAILGUN_RECOIL_SPEED
	rail._apply_external_motion(step)
	_check(rail.global_position.distance_to(start) < 0.01
		and rail.railgun_recoil_velocity == Vector2.ZERO,
		"Recoil respects the half-visible diagonal hull limit")
	rail.global_position = bounds.get_center()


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
