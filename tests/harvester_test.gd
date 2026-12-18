extends Node

const Energy = preload("res://scenes/energy.tscn")
const Bullet = preload("res://scenes/bullet.tscn")
const AI = preload("res://scripts/ai/harvester.gd")
const ShieldVisual = preload("res://scripts/visuals/enhanced_tank_shield.gd")
var failures: int = 0

## Defer integration tests until the normal autoloads and scene tree are ready.
func _ready() -> void:
	call_deferred("_run")

## Verify resource ownership, shield counterplay, laser lock and ally enhancements
## using the real arena, projectiles, energy scene and enemy registration.
func _run() -> void:
	var arena: Node2D = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(arena)
	var player: Node2D = arena.get_node("Player")
	var center: Vector2 = player.global_position
	var collector: EnemyShip = arena.spawn_enemy(
		Wavecontrol.HARVESTER, -1, -1, center + Vector2(180, 100)
	)
	collector.set_physics_process(false)
	var ai: Node2D = collector.harvester
	_check(is_instance_valid(ai), "Harvester has its specialist AI")
	_check(collector.health == 90 and is_equal_approx(collector.speed, 23.0),
		"Harvester has the revised fixed speed and hull health")
	var outside: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(751, 0))
	_check(ai._nearest_pickup() == null, "Pickups outside 750 px are ignored")
	var inside: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(749, 0))
	_check(ai._nearest_pickup() == inside, "Pickups within 750 px are detected")
	outside.queue_free()
	inside.queue_free()
	await get_tree().process_frame
	var other: EnemyShip = arena.spawn_enemy(
		Wavecontrol.HARVESTER, -1, -1, center + Vector2(200, 100)
	)
	other.set_physics_process(false)
	var energy: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(150, 0))
	var initial_energy: int = player.energy
	ai.tick(0.15)
	_check(ai.state == AI.State.PULL and energy.harvester == collector,
		"Nearest pickup is claimed and one pull starts")
	_check(not energy.claim_harvest(other), "A second Harvester cannot claim the same pickup")
	energy._on_pickup_area_body_entered(player)
	_check(not energy.dead and player.energy == initial_energy,
		"Player cannot collect through the shield")
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(Modecontrol.DEFAULT)
	arena.add_child(shot)
	shot.damage = 10
	energy.bubble.intercept_projectile(shot)
	_check(energy.available() and ai.stored == 0, "Breaking the bubble releases its energy")
	_check(ai.state == AI.State.SEEK and ai.harvest_cooldown == 3.0,
		"Broken claim immediately starts a three-second collection lockout")
	ai.tick(0.1)
	_check(energy.available(), "Harvester cannot instantly reclaim the released pickup")
	ai.tick(2.89)
	_check(energy.available() and ai.state == AI.State.SEEK,
		"Harvester cannot claim any energy before the cooldown expires")
	ai.tick(0.02)
	_check(energy.harvester == collector and ai.state == AI.State.PULL,
		"Harvester can collect again after three seconds")
	var previous: Vector2 = energy.global_position
	ai.tick(0.2)
	_check(is_equal_approx(previous.distance_to(energy.global_position), 15.0),
		"Pickup moves at the revised 75 px/s")
	energy.release_harvest()
	ai.interrupt()
	energy.queue_free()
	await get_tree().process_frame
	for index: int in 3:
		var cell: RigidBody2D = _energy_at(arena,
			collector.global_position + Vector2(80, 0))
		ai.scan_elapsed = 0.0
		ai.tick(0.15)
		ai.tick(2.0)
		_check(cell.dead and ai.stored == index + 1, "One absorption stores exactly one cell")
		ai.tick(0.21)
		await get_tree().process_frame
	ai.tick(0.01)
	_check(ai.state == AI.State.CHARGE and ai.stored == 3, "All three cells required for charge")
	_check(is_equal_approx(AI.CHARGE_SECONDS, 3.5), "Laser charge takes 3.5 seconds")
	_check(AI.charge_turn_response(0.0) > AI.charge_turn_response(1.75)
		and AI.charge_turn_response(1.75) > AI.charge_turn_response(3.0)
		and is_zero_approx(AI.charge_turn_response(3.5)),
		"Charge turning response decreases smoothly to zero")
	ai.tick(3.49)
	_check(ai.state == AI.State.CHARGE and ai.stored == 3,
		"Harvester must complete the full windup before firing")
	ai.tick(0.02)
	_check(ai.state == AI.State.FIRE and ai.stored == 0, "Laser commits all three cells")
	var heading: float = collector.rotation
	ai.tick(1.0)
	_check(is_equal_approx(heading, collector.rotation), "Firing cannot turn the Harvester")
	ai.tick(4.0)
	_check(ai.state == AI.State.SEEK, "Laser ends after exactly five seconds")
	collector.health = 90
	ai.stored = 3
	ai.tick(0.01)
	ai.tick(AI.CHARGE_SECONDS)
	collector._take_damage(67)
	_check(collector.health == 23 and ai.state == AI.State.FIRE,
		"Laser continues above 25% hull")
	collector._take_damage(1)
	_check(collector.health == 22 and ai.state == AI.State.SEEK
		and ai.stored == 0 and is_zero_approx(ai.damage_elapsed),
		"Damage below 25% immediately cancels the beam without refunding cells")
	# Use the actual physics query to distinguish the beam from its surroundings.
	collector.global_position = center
	collector.rotation = 0.0
	player.reset_for_sandbox(1000)
	player.set_physics_process(false)
	player.shield_act = false
	player.global_position = center + Vector2(150, 100)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hull_before: int = player.health
	ai._damage_beam()
	_check(player.health == hull_before, "Beam does not damage an off-axis player")
	player.global_position = center + Vector2(150, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	hull_before = player.health
	ai._damage_beam()
	_check(player.health == hull_before - 2, "Visible beam damages the overlapping player")
	var support: EnemyShip = arena.spawn_enemy(Wavecontrol.SUPPORT, -1, -1, center)
	var tank: EnemyShip = arena.spawn_enemy(Wavecontrol.TANK, -1, -1, center)
	support.set_physics_process(false)
	tank.set_physics_process(false)
	collector.health = 14
	ai.stored = 3
	ai.tick(0.01)
	_check(tank.enhancement_active and not support.enhancement_active and ai.stored == 0,
		"Low hull Harvester boosts the strongest ally instead of firing")
	_check(tank.hpbar.max_value == 113 and tank.max_tank_shield_hp == 38
		and is_instance_valid(tank.enhanced_shield_collision),
		"Tank receives 1.5x hull and shield plus a forward semicircle")
	var points: PackedVector2Array = tank.enhanced_shield_collision.polygon
	_check(points == ShieldVisual.shield_points()
		and Geometry2D.is_point_in_polygon(Vector2(185, 0), points)
		and Geometry2D.is_point_in_polygon(Vector2(30, 180), points)
		and not Geometry2D.is_point_in_polygon(Vector2(195, 0), points)
		and not Geometry2D.decompose_polygon_in_convex(points).is_empty(),
		"190 px stepped shield is wider and has the same valid visual/collision geometry")
	_check(is_instance_valid(tank.enhancement_particles) and tank.enhancement_particles.emitting,
		"Enhanced tank emits purple particles")
	_check(not tank.shield_blocks_at(tank.to_global(Vector2(-40, 0))),
		"Enhanced tank shield leaves its rear exposed")
	_check(not tank.apply_harvester_enhancement(), "Enhancements cannot stack")
	tank._update_enhancement(10.0)
	_check(not tank.enhancement_active and tank.hpbar.max_value == 75
		and tank.max_tank_shield_hp == 25, "Timed enhancement restores base stats")
	_check(not tank.enhancement_particles.emitting, "Timed expiry stops buff particles")
	support.apply_harvester_enhancement()
	_check(support.hpbar.max_value == 30, "Support hull boost applies")
	_check(support.enhancement_particles.emitting, "Support emits purple buff particles")
	support._update_enhancement(10.0)
	_check(support.hpbar.max_value == 20, "Support returns to its ordinary max HP")
	var rail: EnemyShip = arena.spawn_enemy(Wavecontrol.RAILGUN, -1, -1, center)
	rail.set_physics_process(false)
	rail.railgun_entered = true
	rail.apply_harvester_enhancement()
	_check(rail.enhancement_particles.emitting, "Railgun emits purple buff particles")
	rail._update_enhancement(0.6)
	_check(rail.enhancement_active and rail.enhanced_shots_remaining == 1,
		"Railgun enhancement fires its first shot")
	rail._update_enhancement(0.65)
	_check(not rail.enhancement_active and not rail.enhancement_particles.emitting,
		"Railgun enhancement and particle emission end after two shots")
	var mine: EnemyShip = arena.spawn_enemy(Wavecontrol.MINESHIP, -1, -1, center)
	mine.set_physics_process(false)
	mine.apply_harvester_enhancement()
	_check(mine.enhancement_particles.emitting, "Mineship emits purple buff particles")
	mine._update_enhancement(0.7)
	for index: int in 4:
		mine._update_enhancement(0.5)
	_check(not mine.enhancement_active and mine.enhanced_shots_remaining == 0,
		"Mineship enhancement ends after five deployments")
	for enemy_type: int in [Wavecontrol.BASIC, Wavecontrol.SPEED]:
		var ally: EnemyShip = arena.spawn_enemy(enemy_type, -1, -1, center)
		ally.set_physics_process(false)
		ally.apply_harvester_enhancement()
		_check(ally.enhancement_particles.emitting, "Ordinary ally emits purple particles")
		ally._update_enhancement(10.0)
		_check(not ally.enhancement_particles.emitting, "Ordinary ally stops emitting on expiry")
	collector.health = 90
	var interrupted: RigidBody2D = _energy_at(arena,
		collector.global_position + Vector2(160, 0))
	ai.state = AI.State.SEEK
	ai.scan_elapsed = 0.0
	ai.tick(0.15)
	collector.apply_stun(1.0)
	_check(interrupted.available() and ai.stored == 0, "Stun releases unabsorbed pickup")
	arena.queue_free()
	await get_tree().process_frame
	print("Harvester tests: ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)

## Add a normal energy pickup at a world position, returning the live node.
func _energy_at(arena: Node2D, location: Vector2) -> RigidBody2D:
	var energy: RigidBody2D = Energy.instantiate()
	energy.position = arena.to_local(location)
	arena.add_child(energy)
	return energy

## Record a failed assertion without suppressing independent checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
