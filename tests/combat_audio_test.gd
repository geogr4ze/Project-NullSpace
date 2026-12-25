extends Node

## Check all procedural SFX are finite valid streams, on the designated SFX bus and rate limited.
func _ready() -> void:
	var passed: bool = not Sfxcontrol.CUES.is_empty()
	for id: String in Sfxcontrol.CUES:
		var output: AudioStreamPlayer = Sfxcontrol.players[id]
		passed = passed and output.bus == &"SFX" and output.max_polyphony == 2
		passed = passed and output.stream.get_length() > 0.0
	passed = passed and Sfxcontrol.play_cue("primary3")
	passed = passed and not Sfxcontrol.play_cue("primary3")
	passed = passed and not Sfxcontrol.play_cue("invalid")
	# Give the audio server time to release the one-shot playback before quitting.
	Sfxcontrol.players["primary3"].stop()
	await get_tree().create_timer(0.2).timeout
	if not passed:
		printerr("FAIL: audio assets, bus or voice limits")
	get_tree().quit(0 if passed else 1)
