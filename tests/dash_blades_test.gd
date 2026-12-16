extends Node

const Player = preload("res://scripts/player.gd")
const Blades = preload("res://scripts/combat/dash_blades.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
var failures: int = 0

## Defer the integration test until the autoloads and viewport are ready.
func _ready() -> void:
	call_deferred("_run")

## Verify charge-only visuals, swept multi-target blade damage, shield blocking and optional upgrade.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	_check(Shopcontrol.bought_blades, "Blade upgrade defaults to purchased")
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	await get_tree().process_frame
	var start: Vector2 = Vector2(400, 550)
	player.global_position = start
	player.global_rotation = 0.0
	var support: EnemyShip = _spawn_static(main, Wavecontrol.SUPPORT, Vector2(415, 345))
	var tank: EnemyShip = _spawn_static(main, Wavecontrol.TANK, Vector2(385, 235))
	var basic: EnemyShip = _spawn_static(main, Wavecontrol.BASIC, Vector2(415, 210))
	var outside: EnemyShip = _spawn_static(main, Wavecontrol.BASIC, Vector2(620, 345))
	# Let PhysicsServer2D synchronize shapes and transforms before manual swept queries.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var initial_support_hp: int = support.health
	var initial_tank_hp: int = tank.health
	var initial_shield_hp: int = tank.tank_shield_hp
	var initial_outside_hp: int = outside.health

	_check(Blades.blade_rows(1.0, 1).size() > Blades.blade_rows(0.0, 1).size(),
		"Full-charge blade has more pixel rows than a minimum-charge blade")
	player.dash_blades.show_charge(1.0)
	player.dash_blades.sweep(start, start + Vector2.UP * 400.0, 0.0)
	_check(support.health == initial_support_hp and not player.dash_blades.striking,
		"Charging blades cannot damage enemies")
	player.dash_blades.end_dash()
	_check(player._try_start_dash(start + Vector2.UP * 400.0, 1.0),
		"Purchased blades allow an offensive dash")
	_check(is_equal_approx(player.DASH_SPEED, 900.0) and
		is_equal_approx(player.dash_time_remaining * player.DASH_SPEED, Ability.DASH_MAX_DISTANCE),
		"Full dash uses the tuned distance and speed")
	player.handle_movement(0.2)
	_check(support.health == initial_support_hp - Blades.DAMAGE,
		"Swept hitbox catches the support between dash positions")
	player.dash_blades.sweep(start, player.global_position, player.global_rotation)
	_check(support.health == initial_support_hp - Blades.DAMAGE,
		"Repeated blade overlap cannot strike the same enemy twice in one dash")
	player.handle_movement(1.0)
	_check(basic.health == 0 and not basic.alive,
		"Dash can strike a second enemy and uses the enemy's normal lethal damage path")
	_check(tank.health == initial_tank_hp and tank.tank_shield_hp == initial_shield_hp,
		"Active tank shield blocks blade damage and remains intact")
	_check(outside.health == initial_outside_hp, "Enemy outside the blade sweep is unaffected")
	_check(not player.dash_blades.visible and not player.dash_blades.striking,
		"Blade visuals and damage are disabled at dash completion")

	# A subsequent dash has a fresh registry; disabling the upgrade does not disable travel.
	player.global_position = start
	player.dash_control(player.DASH_COOLDOWN)
	Shopcontrol.bought_blades = false
	Shopcontrol.bought_dash = false
	_check(player._try_start_dash(start + Vector2.UP * 400.0, 1.0),
		"Unpurchased blades and legacy dash flag cannot prevent ordinary dash mobility")
	player.handle_movement(1.0)
	_check(player.global_position.is_equal_approx(start + Vector2.UP * 400.0),
		"Blade-free dash travels its full tuned range")
	_check(support.health == initial_support_hp - Blades.DAMAGE and not player.dash_blades.visible,
		"Blade-free dash cannot damage or display blades")

	player.global_position = start
	player.dash_control(player.DASH_COOLDOWN)
	Shopcontrol.bought_blades = true
	tank.tank_shield_hp = 0
	tank.get_node("TankShield/ShieldCollision").set_deferred("disabled", true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(player._try_start_dash(start + Vector2.UP * 400.0, 1.0),
		"Next charged dash starts a new hit registry")
	player.handle_movement(1.0)
	_check(support.health == initial_support_hp - Blades.DAMAGE * 2,
		"A new dash can hit the same surviving enemy once again")
	_check(tank.health == initial_tank_hp - Blades.DAMAGE,
		"Blades damage an unshielded tank through the standard hull path")
	main.free()
	Shopcontrol.reset_run()
	_check(Shopcontrol.bought_blades, "Run reset restores the provisional blade unlock")
	get_tree().quit(1 if failures > 0 else 0)

## Spawn a real enemy under Main, disable its movement and place it at a deterministic position.
func _spawn_static(main: Node2D, enemy_type: int, location: Vector2) -> EnemyShip:
	main.call("spawn_enemy", enemy_type)
	var enemy: EnemyShip = get_tree().get_nodes_in_group("enemy_ai")[-1] as EnemyShip
	enemy.set_physics_process(false)
	enemy.global_position = location
	return enemy

## Record and print a failing blade assertion.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
