extends Node

const Energy = preload("res://scenes/energy.tscn")
const Bullet = preload("res://scenes/player_projectile.tscn")
const AI = preload("res://scripts/ai/enemy7.gd")
const Controls = preload("res://scripts/combat/player_controls.gd")
const ShieldVisual = preload("res://scripts/visuals/enemy4_enhanced_shield.gd")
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
	player.set_physics_process(false)
	# Isolate the purchased shield interactions from the stock-loadout regression test.
	Shopcontrol.bought_shield = true
	player._on_shield()
	# The inherited player scene starts outside the viewport before its entry animation.
	var center: Vector2 = arena.get_node("PlayerStartPos").global_position
	player.global_position = center
	var collector: EnemyShip = arena.spawn_enemy(
		Wavecontrol.ENEMY7, -1, -1, center + Vector2(180, 100)
	)
	collector.set_physics_process(false)
	var ai: Node2D = collector.harvester
	_check(is_instance_valid(ai), "Harvester has its specialist AI")
	_check(collector.health == 200 and is_equal_approx(collector.speed, 23.0),
		"Harvester has the revised fixed speed and hull health")
	await _verify_screen_entry(arena, ai.defensive_arena())
	await _verify_multiple_collectors(arena, player, ai.defensive_arena())
	var outside: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(1001, 0))
	_check(ai._nearest_pickup() == null, "Pickups outside 1000 px are ignored")
	var inside: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(999, 0))
	_check(ai._nearest_pickup() == inside, "Pickups within 1000 px are detected")
	outside.queue_free()
	inside.queue_free()
	await get_tree().process_frame
	var other: EnemyShip = arena.spawn_enemy(
		Wavecontrol.ENEMY7, -1, -1, center + Vector2(200, 100)
	)
	other.set_physics_process(false)
	await _verify_unclaimed_alignment(arena, collector, other, player)
	var energy: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(150, 0))
	var initial_energy: int = player.energy
	collector.rotation = PI
	ai.scan_elapsed = 0.0
	ai.tick(0.15)
	_check(ai.state == AI.State.ALIGN and energy.available() and energy.bubble == null,
		"Collector turns before creating either a tether or bubble")
	_finish_alignment(ai)
	_check(ai.state == AI.State.PULL and energy.harvester == collector
		and absf(angle_difference(collector.rotation,
			collector.global_position.angle_to_point(ai.pickup_origin))) < 0.01,
		"An aligned collector exclusively claims the pickup")
	_check(not energy.claim_harvest(other), "A second Harvester cannot claim the same pickup")
	energy._on_pickup_area_body_entered(player)
	_check(not energy.dead and player.energy == initial_energy,
		"Player cannot collect through the shield")
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY1)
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
	_finish_alignment(ai)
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
		collector.rotation = 0.0
		collector.motion_velocity = Vector2.ZERO
		ai.tick(0.15)
		_finish_alignment(ai)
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
	player.set_physics_process(false)
	player.global_position = collector.to_global(Vector2(150, 150))
	await get_tree().physics_frame
	await get_tree().physics_frame
	collector.motion_velocity = Vector2.ZERO
	collector.repulsion_velocity = Vector2.ZERO
	var fire_position: Vector2 = collector.global_position
	ai.tick(0.125)
	_check(is_equal_approx(heading, collector.rotation), "Firing cannot turn the Harvester")
	_check(collector.global_position.is_equal_approx(fire_position),
		"Firing no longer forces backward drift after the initial kick")
	_check(absf(ai.visual.position.x) > 0.0 and ai.visual.position.y == 0.0
		and ai.laser_origin() == AI.LASER_MUZZLE + ai.visual.position,
		"Subtle firing shake is axial and the laser origin tracks the sprite")
	ai.tick(4.875)
	_check(ai.state == AI.State.SEEK, "Laser ends after exactly five seconds")
	collector.health = 200
	ai.stored = 3
	ai.tick(0.01)
	ai.tick(AI.CHARGE_SECONDS)
	collector._take_damage(100)
	_check(collector.health == 100 and ai.state == AI.State.FIRE,
		"Laser continues at 50% hull")
	collector._take_damage(1)
	_check(collector.health == 99 and ai.state == AI.State.SEEK
		and ai.stored == 0 and is_zero_approx(ai.damage_elapsed),
		"Damage below 50% immediately cancels the beam without refunding cells")
	await _verify_laser_contact(collector, other, player, center)
	_verify_harvester_coast(collector, player)
	await _verify_defensive_movement(arena, collector, player)
	var support: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY3, -1, -1, center)
	var tank: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY4, -1, -1, center)
	support.set_physics_process(false)
	tank.set_physics_process(false)
	_check(ai._strongest_ally() == tank, "All-full fallback selects highest threat")
	support.health = 2
	tank.health = 45
	_check(ai._strongest_ally() == support, "A severely wounded ally can outrank a stronger ship")
	tank.health = 15
	_check(ai._strongest_ally() == tank, "Threat-weighted missing HP favors a wounded strong ally")
	collector.health = 14
	ai.stored = 3
	ai.tick(0.01)
	_check(tank.enhancement_active and not support.enhancement_active and ai.stored == 0,
		"Low hull Harvester boosts the highest-priority wounded ally instead of firing")
	_check(tank.health == int(tank.hpbar.max_value) and tank.health == 113,
		"Enhancement instantly restores the real maximum HP independent of bar animation")
	_check(ai._strongest_ally() == support, "Already enhanced ally is excluded from targeting")
	await _verify_tank_enhancement(tank)
	_verify_support_enhancement(arena, support, center)
	var rail: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY5, -1, -1, center)
	rail.set_physics_process(false)
	# The sandbox player spawn can initially be outside the railgun safe rectangle.
	# Test the firing kick from the actual interior, where bounds do not clip it.
	rail.global_position = rail._railgun_arena().get_center()
	rail.railgun_entered = true
	rail.health = 25
	rail.apply_harvester_enhancement()
	_check(rail.enhancement_particles.emitting and rail.health == 150,
		"Railgun emits purple buff particles and receives full enhanced HP")
	var shots: Array[Vector2] = []
	var record_shot: Callable = func(bullet: RigidBody2D) -> void:
		shots.append(bullet.linear_velocity)
	Signalbus.shot_RG.connect(record_shot)
	var headings: Array[float] = [0.2, -1.4, 2.6]
	for index: int in headings.size():
		rail.global_rotation = headings[index]
		rail.motion_velocity = Vector2.UP.rotated(headings[index]) * rail.RAILGUN_RETREAT_SPEED
		rail._update_enhancement(0.6 if index == 0 else 0.65)
		_check(shots.size() == index + 1, "Enhanced railgun emits its scheduled shot")
		if shots.size() != index + 1:
			break
		var kick: Vector2 = -shots[index].normalized()
		_check(rail.railgun_recoil_velocity.is_equal_approx(kick * rail.RAILGUN_RECOIL_SPEED),
			"Each enhanced shot resets recoil opposite its own direction, without stacking")
		var origin: Vector2 = rail.global_position
		rail._apply_external_motion(1.0 / 60.0)
		var displacement: Vector2 = rail.global_position - origin
		_check(displacement.dot(kick) > 0.0 and absf(displacement.cross(kick)) < 0.01,
			"Each enhanced shot visibly kicks straight backwards, even while strafing")
		_check(rail.enhanced_shots_remaining == 2 - index
			and rail.enhancement_active == (index < 2), "Enhanced burst retains its three shots")
	Signalbus.shot_RG.disconnect(record_shot)
	_check(not rail.enhancement_active and not rail.enhancement_particles.emitting
		and shots.size() == 3, "Railgun enhancement ends after three actual shots")
	for velocity: Vector2 in shots:
		_check(is_equal_approx(velocity.length(), absf(rail.RGbullet_speed) * 1.5),
			"Each enhanced shot retains its increased projectile speed")
	var mine: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY6, -1, -1, center)
	mine.set_physics_process(false)
	mine.apply_harvester_enhancement()
	_check(mine.enhancement_particles.emitting, "Mineship emits purple buff particles")
	mine._update_enhancement(0.7)
	for index: int in 4:
		mine._update_enhancement(0.5)
	_check(not mine.enhancement_active and mine.enhanced_shots_remaining == 0,
		"Mineship enhancement ends after five deployments")
	for enemy_type: int in [Wavecontrol.ENEMY1, Wavecontrol.ENEMY2]:
		var ally: EnemyShip = arena.spawn_enemy(enemy_type, -1, -1, center)
		ally.set_physics_process(false)
		ally.apply_harvester_enhancement()
		_check(ally.enhancement_particles.emitting, "Ordinary ally emits purple particles")
		ally._update_enhancement(15.0)
		_check(not ally.enhancement_particles.emitting, "Ordinary ally stops emitting on expiry")
	collector.health = 200
	var interrupted: RigidBody2D = _energy_at(arena,
		collector.global_position + Vector2(160, 0))
	ai.state = AI.State.SEEK
	ai.scan_elapsed = 0.0
	ai.tick(0.15)
	_finish_alignment(ai)
	collector.apply_stun(1.0)
	_check(interrupted.available() and ai.stored == 0, "Stun releases unabsorbed pickup")
	arena.queue_free()
	await get_tree().process_frame
	print("Harvester tests: ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)

## Exercise right-edge campaign entry with a nearby pickup and a full energy store.
## A ship must reach the safe visible rectangle before reserving or charging; displaced
## uncommitted charges must keep their cells. Uses a paused, real Harvester hull.
func _verify_screen_entry(arena: Node2D, bounds: Rect2) -> void:
	var edge: Vector2 = Vector2(bounds.end.x, bounds.get_center().y)
	var entrance: Vector2 = edge + Vector2(140.0, 0.0)
	var entrant: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY7, -1, -1, entrance)
	entrant.set_physics_process(false)
	var ai: Node2D = entrant.harvester
	entrant.rotation = PI
	var candidate: RigidBody2D = _energy_at(arena, edge - Vector2(100.0, 0.0))
	_advance_defensive_time(ai, 1.0)
	_check(ai.state == AI.State.SEEK and ai.pickup == null and candidate.available()
		and entrant.global_position.x < entrance.x and entrant.global_position.x > bounds.end.x
		and entrance.distance_to(entrant.global_position) <= entrant.speed,
		"Offscreen Harvester glides inward rather than capturing nearby energy")
	ai.stored = AI.CAPACITY
	ai.tick(0.1)
	_check(ai.state == AI.State.SEEK and ai.stored == AI.CAPACITY,
		"Even a loaded Harvester cannot start charging before screen entry")
	for step: int in 600:
		if bounds.grow(0.01).has_point(entrant.global_position):
			break
		ai.tick(1.0 / 60.0)
	_check(bounds.grow(0.01).has_point(entrant.global_position)
		and ai.state == AI.State.SEEK, "Harvester completes entry before starting an attack")
	ai.tick(0.05)
	_check(ai.state == AI.State.CHARGE, "Visible loaded Harvester resumes normal charging")
	entrant.global_position = entrance
	ai.tick(0.1)
	_check(ai.state == AI.State.SEEK and ai.stored == AI.CAPACITY,
		"An offscreen uncommitted charge is abandoned without consuming cells")
	ai.stored = 0
	entrant.global_position = edge - Vector2(25.0, 0.0)
	entrant.rotation = PI
	entrant.motion_velocity = Vector2.ZERO
	ai.scan_elapsed = 0.0
	ai.tick(0.15)
	_finish_alignment(ai)
	_check(ai.state == AI.State.PULL and candidate.harvester == entrant,
		"Entry restriction does not prevent normal collection when visible")
	ai.interrupt()
	candidate.queue_free()
	entrant.queue_free()
	await get_tree().process_frame


## Verify a late-wave trio can reserve separate cells without duplication and that
## breaking one bubble neither releases the other claims nor disables the other ships.
## The player can recover the released pickup, and uninterrupted pulls consume one each.
func _verify_multiple_collectors(arena: Node2D, player: Node2D, bounds: Rect2) -> void:
	var ships: Array[EnemyShip] = []
	var cells: Array[RigidBody2D] = []
	for index: int in 3:
		var location: Vector2 = bounds.get_center() + Vector2((index - 1) * 300.0, -180.0)
		var ship: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY7, -1, -1, location)
		ship.set_physics_process(false)
		ship.rotation = 0.0
		ships.append(ship)
		cells.append(_energy_at(arena, location + Vector2(80.0, 0.0)))
	for index: int in 3:
		var ai: Node2D = ships[index].harvester
		ai.tick(0.15)
		_finish_alignment(ai)
		_check(ai.state == AI.State.PULL and cells[index].harvester == ships[index],
			"Each of three Harvesters owns a distinct pickup")
	_check(not cells[0].claim_harvest(ships[1]), "An owned pickup cannot be duplicated")
	cells[0].release_harvest(true)
	_check(ships[0].harvester.harvest_cooldown == AI.HARVEST_COOLDOWN
		and cells[0].available(), "Breaking one bubble releases its cell and locks only its owner")
	var previous_energy: int = player.energy
	cells[0]._on_pickup_area_body_entered(player)
	_check(cells[0].dead and player.energy > previous_energy,
		"The player can reclaim energy despite multiple active Harvesters")
	for index: int in range(1, 3):
		var ai: Node2D = ships[index].harvester
		_check(ai.harvest_cooldown == 0.0 and cells[index].harvester == ships[index],
			"Other collectors retain independent claims and cooldowns")
		ai.tick(2.0)
		_check(cells[index].dead and ai.stored == 1,
			"Each uninterrupted collector consumes exactly one distinct cell")
	for ship: EnemyShip in ships:
		ship.queue_free()
	for cell: RigidBody2D in cells:
		if is_instance_valid(cell) and not cell.is_queued_for_deletion():
			cell.queue_free()
	await get_tree().process_frame


## Advance only the alignment stage until it finishes; requires a stationary test scene.
func _finish_alignment(ai: Node2D) -> void:
	for step: int in 60:
		if ai.state != AI.State.ALIGN:
			break
		ai.tick(0.05)


## Check that approaching an energy pickup does not reserve it; a player or another
## Harvester may still collect/claim it, and an out-of-range candidate is abandoned.
func _verify_unclaimed_alignment(
	arena: Node2D, collector: EnemyShip, other: EnemyShip, player: Node2D
) -> void:
	var ai: Node2D = collector.harvester
	for case_index: int in 3:
		collector.rotation = PI
		collector.motion_velocity = Vector2.ZERO
		ai.scan_elapsed = 0.0
		var candidate: RigidBody2D = _energy_at(arena,
			collector.global_position + Vector2(200, 0))
		ai.tick(0.05)
		_check(ai.state == AI.State.ALIGN and candidate.available()
			and candidate.bubble == null, "Alignment does not prematurely freeze the pickup")
		match case_index:
			0:
				var before: int = player.energy
				candidate._on_pickup_area_body_entered(player)
				_check(candidate.dead and player.energy > before,
					"Player can collect energy while Harvester is turning")
			1:
				_check(candidate.claim_harvest(other), "Another Harvester may claim during alignment")
			2:
				candidate.global_position = collector.global_position + Vector2(1001, 0)
		ai.tick(0.05)
		_check(ai.state == AI.State.SEEK and ai.pickup == null and ai.harvest_cooldown == 0.0,
			"Invalid candidate is abandoned without the broken-bubble cooldown")
		if case_index == 1:
			_check(candidate.harvester == other,
				"Abandoning alignment never releases another Harvester's claim")
			candidate.release_harvest()
		candidate.queue_free()
		await get_tree().process_frame


## Verify the real beam/hull query, immediate shield break, damage cadence and contact
## recovery. Requires a live sandbox player and two Harvester controllers with AI paused.
func _verify_laser_contact(
	collector: EnemyShip, other: EnemyShip, player: Node2D, center: Vector2
) -> void:
	var ai: Node2D = collector.harvester
	var second_ai: Node2D = other.harvester
	other.global_position = center + Vector2(1000, -1000)
	collector.global_position = center
	collector.rotation = 0.0
	player.reset_for_sandbox(1000)
	player.set_physics_process(false)
	player.shield_act = true
	player.shield = player.max_shield
	player.global_position = center + Vector2(150, 100)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ai._enter(AI.State.FIRE)
	ai.damage_elapsed = AI.LASER_TICK
	var hull_before: int = player.health
	ai._update_beam_contact(0.0)
	_check(player.health == hull_before and player.shield == player.max_shield
		and player.harvester_mobility == 1.0, "Off-axis player receives no beam effects")
	_check(ai.beam_shape.size == Vector2(AI.LASER_LENGTH, 24.0)
		and ai.laser_origin().y == 0.0, "Centered beam retains its original 24 px width")
	player.global_position = center + Vector2(150, 0)
	player.velocity = Vector2(300, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ai._update_beam_contact(0.0)
	_check(player.shield == 0 and not player.shield_act and player.health == hull_before
		and not player.shield_regen_timer.is_stopped(),
		"First contact immediately breaks the active shield without hull spillover")
	_check(is_equal_approx(player.harvester_mobility, 0.6)
		and player.velocity.is_equal_approx(Vector2(180, 0)),
		"Beam contact immediately reduces normal movement by forty percent")
	ai._update_beam_contact(0.249)
	_check(player.health == hull_before, "Shield break absorbs the first damage tick")
	ai._update_beam_contact(0.001)
	_check(player.health == hull_before - 5, "Sustained beam deals 5 HP every 0.25 seconds")
	ai._update_beam_contact(0.25)
	_check(player.health == hull_before - 10, "The next damage pulse retains the cadence")
	player.set_harvester_laser_contact(second_ai, true)
	_check(player.harvester_laser_contacts.size() == 2 and player.harvester_mobility == 0.6
		and player.velocity.is_equal_approx(Vector2(180, 0)), "Overlapping beams cannot stack slow")
	player.global_position = center + Vector2(150, 100)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ai._update_beam_contact(0.1)
	player._advance_harvester_mobility(0.125)
	_check(player.harvester_mobility == 0.6, "Another beam keeps the mobility reduction active")
	player.set_harvester_laser_contact(second_ai, false)
	player._advance_harvester_mobility(0.125)
	_check(is_equal_approx(player.harvester_mobility, 0.8), "Movement recovers smoothly")
	player._advance_harvester_mobility(0.125)
	_check(is_equal_approx(player.harvester_mobility, 1.0), "Recovery takes 0.25 seconds")
	player.global_position = center + Vector2(150, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ai._update_beam_contact(0.01)
	_check(player.health == hull_before - 10, "Rapid re-entry cannot bypass the damage cadence")
	ai._update_beam_contact(0.2)
	_check(player.health == hull_before - 15, "Returning to a ready beam damages unshielded hull")
	ai.interrupt()
	_check(player.harvester_laser_contacts.is_empty() and ai.visual.position == Vector2.ZERO,
		"Interruption immediately releases contact and resets firing shake")
	player.reset_for_sandbox(1000)
	player.dashing = true
	player.velocity = Vector2(900, 0)
	player.set_harvester_laser_contact(second_ai, true)
	_check(player.velocity.is_equal_approx(Vector2(900, 0))
		and player.harvester_mobility == 0.6, "The emergency dash retains its committed speed")
	player.set_harvester_laser_contact(second_ai, false)
	player.reset_for_sandbox(1000)
	# Test a fresh, rotated beam hitting an already unshielded ship.
	collector.rotation = PI * 0.5
	player.shield_act = false
	player.global_position = collector.to_global(Vector2(150, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	hull_before = player.health
	ai._enter(AI.State.FIRE)
	ai.damage_elapsed = AI.LASER_TICK
	ai._update_beam_contact(0.0)
	_check(player.health == hull_before - 5 and player.harvester_mobility == 0.6,
		"A rotated beam immediately hits an unshielded player along its centered axis")
	ai.interrupt()
	collector.rotation = 0.0
	player.reset_for_sandbox(1000)


## Ensure stationary Harvester states now coast with the player's actual configured glide.
func _verify_harvester_coast(collector: EnemyShip, player: Node2D) -> void:
	var ai: Node2D = collector.harvester
	var saved_acceleration: float = player.acceleration
	player.acceleration = 0.9
	collector.motion_velocity = Vector2(40, -10)
	var expected: Vector2 = Controls.glide_velocity(
		collector.motion_velocity, Vector2.ZERO, player.acceleration, 0.1
	)
	ai._stop(0.1)
	_check(collector.motion_velocity.is_equal_approx(expected),
		"Harvester decelerates with the player's live configured acceleration")
	collector.motion_velocity = Vector2.ZERO
	player.acceleration = saved_acceleration


## Exercise real Stage 2 steering, collecting, edge recovery and external forces.
## The test uses a stationary player and paused Harvester, advancing AI physics manually.
func _verify_defensive_movement(arena: Node2D, collector: EnemyShip, player: Node2D) -> void:
	var ai: Node2D = collector.harvester
	var old_player_position: Vector2 = player.global_position
	var old_ship_position: Vector2 = collector.global_position
	var old_health: int = collector.health
	var old_rotation: float = collector.rotation
	var bounds: Rect2 = ai.defensive_arena()
	var middle: Vector2 = bounds.get_center()
	player.global_position = middle
	collector.health = 14
	ai.harvest_cooldown = 100.0

	# Retreat to the band from nearby, then coast instead of continuously fleeing.
	collector.global_position = middle + Vector2(200, 0)
	collector.motion_velocity = Vector2.ZERO
	_check(ai._defensive_velocity().x > 0.0, "Stage 2 retreats when closer than 350 px")
	_advance_defensive_time(ai, 12.0)
	var distance: float = collector.global_position.distance_to(middle)
	_check(distance >= AI.DEFENSE_MIN_RANGE and distance <= AI.DEFENSE_MAX_RANGE
		and collector.motion_velocity.length() < 1.0, "Retreat settles inside defensive band")

	# Beyond the band, the Harvester closes the gap rather than sitting far away.
	collector.global_position = middle + Vector2(650, 0)
	collector.motion_velocity = Vector2.ZERO
	_check(ai._defensive_velocity().x < 0.0, "Stage 2 approaches beyond 500 px")
	_advance_defensive_time(ai, 12.0)
	distance = collector.global_position.distance_to(middle)
	_check(distance >= AI.DEFENSE_MIN_RANGE and distance <= AI.DEFENSE_MAX_RANGE
		and collector.motion_velocity.length() < 1.0, "Approach settles inside defensive band")

	# At the edge, a retreat should choose a lateral route instead of getting stuck.
	player.global_position = Vector2(bounds.position.x + 100.0, middle.y)
	collector.global_position = Vector2(bounds.position.x, middle.y)
	collector.motion_velocity = Vector2.ZERO
	var escape: Vector2 = ai._defensive_velocity()
	_check(absf(escape.y) > 0.1 and escape.x >= 0.0,
		"Near-edge retreat steers laterally without heading outside")
	_advance_defensive_time(ai, 22.0)
	distance = collector.global_position.distance_to(player.global_position)
	_check(bounds.grow(0.01).has_point(collector.global_position)
		and distance >= AI.DEFENSE_MIN_RANGE and distance <= AI.DEFENSE_MAX_RANGE,
		"Defensive Harvester can retreat along the edge and stay visible")

	# Knockback or inertia cannot carry it out of view. Stage changes outside the
	# bounds permit inward coasting, avoiding a position snap.
	collector.global_position = Vector2(bounds.position.x, middle.y)
	collector.motion_velocity = Vector2(-100, 0)
	collector.repulsion_velocity = Vector2(-200, 0)
	collector._apply_external_motion(0.1)
	_check(is_equal_approx(collector.global_position.x, bounds.position.x)
		and collector.motion_velocity.x == 0.0 and collector.repulsion_velocity.x == 0.0,
		"External motion and inertia cannot push Stage 2 beyond the playfield")
	collector.global_position = Vector2(bounds.position.x - 20.0, middle.y)
	var outside: Vector2 = collector.global_position
	collector.motion_velocity = Vector2(-100, 0)
	collector._apply_external_motion(0.1)
	_check(collector.global_position.is_equal_approx(outside)
		and ai._defensive_velocity().x > 0.0, "Offscreen transition does not teleport or retreat")
	ai.tick(1.0)
	_check(collector.global_position.x >= bounds.position.x,
		"Offscreen Stage 2 steers back inside the safe rectangle")

	# Range management only gates fresh pulls; existing pulls finish normally.
	player.global_position = middle
	collector.global_position = middle + Vector2(650, 0)
	collector.motion_velocity = Vector2.ZERO
	collector.rotation = 0.0
	ai.harvest_cooldown = 0.0
	ai.scan_elapsed = 0.0
	var pickup: RigidBody2D = _energy_at(arena, collector.global_position + Vector2(100, 0))
	ai.tick(0.15)
	_check(ai.state == AI.State.SEEK and pickup.available(),
		"Far Harvester repositions before beginning a fresh pull")
	collector.global_position = middle + Vector2(425, 0)
	collector.motion_velocity = Vector2.ZERO
	pickup.global_position = collector.global_position + Vector2(100, 0)
	ai.tick(0.15)
	_finish_alignment(ai)
	_check(ai.state == AI.State.PULL and pickup.harvester == collector,
		"Harvester in defensive band still prioritizes available energy")
	player.global_position = middle - Vector2(250, 0)
	ai.tick(0.1)
	_check(ai.state == AI.State.PULL and pickup.harvester == collector,
		"Committed collection is not cancelled if the player moves away")
	ai.interrupt()
	pickup.queue_free()
	collector.health = old_health
	collector.rotation = old_rotation
	collector.global_position = old_ship_position
	collector.motion_velocity = Vector2.ZERO
	collector.repulsion_velocity = Vector2.ZERO
	player.global_position = old_player_position
	await get_tree().process_frame


## Advance a paused Harvester for a positive interval at normal physics frequency.
func _advance_defensive_time(ai: Node2D, seconds: float) -> void:
	for step: int in roundi(seconds * 60.0):
		ai.tick(1.0 / 60.0)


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
	for count: int in range(1, ShieldVisual.HALF_ROWS + 1):
		var stage: PackedVector2Array = ShieldVisual.points_for_rows(count)
		_check(not Geometry2D.decompose_polygon_in_convex(stage).is_empty(),
			"Each symmetric shield reveal stage has valid collision geometry")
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
	tank._advance_tank_shield_transition(0.075)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(tank.is_tank_shield_active() and _shield_at(tank, Vector2(140, 0))
		and not _shield_at(tank, Vector2(70, 0))
		and not _shield_at(tank, Vector2(30, 180)),
		"Arc first appears at its final forward radius, not the tank's center")
	tank._advance_tank_shield_transition(0.3)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var middle_rows: int = ShieldVisual.reveal_rows(0.5)
	_check(tank.enhanced_shield_visual.revealed_half_rows == middle_rows
		and tank.enhanced_shield_collision.polygon == ShieldVisual.points_for_rows(middle_rows)
		and tank.enhanced_shield_visual.scale == Vector2.ONE
		and tank.enhanced_shield_collision.scale == Vector2.ONE,
		"Mid-deployment uses the same fixed-size rows for visual and physics geometry")
	_check(tank.shield_blocks_at(tank.to_global(Vector2(140, 0)))
		and _shield_at(tank, Vector2(120, 80)) and _shield_at(tank, Vector2(120, -80))
		and not _shield_at(tank, Vector2(30, 180)) and not _shield_at(tank, Vector2(30, -180)),
		"Both sides sweep outward; unrevealed tips cannot block attacks")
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
	var damage_before: int = tank.health
	var shield_before: int = tank.tank_shield_hp
	_strike_tank(tank, 1000, Vector2(140, 0))
	_check(tank.tank_shield_hp == shield_before and tank.health == damage_before
		and tank.is_tank_shield_active(), "Enhanced arc cannot be broken even by huge laser damage")
	_strike_tank(tank, 5, Vector2(-40, 0))
	_check(tank.health == damage_before - 5 and tank.tank_shield_hp == shield_before,
		"Attack through exposed rear still deals hull damage")
	_check(not tank.apply_harvester_enhancement(), "Enhancements cannot stack")
	tank._update_enhancement(14.9)
	_check(tank.enhancement_active, "Tank buff continues until fifteen seconds")
	tank._update_enhancement(0.11)
	_check(not tank.enhancement_active and tank.hpbar.max_value == 75
		and tank.max_tank_shield_hp == 25, "Timed enhancement restores base stats")
	_check(not tank.enhancement_particles.emitting and tank.enhanced_shield_progress == 1.0,
		"Expiry stops particles and begins retraction without snapping")
	tank._advance_tank_shield_transition(0.375)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(tank.enhanced_shield_visual.revealed_half_rows == middle_rows
		and tank.normal_shield_progress == 0.0
		and _shield_at(tank, Vector2(140, 0)) and not _shield_at(tank, Vector2(30, 180)),
		"Enhanced arc sweeps inward from both tips without shrinking its radius")
	tank._advance_tank_shield_transition(0.375)
	_check(not tank.is_tank_shield_active(), "Normal shield waits for full arc retraction")
	tank._advance_tank_shield_transition(0.75)
	_check(tank.is_tank_shield_active() and not tank.enhanced_shield_visual.visible
		and not tank.tank_shield_transition_managed, "Original shield is restored")
	_strike_tank(tank, 100, Vector2(40, 0))
	_check(tank.tank_shield_hp == 0 and not tank.is_tank_shield_active(),
		"Normal shield is breakable again once the enhancement expires")
	tank.apply_harvester_enhancement()
	tank._advance_tank_shield_transition(1.5)
	tank.apply_stun(1.0)
	_check(not tank.is_tank_shield_active(), "Stun immediately suppresses the enhanced arc")
	tank._advance_tank_shield_transition(0.75)
	_check(not tank.enhanced_shield_visual.visible, "Suppressed enhanced arc retracts")


## Route a configured laser projectile at a specific point on the tank in local coordinates.
## Spawn it away from other bodies and remove it after the real interception handler.
func _strike_tank(tank: EnemyShip, damage: int, point: Vector2) -> void:
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY3)
	shot.position = tank.get_parent().to_local(tank.global_position + Vector2(1000, 1000))
	tank.get_parent().add_child(shot)
	shot.damage = damage
	tank.intercept_projectile(shot, tank.to_global(point))
	shot.queue_free()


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
	var inner: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY4, -1, -1,
		support.global_position + Vector2(100, 0))
	var outer: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY4, -1, -1,
		support.global_position + Vector2(450, 0))
	var outside: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY4, -1, -1,
		support.global_position + Vector2(500, 0))
	for ally: EnemyShip in [inner, outer, outside]:
		ally.set_physics_process(false)
		ally.health = 30
	support._update_support_field(0.25)
	_check(support.support_field.scale.is_equal_approx(support.support_field_scale),
		"Ordinary deployed field has its original size")
	support.apply_harvester_enhancement()
	_check(support.hpbar.max_value == 30 and support.health == 30
		and support.enhancement_particles.emitting,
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
