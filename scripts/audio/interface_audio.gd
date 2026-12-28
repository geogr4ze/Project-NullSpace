extends Node

# Nonpositional hologram feedback uses a fixed pool independent of battle audio.
# A separate hover voice prevents rollover feedback from cutting off actions.
const ACTION_VOICES: int = 3
const HOVER_INTERVAL_MS: int = 105
const ACTION_INTERVAL_MS: int = 40
const SOUND_FILES: Dictionary = {
	&"hover": ["res://assets/audio/ui_hover.wav", -26.0],
	&"click": ["res://assets/audio/ui_click.wav", -15.0],
	&"tab": ["res://assets/audio/ui_tab.wav", -15.0],
	&"open": ["res://assets/audio/ui_open.wav", -17.0],
	&"close": ["res://assets/audio/ui_close.wav", -17.0],
	&"confirm": ["res://assets/audio/ui_confirm.wav", -12.0],
	&"invalid": ["res://assets/audio/ui_invalid.wav", -17.0]
}
var sounds: Dictionary = {}
var hover_voice: AudioStreamPlayer
var action_voices: Array[AudioStreamPlayer] = []
var last_hover_ms: int = -10000
var last_action_ms: Dictionary = {}
var last_motion_ms: int = -10000
var next_voice: int = 0


## Allocate the persistent UI pool and subscribe to controls added by any scene.
## The pool continues through paused settings menus, and respects Master/SFX sliders.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Autoload scripts are parsed before assets are imported on a clean editor checkout.
	# Resolve authored streams at runtime, once the project has finished importing.
	for id: StringName in SOUND_FILES:
		sounds[id] = [load(SOUND_FILES[id][0]), SOUND_FILES[id][1]]
	hover_voice = _make_voice()
	for index: int in ACTION_VOICES:
		action_voices.append(_make_voice())
	get_tree().node_added.connect(_register_control)
	get_tree().scene_changed.connect(_on_scene_changed)


## Create one idle nonpositional authored-sample player on the common SFX bus.
func _make_voice() -> AudioStreamPlayer:
	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	voice.bus = &"SFX"
	add_child(voice)
	return voice


## Observe actual mouse motion only; never consume UI or gameplay input.
## This prevents programmatically revealed controls beneath a stationary cursor from ticking.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not event.relative.is_zero_approx():
		last_motion_ms = Time.get_ticks_msec()


## Attach feedback once to interactive controls, including dynamically rebuilt shop rows.
## Reparenting does not duplicate signals. Sliders and selectors react only to user actions.
func _register_control(node: Node) -> void:
	if not node is Control or node.has_meta("interface_audio_bound"):
		return
	node.set_meta("interface_audio_bound", true)
	if node is BaseButton:
		var button: BaseButton = node
		button.mouse_entered.connect(_on_button_hover.bind(button))
		button.pressed.connect(_on_button_pressed.bind(button))
		button.gui_input.connect(_on_button_input.bind(button))
		if button is OptionButton:
			button.item_selected.connect(_on_option_selected)
	elif node is Slider:
		var slider: Slider = node
		slider.drag_started.connect(play_cue.bind(&"click"))
		slider.drag_ended.connect(_on_slider_released)
	elif node is SpinBox or node is LineEdit:
		var field: Control = node
		field.gui_input.connect(_on_field_input)
		if node is LineEdit:
			node.text_submitted.connect(_on_text_submitted)


## Play a restrained rollover tick only during real cursor movement on a usable button.
func _on_button_hover(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree():
		return
	if Time.get_ticks_msec() - last_motion_ms < 180:
		play_cue(&"hover")


## Play a successful button action using explicit metadata or the default hologram click.
## The pressed signal reflects actual keyboard/mouse activation, including toggle controls.
func _on_button_pressed(button: BaseButton) -> void:
	var cue: StringName = StringName(button.get_meta("ui_sound", &"click"))
	if cue != &"":
		play_cue(cue)


## Signal rejected clicks on visible disabled controls without changing their enabled state.
func _on_button_input(event: InputEvent, button: BaseButton) -> void:
	if button.disabled and button.is_visible_in_tree() and _is_left_press(event):
		if button.modulate.a > 0.05 and button.self_modulate.a > 0.05:
			play_cue(&"invalid")


## A user changing a dropdown selection receives the same brief navigation sweep as tabs.
func _on_option_selected(_index: int) -> void:
	play_cue(&"tab")


## Give a changed settings slider a confirmation on release, not on every value-changed signal.
func _on_slider_released(changed: bool) -> void:
	if changed:
		play_cue(&"confirm")


## Play the interface tick when the user clicks a numeric or editable text field.
func _on_field_input(event: InputEvent) -> void:
	if _is_left_press(event):
		play_cue(&"click")


## Confirm explicit text entry; programmatic updates produce no sound.
func _on_text_submitted(_value: String) -> void:
	play_cue(&"confirm")


## Return true only for a real left mouse press, never releases or synthetic value changes.
func _is_left_press(event: InputEvent) -> bool:
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed


## Keep the cinematic silent by stopping any menu cue left from the previous scene.
func _on_scene_changed() -> void:
	if _in_prologue():
		stop()


## Return true while the live cinematic scene is active.
func _in_prologue() -> bool:
	var scene: Node = get_tree().current_scene
	return is_instance_valid(scene) and scene.scene_file_path == "res://scenes/campaign_prologue.tscn"


## Play a registered authored cue, rate-limited per type and with bounded overlap.
## Empty/unknown cues and the silent cinematic are deliberately ignored.
func play_cue(id: StringName) -> void:
	if not sounds.has(id) or _in_prologue():
		return
	var now: int = Time.get_ticks_msec()
	var voice: AudioStreamPlayer
	if id == &"hover":
		if now - last_hover_ms < HOVER_INTERVAL_MS:
			return
		last_hover_ms = now
		voice = hover_voice
	else:
		if now - int(last_action_ms.get(id, -10000)) < ACTION_INTERVAL_MS:
			return
		last_action_ms[id] = now
		for candidate: AudioStreamPlayer in action_voices:
			if not candidate.playing:
				voice = candidate
				break
		if voice == null:
			voice = action_voices[next_voice]
			next_voice = (next_voice + 1) % ACTION_VOICES
	voice.stop()
	voice.stream = sounds[id][0]
	voice.volume_db = sounds[id][1]
	voice.play()


## Immediately silence the persistent UI pool and reset its rate limits.
func stop() -> void:
	hover_voice.stop()
	hover_voice.stream = null
	for voice: AudioStreamPlayer in action_voices:
		voice.stop()
		voice.stream = null
	last_hover_ms = -10000
	last_action_ms.clear()
	last_motion_ms = -10000
	next_voice = 0
