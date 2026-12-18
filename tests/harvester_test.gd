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
	await _verify_tank_enhancement(tank)
	_verify_support_enhancement(arena, support, center)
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
		ally._update_enhancement(15.0)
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

## Verify the shield's geometry, actual physics collider, sequential swap and timed expiry.
## Requires an already enhanced tank with normal processing paused.
func _verify_tank_enhancement(tank: EnemyShip) -> void:
	_check(tank.hpbar.max_value == 113 and tank.max_tank_shield_hp == 38
		and is_instance_valid(tank.enhanced_shield_collision),
		"Tank receives 1.5x hull and shield plus a forward arc")
	var points: PackedVector2Array = tank.enhanced_shield_collision.polygon
	_check(points == ShieldVisual.shield_points()
		and Geometry2D.is_point_in_polygon(Vector2(140, 0), points)
		and Geometry2D.is_point_in_polygon(Vector2(30, 180), points)
		and not Geometry2D.is_point_in_polygon(Vector2(80, 0), points)
		and not Geometry2D.is_point_in_polygon(Vector2(155, 0), points)
		and not Geometry2D.decompose_polygon_in_convex(points).is_empty(),
		"Stepped half-oval has a valid hollow pixel arc")
	_check(tank.enhancement_particles.emitting, "Enhanced tank emits purple particles")
	_check(not tank.is_tank_shield_active() and tank.normal_shield_progress == 1.0,
		"Ordinary shield stops protecting as its retraction starts")
	tank._advance_tank_shield_transition(0.375)
	_check(is_equal_approx(tank.normal_shield_progress, 0.5)
		and tank.enhanced_shield_progress == 0.0,
		"Normal shield retracts before enhanced shield appears")
	tank._advance_tank_shield_transition(0.375)
	_check(not tank.is_tank_shield_active() and tank.normal_shield_progress == 0.0,
		"Tank is exposed between shield forms")
	tank._advance_tank_shield_transition(0.375)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(tank.enhanced_shield_visual.scale.is_equal_approx(Vector2(0.5, 0.5))
		and tank.enhanced_shield_collision.scale.is_equal_approx(Vector2(0.5, 0.5)),
		"Mid-deployment visual and physics geometry use same eased scale")
	_check(tank.is_tank_shield_active() and tank.shield_blocks_at(tank.to_global(Vector2(70, 0)))
		and not tank.shield_blocks_at(tank.to_global(Vector2(140, 0))),
		"Only deployed portion blocks attacks")
	tank._advance_tank_shield_transition(0.375)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(tank.shield_blocks_at(tank.to_global(Vector2(140, 0)))
		and not tank.shield_blocks_at(tank.to_global(Vector2(80, 0)))
		and not tank.shield_blocks_at(tank.to_global(Vector2(-40, 0))),
		"Full enhanced shield leaves hollow interior and rear exposed")
	_check(_shield_at(tank, Vector2(140, 0)) and not _shield_at(tank, Vector2(80, 0))
		and not _shield_at(tank, Vector2(-40, 0)),
		"Actual physics queries match the drawn arc, including the opening")
	_check(not tank.apply_harvester_enhancement(), "Enhancements cannot stack")
	tank._update_enhancement(14.9)
	_check(tank.enhancement_active, "Tank buff continues until fifteen seconds")
	tank._update_enhancement(0.11)
	_check(not tank.enhancement_active and tank.hpbar.max_value == 75
		and tank.max_tank_shield_hp == 25, "Timed enhancement restores base stats")
	_check(not tank.enhancement_particles.emitting and tank.enhanced_shield_progress == 1.0,
		"Expiry stops particles and begins retraction without snapping")
	tank._advance_tank_shield_transition(0.375)
	_check(tank.enhanced_shield_visual.scale.is_equal_approx(Vector2(0.5, 0.5))
		and tank.normal_shield_progress == 0.0, "Enhanced arc shrinks toward the center")
	tank._advance_tank_shield_transition(0.375)
	_check(not tank.is_tank_shield_active(), "Normal shield waits for full arc retraction")
	tank._advance_tank_shield_transition(0.75)
	_check(tank.is_tank_shield_active() and not tank.enhanced_shield_visual.visible
		and not tank.tank_shield_transition_managed, "Original shield is restored")
	tank.apply_harvester_enhancement()
	tank._advance_tank_shield_transition(1.5)
	tank.apply_stun(1.0)
	_check(not tank.is_tank_shield_active(), "Stun immediately suppresses the enhanced arc")
	tank._advance_tank_shield_transition(0.75)
	_check(not tank.enhanced_shield_visual.visible, "Suppressed enhanced arc retracts")


## Query only this tank's actual active shield at a point in its local space.
func _shield_at(tank: EnemyShip, point: Vector2) -> bool:
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.position = tank.to_global(point)
	query.collision_mask = 1 << 9
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for hit: Dictionary in tank.get_world_2d().direct_space_state.intersect_point(query):
		if hit["collider"] == tank.get_node("TankShield"):
			return true
	return false


## Verify enhanced support's independent pulse timers, expanding coverage and smooth shrink.
## Place isolated wounded allies near the support and outside its enhanced range.
func _verify_support_enhancement(arena: Node2D, support: EnemyShip, center: Vector2) -> void:
	support.global_position = center + Vector2(1000, 1000)
	var inner: EnemyShip = arena.spawn_enemy(Wavecontrol.TANK, -1, -1,
		support.global_position + Vector2(100, 0))
	var outer: EnemyShip = arena.spawn_enemy(Wavecontrol.TANK, -1, -1,
		support.global_position + Vector2(450, 0))
	var outside: EnemyShip = arena.spawn_enemy(Wavecontrol.TANK, -1, -1,
		support.global_position + Vector2(500, 0))
	for ally: EnemyShip in [inner, outer, outside]:
		ally.set_physics_process(false)
		ally.health = 30
	support._update_support_field(0.25)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale),
		"Ordinary deployed field has its original size")
	support.apply_harvester_enhancement()
	_check(support.hpbar.max_value == 30 and support.enhancement_particles.emitting,
		"Support receives hull boost and particles")
	support._update_support_field(0.375)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale * 1.25)
		and inner.health == 30 and outer.health == 30,
		"Field grows smoothly; no heal before 0.75 seconds")
	support._update_support_field(0.375)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale * 1.5)
		and inner.health == 35 and outer.health == 30,
		"Full growth and first 5 HP pulse; new entrant has not earned a pulse")
	support._update_support_field(0.75)
	_check(inner.health == 40 and outer.health == 35 and outside.health == 30,
		"Enhanced field heals covered allies independently, never beyond its range")
	inner.health = 73
	support._update_support_field(0.75)
	_check(inner.health == 75, "Enhanced healing caps at maximum hull")
	inner.health = 60
	support._update_enhancement(14.9)
	_check(support.enhancement_active, "Support enhancement lasts fifteen seconds")
	support._update_enhancement(0.11)
	_check(support.hpbar.max_value == 20 and support.support_field.scale.is_equal_approx(
		support.support_field_scale * 1.5), "Expiry restores stats without snapping field size")
	support._update_support_field(0.375)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale * 1.25),
		"Field smoothly shrinks through halfway extent")
	support._update_support_field(0.375)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale),
		"Field returns to ordinary range")
	for ally: EnemyShip in [inner, outer, outside]:
		ally.queue_free()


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
