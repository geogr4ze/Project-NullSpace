extends Node2D

const PlayerShipScript = preload("res://scripts/player.gd")
const EnemyShipScript = preload("res://scripts/enemy.gd")
const PlayerProjectileScript = preload("res://scripts/bullet.gd")
const GameHUDScript = preload("res://scripts/ui.gd")
const VoidBattlefieldEffect = preload("res://scripts/visuals/void_battlefield_effect.gd")

var enemy_scene: PackedScene = preload("res://scenes/enemy.tscn")
var bullet_scene: PackedScene = preload("res://scenes/bullet.tscn") 
var portal_scene: PackedScene = preload("res://scenes/portal.tscn")
var score: int = 0
var bullet_speed: float
var energy_generation: int = 0
var run_finished: bool = false
const GameOverOverlay = preload("res://scripts/game_over_overlay.gd")

@onready var ship: PlayerShipScript = $Player
@onready var hud: GameHUDScript = $UI
@onready var muzzle: Marker2D = $Player/Muzzle
@onready var enemy_spawn_location: PathFollow2D = $%EnemySpawnLocation

## Initialize player, HUD and visual-only battlefield effects, then connect gameplay signals.
func _ready():
	bullet_speed = Modecontrol.modes[Modecontrol.mode]["bullet_speed"]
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
	_refresh_money()
	Signalbus.secondary_energy_spent.connect(_on_energy)
	Modecontrol.mode_changed.connect(_change_bp)
	if Wavecontrol.test_enable and not Wavecontrol.finished:
		# Autoloads initialize before the start screen. Start test enemies
		# only after Main and the UI have connected to Signalbus.
		Signalbus.test_mode.emit()
		Wavecontrol.test_spawn()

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
	energy_generation += 1
	Wavecontrol.stop_run()
	get_tree().paused = true
	# The defeat is final immediately, but the detached player wreck animates while paused.
	if not won and is_instance_valid(ship.destruction) and not ship.destruction.is_queued_for_deletion():
		await ship.destruction.finished
	var overlay: CanvasLayer = GameOverOverlay.new()
	add_child(overlay)
	overlay.call("show_result", won)


## Set projectile speed from the registered weapon mode.
func _change_bp(mode: int) -> void:
	bullet_speed = Modecontrol.modes[mode]["bullet_speed"]

## Show the low-energy warning with the player's current energy.
func _on_energy_low() -> void:
	hud.update_energy_low(ship.energy)

## Apply the reward multiplier, increase shared shop money and refresh HUD.
func _on_money(reward_amount: int) -> void:
	Shopcontrol.shopmoney += reward_amount * Shopcontrol.money_multi
	Signalbus.shop_money_changed.emit()

## Synchronize the HUD money label with shared shop balance.
func _refresh_money() -> void:
	hud.update_money(Shopcontrol.shopmoney)

## Refresh the HUD energy count after a pickup or successful secondary activation.
func _on_energy() -> void:
	hud.update_energy(ship.energy)

## Update wave HUD and initiate energy spawns for the wave.
func _on_next_wave(wave_number: int) -> void:
	hud.update_wave(wave_number)
	spawn_energy()

## Add the supplied score increment and update HUD.
func _on_score(score_type: int) -> void:
	score += score_type
	hud.update_score(score)

## Add a prepared railgun projectile to the main scene.
func _on_RGshot(bulletRG: RigidBody2D) -> void:
	add_child(bulletRG)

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
	if Modecontrol.mode == Modecontrol.DEFAULT:
		direction += randf_range(-Shopcontrol.spread, Shopcontrol.spread)
	bullet.position = muzzle.global_position
	bullet.rotation = direction
	var speed: float = bullet_speed
	if Modecontrol.mode == Modecontrol.DEFAULT:
		speed *= Shopcontrol.increase("bullet_speed", 0.1)
	elif Modecontrol.mode == Modecontrol.MODE1:
		speed *= Shopcontrol.increase("wave_speed", 0.1)
	var velocity_bullet: Vector2 = Vector2(0, speed)
	bullet.linear_velocity = velocity_bullet.rotated(direction)
	add_child(bullet)

## Asynchronously create wave-scaled energy portals; generation changes or run completion cancel the sequence.
func spawn_energy() -> void:
	energy_generation += 1
	var generation: int = energy_generation
	var count: int = 1 + 2 * Wavecontrol.wave
	for i: int in count:
		if generation != energy_generation or run_finished:
			return
		var portal: Node2D = portal_scene.instantiate() as Node2D
		portal.position = Vector2(randf_range(100, 1600), randf_range(100, 800))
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
