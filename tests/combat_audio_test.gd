extends Node

## Ensure gameplay no longer installs procedural sound players and retains the audio buses.
func _ready() -> void:
	call_deferred("_run")

## Instantiate gameplay, then check the live scene and autoloads for sound playback nodes.
func _run() -> void:
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var root: Window = get_tree().root
	var passed: bool = not ProjectSettings.has_setting("autoload/Sfxcontrol")
	passed = passed and root.find_children("*", "AudioStreamPlayer", true, false).is_empty()
	passed = passed and root.find_children("*", "AudioStreamPlayer2D", true, false).is_empty()
	passed = passed and AudioServer.get_bus_index("SFX") >= 0
	passed = passed and AudioServer.get_bus_index("Music") >= 0
	game.free()
	if not passed:
		printerr("FAIL: procedural audio remains or audio settings buses are missing")
	get_tree().quit(0 if passed else 1)
