extends Node

const Player = preload("res://scripts/player.gd")
const MuzzleFlash = preload("res://scripts/visuals/primary1_muzzle_flash.gd")
const PlayerScene: PackedScene = preload("res://scenes/player.tscn")

var failures: int = 0


## Schedule the checks after the actual autoloads have initialized.
func _ready() -> void:
	call_deferred("_run")


## Exercise the reusable visual against actual permitted shots, mode changes and player resets.
## The fixture advances the visual/cooldown manually, keeping timing deterministic in CI.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	var player: Player = PlayerScene.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector2(450.0, 300.0)
	player.global_rotation = PI * 0.5
	var flash: MuzzleFlash = player.primary1_muzzle_flash
	_check(not flash.visible and not flash.is_processing() and flash.flash_alpha() == 0.0,
		"No muzzle flash or processing on scene entry")

	_check(player.fire() and flash.visible and flash.is_processing(),
		"Successful Ion Blaster shot immediately starts the flash")
	_check(flash.global_position.distance_to(player.muzzle.global_position) < 0.01
		and is_equal_approx(flash.global_rotation, player.muzzle.global_rotation)
		and is_equal_approx(flash.flash_alpha(), 1.0),
		"Flash starts at the real muzzle and firing heading at full opacity")
	_check(flash.spark_velocities.size() == flash.SPARK_COUNT,
		"Default graphics settings emit a small bounded spark fan")
	for velocity: Vector2 in flash.spark_velocities:
		_check(velocity.normalized().dot(Vector2.RIGHT) > 0.8,
			"Every spark travels forward along the firing direction")

	var origin: Vector2 = flash.shot_origin
	var velocity: Vector2 = flash.spark_velocities[0]
	var shot_heading: float = flash.global_rotation
	player.global_position += Vector2(35.0, 45.0)
	player.global_rotation = PI
	flash._process(0.04)
	_check(flash.global_position.distance_to(player.muzzle.global_position) < 0.01
		and is_equal_approx(flash.global_rotation, shot_heading)
		and flash.spark_world_position(0).distance_to(origin + velocity * 0.04) < 0.01,
		"Moving and turning ship does not redirect previously emitted sparks")
	_check(flash.flash_alpha() > 0.0 and flash.flash_alpha() < 1.0,
		"Flash fades monotonically during its short lifetime")
	var elapsed: float = flash.elapsed
	_check(not player.fire() and is_equal_approx(flash.elapsed, elapsed),
		"Cooldown rejection never restarts an active flash")
	flash._process(flash.DURATION)
	_check(not flash.visible and not flash.is_processing() and flash.spark_velocities.is_empty(),
		"Expired flash stops processing and releases its sparks")

	player.shot_timer.advance(2.0)
	player.energy = 0
	_check(not player.fire() and not flash.visible, "Insufficient energy never creates flash")
	player.energy = 150
	Shopcontrol.shop_open = true
	_check(not player.fire() and not flash.visible, "Open shop never creates flash")
	Shopcontrol.shop_open = false

	_check(player.fire() and flash.visible, "Next permitted shot restarts the same node")
	Shopcontrol.bought_primary2 = true
	Shopcontrol.bought_primary3 = true
	for mode: int in [Modecontrol.PRIMARY2, Modecontrol.PRIMARY3]:
		Modecontrol.set_mode(mode)
		_check(not flash.visible, "Unequipping primary1 immediately stops the muzzle flash")
		player.shot_timer.advance(2.0)
		_check(player.fire() and not flash.visible, "Other weapons do not trigger primary1 flash")

	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	_test_automatic_fire(player, flash)
	_test_preferences(player, flash)
	player.reset_for_sandbox(150)
	_check(not flash.visible and not flash.is_processing(), "Sandbox reset clears active flash")
	_check(player.fire() and flash.visible, "Flash works again following reset")
	player.health = 0
	player._check_hull_death()
	_check(not flash.visible and not flash.is_processing(), "Player death immediately stops flash")

	player.queue_free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	await get_tree().process_frame
	get_tree().quit(1 if failures > 0 else 0)


## Exercise repeated shots at the max purchased cadence and verify bounded node/spark counts.
## Reuse the same visual node throughout, with changing bounded flash sizes and independent RNG.
func _test_automatic_fire(player: Player, flash: MuzzleFlash) -> void:
	Shopcontrol.upgrade_levels["primary1_fire_rate"] = 5
	Shopcontrol.upgrade_levels["primary1_autofire"] = 1
	player.energy = 1000
	player.shot_timer.advance(2.0)
	var child_count: int = player.muzzle.get_child_count()
	var sizes: Dictionary = {}
	flash.random.seed = 117
	seed(34924)
	var expected: float = randf()
	seed(34924)
	flash.start()
	_check(is_equal_approx(randf(), expected), "Flash RNG never changes gameplay randomness")
	for shot: int in 25:
		player.global_rotation = float(shot) * 0.3
		_check(player.fire() and flash.visible and player.primary1_muzzle_flash == flash
			and player.muzzle.get_child_count() == child_count,
			"Automatic-fire cadence never allocates another muzzle-flash node")
		_check(flash.spark_velocities.size() <= flash.SPARK_COUNT
			and flash.flash_length >= flash.MIN_LENGTH and flash.flash_length <= flash.MAX_LENGTH,
			"Flash size and particle count stay bounded")
		sizes[flash.flash_length] = true
		var cooldown: float = player.shot_timer.remaining
		_check(cooldown > flash.DURATION, "Flash clears well before the next maximum-rate shot")
		flash._process(flash.DURATION)
		player.shot_timer.advance(cooldown)
	_check(sizes.size() > 1, "Repeated shots have subtly different flash lengths")


## Honor graphical preferences without suppressing the base shot feedback or changing combat.
## Restore the existing preference values before returning.
func _test_preferences(player: Player, flash: MuzzleFlash) -> void:
	var particle_preference: int = int(Settingscontrol.value("particle_density"))
	var glow_preference: int = int(Settingscontrol.value("glow_intensity"))
	Settingscontrol.set_value("particle_density", 0)
	Settingscontrol.set_value("glow_intensity", 0)
	_check(player.fire() and flash.visible and flash.spark_velocities.is_empty()
		and flash.flash_alpha() > 0.0, "Zero particles and glow retain the core flash only")
	Settingscontrol.set_value("particle_density", particle_preference)
	Settingscontrol.set_value("glow_intensity", glow_preference)


## Record a failed test without preventing the remaining independent checks.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
