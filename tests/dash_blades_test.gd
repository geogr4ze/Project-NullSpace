extends Node

const Player = preload("res://scripts/player.gd")
const Blades = preload("res://scripts/combat/alternate1_blades.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Form = preload("res://scripts/visuals/alternate1_form.gd")
var failures: int = 0

## Defer the integration test until the autoloads and viewport are ready.
func _ready() -> void:
	call_deferred("_run")

## Verify charge-only visuals, swept multi-target blade damage, shield blocking and optional upgrade.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	_check(not Shopcontrol.bought_blades, "Blades start locked")
	Shopcontrol.bought_blades = true
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	await get_tree().process_frame
	_test_tucked_art(player)
	_test_blade_geometry()
	var start: Vector2 = Vector2(400, 550)
	player.global_position = start
	player.global_rotation = 0.0
	var support: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY3, Vector2(415, 345))
	var tank: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY4, Vector2(385, 235))
	var basic: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY1, Vector2(415, 210))
	var outside: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY1, Vector2(620, 345))
	var right_flank: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY1, Vector2(424, 300))
	var left_flank: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY1, Vector2(376, 300))
	var past_flare: EnemyShip = _spawn_static(main, Wavecontrol.ENEMY1, Vector2(439, 300))
	# Small colliders distinguish the compact wings from their former larger attack area.
	for flank: EnemyShip in [right_flank, left_flank, past_flare]:
		var shape: CircleShape2D = CircleShape2D.new()
		shape.radius = 3.0
		flank.get_node("CollisionShape2D").shape = shape
	# Let PhysicsServer2D synchronize shapes and transforms before manual swept queries.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var initial_support_hp: int = support.health
	var initial_tank_hp: int = tank.health
	var initial_shield_hp: int = tank.tank_shield_hp
	var initial_outside_hp: int = outside.health

	player.dash_blades.show_charge(1.0)
	player.dash_blades.sweep(start, start + Vector2.UP * Ability.DASH_MAX_DISTANCE, 0.0)
	_check(support.health == initial_support_hp and not player.dash_blades.striking,
		"Charging blades cannot damage enemies")
	player.dash_blades.end_dash()
	_check(player._try_start_dash(start + Vector2.UP * Ability.DASH_MAX_DISTANCE, 1.0),
		"Purchased blades allow an offensive dash")
	_check(player.dash_ship_form.visible and not player.player_skin.visible,
		"Committed dash uses the tucked sprite")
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
	_check(right_flank.health == 0 and left_flank.health == 0,
		"Both compact wings damage narrow targets within their revised reach")
	_check(past_flare.alive and past_flare.health == Wavecontrol.enemies[Wavecontrol.ENEMY1]["health"],
		"A narrow target inside the former larger attack area is now unaffected")
	_check(basic.health == 0 and not basic.alive,
		"Dash can strike a second enemy and uses the enemy's normal lethal damage path")
	_check(tank.health == initial_tank_hp and tank.tank_shield_hp == initial_shield_hp,
		"Active tank shield blocks blade damage and remains intact")
	_check(outside.health == initial_outside_hp, "Enemy outside the blade sweep is unaffected")
	_check(not player.dash_blades.visible and not player.dash_blades.striking,
		"Blade visuals and damage are disabled at dash completion")
	_check(not player.dash_ship_form.visible and player.player_skin.visible,
		"Dash completion restores the original sprite")

	# A subsequent dash has a fresh registry; disabling the upgrade does not disable travel.
	player.global_position = start
	player.dash_control(player.DASH_COOLDOWN)
	Shopcontrol.bought_blades = false
	_check(player._try_start_dash(start + Vector2.UP * Ability.DASH_MAX_DISTANCE, 1.0),
		"Unpurchased blades cannot prevent ordinary dash mobility")
	_check(player.dash_ship_form.visible and not player.player_skin.visible,
		"Base dash uses the tucked ship even without purchased blades")
	player.handle_movement(1.0)
	_check(player.global_position.is_equal_approx(start + Vector2.UP * Ability.DASH_MAX_DISTANCE),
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
	_check(player._try_start_dash(start + Vector2.UP * Ability.DASH_MAX_DISTANCE, 1.0),
		"Next charged dash starts a new hit registry")
	player.handle_movement(1.0)
	_check(support.health == initial_support_hp - Blades.DAMAGE * 2,
		"A new dash can hit the same surviving enemy once again")
	_check(tank.health == initial_tank_hp - Blades.DAMAGE,
		"Blades damage an unshielded tank through the standard hull path")
	player.global_position = start
	player.dash_control(player.DASH_COOLDOWN)
	_check(player._try_start_dash(start + Vector2.UP * Ability.DASH_MAX_DISTANCE, 1.0),
		"Dash can begin before death cleanup")
	player.health = 0
	player._check_hull_death()
	_check(not player.dash_ship_form.visible and not player.dash_blades.visible
		and not player.player_skin.visible and is_instance_valid(player.destruction)
		and player.destruction.texture == player.dash_ship_form.texture,
		"Death hides live dash art and fractures the actual tucked hull")
	main.free()
	Shopcontrol.reset_run()
	_check(not Shopcontrol.bought_blades, "Run reset locks blades again")
	get_tree().quit(1 if failures > 0 else 0)

## Verify mirrored arrowhead geometry, increasing length and width, and the outer hitbox extent.
func _test_blade_geometry() -> void:
	var minimum: Array[Rect2] = Blades.blade_rows(0.0, 1)
	var maximum: Array[Rect2] = Blades.blade_rows(1.0, 1)
	_check(maximum.size() > minimum.size() and maximum[0].end.x > minimum[0].end.x,
		"Charge increases both forward blade length and outward flare")
	_check(maximum[0].size.x > maximum[-1].size.x,
		"Base of each triangular blade is wider than the forward tip")
	var mirrored: Array[Rect2] = Blades.blade_rows(1.0, -1)
	for index: int in maximum.size():
		_check(is_equal_approx(mirrored[index].position.x, -maximum[index].end.x)
			and mirrored[index].size == maximum[index].size
			and mirrored[index].position.y == maximum[index].position.y,
			"Left and right blade rows mirror each other")
	var outline: PackedVector2Array = Blades.blade_outline(1.0, 1)
	_check(Geometry2D.is_point_in_polygon(Vector2(24, -20), outline)
		and not Geometry2D.is_point_in_polygon(Vector2(30, -20), outline)
		and not Geometry2D.is_point_in_polygon(Vector2(40, -20), outline),
		"Collision outline includes the compact wing but excludes the former larger flare")
	# Four-cell root bands use the four authored blue tones from dark to bright.
	for column: int in 4:
		_check(Blades.blade_cell_color(column, 4) == Blades.BLADE_PALETTE[column],
			"Full-width blade gradient follows the ordered authored palette")
	_check(Blades.blade_cell_color(0, 1) == Blades.BLADE_PALETTE[2]
		and Blades.blade_cell_color(0, 2) == Blades.BLADE_PALETTE[1]
		and Blades.blade_cell_color(1, 2) == Blades.BLADE_PALETTE[2],
		"Thin tip sections use the middle/bright palette tones")

## Verify the real authored sprite is narrowed by horizontal-only motion of its outer arm pixels.
## Center body, vertical silhouette, collision polygon and original sprite resource stay unchanged.
func _test_tucked_art(player: Player) -> void:
	var normal_texture: Texture2D = player.player_skin.sprite_frames.get_frame_texture(&"primary1", 0)
	_check(player.dash_ship_form.texture != null and player.player_skin.visible
		and not player.dash_ship_form.visible, "Idle uses the authored original sprite")
	if player.dash_ship_form.texture == null:
		return
	var original: Image = normal_texture.get_image()
	original.resize(Form.ART_GRID.x, Form.ART_GRID.y, Image.INTERPOLATE_NEAREST)
	var compact: Image = player.dash_ship_form.texture.get_image()
	# Use opaque source pixels, not the transparent texture canvas or rectangular bounds.
	var world_pixel_area: float = player.dash_ship_form.scale.x * player.dash_ship_form.scale.y
	var original_area: float = _opaque_pixel_count(original) * world_pixel_area
	var compact_area: float = _opaque_pixel_count(compact) * world_pixel_area
	var blade_area: float = 0.0
	for row: Rect2 in Blades.blade_rows(1.0, 1):
		blade_area += row.get_area() * 2.0
	_check(blade_area / original_area >= 0.30 and blade_area / original_area <= 0.36
		and blade_area / compact_area >= 0.30 and blade_area / compact_area <= 0.37,
		"Both full-charge blades together occupy roughly one third of the ship art area")
	var original_bounds: Rect2i = original.get_used_rect()
	var compact_bounds: Rect2i = compact.get_used_rect()
	_check(compact_bounds.size.x == original_bounds.size.x - Form.TUCK_PIXELS * 2
		and compact_bounds.position.y == original_bounds.position.y
		and compact_bounds.size.y == original_bounds.size.y,
		"Tucked form is narrower but retains its full height")
	for y: int in range(21, 37):
		_check(compact.get_pixel(19 + Form.TUCK_PIXELS, y) == original.get_pixel(19, y)
			and compact.get_pixel(37 - Form.TUCK_PIXELS, y) == original.get_pixel(37, y),
			"Outer arms move horizontally without rotation")
	for y: int in range(20, 39):
		_check(compact.get_pixel(28, y) == original.get_pixel(28, y),
			"Central body stays in place")
	var original_collision: PackedVector2Array = player.get_node("Default").polygon
	player._begin_secondary()
	_check(player.dash_ship_form.visible and not player.player_skin.visible,
		"Beginning a dash charge tucks both arms")
	player._cancel_secondary_charge()
	_check(not player.dash_ship_form.visible and player.player_skin.visible
		and player.player_skin.sprite_frames.get_frame_texture(&"primary1", 0) == normal_texture
		and player.get_node("Default").polygon == original_collision,
		"Cancellation restores the original artwork and leaves hull collision intact")

## Count nontransparent art pixels in a native-grid image, excluding its transparent canvas.
func _opaque_pixel_count(image: Image) -> int:
	var count: int = 0
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.0:
				count += 1
	return count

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
