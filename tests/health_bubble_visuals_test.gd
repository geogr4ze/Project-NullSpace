extends Node

const Energy = preload("res://scenes/energy.tscn")
const Bullet = preload("res://scenes/player_projectile.tscn")
const Mine = preload("res://scenes/enemy6_mine.tscn")
const AI = preload("res://scripts/ai/enemy7.gd")
const ReleaseVisual = preload("res://scripts/visuals/enemy7_bubble_release.gd")
const HealthBarMotion = preload("res://scripts/visuals/health_bar_motion.gd")

var failures: int = 0


## Start after the test runner and autoloads have entered the tree.
func _ready() -> void:
	call_deferred("_run")


## Exercise display-only easing and the real pickup lifecycle in a sandbox.
## Exit with the assertion failure count reflected in the process status.
func _run() -> void:
	var arena: Node2D = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(arena)
	var player: Node2D = arena.get_node("Player")
	player.set_physics_process(false)
	var center: Vector2 = arena.get_node("PlayerStartPos").global_position
	player.global_position = center
	_verify_easing()
	_verify_enemy_bar(arena, center)
	_verify_mine_bar(arena, center)
	await _verify_bubble(arena, player, center)
	print("Health and bubble visuals: ", failures, " failures")
	arena.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)


## Test frame-rate-independent retargeting and bounded endpoints.
func _verify_easing() -> void:
	var once: float = HealthBarMotion.advance(1.0, 25.0, 100.0, 0.08)
	var twice: float = HealthBarMotion.advance(1.0, 25.0, 100.0, 0.04)
	twice = HealthBarMotion.advance(twice, 25.0, 100.0, 0.04)
	_check(is_equal_approx(once, twice) and once > 0.25 and once < 1.0,
		"Damage easing is independent of frame subdivision")
	_check(HealthBarMotion.advance(0.5, 100.0, 100.0, 0.3) == 1.0,
		"Healing settles to full")
	_check(HealthBarMotion.advance(0.5, 0.0, 100.0, 0.3) == 0.0,
		"Empty display settles to zero")


## Damage, heal and enhance a real ship; confirm that death and bar fading are not delayed.
func _verify_enemy_bar(arena: Node2D, center: Vector2) -> void:
	var tank: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY4, -1, -1,
		center + Vector2(220, 0))
	tank.set_physics_process(false)
	tank.set_process(false)
	var maximum: float = tank.hpbar.max_value
	tank._take_damage(30)
	_check(tank.health == int(maximum) - 30 and tank.hpbar.value == maximum,
		"Hull damage is immediate but display does not snap")
	tank._process(0.04)
	var previous: float = tank.hpbar.value
	_check(previous > tank.health and previous < maximum, "Hull smoothly drops")
	tank._take_damage(10)
	_check(tank.hpbar.value == previous and tank.hpvis_time == 5.0,
		"A new hit retargets the current display and refreshes visibility")
	tank._process(0.04)
	_check(tank.hpbar.value < previous and tank.hpbar.value > tank.health,
		"Repeated damage continues the same motion")
	tank._process(0.3)
	_check(is_equal_approx(tank.hpbar.value, float(tank.health)), "Hull display settles")
	tank._process(5.0)
	tank._process(0.4)
	_check(is_equal_approx(tank.hpbar.self_modulate.a, 0.6), "Existing fade duration remains")
	var support: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY3, -1, -1,
		tank.global_position + Vector2(80, 0))
	support.set_physics_process(false)
	support.support_field_active = true
	support.support_field_progress = 1.0
	previous = tank.hpbar.value
	support._heal_support_allies([tank], 0.0, 1.0, 0.0)
	_check(tank.health == int(previous) + 1 and tank.hpbar.value == previous,
		"Support heals actual HP immediately and retargets the visible bar")
	tank._process(0.04)
	_check(tank.hpbar.value > previous and tank.hpbar.value < tank.health,
		"Healing animates upward")
	var previous_ratio: float = tank.hpbar.ratio
	_check(tank.apply_harvester_enhancement(), "Tank enhancement succeeds")
	_check(tank.health == roundi(maximum * 1.5)
		and is_equal_approx(tank.hpbar.ratio, previous_ratio),
		"Enhancement restores actual HP while retaining displayed fraction")
	tank._process(0.3)
	_check(tank.hpbar.ratio == 1.0, "Enhanced fill settles at full")
	tank._take_damage(30)
	tank._process(0.04)
	previous_ratio = tank.hpbar.ratio
	tank._end_enhancement()
	_check(tank.hpbar.max_value == maximum and is_equal_approx(tank.hpbar.ratio, previous_ratio),
		"Expiry restores max HP without snapping the visible fraction")
	tank._take_damage(tank.health)
	_check(not tank.alive and tank.is_queued_for_deletion(), "Death is immediate")
	support.queue_free()


## Damage a real armed mine and verify that destruction does not wait for the bar.
func _verify_mine_bar(arena: Node2D, center: Vector2) -> void:
	var mine: RigidBody2D = Mine.instantiate()
	mine.position = arena.to_local(center + Vector2(-200, 160))
	arena.add_child(mine)
	mine.set_process(false)
	var shot: RigidBody2D = _shot(arena, 4)
	mine.intercept_projectile(shot)
	_check(mine.health == 6 and mine.hpbar.value == 10, "Mine damage remains immediate")
	mine._process(0.04)
	_check(mine.hpbar.value > 6 and mine.hpbar.value < 10, "Mine bar drains smoothly")
	mine._process(0.3)
	_check(is_equal_approx(mine.hpbar.value, 6.0), "Mine fill settles")
	mine.intercept_projectile(_shot(arena, 6))
	_check(not mine.primed and is_instance_valid(mine.blast_visual),
		"Lethal mine damage still detonates immediately")
	mine.queue_free()


## Exercise capture, partial damage, break, interrupted capture and absorption.
## Check detached art survives collection and remains collision-free.
func _verify_bubble(arena: Node2D, player: Node2D, center: Vector2) -> void:
	var collector: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY7, -1, -1,
		center + Vector2(140, 100))
	collector.set_physics_process(false)
	var ai: Node2D = collector.harvester
	var energy: RigidBody2D = _claim(arena, collector, center + Vector2(260, 100))
	var bubble: Area2D = energy.bubble
	var initial_energy: int = player.energy
	_check(bubble.formation_elapsed == 0.0 and bubble.is_energy_bubble_active(),
		"Protection begins at the start of assembly")
	_check(is_zero_approx(bubble.global_rotation), "Bubble bar stays upright on a rotated pickup")
	var collider: CollisionShape2D = bubble.get_child(0)
	_check(is_equal_approx(collider.shape.radius, bubble.RADIUS), "Full radius during formation")
	energy._on_pickup_area_body_entered(player)
	_check(not energy.dead and player.energy == initial_energy,
		"Pickup is protected during formation")
	bubble._process(0.1)
	_check(is_equal_approx(bubble.formation_elapsed, 0.1), "Bubble assembles progressively")
	bubble.intercept_projectile(_shot(arena, 3))
	_check(bubble.health == 7 and bubble.displayed_health == 1.0,
		"Bubble damage immediately changes real HP, not displayed HP")
	bubble._process(0.04)
	_check(bubble.displayed_health > 0.7 and bubble.displayed_health < 1.0,
		"Bubble fill drains smoothly")
	bubble.intercept_projectile(_shot(arena, 2))
	bubble._process(0.3)
	_check(is_equal_approx(bubble.displayed_health, 0.5)
		and is_equal_approx(bubble.formation_elapsed, bubble.FORM_SECONDS),
		"Bubble fill and formation settle after repeated hits")
	var location: Vector2 = bubble.global_position
	bubble.intercept_projectile(_shot(arena, 5))
	_check(energy.available() and energy.bubble == null and not bubble.active
		and ai.harvest_cooldown == 3.0, "Shatter releases immediately with existing cooldown")
	energy._on_pickup_area_body_entered(player)
	_check(energy.dead and player.energy > initial_energy, "Player can collect during shatter")
	await get_tree().process_frame
	await get_tree().process_frame
	var effect: ReleaseVisual = _release_effect(arena)
	_check(not is_instance_valid(energy), "Collected pickup has been freed")
	_check(is_instance_valid(effect), "Exit effect survives independently of the pickup")
	if is_instance_valid(effect):
		_check(effect.shattered and effect.global_position.is_equal_approx(location)
			and effect.fragment_radius(0, 0.5) > effect.radius,
			"Impact shatter expands from the last bubble position")
		effect._process(effect.duration())
		_check(effect.is_queued_for_deletion(), "Shatter frees itself")
	await get_tree().process_frame
	ai.harvest_cooldown = 0.0
	energy = _claim(arena, collector, center + Vector2(280, 100))
	ai.interrupt()
	_check(energy.available() and not energy.dead and ai.harvest_cooldown == 0.0,
		"Interrupted collection releases without adding a cooldown")
	await get_tree().process_frame
	await get_tree().process_frame
	effect = _release_effect(arena)
	_check(is_instance_valid(effect) and not effect.shattered,
		"Interruption retracts instead of shattering")
	if is_instance_valid(effect):
		_check(effect.fragment_radius(0, 0.5) < effect.radius, "Retraction moves inward")
		effect._process(effect.duration())
	energy.queue_free()
	await get_tree().process_frame
	energy = _claim(arena, collector, center + Vector2(300, 100))
	initial_energy = player.energy
	_check(energy.absorb_harvest(collector) and energy.dead
		and player.energy == initial_energy, "Absorption consumes pickup without player reward")
	ai.interrupt()
	await get_tree().process_frame
	await get_tree().process_frame
	effect = _release_effect(arena)
	_check(is_instance_valid(effect) and not effect.shattered,
		"Successful absorption also leaves a detached retraction")
	collector.queue_free()


## Spawn and reserve an ordinary pickup for a paused Harvester, reproducing a committed pull.
func _claim(arena: Node2D, collector: EnemyShip, location: Vector2) -> RigidBody2D:
	var energy: RigidBody2D = Energy.instantiate()
	energy.position = arena.to_local(location)
	energy.rotation = 0.8
	arena.add_child(energy)
	_check(energy.claim_harvest(collector), "Pickup can be claimed")
	collector.harvester.pickup = energy
	collector.harvester._enter(AI.State.PULL)
	energy.bubble.set_process(false)
	return energy


## Spawn an ordinary projectile well away from the test bodies with specified damage.
func _shot(arena: Node2D, damage: int) -> RigidBody2D:
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY1)
	shot.position = Vector2(-5000, -5000)
	arena.add_child(shot)
	shot.damage = damage
	shot.set_physics_process(false)
	return shot


## Find a live detached release effect, ignoring effects already queued for deletion.
func _release_effect(arena: Node2D) -> ReleaseVisual:
	for child: Node in arena.get_children():
		if child is ReleaseVisual and not child.is_queued_for_deletion():
			return child
	return null


## Record a failure while permitting remaining checks to run.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
