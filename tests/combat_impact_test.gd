extends Node

const Main = preload("res://scripts/main.gd")
const Player = preload("res://scripts/player.gd")
const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const Projectile = preload("res://scripts/player_projectile.gd")
const LaserFeedback = preload("res://scripts/visuals/primary3_contact.gd")

var failures: int = 0

## Defer initialization until the real project autoloads are ready.
func _ready() -> void:
	call_deferred("_run")


## Exercise the actual arena, all enemy hull snapshots, paused campaign death, and sandbox reset.
func _run() -> void:
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	var main: Main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.ship.set_physics_process(false)
	await get_tree().process_frame
	_test_player_shield(main)
	_test_blue_hull_hit(main)
	_test_laser_contact(main)
	_test_enemy_destruction(main)
	await get_tree().process_frame
	await _test_campaign_death(main)
	get_tree().paused = false
	main.free()
	var sandbox: Sandbox = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(sandbox)
	sandbox.ship.set_physics_process(false)
	await get_tree().process_frame
	sandbox.ship.health = 0
	sandbox.ship._check_hull_death()
	var wreck: ShipDestruction = sandbox.ship.destruction
	_check(is_instance_valid(wreck) and not sandbox.ship.player_skin.visible
		and not get_tree().paused, "Sandbox death creates a wreck without pausing")
	sandbox.reset_ship()
	_check(wreck.is_queued_for_deletion() and not sandbox.ship.death
		and sandbox.ship.player_skin.visible and sandbox.ship.ship_glow.visible,
		"Reset cancels the old wreck and restores the live ship artwork")
	sandbox.free()
	get_tree().quit(1 if failures > 0 else 0)


## Compare weak, railgun and shield-breaking hits; actual hit points stay on the source side.
func _test_player_shield(main: Main) -> void:
	var ship: Player = main.ship
	ship.max_shield = 55
	ship.shield = 55
	ship.shield_act = true
	ship.shield_conf = true
	var source: Vector2 = ship.global_position + Vector2.RIGHT * 100.0
	ship.damage_taken(Player.BASIC, source)
	var small: CombatImpact = _latest_impact()
	ship.damage_taken(Player.RAILGUN, source, Vector2.LEFT * 1000.0)
	var heavy: CombatImpact = _latest_impact()
	_check(ship.shield == 29 and ship.health == 50 and small.shield_hit and heavy.shield_hit
		and small.pixels.size() < heavy.pixels.size()
		and heavy.pixels.size() >= 40 and heavy.current_shake() > small.current_shake(),
		"Shield hit severity scales with damage and does not change hull damage")
	_check(heavy.global_position.x > ship.global_position.x and heavy.direction == Vector2.RIGHT,
		"Shield impact appears at the source-facing boundary")
	ship.damage_taken(Player.EXPLOSIVE, source)
	var broken: CombatImpact = _latest_impact()
	_check(ship.shield == 0 and not ship.shield_act and ship.health == 50
		and broken.breaking and broken.pixels.size() > heavy.pixels.size(),
		"Shield break creates an amplified effect without spillover")
	var effect = main.get_node("VoidBattlefieldEffect")
	effect._process(0.0)
	_check(effect.shake_pixels.length() > 0.0 and effect.shake_pixels.length() <= effect.MAX_SHAKE,
		"Combat impact uses capped world-only shake")
	heavy._process(heavy.lifetime + 0.01)
	_check(heavy.is_queued_for_deletion(), "Impact expires and releases its particles")


## Verify a standard hit emits blue debris and positional audio without changing damage or pierce.
func _test_blue_hull_hit(main: Main) -> void:
	main.spawn_enemy(Wavecontrol.ENEMY1)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
	enemy.set_physics_process(false)
	var shot: Projectile = main.bullet_scene.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY1)
	main.add_child(shot)
	shot.set_physics_process(false)
	var hull: int = enemy.health
	shot.linear_velocity = Vector2.RIGHT * 1000.0
	enemy.global_position = main.ship.global_position + Vector2.RIGHT * 400.0
	main.ship.primary1_shot_audio.stop()
	enemy.intercept_projectile(shot, enemy.global_position)
	enemy.intercept_projectile(shot, enemy.global_position)
	var impact: CombatImpact = _latest_impact()
	var impact_audio: AudioStreamPlayer2D = main.ship.primary1_shot_audio.world_voices[0].node
	_check(impact_audio.playing
		and impact_audio.stream.resource_path == "res://assets/audio/projectile_impact.wav"
		and impact_audio.global_position.distance_to(enemy.global_position) < 0.01,
		"Actual projectile contact starts spatial impact audio once")
	_check(enemy.health == hull - 1 and shot.is_queued_for_deletion()
		and not impact.shield_hit and impact.pixel_tint == CombatImpact.PIXEL_BLUE,
		"Standard hull impact is blue and deals only one normal shot")
	enemy.free()


## Kill each enemy using its real lethal path; verify spatial blasts and detached art fragments,
## immediate reward, no repeated kill, inherited momentum and independent cleanup.
func _test_enemy_destruction(main: Main) -> void:
	for type: int in Wavecontrol.enemies:
		main.spawn_enemy(type)
		var ship: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
		ship.set_physics_process(false)
		ship.motion_velocity = Vector2(40.0, -20.0)
		var sprite: Texture2D = ship.skin.sprite_frames.get_frame_texture(
			ship.skin.animation, ship.skin.frame)
		var cash: float = Shopcontrol.shopmoney
		var reward: int = ship.reward_amount
		ship.global_position = main.ship.global_position + Vector2.LEFT * 400.0
		main.ship.primary1_shot_audio.stop()
		ship._take_damage(ship.health)
		ship._take_damage(1000)
		var wreck: ShipDestruction = get_tree().get_nodes_in_group("ship_destruction")[-1]
		var explosion_audio: AudioStreamPlayer2D = main.ship.primary1_shot_audio.world_voices[0].node
		_check(explosion_audio.playing
			and explosion_audio.stream.resource_path == "res://assets/audio/combat_explosion.wav"
			and explosion_audio.global_position.distance_to(ship.global_position) < 0.01,
			"Actual lethal hit emits one spatial blast")
		_check(not ship.alive and ship.is_queued_for_deletion()
			and Shopcontrol.shopmoney == cash + reward,
			"Enemy remains immediately dead and rewards only once: %d" % type)
		_check(wreck.get_parent() == main and wreck.get_child_count() == 0
			and wreck.fragments.size() >= 4 and wreck.fragments.size() <= 5
			and wreck.momentum == Vector2(40.0, -20.0)
			and wreck.texture != null, "Detached four/five-piece actual-art wreck: %d" % type)
		if type not in [Wavecontrol.ENEMY7, Wavecontrol.ENEMY8]:
			_check(wreck.texture == sprite, "Wreck preserves the current authored frame")
		else:
			_check(wreck.texture.get_image().get_used_rect().has_area(),
				"Procedural enemy captures its real hull pixels")
		_check_fragment_art(wreck)
		var before: Vector2 = wreck.global_position
		wreck._process(0.2)
		_check(wreck.global_position.is_equal_approx(before + wreck.momentum * 0.2)
			and wreck.age > ShipDestruction.FRACTURE_TIME, "Wreck inherits ship momentum")
		wreck._process(ShipDestruction.DURATION)
		_check(wreck.is_queued_for_deletion(), "Wreck cleans up after the fade")


## Confirm masked fragments reconstruct the exact native pixels, with no duplication.
## Each piece pivots at its own opaque-pixel centroid and torque follows its impulse arm.
func _check_fragment_art(wreck: ShipDestruction) -> void:
	var geometry: Dictionary = ShipDestruction._geometry(wreck.texture)
	var source: Image = geometry["image"]
	var atlas: Image = wreck.fragment_atlas.get_image()
	var grid: int = geometry["grid"]
	var seen: Dictionary = {}
	var total: int = 0
	for fragment: ShipDestruction.Fragment in wreck.fragments:
		var region := Rect2i(fragment.atlas_region)
		var source_origin := Vector2i(fragment.region.position / grid)
		var mass: int = 0
		var sum: Vector2 = Vector2.ZERO
		var unique: bool = true
		for y: int in range(region.size.y):
			for x: int in range(region.size.x):
				var offset := Vector2i(x, y)
				var pixel: Color = atlas.get_pixelv(region.position + offset)
				if pixel.a <= 0.0:
					continue
				var point: Vector2i = source_origin + offset
				unique = unique and not seen.has(point) and pixel.is_equal_approx(source.get_pixelv(point))
				seen[point] = true
				mass += 1
				sum += Vector2(offset) + Vector2.ONE * 0.5
		total += mass
		_check(unique and mass == fragment.mass and mass > 0,
			"Fragments preserve every assigned color and never duplicate pixels")
		var centroid: Vector2 = sum / maxf(1.0, mass) * grid * wreck.scale_pixels
		_check(centroid.is_equal_approx(-fragment.draw_offset),
			"Fragment pivot is its opaque-pixel center of mass")
		var torque: float = (fragment.force_point - fragment.center).cross(fragment.velocity)
		_check(is_zero_approx(torque) or signf(fragment.spin) == signf(torque),
			"Fragment rotation follows the core pressure torque")
	var original: int = 0
	for y: int in source.get_height():
		for x: int in source.get_width():
			if source.get_pixel(x, y).a > 0.0:
				original += 1
	_check(total == original, "Every visible native sprite pixel belongs to exactly one fragment")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 724
	var next: Dictionary = ShipDestruction._choose_pattern(geometry, wreck.fragments.size(), rng)
	_check(next["atlas"] != wreck.fragment_atlas, "Successive authored fractures vary their masks")


## Create a real laser projectile, applying only its registered contact to the target.
func _laser_shot(main: Main, enemy: EnemyShip, damage: int) -> Projectile:
	var shot: Projectile = main.bullet_scene.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY3)
	main.add_child(shot)
	shot.set_physics_process(false)
	shot.linear_velocity = Vector2.RIGHT * 1000.0
	shot.global_position = enemy.global_position - Vector2.RIGHT * 15.0
	shot.damage = damage
	enemy.intercept_projectile(shot, shot.global_position)
	return shot


## Exercise sustained shield and hull contacts without stacking effects or moving the physics hull.
func _test_laser_contact(main: Main) -> void:
	main.spawn_enemy(Wavecontrol.ENEMY4)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
	enemy.set_physics_process(false)
	var original: int = enemy.health
	var shield: int = enemy.tank_shield_hp
	var count: int = get_tree().get_nodes_in_group("combat_impact").size()
	var first: Projectile = _laser_shot(main, enemy, 1)
	var contact: LaserFeedback = enemy.laser_contact
	enemy.intercept_projectile(first, first.global_position)
	first.free()
	_check(contact != null and contact.shield_hit and enemy.tank_shield_hp == shield - 1
		and enemy.health == original, "Unique laser hit heats the shield without hull spillover")
	for tick: int in 5:
		var shot: Projectile = _laser_shot(main, enemy, 1)
		shot.free()
		contact._process(0.08)
	_check(enemy.laser_contact == contact and contact.intensity > 0.8
		and contact.sparks.size() <= LaserFeedback.MAX_SPARKS
		and get_tree().get_nodes_in_group("combat_impact").size() == count,
		"Sustained shield contact builds heat without per-tick impact objects")
	var breaker: Projectile = _laser_shot(main, enemy, enemy.tank_shield_hp)
	breaker.free()
	_check(enemy.tank_shield_hp == 0 and _latest_impact().breaking,
		"Laser shield break keeps the discrete amplified burst")
	var hull_hit: Projectile = _laser_shot(main, enemy, 1)
	hull_hit.free()
	contact._process(0.08)
	var position: Vector2 = enemy.global_position
	enemy._process(0.08)
	_check(enemy.health == original - 1 and not contact.shield_hit
		and enemy.global_position == position and enemy.skin.position != enemy.skin_rest_position,
		"Laser hull contact vibrates artwork only and preserves actual damage")
	contact._process(1.0)
	enemy._process(0.1)
	_check(not contact.visible and enemy.skin.position == enemy.skin_rest_position,
		"Contact fades and restores the exact resting artwork")
	var lethal: Projectile = _laser_shot(main, enemy, enemy.health)
	lethal.free()
	var wreck: ShipDestruction = get_tree().get_nodes_in_group("ship_destruction")[-1]
	_check(wreck.laser_death and not enemy.alive, "Lethal laser hit amplifies the core breakup")


## Verify a fatal campaign hit stops simulation immediately, while its actual player wreck
## continues in paused time before the result overlay appears.
func _test_campaign_death(main: Main) -> void:
	main.ship.health = 0
	main.ship._check_hull_death()
	var wreck: ShipDestruction = main.ship.destruction
	_check(main.run_finished and get_tree().paused and Wavecontrol.finished
		and is_instance_valid(wreck) and wreck.process_mode == Node.PROCESS_MODE_ALWAYS
		and not main.ship.player_skin.visible and not _has_overlay(main),
		"Fatal hit stops the run immediately and delays only the result presentation")
	await get_tree().create_timer(ShipDestruction.DURATION + 0.2, true).timeout
	_check(_has_overlay(main) and not is_instance_valid(wreck),
		"Player breakup completes in paused time before the result overlay")


## Return the most recent registered, detached cosmetic impact.
func _latest_impact() -> CombatImpact:
	return get_tree().get_nodes_in_group("combat_impact")[-1] as CombatImpact


## Check whether the actual game-over UI is attached to this arena.
func _has_overlay(main: Main) -> bool:
	for child: Node in main.get_children():
		if child is CanvasLayer and child.has_method("show_result"):
			return true
	return false


## Record a failed assertion without skipping later checks.
func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
