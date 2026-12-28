extends Node

const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
var failures: int = 0
var reveal: float = 0.0


## Start after all UI and settings autoloads are available.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


## Verify dynamic buttons, hover, selectors, disabled feedback, paused menus,
## reveal transitions and bounded audio playback using real Control signals.
func _run() -> void:
	InterfaceAudio.stop()
	var panel: Control = Control.new()
	add_child(panel)
	var button: Button = Button.new()
	button.text = "Navigation"
	panel.add_child(button)
	_check(button.has_meta("interface_audio_bound"), "New UI controls are registered")
	button.pressed.emit()
	_check(_is_playing(&"click"), "Button activation plays holographic click")

	InterfaceAudio.stop()
	panel.remove_child(button)
	panel.add_child(button)
	button.set_meta("ui_sound", &"tab")
	button.pressed.emit()
	_check(_is_playing(&"tab"), "Reparented tab uses one explicit tab sweep")
	_check(button.pressed.get_connections().size() == 1, "No duplicate UI hookups")

	InterfaceAudio.stop()
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = Vector2.RIGHT
	InterfaceAudio._input(event)
	button.mouse_entered.emit()
	_check(InterfaceAudio.hover_voice.playing
		and InterfaceAudio.hover_voice.stream == InterfaceAudio.sounds[&"hover"][0],
		"Actual cursor motion enables quiet hover feedback")

	InterfaceAudio.stop()
	button.disabled = true
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	button.gui_input.emit(click)
	_check(_is_playing(&"invalid"), "Disabled visible button rejects a click")

	InterfaceAudio.stop()
	var options: OptionButton = OptionButton.new()
	options.add_item("A")
	options.add_item("B")
	panel.add_child(options)
	options.item_selected.emit(1)
	_check(_is_playing(&"tab"), "Dropdown selection receives navigation feedback")
	InterfaceAudio.stop()
	var slider: HSlider = HSlider.new()
	panel.add_child(slider)
	slider.value = 30.0
	_check(not _is_playing(&"click") and not _is_playing(&"confirm"),
		"Programmatic slider updates are silent")
	slider.drag_started.emit()
	slider.drag_ended.emit(true)
	_check(_is_playing(&"confirm"), "Real slider adjustment confirms on release")

	InterfaceAudio.stop()
	get_tree().paused = true
	button.disabled = false
	button.set_meta("ui_sound", &"confirm")
	button.pressed.emit()
	_check(_is_playing(&"confirm"), "Paused settings still play UI feedback")
	var opening: Tween = Hologram.animate(self, _set_reveal, 0.0, 1.0)
	_check(_is_playing(&"open"), "Hologram reveal emits power-on")
	opening.kill()
	var closing: Tween = Hologram.animate(self, _set_reveal, 1.0, 0.0)
	_check(_is_playing(&"close"), "Hologram retraction emits power-down")
	closing.kill()
	get_tree().paused = false
	_check(InterfaceAudio.action_voices.size() == InterfaceAudio.ACTION_VOICES,
		"UI playback retains its bounded persistent pool")
	for voice: AudioStreamPlayer in InterfaceAudio.action_voices:
		_check(voice.bus == &"SFX" and not voice.autoplay, "UI follows settings SFX bus")
	InterfaceAudio.stop()
	panel.free()
	# Let the headless mixer release stopped sample playbacks before engine exit.
	await get_tree().create_timer(0.1).timeout
	get_tree().quit(0 if failures == 0 else 1)


## Receive a hologram animation fraction for the test owner; no UI geometry is modified.
func _set_reveal(value: float) -> void:
	reveal = value


## Return true if the requested registered sample is currently in a UI action voice.
func _is_playing(id: StringName) -> bool:
	for voice: AudioStreamPlayer in InterfaceAudio.action_voices:
		if voice.playing and voice.stream == InterfaceAudio.sounds[id][0]:
			return true
	return false


## Report an independent assertion without preventing remaining checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
