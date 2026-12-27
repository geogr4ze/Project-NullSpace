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
	var expected_count: int = audio.max_polyphony + audio.WORLD_POLYPHONY + 2
	var passed: bool = not ProjectSettings.has_setting("autoload/Sfxcontrol")
	passed = passed and root.find_children("*", "AudioStreamPlayer", true, false).is_empty()
	passed = passed and voices.size() == expected_count
	for voice: AudioStreamPlayer2D in voices:
		passed = passed and audio.is_ancestor_of(voice) and not voice.playing
		passed = passed and not voice.autoplay and not voice.stream is AudioStreamGenerator
	for bus: String in ["SFX", "Music", "SFXMid", "SFXFar"]:
		passed = passed and AudioServer.get_bus_index(bus) >= 0
	for id: StringName in audio.WORLD_SOUNDS:
		passed = passed and audio.WORLD_SOUNDS[id].stream is AudioStreamWAV
	game.free()
	passed = passed and root.find_children("*", "AudioStreamPlayer2D", true, false).is_empty()
	if not passed:
		printerr("FAIL: Combat audio is not isolated, idle, bounded, or routed through settings")
	get_tree().quit(0 if passed else 1)
