extends Node

const CombatAudio = preload("res://scripts/audio/combat_audio.gd")
const Player = preload("res://scripts/player.gd")
const PlayerScene: PackedScene = preload("res://scenes/player.tscn")

var failures: int = 0


## Defer the audio integration checks until the autoloads and scene tree are ready.
func _ready() -> void:
	call_deferred("_run")


## Verify spatial dry playback, recoil, rejected shots, other modes, distance cues and resets.
## Uses the real player scene with manual cooldown advancement to avoid timing races.
## Exits the test process with a nonzero status if any assertion fails.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	var player: Player = PlayerScene.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)

	var audio: CombatAudio = player.primary1_shot_audio
	_check(audio.stream is AudioStreamWAV, "Primary1 uses the authored WAV resource")
	_check(audio.stream.resource_path == "res://assets/audio/primary1_shot.wav",
		"Primary1 loads the selected sound asset")
	_check(absf(audio.stream.get_length() - 0.444) < 0.001
		and (audio.stream as AudioStreamWAV).mix_rate == 48000,
		"Loads the approved Ion Blaster recording with only its decay shortened")
	_check(not (audio.stream as AudioStreamWAV).stereo,
		"Ion Blaster imports as centered mono for balanced positional panning")
	_check(audio.max_polyphony >= 3, "Enough voices for fully upgraded automatic fire")
	_check(not audio.playing and audio.primary_voices.size() == audio.max_polyphony, "No sound plays on scene entry")

	_check(audio.listener.is_current() and audio.listener.global_position.is_equal_approx(
		player.global_position), "The live player is the audio listener")
	player.global_rotation = 0.0
	player.velocity = Vector2.ZERO
	_check(player.PRIMARY1_RECOIL_SPEED > 0.0
		and player.PRIMARY1_RECOIL_SPEED < player.WAVE_RECOIL_SPEED,
		"Primary1 recoil is weaker than the wave recoil")
	_check(player.fire() and audio.playing, "A successful primary1 shot starts sound")
	_check(player.velocity.is_equal_approx(Vector2.DOWN * player.PRIMARY1_RECOIL_SPEED),
		"Primary1 recoils opposite its firing direction")

	var first_voice: AudioStreamPlayer2D = audio.primary_voices[0].node
	_check(first_voice.global_position.is_equal_approx(
		player.global_position + Vector2.UP * audio.AIM_OFFSET),
		"Primary shot has an aim-aligned world-space source")
	_check(first_voice.bus == &"SFX" and first_voice.panning_strength > 0.0
		and absf(first_voice.pitch_scale - 1.0) <= audio.PITCH_VARIATION + 0.001
		and absf(first_voice.volume_db - audio.volume_db) <= audio.GAIN_VARIATION_DB + 0.001,
		"Primary voice uses SFX, panning and bounded variation")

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

	var second_voice: AudioStreamPlayer2D = audio.primary_voices[1].node
	_check(first_voice.playing and second_voice.playing
		and second_voice.global_position.distance_to(
			player.global_position + Vector2.RIGHT * audio.AIM_OFFSET) < 0.01,
		"Overlapping shots keep independent aim sources")
	player.global_position += Vector2(100.0, 50.0)
	audio._process(0.016)
	_check(first_voice.global_position.is_equal_approx(
		player.global_position + Vector2.UP * audio.AIM_OFFSET)
		and second_voice.global_position.distance_to(
			player.global_position + Vector2.RIGHT * audio.AIM_OFFSET) < 0.01
		and is_zero_approx(audio.listener.global_rotation),
		"Prior shot directions follow movement without rotating with the ship")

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
		audio.stop()
		_check(player.fire() and player.velocity.is_equal_approx(previous_velocity),
			"Other modes do not apply Ion Blaster recoil")
		if mode == Modecontrol.PRIMARY2:
			_check(audio.playing and audio.primary_voices[0].node.stream.resource_path
				== "res://assets/audio/primary2_shot.wav", "Wave has its own firing cue")
		else:
			_check(not audio.playing, "Laser audio follows continuous firing transitions")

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
	_test_world_audio(audio)
	player.shot_timer.advance(2.0)
	_check(player.fire() and audio.playing, "Primary audio remains available after world bursts")
	player.health = 0
	player._check_hull_death()
	_check(not audio.playing and not audio.world_voices[0].node.playing,
		"Player death stops remaining primary and spatial combat audio")

	player.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures > 0 else 0)


## Check authored world audio, distance filtering, source lifetime, rate limits and voice limits.
## Leaves one world voice playing so the caller can verify player death cleans it up.
func _test_world_audio(audio: CombatAudio) -> void:
	var source: Node2D = Node2D.new()
	add_child(source)
	var listener_point: Vector2 = audio.listener.global_position
	source.global_position = listener_point + Vector2.LEFT * 650.0
	Signalbus.combat_sound.emit(&"enemy5_shot", source.global_position, source)
	var voice: AudioStreamPlayer2D = audio.world_voices[0].node
	_check(voice.playing and voice.global_position.is_equal_approx(source.global_position)
		and voice.bus == &"SFXMid" and voice.max_distance == audio.WORLD_RANGE,
		"Distant railgun shot uses the original world location and mid-distance filter")
	_check(voice.stream.resource_path == "res://assets/audio/enemy5_shot.wav",
		"Railgun uses its own sound")
	source.global_position = listener_point + Vector2.RIGHT * 1200.0
	audio._process(0.016)
	_check(voice.global_position.is_equal_approx(source.global_position)
		and voice.bus == &"SFXFar", "Moving projectile tail follows and changes distance filter")
	var last_position: Vector2 = source.global_position
	source.free()
	audio._process(0.016)
	_check(voice.playing and voice.global_position.is_equal_approx(last_position),
		"Freed projectile leaves its tail at the final location")

	for bus_name: String in ["SFXMid", "SFXFar"]:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		_check(bus_index >= 0 and AudioServer.get_bus_send(bus_index) == &"SFX"
			and AudioServer.get_bus_effect(bus_index, 0) is AudioEffectLowPassFilter,
			"Distance filtering retains SFX slider/mute routing")
	_check(audio._distance_bus(0.0, &"SFXFar") == &"SFX",
		"Nearby sounds return to the clear SFX bus")

	Signalbus.combat_sound.emit(&"impact", listener_point, null)
	var impact: AudioStreamPlayer2D = audio.world_voices[1].node
	_check(impact.playing and impact.bus == &"SFX"
		and impact.stream.resource_path == "res://assets/audio/projectile_impact.wav",
		"Nearby impacts use the clear positional effect")
	Signalbus.combat_sound.emit(&"impact", listener_point, null)
	Signalbus.combat_sound.emit(&"explosion",
		listener_point + Vector2.RIGHT * (audio.WORLD_RANGE + 50.0), null)
	_check(not audio.world_voices[2].node.playing,
		"Rate-limited impacts and out-of-range blasts do not start voices")

	audio.stop()
	for index: int in audio.WORLD_POLYPHONY:
		Signalbus.combat_sound.emit(&"explosion", listener_point, null)
		audio._process(0.1)
	_check(audio.world_voices.size() == audio.WORLD_POLYPHONY
		and audio.world_voices[-1].node.playing,
		"World effect pool remains bounded during bursts")
	Signalbus.combat_sound.emit(&"impact", listener_point, null)
	_check(audio.world_voices[0].node.stream.resource_path == "res://assets/audio/combat_explosion.wav",
		"Low-priority impacts cannot replace a full pool of explosion voices")


## Record a failed integration assertion and print its description; otherwise do nothing.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
