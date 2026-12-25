extends Node
# Run: godot --headless --path . res://tests/test_runner.tscn -- res://tests/projectile_effects_test.gd
const Projectile = preload("res://scripts/player_projectile.gd")
const WavePixelTrail = preload("res://scripts/visuals/primary2_trail.gd")
var failures: int = 0

## Defer projectile tests until scene-tree initialization.
func _ready() -> void:
	call_deferred("_run")

## Instantiate projectile scenes for each weapon mode and verify effects and cleanup behavior; fail early if the scene cannot load.
func _run() -> void:
	var scene: PackedScene = load("res://scenes/player_projectile.tscn") as PackedScene
	_check(scene != null, "Projectile scene loads")
	if scene == null:
		get_tree().quit(1)
		return

	for mode: int in [Modecontrol.PRIMARY1, Modecontrol.PRIMARY2, Modecontrol.PRIMARY3]:
		var bullet: RigidBody2D = scene.instantiate() as RigidBody2D
		_check(bullet != null, "Projectile can instantiate")
		if bullet == null:
			continue
		bullet.call("configure_mode", mode)
		get_tree().root.add_child(bullet)

		_check_offscreen_cleanup(bullet)
		_check(int(bullet.get("damage")) == int(Modecontrol.modes[mode]["damage"]),
			"Projectile snapshots configured damage")
		var glow: Sprite2D = bullet.get_node("ProjectileGlow") as Sprite2D
		var trail: WavePixelTrail = bullet.get_node("WaveTrail") as WavePixelTrail
		var skin: AnimatedSprite2D = bullet.get_node("Skin") as AnimatedSprite2D
		var hitbox: CollisionShape2D = bullet.get_node("CollisionShape2D") as CollisionShape2D
		var authored: CollisionShape2D
		if mode == Modecontrol.PRIMARY1:
			authored = bullet.get_node("BulletCollision") as CollisionShape2D
		elif mode == Modecontrol.PRIMARY2:
			authored = bullet.get_node("WaveCollision") as CollisionShape2D
		else:
			authored = bullet.get_node("LaserCollision") as CollisionShape2D

		_check(glow.visible == (mode != Modecontrol.PRIMARY3),
			"Default and wave glow while invisible laser shots do not")
		# Background and projectile both use z=0. A negative effect z-index
		# hides the glow and wake under the full-screen background TextureRect.
		_check(glow.z_index == 0 and trail.z_index == 0,
			"Both effects stay on top of the opaque arena background")
		_check(glow.get_index() < skin.get_index() and
			trail.get_index() < skin.get_index(),
			"Glow and wake draw before the original sprite at the same z-index")
		_check(glow.texture is GradientTexture2D,
			"Projectile glow uses a softly fading radial gradient")
		_check(trail.emitting == (mode == Modecontrol.PRIMARY2),
			"Only moving wave projectiles emit a particle wake")
		_check(trail.lifetime >= 0.42 and trail.lifetime <= 0.50 and
			trail.amount >= 72 and trail.amount <= 84,
			"Wave emits enough pixels to form a dispersed fading wake")
		_check(trail.emission_rect_extents.x >= 90.0 and
			trail.emission_rect_extents.y >= 24.0,
			"Wave source spans its full width and a substantial depth")
		_check(trail.emission_rect_extents.y < trail.emission_rect_extents.x,
			"Wave wake is spread across the crest rather than a column")
		_check(trail.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"Wave trail pixels retain sharp edges")
		_check(trail.material == null,
			"Wave pixels use normal blending rather than additive bloom")
		_check(not trail.pixels.is_empty() if mode == Modecontrol.PRIMARY2 else trail.pixels.is_empty(),
			"Only wave mode creates visible particles")
		if mode == Modecontrol.PRIMARY1:
			_check(float(glow.get("intensity")) <= 0.34,
				"Default bullet glow is reduced")
			_check(glow.material == null,
				"Default bullet glow uses normal instead of additive blending")
		if mode == Modecontrol.PRIMARY2:
			_check(float(glow.get("intensity")) <= 0.09 and
				float(glow.get("intensity")) >= 0.07,
				"Wave halo is barely visible instead of overpowering the pixels")
			_check(glow.material == null,
				"Wave halo uses normal blending instead of additive glow")
			_check(glow.scale.x <= 1.90 and glow.scale.y <= 1.25,
				"Wave halo stays tight around the unchanged artwork")
			_check(trail.position.y > glow.position.y,
				"Wave particles originate behind the wave in local +Y")
			_check_pixel_motion_and_fade(trail)
		if mode == Modecontrol.PRIMARY2:
			_check(hitbox.disabled and bullet.collision_layer == 0
				and bullet.get("wave_sections").size() == Projectile.WAVE_STRIP_COUNT,
				"Wave uses only its shared visual and collision strips")
		else:
			_check(hitbox.shape == authored.shape and
				hitbox.transform.is_equal_approx(authored.transform),
				"Default and laser keep original collision geometry")
		bullet.free()

	await _test_range_fizzle(scene)
	await _test_wave_range_fizzle(scene)
	await _test_wave_absorption(scene)
	await _test_regular_shield_impact(scene)

	var enemy_scene: PackedScene = load("res://scenes/enemy5_projectile.tscn") as PackedScene
	var enemy_bullet: RigidBody2D = enemy_scene.instantiate() as RigidBody2D
	get_tree().root.add_child(enemy_bullet)
	_check_offscreen_cleanup(enemy_bullet)
	enemy_bullet.free()

	if failures > 0:
		push_error(str(failures) + " projectile effects tests failed")
	get_tree().quit(1 if failures > 0 else 0)

## Expire a gun shot inside the arena; verify immediate damage rejection and animated cleanup.
func _test_range_fizzle(scene: PackedScene) -> void:
	var shot: Projectile = scene.instantiate() as Projectile
	shot.configure_mode(Modecontrol.PRIMARY1)
	shot.position = Vector2(150, 350)
	add_child(shot)
	shot.global_position = shot.launch_position + Vector2.RIGHT * (shot.travel_limit + 5.0)
	var skin: AnimatedSprite2D = shot.get_node("Skin")
	var original_scale: Vector2 = skin.scale
	var target: Node2D = Node2D.new()
	add_child(target)
	_check(not shot.register_hit(target), "Out-of-range gun shot cannot damage a target")
	shot._physics_process(0.0)
	_check(shot.dissipating and not shot.is_queued_for_deletion()
		and not shot.is_in_group("player_projectiles")
		and not shot.register_hit(target), "Fizzling shot is harmless and no longer tracked")
	_check(is_equal_approx(shot.global_position.distance_to(shot.launch_position),
		shot.travel_limit), "Dissolve starts at the actual maximum range")
	var pixels: WavePixelTrail = shot.get_node("RangeFizzlePixels")
	_check(pixels.pixels.size() == 5, "Range fizzle emits a short burst of blue pixels")
	# Manually step the paused cosmetic tween; an elapsed timer can precede tween
	# processing on a slow headless frame, so wall time is not a reliable midpoint.
	shot.range_fizzle_tween.pause()
	shot.range_fizzle_tween.custom_step(0.10)
	await get_tree().process_frame
	_check(is_instance_valid(shot) and shot.get_node("CollisionShape2D").disabled
		and skin.modulate.a < 1.0 and skin.scale.x < original_scale.x,
		"Expired shot visibly fades and shrinks with collision disabled")
	shot.range_fizzle_tween.custom_step(0.25)
	await get_tree().process_frame
	_check(not is_instance_valid(shot), "Fizzling shot and particles are cleaned up")
	target.free()

## Expire a wave in the arena, retaining its fading strips and stopping further collisions.
func _test_wave_range_fizzle(scene: PackedScene) -> void:
	var wave: Projectile = scene.instantiate() as Projectile
	wave.configure_mode(Modecontrol.PRIMARY2)
	wave.position = Vector2(100, 350)
	add_child(wave)
	wave.global_position = wave.launch_position + Vector2.RIGHT * (wave.travel_limit + 5.0)
	wave._physics_process(0.0)
	_check(wave.dissipating and not wave.is_queued_for_deletion()
		and not wave.wave_trail.emitting and not wave.is_in_group("player_projectiles"),
		"Expired wave starts a cosmetic fizzle with no gameplay tracking")
	wave.range_fizzle_tween.pause()
	wave.range_fizzle_tween.custom_step(0.12)
	await get_tree().process_frame
	_check(is_instance_valid(wave) and wave.get_node("Skin").modulate.a < 1.0,
		"Wave artwork fades instead of disappearing")
	wave.range_fizzle_tween.custom_step(0.5)
	await get_tree().process_frame
	_check(not is_instance_valid(wave), "Wave and remaining pixels are cleaned up")


## Sweep a real wave through an offset tank shield, then through two enemies behind it.
## Check that missing strips cannot deal damage while remaining strips retain unique hits.
func _test_wave_absorption(scene: PackedScene) -> void:
	var player: CharacterBody2D = (
		load("res://scenes/player.tscn") as PackedScene
	).instantiate()
	player.position = Vector2(100, 100)
	add_child(player)
	player.set_physics_process(false)
	var enemy_scene: PackedScene = load("res://scenes/enemy.tscn") as PackedScene
	var tank: EnemyShip = enemy_scene.instantiate() as EnemyShip
	tank.configure_enemy(Wavecontrol.ENEMY4)
	tank.position = Vector2(630, 450)
	add_child(tank)
	tank.set_physics_process(false)
	var gap_target: EnemyShip = enemy_scene.instantiate() as EnemyShip
	gap_target.configure_enemy(Wavecontrol.ENEMY1)
	gap_target.position = Vector2(565, 225)
	add_child(gap_target)
	gap_target.set_physics_process(false)
	var wing_target: EnemyShip = enemy_scene.instantiate() as EnemyShip
	wing_target.configure_enemy(Wavecontrol.ENEMY1)
	wing_target.position = Vector2(435, 225)
	add_child(wing_target)
	wing_target.set_physics_process(false)
	var bullet: Projectile = scene.instantiate() as Projectile
	bullet.configure_mode(Modecontrol.PRIMARY2)
	bullet.position = Vector2(500, 650)
	add_child(bullet)
	bullet.set_physics_process(false)
	bullet.rotation = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shield_before: int = tank.tank_shield_hp
	var tank_before: int = tank.health
	var gap_before: int = gap_target.health
	var wing_before: int = wing_target.health
	bullet.global_position = Vector2(500, 335)
	bullet._sweep_wave(bullet.global_position)
	_check(bullet.wave_cut and bullet.wave_live.has(true) and bullet.wave_live.has(false),
		"Offset shield absorbs only the overlapping wave strips")
	_check(tank.tank_shield_hp == shield_before and tank.health == tank_before,
		"Active tank shield remains undamaged and protects hull")
	_check(bullet.pierce == Modecontrol.modes[Modecontrol.PRIMARY2]["pierce"] - 1,
		"Multiple strips against one shield consume only one pierce")
	_check(not bullet.get_node("Skin").visible and not bullet.projectile_glow.visible,
		"No intact wave artwork or glow remains over the absorbed gap")
	bullet.global_position = Vector2(500, 135)
	bullet._sweep_wave(bullet.global_position)
	_check(gap_target.health == gap_before, "Absorbed gap cannot damage hull behind shield")
	_check(wing_target.health == wing_before - bullet.damage,
		"Surviving wave wing damages target once despite overlapping strips")
	bullet._sweep_wave(bullet.global_position)
	_check(wing_target.health == wing_before - bullet.damage,
		"Repeated collision queries never duplicate damage")
	bullet.free()
	tank.free()
	gap_target.free()
	wing_target.free()
	player.free()


## Check regular bullet shield hits produce exactly one independent fading burst.
## Sweep through the shield and call the overlap handler again to exercise hit deduplication.
func _test_regular_shield_impact(scene: PackedScene) -> void:
	# The preceding wave test now creates its own detached shield impacts.
	for child: Node in get_children():
		if child is CombatImpact:
			child.free()
	var player: CharacterBody2D = (
		load("res://scenes/player.tscn") as PackedScene
	).instantiate()
	player.position = Vector2(100, 100)
	add_child(player)
	player.set_physics_process(false)
	var tank: EnemyShip = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	tank.configure_enemy(Wavecontrol.ENEMY4)
	tank.position = Vector2(630, 450)
	add_child(tank)
	tank.set_physics_process(false)
	var bullet: Projectile = scene.instantiate() as Projectile
	bullet.configure_mode(Modecontrol.PRIMARY1)
	bullet.position = Vector2(630, 650)
	add_child(bullet)
	bullet.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var shield_before: int = tank.tank_shield_hp
	var hull_before: int = tank.health
	bullet.global_position = Vector2(630, 330)
	bullet._physics_process(0.0)
	tank._on_tank_shield_body_entered(bullet)
	_check(bullet.is_queued_for_deletion(), "Regular bullet is consumed by the shield")
	_check(tank.tank_shield_hp == shield_before and tank.health == hull_before,
		"Regular bullet particles cannot damage the tank or shield")
	var impacts: Array[WavePixelTrail] = []
	for child: Node in get_children():
		if child is WavePixelTrail and child.free_after_burst:
			impacts.append(child)
	_check(impacts.size() == 1, "Swept hit and overlap produce one detached burst")
	if impacts.size() == 1:
		var impact: WavePixelTrail = impacts[0]
		_check(impact is CombatImpact and impact.pixels.size() >= 8
			and impact.is_processing() and not impact.emitting,
			"Impact emits a scaled, fading shield splash without a continuous trail")
		for pixel in impact.pixels:
			_check(pixel.world_position.y > tank.global_position.y,
				"Impact particles appear on the entry side, not the projectile endpoint")
		var id: int = bullet.get_instance_id()
		await get_tree().process_frame
		_check(not is_instance_id_valid(id) and is_instance_valid(impact),
			"Pixels survive deletion of the absorbed bullet")
		impact._process(impact.lifetime + 0.01)
		_check(impact.is_queued_for_deletion(), "Impact frees itself when all pixels expire")
	# Exercise an actual body-entered callback as well as the high-speed sweep.
	var direct: Projectile = scene.instantiate() as Projectile
	direct.configure_mode(Modecontrol.PRIMARY1)
	direct.position = tank.position + Vector2(0, 45)
	add_child(direct)
	direct.set_physics_process(false)
	var direct_id: int = direct.get_instance_id()
	for frame: int in 3:
		await get_tree().physics_frame
	_check(not is_instance_id_valid(direct_id), "Ordinary shield overlap consumes a regular bullet")
	var overlap_bursts: int = 0
	for child: Node in get_children():
		if child is WavePixelTrail and child.free_after_burst and not child.is_queued_for_deletion():
			overlap_bursts += 1
	_check(overlap_bursts == 1, "Real shield overlap emits one standalone impact burst")
	tank.free()
	player.free()


## Record and print a failed projectile assertion.
func _check(ok: bool, description: String) -> void:
	if !ok:
		failures += 1
		printerr("FAIL: " + description)

## Exercise the trail's actual color and motion logic over particle ages; record failures for missing pixels or incorrect opacity/movement.
func _check_pixel_motion_and_fade(trail: WavePixelTrail) -> void:
	if trail.pixels.is_empty():
		_check(false, "Wave creates fresh pixels immediately")
		return
	# Exercise the actual rendering color function over an entire lifetime.
	var previous_alpha: float = trail.pixel_color(0.0).a
	_check(is_equal_approx(previous_alpha, 0.94), "New pixels start at 94 percent opacity")
	_check(is_equal_approx(trail.pixel_color(trail.lifetime * 0.5).a, 0.47),
		"Half-life pixels have half their initial opacity")
	_check(is_equal_approx(trail.pixel_color(-1.0).a, 0.94), "Negative age clamps to birth")
	_check(is_zero_approx(trail.pixel_color(trail.lifetime * 2.0).a), "Expired age clamps to zero")
	for step: int in range(1, 21):
		var age: float = trail.lifetime * float(step) / 20.0
		var sample: Color = trail.pixel_color(age)
		var alpha: float = sample.a
		_check(alpha < previous_alpha, "Rendered alpha strictly decreases with age")
		_check(is_equal_approx(alpha, 0.94 * (1.0 - float(step) / 20.0)),
			"Opacity follows the intended age curve")
		_check(is_equal_approx(sample.r, 0.0) and
			is_equal_approx(sample.g, 115.0 / 255.0) and
			is_equal_approx(sample.b, 1.0),
			"Rendered pixels retain exact #0073FF at every age")
		previous_alpha = alpha
	_check(is_zero_approx(previous_alpha), "Old pixels fade completely")
	var pixel = trail.pixels[0]
	var initial_position: Vector2 = pixel.world_position
	var initial_velocity: Vector2 = pixel.velocity
	var initial_alpha: float = trail.pixel_color(pixel.age).a
	_check(pixel.size >= 2.85 and pixel.size <= 4.35, "Pixels remain small squares")
	# Move the emitter much farther than the pixel drift. Previously emitted
	# pixels must stay at their own world positions and get less opaque.
	trail.global_position += Vector2(0, -150)
	trail.advance(0.1)
	_check(pixel.world_position.is_equal_approx(initial_position + initial_velocity * 0.1),
		"Existing pixels remain in world space when the wave moves")
	_check(trail.pixel_color(pixel.age).a < initial_alpha, "Older pixel fades as wave moves away")
	var found_fresh: bool = false
	for candidate in trail.pixels:
		if candidate.age < 0.01 and trail.pixel_color(candidate.age).a > 0.9:
			found_fresh = true
	_check(found_fresh, "New pixels near the current wave are still opaque")
	trail.emitting = false
	trail.advance(trail.lifetime)
	_check(trail.pixels.is_empty(), "Expired pixels are removed")

## Exercise projectile cleanup near and beyond viewport edges using the projectile's actual radius and restore its test position.
func _check_offscreen_cleanup(bullet: RigidBody2D) -> void:
	var original: Vector2 = bullet.global_position
	var viewport: Rect2 = bullet.get_viewport_rect()
	var center: Vector2 = viewport.get_center()
	var radius: float = float(bullet.get("cleanup_radius"))
	var edges: Array[Vector2] = [
		Vector2(viewport.position.x - 1.0, center.y),
		Vector2(viewport.end.x + 1.0, center.y),
		Vector2(center.x, viewport.position.y - 1.0),
		Vector2(center.x, viewport.end.y + 1.0)
	]
	var directions: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
	for i: int in edges.size():
		bullet.global_position = edges[i]
		_check(not bool(bullet.call("is_outside_playfield")),
			"Projectile survives just outside every viewport edge")
		bullet.global_position = edges[i] + directions[i] * (radius + 40.0)
		_check(bool(bullet.call("is_outside_playfield")),
			"Projectile is eligible for cleanup beyond its full visual extent")
	bullet.global_position = original
