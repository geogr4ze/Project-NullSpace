extends Node

const Bullet = preload("res://scenes/player_projectile.tscn")
const Tactics = preload("res://scripts/ai/enemy_tactics.gd")
const Manager = preload("res://scripts/ai/projectile_threat_manager.gd")
var failures: int = 0

## Defer integration checks until the real game scene and autoloads can be instantiated.
func _ready() -> void:
	call_deferred("_run")


## Compare optimized results against the brute-force predictor on mixed moving targets
## and the reported large default-fire crowd. Timings are diagnostic, not flaky assertions.
func _run() -> void:
	var arena: Node2D = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(arena)
	var player: Node2D = arena.get_node("Player")
	player.set_physics_process(false)
	var manager: Node = arena.get_node("ProjectileThreatManager")
	manager.set_physics_process(false)
	var center: Vector2 = player.global_position
	var targets: Array[EnemyShip] = []
	var types: Array[int] = [Wavecontrol.ENEMY1, Wavecontrol.ENEMY2, Wavecontrol.ENEMY4,
		Wavecontrol.ENEMY3, Wavecontrol.ENEMY5, Wavecontrol.ENEMY6, Wavecontrol.ENEMY7]
	for index: int in 42:
		var enemy: EnemyShip = arena.spawn_enemy(types[index % types.size()], -1, -1,
			center + Vector2(100 + (index % 7) * 115, -240 + floori(index / 7.0) * 90))
		enemy.set_physics_process(false)
		enemy.rotation = float(index) * 0.27
		enemy.motion_velocity = Vector2(60, -100).rotated(float(index) * 0.53)
		targets.append(enemy)
	var shots: Array[RigidBody2D] = []
	for index: int in 36:
		var mode: int = index % 3
		var velocity: Vector2 = Vector2(800.0 if mode != Modecontrol.PRIMARY3 else 8000.0, 0.0)
		var shot: RigidBody2D = _shot(arena, mode,
			center + Vector2(-150 + index * 25, ((index % 9) - 4) * 55.0),
			velocity.rotated(float(index % 5 - 2) * 0.4))
		shots.append(shot)
		if index % 3 == 0:
			shot.hit_targets[targets[index].get_instance_id()] = true
	targets[1].apply_stun(2.0)
	shots[-1].queue_free()
	_compare(manager, targets, shots, "mixed moving enemies and all weapon modes")
	for enemy: EnemyShip in targets:
		enemy.free()
	for shot: RigidBody2D in shots:
		shot.free()
	targets.clear()
	shots.clear()
	for index: int in 250:
		var enemy: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY1, -1, -1,
			center + Vector2(100 + (index % 20) * 38, -240 + floori(index / 20.0) * 38))
		enemy.set_physics_process(false)
		targets.append(enemy)
	for index: int in 45:
		shots.append(_shot(arena, Modecontrol.PRIMARY1,
			center + Vector2(-150 + index * 20, 0), Vector2(1000, 0)))
	_compare(manager, targets, shots, "250 enemies and 45 default shots")
	var start: int = Time.get_ticks_usec()
	for iteration: int in 30:
		manager._physics_process(1.0 / 60.0)
	print("Crowd dodge benchmark (250 enemies, 45 shots): ",
		float(Time.get_ticks_usec() - start) / 30000.0, " ms per tick")
	arena.free()
	print("Projectile threat tests: ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)


## Spawn a real projectile with its captured mode, travel axis and velocity; pause its AI.
func _shot(arena: Node2D, mode: int, position: Vector2, velocity: Vector2) -> RigidBody2D:
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(mode)
	shot.position = arena.to_local(position)
	shot.rotation = velocity.angle() + PI * 0.5
	shot.linear_velocity = velocity
	arena.add_child(shot)
	shot.set_physics_process(false)
	return shot


## Compare each actual optimized dodge with the original unfiltered geometric calculation.
## The fixture must include both threats and misses to verify meaningful broad-phase coverage.
func _compare(manager: Node, targets: Array[EnemyShip], shots: Array[RigidBody2D],
	description: String) -> void:
	manager._physics_process(1.0 / 60.0)
	var threats: int = 0
	for enemy: EnemyShip in targets:
		var expected: Vector2 = _reference_dodge(enemy, shots)
		if expected != Vector2.ZERO:
			threats += 1
		_check(enemy.incoming_dodge.is_equal_approx(expected),
			"Optimized dodge matches brute force: " + description)
	_check(threats > 0 and threats < targets.size(), "Fixture includes both threats and misses")


## Recreate the previous exhaustive predictor without caching or broad-phase rejection.
## Preserve the legacy shield selection, exact projected widths, and strongest/tie order.
func _reference_dodge(enemy: EnemyShip, shots: Array[RigidBody2D]) -> Vector2:
	if enemy.is_stunned():
		return Vector2.ZERO
	var hitbox: CollisionShape2D = enemy.get_node("CollisionShape2D")
	if enemy.is_tank_shield_active():
		hitbox = enemy.get_node("TankShield/ShieldCollision")
	var strongest: Vector2 = Vector2.ZERO
	for shot: RigidBody2D in shots:
		if shot.is_queued_for_deletion() or shot.hit_targets.has(enemy.get_instance_id()):
			continue
		if not Tactics.can_evade_weapon(enemy.type, shot.weapon_mode):
			continue
		var relative: Vector2 = shot.linear_velocity - enemy.motion_velocity
		if relative.length_squared() < 1.0:
			continue
		var normal: Vector2 = Vector2(-relative.y, relative.x) / relative.length()
		var shot_hitbox: CollisionShape2D = shot.get_node("CollisionShape2D")
		var radius: float = (Tactics.collision_half_width(shot_hitbox, normal)
			+ Tactics.collision_half_width(hitbox, normal) + Manager.COLLISION_SAFETY_MARGIN)
		var dodge: Vector2 = Tactics.projectile_evasion(
			shot_hitbox.global_position, shot.linear_velocity, hitbox.global_position,
			enemy.motion_velocity, radius, Manager.TIME_TO_IMPACT_LIMIT, enemy.strafe_direction
		)
		if dodge.length_squared() > strongest.length_squared():
			strongest = dodge
	return strongest


## Record a failed assertion without suppressing later checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
