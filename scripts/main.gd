extends Node2D

const PlayerShipScript = preload("res://scripts/player.gd")
const EnemyShipScript = preload("res://scripts/enemy.gd")
const PlayerProjectileScript = preload("res://scripts/player_projectile.gd")
const EnemyProjectileScript = preload("res://scripts/enemy5_projectile.gd")
const GameHUDScript = preload("res://scripts/game_hud.gd")
const VoidBattlefieldEffect = preload("res://scripts/visuals/void_battlefield_effect.gd")

const EDGE_SPAWN_MARGIN: float = 75.0
const PORTAL_INSET: float = 100.0
const WALL_THICKNESS: float = 24.0
var arena_walls: Array[CollisionShape2D] = []

var enemy_scene: PackedScene = preload("res://scenes/enemy.tscn")
var bullet_scene: PackedScene = preload("res://scenes/player_projectile.tscn") 
var portal_scene: PackedScene = preload("res://scenes/portal.tscn")
var score: int = 0
var wave_damage_start: float = 0.0
var wave_defense_capacity: int = 1
var bullet_speed: float
var energy_generation: int = 0
var run_finished: bool = false
const CombatGuidance = preload("res://scripts/visuals/combat_guidance.gd")
const GameOverOverlay = preload("res://scripts/game_over_overlay.gd")

@onready var ship: PlayerShipScript = $Player
@onready var hud: GameHUDScript = $game_hud
@onready var muzzle: Marker2D = $Player/Muzzle
@onready var enemy_spawn_location: PathFollow2D = $%EnemySpawnLocation

## Initialize player, HUD and visual-only battlefield effects, then connect gameplay signals.
func _ready():
	bullet_speed = Modecontrol.modes[Modecontrol.mode]["bullet_speed"]
	_setup_arena()
	ship.start($PlayerStartPos.position)
	var void_effect: VoidBattlefieldEffect = VoidBattlefieldEffect.new()
	void_effect.name = "VoidBattlefieldEffect"
	void_effect.player = ship
	add_child(void_effect)
	hud.update_energy(ship.energy)
	Signalbus.new_enemy.connect(spawn_enemy)
	Signalbus.energy.connect(_on_energy)
	Signalbus.score.connect(_on_score)
	Signalbus.money.connect(_on_money)
	Signalbus.shot.connect(_on_shot)
	Signalbus.mine_dispense.connect(_on_mine_dispense)
	Signalbus.shot_RG.connect(_on_RGshot)
	Signalbus.spawn_energy.connect(_on_spawn_energy)
	Signalbus.next_wave.connect(_on_next_wave)
	Signalbus.energy_low.connect(_on_energy_low)
	Signalbus.player_death.connect(_death)
	Signalbus.game_over.connect(_on_game_over)
	Signalbus.shop_money_changed.connect(_refresh_money)
	Signalbus.wave_complete.connect(_save_wave)
	Signalbus.purchase_confirmed.connect(_save_purchase)
	_refresh_money()
	Signalbus.secondary_energy_spent.connect(_on_energy)
	Modecontrol.mode_changed.connect(_change_bp)
	if Savecontrol.enabled() and not Wavecontrol.test_enable:
		_restore_campaign()
	var guidance: CanvasLayer = CombatGuidance.new()
	guidance.name = "combat_guidance"
	add_child(guidance)
	if not Wavecontrol.sandbox_mode and Settingscontrol.gameplay_entry:
		hud.power_up(score)
	if Wavecontrol.test_enable and not Wavecontrol.finished:
		# Autoloads initialize before the start screen. Start test enemies
		# only after Main and the UI have connected to Signalbus.
		Signalbus.test_mode.emit()
		Wavecontrol.test_spawn()

## Create four independent physics walls and subscribe to viewport changes.
## All walls stay outside the playable bounds; spawning does not resize any sprites.
func _setup_arena() -> void:
	var body: StaticBody2D = $"Collision barrier/StaticBody2D"
	for index: int in 4:
		var wall: CollisionShape2D = CollisionShape2D.new()
		wall.name = ["Top", "Bottom", "Left", "Right"][index]
		wall.shape = RectangleShape2D.new()
		body.add_child(wall)
		arena_walls.append(wall)
	get_viewport().size_changed.connect(_layout_arena)
	_layout_arena()

## Match the right-edge spawn path, start marker and solid outer walls to the live viewport.
## A resized window changes only bounds; current player and enemy positions are retained.
func _layout_arena() -> void:
	var size: Vector2 = get_viewport_rect().size
	var thickness: float = WALL_THICKNESS
	var half: float = thickness * 0.5
	var centers: Array[Vector2] = [
		Vector2(size.x * 0.5, -half), Vector2(size.x * 0.5, size.y + half),
		Vector2(-half, size.y * 0.5), Vector2(size.x + half, size.y * 0.5)]
	var horizontal: Vector2 = Vector2(size.x + thickness * 2.0, thickness)
	var vertical: Vector2 = Vector2(thickness, size.y)
	for index: int in arena_walls.size():
		arena_walls[index].position = centers[index]
		arena_walls[index].shape.size = horizontal if index < 2 else vertical
	var path: Path2D = enemy_spawn_location.get_parent() as Path2D
	var curve: Curve2D = Curve2D.new()
	curve.add_point(Vector2(size.x + EDGE_SPAWN_MARGIN, 0.0))
	curve.add_point(Vector2(size.x + EDGE_SPAWN_MARGIN, size.y))
	path.curve = curve
	enemy_spawn_location.progress_ratio = 0.0
	$PlayerStartPos.position = Vector2(minf(150.0, size.x * 0.25), size.y * 0.5)

## Select an energy portal position throughout the visible arena, inset from the edges.
## The inset contracts in small windows so the random range remains valid.
func _energy_spawn_position() -> Vector2:
	var size: Vector2 = get_viewport_rect().size
	var inset: float = minf(PORTAL_INSET, minf(size.x, size.y) * 0.25)
	return Vector2(randf_range(inset, size.x - inset), randf_range(inset, size.y - inset))

## Emit a loss result if the run has not finished.
func _death() -> void:
	if not run_finished:
		Signalbus.game_over.emit(false)

## Finish the run once, cancel outstanding spawns and pause the gameplay tree immediately.
## On actual player death, let the detached wreck finish before showing the result overlay.
func _on_game_over(won: bool) -> void:
	if run_finished:
		return
	run_finished = true
	if won:
		_award_wave_bonus(Wavecontrol.max_wave)
	var result: Dictionary = {"wave": Wavecontrol.wave, "score": score,
		"stats": Savecontrol.stats.duplicate(true), "killer": ship.fatal_enemy,
		"attack": ship.fatal_attack}
	if Savecontrol.enabled():
		if won:
			result["saved"] = _save_state(Wavecontrol.max_wave + 1)
		else:
			result["saved"] = Savecontrol.record_death(Wavecontrol.wave, {
				"wave": Wavecontrol.wave, "score": score, "stats": Savecontrol.stats,
				"killer": ship.fatal_enemy.get("enemy_id", ""),
				"attack": ship.fatal_attack})
			if not result.saved:
				push_error(Savecontrol.last_error)
	energy_generation += 1
	Wavecontrol.stop_run()
	get_tree().paused = true
	# The defeat is final immediately, but the detached player wreck animates while paused.
	if not won and is_instance_valid(ship.destruction) and not ship.destruction.is_queued_for_deletion():
		await ship.destruction.finished
	var overlay: CanvasLayer = GameOverOverlay.new()
	add_child(overlay)
	overlay.call("show_result", won, result)


## Set projectile speed from the registered weapon mode.
func _change_bp(mode: int) -> void:
	bullet_speed = Modecontrol.modes[mode]["bullet_speed"]

## Show the low-energy warning with the player's current energy.
func _on_energy_low() -> void:
	hud.update_energy_low(ship.energy)

## Round each multiplied reward once; record the same whole credits in the balance and stats.
func _on_money(reward_amount: int) -> void:
	var credits: int = roundi(reward_amount * Shopcontrol.money_multi)
	Shopcontrol.shopmoney += credits
	Savecontrol.add_stat("credits_earned", credits)
	Signalbus.combat_sound.emit(&"credits", ship.global_position, ship)
	Signalbus.shop_money_changed.emit()

## Synchronize the HUD money label with shared shop balance.
func _refresh_money() -> void:
	hud.update_money(Shopcontrol.shopmoney)

## Refresh the HUD energy count after a pickup or successful secondary activation.
func _on_energy() -> void:
	hud.update_energy(ship.energy)

## Capture exact pre-combat resources for Easy/Hard before spawning new energy.
## Normal retains its existing autosave and ten-wave checkpoint behavior.
func _on_next_wave(wave_number: int) -> void:
	if Savecontrol.enabled() and Savecontrol.difficulty != Savecontrol.NORMAL:
		_save_state(wave_number)
	wave_damage_start = float(Savecontrol.stats.get("damage_taken", 0))
	wave_defense_capacity = ship.max_health + ship.max_shield
	Savecontrol.reset_streak()
	hud.update_wave(wave_number)
	spawn_energy()

## Add the supplied score increment and update HUD.
func _on_score(score_type: int) -> void:
	score += score_type
	hud.update_score(score)

## Add a prepared enemy projectile and emit its spatial shot tail following its travel.
## Tank Ion Blaster shots use the quieter ordinary shot sound, not the SPEAR discharge.
func _on_RGshot(bulletRG: RigidBody2D) -> void:
	add_child(bulletRG)
	var sound_id: StringName = &"enemy5_shot"
	if bulletRG is EnemyProjectileScript and bulletRG.tank_shot:
		sound_id = &"enemy4_shot"
	Signalbus.combat_sound.emit(sound_id, bulletRG.global_position, bulletRG)

## Add a prepared enemy mine to the main scene.
func _on_mine_dispense(mine: RigidBody2D) -> void:
	add_child(mine)

## Instantiate and configure the player projectile for the current mode, update energy HUD and apply weapon-specific direction and motion.
func _on_shot() -> void:
	hud.update_energy(ship.energy)
	var bullet: PlayerProjectileScript = bullet_scene.instantiate() as PlayerProjectileScript
	if bullet == null:
		push_error("Bullet scene did not instantiate a projectile. Check bullet.gd.")
		return
	bullet.configure_mode(Modecontrol.mode)
	var direction: float = ship.rotation
	if Modecontrol.mode == Modecontrol.PRIMARY1:
		direction += randf_range(-Shopcontrol.spread, Shopcontrol.spread)
	bullet.position = muzzle.global_position
	bullet.rotation = direction
	var speed: float = bullet_speed
	if Modecontrol.mode == Modecontrol.PRIMARY1:
		speed *= Shopcontrol.increase("primary1_speed", 0.1)
	elif Modecontrol.mode == Modecontrol.PRIMARY2:
		speed *= Shopcontrol.increase("primary2_speed", 0.1)
	var velocity_bullet: Vector2 = Vector2(0, speed)
	bullet.linear_velocity = velocity_bullet.rotated(direction)
	add_child(bullet)

## Asynchronously create wave-scaled energy portals; generation changes or run completion cancel the sequence.
func spawn_energy() -> void:
	energy_generation += 1
	var generation: int = energy_generation
	var count: int = 1 + 2 * mini(Wavecontrol.wave, 50)
	for i: int in count:
		if generation != energy_generation or run_finished:
			return
		var portal: Node2D = portal_scene.instantiate() as Node2D
		portal.position = _energy_spawn_position()
		add_child(portal)
		await get_tree().create_timer(randf_range(7, 15), false).timeout

## Instantiate a registered enemy with its campaign identity and optional world-space position.
## Omitting the position preserves ordinary randomized campaign edge spawning.
## Untracked sandbox/test enemies retain generation and spawn ID -1; returns null on failure.
func spawn_enemy(
		enemy_type: int, generation: int = -1, spawn_id: int = -1,
		spawn_position: Vector2 = Vector2.INF
	) -> EnemyShipScript:
	if not Wavecontrol.enemies.has(enemy_type):
		return null
	var enemy: EnemyShipScript = enemy_scene.instantiate() as EnemyShipScript
	if enemy == null:
		push_error("Enemy scene did not instantiate an enemy. Check enemy.gd.")
		return null
	enemy.configure_enemy(enemy_type, generation, spawn_id)
	if spawn_position == Vector2.INF:
		enemy_spawn_location.progress_ratio = randf()
		enemy.position = enemy_spawn_location.position
	else:
		enemy.position = to_local(spawn_position)
	add_child(enemy)
	return enemy


## Add a prepared energy pickup to the main scene.
func _on_spawn_energy(energy: RigidBody2D) -> void:
	add_child(energy)


## Count active combat time only, excluding menu and between-wave preparation.
func _process(delta: float) -> void:
	if Wavecontrol.wave_active and not run_finished:
		Savecontrol.add_stat("combat_seconds", delta)
		Savecontrol.tick_streak(delta)

## Restore a validated checkpoint into live campaign state and rebuild cached ship stats.
func _restore_campaign() -> void:
	if Savecontrol.record.is_empty():
		_save_state(1, true)
		return
	var snapshot: Dictionary = Savecontrol.record.auto
	Wavecontrol.wave = snapshot.wave
	Wavecontrol.new_enemy_totals()
	Shopcontrol.restore_levels(snapshot.levels, snapshot.money)
	ship.restore_campaign_resources(snapshot)
	Modecontrol.set_mode(snapshot.mode)
	score = snapshot.score
	Savecontrol.stats = Savecontrol.normalized_stats(snapshot.stats)
	hud.update_score(score)
	hud.update_energy(ship.energy)
	_refresh_money()

## Capture only stable campaign state and report failed writes rather than silently losing progress.
func _save_state(next_wave: int, checkpoint: bool = false) -> bool:
	if not Savecontrol.enabled() or Wavecontrol.test_enable or ship.death:
		return false
	var snapshot: Dictionary = {"wave": next_wave, "health": ship.health,
		"shield": ship.shield, "energy": ship.energy, "score": score,
		"mode": Modecontrol.mode, "money": Shopcontrol.shopmoney,
		"levels": Shopcontrol.upgrade_levels.duplicate(true),
		"hit_delay": ship.hit_timer, "hull_wait": ship.healing_timer.time_left,
		"shield_wait": ship.shield_regen_timer.time_left,
		"stats": Savecontrol.stats.duplicate(true)}
	if not Savecontrol.save_snapshot(snapshot, checkpoint):
		push_error("Campaign save failed: " + Savecontrol.last_error)
		hud.wave_label.text = "Save failed — check available storage"
		hud.wave_label.modulate.a = 1.0
		return false
	return true

## Save after the final reward has been delivered, setting rollback anchors every ten waves.
func _save_wave(completed: int) -> void:
	energy_generation += 1
	_award_wave_bonus(completed)
	_save_state(completed + 1, completed % 10 == 0 and completed < 50)

## Save a confirmed transaction only between waves, after all changes have reached the ship.
func _save_purchase() -> void:
	Signalbus.combat_sound.emit(&"upgrade", ship.global_position, ship)
	if not Wavecontrol.wave_active and not run_finished:
		_save_state(Wavecontrol.wave)

	
## Award completion bonuses before autosaving; compare actual damage against start-of-wave capacity.
func _award_wave_bonus(completed: int) -> void:
	var damage: float = maxf(0.0, float(Savecontrol.stats.get("damage_taken", 0)) - wave_damage_start)
	var bonus: int = Savecontrol.score_wave(completed, damage, wave_defense_capacity)
	if bonus > 0:
		_on_score(bonus)
