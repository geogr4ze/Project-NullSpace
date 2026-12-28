extends Node

const Boss = preload("res://scripts/ai/enemy8.gd")
const Mine = preload("res://scripts/combat/enemy8_chaos_mine.gd")
const Art = preload("res://scripts/visuals/enemy8_visual.gd")
const Bullet = preload("res://scenes/player_projectile.tscn")
const Energy = preload("res://scenes/energy.tscn")
var failures: int = 0

## Start integration checks after autoload initialization.
func _ready() -> void:
	call_deferred("_run")

## Exercise real sandbox registration, damage zones, independent repair timers, additive
## tractor forces, and the exact warned fan with bounded batched bullets.
func _run() -> void:
	var arena: Node2D = load("res://scenes/combat_sandbox.tscn").instantiate()
	add_child(arena)
	var player: Node2D = arena.ship
	player.set_physics_process(false)
	var center: Vector2 = arena.get_viewport_rect().get_center()
	player.global_position = center - Vector2(300, 0)
	var ship: EnemyShip = arena.spawn_enemy(Wavecontrol.ENEMY8, -1, -1, center)
	ship.set_physics_process(false)
	await get_tree().process_frame
	var boss: Boss = ship.dreadnaught
	_check(is_instance_valid(boss) and ship.health == 650 and ship.speed == 35.0,
		"Boss is registered with its own specialist and stats")
	_check(boss.visual.capture_hull().get_image().get_used_rect().has_area(),
		"Boss owns an opaque faction-themed pixel hull")
	var life: int = ship.health
	_shoot(arena, ship, Art.ARMOR[0], 50)
	_check(ship.health == life, "Armor cannot damage the central crystal")
	_shoot(arena, ship, Art.CORE, 10)
	_check(ship.health == life - 10, "Only the core removes hull HP")
	var energy: RigidBody2D = Energy.instantiate()
	energy.position = center + Vector2(0, 100)
	arena.add_child(energy)
	var before: Vector2 = energy.global_position
	boss.tractor_clock = 0.0
	boss._advance_attacks(0.1)
	_check(boss.tractor_remaining > 0.0 and not player._tractor_velocity().is_zero_approx()
		and energy.global_position != before, "Tractor attracts player and unclaimed pickup")
	_shoot(arena, ship, Art.TRACTOR, Boss.SYSTEM_HP)
	_check(boss.tractor_hp == 0 and boss.tractor_remaining == 0.0
		and player._tractor_velocity().is_zero_approx() and ship.health == life - 10,
		"Tractor disable instantly releases player without damaging crystal")
	_shoot(arena, ship, Art.LAUNCHER, Boss.SYSTEM_HP)
	boss.mine_clock = 0.0
	boss._advance_attacks(0.1)
	_check(get_tree().get_nodes_in_group("enemy8_chaos").is_empty(),
		"Disabled launcher cannot deploy a mine")
	boss._advance_repairs(Boss.REPAIR_SECONDS)
	_check(boss.tractor_hp == Boss.SYSTEM_HP and boss.launcher_hp == Boss.SYSTEM_HP,
		"Independent systems repair after their timeout")
	boss.mine_clock = 0.0
	boss._advance_attacks(0.1)
	var mines: Array[Node] = get_tree().get_nodes_in_group("enemy8_chaos")
	_check(mines.size() == 1, "Active launcher deploys one autonomous mine")
	if mines.size() == 1:
		var mine: Mine = mines[0]
		mine.set_physics_process(false)
		var direction: float = mine.heading
		mine._physics_process(Mine.DRIFT_SECONDS + 0.01)
		_check(mine.warned and not mine.firing and mine.emitted == 0,
			"Mine telegraphs a locked direction before any projectiles")
		mine._physics_process(Mine.WARNING_SECONDS - 0.02)
		_check(mine.emitted == 0, "No projectiles during full warning")
		mine._physics_process(Mine.FIRE_SECONDS + 0.03)
		_check(mine.emitted == 200 and mine.heading == direction
			and is_equal_approx(rad_to_deg(Mine.FAN_ANGLE), 75.0),
			"Mine emits 200 shots in the original fixed 75-degree fan")
		for axis: Vector2 in mine.directions:
			_check(absf(angle_difference(direction, axis.angle())) <= Mine.FAN_ANGLE / 2.0 + 0.001,
				"Every live bullet stays inside the telegraphed fan")
	arena.free()
	get_tree().quit(0 if failures == 0 else 1)

## Deliver one real projectile to the center of an exact authored hit zone.
func _shoot(arena: Node2D, ship: EnemyShip, rect: Rect2i, damage: int) -> void:
	var shot: RigidBody2D = Bullet.instantiate()
	shot.configure_mode(Modecontrol.PRIMARY1)
	shot.position = ship.to_global(Art.world_rect(rect).get_center())
	arena.add_child(shot)
	shot.damage = damage
	ship.intercept_projectile(shot, shot.global_position)
	shot.queue_free()

## Record failures without masking subsequent independent checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
