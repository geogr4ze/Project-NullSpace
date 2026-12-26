extends Node

const CombatAudio = preload("res://scripts/audio/combat_audio.gd")
const Player = preload("res://scripts/player.gd")
const Ability = preload("res://scripts/combat/secondary_ability.gd")
const PlayerScene: PackedScene = preload("res://scenes/player.tscn")

var failures: int = 0


## Start the integration checks after autoload and viewport initialization.
func _ready() -> void:
	call_deferred("_run")


## Exercise the actual player and audio nodes in one frame with manual charge progression.
## Exit with failure if the imported assets, committed playback or cleanup are incorrect.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	var player: Player = PlayerScene.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector2(400.0, 400.0)
	player.energy = 150
	var audio: CombatAudio = player.primary1_shot_audio
	var charge: AudioStreamPlayer2D = audio.dash_charge_voice.node
	var launch: AudioStreamPlayer2D = audio.dash_launch_voice.node
	_check(not charge.playing and not launch.playing, "No Dash audio on entry")
	var charge_sample: AudioStreamWAV = audio.DASH_CHARGE_SAMPLE as AudioStreamWAV
	var launch_sample: AudioStreamWAV = audio.DASH_LAUNCH_SAMPLE as AudioStreamWAV
	_check(charge_sample.resource_path == "res://assets/audio/alternate1_charge.wav"
		and absf(charge_sample.get_length() - 0.8) < 0.001 and not charge_sample.stereo,
		"V1 charge is the approved mono 0.8-second recording")
	_check(launch_sample.resource_path == "res://assets/audio/alternate1_launch.wav"
		and absf(launch_sample.get_length() - 0.636) < 0.001 and not launch_sample.stereo,
		"V5 launch is the mono 0.636-second immediate-attack edit")
	_test_launch_envelope(launch_sample)

	_check(player.fire(), "A primary shot starts before the Dash charge")
	var primary: AudioStreamPlayer2D = audio.primary_voices[0].node
	var energy_before: int = player.energy
	player._begin_secondary()
	player.secondary_held = true
	_check(player.secondary_charging and charge.playing and not launch.playing
		and charge.stream == charge_sample and charge.bus == &"SFX"
		and charge.global_position.is_equal_approx(player.global_position)
		and is_equal_approx(charge.pitch_scale, 1.0)
		and is_equal_approx(charge.volume_db, -3.0)
		and player.energy == energy_before and primary.playing,
		"Charge starts centered and louder, without spending energy or cutting shots")
	player.secondary_control(0.2)
	player.secondary_released = true
	player.secondary_control(0.0)
	_check(player.dashing and not charge.playing and launch.playing and primary.playing
		and launch.stream == launch_sample and launch.bus == &"SFX"
		and player.energy == energy_before - Ability.DASH_ENERGY_COST,
		"Early release starts one Dash and its dedicated launch voice")
	_check(launch.global_position.is_equal_approx(
		player.global_position + player.dash_direction * audio.AIM_OFFSET),
		"Launch pans along the committed Dash direction")
	var committed_direction: Vector2 = player.dash_direction
	player.global_position += Vector2(30.0, 20.0)
	player.global_rotation += PI / 2.0
	audio._process(0.016)
	_check(launch.global_position.is_equal_approx(
		player.global_position + committed_direction * audio.AIM_OFFSET),
		"The release follows ship translation but preserves its direction")
	player.handle_movement(1.0)
	_check(not player.dashing and launch.playing, "Dash completion preserves its audio tail")
	audio.stop()
	player._begin_secondary()
	_check(not player.secondary_charging and not charge.playing and not launch.playing,
		"Cooldown rejects both Dash cues")
	player.dash_control(player.DASH_COOLDOWN)
	_test_cancellation(player, audio)
	_test_full_hold(player, audio)

	player.reset_for_sandbox(150)
	_check(not charge.playing and not launch.playing, "Sandbox reset stops both Dash cues")
	player.secondary_requested = true
	player.secondary_released = true
	player.secondary_control(0.016)
	_check(player.dashing and not charge.playing and launch.playing
		and player.energy == 150 - Ability.DASH_ENERGY_COST
		and is_equal_approx(player.dash_time_remaining * player.DASH_SPEED,
			Ability.DASH_MIN_DISTANCE),
		"A fast tap plays only release and retains minimum range and normal energy cost")
	player.health = 0
	player._check_hull_death()
	_check(not charge.playing and not launch.playing, "Death clears Dash voices")
	player.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures > 0 else 0)


## Check the imported PCM file, not the source WAV, for the intended release envelope.
## The first 20 ms must contain the strongest RMS window and the tail must decay.
func _test_launch_envelope(sample: AudioStreamWAV) -> void:
	_check(sample.format == AudioStreamWAV.FORMAT_16_BITS,
		"Launch is uncompressed 16-bit PCM")
	if sample.format != AudioStreamWAV.FORMAT_16_BITS:
		return
	var pcm: PackedByteArray = sample.data
	var window_frames: int = roundi(sample.mix_rate * 0.020)
	var window_bytes: int = window_frames * 2
	var first_rms: float = _pcm_rms(pcm, 0, window_bytes)
	var peak_start: int = 0
	var peak_rms: float = first_rms
	for start: int in range(window_bytes, pcm.size() - window_bytes + 1, window_bytes):
		var rms: float = _pcm_rms(pcm, start, window_bytes)
		if rms > peak_rms:
			peak_rms = rms
			peak_start = start
	_check(peak_start == 0 and first_rms > 0.5,
		"Launch hits hardest in the first 20 ms")
	_check(_pcm_rms(pcm, 5 * window_bytes, window_bytes) < first_rms * 0.5,
		"Launch is below half its initial RMS by 100 ms")


## Return normalized RMS for an in-bounds, even-length slice of 16-bit mono PCM.
## Does not change the sample data or playback state.
func _pcm_rms(pcm: PackedByteArray, start: int, byte_count: int) -> float:
	var energy: float = 0.0
	for offset: int in range(start, start + byte_count, 2):
		var amplitude: float = pcm.decode_s16(offset) / 32768.0
		energy += amplitude * amplitude
	return sqrt(energy / (byte_count / 2.0))


## Check interrupted and ineligible charges without changing normal ability mechanics.
func _test_cancellation(player: Player, audio: CombatAudio) -> void:
	var charge: AudioStreamPlayer2D = audio.dash_charge_voice.node
	var launch: AudioStreamPlayer2D = audio.dash_launch_voice.node
	player.energy = 0
	player._begin_secondary()
	_check(not player.secondary_charging and not charge.playing and not launch.playing,
		"Insufficient energy rejects Dash audio")
	player.energy = 150
	player._begin_secondary()
	player._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not player.secondary_charging and not charge.playing and not launch.playing
		and player.energy == 150, "Losing focus cancels charge without spending energy")
	player._begin_secondary()
	Shopcontrol.bought_primary3 = true
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	_check(not player.secondary_charging and not charge.playing and not launch.playing,
		"Changing mode stops the Dash charge")
	player._begin_secondary()
	_check(player.secondary_charging and not charge.playing and not launch.playing,
		"Gravity anchor charge does not reuse Dash audio")
	player._cancel_secondary_charge()
	Modecontrol.set_mode(Modecontrol.PRIMARY1)

	player._begin_secondary()
	player.energy = 0
	player.secondary_released = true
	player.secondary_control(0.0)
	_check(not player.dashing and not charge.playing and not launch.playing,
		"Failed release stops charging without playing launch")
	player.energy = 150


## Verify upgraded full charge stops the buildup and timeout commits exactly one launch.
func _test_full_hold(player: Player, audio: CombatAudio) -> void:
	Shopcontrol.upgrade_levels["alternate1_charge"] = 5
	var charge: AudioStreamPlayer2D = audio.dash_charge_voice.node
	var launch: AudioStreamPlayer2D = audio.dash_launch_voice.node
	player._begin_secondary()
	player.secondary_held = true
	var charge_seconds: float = player._secondary_charge_seconds()
	_check(charge_seconds < Ability.CHARGE_SECONDS and charge.playing,
		"Upgraded charge starts its cue normally")
	player.secondary_control(charge_seconds)
	_check(player.secondary_charging and not charge.playing and not launch.playing,
		"Full charge ends the buildup instead of looping")
	player.secondary_control(1.0)
	_check(player.secondary_charging and not charge.playing and not launch.playing,
		"Holding a fully charged Dash does not restart audio")
	player.secondary_control(Ability.DASH_MAX_HOLD_SECONDS)
	var launch_sequence: int = audio.dash_launch_voice.sequence
	_check(player.dashing and not player.secondary_charging and launch.playing
		and player.energy == 150 - Ability.DASH_ENERGY_COST
		and absf(launch.volume_db - audio.DASH_LAUNCH_MAX_GAIN_DB)
			<= audio.GAIN_VARIATION_DB + 0.001,
		"Timeout launches at full charge with appropriately scaled gain")
	player.secondary_control(0.1)
	_check(audio.dash_launch_voice.sequence == launch_sequence,
		"Timeout cannot replay the launch on the next update")


## Record an assertion failure with its description; otherwise leave the result unchanged.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
