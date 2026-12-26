extends Node

const Mine = preload("res://scripts/enemy6_mine.gd")
const Anchor = preload("res://scripts/combat/alternate3_well.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const Player = preload("res://scripts/player.gd")
const Projectile = preload("res://scripts/player_projectile.gd")
const MINE_SCENE: PackedScene = preload("res://scenes/enemy6_mine.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/player_projectile.tscn")

var failures: int = 0


## Run the integration tests after normal scene-tree and autoload initialization.
func _ready() -> void:
	call_deferred("_run")


## Verify real rigid-body attraction, blast timing, damage and cleanup in the gameplay scene.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player") as Player
	player.set_physics_process(false)
	player.global_position = Vector2(150.0, 750.0)
	await _test_gravity(main)
	await _test_blast(main, player)
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	print("Mine effects tests: %d failures" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## Create an ordinary armed mine at the specified world point with its supplied initial drift.
func _spawn_mine(main: Node2D, point: Vector2, velocity: Vector2 = Vector2.ZERO) -> Mine:
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.position = point
	mine.linear_velocity = velocity
	main.add_child(mine)
	return mine


## Wait for a fixed number of real physics ticks, including a final completed integration.
func _physics_frames(count: int) -> void:
	for index: int in count:
		await get_tree().physics_frame
	await get_tree().process_frame


## Exercise launch, deployed field and collapse against armed and detonated mines.
## Uses actual physics integration to verify smooth attraction and near-center braking.
func _test_gravity(main: Node2D) -> void:
	var center: Vector2 = Vector2(850.0, 450.0)
	var inside: Mine = _spawn_mine(main, center - Vector2(160.0, 0.0), Vector2(0.0, 40.0))
	var outside: Mine = _spawn_mine(main, center + Vector2(300.0, 150.0))
	var resting: Mine = _spawn_mine(main, center - Vector2(0.0, 175.0))
	var spent: Mine = _spawn_mine(main, center + Vector2(0.0, 150.0))
	spent.explosion()
	spent.blast_tween.pause()
	var well: Anchor = Anchor.new()
	well.configure(center - Vector2(50.0, 0.0), center, 500.0)
	main.add_child(well)
	well.set_physics_process(false)
	var before: Vector2 = inside.global_position
	await _physics_frames(6)
	_check(not well.deployed and absf(inside.global_position.x - before.x) < 0.1
		and absf(inside.linear_velocity.x) < 0.1 and inside.global_position.y > before.y,
		"Mines keep ordinary drift during the gravity projectile's flight")
	_check(inside.is_in_group("armed_mines") and not inside.is_in_group("enemy_ai")
		and not spent.is_in_group("armed_mines"), "Only armed mines join the new target group")
	resting.sleeping = true
	well._advance_flight(well.flight_duration)
	well.set_physics_process(true)
	var initial_distance: float = inside.global_position.distance_to(center)
	var outside_position: Vector2 = outside.global_position
	var spent_position: Vector2 = spent.global_position
	await _physics_frames(6)
	_check(inside.linear_velocity.x > 0.0 and inside.linear_velocity.y > 0.0
		and inside.linear_velocity.length() < Ability.ANCHOR_PULL_SPEED,
		"Initial attraction accelerates inward without instantly replacing lateral momentum")
	_check(not resting.sleeping and resting.linear_velocity.y > 0.0 and resting.primed,
		"The well also wakes and attracts a sleeping, stationary mine")
	# Isolate the convergence test from the ordinary physical collisions between mines.
	resting.queue_free()
	await _physics_frames(100)
	_check(inside.global_position.distance_to(center) < initial_distance * 0.3
		and inside.primed and inside.health == 10,
		"Armed mine converges near the well center without taking damage or detonating")
	_check(outside.global_position.is_equal_approx(outside_position)
		and spent.global_position.is_equal_approx(spent_position),
		"Out-of-range and detonated mines are unaffected by the active field")

	well.remaining = 0.001
	var late: Mine = _spawn_mine(main, center + Vector2(90.0, -100.0))
	var late_position: Vector2 = late.global_position
	await _physics_frames(6)
	_check(well.collapsing and late.global_position.is_equal_approx(late_position)
		and late.linear_velocity.is_zero_approx(), "Visual collapse applies no mine attraction")
	for node: Node in [inside, outside, spent, late, well]:
		if is_instance_valid(node):
			node.queue_free()
	await get_tree().process_frame


## Trigger a blast by projectile, verify the existing collision against the actual player,
## then verify positional blast audio and the original timing, collapse and cleanup.
func _test_blast(main: Node2D, player: Player) -> void:
	var center: Vector2 = Vector2(850.0, 450.0)
	var mine: Mine = _spawn_mine(main, center)
	var shot: Projectile = BULLET_SCENE.instantiate() as Projectile
	shot.configure_mode(Modecontrol.PRIMARY1)
	shot.position = center + Vector2(-500.0, 0.0)
	main.add_child(shot)
	shot.damage = 10
	var hits: Array[int] = []
	var on_hit: Callable = func() -> void: hits.append(1)
	Signalbus.mine_hit.connect(on_hit)
	var audio = player.primary1_shot_audio
	audio.stop()
	mine.intercept_projectile(shot)
	var explosion_audio: AudioStreamPlayer2D = audio.world_voices[1].node
	_check(explosion_audio.playing
		and explosion_audio.stream.resource_path == "res://assets/audio/combat_explosion.wav"
		and explosion_audio.global_position.distance_to(center) < 0.01,
		"Actual mine detonation emits a positional explosion at its center")
	mine.blast_tween.pause()
	await _physics_frames(2)
	var full_radius: float = 1561.86 * 0.195
	_check(not mine.primed and mine.health == 0 and not mine.get_node("Skin").visible
		and not mine.mine_glow.visible and is_instance_valid(mine.blast_visual),
		"Projectile damage detonates the mine once and replaces only the explosion artwork")
	_check(not mine.blast_collision.disabled and mine.get_node("%MineCollision").disabled
		and is_equal_approx(mine.blast_radius(), full_radius)
		and is_equal_approx(mine.blast_visual.blast_radius, full_radius),
		"Full blast visual is sized from the original 304.56 px circular collider")
	var visual: Node2D = mine.blast_visual
	mine.explosion()
	_check(mine.blast_visual == visual, "Repeated detonation does not spawn another blast")
	player.global_position = center + Vector2(250.0, 0.0)
	await _physics_frames(3)
	_check(hits.size() == 1, "Real player overlap with the full danger area emits one hit")
	player.global_position = Vector2(150.0, 750.0)
	await _physics_frames(3)
	player.global_position = center + Vector2(250.0, 0.0)
	await _physics_frames(3)
	_check(hits.size() == 1, "Leaving and reentering the same explosion never repeats damage")
	player.global_position = Vector2(150.0, 750.0)
	mine.blast_tween.custom_step(0.99)
	_check(is_equal_approx(mine.blast_radius(), full_radius)
		and not mine.blast_visual.fading, "Collider stays full-sized for the original one second")
	mine.blast_tween.custom_step(0.01 + Mine.BLAST_COLLAPSE_SECONDS * 0.5)
	var half_scale: float = (0.195 + Mine.BLAST_END_SCALE.x) * 0.5
	_check(is_equal_approx(mine.blast_radius(), 1561.86 * half_scale)
		and is_equal_approx(mine.blast_visual.blast_radius, mine.blast_radius()),
		"At halfway through collapse the art and physical hitbox shrink together")
	mine.blast_tween.custom_step(Mine.BLAST_COLLAPSE_SECONDS * 0.5 + 0.001)
	mine.blast_tween.pause()
	await _physics_frames(2)
	_check(mine.blast_collision.disabled and mine.blast_visual.fading
		and mine.blast_visual.blast_radius == 0.0,
		"End of the original damage window leaves only a harmless fading ember")
	mine.blast_tween.custom_step(Mine.BLAST_FADE_SECONDS + 0.001)
	_check(mine.is_queued_for_deletion(), "Mine is removed after the original fade interval")
	Signalbus.mine_hit.disconnect(on_hit)
	await get_tree().process_frame

	# The original direct player-contact detonation path also remains active.
	var contact: Mine = _spawn_mine(main, center)
	player.global_position = center
	await _physics_frames(3)
	_check(not contact.primed and not contact.hitflag,
		"Contact with a still-armed mine detonates and records the player's hit")
	contact.queue_free()
	await get_tree().process_frame


## Record a failed assertion without preventing independent checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
