extends Node

const Player = preload("res://scripts/player.gd")
const PlayerScene: PackedScene = preload("res://scenes/player.tscn")

var failures: int = 0


## Defer the audio integration checks until the autoloads and scene tree are ready.
func _ready() -> void:
	call_deferred("_run")


## Verify real shot playback, rejection paths, other weapons and reset behavior.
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
	_check(audio.max_polyphony >= 3, "Enough voices for fully upgraded automatic fire")
	_check(not audio.playing and not audio.autoplay, "No sound plays on scene entry")

	_check(player.fire() and audio.playing, "A successful primary1 shot starts sound")
	player.shot_timer.advance(0.5)
	_check(player.fire() and audio.playing, "Another shot can play during the audio tail")

	audio.stop()
	_check(not player.fire() and not audio.playing, "Cooldown blocks shot audio")
	player.shot_timer.advance(1.0)
	player.energy = 0
	_check(not player.fire() and not audio.playing, "Insufficient energy blocks shot audio")
	player.energy = 150
	Shopcontrol.shop_open = true
	_check(not player.fire() and not audio.playing, "Open shop blocks shot audio")
	Shopcontrol.shop_open = false

	Shopcontrol.bought_primary2 = true
	Shopcontrol.bought_primary3 = true
	for mode: int in [Modecontrol.PRIMARY2, Modecontrol.PRIMARY3]:
		Modecontrol.set_mode(mode)
		player.shot_timer.advance(2.0)
		_check(player.fire() and not audio.playing, "Other weapon modes stay silent")

	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	player.shot_timer.advance(2.0)
	_check(player.fire() and audio.playing, "Switching back restores primary1 audio")
	player.reset_for_sandbox(150)
	_check(not audio.playing, "Sandbox reset stops remaining shot audio")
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
