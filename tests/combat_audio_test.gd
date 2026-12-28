extends Node

const CombatAudio = preload("res://scripts/audio/combat_audio.gd")


## Defer authored audio lifecycle checks until the normal autoloads are ready.
func _ready() -> void:
	call_deferred("_run")


## Ensure combat uses only the bounded authored spatial voice pool, never procedural
## audio or autoplay on entry. Verify shared settings buses and arena cleanup.
func _run() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var root: Window = get_tree().root
	var audio: CombatAudio = game.ship.primary1_shot_audio
	var voices: Array[Node] = root.find_children("*", "AudioStreamPlayer2D", true, false)
	var expected_count: int = audio.max_polyphony + audio.WORLD_POLYPHONY + 4
	var passed: bool = not ProjectSettings.has_setting("autoload/Sfxcontrol")
	var ui_voices: Array[Node] = root.find_children("*", "AudioStreamPlayer", true, false)
	passed = passed and ui_voices.size() == InterfaceAudio.ACTION_VOICES + 1
	for voice: AudioStreamPlayer in ui_voices:
		passed = passed and InterfaceAudio.is_ancestor_of(voice) and not voice.autoplay
		passed = passed and voice.bus == &"SFX" and not voice.stream is AudioStreamGenerator
	passed = passed and voices.size() == expected_count
	for voice: AudioStreamPlayer2D in voices:
		passed = passed and audio.is_ancestor_of(voice) and not voice.playing
		passed = passed and not voice.autoplay and not voice.stream is AudioStreamGenerator
	for bus: String in ["SFX", "Music", "SFXMid", "SFXFar"]:
		passed = passed and AudioServer.get_bus_index(bus) >= 0
	for id: StringName in audio.WORLD_SOUNDS:
		passed = passed and audio.WORLD_SOUNDS[id].stream is AudioStreamWAV
	# Frequent hull, shield and crystal hits must be brief metallic/electrical ticks.
	# Penetration and shield collapse can have a slightly longer distinct release.
	var impact_limits: Dictionary = {
		&"impact": 0.20, &"contact": 0.20, &"shield_impact": 0.20,
		&"enemy8_crystal": 0.20, &"penetration": 0.32, &"shield_break": 0.45
	}
	var impact_streams: Array[AudioStream] = []
	for id: StringName in impact_limits:
		var sample: AudioStream = audio.WORLD_SOUNDS[id].stream
		passed = passed and sample.get_length() > 0.015 and sample.get_length() <= impact_limits[id]
		passed = passed and not impact_streams.has(sample)
		impact_streams.append(sample)
	audio.set_laser_active(true, Vector2.RIGHT)
	passed = passed and audio.laser_voice.node.playing and audio.laser_active
	var loop: AudioStreamWAV = audio.laser_voice.node.stream
	passed = passed and loop.loop_mode == AudioStreamWAV.LOOP_FORWARD and loop.loop_end > 0
	audio.set_laser_active(false, Vector2.RIGHT)
	passed = passed and not audio.laser_voice.node.playing
	Signalbus.combat_sound.emit(&"enemy8_tractor", game.ship.global_position, game.ship)
	passed = passed and audio.world_voices[0].node.playing
	Signalbus.combat_sound.emit(&"enemy8_tractor_stop", game.ship.global_position, game.ship)
	passed = passed and not audio.world_voices[0].node.playing
	passed = passed and audio.WORLD_SOUNDS[&"penetration"].stream != audio.WORLD_SOUNDS[&"shield_impact"].stream
	audio.set_thrust_level(1.0)
	audio._process(0.1)
	var low_gain: float = audio.thruster_voice.node.volume_db
	var low_pitch: float = audio.thruster_voice.node.pitch_scale
	passed = passed and audio.thruster_voice.node.playing
	audio._process(0.4)
	passed = passed and audio.thruster_voice.node.volume_db > low_gain
	passed = passed and audio.thruster_voice.node.pitch_scale > low_pitch
	audio.set_thrust_level(0.0)
	audio._process(0.25)
	passed = passed and not audio.thruster_voice.node.playing
	game.free()
	passed = passed and root.find_children("*", "AudioStreamPlayer2D", true, false).is_empty()
	if not passed:
		printerr("FAIL: Combat audio is not isolated, idle, bounded, or routed through settings")
	get_tree().quit(0 if passed else 1)
