extends Node

const Player = preload("res://scripts/player.gd")
const PlayerScene: PackedScene = preload("res://scenes/player.tscn")

var failures: int = 0


## Defer the audio integration checks until the autoloads and scene tree are ready.
func _ready() -> void:
	call_deferred("_run")


## Verify V4 shot playback, recoil direction and glide, rejection paths, other weapons and resets.
## Uses the real player scene with manual cooldown advancement to avoid timing races.
## Exits the test process with a nonzero status if any assertion fails.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	var player: Player = PlayerScene.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)

	var audio: AudioStreamPlayer = player.primary1_shot_audio
	_check(audio.stream is AudioStreamWAV, "Primary1 uses the authored WAV resource")
	_check(audio.stream.resource_path == "res://assets/audio/primary1_shot.wav",
		"Primary1 loads the selected sound asset")
	_check(is_equal_approx(audio.stream.get_length(), 0.8), "Loads the 0.8-second V4 shot")
	_check(audio.max_polyphony >= 3, "Enough voices for fully upgraded automatic fire")
	_check(not audio.playing and not audio.autoplay, "No sound plays on scene entry")

	player.global_rotation = 0.0
	player.velocity = Vector2.ZERO
	_check(player.PRIMARY1_RECOIL_SPEED > 0.0
		and player.PRIMARY1_RECOIL_SPEED < player.WAVE_RECOIL_SPEED,
		"Primary1 recoil is weaker than the wave recoil")
	_check(player.fire() and audio.playing, "A successful primary1 shot starts sound")
	_check(player.velocity.is_equal_approx(Vector2.DOWN * player.PRIMARY1_RECOIL_SPEED),
		"Primary1 recoils opposite its firing direction")

	# Existing glide should gradually absorb the recoil, not halt the ship abruptly.
	var initial_speed: float = player.velocity.length()
	player.handle_movement(1.0 / 60.0)
	_check(player.velocity.y > 0.0 and player.velocity.length() < initial_speed,
		"Ordinary glide smoothly reduces recoil")

	player.shot_timer.advance(0.5)
	player.global_rotation = PI / 2.0
	var previous_velocity: Vector2 = player.velocity
	_check(player.fire() and audio.playing, "Another shot can play during the audio tail")
	_check(player.velocity.is_equal_approx(
		previous_velocity + Vector2.LEFT * player.PRIMARY1_RECOIL_SPEED),
		"Each shot adds a kick opposite the current direction without erasing momentum")

	audio.stop()
	previous_velocity = player.velocity
	_check(not player.fire() and not audio.playing
		and player.velocity.is_equal_approx(previous_velocity),
		"Cooldown blocks shot audio and recoil")
	player.shot_timer.advance(1.0)
	player.energy = 0
	_check(not player.fire() and not audio.playing
		and player.velocity.is_equal_approx(previous_velocity),
		"Insufficient energy blocks shot audio and recoil")
	player.energy = 150
	Shopcontrol.shop_open = true
	_check(not player.fire() and not audio.playing
		and player.velocity.is_equal_approx(previous_velocity),
		"Open shop blocks shot audio and recoil")
	Shopcontrol.shop_open = false

	Shopcontrol.bought_primary2 = true
	Shopcontrol.bought_primary3 = true
	for mode: int in [Modecontrol.PRIMARY2, Modecontrol.PRIMARY3]:
		Modecontrol.set_mode(mode)
		player.shot_timer.advance(2.0)
		_check(player.fire() and not audio.playing
			and player.velocity.is_equal_approx(previous_velocity),
			"Other modes get neither primary1 audio nor its recoil")

	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player.shot_timer.advance(2.0)
	_check(player.fire() and audio.playing, "Switching back restores primary1 audio")
	player.shot_timer.advance(2.0)
	player.dashing = true
	player.velocity = Vector2.UP * player.DASH_SPEED
	_check(player.fire() and audio.playing
		and player.velocity.is_equal_approx(Vector2.UP * player.DASH_SPEED),
		"Primary1 recoil does not alter a committed dash")
	player.dashing = false
	player.shot_timer.advance(2.0)
	player.secondary_charging = true
	player.velocity = Vector2.ZERO
	_check(player.fire() and audio.playing and player.velocity.is_zero_approx(),
		"Primary1 recoil preserves stationary secondary charging")
	player.secondary_charging = false
	player.reset_for_sandbox(150)
	_check(not audio.playing and player.velocity.is_zero_approx(),
		"Sandbox reset stops remaining shot audio and clears momentum")
	_check(player.fire() and audio.playing, "Audio works after sandbox reset")
	player.health = 0
	player._check_hull_death()
	_check(not audio.playing, "Player death stops remaining shot audio")

	player.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures > 0 else 0)


## Record a failed integration assertion and print its description; otherwise do nothing.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
