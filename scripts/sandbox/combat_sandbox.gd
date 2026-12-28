extends "res://scripts/main.gd"

const SandboxPanel = preload("res://scripts/sandbox/sandbox_panel.gd")
const EnemyBullet = preload("res://scripts/enemy5_projectile.gd")
const EnemyMine = preload("res://scripts/enemy6_mine.gd")
const RailgunFlash = preload("res://scripts/visuals/enemy5_muzzle_flash.gd")
const PixelTrail = preload("res://scripts/visuals/primary2_trail.gd")
const Portal = preload("res://scripts/portal.gd")

const STARTING_ENERGY: int = 10000
const SPAWN_MARGIN: float = 75.0
const FORMATION_SPACING: float = 115.0

var sandbox_panel: SandboxPanel


## Establish fresh sandbox-only global state before the inherited arena/player enters the tree.
## Cancel campaign spawning; only manually selected sandbox encounters can start.
func _enter_tree() -> void:
	Wavecontrol.enter_sandbox()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()


## Reuse the real arena, HUD and upgrade shop; attach sandbox-only controls and signals.
func _ready() -> void:
	super._ready()
	ship.reset_for_sandbox(STARTING_ENERGY)
	hud.update_energy(ship.energy)
	sandbox_panel = SandboxPanel.new()
	add_child(sandbox_panel)
	sandbox_panel.configure(STARTING_ENERGY, Shopcontrol.shopmoney)
	sandbox_panel.dock_below(hud.get_node("combat_controls/shop_tab"))
	hud.status_hud.shop_row_changed.connect(sandbox_panel.follow_shop_row)
	# Include the sandbox panel in the exact same proximity fade loop as HUD buttons.
	hud.status_hud.tabs.append(sandbox_panel.panel)
	hud.sandbox_panel = sandbox_panel
	sandbox_panel.spawn_requested.connect(_spawn_selected)
	sandbox_panel.energy_requested.connect(_spawn_portals)
	sandbox_panel.wave_requested.connect(_start_selected_wave)
	sandbox_panel.set_energy_requested.connect(_set_energy)
	sandbox_panel.set_money_requested.connect(_set_money)
	Signalbus.wave_complete.connect(_on_sandbox_wave_complete)
	sandbox_panel.clear_requested.connect(clear_combatants)
	sandbox_panel.reset_requested.connect(reset_ship)
	sandbox_panel.reset_progression_requested.connect(reset_progression)
	sandbox_panel.exit_requested.connect(_leave)
	if Settingscontrol.gameplay_entry:
		hud.power_up(score)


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


## Start the selected roster through the ordinary wave scheduler without automatic advancement.
## A second wave is rejected until the active one finishes or the arena is cleared.
func _start_selected_wave(wave_number: int) -> void:
	if hud.settings_menu.open or Shopcontrol.shop_open:
		return
	if not Wavecontrol.start_sandbox_wave(wave_number):
		sandbox_panel.set_notice("Finish or clear the active wave first.")
		return
	sandbox_panel.set_wave_active(true)
	sandbox_panel.set_notice("Wave %d started." % wave_number)


## Report completion without starting another wave, and re-enable the wave selector.
func _on_sandbox_wave_complete(wave_number: int) -> void:
	sandbox_panel.set_wave_active(false)
	sandbox_panel.set_notice("Wave %d complete. Choose another wave." % wave_number)


## Set the live ship's nonnegative energy and immediately synchronize the real HUD.
func _set_energy(amount: int) -> void:
	ship.energy = clampi(amount, 0, SandboxPanel.MAX_BALANCE)
	hud.update_energy(ship.energy)
	sandbox_panel.set_notice("Energy set to %d." % ship.energy)


## Set the actual shop balance, notify listeners and immediately synchronize the real HUD.
func _set_money(amount: int) -> void:
	Shopcontrol.shopmoney = clampi(amount, 0, SandboxPanel.MAX_BALANCE)
	Signalbus.shop_money_changed.emit()
	sandbox_panel.set_notice("Credits set to $%d." % Shopcontrol.shopmoney)


## Return the viewport's bounds in world coordinates so spawns follow the current arena size.
func _arena_bounds() -> Rect2:
	var view: Rect2 = get_viewport_rect()
	var inverse: Transform2D = get_canvas_transform().affine_inverse()
	return Rect2(inverse * view.position, inverse * view.end - inverse * view.position).abs()


## Pick a random position outside the right edge, matching the campaign's attack direction.
func _random_edge_position() -> Vector2:
	var bounds: Rect2 = _arena_bounds()
	return Vector2(bounds.end.x + SPAWN_MARGIN, randf_range(bounds.position.y, bounds.end.y))


## Route scheduled sandbox waves to the same right-edge spawn rule as manual random spawns.
## Preserve explicit world positions used by the manual location picker.
func spawn_enemy(enemy_type: int, generation: int = -1, spawn_id: int = -1,
		spawn_position: Vector2 = Vector2.INF) -> EnemyShipScript:
	var world_position: Vector2 = (_random_edge_position() if not spawn_position.is_finite()
		else spawn_position)
	return super.spawn_enemy(enemy_type, generation, spawn_id, world_position)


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
## A non-finite viewport location selects the random right edge; finite clicks place a spaced group.
func _spawn_selected(enemy_type: int, count: int, viewport_location: Vector2) -> void:
	if hud.settings_menu.open or not Wavecontrol.enemies.has(enemy_type) or count <= 0:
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


## Spawn ordinary animated portals. A finite click chooses a spaced formation;
## an infinite location uses random in-arena positions like campaign portals.
func _spawn_portals(count: int, viewport_location: Vector2) -> void:
	if hud.settings_menu.open or count <= 0:
		return
	count = mini(count, SandboxPanel.MAX_QUANTITY)
	var positions: Array[Vector2] = []
	if viewport_location.is_finite():
		var world: Vector2 = get_canvas_transform().affine_inverse() * viewport_location
		positions = _formation_positions(world, count)
	else:
		var bounds: Rect2 = _arena_bounds()
		var margin: float = minf(100.0, minf(bounds.size.x, bounds.size.y) * 0.2)
		bounds = bounds.grow(-margin)
		for index: int in count:
			positions.append(Vector2(randf_range(bounds.position.x, bounds.end.x),
				randf_range(bounds.position.y, bounds.end.y)))
	for location: Vector2 in positions:
		var portal: Node2D = portal_scene.instantiate() as Node2D
		portal.position = to_local(location)
		add_child(portal)
	sandbox_panel.set_notice("Opened %d energy portals." % count)


## Cancel queued wave and portal spawns, remove enemies and active combat effects without rewards.
## Stop audio and the player muzzle flash; spawned pickups remain for resource testing.
func clear_combatants() -> void:
	Wavecontrol.stop_run()
	energy_generation += 1
	ship.clear_active_secondary_effects()
	ship.primary1_muzzle_flash.stop()
	ship.primary1_shot_audio.stop()
	for child: Node in get_children():
		if child is EnemyShipScript:
			child.alive = false
		elif not (child is PlayerProjectileScript or child is EnemyBullet or child is EnemyMine
				or child is RailgunFlash or child is PixelTrail or child is Portal
				or child is ShipDestruction or child.is_in_group("enemy8_chaos")):
			continue
		child.process_mode = Node.PROCESS_MODE_DISABLED
		child.queue_free()
	hud.get_node("combat_controls").configure_sandbox()
	sandbox_panel.set_wave_active(false)
	sandbox_panel.set_notice("Arena cleared; pending spawns cancelled.")


## Reset the live player in place, preserving enemies, selected weapon and edited energy.
func reset_ship() -> void:
	ship.reset_for_sandbox(ship.energy)
	hud.update_energy(ship.energy)
	sandbox_panel.set_notice("Ship reset.")


## Clear purchased progression and old player projectiles, reset live stats and resource fields.
## Keep enemy test setups, selected waves, pickups and the player's position intact.
func reset_progression() -> void:
	if hud.settings_menu.open or Shopcontrol.shop_open:
		return
	Shopcontrol.reset_run()
	ship.reset_progression_for_sandbox(STARTING_ENERGY)
	for child: Node in get_children():
		if child is PlayerProjectileScript:
			child.process_mode = Node.PROCESS_MODE_DISABLED
			child.queue_free()
	Signalbus.progression_reset.emit()
	Signalbus.shop_money_changed.emit()
	hud.update_energy(ship.energy)
	sandbox_panel.configure(STARTING_ENERGY, 0)
	sandbox_panel.set_notice("Progression reset to stock loadout.")

## Route the existing sandbox exit button through the shared destructive-action confirmation.
func _leave() -> void:
	hud.settings_menu.show_menu()
	if hud.settings_menu.open:
		hud.settings_menu._ask_home()
