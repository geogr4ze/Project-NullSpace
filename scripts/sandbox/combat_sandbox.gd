extends "res://scripts/main.gd"

const SandboxPanel = preload("res://scripts/sandbox/sandbox_panel.gd")
const EnergyPickup = preload("res://scenes/energy.tscn")
const EnemyBullet = preload("res://scripts/enemy_bullet.gd")
const EnemyMine = preload("res://scripts/enemy_mine.gd")
const RailgunFlash = preload("res://scripts/visuals/railgun_muzzle_flash.gd")
const PixelTrail = preload("res://scripts/visuals/wave_pixel_trail.gd")
const Portal = preload("res://scripts/portal.gd")

const STARTING_ENERGY: int = 10000
const SPAWN_MARGIN: float = 75.0
const FORMATION_SPACING: float = 115.0
const MENU_SCENE: String = "res://scenes/start_page.tscn"

var sandbox_panel: SandboxPanel
var leaving: bool = false


## Establish fresh sandbox-only global state before the inherited arena/player enters the tree.
## Cancel campaign spawning and prevent any wave from starting during the sandbox session.
func _enter_tree() -> void:
	Wavecontrol.reset_run()
	Wavecontrol.stop_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()


## Reuse the real arena and HUD; hide wave/shop controls and attach the sandbox controls.
func _ready() -> void:
	super._ready()
	Signalbus.test_mode.emit()
	hud.wave_label.hide()
	ship.reset_for_sandbox(STARTING_ENERGY)
	hud.update_energy(ship.energy)
	sandbox_panel = SandboxPanel.new()
	add_child(sandbox_panel)
	sandbox_panel.spawn_requested.connect(_spawn_selected)
	sandbox_panel.energy_requested.connect(_spawn_pickups)
	sandbox_panel.clear_requested.connect(clear_combatants)
	sandbox_panel.reset_requested.connect(reset_ship)
	sandbox_panel.exit_requested.connect(_leave)


## Restore ordinary campaign defaults when the sandbox tree exits, including menu navigation.
## Scene-tree shutdown may have already freed individual autoloads.
func _exit_tree() -> void:
	if is_instance_valid(Wavecontrol):
		Wavecontrol.reset_run()
	if is_instance_valid(Modecontrol):
		Modecontrol.reset_run()
	if is_instance_valid(Shopcontrol):
		Shopcontrol.reset_run()


## Handle sandbox ship destruction without pausing, completing a wave or opening game over.
func _death() -> void:
	if is_instance_valid(sandbox_panel):
		sandbox_panel.set_notice("Ship destroyed — reset ship to continue.")


## Ignore campaign result signals in the sandbox; the ordinary campaign handler is unchanged.
func _on_game_over(_won: bool) -> void:
	pass


## Do not spawn automatic wave energy or announce wave numbers in this environment.
func _on_next_wave(_wave_number: int) -> void:
	pass


## Return the viewport's bounds in world coordinates so spawns follow the current arena size.
func _arena_bounds() -> Rect2:
	var view: Rect2 = get_viewport_rect()
	var inverse: Transform2D = get_canvas_transform().affine_inverse()
	return Rect2(inverse * view.position, inverse * view.end - inverse * view.position).abs()


## Pick a random position just outside one of the four arena edges.
func _random_edge_position() -> Vector2:
	var bounds: Rect2 = _arena_bounds()
	match randi_range(0, 3):
		0:
			return Vector2(bounds.position.x - SPAWN_MARGIN, randf_range(
				bounds.position.y, bounds.end.y
			))
		1:
			return Vector2(bounds.end.x + SPAWN_MARGIN, randf_range(
				bounds.position.y, bounds.end.y
			))
		2:
			return Vector2(randf_range(bounds.position.x, bounds.end.x),
				bounds.position.y - SPAWN_MARGIN)
	return Vector2(randf_range(bounds.position.x, bounds.end.x), bounds.end.y + SPAWN_MARGIN)


## Return a bounded, spaced grid of world positions near the clicked center.
## Grid spacing shrinks on a small viewport rather than piling spawns on its edges.
func _formation_positions(center: Vector2, count: int) -> Array[Vector2]:
	var bounds: Rect2 = _arena_bounds()
	var margin: float = minf(55.0, minf(bounds.size.x, bounds.size.y) * 0.2)
	bounds = bounds.grow(-margin)
	var columns: int = ceili(sqrt(count))
	var rows: int = ceili(float(count) / columns)
	var spacing_x: float = minf(FORMATION_SPACING, bounds.size.x / maxi(1, columns - 1))
	var spacing_y: float = minf(FORMATION_SPACING, bounds.size.y / maxi(1, rows - 1))
	var half_extent: Vector2 = Vector2((columns - 1) * spacing_x, (rows - 1) * spacing_y) * 0.5
	var origin: Vector2 = center.clamp(
		bounds.position + half_extent, bounds.end - half_extent
	) - half_extent
	var positions: Array[Vector2] = []
	for index: int in count:
		var row: int = floori(float(index) / columns)
		positions.append(origin + Vector2((index % columns) * spacing_x, row * spacing_y))
	return positions


## Spawn the requested registered enemy type, up to the panel limit, independently of waves.
## A non-finite viewport location selects random arena edges; finite clicks place a spaced group.
func _spawn_selected(enemy_type: int, count: int, viewport_location: Vector2) -> void:
	if leaving or not Wavecontrol.enemies.has(enemy_type) or count <= 0:
		return
	count = mini(count, SandboxPanel.MAX_QUANTITY)
	var positions: Array[Vector2] = []
	if viewport_location.is_finite():
		var world: Vector2 = get_canvas_transform().affine_inverse() * viewport_location
		positions = _formation_positions(world, count)
	else:
		for index: int in count:
			positions.append(_random_edge_position())
	var spawned: int = 0
	for world: Vector2 in positions:
		if spawn_enemy(enemy_type, -1, -1, world) != null:
			spawned += 1
	sandbox_panel.set_notice("Spawned %d %s." % [
		spawned, SandboxPanel.enemy_label(enemy_type)
	])


## Spawn collectible energy directly through the ordinary pickup scene at chosen world positions.
func _spawn_pickups(count: int, viewport_location: Vector2) -> void:
	if leaving or not viewport_location.is_finite() or count <= 0:
		return
	count = mini(count, SandboxPanel.MAX_QUANTITY)
	var world: Vector2 = get_canvas_transform().affine_inverse() * viewport_location
	for location: Vector2 in _formation_positions(world, count):
		var pickup: RigidBody2D = EnergyPickup.instantiate() as RigidBody2D
		pickup.position = to_local(location)
		add_child(pickup)
	sandbox_panel.set_notice("Spawned %d energy pickups." % count)


## Remove enemies, shots, mines and active combat effects without awarding kills or advancing waves.
## Energy pickups remain for resource-related testing.
func clear_combatants() -> void:
	ship.clear_active_secondary_effects()
	for child: Node in get_children():
		if child is EnemyShipScript:
			child.alive = false
		elif not (child is PlayerProjectileScript or child is EnemyBullet or child is EnemyMine
				or child is RailgunFlash or child is PixelTrail or child is Portal):
			continue
		child.process_mode = Node.PROCESS_MODE_DISABLED
		child.queue_free()
	sandbox_panel.set_notice("Enemies and shots cleared.")


## Reset the live player in place, preserving all surviving enemies and the selected weapon mode.
func reset_ship() -> void:
	ship.reset_for_sandbox(STARTING_ENERGY)
	hud.update_energy(ship.energy)
	sandbox_panel.set_notice("Ship reset.")


## Leave the sandbox by deferring the scene change outside the UI input callback.
func _leave() -> void:
	if leaving:
		return
	leaving = true
	_leave_to_menu.call_deferred()


## Change back to the main menu; if loading fails, restore the panel so exit can be retried.
func _leave_to_menu() -> void:
	var error: Error = get_tree().change_scene_to_file(MENU_SCENE)
	if error != OK:
		leaving = false
		sandbox_panel.set_notice("Could not return to the menu.")
