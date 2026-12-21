extends Node

const Main = preload("res://scripts/main.gd")
const Player = preload("res://scripts/player.gd")
const Sandbox = preload("res://scripts/sandbox/combat_sandbox.gd")
const Projectile = preload("res://scripts/bullet.gd")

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


## Verify a standard hit emits blue debris independently of its existing damage and pierce.
func _test_blue_hull_hit(main: Main) -> void:
	main.spawn_enemy(Wavecontrol.BASIC)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1]
	enemy.set_physics_process(false)
	var shot: Projectile = main.bullet_scene.instantiate()
	shot.configure_mode(Modecontrol.DEFAULT)
	main.add_child(shot)
	shot.set_physics_process(false)
	var hull: int = enemy.health
	shot.linear_velocity = Vector2.RIGHT * 1000.0
	enemy.intercept_projectile(shot, enemy.global_position)
	enemy.intercept_projectile(shot, enemy.global_position)
	var impact: CombatImpact = _latest_impact()
	_check(enemy.health == hull - 1 and shot.is_queued_for_deletion()
		and not impact.shield_hit and impact.pixel_tint == CombatImpact.PIXEL_BLUE,
		"Standard hull impact is blue and deals only one normal shot")
	enemy.free()


## Kill each registered enemy using its real lethal path; verify detached actual-art fragments,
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
		ship._take_damage(ship.health)
		ship._take_damage(1000)
		var wreck: ShipDestruction = get_tree().get_nodes_in_group("ship_destruction")[-1]
		_check(not ship.alive and ship.is_queued_for_deletion()
			and Shopcontrol.shopmoney == cash + reward,
			"Enemy remains immediately dead and rewards only once: %d" % type)
		_check(wreck.get_parent() == main and wreck.get_child_count() == 0
			and wreck.fragments.size() >= 4 and wreck.fragments.size() <= 5
			and wreck.momentum == Vector2(40.0, -20.0)
			and wreck.texture != null, "Detached four/five-piece actual-art wreck: %d" % type)
		if type != Wavecontrol.HARVESTER:
			_check(wreck.texture == sprite, "Wreck preserves the current authored frame")
		else:
			_check(wreck.texture.get_image().get_used_rect().has_area(),
				"Harvester captures its real procedural pixels")
		for first: ShipDestruction.Fragment in wreck.fragments:
			_check(first.region.has_area(), "Fragment uses a valid sprite region")
			for second: ShipDestruction.Fragment in wreck.fragments:
				if first != second:
					_check(not first.region.intersects(second.region), "No overlapping sprite cuts")
		var before: Vector2 = wreck.global_position
		wreck._process(0.2)
		_check(wreck.global_position.is_equal_approx(before + wreck.momentum * 0.2)
			and wreck.age > ShipDestruction.FRACTURE_TIME, "Wreck inherits ship momentum")
		wreck._process(ShipDestruction.DURATION)
		_check(wreck.is_queued_for_deletion(), "Wreck cleans up after the fade")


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
