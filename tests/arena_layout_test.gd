extends Node

const Background = preload("res://scripts/visuals/space_background.gd")

var failures: int = 0

## Exercise real arena walls, spawn path and the non-stretched background after resizing.
func _ready() -> void:
	call_deferred("_run")

## Record independent regression failures without skipping additional checks.
func _check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

## Verify the 1920x1080 base arena and repeat at smaller and wider logical viewport sizes.
func _run() -> void:
	_check(ProjectSettings.get_setting("display/window/size/viewport_width") == 1920
		and ProjectSettings.get_setting("display/window/size/viewport_height") == 1080,
		"Full HD base viewport")
	_check(Settingscontrol.DEFAULTS["resolution"] == Vector2i(1920, 1080),
		"New display preferences default to Full HD")
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	main.ship.set_physics_process(false)
	await get_tree().process_frame
	_check_arena(main)
	var art: Background = main.get_node("SpaceBackground/Artwork")
	_check(art.tile_rect(Vector2i.ZERO, Vector2.ZERO).size.is_equal_approx(
		art.ART.get_size() * art.ART_SCALE), "original stars retain their prior uniform scale")
	var original: Array = art._tile_stars(Vector2i(1, 0), false)
	var alternate: Array = art._tile_stars(Vector2i(1, 0), true)
	_check(original.size() == 80 and alternate.size() == 80 and original != alternate,
		"alternate and continuation fields reuse every source star in different arrangements")
	_check(original == art._tile_stars(Vector2i(1, 0), false), "continuation is deterministic")
	var window: Window = get_window()
	var previous_size: Vector2i = window.size
	var previous_mode: Window.ContentScaleMode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size: Vector2i in [Vector2i(640, 360), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		window.size = size
		await get_tree().process_frame
		_check_arena(main)
		_check_spear_bounds(main)
		_check_half_visible_enemies(main)
		for offset: Vector2 in [Vector2.ZERO, Vector2(-470, 138), Vector2(1950, -1250)]:
			var view: Rect2 = main.get_viewport_rect()
			var area: float = 0.0
			for tile: Vector2i in art.visible_tiles(view, offset):
				area += art.tile_rect(tile, offset).intersection(view).get_area()
			_check(is_equal_approx(area, view.get_area()), "field extends across full viewport")
	window.size = previous_size
	window.content_scale_mode = previous_mode
	main.free()
	get_tree().quit(0 if failures == 0 else 1)

## Confirm portal placement, full-height enemy entry, and the actual rectangle collision walls.
func _check_arena(main: Node2D) -> void:
	var size: Vector2 = main.get_viewport_rect().size
	var path: Path2D = main.enemy_spawn_location.get_parent()
	_check(path.curve.get_point_position(0).is_equal_approx(
		Vector2(size.x + main.EDGE_SPAWN_MARGIN, 0.0))
		and path.curve.get_point_position(1).is_equal_approx(
			Vector2(size.x + main.EDGE_SPAWN_MARGIN, size.y)), "full-height right-edge spawn path")
	_check(main.get_node("PlayerStartPos").position.y == size.y * 0.5,
		"start position follows arena centerline")
	_check(main.arena_walls.size() == 4, "four physical outer walls")
	for index: int in main.arena_walls.size():
		var wall: CollisionShape2D = main.arena_walls[index]
		var half: Vector2 = wall.shape.size * 0.5
		var bounds: Rect2 = Rect2(wall.position - half, wall.shape.size)
		_check(not bounds.intersection(Rect2(Vector2.ZERO, size)).has_area(),
			"physical wall stays outside the visible arena")
		if index == 0:
			_check(is_zero_approx(bounds.end.y) and bounds.size.x >= size.x, "top wall")
		elif index == 1:
			_check(is_equal_approx(bounds.position.y, size.y) and bounds.size.x >= size.x,
				"bottom wall")
		elif index == 2:
			_check(is_zero_approx(bounds.end.x) and bounds.size.y >= size.y, "left wall")
		else:
			_check(is_equal_approx(bounds.position.x, size.x) and bounds.size.y >= size.y,
				"right wall")
	var inset: float = minf(main.PORTAL_INSET, minf(size.x, size.y) * 0.25)
	var allowed: Rect2 = Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
	var rightmost: float = 0.0
	var bottommost: float = 0.0
	for sample: int in 256:
		var point: Vector2 = main._energy_spawn_position()
		_check(allowed.has_point(point), "energy placement stays in the resized arena")
		rightmost = maxf(rightmost, point.x)
		bottommost = maxf(bottommost, point.y)
	_check(rightmost > size.x - inset - allowed.size.x * 0.15
		and bottommost > size.y - inset - allowed.size.y * 0.15,
		"energy spawns cover the full newly available space")


## At each resized logical viewport, verify the expanded SPEAR box leaves recoil clearance.
## Create a real ship, displace it at the corner and remove the fixture immediately.
func _check_spear_bounds(main: Node2D) -> void:
	var rail: EnemyShip = main.spawn_enemy(Wavecontrol.ENEMY5)
	rail.set_physics_process(false)
	rail.railgun_entered = true
	var original: Rect2 = rail._inset_arena(rail.railgun_margin)
	var movement: Rect2 = rail._railgun_arena()
	var hull: Rect2 = rail._hull_arena()
	_check(movement.size.x > original.size.x and movement.size.y > original.size.y
		and hull.encloses(movement) and hull.size.x > movement.size.x,
		"Resized SPEAR steering box is expanded but reserves hull clearance")
	rail.global_position = movement.position
	rail.railgun_recoil_velocity = Vector2(-1.0, -1.0).normalized() * rail.RAILGUN_RECOIL_SPEED
	rail.railgun_recoil_lock_remaining = 0.3
	rail._apply_external_motion(1.0 / 60.0)
	_check(not movement.grow(0.01).has_point(rail.global_position)
		and hull.grow(0.01).has_point(rail.global_position),
		"Corner recoil remains functional and hull-safe at resized viewport")
	rail.free()


## Exercise the shared side and diagonal bounds on all seven live hulls after entry.
## Ordinary motion, repulsion and SPEAR recoil cannot cross a clipped corner.
func _check_half_visible_enemies(main: Node2D) -> void:
	var view: Rect2 = main.get_viewport_rect()
	for type: int in range(Wavecontrol.ENEMY1, Wavecontrol.ENEMY8 + 1):
		var enemy: EnemyShip = main.spawn_enemy(type, -1, -1, view.get_center())
		enemy.set_physics_process(false)
		var arena: Rect2 = enemy._hull_arena()
		_check(arena.position.x - view.position.x < (25.0 if type == Wavecontrol.ENEMY8 else 20.0),
			"Type %d can move partially offscreen rather than being fully inset" % type)
		# Check a true diagonal boundary, not the unsafe rectangle corner.
		for corner: Vector2 in [arena.position, arena.end,
				Vector2(arena.end.x, arena.position.y), Vector2(arena.position.x, arena.end.y)]:
			var safe: Vector2 = enemy._clamp_hull_goal(corner, arena)
			_check(safe.distance_to(corner) > 1.0,
				"Type %d has a distinct two-edge hull visibility limit" % type)
			enemy.global_position = safe
			var outward: Vector2 = arena.get_center().direction_to(safe)
			enemy.motion_velocity = outward * 300.0
			enemy.repulsion_velocity = outward * 200.0
			if type == Wavecontrol.ENEMY5:
				enemy.railgun_entered = true
				enemy.motion_velocity = Vector2.ZERO
				enemy.repulsion_velocity = Vector2.ZERO
				enemy.railgun_recoil_velocity = outward * enemy.RAILGUN_RECOIL_SPEED
				enemy.railgun_recoil_lock_remaining = 0.3
			enemy._apply_external_motion(1.0 / 60.0)
			_check(enemy.global_position.distance_to(
				enemy._clamp_hull_goal(enemy.global_position, arena)) < 0.02,
				"Type %d remains inside its diagonal hull limit" % type)
		enemy.free()
